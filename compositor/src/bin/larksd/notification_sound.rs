//! The sound a notification makes. Larks plays it, as the Notification role,
//! so it follows the notifications volume: the sender's `sound-file`, else its
//! `sound-name` from the freedesktop theme, else the one picked in Settings
//! (`sound.notification`), else the theme's message sound.
//! Nothing plays for an update that doesn't alert, a low-urgency or a call
//! notification (the calls app rings itself), one that asks for silence
//! (Android's, which keeps its own sound policy), or, unless it is
//! critical, under Do not disturb.
//!
//! The vibration follows Android's NotificationAttentionHelper. A desktop
//! notification has no channel; Larks treats it as one whose vibration is
//! "Vibrate for notifications" (`sound.notificationVibrate`), with the
//! default pattern (config_defaultNotificationVibePattern). In vibrate mode
//! one that would have sounded but doesn't vibrate gets the fallback pattern
//! (config_notificationFallbackVibePattern) instead. Nothing vibrates in
//! silent mode or during a call (mInCallStateOffHook), and every vibration
//! goes to hapticd as a notification's (USAGE_NOTIFICATION).
//!
//! "Notification cooldown" quiets an app that posts many in a short time, and
//! "Camera flash" flashes the camera's light for what alerts.

use std::collections::{BTreeSet, HashMap};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, PoisonError};
use std::time::{Duration, Instant};

use tracing::warn;

use crate::notification_server::{
    Notification, NotificationEvent, NotificationEventKind, NotificationUrgency,
};

const THEME: &str = "/usr/share/sounds/freedesktop/stereo";
const DEFAULT_SOUND: &str = "message-new-instant";

/// A burst of notifications makes one sound.
const GAP: Duration = Duration::from_millis(500);
static LAST: Mutex<Option<Instant>> = Mutex::new(None);

/// Android's ringer mode, from `sound.ringerMode` in the settings.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum RingerMode {
    Normal,
    Vibrate,
    Silent,
}

impl RingerMode {
    pub(crate) fn of(document: &serde_json::Map<String, serde_json::Value>) -> Self {
        match document
            .get("sound")
            .and_then(|sound| sound.get("ringerMode"))
            .and_then(serde_json::Value::as_str)
        {
            Some("vibrate") => Self::Vibrate,
            Some("silent") => Self::Silent,
            _ => Self::Normal,
        }
    }
}

/// config_defaultNotificationVibePattern, in AOSP and on EvolutionX:
/// 0, 350, 250, 350 ms, as hapticd steps.
const DEFAULT_VIBRATION: &str = "350:1,250:0,350:1";
/// config_notificationFallbackVibePattern: 0, 100, 150, 100 ms.
const FALLBACK_VIBRATION: &str = "100:1,150:0,100:1";

static COOLDOWN: AtomicBool = AtomicBool::new(false);
static CAMERA_FLASH: AtomicBool = AtomicBool::new(false);

/// Takes the settings as they are now.
pub(crate) fn follow(document: &serde_json::Map<String, serde_json::Value>) {
    for (key, setting) in [("cooldown", &COOLDOWN), ("cameraFlash", &CAMERA_FLASH)] {
        let on = document
            .get("notifications")
            .and_then(|notifications| notifications.get(key))
            .and_then(serde_json::Value::as_bool)
            .unwrap_or(false);
        if !on && key == "cooldown" {
            *lock(&POLITE) = None;
        }
        setting.store(on, Ordering::Relaxed);
    }
}

