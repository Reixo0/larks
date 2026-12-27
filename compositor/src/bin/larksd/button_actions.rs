//! What the power and volume buttons do besides their usual work: EvolutionX's
//! Buttons page and Android's double press of power. The settings live in the
//! document's `buttons` section and nobody but larksd reads them.
//!
//! [`VolumeKeys`] decides where a volume key goes and is pure; the torch and
//! the calls it needs are at the end of the file.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use std::sync::{Mutex, PoisonError};
use std::time::{Duration, Instant};

use serde_json::{Map, Value};
use tracing::{info, warn};

use crate::notification_sound::RingerMode;

pub(crate) const KEY_VOLUMEDOWN: u32 = 114;
pub(crate) const KEY_VOLUMEUP: u32 = 115;
const KEY_LEFT: u32 = 105;
const KEY_RIGHT: u32 = 106;

/// How long a volume key is held on the dark screen to change the track
/// (ViewConfiguration.getLongPressTimeout).
pub(crate) const SEEK_HOLD: Duration = Duration::from_millis(500);

static END_CALL: AtomicBool = AtomicBool::new(false);
static TORCH: AtomicBool = AtomicBool::new(false);
static TORCH_SECONDS: AtomicU32 = AtomicU32::new(0);
static WAKE: AtomicBool = AtomicBool::new(false);
static ANSWER: AtomicBool = AtomicBool::new(false);
static PLAYBACK: AtomicBool = AtomicBool::new(true);
/// 0 off, 1 up moves left, 2 up moves right.
static CURSOR: AtomicU32 = AtomicU32::new(0);
static REORIENT: AtomicBool = AtomicBool::new(false);
static PARTIAL_SCREENSHOT: AtomicBool = AtomicBool::new(false);
static DOUBLE_PRESS: AtomicBool = AtomicBool::new(false);

/// Takes the settings as they are now, with EvolutionX's defaults.
pub(crate) fn follow(document: &Map<String, Value>) {
    let buttons = document.get("buttons");
    for (key, default, setting) in [
        ("powerEndsCall", false, &END_CALL),
        ("torchLongPress", false, &TORCH),
        ("volumeWake", false, &WAKE),
        ("volumeAnswer", false, &ANSWER),
        ("volumePlayback", true, &PLAYBACK),
        ("volumeReorient", false, &REORIENT),
        ("partialScreenshot", false, &PARTIAL_SCREENSHOT),
        ("doublePressCamera", false, &DOUBLE_PRESS),
    ] {
        let on = buttons
            .and_then(|buttons| buttons.get(key))
            .and_then(Value::as_bool)
            .unwrap_or(default);
        setting.store(on, Ordering::Relaxed);
    }
    for (key, most, setting) in [
        ("torchTimeout", 600, &TORCH_SECONDS),
        ("volumeCursor", 2, &CURSOR),
    ] {
        let number = buttons
            .and_then(|buttons| buttons.get(key))
            .and_then(Value::as_u64)
            .map_or(0, |number| number.min(most));
        setting.store(u32::try_from(number).unwrap_or(0), Ordering::Relaxed);
    }
    follow_blink(document);
    if END_CALL.load(Ordering::Relaxed)
        || ANSWER.load(Ordering::Relaxed)
        || BLINK_RATE.load(Ordering::Relaxed) != 0
    {
        watch_calls();
    }
}

/// How often a second the camera's light blinks for a call that comes in, as
/// the settings and the ringer are now; 0 for not at all.
static BLINK_RATE: AtomicU32 = AtomicU32::new(0);

/// EvolutionX's "Blink flashlight on incoming call" (Telecom's Ringer).
fn follow_blink(document: &Map<String, Value>) {
    BLINK_RATE.store(
        blink_rate(document, crate::system_sound::policy().vibration),
        Ordering::Relaxed,
    );
}

fn blink_rate(document: &Map<String, Value>, vibration: bool) -> u32 {
    let find = |section: &str, key: &str| document.get(section).and_then(|of| of.get(key));
    let ringer = RingerMode::of(document);
    let blinks = match find("sound", "blinkOnCall").and_then(Value::as_u64) {
        Some(1) => ringer == RingerMode::Normal,
        Some(2) => ringer != RingerMode::Normal,
        Some(3) => {
            ringer == RingerMode::Silent || (ringer == RingerMode::Vibrate && !vibration)
        }
        Some(4) => true,
        _ => false,
    };
    let on = |section, key| find(section, key).and_then(Value::as_bool) == Some(true);
    if !blinks || (on("notifications", "doNotDisturb") && !on("sound", "blinkInDoNotDisturb")) {
        return 0;
    }
    find("sound", "blinkRate")
        .and_then(Value::as_u64)
        .map_or(1, |rate| rate.clamp(1, 5) as u32)
}

