//! The buttons GTK apps and Firefox put in the title bar they draw
//! themselves. On a monitor they get all three; on the phone alone only the
//! one that closes, as there is nothing to minimize or maximize there.

use std::process::{Command, Stdio};
use std::sync::{Mutex, PoisonError};

use tracing::warn;

const SCHEMA: &str = "org.gnome.desktop.wm.preferences";
const KEY: &str = "button-layout";
const DESK: &str = "appmenu:minimize,maximize,close";
const PHONE: &str = "appmenu:close";

/// Follows a monitor coming and going. A layout the user set outside Larks is
/// left alone.
pub(crate) fn follow(desk: bool) {
    static LAST: Mutex<Option<bool>> = Mutex::new(None);
    let mut last = LAST.lock().unwrap_or_else(PoisonError::into_inner);
    if last.replace(desk) == Some(desk) {
        return;
    }
    let spawned = std::thread::Builder::new()
        .name("button-layout".to_owned())
        .spawn(move || {
            // One at a time and in order, for a monitor plugged in twice.
            static TURN: Mutex<()> = Mutex::new(());
            let _turn = TURN.lock().unwrap_or_else(PoisonError::into_inner);
            let current = Command::new("gsettings")
                .args(["get", SCHEMA, KEY])
                .stdin(Stdio::null())
                .stderr(Stdio::null())
                .output();
            let change = match current {
                Ok(current) => change(&String::from_utf8_lossy(&current.stdout), desk),
                Err(error) => {
                    warn!(%error, "apps keep the title bar buttons they have");
                    return;
                }
            };
            if let Some(layout) = change {
                let _ = Command::new("gsettings")
                    .args(["set", SCHEMA, KEY, layout])
                    .stdin(Stdio::null())
                    .status();
            }
        });
    if let Err(error) = spawned {
        warn!(%error, "apps keep the title bar buttons they have");
    }
}

/// What to set, from what `gsettings` printed.
fn change(current: &str, desk: bool) -> Option<&'static str> {
    let current = current.trim().trim_matches('\'');
    let wanted = if desk { DESK } else { PHONE };
    ([DESK, PHONE].contains(&current) && current != wanted).then_some(wanted)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn follows_the_monitor_but_not_over_the_users_own() {
        assert_eq!(change("'appmenu:close'\n", true), Some(DESK));
        assert_eq!(
            change("'appmenu:minimize,maximize,close'\n", false),
            Some(PHONE)
        );
        assert_eq!(change("'appmenu:close'\n", false), None);
        assert_eq!(change("'close:appmenu'\n", true), None);
        assert_eq!(change("", true), None);
    }
}
