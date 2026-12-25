//! How many frames a window has drawn, and how far apart, for the shell's stats over a game.
//! Nothing is counted until the shell asks; it asks about one window, again
//! and again, and the last one asked about is the one counted.

use std::collections::{HashMap, VecDeque};
use std::sync::Mutex;
use std::time::{Duration, Instant};

pub(crate) const CHANNEL: &str = "larks/window_frames";

/// The shell stopped asking.
const FORGOTTEN: Duration = Duration::from_secs(5);

/// More than are drawn between two questions.
const KEPT: usize = 512;

static COUNTED: Mutex<Option<Counter>> = Mutex::new(None);

#[derive(Debug)]
struct Counter {
    window: u64,
    asked: Instant,
    /// By surface: a window's parts may each draw at their own pace.
    surfaces: HashMap<u64, Drawn>,
}

#[derive(Debug, Default)]
struct Drawn {
    frames: u64,
    last: Option<Instant>,
    /// Between the frames since the last question, in tenths of a ms.
    gaps: VecDeque<u16>,
}

impl Drawn {
    fn frame(&mut self, now: Instant) {
        self.frames += 1;
        if let Some(last) = self.last.replace(now) {
            let gap = now.saturating_duration_since(last).as_micros() / 100;
            if self.gaps.len() == KEPT {
                self.gaps.pop_front();
            }
            self.gaps.push_back(gap.try_into().unwrap_or(u16::MAX));
        }
    }
}

impl Counter {
    fn new(window: u64, now: Instant) -> Self {
        Self {
            window,
            asked: now,
            surfaces: HashMap::new(),
        }
    }

    /// The busiest surface's: the others are a toolbar or a border.
    fn take(&mut self) -> (u64, Vec<u16>) {
        self.surfaces
            .values_mut()
            .max_by_key(|drawn| drawn.frames)
            .map(|drawn| (drawn.frames, drawn.gaps.drain(..).collect()))
            .unwrap_or_default()
    }
}

fn drew(counted: &mut Option<Counter>, window: u64, surface: u64, now: Instant) {
    let Some(counter) = counted else { return };
    if now.saturating_duration_since(counter.asked) > FORGOTTEN {
        *counted = None;
    } else if counter.window == window {
        counter.surfaces.entry(surface).or_default().frame(now);
    }
}

fn ask(counted: &mut Option<Counter>, window: u64, now: Instant) -> (u64, Vec<u16>) {
    match counted {
        Some(counter) if counter.window == window => {
            counter.asked = now;
            counter.take()
        }
        _ => {
            *counted = Some(Counter::new(window, now));
            (0, Vec::new())
        }
    }
}

/// `surface` of `window` has a new buffer.
pub(crate) fn note(window: u64, surface: u64) {
    let mut counted = COUNTED.lock().unwrap_or_else(|p| p.into_inner());
    if counted.is_some() {
        drew(&mut counted, window, surface, Instant::now());
    }
}

/// The shell's question: a window's id, answered with its frames so far and
/// then the gaps between the new ones, all little-endian. Nothing for a malformed one.
pub(crate) fn answer(packet: &[u8]) -> Vec<u8> {
    let Ok(window) = packet.try_into().map(u64::from_le_bytes) else {
        return Vec::new();
    };
    let mut counted = COUNTED.lock().unwrap_or_else(|p| p.into_inner());
    let (frames, gaps) = ask(&mut counted, window, Instant::now());
    let mut answer = frames.to_le_bytes().to_vec();
    answer.extend(gaps.into_iter().flat_map(u16::to_le_bytes));
    answer
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_the_busiest_surface_of_the_window_asked_about() {
        let now = Instant::now();
        let mut counted = None;
        drew(&mut counted, 7, 1, now);
        assert_eq!(ask(&mut counted, 7, now).0, 0);
        for _ in 0..3 {
            drew(&mut counted, 7, 1, now);
        }
        drew(&mut counted, 7, 2, now);
        drew(&mut counted, 8, 3, now);
        assert_eq!(ask(&mut counted, 7, now), (3, vec![0, 0]));
        // Another game starts from nothing.
        assert_eq!(ask(&mut counted, 8, now).0, 0);
        drew(&mut counted, 7, 1, now);
        assert_eq!(ask(&mut counted, 8, now).0, 0);
    }

    #[test]
    fn tells_each_gap_once() {
        let start = Instant::now();
        let at = |ms: f64| start + Duration::from_secs_f64(ms / 1000.0);
        let mut counted = None;
        ask(&mut counted, 7, start);
        for ms in [0.0, 16.7, 33.4] {
            drew(&mut counted, 7, 1, at(ms));
        }
        assert_eq!(ask(&mut counted, 7, at(34.0)), (3, vec![167, 167]));
        // The gap across two questions counts too.
        drew(&mut counted, 7, 1, at(50.1));
        assert_eq!(ask(&mut counted, 7, at(51.0)), (4, vec![167]));
        for frame in 0..KEPT + 9 {
            drew(&mut counted, 7, 1, at(60.0 + frame as f64));
        }
        assert_eq!(ask(&mut counted, 7, at(600.0)).1.len(), KEPT);
    }

    #[test]
    fn stops_counting_when_no_one_asks() {
        let now = Instant::now();
        let mut counted = None;
        ask(&mut counted, 7, now);
        drew(&mut counted, 7, 1, now + FORGOTTEN + Duration::from_millis(1));
        assert!(counted.is_none());
    }

    #[test]
    fn a_malformed_question_gets_no_answer() {
        assert!(answer(&[1, 2, 3]).is_empty());
    }
}