pub(crate) fn torch_long_press() -> bool {
    TORCH.load(Ordering::Relaxed)
}

pub(crate) fn partial_screenshot() -> bool {
    PARTIAL_SCREENSHOT.load(Ordering::Relaxed)
}

pub(crate) fn double_press_camera() -> bool {
    DOUBLE_PRESS.load(Ordering::Relaxed)
}

/// What a volume key finds when it goes down.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct Surroundings {
    /// The screen stands so that the buttons are the other way round.
    pub(crate) swapped: bool,
    /// A call rings and the key answers it.
    pub(crate) answers: bool,
    /// The screen is off, but not held dark at the ear by a call.
    pub(crate) dark: bool,
    pub(crate) wakes: bool,
    pub(crate) seeks: bool,
    /// The keyboard is up and the keys move its cursor: whether up moves it
    /// right.
    pub(crate) cursor: Option<bool>,
}

impl Surroundings {
    /// The settings laid over what is true of the phone now.
    pub(crate) fn now(turned: bool, dark: bool, keyboard: bool) -> Self {
        Self {
            swapped: turned && REORIENT.load(Ordering::Relaxed),
            answers: ANSWER.load(Ordering::Relaxed) && call_rings(),
            dark,
            wakes: WAKE.load(Ordering::Relaxed),
            seeks: PLAYBACK.load(Ordering::Relaxed),
            cursor: match CURSOR.load(Ordering::Relaxed) {
                1 if keyboard => Some(false),
                2 if keyboard => Some(true),
                _ => None,
            },
        }
    }
}

/// Where a volume key's transition goes.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum VolumeRoute {
    /// On, as this key.
    Deliver(u32),
    /// Nowhere.
    Take,
    /// Nowhere yet: held for [`SEEK_HOLD`] it changes the track. Ask
    /// [`VolumeKeys::take_hold`] with this number then.
    Wait(u64),
    /// A press that waited was short: both its transitions, as this key.
    Tap(u32),
    Wake,
    Answer,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Held {
    Sent(u32),
    Taken,
    Waiting(u32, u64),
}

/// The volume keys that are down, each with what its press became, so that
/// its release always follows it there.
#[derive(Debug, Default)]
pub(crate) struct VolumeKeys {
    held: BTreeMap<u32, Held>,
    presses: u64,
}

impl VolumeKeys {
    pub(crate) fn note(
        &mut self,
        key: u32,
        pressed: bool,
        surroundings: impl FnOnce() -> Surroundings,
    ) -> VolumeRoute {
        if !pressed {
            return match self.held.remove(&key) {
                None => VolumeRoute::Deliver(key),
                Some(Held::Sent(sent)) => VolumeRoute::Deliver(sent),
                Some(Held::Taken) => VolumeRoute::Take,
                Some(Held::Waiting(sent, _)) => VolumeRoute::Tap(sent),
            };
        }
        if self.held.contains_key(&key) {
            return VolumeRoute::Take;
        }
        let now = surroundings();
        let up = (key == KEY_VOLUMEUP) != now.swapped;
        let volume = if up { KEY_VOLUMEUP } else { KEY_VOLUMEDOWN };
        let (held, route) = if now.answers {
            (Held::Taken, VolumeRoute::Answer)
        } else if now.dark && now.wakes {
            (Held::Taken, VolumeRoute::Wake)
        } else if now.dark && now.seeks {
            self.presses += 1;
            (
                Held::Waiting(volume, self.presses),
                VolumeRoute::Wait(self.presses),
            )
        } else if let Some(up_is_right) = now.cursor.filter(|_| !now.dark) {
            let arrow = if up == up_is_right { KEY_RIGHT } else { KEY_LEFT };
            (Held::Sent(arrow), VolumeRoute::Deliver(arrow))
        } else {
            (Held::Sent(volume), VolumeRoute::Deliver(volume))
        };
        self.held.insert(key, held);
        route
    }

    /// Whether the press numbered `press` is still down: if so it changes
    /// the track, to the next one with volume up.
    pub(crate) fn take_hold(&mut self, press: u64) -> Option<bool> {
        let held = self
            .held
            .values_mut()
            .find(|held| matches!(held, Held::Waiting(_, waiting) if *waiting == press))?;
        let Held::Waiting(key, _) = std::mem::replace(held, Held::Taken) else {
            return None;
        };
        Some(key == KEY_VOLUMEUP)
    }
}

