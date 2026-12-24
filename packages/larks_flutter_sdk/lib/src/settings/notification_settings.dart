import 'package:meta/meta.dart';

import '../models/desktop_notification.dart';
import '../models/notification_policy.dart';

/// Android's colours for the screen flash, as they lie over the screen.
enum ScreenFlashColor {
  blue(0x4D0000FE),
  azure(0x660080FF),
  cyan(0x4D00FFFF),
  springGreen(0x6600FF7F),
  green(0x6600FF01),
  chartreuse(0x6680FF00),
  yellow(0x66FFFF00),
  orange(0x66FF7F00),
  red(0x66FE0000),
  rose(0x4DFF017E),
  magenta(0x4DFF00FE),
  violet(0x667F00FF);

  const ScreenFlashColor(this.argb);

  final int argb;
}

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
    this.screenFlash = false,
    this.screenFlashColor = ScreenFlashColor.yellow,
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

  /// screen_flash_notification: the screen flashes for what alerts.
  final bool screenFlash;
  final ScreenFlashColor screenFlashColor;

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
    bool? screenFlash,
    ScreenFlashColor? screenFlashColor,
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
      screenFlash: screenFlash ?? this.screenFlash,
      screenFlashColor: screenFlashColor ?? this.screenFlashColor,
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
    'screenFlash': screenFlash,
    'screenFlashColor': screenFlashColor.name,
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
      screenFlash: on('screenFlash', defaults.screenFlash),
      screenFlashColor: ScreenFlashColor.values.firstWhere(
        (color) => color.name == json['screenFlashColor'],
        orElse: () => defaults.screenFlashColor,
      ),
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
        other.snooze == snooze &&
        other.screenFlash == screenFlash &&
        other.screenFlashColor == screenFlashColor;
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
    screenFlash,
    screenFlashColor,
  );
}
