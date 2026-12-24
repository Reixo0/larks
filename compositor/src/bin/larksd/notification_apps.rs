//! Which apps post notifications, for Phone Settings' App notifications
//! page: when each last did, how often in the last week, and which of them
//! the user turned off (`notifications.blocked`). A blocked app's
//! notifications never reach the shell, the sound or the history.
//!
//! What it keeps is no text of any notification, only names, times and
//! counts (`$XDG_STATE_HOME/larks/notification-apps.json`), written from a
//! thread of its own, never from the compositor's loop.

use std::collections::{BTreeMap, HashSet};
use std::fs;
use std::path::Path;
use std::sync::mpsc::{self, Receiver, RecvTimeoutError, Sender};
use std::sync::{Mutex, PoisonError};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde_json::{Map, Value, json};
use tracing::warn;

use crate::notification_history::{state_file, write_private};
use crate::notification_server::{Notification, NotificationEvent, NotificationEventKind};

const DAY_MS: i64 = 24 * 60 * 60 * 1000;
/// Android's list looks a week back.
const KEPT_DAYS: i64 = 7;
const KEPT_APPS: usize = 500;
/// A burst is written once.
const SETTLE: Duration = Duration::from_secs(2);

/// The apps turned off, by [identity].
static BLOCKED: Mutex<Option<HashSet<String>>> = Mutex::new(None);
type Wake = Box<dyn Fn() + Send>;
/// Tells the notification server that [BLOCKED] changed.
static WAKE: Mutex<Option<Wake>> = Mutex::new(None);
/// Where the writer listens, once something was posted.
static WRITER: Mutex<Option<Sender<Post>>> = Mutex::new(None);

/// The app `notification` belongs to: its Android package, else its desktop
/// entry without the suffix, else the name it gives itself.
pub(crate) fn identity(notification: &Notification) -> &str {
    if !notification.app_package.is_empty() {
        return &notification.app_package;
    }
    let entry = notification.desktop_entry.trim_end_matches(".desktop");
    if entry.is_empty() {
        &notification.app_name
    } else {
        entry
    }
}

/// Follows `notifications.blocked` in the settings. The calls app is never
/// blocked: an incoming call shows over the lock screen by its notification.
pub(crate) fn follow(document: &Map<String, Value>, calls_app: &str) {
    let listed = listed(document, calls_app);
    let mut blocked = BLOCKED.lock().unwrap_or_else(PoisonError::into_inner);
    if blocked.as_ref() == Some(&listed) {
        return;
    }
    *blocked = Some(listed);
    drop(blocked);
    if let Some(wake) = WAKE.lock().unwrap_or_else(PoisonError::into_inner).as_ref() {
        wake();
    }
}

fn listed(document: &Map<String, Value>, calls_app: &str) -> HashSet<String> {
    document
        .get("notifications")
        .and_then(|notifications| notifications.get("blocked"))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .map(|app| app.trim_end_matches(".desktop"))
        .filter(|app| !app.is_empty() && *app != calls_app.trim_end_matches(".desktop"))
        .map(str::to_owned)
        .collect()
}

/// Calls `wake` whenever other apps are blocked than before.
pub(crate) fn on_change(wake: impl Fn() + Send + 'static) {
    *WAKE.lock().unwrap_or_else(PoisonError::into_inner) = Some(Box::new(wake));
}

pub(crate) fn blocked(notification: &Notification) -> bool {
    BLOCKED
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .as_ref()
        .is_some_and(|blocked| blocked.contains(identity(notification)))
}

fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |since| since.as_millis() as i64)
}

/// Notes which apps `events` came from.
pub(crate) fn record<'a>(events: impl IntoIterator<Item = &'a NotificationEvent>) {
    let now = now_ms();
    let posted: Vec<_> = events
        .into_iter()
        .filter_map(|event| counted(event, now))
        .collect();
    if posted.is_empty() {
        return;
    }
    let mut writer = WRITER.lock().unwrap_or_else(PoisonError::into_inner);
    if writer.is_none() {
        let Some(path) = state_file("notification-apps.json") else {
            return;
        };
        let (sender, posts) = mpsc::channel();
        if let Err(error) = std::thread::Builder::new()
            .name("larks-notif-apps".into())
            .spawn(move || run(&posts, &path))
        {
            warn!(%error, "could not start noting which apps notify");
            return;
        }
        *writer = Some(sender);
    }
    if let Some(writer) = writer.as_ref() {
        for post in posted {
            let _ = writer.send(post);
        }
    }
}

/// The post `event` tells of, when it is one that may count: neither a
/// group's summary nor an update that says nothing new, such as progress
/// moving on. A silent one counts too.
fn counted(event: &NotificationEvent, now: i64) -> Option<Post> {
    let posted = event.notification.as_ref()?;
    let news = match event.kind {
        NotificationEventKind::Added => true,
        NotificationEventKind::Closed => false,
        _ => posted.alert,
    };
    let app = identity(posted);
    if !news || posted.group_summary || app.is_empty() {
        return None;
    }
    Some(Post {
        app: app.to_owned(),
        name: posted.app_name.clone(),
        // An event's own time may be ahead.
        at: posted.time_ms.min(now),
    })
}

struct Post {
    app: String,
    /// What the app calls itself, for one that is not in the drawer.
    name: String,
    at: i64,
}