/// The torch at full strength, of each LED's 255, and how strong it starts:
/// the shell's FlashlightController and nx809j-slider's.
const TORCH_MOST: f64 = 150.0;
const TORCH_STRENGTH: f64 = 0.4;

fn torch_files() -> Vec<PathBuf> {
    let Ok(leds) = std::fs::read_dir("/sys/class/leds") else {
        return Vec::new();
    };
    leds.flatten()
        .filter(|led| led.file_name().to_string_lossy().contains(":flash-"))
        .map(|led| led.path().join("brightness"))
        .collect()
}

pub(crate) fn torch_lit() -> bool {
    torch_files().iter().any(|file| {
        std::fs::read_to_string(file).is_ok_and(|level| level.trim().parse().unwrap_or(0) > 0)
    })
}

fn torch_level(strength: Option<f64>) -> u32 {
    let strength = strength.unwrap_or(TORCH_STRENGTH).clamp(0.0, 1.0);
    (1.0 + strength * (TORCH_MOST - 1.0)).round() as u32
}

fn torch_strength() -> Option<f64> {
    let home = std::env::var_os("HOME")?;
    let saved = std::fs::read(PathBuf::from(home).join(".config/larks/slider.json")).ok()?;
    serde_json::from_slice::<Value>(&saved)
        .ok()?
        .get("strength")?
        .as_f64()
}

fn write_torch(level: u32) {
    for file in torch_files() {
        if let Err(error) = std::fs::write(&file, level.to_string()) {
            warn!(%error, file = %file.display(), "could not set the torch");
        }
    }
}

/// How the camera's light flashes for what alerts.
#[derive(Clone, Copy)]
struct Flashes {
    on: Duration,
    off: Duration,
    /// Flashes for as long as this holds, or else twice.
    ringing: Option<fn() -> bool>,
}

/// Android's flash notification with the camera's light
/// (FlashNotificationsController): on 350 ms and off 250 ms, twice, or while
/// `ringing` says an alarm still does, 700 ms each. A torch that is on stays.
pub(crate) fn flash_torch(ringing: Option<fn() -> bool>) {
    let (on, off) = match ringing {
        Some(_) => (700, 700),
        None => (350, 250),
    };
    flash(Flashes {
        on: Duration::from_millis(on),
        off: Duration::from_millis(off),
        ringing,
    });
}

fn flash(Flashes { on, off, ringing }: Flashes) {
    static FLASHING: AtomicBool = AtomicBool::new(false);
    /// WAKE_LOCK_TIMEOUT_MS: no alarm flashes for longer.
    const LONGEST: Duration = Duration::from_secs(5 * 60);
    if torch_lit() || FLASHING.swap(true, Ordering::AcqRel) {
        return;
    }
    let spawned = std::thread::Builder::new()
        .name("larks-flash".to_owned())
        .spawn(move || {
            let started = Instant::now();
            let level = torch_level(torch_strength());
            let mut flashes = 0;
            while match ringing {
                Some(ringing) => ringing() && started.elapsed() < LONGEST,
                None => flashes < 2,
            } {
                // Someone lit it between two flashes: theirs now.
                if torch_lit() {
                    break;
                }
                write_torch(level);
                std::thread::sleep(on);
                write_torch(0);
                std::thread::sleep(off);
                flashes += 1;
            }
            FLASHING.store(false, Ordering::Release);
        });
    if let Err(error) = spawned {
        FLASHING.store(false, Ordering::Release);
        warn!(%error, "the camera's light did not flash");
    }
}

/// Turns the torch over, and off again by itself if the settings say so.
pub(crate) fn toggle_torch() {
    static TURN: AtomicU64 = AtomicU64::new(0);
    let turn = TURN.fetch_add(1, Ordering::AcqRel) + 1;
    let on = !torch_lit();
    write_torch(if on { torch_level(torch_strength()) } else { 0 });
    info!(on, "torch");
    let seconds = TORCH_SECONDS.load(Ordering::Relaxed);
    if !on || seconds == 0 {
        return;
    }
    let spawned = std::thread::Builder::new()
        .name("larks-torch".to_owned())
        .spawn(move || {
            let until = Instant::now() + Duration::from_secs(seconds.into());
            while Instant::now() < until {
                std::thread::sleep(Duration::from_secs(1));
                // Turned off, or over again, by someone else: theirs now.
                if TURN.load(Ordering::Acquire) != turn || !torch_lit() {
                    return;
                }
            }
            write_torch(0);
        });
    if let Err(error) = spawned {
        warn!(%error, "the torch will not turn off by itself");
    }
}