fn lock<T>(mutex: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

/// NotificationAttentionHelper's StrategyPerApp, with the values of
/// SystemUiSystemPropertiesFlags: an app that alerts again within a minute is
/// quieter, within ten seconds more silent, and loud again after a pause, ten
/// silent ones, or once the user answers one.
#[derive(Default)]
struct Politeness {
    apps: HashMap<String, App>,
    /// Whose each notification is, for when the user clears it.
    posted: HashMap<u32, String>,
}

#[derive(Clone, Copy)]
struct App {
    state: Polite,
    last: Instant,
    silenced: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Polite {
    Loud,
    Quiet,
    Muted,
}

impl Polite {
    /// NOTIF_VOLUME1 and NOTIF_VOLUME2.
    fn volume(self) -> f64 {
        match self {
            Self::Loud => 1.0,
            Self::Quiet => 0.3,
            Self::Muted => 0.0,
        }
    }
}

/// NOTIF_COOLDOWN_T1, _T2 and _COUNTER_RESET.
const QUIET_WITHIN: Duration = Duration::from_secs(60);
const MUTED_WITHIN: Duration = Duration::from_secs(10);
const MOST_MUTED: u32 = 10;

static POLITE: Mutex<Option<Politeness>> = Mutex::new(None);

impl Politeness {
    /// How loud `notification` may be, at `now`.
    fn posted(&mut self, notification: &Notification, now: Instant) -> f64 {
        // Calls and alarms are exempt.
        if notification.category == "alarm" || notification.category.starts_with("call") {
            return 1.0;
        }
        let name = [
            &notification.app_package,
            &notification.desktop_entry,
            &notification.app_name,
        ]
        .into_iter()
        .find(|name| !name.is_empty())
        .cloned()
        .unwrap_or_default();
        // The ids of a day at most: closing them takes them out.
        if self.posted.len() < 4096 {
            self.posted.insert(notification.id, name.clone());
        }
        let Some(app) = self.apps.get_mut(&name) else {
            self.apps.insert(
                name,
                App {
                    state: Polite::Loud,
                    last: now,
                    silenced: 0,
                },
            );
            return 1.0;
        };
        let since = now.duration_since(app.last);
        app.state = match app.state {
            Polite::Loud if since < QUIET_WITHIN => Polite::Quiet,
            Polite::Loud => Polite::Loud,
            Polite::Quiet if since < MUTED_WITHIN => Polite::Muted,
            Polite::Quiet if since > QUIET_WITHIN => Polite::Loud,
            Polite::Quiet => Polite::Quiet,
            Polite::Muted if app.silenced >= MOST_MUTED => Polite::Loud,
            Polite::Muted if since > MUTED_WITHIN => Polite::Quiet,
            Polite::Muted => Polite::Muted,
        };
        app.silenced = if app.state == Polite::Muted {
            app.silenced + 1
        } else {
            0
        };
        app.last = now;
        app.state.volume()
    }

    /// The user cleared or answered one: its app starts over.
    fn closed(&mut self, id: u32, by_user: bool) {
        if let Some(app) = self.posted.remove(&id)
            && by_user
        {
            self.apps.remove(&app);
        }
    }
}

/// The loudest any of `events` may be under the cooldown.
fn politeness(events: &[&NotificationEvent], quiet: bool) -> f64 {
    if !COOLDOWN.load(Ordering::Relaxed) {
        return 1.0;
    }
    let now = Instant::now();
    let mut kept = lock(&POLITE);
    let kept = kept.get_or_insert_default();
    let mut volume = None::<f64>;
    for event in events {
        if event.kind == NotificationEventKind::Closed {
            // 2: dismissed by the user.
            kept.closed(event.notification_id, event.close_reason == 2);
        } else if let Some(notification) = event
            .notification
            .as_ref()
            .filter(|notification| sounds(notification, quiet))
        {
            let one = kept.posted(notification, now);
            volume = Some(volume.map_or(one, |volume| volume.max(one)));
        }
    }
    volume.unwrap_or(1.0)
}

/// The alarms that ring, for the light to flash along.
static ALARMS: Mutex<BTreeSet<u32>> = Mutex::new(BTreeSet::new());

fn alarm_rings() -> bool {
    !lock(&ALARMS).is_empty()
}

/// Flashes the camera's light for what alerts.
fn flash(events: &[&NotificationEvent], quiet: bool) {
    let mut alarm = false;
    let mut alert = false;
    {
        let mut alarms = lock(&ALARMS);
        for event in events {
            match event.notification.as_ref() {
                Some(posted) if event.kind != NotificationEventKind::Closed => {
                    if posted.category == "alarm" && posted.urgency != NotificationUrgency::Low {
                        alarm |= alarms.insert(posted.id);
                    } else {
                        alarms.remove(&posted.id);
                        alert |= flashes(posted, quiet);
                    }
                }
                _ => {
                    alarms.remove(&event.notification_id);
                }
            }
        }
    }
    if CAMERA_FLASH.load(Ordering::Relaxed) && (alarm || alert) {
        crate::button_actions::flash_torch(alarm.then_some(alarm_rings as fn() -> bool));
    }
}

/// An Android app's own sound says nothing about the light.
fn flashes(notification: &Notification, quiet: bool) -> bool {
    notification.alert
        && match notification.urgency {
            NotificationUrgency::Low => false,
            NotificationUrgency::Normal => !quiet,
            NotificationUrgency::Critical => true,
        }
}

/// What a batch of notification events does.
#[derive(Debug, PartialEq, Eq)]
struct Alert {
    sound: Option<PathBuf>,
    vibration: Option<&'static str>,
}

/// Plays the sound of the first notification in `events` that makes one,
/// and its vibration.
pub(super) fn play<'a>(
    events: impl IntoIterator<Item = &'a NotificationEvent>,
    quiet: bool,
    ringer: RingerMode,
    vibrate_setting: bool,
    in_call: bool,
    picked: Option<&str>,
) {
    let events: Vec<&NotificationEvent> = events.into_iter().collect();
    flash(&events, quiet);
    let volume = politeness(&events, quiet);
    let mut alert = decide(events, quiet, ringer, vibrate_setting, in_call, picked);
    if volume <= 0.0 {
        return;
    }
    if !crate::system_sound::policy().vibration {
        alert.vibration = None;
    }
    if alert.sound.is_none() && alert.vibration.is_none() {
        return;
    }
    let now = Instant::now();
    {
        let mut last = LAST
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        if last.is_some_and(|last| now.duration_since(last) < GAP) {
            return;
        }
        *last = Some(now);
    }
    if let Some(pattern) = alert.vibration {
        // The pattern's steps are "milliseconds:strength", 0 or 1.
        let pattern = pattern.replace(":1", &format!(":{volume}"));
        match Command::new("hapticctl")
            .args(["pattern", &pattern, "--usage", "notification"])
            .spawn()
        {
            Ok(mut child) => drop(std::thread::spawn(move || child.wait())),
            Err(error) => warn!(%error, "could not vibrate for a notification"),
        }
    }
    let Some(path) = alert.sound else {
        return;
    };
    match Command::new("pw-play")
        .arg("--media-role=Notification")
        .arg(format!("--volume={volume}"))
        .arg(&path)
        .spawn()
    {
        // Reaped beside the loop; a sound lasts a second or two.
        Ok(mut child) => drop(std::thread::spawn(move || child.wait())),
        Err(error) => warn!(%error, "could not play a notification sound"),
    }
}

fn decide<'a>(
    events: impl IntoIterator<Item = &'a NotificationEvent>,
    quiet: bool,
    ringer: RingerMode,
    vibrate_setting: bool,
    in_call: bool,
    picked: Option<&str>,
) -> Alert {
    let alerting: Vec<&Notification> = events
        .into_iter()
        .filter(|event| event.kind != NotificationEventKind::Closed)
        .filter_map(|event| event.notification.as_ref())
        .filter(|notification| sounds(notification, quiet))
        .collect();
    // Android plays a sound only with the ringer on (and an in-call beep
    // instead during a call, which the calls app's audio owns here).
    let sound = if ringer == RingerMode::Normal && !in_call {
        alerting
            .iter()
            .find_map(|notification| sound_path(notification, picked))
    } else {
        None
    };
    let vibration = if alerting.is_empty() || in_call || ringer == RingerMode::Silent {
        None
    } else if vibrate_setting {
        Some(DEFAULT_VIBRATION)
    } else if ringer == RingerMode::Vibrate {
        // "Demote sound to vibration if vibration missing & phone in
        // vibration mode."
        Some(FALLBACK_VIBRATION)
    } else {
        None
    };
    Alert { sound, vibration }
}

