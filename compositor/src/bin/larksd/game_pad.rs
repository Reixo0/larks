//! What a controller asks the shell for: Guide let go alone, and Guide with
//! B. The gamepad watcher feeds the buttons in from its own thread; the event
//! loop takes the requests and hands them to the shell, which knows whether a
//! game is in front and whose Guide is.

use std::sync::atomic::{AtomicU8, Ordering};

use crate::wire::ShellAction;

/// `BTN_EAST`: B on an Xbox pad, circle on a PlayStation one.
const BTN_EAST: u16 = 0x131;
const BTN_MODE: u16 = 0x13c;

const GUIDE: u8 = 1 << 0;
const GUIDE_B: u8 = 1 << 1;

static PENDING: AtomicU8 = AtomicU8::new(0);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Request {
    Guide,
    GuideB,
}

/// One pad's Guide button.
#[derive(Debug, Default)]
pub(crate) struct Chord {
    held: bool,
    /// Another button went down since Guide did: it is no press of its own.
    used: bool,
}

impl Chord {
    pub(crate) fn key(&mut self, code: u16, value: i32) -> Option<Request> {
        match (code, value) {
            (BTN_MODE, 1) => {
                self.held = true;
                self.used = false;
                None
            }
            (BTN_MODE, 0) => {
                let alone = self.held && !self.used;
                self.held = false;
                alone.then_some(Request::Guide)
            }
            (_, 1) if self.held => {
                let first = !std::mem::replace(&mut self.used, true);
                (first && code == BTN_EAST).then_some(Request::GuideB)
            }
            _ => None,
        }
    }
}

/// From the watcher's thread.
pub(crate) fn publish(request: Request) {
    PENDING.fetch_or(
        match request {
            Request::Guide => GUIDE,
            Request::GuideB => GUIDE_B,
        },
        Ordering::Relaxed,
    );
    crate::loop_wake::wake();
}

/// What was asked for since the last turn.
pub(crate) fn take() -> impl Iterator<Item = ShellAction> {
    let pending = PENDING.swap(0, Ordering::Relaxed);
    [
        (GUIDE, ShellAction::GameGuide),
        (GUIDE_B, ShellAction::GameMenu),
    ]
    .into_iter()
    .filter_map(move |(bit, action)| (pending & bit != 0).then_some(action))
}

#[cfg(test)]
mod tests {
    use super::*;

    const BTN_SOUTH: u16 = 0x130;

    #[test]
    fn guide_alone_counts_when_it_is_let_go() {
        let mut pad = Chord::default();
        assert_eq!(pad.key(BTN_MODE, 1), None);
        assert_eq!(pad.key(BTN_MODE, 2), None, "a repeat is no press");
        assert_eq!(pad.key(BTN_MODE, 0), Some(Request::Guide));
        assert_eq!(pad.key(BTN_MODE, 0), None);
    }

    #[test]
    fn guide_with_b_counts_once_and_not_as_guide() {
        let mut pad = Chord::default();
        pad.key(BTN_MODE, 1);
        assert_eq!(pad.key(BTN_EAST, 1), Some(Request::GuideB));
        assert_eq!(pad.key(BTN_EAST, 0), None);
        assert_eq!(pad.key(BTN_EAST, 1), None);
        assert_eq!(pad.key(BTN_MODE, 0), None);
    }

    #[test]
    fn other_chords_and_plain_b_are_left_alone() {
        let mut pad = Chord::default();
        assert_eq!(pad.key(BTN_EAST, 1), None);
        pad.key(BTN_MODE, 1);
        assert_eq!(pad.key(BTN_SOUTH, 1), None, "Steam's quick access menu");
        assert_eq!(pad.key(BTN_EAST, 1), None);
        assert_eq!(pad.key(BTN_MODE, 0), None);
    }
}