/// Id, number, direction, state, connected time, as dmail lists a call.
type Call = (u8, String, String, String, i64);

/// The calls there are, as (id, state).
static CALLS: Mutex<Vec<(u8, String)>> = Mutex::new(Vec::new());

fn call_in(states: &[&str]) -> Option<u8> {
    let calls = CALLS.lock().unwrap_or_else(PoisonError::into_inner);
    states
        .iter()
        .find_map(|state| calls.iter().find(|call| call.1 == *state))
        .map(|call| call.0)
}

fn call_rings() -> bool {
    call_in(&["incoming"]).is_some()
}

/// Ends the call that is on, if the power button does that.
pub(crate) fn end_call() -> bool {
    if !END_CALL.load(Ordering::Relaxed) {
        return false;
    }
    let Some(call) = call_in(&["active", "alerting", "dialing"]) else {
        return false;
    };
    tell_dmail("Hangup", call);
    true
}

pub(crate) fn answer_call() {
    if let Some(call) = call_in(&["incoming"]) {
        tell_dmail("Answer", call);
    }
}

fn voice(connection: &zbus::blocking::Connection) -> zbus::Result<zbus::blocking::Proxy<'static>> {
    zbus::blocking::Proxy::new(
        connection,
        "org.dmail",
        "/org/dmail",
        "org.dmail.Voice1",
    )
}

fn tell_dmail(method: &'static str, call: u8) {
    let spawned = std::thread::Builder::new()
        .name("larks-call-key".to_owned())
        .spawn(move || {
            let told = zbus::blocking::Connection::system()
                .and_then(|bus| voice(&bus)?.call::<_, _, ()>(method, &(call,)));
            match told {
                Ok(()) => info!(method, "a button changed the call"),
                Err(error) => warn!(%error, method, "a button could not change the call"),
            }
        });
    if let Err(error) = spawned {
        warn!(%error, method, "a button could not change the call");
    }
}

/// Follows dmail's calls from here on; asked for again it does nothing.
fn watch_calls() {
    static WATCHING: AtomicBool = AtomicBool::new(false);
    if cfg!(test) || WATCHING.swap(true, Ordering::AcqRel) {
        return;
    }
    let spawned = std::thread::Builder::new()
        .name("larks-calls".to_owned())
        .spawn(|| {
            loop {
                if let Err(error) = follow_calls() {
                    warn!(%error, "could not follow the calls");
                }
                note_calls(Vec::new());
                std::thread::sleep(Duration::from_secs(10));
            }
        });
    if let Err(error) = spawned {
        warn!(%error, "could not follow the calls");
        WATCHING.store(false, Ordering::Release);
    }
}

fn follow_calls() -> zbus::Result<()> {
    let bus = zbus::blocking::Connection::system()?;
    let voice = voice(&bus)?;
    let changes = voice.receive_property_changed::<Vec<Call>>("Calls");
    note_calls(voice.get_property("Calls").unwrap_or_default());
    for change in changes {
        note_calls(change.get().unwrap_or_default());
    }
    Ok(())
}

