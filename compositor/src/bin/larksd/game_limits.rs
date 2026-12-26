//! What the shell holds its games to: a frame rate, and a share of the
//! screen's resolution. The shell knows which windows are games and what the
//! owner chose for each; it sends the whole list whenever that changes.

use std::collections::HashSet;
use std::sync::{Mutex, PoisonError};
use std::time::{Duration, Instant};

pub(crate) const CHANNEL: &str = "larks/game_limits";

/// Window, resolution, frame rate; little-endian.
const ENTRY: usize = 8 + 1 + 2;
/// The lowest resolution a game may be given.
const LOWEST_PERCENT: u8 = 25;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Limit {
    /// 0 for a Steam game that is running or about to: its windows are X11's,
    /// whose resolution must be in place before the first one shows.
    pub(crate) window: u64,
    /// Of the screen's width and height.
    pub(crate) percent: u8,
    /// Frames per second; 0 for no limit.
    pub(crate) fps: u16,
}

static PENDING: Mutex<Option<Vec<Limit>>> = Mutex::new(None);
/// The games among the windows, for the renderer.
static GAMES: Mutex<Option<HashSet<u64>>> = Mutex::new(None);

fn parse(packet: &[u8]) -> Option<Vec<Limit>> {
    if packet.len() % ENTRY != 0 {
        return None;
    }
    packet
        .chunks_exact(ENTRY)
        .map(|entry| {
            let percent = entry[8];
            (LOWEST_PERCENT..=100).contains(&percent).then(|| Limit {
                window: u64::from_le_bytes(entry[..8].try_into().unwrap()),
                percent,
                fps: u16::from_le_bytes([entry[9], entry[10]]),
            })
        })
        .collect()
}

/// The shell's list. A malformed one changes nothing.
pub(crate) fn publish(packet: &[u8]) {
    let Some(limits) = parse(packet) else {
        tracing::warn!(bytes = packet.len(), "rejected malformed game limits");
        return;
    };
    *PENDING.lock().unwrap_or_else(PoisonError::into_inner) = Some(limits);
    crate::loop_wake::wake();
}

/// A new list since the last turn.
pub(crate) fn take() -> Option<Vec<Limit>> {
    let limits = PENDING
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .take()?;
    let games = limits.iter().map(|limit| limit.window).collect();
    *GAMES.lock().unwrap_or_else(PoisonError::into_inner) = Some(games);
    Some(limits)
}

/// Whether the shell calls `window` a game.
pub(crate) fn is_game(window: u64) -> bool {
    GAMES
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .as_ref()
        .is_some_and(|games| games.contains(&window))
}

/// Lets a window draw no more often than its limit.
#[derive(Debug)]
pub(crate) struct Pacer {
    period: Duration,
    next: Option<Instant>,
}

impl Pacer {
    pub(crate) fn new(fps: u16) -> Option<Self> {
        (fps > 0).then(|| Self {
            period: Duration::from_secs(1) / u32::from(fps),
            next: None,
        })
    }

    pub(crate) fn period(&self) -> Duration {
        self.period
    }

    /// Whether the output frame at `now` is one the window draws; the next
    /// one is `interval` away. Its frames fall on the output frame nearest to
    /// where an even pace puts them, so the rate holds on average even where
    /// the output's is no multiple of it.
    pub(crate) fn draws(&mut self, now: Instant, interval: Duration) -> bool {
        let Some(next) = self.next else {
            self.next = Some(now + self.period);
            return true;
        };
        if now + interval / 2 < next {
            return false;
        }
        // Late by more than a frame: it draws slower than its limit, and does
        // not get to catch up.
        self.next = Some(if now > next + self.period {
            now + self.period
        } else {
            next + self.period
        });
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(window: u64, percent: u8, fps: u16) -> Vec<u8> {
        let mut entry = window.to_le_bytes().to_vec();
        entry.push(percent);
        entry.extend(fps.to_le_bytes());
        entry
    }

    #[test]
    fn reads_whole_lists_only() {
        let packet = [entry(7, 50, 60), entry(0, 100, 0)].concat();
        assert_eq!(
            parse(&packet).unwrap(),
            [
                Limit {
                    window: 7,
                    percent: 50,
                    fps: 60
                },
                Limit {
                    window: 0,
                    percent: 100,
                    fps: 0
                },
            ]
        );
        assert_eq!(parse(&[]), Some(Vec::new()));
        assert_eq!(parse(&packet[1..]), None);
        assert_eq!(parse(&entry(7, 0, 60)), None);
        assert_eq!(parse(&entry(7, 101, 60)), None);
    }

    /// Frames drawn in ten seconds of an output at `hz`, and the longest and
    /// shortest wait between two in output frames.
    fn run(hz: u32, fps: u16) -> (usize, u32, u32) {
        let interval = Duration::from_secs(1) / hz;
        let start = Instant::now();
        let mut pacer = Pacer::new(fps).unwrap();
        let drawn = (0..hz * 10)
            .filter(|frame| pacer.draws(start + interval * *frame, interval))
            .collect::<Vec<_>>();
        let gaps = drawn.windows(2).map(|pair| pair[1] - pair[0]);
        (
            drawn.len(),
            gaps.clone().max().unwrap(),
            gaps.min().unwrap(),
        )
    }

    #[test]
    fn holds_each_rate_evenly() {
        for (fps, every) in [(72, 2), (48, 3), (36, 4)] {
            let (drawn, longest, shortest) = run(144, fps);
            assert!(drawn.abs_diff(usize::from(fps) * 10) <= 1, "{fps}: {drawn}");
            assert_eq!((longest, shortest), (every, every), "{fps}");
        }
        for (hz, fps) in [(144, 60), (120, 48), (90, 60)] {
            let (drawn, longest, shortest) = run(hz, fps);
            assert!(drawn.abs_diff(usize::from(fps) * 10) <= 2, "{fps}: {drawn}");
            assert!(longest - shortest <= 1, "{hz}/{fps}");
        }
        // No faster than the screen.
        assert_eq!(run(60, 72).0, 600);
    }

    #[test]
    fn a_slow_game_does_not_catch_up() {
        let start = Instant::now();
        let interval = Duration::from_millis(10);
        let mut pacer = Pacer::new(50).unwrap();
        assert!(pacer.draws(start, interval));
        let late = start + Duration::from_secs(1);
        assert!(pacer.draws(late, interval));
        assert!(!pacer.draws(late + interval, interval));
        assert!(pacer.draws(late + interval * 2, interval));
        assert!(Pacer::new(0).is_none());
    }
}
