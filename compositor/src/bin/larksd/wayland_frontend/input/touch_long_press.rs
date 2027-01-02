//! Compositor-level long-press right-click for Linux apps that bind `wl_touch`.
//!
//! Clients without `wl_touch` (such as bare terminals) are handled by
//! `touch_pointer.rs`. Most Linux Wayland/Xwayland apps (GTK, Qt, Firefox,
//! Steam, Dolphin, Electron) do bind `wl_touch`, so they receive native touch
//! events for taps, scrolling, and multi-touch, but many lack a touch
//! right-click gesture. Holding a single finger still for [`LONG_PRESS_DELAY`]
//! cancels the in-flight `wl_touch` sequence and delivers a pointer right-click
//! (`BTN_RIGHT`) at that spot.

use std::collections::HashSet;
use std::time::Duration;

use smithay::reexports::calloop::RegistrationToken;
use smithay::utils::{Logical, Point};

/// How long a single finger must stay still before triggering right-click.
pub(in super::super) const LONG_PRESS_DELAY: Duration = Duration::from_millis(500);

/// Movement beyond this logical distance cancels the pending long-press so
/// native touch scrolling/dragging proceeds untouched.
pub(in super::super) const LONG_PRESS_SLOP: f64 = 10.0;

/// Whether a `wl_touch`-capable client should get compositor long-press
/// right-click. Excludes Android (`larksdroid-wayland`), Larks's own GPUI apps
/// (which handle touch long-press natively, e.g. Calls keypad and Files), and
/// Steam games (`steam_app_*` / `gamescope`). Steam itself (`steam`) and
/// emulators like Dolphin (`dolphin-emu`) are included.
pub(in super::super) fn allows_long_press_right_click(
    app_id: Option<&str>,
    client_comm: Option<&str>,
) -> bool {
    if let Some(comm) = client_comm
        && (comm.starts_with("larksdroid-wayl") || comm.starts_with("droidloom-wayl"))
    {
        return false;
    }
    if let Some(id) = app_id {
        let lower = id.trim().to_ascii_lowercase();
        if lower.starts_with("org.larks.")
            || lower.starts_with("steam_app_")
            || lower == "gamescope"
        {
            return false;
        }
    }
    true
}

#[derive(Debug)]
struct PendingHold {
    slot: i32,
    start: Point<f64, Logical>,
    last: Point<f64, Logical>,
    generation: u64,
    token: Option<RegistrationToken>,
}

#[derive(Debug, Default)]
pub(in super::super) struct TouchLongPress {
    pending: Option<PendingHold>,
    next_generation: u64,
    /// Touch slots whose long-press already fired while the finger is still
    /// down; further motion/up/cancel for these slots is swallowed.
    consumed: HashSet<i32>,
}

impl TouchLongPress {
    /// Arms a new pending long-press for `slot` at `position`, returning its
    /// generation and any previous timer token that the caller should remove.
    pub(in super::super) fn arm(
        &mut self,
        slot: i32,
        position: Point<f64, Logical>,
    ) -> (u64, Option<RegistrationToken>) {
        let old = self.disarm();
        self.next_generation = self.next_generation.wrapping_add(1);
        let generation = self.next_generation;
        self.pending = Some(PendingHold {
            slot,
            start: position,
            last: position,
            generation,
            token: None,
        });
        (generation, old)
    }

    /// Stores the scheduled timer token if `generation` is still active;
    /// otherwise returns the token so the caller can remove it immediately.
    pub(in super::super) fn set_token(
        &mut self,
        generation: u64,
        token: RegistrationToken,
    ) -> Option<RegistrationToken> {
        if let Some(pending) = self.pending.as_mut()
            && pending.generation == generation
        {
            pending.token = Some(token);
            None
        } else {
            Some(token)
        }
    }

    /// Tracks finger motion. If `slot` moves past [`LONG_PRESS_SLOP`], disarms
    /// the pending hold and returns its timer token for removal.
    pub(in super::super) fn motion(
        &mut self,
        slot: i32,
        position: Point<f64, Logical>,
    ) -> Option<RegistrationToken> {
        let exceeds = self.pending.as_ref().is_some_and(|pending| {
            pending.slot == slot && {
                let moved = position - pending.start;
                moved.x.hypot(moved.y) > LONG_PRESS_SLOP
            }
        });
        if exceeds {
            return self.disarm();
        }
        if let Some(pending) = self.pending.as_mut()
            && pending.slot == slot
        {
            pending.last = position;
        }
        None
    }

