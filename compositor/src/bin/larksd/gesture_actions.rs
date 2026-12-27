//! EvolutionX's gestures that do what the user picked for them: three fingers
//! swiped down the screen (ThreeFingersSwipeListener) and a shake of the
//! phone (ShakeGestureUtils). The settings live in the document's `gestures`
//! section, as numbers of its hardware_keys_action_values.

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicU8, Ordering};
use std::time::{Duration, Instant};

use serde_json::{Map, Value};

/// What a gesture does. The shell does whatever is not larksd's own.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Action {
    Camera,
    ScreenOff,
    Screenshot,
    PartialScreenshot,
    Torch,
    /// Recent apps, last app, kill app, play or pause, volume panel.
    Shell(u8),
}

impl Action {
    fn of(number: u8) -> Option<Self> {
        Some(match number {
            6 => Self::Camera,
            7 => Self::ScreenOff,
            12 => Self::Screenshot,
            13 => Self::PartialScreenshot,
            15 => Self::Torch,
            2 | 8 | 10 | 11 | 16 => Self::Shell(number),
            _ => return None,
        })
    }
}

static SWIPE: AtomicU8 = AtomicU8::new(0);
/// The shake's action, 0 while shaking does nothing.
static SHAKE: AtomicU8 = AtomicU8::new(0);
static SHAKE_INTENSITY: AtomicU8 = AtomicU8::new(DEFAULT_INTENSITY);
const DEFAULT_INTENSITY: u8 = 3;

