//! Android's notification history (Settings > Notifications > Notification
//! history): what arrived in the last 24 hours, for Phone Settings to list.
//! Off unless turned on, and turning it off forgets everything, as Android
//! does. It holds what people wrote, so only its owner can read the file
//! (`$XDG_STATE_HOME/larks/notification-history.json`), and it is written
//! from a thread of its own, never from the compositor's loop.

use std::fs::{self, OpenOptions};
use std::io::{self, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Receiver, RecvTimeoutError, Sender};
use std::sync::{Mutex, PoisonError};
use std::time::Duration;

use serde_json::{Map, Value, json};
use tracing::warn;

use crate::notification_server::{NotificationEvent, NotificationEventKind};

/// NotificationHistoryDatabase keeps a day.
const KEPT_MS: i64 = 24 * 60 * 60 * 1000;
const KEPT_ENTRIES: usize = 500;
/// The file needs no more of a text than its row shows.
const KEPT_TEXT: usize = 500;
/// A burst is written once.
const SETTLE: Duration = Duration::from_millis(700);

#[derive(Clone, Debug, PartialEq, Eq)]
struct Entry {
    time: i64,
    app: String,
    /// The desktop entry, or the Android package: whose icon to show.
    desktop_entry: String,
    package: String,
    title: String,
    text: String,
}

enum Message {
    Keep(bool),
    Posted(Entry),
}

/// Where the worker listens, once the history has been on.
static WORKER: Mutex<Option<Sender<Message>>> = Mutex::new(None);