fn sounds(notification: &Notification, quiet: bool) -> bool {
    notification.alert
        && !notification.suppress_sound
        && !notification.category.starts_with("call")
        && match notification.urgency {
            NotificationUrgency::Low => false,
            NotificationUrgency::Normal => !quiet,
            NotificationUrgency::Critical => true,
        }
}

fn sound_path(notification: &Notification, picked: Option<&str>) -> Option<PathBuf> {
    let file = notification.sound_file.trim_start_matches("file://");
    if !file.is_empty() && Path::new(file).is_file() {
        return Some(file.into());
    }
    if let Some(path) = themed(&notification.sound_name) {
        return Some(path);
    }
    match picked {
        Some("none") => None,
        // A picked file that is gone falls back to Larks's own.
        Some(file) if Path::new(file).is_file() => Some(file.into()),
        _ => themed(DEFAULT_SOUND),
    }
}

/// The theme's sound called `name`.
fn themed(name: &str) -> Option<PathBuf> {
    if name.is_empty() || name.contains('/') {
        return None;
    }
    ["oga", "ogg", "wav"]
        .map(|extension| Path::new(THEME).join(format!("{name}.{extension}")))
        .into_iter()
        .find(|path| path.is_file())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::notification_server::normalize_notification;
    use std::collections::HashMap;
    use zbus::zvariant::OwnedValue;

    fn posted() -> NotificationEvent {
        let hints = HashMap::from([("urgency".to_owned(), OwnedValue::from(1u8))]);
        let mut notification = normalize_notification(
            String::new(),
            "app".into(),
            String::new(),
            "summary".into(),
            "body".into(),
            Vec::new(),
            &hints,
            -1,
        );
        notification.alert = true;
        NotificationEvent {
            kind: NotificationEventKind::Added,
            notification_id: notification.id,
            notification: Some(notification),
            close_reason: 0,
        }
    }

    fn vibration(ringer: RingerMode, setting: bool, in_call: bool) -> Option<&'static str> {
        decide([&posted()], false, ringer, setting, in_call, None).vibration
    }

    #[test]
    fn an_app_that_posts_many_cools_down() {
        let mut kept = Politeness::default();
        let start = Instant::now();
        let mut event = posted().notification.unwrap();
        let mut at = |kept: &mut Politeness, seconds: u64| {
            kept.posted(&event, start + Duration::from_secs(seconds))
        };
        assert_eq!(at(&mut kept, 0), 1.0);
        assert_eq!(at(&mut kept, 30), 0.3);
        assert_eq!(at(&mut kept, 35), 0.0);
        assert_eq!(at(&mut kept, 40), 0.0);
        // A pause, then a longer one.
        assert_eq!(at(&mut kept, 55), 0.3);
        assert_eq!(at(&mut kept, 120), 1.0);
        // Ten silent ones, then a loud one.
        assert_eq!(at(&mut kept, 121), 0.3);
        for second in 0..10 {
            assert_eq!(at(&mut kept, 122 + second), 0.0);
        }
        assert_eq!(at(&mut kept, 132), 1.0);
        assert_eq!(at(&mut kept, 133), 0.3);
        // The user cleared one.
        kept.closed(event.id, true);
        event.app_name = "app".into();
        assert_eq!(kept.posted(&event, start + Duration::from_secs(134)), 1.0);
        for exempt in ["alarm", "call", "call.incoming"] {
            event.category = exempt.into();
            assert_eq!(kept.posted(&event, start + Duration::from_secs(135)), 1.0);
        }
    }

    #[test]
    fn vibrates_as_android_does() {
        use RingerMode::*;
        assert_eq!(vibration(Normal, true, false), Some(DEFAULT_VIBRATION));
        assert_eq!(vibration(Normal, false, false), None);
        assert_eq!(vibration(Vibrate, true, false), Some(DEFAULT_VIBRATION));
        assert_eq!(vibration(Vibrate, false, false), Some(FALLBACK_VIBRATION));
        assert_eq!(vibration(Silent, true, false), None);
        assert_eq!(vibration(Normal, true, true), None);
        assert_eq!(vibration(Vibrate, false, true), None);
    }

    #[test]
    fn the_picked_sound_stands_in_for_larks_own() {
        let file = std::env::temp_dir().join(format!("larks-sound-{}.ogg", std::process::id()));
        std::fs::write(&file, b"").unwrap();
        let picked = file.to_str().unwrap();
        let sound = |picked| {
            decide([&posted()], false, RingerMode::Normal, true, false, picked).sound
        };
        assert_eq!(sound(Some(picked)), Some(file.clone()));
        assert_eq!(sound(Some("none")), None);
        std::fs::remove_file(&file).unwrap();
        assert_eq!(sound(Some(picked)), sound(None));
    }

    #[test]
    fn quiet_notifications_neither_sound_nor_vibrate() {
        let mut event = posted();
        event.notification.as_mut().unwrap().alert = false;
        let alert = decide([&event], false, RingerMode::Vibrate, true, false, None);
        assert_eq!(
            alert,
            Alert {
                sound: None,
                vibration: None
            }
        );
        let low = {
            let mut event = posted();
            event.notification.as_mut().unwrap().urgency = NotificationUrgency::Low;
            event
        };
        assert_eq!(
            decide([&low], false, RingerMode::Normal, true, false, None).vibration,
            None
        );
        assert_eq!(
            decide([&posted()], true, RingerMode::Normal, true, false, None).vibration,
            None
        );
    }
}
