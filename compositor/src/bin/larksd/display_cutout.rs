//! The phone's `display.cutout` setting: Android's display cutout emulation,
//! which decides how tall the shell's status bar is and so how much of the
//! top a phone window leaves free. The shell paints the cutout.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, PoisonError};

/// The status bar's height in tenths of a dp, portrait then landscape.
/// larks_flutter_sdk's display_cutout.dart has the same table.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Cutout([u16; 2]);

impl Cutout {
    pub(super) const NONE: Self = Self([277; 2]);

    fn named(name: &str) -> Self {
        Self(match name {
            "corner" | "double" | "tall" | "wide" | "notchbarkiller" | "notchbarkillerleft" => {
                [480, 280]
            }
            "hole" => [465, 280],
            "waterfall" => [280, 480],
            "hide" => [280, 280],
            _ => return Self::NONE,
        })
    }

    /// The status bar's height on a screen this many pixels large.
    pub(super) fn status_px(self, width: i32, height: i32) -> i32 {
        // The short side in dp: 1216 pixels at 468 dpi.
        const SHORT_DP: f64 = 1216.0 * 160.0 / 468.0;
        let dp = self.status_dp(width > height);
        (dp * f64::from(width.min(height)) / SHORT_DP).round() as i32
    }

    pub(super) fn status_dp(self, landscape: bool) -> f64 {
        f64::from(self.0[usize::from(landscape)]) / 10.0
    }
}

static CURRENT: Mutex<Cutout> = Mutex::new(Cutout::NONE);
/// It changed since the windows were last given their sizes.
static CHANGED: AtomicBool = AtomicBool::new(false);

pub(super) fn follow(document: &serde_json::Map<String, serde_json::Value>) {
    let cutout = document
        .get("display")
        .and_then(|display| display.get("cutout"))
        .and_then(serde_json::Value::as_str)
        .map_or(Cutout::NONE, Cutout::named);
    let mut current = CURRENT.lock().unwrap_or_else(PoisonError::into_inner);
    if *current != cutout {
        *current = cutout;
        CHANGED.store(true, Ordering::Release);
    }
}

pub(super) fn current() -> Cutout {
    *CURRENT.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Whether the windows need new sizes; asked once a frame.
#[cfg(feature = "flutter")]
pub(super) fn take_changed() -> bool {
    CHANGED.swap(false, Ordering::AcqRel)
}

#[cfg(test)]
mod tests {
    use super::Cutout;

    #[test]
    fn an_unknown_cutout_is_none() {
        assert_eq!(Cutout::named("round"), Cutout::NONE);
        assert_eq!(Cutout::named("tall").status_dp(false), 48.0);
        assert_eq!(Cutout::named("tall").status_dp(true), 28.0);
        assert_eq!(Cutout::NONE.status_dp(true), 27.7);
    }
}