fn note_calls(calls: Vec<Call>) {
    let rang = call_rings();
    *CALLS.lock().unwrap_or_else(PoisonError::into_inner) =
        calls.into_iter().map(|call| (call.0, call.3)).collect();
    let rate = BLINK_RATE.load(Ordering::Relaxed);
    if rate != 0 && !rang && call_rings() {
        let half = Duration::from_millis(500) / rate;
        flash(Flashes {
            on: half,
            off: half,
            ringing: Some(call_rings),
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const UP: u32 = KEY_VOLUMEUP;
    const DOWN: u32 = KEY_VOLUMEDOWN;

    fn press(keys: &mut VolumeKeys, key: u32, now: Surroundings) -> VolumeRoute {
        keys.note(key, true, || now)
    }

    fn release(keys: &mut VolumeKeys, key: u32) -> VolumeRoute {
        keys.note(key, false, || panic!("a release asks for nothing"))
    }

    #[test]
    fn a_volume_key_is_itself_until_a_setting_says_otherwise() {
        let mut keys = VolumeKeys::default();
        let lit = Surroundings { wakes: true, seeks: true, ..Default::default() };
        assert_eq!(press(&mut keys, UP, lit), VolumeRoute::Deliver(UP));
        assert_eq!(press(&mut keys, UP, lit), VolumeRoute::Take);
        assert_eq!(release(&mut keys, UP), VolumeRoute::Deliver(UP));
        assert_eq!(release(&mut keys, DOWN), VolumeRoute::Deliver(DOWN));
    }

    #[test]
    fn a_release_follows_its_press_when_the_screen_turns_between() {
        let mut keys = VolumeKeys::default();
        let turned = Surroundings { swapped: true, ..Default::default() };
        assert_eq!(press(&mut keys, UP, turned), VolumeRoute::Deliver(DOWN));
        assert_eq!(
            press(&mut keys, DOWN, Surroundings::default()),
            VolumeRoute::Deliver(DOWN)
        );
        assert_eq!(release(&mut keys, UP), VolumeRoute::Deliver(DOWN));
    }

    #[test]
    fn a_short_press_on_the_dark_screen_is_volume_and_a_long_one_the_track() {
        let mut keys = VolumeKeys::default();
        let dark = Surroundings { dark: true, seeks: true, ..Default::default() };
        let VolumeRoute::Wait(first) = press(&mut keys, UP, dark) else {
            panic!("the press waits");
        };
        assert_eq!(release(&mut keys, UP), VolumeRoute::Tap(UP));
        assert_eq!(keys.take_hold(first), None);

        let VolumeRoute::Wait(second) = press(&mut keys, DOWN, dark) else {
            panic!("the press waits");
        };
        assert_eq!(keys.take_hold(first), None);
        assert_eq!(keys.take_hold(second), Some(false));
        assert_eq!(keys.take_hold(second), None);
        assert_eq!(release(&mut keys, DOWN), VolumeRoute::Take);
    }

    #[test]
    fn answering_goes_before_waking_and_waking_before_the_track() {
        let mut keys = VolumeKeys::default();
        let all = Surroundings {
            answers: true,
            dark: true,
            wakes: true,
            seeks: true,
            ..Default::default()
        };
        assert_eq!(press(&mut keys, UP, all), VolumeRoute::Answer);
        assert_eq!(release(&mut keys, UP), VolumeRoute::Take);
        let quiet = Surroundings { answers: false, ..all };
        assert_eq!(press(&mut keys, UP, quiet), VolumeRoute::Wake);
        assert_eq!(release(&mut keys, UP), VolumeRoute::Take);
    }

    #[test]
    fn the_cursor_moves_with_the_keyboard_up_and_never_in_the_dark() {
        let mut keys = VolumeKeys::default();
        let typing = Surroundings { cursor: Some(false), ..Default::default() };
        assert_eq!(press(&mut keys, UP, typing), VolumeRoute::Deliver(KEY_LEFT));
        assert_eq!(press(&mut keys, DOWN, typing), VolumeRoute::Deliver(KEY_RIGHT));
        assert_eq!(release(&mut keys, UP), VolumeRoute::Deliver(KEY_LEFT));
        assert_eq!(release(&mut keys, DOWN), VolumeRoute::Deliver(KEY_RIGHT));
        let reversed = Surroundings { cursor: Some(true), ..Default::default() };
        assert_eq!(press(&mut keys, UP, reversed), VolumeRoute::Deliver(KEY_RIGHT));
        release(&mut keys, UP);
        let dark = Surroundings { dark: true, ..typing };
        assert_eq!(press(&mut keys, UP, dark), VolumeRoute::Deliver(UP));
    }

    #[test]
    fn the_light_blinks_for_calls_as_the_ringer_allows() {
        let rate = |mode: u64, ringer: &str, vibration: bool| {
            let document = serde_json::json!({
                "sound": {"blinkOnCall": mode, "ringerMode": ringer, "blinkRate": 4}});
            blink_rate(document.as_object().unwrap(), vibration)
        };
        assert_eq!(rate(0, "normal", true), 0);
        assert_eq!((rate(1, "normal", true), rate(1, "vibrate", true)), (4, 0));
        assert_eq!((rate(2, "normal", true), rate(2, "vibrate", true)), (0, 4));
        assert_eq!((rate(3, "vibrate", true), rate(3, "vibrate", false)), (0, 4));
        assert_eq!((rate(3, "silent", true), rate(4, "normal", true)), (4, 4));
        let quiet = |ignored: bool| {
            let document = serde_json::json!({
                "sound": {"blinkOnCall": 4, "blinkInDoNotDisturb": ignored},
                "notifications": {"doNotDisturb": true}});
            blink_rate(document.as_object().unwrap(), true)
        };
        assert_eq!((quiet(false), quiet(true)), (0, 1));
        assert_eq!(blink_rate(&Map::new(), true), 0);
    }

    #[test]
    fn the_torch_is_as_strong_as_the_shells() {
        assert_eq!(torch_level(None), 61);
        assert_eq!(torch_level(Some(0.0)), 1);
        assert_eq!(torch_level(Some(7.0)), 150);
    }
}