    /// Cancels any pending long-press, returning its timer token for removal.
    pub(in super::super) fn disarm(&mut self) -> Option<RegistrationToken> {
        self.pending.take().and_then(|pending| pending.token)
    }

    /// Fires the pending long-press if `generation` is still current. Marks
    /// the slot consumed and returns `(slot, position)`.
    pub(in super::super) fn fire(&mut self, generation: u64) -> Option<(i32, Point<f64, Logical>)> {
        let matches = self
            .pending
            .as_ref()
            .is_some_and(|pending| pending.generation == generation);
        if !matches {
            return None;
        }
        let pending = self.pending.take()?;
        self.consumed.insert(pending.slot);
        Some((pending.slot, pending.last))
    }

    pub(in super::super) fn is_consumed(&self, slot: i32) -> bool {
        self.consumed.contains(&slot)
    }

    pub(in super::super) fn release_consumed(&mut self, slot: i32) -> bool {
        self.consumed.remove(&slot)
    }

    /// Clears all pending and consumed state (e.g. on touch cancel / reset).
    pub(in super::super) fn reset(&mut self) -> Option<RegistrationToken> {
        self.consumed.clear();
        self.disarm()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(x: f64, y: f64) -> Point<f64, Logical> {
        Point::from((x, y))
    }

    #[test]
    fn policy_allows_linux_apps_and_excludes_android_larks_and_steam_games() {
        assert!(allows_long_press_right_click(
            Some("firefox"),
            Some("firefox")
        ));
        assert!(allows_long_press_right_click(
            Some("steam"),
            Some("Xwayland")
        ));
        assert!(allows_long_press_right_click(
            Some("dolphin-emu"),
            Some("dolphin-emu")
        ));
        assert!(allows_long_press_right_click(None, Some("code")));

        assert!(!allows_long_press_right_click(
            Some("com.supercell.brawlstars"),
            Some("larksdroid-wayl")
        ));
        assert!(!allows_long_press_right_click(
            Some("com.whatsapp"),
            Some("droidloom-wayl")
        ));
        assert!(!allows_long_press_right_click(
            Some("org.larks.Calls"),
            Some("larks-calls")
        ));
        assert!(!allows_long_press_right_click(
            Some("org.larks.Files"),
            Some("larks-files")
        ));
        assert!(!allows_long_press_right_click(
            Some("steam_app_504230"),
            Some("Xwayland")
        ));
        assert!(!allows_long_press_right_click(
            Some("gamescope"),
            Some("gamescope")
        ));
    }

    #[test]
    fn hold_within_slop_fires_and_consumes_until_release() {
        let mut lp = TouchLongPress::default();
        let (generation, _) = lp.arm(0, at(100.0, 200.0));
        assert!(lp.motion(0, at(104.0, 205.0)).is_none());
        assert_eq!(lp.fire(generation), Some((0, at(104.0, 205.0))));
        assert!(lp.is_consumed(0));
        assert!(lp.release_consumed(0));
        assert!(!lp.is_consumed(0));
    }

    #[test]
    fn moving_past_slop_cancels_pending_hold() {
        let mut lp = TouchLongPress::default();
        let (generation, _) = lp.arm(0, at(100.0, 200.0));
        let _ = lp.motion(0, at(115.0, 200.0));
        assert_eq!(lp.fire(generation), None);
        assert!(!lp.is_consumed(0));
    }

    #[test]
    fn disarm_or_stale_generation_does_not_fire() {
        let mut lp = TouchLongPress::default();
        let (gen1, _) = lp.arm(0, at(10.0, 10.0));
        let (gen2, _) = lp.arm(1, at(20.0, 20.0));
        assert_eq!(lp.fire(gen1), None);
        let _ = lp.disarm();
        assert_eq!(lp.fire(gen2), None);
    }

    #[test]
    fn reset_clears_pending_and_consumed() {
        let mut lp = TouchLongPress::default();
        let (generation, _) = lp.arm(0, at(10.0, 10.0));
        assert!(lp.fire(generation).is_some());
        assert!(lp.is_consumed(0));
        let _ = lp.reset();
        assert!(!lp.is_consumed(0));
    }
}
