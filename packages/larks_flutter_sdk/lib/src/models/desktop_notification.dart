import 'dart:typed_data';

enum DesktopNotificationEventKind { added, replaced, closed }

enum DesktopNotificationUrgency { low, normal, critical }

class DesktopNotificationAction {
  const DesktopNotificationAction({
    required this.key,
    required this.label,
    this.intent = '',
    this.role = '',
  });

  final String key;
  final String label;

  /// The Android action's intent name, empty for none.
  final String intent;

  /// CallStyle role: "answer", "decline", "hang_up", or empty.
  final String role;
}

class DesktopNotificationReply {
  const DesktopNotificationReply({
    required this.action,
    required this.label,
    this.placeholder = '',
    this.choices = const <String>[],
    this.freeForm = true,
  });

  final String action;
  final String label;
  final String placeholder;
  final List<String> choices;
  final bool freeForm;
}

/// One message of a conversation, as the sender showed it.
class DesktopNotificationMessage {
  const DesktopNotificationMessage({
    required this.sender,
    required this.text,
    this.senderIcon,
  });

  final String sender;
  final String text;
  final DesktopNotificationImageData? senderIcon;
}

class DesktopNotificationImageData {
  const DesktopNotificationImageData({
    required this.width,
    required this.height,
    required this.rowStride,
    required this.hasAlpha,
    required this.bitsPerSample,
    required this.channels,
    required this.data,
  });

  final int width;
  final int height;
  final int rowStride;
  final bool hasAlpha;
  final int bitsPerSample;
  final int channels;
  final Uint8List data;
}

class DesktopNotification {
  const DesktopNotification({
    required this.id,
    required this.sender,
    required this.appName,
    required this.appIcon,
    required this.summary,
    required this.body,
    required this.actions,
    required this.urgency,
    required this.category,
    required this.desktopEntry,
    required this.imagePath,
    required this.imageData,
    required this.resident,
    required this.transient,
    required this.suppressSound,
    required this.actionIcons,
    required this.soundName,
    required this.soundFile,
    required this.x,
    required this.y,
    required this.hasPosition,
    required this.progress,
    required this.hasProgress,
    required this.expireTimeoutMs,
    this.alert = true,
    this.groupKey = '',
    this.groupSummary = false,
    this.timeMs = 0,
    this.messages = const [],
    this.clearable = true,
    this.smallIcon,
    this.channel = '',
    this.controls = const <String>[],
    this.number = 0,
    this.subText = '',
    this.appPackage = '',
    this.channelId = '',
    this.chronometerMs = 0,
    this.countDown = false,
    this.callType = '',
    this.groupConversation = false,
    this.largeIcon,
    this.text = '',
    this.bigText = '',
    this.titleBig = '',
    this.summaryText = '',
    this.lines = const <String>[],
    this.progressIndeterminate = false,
    this.color = 0,
    this.colorized = false,
    this.showWhen = true,
    this.picturePath = '',
    this.pictureCollapsed = false,
    this.replies = const <DesktopNotificationReply>[],
    this.replyHistory = const <String>[],
  });

  final int id;
  final String sender;
  final String appName;
  final String appIcon;
  final String summary;
  final String body;
  final List<DesktopNotificationAction> actions;
  final DesktopNotificationUrgency urgency;
  final String category;
  final String desktopEntry;
  final String imagePath;
  final DesktopNotificationImageData? imageData;
  final bool resident;
  final bool transient;
  final bool suppressSound;
  final bool actionIcons;
  final String soundName;
  final String soundFile;
  final int x;
  final int y;
  final bool hasPosition;
  final int progress;
  final bool hasProgress;
  final int expireTimeoutMs;

  /// Whether this post shows a banner and wakes the screen. larksd clears it
  /// for replays and for updates that change no content.
  final bool alert;

  /// Notifications with the same key belong together; larksd keeps keys
  /// inside one app.
  final String groupKey;

  /// Stands for its group instead of being one of its members.
  final bool groupSummary;

  /// When the sender says this happened, in milliseconds since the epoch.
  final int timeMs;

  /// The latest messages of a conversation, oldest first.
  final List<DesktopNotificationMessage> messages;

  /// The group key, or one of its own when the sender gave none.
  String get groupingKey => groupKey.isEmpty ? '\u0000$id' : groupKey;

  /// False when the user can't dismiss it; it leaves when its app closes it.
  final bool clearable;

  /// The status bar icon (Android's small icon): white on clear, drawn
  /// tinted. Null when the sender has none.
  final DesktopNotificationImageData? smallIcon;

  /// The sender's name for this kind of notification (Android's channel).
  final String channel;

  /// The settings the sender takes as actions: `x-larks-alerting`,
  /// `x-larks-silent`, `x-larks-turn-off`, `x-larks-settings`.
  final List<String> controls;

  /// The sender's count (Android's Notification.number): 0 for none.
  final int number;

  /// Android's sub text, shown in the header beside the app's name (a
  /// download's time left): empty for none.
  final String subText;

  /// The Android package that posted it; empty for desktop senders.
  final String appPackage;

  /// Android's channel id (not its shown name).
  final String channelId;

  /// Epoch ms the notification's chronometer counts from, or down to when
  /// [countDown]; 0 for none (a clock's timer or stopwatch, a call).
  final int chronometerMs;
  final bool countDown;

  /// Android's CallStyle: incoming, ongoing or screening; empty for none.
  final String callType;

  /// Android's Notification.EXTRA_IS_GROUP_CONVERSATION.
  final bool groupConversation;

