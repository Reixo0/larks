//! What the sensors say about the screen, from steinerd: whether the phone
//! lies on it ("Face down detection"), whether something covers it as a
//! double tap would wake it ("Prevent accidental wake-up"), and whether the
//! phone was shaken ("Shake gestures").
//!
//! D-Bus stays on a thread of its own, asleep between the service's signals.
//! Face down and acceleration are claimed only while they are wanted, the
//! proximity sensor only for the moment of one question.

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::thread;
use std::time::{Duration, Instant};

use futures_lite::{StreamExt, future};
use smithay::reexports::calloop::channel::{Channel, Sender, channel};
use tracing::debug;

use crate::gesture_actions::{ShakeDetector, shake_intensity};

const SERVICE: &str = "org.steinerd";
const PATH: &str = "/org/steinerd";
const INTERFACE: &str = "org.steinerd.Sensors1";
const RECONNECT_DELAY: Duration = Duration::from_secs(2);
/// LineageOS's config_proximityCheckTimeout: a sensor slower than this does
/// not keep the screen dark.
const ANSWER_WITHIN: Duration = Duration::from_millis(250);
/// The sensor stops this long after a question nothing answered.
const GIVE_UP: Duration = Duration::from_secs(1);

pub(super) enum Reading {
    /// The phone lies still on its screen, or no longer does.
    FaceDown(bool),
    /// Whether something covers the screen, for the question of this number.
    /// The first answer counts.
    Covered { question: u32, covered: bool },
    Shaken,
}

struct Wanted {
    face_down: AtomicBool,
    shake: AtomicBool,
    /// The open question, or 0.
    question: AtomicU32,
    changed: crate::wakeup::Wakeup,
}

pub(super) struct ScreenSensors {
    wanted: Arc<Wanted>,
    readings: Sender<Reading>,
    last_question: u32,
}

impl ScreenSensors {
    pub(super) fn start() -> std::io::Result<(Self, Channel<Reading>)> {
        let (readings, source) = channel();
        let wanted = Arc::new(Wanted {
            face_down: AtomicBool::new(false),
            shake: AtomicBool::new(false),
            question: AtomicU32::new(0),
            changed: crate::wakeup::Wakeup::new()?,
        });
        let (worker_wanted, worker_readings) = (Arc::clone(&wanted), readings.clone());
        thread::Builder::new()
            .name("larks-sensors".to_owned())
            .spawn(move || {
                crate::cpu_scheduling::normalize_current_worker("screen sensors");
                loop {
                    if let Err(error) = future::block_on(follow(&worker_wanted, &worker_readings)) {
                        debug!(%error, "the screen's sensors are unavailable");
                    }
                    if worker_readings.send(Reading::FaceDown(false)).is_err() {
                        return;
                    }
                    thread::sleep(RECONNECT_DELAY);
                }
            })?;
        Ok((
            Self {
                wanted,
                readings,
                last_question: 0,
            },
            source,
        ))
    }

    pub(super) fn want_face_down(&self, wanted: bool) {
        if self.wanted.face_down.swap(wanted, Ordering::AcqRel) != wanted {
            self.wanted.changed.wake();
        }
    }

    pub(super) fn want_shake(&self, wanted: bool) {
        if self.wanted.shake.swap(wanted, Ordering::AcqRel) != wanted {
            self.wanted.changed.wake();
        }
    }

    /// Asks whether something covers the screen. Without an answer in time
    /// nothing does.
    pub(super) fn ask_covered(&mut self) -> u32 {
        self.last_question = self.last_question.wrapping_add(1).max(1);
        let question = self.last_question;
        self.wanted.question.store(question, Ordering::Release);
        self.wanted.changed.wake();
        let readings = self.readings.clone();
        let answer = Reading::Covered {
            question,
            covered: false,
        };
        let late = thread::Builder::new().spawn(move || {
            thread::sleep(ANSWER_WITHIN);
            let _ = readings.send(answer);
        });
        if late.is_err() {
            let _ = self.readings.send(Reading::Covered {
                question,
                covered: false,
            });
        }
        question
    }
}

enum Next {
    Wanted,
    FaceDown(Option<bool>),
    Moved(Option<(f64, f64, f64)>),
    /// steinerd came or went; `None` when the bus closed.
    Owner(Option<bool>),
}

