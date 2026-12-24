use super::*;
use zbus::zvariant::Value;

fn notification(urgency: u8, expire_timeout_ms: i32) -> Notification {
    let hints = HashMap::from([("urgency".to_owned(), OwnedValue::from(urgency))]);
    normalize_notification(
        String::new(),
        "app".into(),
        String::new(),
        "summary".into(),
        "body".into(),
        Vec::new(),
        &hints,
        expire_timeout_ms,
    )
}

fn transient(urgency: u8, expire_timeout_ms: i32) -> Notification {
    Notification {
        transient: true,
        ..notification(urgency, expire_timeout_ms)
    }
}

#[test]
fn ordinary_notifications_never_expire() {
    let now = Instant::now();
    let later = now + Duration::from_secs(3600);
    for (urgency, timeout) in [(0, -1), (1, -1), (1, 2000), (2, -1)] {
        let mut store = NotificationStore::default();
        store.notify(0, notification(urgency, timeout), None, now);
        assert_eq!(store.next_deadline(), None);
        assert!(store.expire_due(later).is_empty());
    }
}

#[test]
fn transient_notifications_expire_as_expired() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (low, _) = store.notify(0, transient(0, -1), None, now);
    let (explicit, _) = store.notify(0, transient(1, 1500), None, now);
    assert_eq!(
        store.next_deadline(),
        Some(now + Duration::from_millis(1500))
    );

    let expired = store.expire_due(now + LOW_DEFAULT_TIMEOUT);
    assert_eq!(
        expired,
        [
            NotificationEvent::closed(low, 1),
            NotificationEvent::closed(explicit, 1),
        ]
    );
}

#[test]
fn transient_notifications_that_must_stay_never_expire() {
    let now = Instant::now();
    for notification in [
        transient(2, -1),
        transient(1, 0),
        Notification {
            resident: true,
            ..transient(1, 1000)
        },
    ] {
        let mut store = NotificationStore::default();
        store.notify(0, notification, None, now);
        assert_eq!(store.next_deadline(), None);
    }
}

#[test]
fn replacing_keeps_the_id_without_a_deadline() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (id, _) = store.notify(0, notification(1, -1), None, now);
    let (replaced, events) = store.notify(id, notification(1, -1), None, now);
    assert_eq!(replaced, id);
    assert_eq!(events[0].kind, NotificationEventKind::Replaced);
    assert_eq!(store.next_deadline(), None);
}

#[test]
fn updates_alert_only_when_their_content_changes() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (id, events) = store.notify(0, notification(1, -1), None, now);
    assert!(events[0].notification.as_ref().unwrap().alert);

    let progress = Notification {
        progress: 40,
        has_progress: true,
        ..notification(1, -1)
    };
    let (_, events) = store.notify(id, progress, None, now);
    assert!(!events[0].notification.as_ref().unwrap().alert);

    let reworded = Notification {
        body: "new body".into(),
        ..notification(1, -1)
    };
    let (_, events) = store.notify(id, reworded, None, now);
    assert!(events[0].notification.as_ref().unwrap().alert);
}

#[test]
fn the_sender_can_decide_whether_a_post_alerts() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (id, events) = store.notify(0, notification(1, -1), Some(false), now);
    assert!(!events[0].notification.as_ref().unwrap().alert);
    let (_, events) = store.notify(id, notification(1, -1), Some(true), now);
    assert!(events[0].notification.as_ref().unwrap().alert);
}

#[test]
fn replays_are_quiet_and_oldest_first() {
    let now = Instant::now();
    let mut store = NotificationStore::default();
    let (first, _) = store.notify(0, notification(1, -1), None, now);
    let (second, _) = store.notify(0, notification(1, -1), None, now);
    let replay = store.replay();
    assert_eq!(
        replay
            .iter()
            .map(|event| (event.kind, event.notification_id))
            .collect::<Vec<_>>(),
        [
            (NotificationEventKind::Added, first),
            (NotificationEventKind::Added, second),
        ]
    );
    assert!(
        replay
            .iter()
            .all(|event| !event.notification.as_ref().unwrap().alert)
    );
}

fn hinted(app_name: &str, hints: Vec<(&str, OwnedValue)>) -> Notification {
    let hints = hints
        .into_iter()
        .map(|(key, value)| (key.to_owned(), value))
        .collect();
    normalize_notification(
        ":1.7".into(),
        app_name.into(),
        String::new(),
        "summary".into(),
        "body".into(),
        Vec::new(),
        &hints,
        -1,
    )
}

#[test]
fn groups_stay_inside_their_app() {
    assert_eq!(hinted("Mail", Vec::new()).group_key, "Mail");
    assert_eq!(hinted("", Vec::new()).group_key, ":1.7");
    let entry = || OwnedValue::try_from(Value::from("org.example.Chat")).unwrap();
    assert_eq!(
        hinted("Chat", vec![("desktop-entry", entry())]).group_key,
        "org.example.Chat"
    );
    let conversation = hinted(
        "Chat",
        vec![
            ("desktop-entry", entry()),
            (
                "x-larks-group",
                OwnedValue::try_from(Value::from("ana")).unwrap(),
            ),
            ("x-larks-group-summary", OwnedValue::from(true)),
        ],
    );
    assert_eq!(conversation.group_key, "org.example.Chat\nana");
    assert!(conversation.group_summary);
}

