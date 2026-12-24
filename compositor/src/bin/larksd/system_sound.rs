//! The phone's own sounds: locking and unlocking, plugging in a charger,
//! taking a screenshot. As Android's system stream they are heard only with
//! the ringer on, and follow the notifications volume. The files are AOSP's,
//! which the apps' package brings; without them nothing sounds.
//!
//! Also keeps what the `sound` settings say of vibration, for the haptics
//! worker and the notifications, which have no settings of their own.

use std::path::Path;
use std::process::Command;
use std::sync::{Mutex, OnceLock, PoisonError};
use std::time::{Duration, Instant};

use serde_json::{Map, Value};
use tracing::{debug, warn};

use crate::notification_sound::RingerMode;

const FOLDER: &str = "/usr/share/larks/sounds/ui";

/// Larks locks as it starts: that makes no sound.
const STARTING: Duration = Duration::from_secs(10);
static STARTED: OnceLock<Instant> = OnceLock::new();

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum SystemSound {
    Lock,
    Unlock,
    Charging,
    Screenshot,
}

impl SystemSound {
    fn file(self) -> &'static str {
        match self {
            Self::Lock => "Lock.ogg",
            Self::Unlock => "Unlock.ogg",
            Self::Charging => "ChargingStarted.ogg",
            Self::Screenshot => "camera_click.ogg",
        }
    }
}

/// What the settings say, with Android's defaults.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Policy {
    ringer: RingerMode,
    quiet: bool,
    /// "Use vibration & haptics": off, nothing vibrates.
    pub(crate) vibration: bool,
    /// "Touch feedback", the keyboard's keys aside.
    pub(crate) touch: bool,
    lock: bool,
    /// "Charging sounds and vibration".
    charging: bool,
    /// Its "Vibrate".
    charging_vibration: bool,
    screenshot: bool,
}

impl Policy {
    const DEFAULT: Self = Self {
        ringer: RingerMode::Normal,
        quiet: false,
        vibration: true,
        touch: true,
        lock: true,
        charging: true,
        charging_vibration: true,
        screenshot: true,
    };

    fn of(document: &Map<String, Value>) -> Self {
        let sound = document.get("sound").and_then(Value::as_object);
        let on = |key: &str| {
            sound
                .and_then(|sound| sound.get(key))
                .and_then(Value::as_bool)
                .unwrap_or(true)
        };
        Self {
            ringer: RingerMode::of(document),
            quiet: document
                .get("notifications")
                .and_then(|notifications| notifications.get("doNotDisturb"))
                .and_then(Value::as_bool)
                .unwrap_or(false),
            vibration: on("vibration"),
            touch: on("touchVibration"),
            lock: on("lockSounds"),
            charging: on("chargingSounds"),
            charging_vibration: on("chargingVibration"),
            screenshot: on("screenshotSound"),
        }
    }

    fn sounds(&self, sound: SystemSound) -> bool {
        self.ringer == RingerMode::Normal
            && match sound {
                SystemSound::Lock | SystemSound::Unlock => self.lock,
                // PowerUI's charging feedback keeps quiet under Do not disturb.
                SystemSound::Charging => self.charging && !self.quiet,
                SystemSound::Screenshot => self.screenshot,
            }
    }

    fn charging_vibrates(&self) -> bool {
        self.vibration
            && self.charging
            && self.charging_vibration
            && !self.quiet
            && self.ringer != RingerMode::Silent
    }
}

static POLICY: Mutex<Policy> = Mutex::new(Policy::DEFAULT);

/// Takes the settings as they are now.
pub(crate) fn follow(document: &Map<String, Value>) {
    *POLICY.lock().unwrap_or_else(PoisonError::into_inner) = Policy::of(document);
}

pub(crate) fn policy() -> Policy {
    *POLICY.lock().unwrap_or_else(PoisonError::into_inner)
}

pub(crate) fn play(sound: SystemSound) {
    if !policy().sounds(sound) || STARTED.get().is_none_or(|at| at.elapsed() < STARTING) {
        return;
    }
    let path = Path::new(FOLDER).join(sound.file());
    if !path.is_file() {
        return;
    }
    run(Command::new("pw-play")
        .arg("--media-role=Notification")
        .arg(path));
}

/// Runs `command` beside the loop and reaps it.
/// Android's charging vibration (Notifier.CHARGING_VIBRATION_EFFECT): 640 ms
/// that swell to half strength and fade. Its 40 ms steps are taken in pairs:
/// the motor plays a fixed click for anything under 60 ms.
const CHARGING_VIBRATION: &str = "80:0.01,80:0.07,80:0.22,80:0.4,80:0.44,80:0.26,80:0.1,80:0.02";

fn run(command: &mut Command) {
    match command.spawn() {
        Ok(mut child) => drop(std::thread::spawn(move || child.wait())),
        Err(error) => warn!(%error, "could not play a system sound"),
    }
}

