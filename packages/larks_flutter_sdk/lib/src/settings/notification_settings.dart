import 'package:meta/meta.dart';

import '../models/desktop_notification.dart';
import '../models/notification_policy.dart';

/// Larks's `notifications` settings: Android's, with EvolutionX's own.
@immutable
class ShellNotificationSettings {
  const ShellNotificationSettings({
    this.doNotDisturb = false,
    this.lockPreview = NotificationPreviewMode.full,
    this.wakeScreen = true,
    this.headsUp = true,
    this.compactHeadsUp = false,
    this.lessBoringHeadsUp = false,
    this.headsUpTimeout = 5,
    this.translucent = true,
    this.translucentLock = true,
    this.snooze = false,
  });

  /// Holds back popups, sound and vibration; critical ones still show.
  final bool doNotDisturb;

  /// What the lock screen shows of them.
  final NotificationPreviewMode lockPreview;

  /// A notification that pops up also turns the screen on.
  final bool wakeScreen;

  /// heads_up_notifications_enabled: they pop up over the apps.
  final bool headsUp;

  /// A pop-up is one line until it is expanded.
  final bool compactHeadsUp;

  /// less_boring_heads_up: only calls, alarms and messages pop up.
  final bool lessBoringHeadsUp;

  /// heads_up_timeout: how many seconds a pop-up stays.
  final int headsUpTimeout;

  static const int minHeadsUpTimeout = 1;
  static const int maxHeadsUpTimeout = 10;

  /// notification_row_transparency: the shade's cards let its blur through.
  final bool translucent;

  /// notification_row_transparency_lockscreen.
  final bool translucentLock;

  /// show_notification_snooze: a notification can be put off for a while.
  final bool snooze;

  /// Whether [notification] pops up over the apps. On the lock screen, and
  /// while the Dynamic Bar shows them ([dynamicBar]), only what can't wait
  /// does; what is critical, such as a ringing call or alarm, always does
  /// (a full-screen intent on Android, which no heads-up setting stops).
  bool popsUp(
    DesktopNotification notification, {
    bool locked = false,
    bool dynamicBar = false,
  }) {
    if (notification.urgency == DesktopNotificationUrgency.critical) {
      return true;
    }
    if (locked) return false;
    if (notification.call) return true;
    if (dynamicBar || !headsUp) return false;
    return !lessBoringHeadsUp ||
        notification.ringingAlarm ||
        notification.messages.isNotEmpty ||
        notification.category == 'msg' ||
        notification.category.startsWith('im');
  }

  ShellNotificationSettings copyWith({
    bool? doNotDisturb,
    NotificationPreviewMode? lockPreview,
    bool? wakeScreen,
    bool? headsUp,
    bool? compactHeadsUp,
    bool? lessBoringHeadsUp,
    int? headsUpTimeout,
    bool? translucent,
    bool? translucentLock,
    bool? snooze,
  }) {
    return ShellNotificationSettings(
      doNotDisturb: doNotDisturb ?? this.doNotDisturb,
      lockPreview: lockPreview ?? this.lockPreview,
      wakeScreen: wakeScreen ?? this.wakeScreen,
      headsUp: headsUp ?? this.headsUp,
      compactHeadsUp: compactHeadsUp ?? this.compactHeadsUp,
      lessBoringHeadsUp: lessBoringHeadsUp ?? this.lessBoringHeadsUp,
      headsUpTimeout: headsUpTimeout ?? this.headsUpTimeout,
      translucent: translucent ?? this.translucent,
      translucentLock: translucentLock ?? this.translucentLock,
      snooze: snooze ?? this.snooze,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'doNotDisturb': doNotDisturb,
    'lockPreview': lockPreview.name,
    'wakeScreen': wakeScreen,
    'headsUp': headsUp,
    'compactHeadsUp': compactHeadsUp,
    'lessBoringHeadsUp': lessBoringHeadsUp,
    'headsUpTimeout': headsUpTimeout,
    'translucent': translucent,
    'translucentLock': translucentLock,
    'snooze': snooze,
  };

  factory ShellNotificationSettings.fromJson(Object? value) {
    final json = value is Map ? value : const <Object?, Object?>{};
    const defaults = ShellNotificationSettings();
    bool on(String key, bool fallback) => switch (json[key]) {
      final bool on => on,
      _ => fallback,
    };
    return ShellNotificationSettings(
      doNotDisturb: on('doNotDisturb', defaults.doNotDisturb),
      lockPreview: json.containsKey('lockPreview')
          ? NotificationPreviewMode.parse(json['lockPreview'])
          : defaults.lockPreview,
      wakeScreen: on('wakeScreen', defaults.wakeScreen),
      headsUp: on('headsUp', defaults.headsUp),
      compactHeadsUp: on('compactHeadsUp', defaults.compactHeadsUp),
      lessBoringHeadsUp: on('lessBoringHeadsUp', defaults.lessBoringHeadsUp),
      headsUpTimeout: switch (json['headsUpTimeout']) {
        final num seconds when seconds.isFinite =>
          seconds.round().clamp(minHeadsUpTimeout, maxHeadsUpTimeout).toInt(),
        _ => defaults.headsUpTimeout,
      },
      translucent: on('translucent', defaults.translucent),
      translucentLock: on('translucentLock', defaults.translucentLock),
      snooze: on('snooze', defaults.snooze),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellNotificationSettings &&
        other.doNotDisturb == doNotDisturb &&
        other.lockPreview == lockPreview &&
        other.wakeScreen == wakeScreen &&
        other.headsUp == headsUp &&
        other.compactHeadsUp == compactHeadsUp &&
        other.lessBoringHeadsUp == lessBoringHeadsUp &&
        other.headsUpTimeout == headsUpTimeout &&
        other.translucent == translucent &&
        other.translucentLock == translucentLock &&
        other.snooze == snooze;
  }

  @override
  int get hashCode => Object.hash(
    doNotDisturb,
    lockPreview,
    wakeScreen,
    headsUp,
    compactHeadsUp,
    lessBoringHeadsUp,
    headsUpTimeout,
    translucent,
    translucentLock,
    snooze,
  );
}