#[test]
fn time_comes_from_the_sender_or_arrival() {
    let sent = hinted(
        "Chat",
        vec![("x-larks-time", OwnedValue::from(1_700_000_000_000_i64))],
    );
    assert_eq!(sent.time_ms, 1_700_000_000_000);
    assert!(hinted("Chat", Vec::new()).time_ms > 1_700_000_000_000);
}

#[test]
fn only_the_latest_messages_are_kept() {
    let messages = (0..7)
        .map(|index| (format!("sender {index}"), format!("text {index}")))
        .collect::<Vec<_>>();
    let chat = hinted(
        "Chat",
        vec![(
            "x-larks-messages",
            OwnedValue::try_from(Value::from(messages)).unwrap(),
        )],
    );
    let texts = chat
        .messages
        .iter()
        .map(|message| message.text.as_str())
        .collect::<Vec<_>>();
    assert_eq!(texts, ["text 2", "text 3", "text 4", "text 5", "text 6"]);
    assert_eq!(chat.messages[0].sender, "sender 2");
}

#[test]
fn actions_leave_notifications_the_user_cannot_clear() {
    let mut store = NotificationStore::default();
    for clearable in [true, false] {
        let hints = HashMap::from([("x-larks-clearable".to_owned(), OwnedValue::from(clearable))]);
        let notification = normalize_notification(
            String::new(),
            "app".into(),
            String::new(),
            "summary".into(),
            "body".into(),
            vec!["default".into(), "Open".into()],
            &hints,
            -1,
        );
        assert_eq!(notification.clearable, clearable);
        let (id, _) = store.notify(0, notification, None, Instant::now());
        assert!(matches!(
            store.begin_action(id, "default"),
            ActionDecision::Invoke { resident } if resident != clearable
        ));
    }
}

#[test]
fn android_notifications_stay_until_android_cancels_them() {
    let mut store = NotificationStore::default();
    let notification = Notification {
        app_package: "com.example.mail".into(),
        actions: vec![NotificationAction {
            key: "default".into(),
            label: "Open".into(),
            intent: String::new(),
            role: String::new(),
        }],
        ..notification(1, -1)
    };
    let (id, _) = store.notify(0, notification, None, Instant::now());
    for _ in 0..2 {
        assert!(matches!(
            store.begin_action(id, "default"),
            ActionDecision::Invoke { resident: true }
        ));
    }
}

#[test]
fn a_snoozed_notification_leaves_and_comes_back() {
    let mut store = NotificationStore::default();
    let now = Instant::now();
    let later = now + Duration::from_secs(900);
    let (first, _) = store.notify(0, notification(1, -1), None, now);
    let (second, _) = store.notify(0, notification(1, -1), None, now);

    let left = store.snooze(first, later).unwrap();
    assert_eq!(left.kind, NotificationEventKind::Closed);
    assert_eq!(store.next_deadline(), Some(later));
    // The shell doesn't get it back by starting again, or by an update.
    let replayed = store.replay();
    assert_eq!(replayed.len(), 1);
    assert_eq!(replayed[0].notification_id, second);
    let mut update = notification(1, -1);
    update.summary = "changed".into();
    let (id, events) = store.notify(first, update, None, now);
    assert_eq!((id, events.len()), (first, 0));

    assert!(store.wake_due(now).is_empty());
    let back = store.wake_due(later);
    assert_eq!(back.len(), 1);
    let posted = back[0].notification.as_ref().unwrap();
    assert_eq!(back[0].kind, NotificationEventKind::Added);
    assert!(posted.alert);
    assert_eq!(posted.summary, "changed");
    assert_eq!(store.next_deadline(), None);
    assert!(store.wake_due(later).is_empty());
}

#[test]
fn a_snoozed_notification_can_be_closed_and_a_fixed_one_not_snoozed() {
    let mut store = NotificationStore::default();
    let now = Instant::now();
    let (id, _) = store.notify(0, notification(1, -1), None, now);
    store.snooze(id, now).unwrap();
    assert!(store.close(id, 3).is_some());
    assert!(store.wake_due(now).is_empty());

    let mut fixed = notification(1, -1);
    fixed.clearable = false;
    let (id, _) = store.notify(0, fixed, None, now);
    assert!(store.snooze(id, now).is_none());
}

#[test]
fn blocking_an_app_takes_down_only_its_own() {
    let mut store = NotificationStore::default();
    let of = |package: &str, entry: &str| Notification {
        app_package: package.into(),
        desktop_entry: entry.into(),
        ..notification(1, -1)
    };
    let now = Instant::now();
    let (chat, _) = store.notify(0, of("com.chat", "x.desktop"), None, now);
    let (mail, _) = store.notify(0, of("", "org.x.Mail.desktop"), None, now);
    let (bare, _) = store.notify(0, of("", ""), None, now);
    let identity = |notification: &Notification| {
        crate::notification_apps::identity(notification).to_owned()
    };
    let gone = store.close_where(|n| identity(n) == "com.chat" || identity(n) == "app", 2);
    assert_eq!(
        gone.iter().map(|event| event.notification_id).collect::<Vec<_>>(),
        [chat, bare]
    );
    assert_eq!(store.replay().len(), 1);
    assert_eq!(
        store.close_where(|n| identity(n) == "org.x.Mail", 2)[0].notification_id,
        mail
    );
    // Its next posts get ids of their own, or keep the one they replace.
    assert_ne!(store.refuse(0), store.refuse(0));
    assert_eq!(store.refuse(7), 7);
}