/// When an app last posted, and how many it did on each day, counted from
/// the epoch.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
struct Posts {
    name: String,
    last: i64,
    days: BTreeMap<i64, u32>,
}

type Apps = BTreeMap<String, Posts>;

fn run(posts: &Receiver<Post>, path: &Path) {
    let mut apps = read(path);
    let mut changed = false;
    loop {
        let post = if changed {
            match posts.recv_timeout(SETTLE) {
                Ok(post) => post,
                Err(RecvTimeoutError::Timeout) => {
                    changed = false;
                    if let Err(error) = write_private(path, &encode(&apps)) {
                        warn!(%error, "could not note which apps notify");
                    }
                    continue;
                }
                Err(RecvTimeoutError::Disconnected) => return,
            }
        } else {
            match posts.recv() {
                Ok(post) => post,
                Err(_) => return,
            }
        };
        changed |= add(&mut apps, post, now_ms());
    }
}

/// Counts one post, and forgets what is over a week old. One no newer than
/// the app's last is that one sent again, as a restart does.
fn add(apps: &mut Apps, post: Post, now: i64) -> bool {
    let oldest = now / DAY_MS - KEPT_DAYS;
    let day = post.at / DAY_MS;
    if day <= oldest || apps.get(&post.app).is_some_and(|posts| post.at <= posts.last) {
        return false;
    }
    let posts = apps.entry(post.app).or_default();
    posts.name = post.name;
    posts.last = post.at;
    *posts.days.entry(day).or_default() += 1;
    apps.retain(|_, posts| {
        posts.days.retain(|day, _| *day > oldest);
        !posts.days.is_empty()
    });
    // Names are the senders' own: a flood of them must not grow the file.
    while apps.len() > KEPT_APPS {
        let Some(oldest) = apps
            .iter()
            .min_by_key(|(_, posts)| posts.last)
            .map(|(app, _)| app.clone())
        else {
            break;
        };
        apps.remove(&oldest);
    }
    true
}

fn encode(apps: &Apps) -> Vec<u8> {
    let apps: Map<String, Value> = apps
        .iter()
        .map(|(app, posts)| {
            let days: Map<String, Value> = posts
                .days
                .iter()
                .map(|(day, count)| (day.to_string(), json!(count)))
                .collect();
            (app.clone(), json!({"name": posts.name, "last": posts.last, "days": days}))
        })
        .collect();
    json!({"version": 1, "apps": apps}).to_string().into_bytes()
}

fn read(path: &Path) -> Apps {
    fs::read(path)
        .map(|bytes| decode(&bytes))
        .unwrap_or_default()
}

fn decode(bytes: &[u8]) -> Apps {
    let Ok(kept) = serde_json::from_slice::<Value>(bytes) else {
        return Apps::new();
    };
    kept.get("apps")
        .and_then(Value::as_object)
        .into_iter()
        .flatten()
        .filter_map(|(app, posts)| {
            let days = posts
                .get("days")?
                .as_object()?
                .iter()
                .filter_map(|(day, count)| {
                    Some((day.parse().ok()?, u32::try_from(count.as_u64()?).ok()?))
                })
                .collect();
            let last = posts.get("last")?.as_i64()?;
            let name = posts.get("name")?.as_str()?.to_owned();
            Some((app.clone(), Posts { name, last, days }))
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn post(app: &str, at: i64) -> Post {
        Post {
            app: app.into(),
            name: app.to_uppercase(),
            at,
        }
    }

    #[test]
    fn a_week_is_kept_and_read_back() {
        let mut apps = Apps::new();
        let start = 20_000 * DAY_MS;
        assert!(add(&mut apps, post("a", start), start));
        assert!(add(&mut apps, post("a", start + 5), start + 5));
        assert!(add(&mut apps, post("b", start + 6 * DAY_MS), start + 6 * DAY_MS));
        assert_eq!(apps["a"].last, start + 5);
        assert_eq!(apps["a"].days[&20_000], 2);
        assert_eq!(decode(&encode(&apps)), apps);
        // Sent again by a restart, and one from long ago.
        assert!(!add(&mut apps, post("a", start + 5), start + 9));
        assert!(!add(&mut apps, post("c", start - 7 * DAY_MS), start));
        assert_eq!(apps["a"].days[&20_000], 2);
        assert!(add(&mut apps, post("b", start + 7 * DAY_MS), start + 7 * DAY_MS));
        assert!(!apps.contains_key("a"));
        assert_eq!(apps["b"].days.len(), 2);
        assert!(decode(b"[").is_empty());
    }

    #[test]
    fn a_flood_of_names_drops_the_oldest() {
        let mut apps = Apps::new();
        for ix in 0..KEPT_APPS as i64 + 3 {
            add(&mut apps, post(&format!("app{ix}"), 20_000 * DAY_MS + ix), 20_000 * DAY_MS + ix);
        }
        assert_eq!(apps.len(), KEPT_APPS);
        assert!(!apps.contains_key("app2"));
        assert!(apps.contains_key("app3"));
    }

    #[test]
    fn the_calls_app_is_never_blocked() {
        let document = json!({"notifications": {"blocked":
            ["com.chat", "org.x.App.desktop", "org.larks.Calls", "", 3]}});
        let listed = listed(document.as_object().unwrap(), "org.larks.Calls.desktop");
        assert_eq!(
            listed,
            HashSet::from(["com.chat".to_owned(), "org.x.App".to_owned()])
        );
    }
}
