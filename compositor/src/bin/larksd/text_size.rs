//! Linux apps follow the font size of Display size and text. GTK, Firefox,
//! Chromium and Electron read GNOME's `text-scaling-factor` and change at
//! once; Qt reads `QT_FONT_DPI` when an app starts.

use std::process::{Command, Stdio};
use std::sync::Mutex;
use std::sync::PoisonError;

use serde_json::{Map, Value};
use tracing::warn;

const DEFAULT: u32 = 100;
const QT_DPI: u32 = 96;

/// The font size in percent, once the user has picked one.
static SIZE: Mutex<Option<u32>> = Mutex::new(None);

fn picked(document: &Map<String, Value>) -> Option<u32> {
    let size = document.get("display")?.get("fontSize")?.as_f64()?;
    Some(size.clamp(85.0, 200.0).round() as u32)
}

/// Takes the settings as they are now. Until a size is picked, one set
/// outside Larks is left alone.
pub(crate) fn follow(document: &Map<String, Value>) {
    let Some(size) = picked(document) else {
        return;
    };
    let mut kept = SIZE.lock().unwrap_or_else(PoisonError::into_inner);
    if kept.replace(size) == Some(size) {
        return;
    }
    let child = Command::new("gsettings")
        .args(["set", "org.gnome.desktop.interface", "text-scaling-factor"])
        .arg(factor(size))
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .spawn();
    match child {
        Ok(mut child) => drop(std::thread::spawn(move || child.wait())),
        Err(error) => warn!(%error, "Linux apps do not follow the font size"),
    }
}

fn factor(size: u32) -> String {
    format!("{}.{:02}", size / 100, size % 100)
}

/// `QT_FONT_DPI` for an app started now; None at the default size, so that a
/// value of the session's own stays.
pub(crate) fn qt_font_dpi() -> Option<String> {
    let size = (*SIZE.lock().unwrap_or_else(PoisonError::into_inner))?;
    (size != DEFAULT).then(|| qt_dpi(size).to_string())
}

fn qt_dpi(size: u32) -> u32 {
    (QT_DPI * size + 50) / 100
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_font_size_becomes_each_toolkits_own() {
        assert_eq!(factor(85), "0.85");
        assert_eq!(factor(100), "1.00");
        assert_eq!(factor(200), "2.00");
        assert_eq!(qt_dpi(130), 125);
    }

    #[test]
    fn nothing_picked_leaves_apps_alone() {
        let document = serde_json::json!({"display": {}});
        assert_eq!(picked(document.as_object().unwrap()), None);
        let document = serde_json::json!({"display": {"fontSize": 130}});
        assert_eq!(picked(document.as_object().unwrap()), Some(130));
    }
}