/// Takes the settings as they are now.
pub(crate) fn follow(document: &Map<String, Value>) {
    let gestures = document.get("gestures");
    let number = |key: &str, least: u8, most: u8, default: u8| {
        gestures
            .and_then(|gestures| gestures.get(key))
            .and_then(Value::as_u64)
            .and_then(|number| u8::try_from(number).ok())
            .map_or(default, |number| number.clamp(least, most))
    };
    let shakes = gestures
        .and_then(|gestures| gestures.get("shake"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let shake = if shakes { number("shakeAction", 0, 16, 0) } else { 0 };
    SWIPE.store(number("threeFingerSwipe", 0, 16, 0), Ordering::Relaxed);
    SHAKE.store(shake, Ordering::Relaxed);
    SHAKE_INTENSITY.store(
        number("shakeIntensity", 1, 12, DEFAULT_INTENSITY),
        Ordering::Relaxed,
    );
}

pub(crate) fn swipe_action() -> Option<Action> {
    Action::of(SWIPE.load(Ordering::Relaxed))
}

pub(crate) fn shake_action() -> Option<Action> {
    Action::of(SHAKE.load(Ordering::Relaxed))
}

pub(crate) fn shake_intensity() -> u8 {
    SHAKE_INTENSITY.load(Ordering::Relaxed)
}

/// Tells a shake from the accelerometer's readings, in m/s².
#[derive(Debug, Default)]
pub(crate) struct ShakeDetector {
    last: Option<(Instant, (f64, f64, f64))>,
    shaken: Option<Instant>,
}

impl ShakeDetector {
    const AGAIN_AFTER: Duration = Duration::from_secs(1);

    pub(crate) fn note(&mut self, now: Instant, to: (f64, f64, f64), intensity: u8) -> bool {
        let Some((then, from)) = self.last else {
            self.last = Some((now, to));
            return false;
        };
        let intensity = f64::from(intensity);
        let passed = now.duration_since(then).as_secs_f64() * 1000.0;
        if passed < intensity * 14.0 {
            return false;
        }
        self.last = Some((now, to));
        let (x, y, z) = (to.0 - from.0, to.1 - from.1, to.2 - from.2);
        let speed = (x * x + y * y + z * z).sqrt() * 1000.0 / passed;
        if speed < intensity * 100.0
            || self
                .shaken
                .is_some_and(|shaken| now.duration_since(shaken) < Self::AGAIN_AFTER)
        {
            return false;
        }
        self.shaken = Some(now);
        true
    }
}

/// A finger on the phone's screen, as (x, y) in dp.
#[derive(Clone, Copy, Debug)]
pub(crate) enum Touch {
    Down(i32, (f64, f64)),
    Motion(i32, (f64, f64)),
    /// Lifted, or taken away by the panel.
    Up(i32),
    Frame,
}

/// What becomes of a touch.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) enum Verdict {
    Pass,
    /// The gesture begins: the fingers already down, these slots, are taken
    /// from whatever they touched.
    Claim(Vec<i32>),
    /// It is the gesture's.
    Take,
    /// As [`Self::Take`], and the swipe is complete.
    Swiped,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
enum Phase {
    #[default]
    Watching,
    /// Not this gesture, until every finger is up.
    Not,
    Following,
    /// Swiped, or given up: the fingers stay the gesture's until all are up.
    Over,
}

/// Follows the fingers on the phone's screen for a swipe with three.
#[derive(Debug, Default)]
pub(crate) struct ThreeFingers {
    phase: Phase,
    began: Option<Instant>,
    /// Where each finger is, and where it was when the third came down.
    fingers: BTreeMap<i32, ((f64, f64), f64)>,
}

impl ThreeFingers {
    /// Between the first finger and the third.
    const TOGETHER: Duration = Duration::from_millis(500);
    /// Nor may a finger start this near the bottom.
    const STEP_DP: f64 = 50.0;
    const SPREAD_DP: f64 = 150.0;

    /// `wanted` is asked once, as the third finger comes down. `size` is the
    /// screen's, in dp.
    pub(crate) fn note(
        &mut self,
        touch: Touch,
        now: Instant,
        size: (f64, f64),
        wanted: impl FnOnce() -> bool,
    ) -> Verdict {
        match touch {
            Touch::Frame => {}
            Touch::Down(slot, at) => {
                if self.fingers.is_empty() {
                    self.phase = Phase::Watching;
                    self.began = Some(now);
                }
                self.fingers.insert(slot, (at, at.1));
                if self.phase == Phase::Watching && self.fingers.len() == 3 {
                    if !(self.begins(now, size) && wanted()) {
                        self.phase = Phase::Not;
                        return Verdict::Pass;
                    }
                    self.phase = Phase::Following;
                    for finger in self.fingers.values_mut() {
                        finger.1 = finger.0.1;
                    }
                    let others = self.fingers.keys().copied().filter(|other| *other != slot);
                    return Verdict::Claim(others.collect());
                }
                if self.phase == Phase::Following {
                    self.phase = Phase::Over;
                }
            }
            Touch::Motion(slot, at) => {
                if let Some(finger) = self.fingers.get_mut(&slot) {
                    finger.0 = at;
                }
                let moved: f64 = self.fingers.values().map(|(at, from)| at.1 - from).sum();
                if self.phase == Phase::Following && moved >= 3.0 * Self::STEP_DP {
                    self.phase = Phase::Over;
                    return Verdict::Swiped;
                }
            }
            Touch::Up(slot) => {
                self.fingers.remove(&slot);
                if self.phase == Phase::Following {
                    self.phase = Phase::Over;
                }
            }
        }
        if matches!(self.phase, Phase::Following | Phase::Over) {
            // The last finger's frame passes: nothing follows it.
            if self.fingers.is_empty() && matches!(touch, Touch::Frame) {
                self.phase = Phase::Watching;
            }
            Verdict::Take
        } else {
            Verdict::Pass
        }
    }

    fn begins(&self, now: Instant, (width, height): (f64, f64)) -> bool {
        let together = self
            .began
            .is_some_and(|began| now.duration_since(began) <= Self::TOGETHER);
        let range = |of: fn(&(f64, f64)) -> f64| {
            self.fingers
                .values()
                .map(|(at, _)| of(at))
                .fold((f64::MAX, f64::MIN), |(least, most), at| {
                    (least.min(at), most.max(at))
                })
        };
        let ((left, right), (top, bottom)) = (range(|at| at.0), range(|at| at.1));
        together
            && bottom <= height - Self::STEP_DP
            && bottom - top <= Self::SPREAD_DP
            && right - left <= width.min(height)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const SIZE: (f64, f64) = (415.0, 919.0);

    fn three(fingers: &mut ThreeFingers, start: Instant, wanted: bool) -> Verdict {
        for slot in 0..2 {
            let touch = Touch::Down(slot, (100.0 * f64::from(slot), 200.0));
            assert_eq!(fingers.note(touch, start, SIZE, || panic!("too early")), Verdict::Pass);
        }
        fingers.note(Touch::Down(2, (200.0, 210.0)), start, SIZE, || wanted)
    }

    fn moved(fingers: &mut ThreeFingers, slot: i32, y: f64) -> Verdict {
        fingers.note(Touch::Motion(slot, (0.0, y)), Instant::now(), SIZE, || false)
    }

    #[test]
    fn three_fingers_down_the_screen_swipe_once_and_belong_to_the_gesture() {
        let (mut fingers, start) = (ThreeFingers::default(), Instant::now());
        assert_eq!(three(&mut fingers, start, true), Verdict::Claim(vec![0, 1]));
        assert_eq!(moved(&mut fingers, 0, 260.0), Verdict::Take);
        assert_eq!(moved(&mut fingers, 1, 260.0), Verdict::Take);
        assert_eq!(moved(&mut fingers, 2, 241.0), Verdict::Swiped);
        assert_eq!(moved(&mut fingers, 2, 400.0), Verdict::Take);
        for slot in 0..3 {
            assert_eq!(fingers.note(Touch::Up(slot), start, SIZE, || false), Verdict::Take);
        }
        assert_eq!(fingers.note(Touch::Frame, start, SIZE, || false), Verdict::Take);
        assert_eq!(three(&mut fingers, start, true), Verdict::Claim(vec![0, 1]));
    }

    #[test]
    fn a_new_touch_passes_even_without_a_frame_after_the_gesture() {
        let (mut fingers, start) = (ThreeFingers::default(), Instant::now());
        three(&mut fingers, start, true);
        for slot in 0..3 {
            fingers.note(Touch::Up(slot), start, SIZE, || false);
        }
        let down = Touch::Down(0, (5.0, 5.0));
        assert_eq!(fingers.note(down, start, SIZE, || false), Verdict::Pass);
    }

    #[test]
    fn a_lifted_or_fourth_finger_ends_it_and_the_rest_stay_taken() {
        let start = Instant::now();
        for touch in [Touch::Up(0), Touch::Down(3, (50.0, 200.0))] {
            let mut fingers = ThreeFingers::default();
            three(&mut fingers, start, true);
            assert_eq!(fingers.note(touch, start, SIZE, || false), Verdict::Take);
            assert_eq!(moved(&mut fingers, 1, 900.0), Verdict::Take);
        }
    }

    #[test]
    fn slow_spread_low_or_unwanted_fingers_go_where_they_touch() {
        let start = Instant::now();
        let third = |at: (f64, f64), late: u64| {
            let mut fingers = ThreeFingers::default();
            fingers.note(Touch::Down(0, (0.0, 200.0)), start, SIZE, || true);
            fingers.note(Touch::Down(1, (90.0, 200.0)), start, SIZE, || true);
            let now = start + Duration::from_millis(late);
            fingers.note(Touch::Down(2, at), now, SIZE, || true)
        };
        assert_eq!(third((200.0, 340.0), 400), Verdict::Claim(vec![0, 1]));
        assert_eq!(third((200.0, 200.0), 501), Verdict::Pass);
        assert_eq!(third((200.0, 360.0), 0), Verdict::Pass);
        assert_eq!(third((200.0, 880.0), 0), Verdict::Pass);
        let mut fingers = ThreeFingers::default();
        assert_eq!(three(&mut fingers, start, false), Verdict::Pass);
        assert_eq!(moved(&mut fingers, 0, 900.0), Verdict::Pass);
    }

    #[test]
    fn a_shake_is_a_fast_change_and_counts_once_a_second() {
        let (mut detector, start) = (ShakeDetector::default(), Instant::now());
        let mut at = |ms: u64, x: f64| {
            detector.note(start + Duration::from_millis(ms), (x, 0.0, 9.8), 3)
        };
        assert!(!at(0, 0.0));
        // Too soon after the last reading to count.
        assert!(!at(33, 40.0));
        // 15 m/s² in 66 ms is 227 a second, 25 is 379.
        assert!(!at(66, 15.0));
        assert!(at(132, -10.0));
        assert!(!at(198, 30.0));
        assert!(at(1200, -300.0));
    }

    #[test]
    fn the_settings_choose_the_actions() {
        let document = serde_json::json!({"gestures": {
            "threeFingerSwipe": 12, "shakeAction": 15, "shakeIntensity": 90}});
        follow(document.as_object().unwrap());
        assert_eq!(swipe_action(), Some(Action::Screenshot));
        assert_eq!(shake_action(), None);
        assert_eq!(shake_intensity(), 12);
        let document = serde_json::json!({"gestures": {"shake": true, "shakeAction": 15}});
        follow(document.as_object().unwrap());
        assert_eq!(swipe_action(), None);
        assert_eq!(shake_action(), Some(Action::Torch));
        assert_eq!(shake_intensity(), 3);
        follow(&Map::new());
        assert_eq!(Action::of(3), None);
        assert_eq!(Action::of(8), Some(Action::Shell(8)));
    }
}
