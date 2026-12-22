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

use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::Mutex;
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
    let mut alert = decide(events, quiet, ringer, vibrate_setting, in_call, picked);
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
        match Command::new("hapticctl")
            .args(["pattern", pattern, "--usage", "notification"])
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