  /// Separate large icon (content/contact picture), distinct from app icon in [imageData].
  final DesktopNotificationImageData? largeIcon;

  /// Android EXTRA_TEXT (collapsed) and EXTRA_BIG_TEXT (expanded).
  final String text;
  final String bigText;

  /// Android EXTRA_TITLE_BIG (expanded title) and EXTRA_SUMMARY_TEXT (header).
  final String titleBig;
  final String summaryText;

  /// Android InboxStyle lines (up to 7).
  final List<String> lines;

  /// Android EXTRA_PROGRESS_INDETERMINATE.
  final bool progressIndeterminate;

  /// Android Notification.color (0xAARRGGBB, 0 = none) and isColorized().
  final int color;
  final bool colorized;

  /// Android Notification.showsTime().
  final bool showWhen;

  /// Android BigPictureStyle JPEG path and collapsed thumbnail flag.
  final String picturePath;
  final bool pictureCollapsed;

  /// Android RemoteInput reply actions and reply history.
  final List<DesktopNotificationReply> replies;
  final List<String> replyHistory;

  /// Ongoing notifications belong in history, without a heads-up banner; one
  /// for a call ringing keeps its banner for as long as it rings.
  bool get historyOnly => !incomingCall && (resident || expireTimeoutMs == 0);

  /// A call ringing here: the notification spec's `call.incoming` category.
  /// Its banner shows its actions, such as Answer and Decline, at once.
  bool get incomingCall => category == 'call.incoming';

  /// A call ringing or going on: `call.incoming` or `call`.
  bool get call => incomingCall || category == 'call';

  /// An alarm going off: the `alarm` category Android gives a ringing alarm
  /// or timer. Its upcoming-alarm notices are low urgency.
  bool get ringingAlarm =>
      category == 'alarm' && urgency != DesktopNotificationUrgency.low;

  /// A tap opens something: the default action, else the desktop entry's app.
  bool get opensApp =>
      desktopEntry.isNotEmpty ||
      actions.any((action) => action.key == 'default');

  /// How long a desktop banner stays up; null keeps it until dismissed.
  /// The notification itself stays in history either way.
  Duration? get bannerDuration {
    if (urgency == DesktopNotificationUrgency.critical) return null;
    if (expireTimeoutMs > 0) return Duration(milliseconds: expireTimeoutMs);
    return urgency == DesktopNotificationUrgency.low
        ? const Duration(seconds: 4)
        : const Duration(seconds: 7);
  }
}

class DesktopNotificationEvent {
  const DesktopNotificationEvent({
    required this.kind,
    required this.notificationId,
    required this.closeReason,
    this.notification,
  });

  final DesktopNotificationEventKind kind;
  final DesktopNotification? notification;
  final int notificationId;
  final int closeReason;

  String toReadableString() {
    final output = StringBuffer()
      ..writeln('Larks notification ${kind.name}')
      ..writeln('  id: $notificationId');
    if (kind == DesktopNotificationEventKind.closed) {
      output.writeln('  close reason: $closeReason ($_closeReasonLabel)');
      return output.toString().trimRight();
    }

    final value = notification!;
    output
      ..writeln('  sender: ${_shown(value.sender)}')
      ..writeln('  app: ${_shown(value.appName)}')
      ..writeln('  desktop entry: ${_shown(value.desktopEntry)}')
      ..writeln('  icon: ${_shown(value.appIcon)}')
      ..writeln('  summary: ${_shown(value.summary)}')
      ..writeln('  body: ${_shown(value.body)}')
      ..writeln('  urgency: ${value.urgency.name}')
      ..writeln('  category: ${_shown(value.category)}')
      ..writeln('  timeout: ${value.expireTimeoutMs} ms')
      ..writeln(
        '  flags: resident=${value.resident}, transient=${value.transient}, '
        'suppressSound=${value.suppressSound}, actionIcons=${value.actionIcons}, '
        'clearable=${value.clearable}',
      );
    if (value.actions.isEmpty) {
      output.writeln('  actions: none');
    } else {
      output.writeln('  actions:');
      for (final action in value.actions) {
        output.writeln('    ${action.key}: ${action.label}');
      }
    }
    if (value.groupKey.isNotEmpty) {
      output.writeln(
        '  group: ${value.groupKey.replaceAll('\n', ' / ')}'
        '${value.groupSummary ? ' (summary)' : ''}',
      );
    }
    for (final message in value.messages) {
      output.writeln('  message: ${_shown(message.sender)}: ${message.text}');
    }
    if (value.hasProgress) {
      output.writeln('  progress: ${value.progress}%');
    }
    if (value.hasPosition) {
      output.writeln('  position: ${value.x}, ${value.y}');
    }
    output
      ..writeln('  image path: ${_shown(value.imagePath)}')
      ..writeln('  sound name: ${_shown(value.soundName)}')
      ..writeln('  sound file: ${_shown(value.soundFile)}');
    final image = value.imageData;
    if (image == null) {
      output.writeln('  image data: none');
    } else {
      output.writeln(
        '  image data: ${image.width}x${image.height}, '
        'rowStride=${image.rowStride}, alpha=${image.hasAlpha}, '
        'bits=${image.bitsPerSample}, channels=${image.channels}, '
        '${image.data.length} bytes',
      );
    }
    return output.toString().trimRight();
  }

  String get _closeReasonLabel => switch (closeReason) {
    1 => 'expired',
    2 => 'dismissed',
    3 => 'closed by sender',
    _ => 'undefined',
  };
}

String _shown(String value) => value.isEmpty ? '(none)' : value;