/// Follows `notifications.history` in the settings.
pub(crate) fn follow(document: &Map<String, Value>) {
    let on = document
        .get("notifications")
        .and_then(|notifications| notifications.get("history"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let mut worker = WORKER.lock().unwrap_or_else(PoisonError::into_inner);
    if worker.is_none() {
        let Some(path) = default_path() else {
            return;
        };
        if !on && !path.exists() {
            return;
        }
        let (sender, messages) = mpsc::channel();
        if let Err(error) = std::thread::Builder::new()
            .name("larks-history".into())
            .spawn(move || run(&messages, &path))
        {
            warn!(%error, "could not start the notification history");
            return;
        }
        *worker = Some(sender);
    }
    if let Some(worker) = worker.as_ref() {
        let _ = worker.send(Message::Keep(on));
    }
}

/// Keeps what `events` posted.
pub(crate) fn record<'a>(events: impl IntoIterator<Item = &'a NotificationEvent>) {
    let worker = WORKER.lock().unwrap_or_else(PoisonError::into_inner);
    let Some(worker) = worker.as_ref() else {
        return;
    };
    for entry in events.into_iter().filter_map(entry) {
        let _ = worker.send(Message::Posted(entry));
    }
}

/// What the history says of a post; None for what it leaves out: a group's
/// summary, and what runs on rather than tells something (a download's
/// progress, a player, a call going on).
fn entry(event: &NotificationEvent) -> Option<Entry> {
    if event.kind == NotificationEventKind::Closed {
        return None;
    }
    let posted = event.notification.as_ref()?;
    if posted.group_summary
        || posted.transient
        || !posted.clearable
        || posted.has_progress
        || posted.progress_indeterminate
    {
        return None;
    }
    let text = match posted.messages.last() {
        Some(message) => &message.text,
        None if posted.text.is_empty() => &posted.body,
        None => &posted.text,
    };
    if posted.summary.is_empty() && text.is_empty() {
        return None;
    }
    Some(Entry {
        time: posted.time_ms,
        app: posted.app_name.clone(),
        desktop_entry: posted.desktop_entry.clone(),
        package: posted.app_package.clone(),
        title: short(&posted.summary),
        text: short(text),
    })
}

fn short(text: &str) -> String {
    text.chars().take(KEPT_TEXT).collect()
}

fn run(messages: &Receiver<Message>, path: &Path) {
    let mut keep = false;
    let mut entries = Vec::new();
    let mut changed = false;
    loop {
        let message = if changed {
            match messages.recv_timeout(SETTLE) {
                Ok(message) => message,
                Err(RecvTimeoutError::Timeout) => {
                    changed = false;
                    if let Err(error) = write(path, &entries) {
                        warn!(%error, "could not write the notification history");
                    }
                    continue;
                }
                Err(RecvTimeoutError::Disconnected) => return,
            }
        } else {
            match messages.recv() {
                Ok(message) => message,
                Err(_) => return,
            }
        };
        match message {
            Message::Keep(true) if !keep => {
                keep = true;
                entries = read(path);
            }
            Message::Keep(false) => {
                keep = false;
                changed = false;
                entries = Vec::new();
                match fs::remove_file(path) {
                    Err(error) if error.kind() != io::ErrorKind::NotFound => {
                        warn!(%error, "could not forget the notification history");
                    }
                    _ => {}
                }
            }
            Message::Keep(true) => {}
            Message::Posted(entry) => changed |= keep && add(&mut entries, entry),
        }
    }
}

/// Adds `entry`, oldest first, and drops what is over a day older. One that
/// is there already, sent again as Larks starts or after a snooze, or an
/// update that says the same, changes nothing.
fn add(entries: &mut Vec<Entry>, entry: Entry) -> bool {
    let same = |other: &Entry| {
        other.app == entry.app && other.title == entry.title && other.text == entry.text
    };
    let last = entries.iter().rfind(|other| other.app == entry.app);
    if last.is_some_and(same)
        || entries
            .iter()
            .any(|other| other.time == entry.time && same(other))
    {
        return false;
    }
    let oldest = entry.time - KEPT_MS;
    entries.retain(|other| other.time >= oldest);
    entries.push(entry);
    let over = entries.len().saturating_sub(KEPT_ENTRIES);
    entries.drain(..over);
    true
}

fn read(path: &Path) -> Vec<Entry> {
    let Ok(bytes) = fs::read(path) else {
        return Vec::new();
    };
    let Ok(Value::Array(kept)) = serde_json::from_slice(&bytes) else {
        return Vec::new();
    };
    let word = |entry: &Value, key: &str| {
        entry
            .get(key)
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_owned()
    };
    kept.iter()
        .filter_map(|entry| {
            Some(Entry {
                time: entry.get("time")?.as_i64()?,
                app: word(entry, "app"),
                desktop_entry: word(entry, "desktopEntry"),
                package: word(entry, "package"),
                title: word(entry, "title"),
                text: word(entry, "text"),
            })
        })
        .collect()
}

fn write(path: &Path, entries: &[Entry]) -> io::Result<()> {
    let kept: Vec<Value> = entries
        .iter()
        .map(|entry| {
            json!({
                "time": entry.time,
                "app": entry.app,
                "desktopEntry": entry.desktop_entry,
                "package": entry.package,
                "title": entry.title,
                "text": entry.text,
            })
        })
        .collect();
    write_private(path, &serde_json::to_vec(&kept)?)
}

/// Replaces the file at `path`, which only its owner can read.
pub(crate) fn write_private(path: &Path, payload: &[u8]) -> io::Result<()> {
    if let Some(folder) = path.parent() {
        fs::DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(folder)?;
    }
    let temporary = path.with_extension("json.tmp");
    // One left by a crash could be open to others.
    let _ = fs::remove_file(&temporary);
    let mut file = OpenOptions::new()
        .create_new(true)
        .write(true)
        .mode(0o600)
        .open(&temporary)?;
    file.write_all(payload)?;
    drop(file);
    fs::rename(&temporary, path)
}

fn default_path() -> Option<PathBuf> {
    state_file("notification-history.json")
}

/// The file `name` in Larks's state folder.
pub(crate) fn state_file(name: &str) -> Option<PathBuf> {
    let state = std::env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .filter(|path| path.is_absolute())
        .or_else(|| {
            std::env::var_os("HOME")
                .map(PathBuf::from)
                .filter(|path| path.is_absolute())
                .map(|home| home.join(".local/state"))
        })?;
    Some(state.join("larks").join(name))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    fn said(time: i64, app: &str, text: &str) -> Entry {
        Entry {
            time,
            app: app.into(),
            desktop_entry: String::new(),
            package: String::new(),
            title: "title".into(),
            text: text.into(),
        }
    }

    #[test]
    fn keeps_a_day_once_each() {
        let mut entries = Vec::new();
        assert!(add(&mut entries, said(1000, "a", "one")));
        assert!(add(&mut entries, said(2000, "a", "two")));
        // Sent again as Larks starts, and an update that says the same.
        assert!(!add(&mut entries, said(1000, "a", "one")));
        assert!(!add(&mut entries, said(3000, "a", "two")));
        // The same words later on, after others, are news.
        assert!(add(&mut entries, said(4000, "a", "one")));
        assert!(add(&mut entries, said(4000, "b", "one")));
        assert_eq!(entries.len(), 4);
        assert!(add(&mut entries, said(2500 + KEPT_MS, "b", "late")));
        assert_eq!(
            entries.iter().map(|entry| entry.time).collect::<Vec<_>>(),
            [4000, 4000, 2500 + KEPT_MS]
        );
    }

    #[test]
    fn only_its_owner_reads_the_file_and_off_forgets_it() {
        let folder = std::env::temp_dir().join(format!("larks-history-{}", std::process::id()));
        let path = folder.join("larks/history.json");
        let (sender, messages) = mpsc::channel();
        let worker = std::thread::spawn({
            let path = path.clone();
            move || run(&messages, &path)
        });
        // Nothing is kept until it is on.
        sender.send(Message::Posted(said(500, "a", "before"))).unwrap();
        sender.send(Message::Keep(true)).unwrap();
        sender.send(Message::Posted(said(1000, "a", "one"))).unwrap();
        std::thread::sleep(SETTLE * 2);
        assert_eq!(read(&path), [said(1000, "a", "one")]);
        let mode = fs::metadata(&path).unwrap().permissions().mode();
        assert_eq!(mode & 0o777, 0o600);
        sender.send(Message::Posted(said(2000, "a", "two"))).unwrap();
        sender.send(Message::Keep(false)).unwrap();
        drop(sender);
        worker.join().unwrap();
        assert!(!path.exists());
        fs::remove_dir_all(folder).unwrap();
    }
}