/// Serves the compositor for as long as one bus connection lives.
async fn follow(wanted: &Wanted, readings: &Sender<Reading>) -> zbus::Result<()> {
    let bus = crate::bus::blocking_system()?;
    let sensors = zbus::Proxy::new(bus.inner(), SERVICE, PATH, INTERFACE).await?;
    let mut owners = sensors.receive_owner_changed().await?;
    let mut lying = sensors.receive_property_changed::<bool>("FaceDown").await;
    let mut claimed = false;
    // Without the service, or one that knows no such sensor, nothing is
    // asked of it again before it has a new owner.
    let mut refused = false;
    // Listened to only while claimed: other clients' claims change it too.
    let mut moves = None;
    let mut shakes = ShakeDetector::default();
    let mut shake_refused = false;
    loop {
        let shake = wanted.shake.load(Ordering::Acquire);
        if shake && moves.is_none() && !shake_refused {
            match sensors.call::<_, _, ()>("Claim", &("accel",)).await {
                Ok(()) => {
                    shakes = ShakeDetector::default();
                    moves = Some(
                        sensors
                            .receive_property_changed::<(f64, f64, f64)>("Acceleration")
                            .await,
                    );
                }
                Err(error) => {
                    debug!(%error, "no accelerometer to tell a shake");
                    shake_refused = true;
                }
            }
        } else if !shake && moves.take().is_some() {
            let _ = sensors.call::<_, _, ()>("Release", &("accel",)).await;
        }
        let face_down = wanted.face_down.load(Ordering::Acquire);
        if face_down && !claimed && !refused {
            match sensors.call::<_, _, ()>("Claim", &("face-down",)).await {
                Ok(()) => claimed = true,
                Err(error) => {
                    debug!(%error, "no face down detection");
                    refused = true;
                }
            }
        } else if !face_down && claimed {
            claimed = false;
            let _ = sensors.call::<_, _, ()>("Release", &("face-down",)).await;
            let _ = readings.send(Reading::FaceDown(false));
        }
        let question = wanted.question.swap(0, Ordering::AcqRel);
        if question != 0 {
            let covered = covered(&sensors).await;
            let _ = readings.send(Reading::Covered { question, covered });
            continue;
        }
        let service = future::or(
            async {
                Next::Owner(match owners.next().await {
                    None => None,
                    Some(owner) => Some(owner.is_some()),
                })
            },
            async {
                Next::FaceDown(match lying.next().await {
                    None => None,
                    Some(change) => Some(change.get().await.unwrap_or(false)),
                })
            },
        );
        let moved = async {
            match moves.as_mut() {
                Some(moves) => Next::Moved(match moves.next().await {
                    None => None,
                    Some(change) => change.get().await.ok(),
                }),
                None => future::pending().await,
            }
        };
        let changed = async {
            wanted.changed.wait().await;
            Next::Wanted
        };
        match future::or(changed, future::or(service, moved)).await {
            Next::Wanted => {}
            Next::FaceDown(Some(down)) => {
                if claimed {
                    let _ = readings.send(Reading::FaceDown(down));
                }
            }
            Next::Moved(Some(to)) => {
                if shakes.note(Instant::now(), to, shake_intensity()) {
                    let _ = readings.send(Reading::Shaken);
                }
            }
            Next::Owner(Some(present)) => {
                moves = None;
                shake_refused = !present;
                claimed = false;
                refused = !present;
                let _ = readings.send(Reading::FaceDown(false));
            }
            Next::Owner(None) | Next::FaceDown(None) | Next::Moved(None) => {
                return Err(zbus::Error::Failure("the system bus closed".into()));
            }
        }
    }
}

/// Runs the proximity sensor until it says something.
async fn covered(sensors: &zbus::Proxy<'_>) -> bool {
    let answer = async {
        let mut changes = sensors
            .receive_property_changed::<String>("Proximity")
            .await;
        if let Err(error) = sensors.call::<_, _, ()>("Claim", &("proximity",)).await {
            debug!(%error, "no proximity sensor to ask");
            return false;
        }
        while let Some(change) = changes.next().await {
            match change.get().await.as_deref() {
                Ok("near") => return true,
                Ok("far") => return false,
                _ => {}
            }
        }
        false
    };
    let covered = future::or(answer, async {
        async_io::Timer::after(GIVE_UP).await;
        false
    })
    .await;
    let _ = sensors.call::<_, _, ()>("Release", &("proximity",)).await;
    covered
}