/// Follows the charger through UPower on a thread of its own, asleep between
/// its signals.
pub(crate) fn start() {
    STARTED.get_or_init(Instant::now);
    let spawned = std::thread::Builder::new()
        .name("larks-charger".into())
        .spawn(|| {
            crate::cpu_scheduling::normalize_current_worker("charger");
            if let Err(error) = follow_charger() {
                debug!(%error, "no charging sounds: UPower does not answer");
            }
        });
    if let Err(error) = spawned {
        warn!(%error, "could not follow the charger");
    }
}

/// Whether the phone is on its charger, as far as UPower said.
static CHARGING: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

pub(crate) fn charging() -> bool {
    CHARGING.load(std::sync::atomic::Ordering::Relaxed)
}

fn on_wireless_charger() -> bool {
    let Ok(supplies) = std::fs::read_dir("/sys/class/power_supply") else {
        return false;
    };
    supplies.flatten().any(|supply| {
        let is = |name: &str, value: &str| {
            std::fs::read_to_string(supply.path().join(name)).is_ok_and(|text| text.trim() == value)
        };
        is("type", "Wireless") && is("online", "1")
    })
}

fn follow_charger() -> zbus::Result<()> {
    let bus = zbus::blocking::Connection::system()?;
    let upower = zbus::blocking::Proxy::new(
        &bus,
        "org.freedesktop.UPower",
        "/org/freedesktop/UPower",
        "org.freedesktop.UPower",
    )?;
    let changes = upower.receive_property_changed::<bool>("OnBattery");
    let mut on_battery: bool = upower.get_property("OnBattery")?;
    CHARGING.store(!on_battery, std::sync::atomic::Ordering::Relaxed);
    let mut wireless = on_wireless_charger();
    for change in changes {
        let now = change.get()?;
        CHARGING.store(!now, std::sync::atomic::Ordering::Relaxed);
        if on_battery != now {
            #[cfg(feature = "flutter")]
            crate::ambient_display::note_charging();
            // A phone nudged on a wireless charger stays dark, as on Android.
            let was_wireless = std::mem::replace(&mut wireless, on_wireless_charger());
            #[cfg(feature = "flutter")]
            if !(if now { was_wireless } else { wireless }) {
                crate::dpms::note_plugged();
            }
            #[cfg(not(feature = "flutter"))]
            let _ = was_wireless;
        }
        if on_battery && !now {
            play(SystemSound::Charging);
            if policy().charging_vibrates() {
                run(Command::new("hapticctl").args([
                    "pattern",
                    CHARGING_VIBRATION,
                    "--usage",
                    "hardware-feedback",
                ]));
            }
        }
        on_battery = now;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn policy_of(document: Value) -> Policy {
        Policy::of(document.as_object().unwrap())
    }

    #[test]
    fn the_charging_vibration_lasts_as_long_as_androids() {
        let steps: Vec<(u32, f64)> = CHARGING_VIBRATION
            .split(',')
            .map(|step| {
                let (time, strength) = step.split_once(':').unwrap();
                (time.parse().unwrap(), strength.parse().unwrap())
            })
            .collect();
        assert_eq!(steps.iter().map(|step| step.0).sum::<u32>(), 640);
        // Shorter ones play as a fixed click.
        assert!(
            steps
                .iter()
                .all(|&(time, strength)| time >= 60 && strength <= 0.5)
        );
    }

    #[test]
    fn defaults_are_androids() {
        assert_eq!(policy_of(json!({})), Policy::DEFAULT);
        assert_eq!(policy_of(json!({"sound": {}})), Policy::DEFAULT);
    }

    #[test]
    fn only_the_ringer_lets_them_sound() {
        for mode in ["vibrate", "silent"] {
            let policy = policy_of(json!({"sound": {"ringerMode": mode}}));
            for sound in [
                SystemSound::Lock,
                SystemSound::Unlock,
                SystemSound::Charging,
                SystemSound::Screenshot,
            ] {
                assert!(!policy.sounds(sound), "{mode} {sound:?}");
            }
            assert_eq!(policy.charging_vibrates(), mode == "vibrate");
        }
    }

    #[test]
    fn each_switch_stops_its_own() {
        let policy = policy_of(json!({"sound": {"lockSounds": false}}));
        assert!(!policy.sounds(SystemSound::Unlock));
        assert!(policy.sounds(SystemSound::Screenshot));
        let policy = policy_of(json!({"sound": {"chargingSounds": false}}));
        assert!(!policy.sounds(SystemSound::Charging) && !policy.charging_vibrates());
        let policy = policy_of(json!({"notifications": {"doNotDisturb": true}}));
        assert!(!policy.sounds(SystemSound::Charging) && policy.sounds(SystemSound::Lock));
        let policy = policy_of(json!({"sound": {"vibration": false}}));
        assert!(policy.sounds(SystemSound::Charging) && !policy.charging_vibrates());
    }
}
