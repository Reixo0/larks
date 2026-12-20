import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/tokens.dart' show ShellText;

import '../../core/motion/android_motion.dart'
    show AndroidInterpolators, androidDuration;
import '../../core/state/flashlight.dart';
import '../../core/state/reference_shell_controller.dart';
import '../notifications/notification_media.dart'
    show
        NotificationAppIcon,
        NotificationIconRequest,
        NotificationSmallIcon,
        notificationIconPathProvider;
import 'dynamic_bar_colors.dart';

// EvolutionX's Dynamic Bar (frameworks_base cnb, SystemUI axdynamicbar):
// events from the system and from notifications, ranked by priority, shown
// one at a time as a chip on the status bar's start side after the clock
// (where AOSP's ongoing-activity chips go). Swiping the chip sideways
// cycles the events. Stage 1 of Larks's port: the events Larks has a
// source for (media, charging, ringer, Bluetooth, torch, notifications)
// and the collapsed chip; the expanded panel, the lock screen chip and the
// remaining events come later.

/// How a clock event's chip text moves (PillIslandContent's TimerText,
/// StopwatchText, AudioRecText, CallTimerText).
enum DynamicBarClockKind {
  /// Time left to [DynamicBarClock.epochMs]: formatCountdownLong.
  countdown,

  /// Time since [DynamicBarClock.epochMs]: formatCountdownLong.
  elapsed,

  /// Time since, with tenths: formatStopwatch.
  stopwatch,

  /// Time since, mm:ss only: formatElapsedTime (a call).
  call,
}

/// A chip text that ticks; [paused] shows [pausedText] instead.
@immutable
class DynamicBarClock {
  const DynamicBarClock(
    this.kind,
    this.epochMs, {
    this.paused = false,
    this.pausedText = 'Paused',
  });

  final DynamicBarClockKind kind;
  final int epochMs;
  final bool paused;
  final String pausedText;

  /// How often the text changes.
  Duration get tick => kind == DynamicBarClockKind.stopwatch
      ? androidDuration(200)
      : androidDuration(500);

  String format(int nowMs) {
    if (paused) return pausedText;
    final ms = kind == DynamicBarClockKind.countdown
        ? epochMs - nowMs
        : nowMs - epochMs;
    final clamped = ms < 0 ? 0 : ms;
    final secs = clamped ~/ 1000;
    String two(int value) => value.toString().padLeft(2, '0');
    switch (kind) {
      case DynamicBarClockKind.countdown || DynamicBarClockKind.elapsed:
        final mins = secs ~/ 60;
        final hrs = mins ~/ 60;
        return hrs > 0
            ? '${two(hrs)}:${two(mins % 60)}:${two(secs % 60)}'
            : '${two(mins)}:${two(secs % 60)}';
      case DynamicBarClockKind.stopwatch:
        final hrs = secs ~/ 3600;
        final mins = (secs % 3600) ~/ 60;
        final tenths = (clamped % 1000) ~/ 100;
        return hrs > 0
            ? '$hrs:${two(mins)}:${two(secs % 60)}.$tenths'
            : '$mins:${two(secs % 60)}.$tenths';
      case DynamicBarClockKind.call:
        return '${two(secs ~/ 60)}:${two(secs % 60)}';
    }
  }

  @override
  bool operator ==(Object other) =>
      other is DynamicBarClock &&
      other.kind == kind &&
      other.epochMs == epochMs &&
      other.paused == paused &&
      other.pausedText == pausedText;

  @override
  int get hashCode => Object.hash(kind, epochMs, paused, pausedText);
}

/// One Dynamic Bar event (IslandEvent), with what its chip shows.
class DynamicBarEvent {
  const DynamicBarEvent({
    required this.id,
    required this.type,
    required this.priority,
    this.accent = dynamicBarBlue,
    this.icon,
    this.text = '',
    this.owner = '',
    this.media,
    this.notification,
    this.plainText = false,
    this.label = '',
    this.detail = '',
    this.clock,
  });

  final String id;
  final DynamicBarEventType type;
  final int priority;

  /// The event's colour (EventStyle.accent).
  final Color accent;
  final IconData? icon;
  final String text;

  /// The desktop entry of the app the event belongs to.
  final String owner;
  final MprisPlaybackState? media;
  final DesktopNotification? notification;

  /// labelSmall instead of labelSmallEmphasized (Bluetooth with battery).
  final bool plainText;

  /// The lock screen chip's own text (KeyguardPrimaryText) and the dimmer
  /// text after it (secondaryTextFor), where they differ from [text].
  final String label;
  final String detail;

  /// A ticking chip text (timer, stopwatch, recording, call), else [text].
  final DynamicBarClock? clock;

  /// The chip text as it reads now.
  String textAt(int nowMs) => clock?.format(nowMs) ?? text;
}

class DynamicBarState {
  const DynamicBarState({
    this.events = const [],
    this.pinned = 0,
    this.alert,
    this.locked = false,
    this.expanded = false,
    this.keyguardExpanded = false,
  });

  /// Highest priority first.
  final List<DynamicBarEvent> events;
  final int pinned;

  /// The new notification's alert (chip and card), for 4.5 s.
  final DesktopNotification? alert;
  final bool locked;

  /// The expanded panel is open (the chip was tapped).
  final bool expanded;

  /// The lock screen chip's card is open (AxDynamicBarKeyguardExpansion).
  final bool keyguardExpanded;

  /// What the lock screen chip shows (AxDynamicBarKeyguardChip): the top
  /// event, but with the music pill off (ax_dynamic_bar_keyguard_music_pill,
  /// 0 and no setting in Evolver) media gives way to the first other event.
  DynamicBarEvent? get keyguardEvent {
    final first = top;
    if (first == null || first.type != DynamicBarEventType.media) return first;
    return events
        .where((event) => event.type != DynamicBarEventType.media)
        .firstOrNull;
  }

  /// What the expanded panel lists: the events other than notifications,
  /// the one on the chip first (ExpandedIslandContent).
  List<DynamicBarEvent> get panel {
    final base = [
      for (final event in events)
        if (event.type != DynamicBarEventType.notification) event,
    ];
    final first = top;
    if (first == null || first.type == DynamicBarEventType.notification) {
      return base;
    }
    return [first, ...base.where((event) => event.id != first.id)];
  }

  DynamicBarState copyWith({int? pinned, bool? expanded}) => DynamicBarState(
    events: events,
    pinned: pinned ?? this.pinned,
    alert: alert,
    locked: locked,
    expanded: expanded ?? this.expanded,
    keyguardExpanded: keyguardExpanded,
  );

  DynamicBarEvent? get top =>
      events.isEmpty ? null : events[pinned.clamp(0, events.length - 1)];

  /// The chip's badge counts events other than notifications.
  int get count => events
      .where(
        (event) =>
            event.type != DynamicBarEventType.notification &&
            event.type != DynamicBarEventType.promoted,
      )
      .length;
}

final dynamicBarProvider =
    NotifierProvider<DynamicBarController, DynamicBarState>(
      DynamicBarController.new,
    );

class DynamicBarController extends Notifier<DynamicBarState> {
  // IslandEvent priorities and EventBehavior.autoDismissMs.
  static const int _torch = 97;
  static const int _freshNotification = 75;
  static const int _staleNotification = 15;
  static const int _mediaPlaying = 70;
  static const int _mediaPaused = 20;
  static const int _bluetooth = 60;
  static const int _charging = 50;
  static const int _ringer = 40;
  static const int _promoted = 72;
  static const int _call = 100;
  static const int _recording = 84;
  static const int _alarm = 48;
  static const int _timer = 45;
  static const int _stopwatch = 44;
  static const int _hotspot = 55;
  static const int _vpn = 35;
  static const int _clipboard = 25;
  static const int _appSwitch = 10;

  /// NotificationIslandManager's CLOCK_PACKAGES / ALARM_PACKAGES.
  static const Set<String> _clockPackages = {
    'com.google.android.deskclock',
    'com.android.deskclock',
  };
  static const String _deskClock = 'com.android.deskclock.action.';

  /// A timer's end while it is paused (its notification then says none).
  final Map<int, int> _timerEnds = {};

  /// A stopwatch's start, kept while its notification carries none.
  final Map<int, int> _stopwatchStarts = {};

  /// Alarms, with when each (re)posted: shown 5 s, 30 s while ringing.
  final Map<int, (DateTime, bool)> _alarms = {};

  /// The recording notification (AudioRecording) and its start.
  int? _recordingId;
  String _recordingOwner = '';
  int _recordingStart = 0;

  /// The clipboard entry the event shows; it stays until swiped away.
  DynamicBarEvent? _clipboardEvent;
  int? _clipboardId;
  DateTime? _clipboardAt;

  /// Settings arrive from disk just after the shell starts; a ringer
  /// "change" then is the saved mode loading, not the user.
  final DateTime _started = DateTime.now();
  static const Duration _chargingFor = Duration(milliseconds: 3000);
  static const Duration _ringerFor = Duration(milliseconds: 2500);
  static const Duration _notificationDecay = Duration(milliseconds: 5000);
  static const Duration _alertFor = Duration(milliseconds: 4500);

  /// Charging and ringer events, shown for a while.
  final Map<String, (DynamicBarEvent, Timer)> _timed = {};

  /// Devices that connected while the shell watched, newest last.
  final List<String> _newDevices = [];

  /// Notifications that became events, with when they last alerted.
  final Map<int, DateTime> _notified = {};
  Timer? _decay;
  Timer? _alertTimer;
  DesktopNotification? _alert;

  /// A finger is on the alert card: it stays.
  bool _alertHeld = false;
  bool _expanded = false;
  bool _keyguardExpanded = false;

  /// The charging event's time ran out while the panel showed it.
  bool _chargingPending = false;

  /// Events swiped away; each stays away until its source drops it.
  final Set<String> _dismissed = {};
  Timer? _emptyPanel;

  /// What the chip showed last (state cannot be read while building).
  DynamicBarState _last = const DynamicBarState();

  @override
  DynamicBarState build() {
    ref.onDispose(() {
      for (final (_, timer) in _timed.values) {
        timer.cancel();
      }
      _decay?.cancel();
      _alertTimer?.cancel();
      _emptyPanel?.cancel();
    });
    // The shade opening closes the panel.
    ref.listen(referenceShellProvider.select((s) => s.quickSettingsEngaged), (
      _,
      engaged,
    ) {
      if (!engaged) return;
      collapse();
      _clearAlert();
    });
    ref.listen(
      shellSettingsProvider.select((s) => s.statusBar),
      (_, _) => _update(),
    );
    ref.listen(mediaPlaybackProvider, (_, _) => _update());
    ref.listen(flashlightProvider.select((s) => s.on), (_, _) => _update());
    ref.listen(
      referenceShellProvider.select((s) => s.lockLayerVisible),
      (_, _) => _update(),
    );
    ref.listen(
      networkConnectivityProvider.select(
        (s) => (
          s.snapshot.hotspotActive,
          s.snapshot.hotspotSsid,
          s.snapshot.hotspotClientCount,
          s.snapshot.activeVpnName,
        ),
      ),
      (_, _) => _update(),
    );
    ref.listen(referenceShellProvider.select((s) => s.openAppWindows.length), (
      previous,
      next,
    ) {
      if (previous != null && previous != next) {
        _dismissed.remove('app_switch');
      }
      _update();
    });
    ref.listen(batteryProvider, (previous, next) {
      if (previous != null && !previous.charging && next.charging) {
        _show(
          DynamicBarEvent(
            id: 'charging',
            type: DynamicBarEventType.charging,
            priority: _charging,
            accent: dynamicBarGreen,
            icon: Icons.battery_charging_full,
            text: '${next.capacity ?? 0}%',
          ),
          _chargingFor,
        );
      }
      if (previous?.charging == true && !next.charging) {
        _drop('charging');
      }
    });
    ref.listen(shellSettingsProvider.select((s) => s.sound.ringerMode), (
      previous,
      next,
    ) {
      if (previous == null || previous == next) return;
      if (DateTime.now().difference(_started) < const Duration(seconds: 5)) {
        return;
      }
      final (icon, label, tone) = switch (next) {
        PhoneRingerMode.silent => (Icons.volume_off, 'Silent', dynamicBarRed),
        PhoneRingerMode.vibrate => (
          Icons.vibration,
          'Vibrate',
          dynamicBarOrange,
        ),
        PhoneRingerMode.normal => (Icons.volume_up, 'Ring', dynamicBarBlue),
      };
      _show(
        DynamicBarEvent(
          id: 'ringer_mode',
          type: DynamicBarEventType.ringer,
          priority: _ringer,
          accent: tone,
          icon: icon,
          text: label,
        ),
        _ringerFor,
      );
    });
    ref.listen(bluetoothProvider, (previous, next) {
      final connected = {
        for (final device in next.devices)
          if (device.connected) device.address,
      };
      _newDevices.removeWhere((address) => !connected.contains(address));
      if (previous != null) {
        final before = {
          for (final device in previous.devices)
            if (device.connected) device.address,
        };
        for (final address in connected.difference(before)) {
          _newDevices
            ..remove(address)
            ..add(address);
        }
      }
      _update();
    });
    ref.listen(desktopNotificationsProvider, (previous, next) {
      _notified.removeWhere((id, _) => !next.active.containsKey(id));
      if (_alert case final alert? when !next.active.containsKey(alert.id)) {
        _clearAlert();
      }
      if (previous != null) {
        for (final notification in next.active.values) {
          if (identical(previous.active[notification.id], notification) ||
              !notification.alert ||
              !_eligible(notification)) {
            continue;
          }
          _notified[notification.id] = DateTime.now();
          _raiseAlert(notification, next);
        }
      }
      _trackAlarms(previous, next);
      _trackRecording(previous, next);
      _update();
    });
    // SystemIslandManager's clipboard listener: each new copy. Larks only
    // marks an entry `active` when Flutter owns the selection (Managed), not
    // for external Wayland/X11/Android copies, so pick the latest capture.
    ref.listen(clipboardHistoryProvider, (previous, next) {
      ClipboardHistoryEntry? entry;
      for (final candidate in next.entries) {
        if (entry == null || candidate.capturedAt.isAfter(entry.capturedAt)) {
          entry = candidate;
        }
      }
      if (entry == null) return;
      final known = _clipboardId;
      final knownAt = _clipboardAt;
      _clipboardId = entry.id;
      _clipboardAt = entry.capturedAt;
      if (entry.capturedAt.isBefore(_started) ||
          (entry.id == known && entry.capturedAt == knownAt)) {
        return;
      }
      final image = entry.kind == ClipboardHistoryContentKind.image;
      final preview = image
          ? ''
          : entry.preview.trim().replaceAll(RegExp(r'\s+'), ' ');
      _dismissed.remove('clipboard');
      _clipboardEvent = DynamicBarEvent(
        id: 'clipboard',
        type: DynamicBarEventType.clipboard,
        priority: _clipboard,
        accent: dynamicBarIndigo,
        icon: Icons.content_copy,
        text: preview.isEmpty ? 'Copied' : preview,
        label: preview.isEmpty ? (image ? 'Image copied' : 'Copied') : preview,
      );
      _update();
    });
    return _compute();
  }

  /// onAlarmEvent: each post of an ongoing alarm shows it again, 5 s (30 s
  /// while it rings).
  void _trackAlarms(
    DesktopNotificationsState? previous,
    DesktopNotificationsState next,
  ) {
    _alarms.removeWhere((id, _) => !next.active.containsKey(id));
    for (final notification in next.active.values) {
      if (!_isAlarm(notification) ||
          identical(previous?.active[notification.id], notification)) {
        continue;
      }
      _dismissed.remove('alarm');
      _alarms[notification.id] = (
        DateTime.now(),
        notification.category == 'alarm',
      );
    }
  }

  /// The recording's notification turning into a finished one from the same
  /// app: "Saved" for 5 s (RecordingState.SAVED).
  void _trackRecording(
    DesktopNotificationsState? previous,
    DesktopNotificationsState next,
  ) {
    final id = _recordingId;
    if (id == null) return;
    final now = next.active[id];
    if (now != null && _recordingOf(now) != null) return;
    final owner = _recordingOwner;
    _recordingId = null;
    final saved = next.active.values
        .where(
          (notification) =>
              !notification.resident &&
              _ownerOf(notification) == owner &&
              !identical(previous?.active[notification.id], notification),
        )
        .firstOrNull;
    if (saved == null) return;
    _show(
      DynamicBarEvent(
        id: 'audio_recording',
        type: DynamicBarEventType.audioRecording,
        priority: _recording,
        accent: dynamicBarGreen,
        icon: Icons.check_circle,
        text: 'Saved',
        label: saved.summary.isEmpty ? saved.appName : saved.summary,
        owner: saved.desktopEntry,
        notification: saved,
      ),
      const Duration(seconds: 5),
    );
  }

  static String _ownerOf(DesktopNotification notification) =>
      notification.appPackage.isNotEmpty
      ? notification.appPackage
      : notification.desktopEntry.isNotEmpty
      ? notification.desktopEntry
      : notification.appName;

  bool _isClock(DesktopNotification notification) =>
      _clockPackages.contains(notification.appPackage);

  bool _isAlarm(DesktopNotification notification) =>
      notification.resident &&
      (notification.category == 'alarm' || _isClock(notification)) &&
      _clockKind(notification) == null;

  /// A DeskClock notification's kind (NotificationIslandManager): 'stopwatch',
  /// 'timer', or null for neither.
  String? _clockKind(DesktopNotification notification) {
    if (!_isClock(notification)) return null;
    final channel = notification.channelId.toLowerCase();
    final actions = notification.actions.where((a) => a.key != 'default');
    final labels = [for (final a in actions) a.label.toLowerCase()];
    final intents = {for (final a in actions) a.intent};
    bool has(String name) => intents.contains('$_deskClock$name');
    final stopwatch =
        [
          'START',
          'PAUSE',
          'RESET',
          'LAP',
          'SHOW',
        ].any((verb) => has('${verb}_STOPWATCH')) ||
        channel.contains('stopwatch') ||
        labels.any((label) => label.contains('lap'));
    if (stopwatch) return 'stopwatch';
    final timer =
        [
          'START',
          'PAUSE',
          'RESET',
          'SHOW',
        ].any((verb) => has('${verb}_TIMER')) ||
        has('ADD_MINUTE_TIMER') ||
        channel.contains('timer') ||
        channel.contains('firing') ||
        notification.countDown ||
        labels.any((label) => label.contains('+1') || label.contains('add'));
    return timer ? 'timer' : null;
  }

  /// An ongoing notification with Stop and Pause or Resume (a recorder):
  /// whether it is paused, or null when it is no recording.
  bool? _recordingOf(DesktopNotification notification) {
    if (!notification.resident ||
        notification.category == 'transport' ||
        _isClock(notification) ||
        notification.callType.isNotEmpty) {
      return null;
    }
    final media = ref.read(mediaPlaybackProvider).value;
    if (media != null &&
        media.available &&
        media.desktopEntry.isNotEmpty &&
        media.desktopEntry == notification.desktopEntry) {
      return null;
    }
    bool named(DesktopNotificationAction action, String word) =>
        action.intent == word.toUpperCase() ||
        action.label.toLowerCase().contains(word);
    final actions = [
      for (final action in notification.actions)
        if (action.key != 'default' &&
            (named(action, 'stop') ||
                named(action, 'pause') ||
                named(action, 'resume')))
          action,
    ];
    if (actions.length < 2 || !actions.any((a) => named(a, 'stop'))) {
      return null;
    }
    if (actions.any((a) => named(a, 'resume'))) return true;
    return false;
  }

  /// parseRecorderElapsedMs: "m:ss" or "h:mm:ss" in the text.
  static int? _elapsedIn(String text) {
    final match = RegExp(r'(\d+):(\d+)(?::(\d+))?').firstMatch(text);
    if (match == null) return null;
    final a = int.parse(match.group(1)!);
    final b = int.parse(match.group(2)!);
    final c = match.group(3) == null ? null : int.parse(match.group(3)!);
    return (c == null ? a * 60 + b : a * 3600 + b * 60 + c) * 1000;
  }

  /// The events notifications give besides notification events: calls,
  /// alarms, a clock's timer and stopwatch, a recording. Returns when the
  /// list must be built again (an alarm's time running out).
  DateTime? _notificationEvents(
    Map<int, DesktopNotification> active,
    DateTime now,
    List<DynamicBarEvent> events,
  ) {
    final nowMs = now.millisecondsSinceEpoch;
    DateTime? wake;
    void wakeAt(DateTime at) {
      if (wake == null || at.isBefore(wake!)) wake = at;
    }

    _timerEnds.removeWhere((id, _) => !active.containsKey(id));
    _stopwatchStarts.removeWhere((id, _) => !active.containsKey(id));
    var recording = false;
    for (final notification in active.values) {
      if (notification.groupSummary) continue;
      final id = notification.id;
      final title = notification.summary;
      // handleCallNotification: CallStyle, or a call ringing here.
      final callType = notification.callType;
      if ((callType == 'incoming' || callType == 'ongoing') ||
          notification.incomingCall) {
        final ongoing = callType == 'ongoing';
        events.add(
          DynamicBarEvent(
            id: 'call_$id',
            type: DynamicBarEventType.call,
            priority: _call,
            accent: dynamicBarGreen,
            icon: Icons.call,
            text: ongoing ? '' : 'Incoming Call',
            label: title.isEmpty ? 'Call' : title,
            owner: notification.desktopEntry,
            notification: notification,
            clock: ongoing
                ? DynamicBarClock(
                    DynamicBarClockKind.call,
                    notification.timeMs > 0 ? notification.timeMs : nowMs,
                  )
                : null,
          ),
        );
        continue;
      }
      switch (_clockKind(notification)) {
        case 'timer':
          // handleTimer: the end is `when` while it lies ahead, else the
          // chronometer's; paused, the end it had.
          final labels = [
            for (final a in notification.actions) a.label.toLowerCase(),
          ];
          final intents = {for (final a in notification.actions) a.intent};
          var end = notification.timeMs > nowMs
              ? notification.timeMs
              : (notification.chronometerMs > nowMs
                    ? notification.chronometerMs
                    : 0);
          final bool paused;
          if (intents.contains('${_deskClock}START_TIMER')) {
            paused = true;
          } else if (intents.contains('${_deskClock}PAUSE_TIMER')) {
            paused = false;
          } else {
            final pause = labels.any((label) => label.contains('pause'));
            final resume = labels.any(
              (label) =>
                  label.contains('resume') ||
                  label.contains('play') ||
                  (label.contains('start') && !label.contains('stop')),
            );
            // Google Clock's own notification offers only "Reset all
            // timers": with neither, an end ahead means it runs.
            paused =
                resume ||
                (!pause &&
                    end <= 0 &&
                    labels.where((l) => l != 'open').isNotEmpty);
          }
          final kept = _timerEnds[id];
          if (paused && kept != null && kept > 0) {
            end = kept;
          }
          if (!paused) _timerEnds[id] = end;
          // timerJob: gone 3 s after it ends.
          if (end > 0 && !paused) {
            final gone = DateTime.fromMillisecondsSinceEpoch(end + 3000);
            if (!now.isBefore(gone)) continue;
            wakeAt(gone);
          }
          final label = title.isEmpty ? 'Timer' : title;
          events.add(
            DynamicBarEvent(
              id: 'timer',
              type: DynamicBarEventType.timer,
              priority: _timer,
              accent: dynamicBarBlue,
              icon: Icons.timer,
              text: label,
              label: label,
              owner: notification.desktopEntry,
              notification: notification,
              clock: end > 0 || paused
                  ? DynamicBarClock(
                      DynamicBarClockKind.countdown,
                      end,
                      paused: paused,
                    )
                  : null,
            ),
          );
          continue;
        case 'stopwatch':
          final labels = [
            for (final a in notification.actions) a.label.toLowerCase(),
          ];
          final intents = {for (final a in notification.actions) a.intent};
          final bool running;
          if (intents.contains('${_deskClock}PAUSE_STOPWATCH') ||
              intents.contains('${_deskClock}LAP_STOPWATCH')) {
            running = true;
          } else if (intents.contains('${_deskClock}START_STOPWATCH')) {
            running = false;
          } else {
            running = labels.any(
              (l) => l.contains('pause') || l.contains('lap'),
            );
          }
          final start = notification.chronometerMs > 0
              ? notification.chronometerMs
              : (_stopwatchStarts[id] ?? nowMs);
          _stopwatchStarts[id] = start;
          events.add(
            DynamicBarEvent(
              id: 'stopwatch',
              type: DynamicBarEventType.stopwatch,
              priority: _stopwatch,
              accent: dynamicBarMint,
              icon: Icons.av_timer,
              label: title.isEmpty ? 'Stopwatch' : title,
              owner: notification.desktopEntry,
              notification: notification,
              clock: DynamicBarClock(
                DynamicBarClockKind.stopwatch,
                start,
                paused: !running,
              ),
            ),
          );
          continue;
      }
      if (_alarms[id] case (final at, final ringing)) {
        final gone = at.add(Duration(seconds: ringing ? 30 : 5));
        if (now.isBefore(gone)) {
          wakeAt(gone);
          final label = title.isEmpty ? 'Alarm' : title;
          events.add(
            DynamicBarEvent(
              id: 'alarm',
              type: DynamicBarEventType.alarm,
              priority: _alarm,
              accent: dynamicBarOrange,
              icon: Icons.alarm,
              text: label,
              label: label,
              owner: notification.desktopEntry,
              notification: notification,
            ),
          );
        }
        continue;
      }
      if (recording) continue;
      final paused = _recordingOf(notification);
      if (paused == null) continue;
      recording = true;
      // The start: the time in its text, else the one it had, else its
      // chronometer, else now.
      final elapsed = _elapsedIn(notification.body) ?? _elapsedIn(title);
      final int start;
      if (elapsed != null) {
        start = nowMs - elapsed;
      } else if (_recordingId == id && _recordingStart > 0) {
        start = _recordingStart;
      } else if (notification.chronometerMs > 0) {
        start = notification.chronometerMs;
      } else {
        start = nowMs;
      }
      _recordingId = id;
      _recordingOwner = _ownerOf(notification);
      _recordingStart = start;
      _timed.remove('audio_recording')?.$2.cancel();
      events.add(
        DynamicBarEvent(
          id: 'audio_recording',
          type: DynamicBarEventType.audioRecording,
          priority: _recording,
          accent: paused ? dynamicBarPausedGray : dynamicBarRed,
          icon: paused ? Icons.pause : Icons.mic,
          label: paused ? 'Paused' : 'Recording',
          owner: notification.desktopEntry,
          notification: notification,
          clock: DynamicBarClock(
            DynamicBarClockKind.elapsed,
            start,
            paused: paused,
            pausedText: DynamicBarClock(
              DynamicBarClockKind.elapsed,
              start,
            ).format(nowMs),
          ),
        ),
      );
    }
    return wake;
  }

  /// NotificationIslandManager: which notifications become events.
  bool _eligible(DesktopNotification notification) {
    // Ongoing ones (downloads among them) are never notification events.
    if (notification.resident ||
        !notification.clearable ||
        notification.groupSummary) {
      return false;
    }
    if (notification.urgency == DesktopNotificationUrgency.low) return false;
    final category = notification.category;
    if (category == 'transport') return false;
    if (category == 'service' && !notification.hasProgress) return false;
    // Calls and alarms are events of their own (later).
    if (notification.call || category == 'alarm') return false;
    final media = ref.read(mediaPlaybackProvider).value;
    if (media != null &&
        media.available &&
        media.desktopEntry.isNotEmpty &&
        media.desktopEntry == notification.desktopEntry) {
      return false;
    }
    return true;
  }

  /// showNotificationAlert: the compact chip for a new notification, unless
  /// Do not disturb or the silent ringer holds it back.
  void _raiseAlert(
    DesktopNotification notification,
    DesktopNotificationsState notifications,
  ) {
    final settings = ref.read(shellSettingsProvider);
    final bar = settings.statusBar;
    if (!bar.dynamicBar ||
        !bar.dynamicBarShows(DynamicBarEventType.notification)) {
      return;
    }
    if (ref.read(referenceShellProvider).lockLayerVisible) return;
    if (notifications.doNotDisturb ||
        settings.sound.ringerMode == PhoneRingerMode.silent) {
      return;
    }
    _alertTimer?.cancel();
    _alert = notification;
    if (!notification.hasProgress && !_alertHeld) {
      _alertTimer = Timer(_alertFor, _clearAlert);
    }
  }

  /// The alert card is touched (true) or let go: it stays while touched and
  /// times out afresh after.
  void holdAlert(bool held) {
    _alertHeld = held;
    _alertTimer?.cancel();
    _alertTimer = null;
    final alert = _alert;
    if (!held && alert != null && !alert.hasProgress) {
      _alertTimer = Timer(_alertFor, _clearAlert);
    }
  }

  /// The alert card was swiped away or acted on.
  void dismissAlert() => _clearAlert();

  /// A tap on the chip: the panel, when there is anything to list.
  void expand() {
    if (_last.locked || _last.panel.isEmpty) return;
    _expanded = true;
    _update();
  }

  /// A tap on the lock screen chip opens or closes its card.
  void toggleKeyguard() {
    if (_keyguardExpanded) {
      collapseKeyguard();
      return;
    }
    if (!_last.locked || _last.keyguardEvent == null) return;
    _keyguardExpanded = true;
    _update();
  }

  void collapseKeyguard() {
    if (!_keyguardExpanded) return;
    _keyguardExpanded = false;
    _update();
  }

  void collapse() {
    if (!_expanded) return;
    _expanded = false;
    _emptyPanel?.cancel();
    if (_chargingPending) {
      _chargingPending = false;
      _drop('charging');
      return;
    }
    _update();
  }

  /// A card swiped away: the flashlight goes off; any other event stays
  /// hidden until its source drops it (EventBehavior.suppressOnDismiss).
  void dismiss(DynamicBarEvent event) {
    if (event.type == DynamicBarEventType.torch) {
      unawaited(ref.read(flashlightProvider.notifier).toggle());
      return;
    }
    _timed.remove(event.id)?.$2.cancel();
    // clearClipboard: a swiped copy is gone, not only hidden.
    if (event.type == DynamicBarEventType.clipboard) {
      _clipboardEvent = null;
      _update();
      return;
    }
    _dismissed.add(event.id);
    _update();
  }

  void _clearAlert() {
    _alertTimer?.cancel();
    _alertTimer = null;
    if (_alert == null) return;
    _alert = null;
    _update();
  }

  void _show(DynamicBarEvent event, Duration duration) {
    _timed.remove(event.id)?.$2.cancel();
    _timed[event.id] = (event, Timer(duration, () => _drop(event.id)));
    _update();
  }

  void _drop(String id) {
    // Open cards do not time out while they are read.
    if (_expanded && id == 'charging' && _timed.containsKey(id)) {
      _chargingPending = true;
      return;
    }
    final removed = _timed.remove(id);
    if (removed == null) return;
    removed.$2.cancel();
    _update();
  }

  /// Swipes: the next or the previous event.
  void cycle(int step) {
    final events = _last.events;
    if (events.length <= 1) return;
    state = _last = _last.copyWith(
      pinned: (_last.pinned + step) % events.length,
    );
  }

  void _update() {
    state = _last = _compute();
  }

  DynamicBarState _compute() {
    final settings = ref.read(shellSettingsProvider).statusBar;
    final shell = ref.read(referenceShellProvider);
    final locked = shell.lockLayerVisible;
    if (!settings.dynamicBar) {
      _decay?.cancel();
      _expanded = false;
      _keyguardExpanded = false;
      return _last = DynamicBarState(locked: locked);
    }
    final now = DateTime.now();
    final events = <DynamicBarEvent>[..._timed.values.map((entry) => entry.$1)];

    final media = ref.read(mediaPlaybackProvider).value;
    if (media != null &&
        media.available &&
        media.title.isNotEmpty &&
        media.status != MprisPlaybackStatus.stopped) {
      final artist = media.artistLabel;
      events.add(
        DynamicBarEvent(
          id: 'media',
          type: DynamicBarEventType.media,
          priority: media.playing ? _mediaPlaying : _mediaPaused,
          icon: Icons.music_note,
          text: artist.isEmpty ? media.title : '${media.title} - $artist',
          owner: media.desktopEntry,
          media: media,
        ),
      );
    }

    if (ref.read(flashlightProvider).on) {
      events.add(
        const DynamicBarEvent(
          id: 'torch',
          type: DynamicBarEventType.torch,
          priority: _torch,
          accent: dynamicBarYellow,
          icon: Icons.flashlight_on,
          text: 'ON',
        ),
      );
    }

    if (_newDevices.isNotEmpty) {
      final address = _newDevices.last;
      final device = ref
          .read(bluetoothProvider)
          .devices
          .where((device) => device.address == address)
          .firstOrNull;
      if (device != null) {
        final name = device.name.isEmpty ? device.address : device.name;
        final battery = device.battery;
        events.add(
          DynamicBarEvent(
            id: 'bluetooth',
            type: DynamicBarEventType.bluetooth,
            priority: _bluetooth,
            icon: Icons.bluetooth,
            text: battery == null
                ? _take(name, 12)
                : '${_take(name, 8)} $battery%',
            plainText: battery != null,
            label: _take(name, 12),
            detail: battery == null ? '' : '$battery%',
          ),
        );
      }
    }

    final net = ref.read(networkConnectivityProvider).snapshot;
    if (net.hotspotActive) {
      final count = net.hotspotClientCount;
      events.add(
        DynamicBarEvent(
          id: 'hotspot',
          type: DynamicBarEventType.hotspot,
          priority: _hotspot,
          accent: dynamicBarTeal,
          icon: Icons.wifi_tethering,
          text: count > 0 ? '$count' : 'Hotspot',
          label: 'Hotspot',
          detail: count == 0
              ? 'Active'
              : (count == 1 ? '1 device' : '$count devices'),
        ),
      );
    }

    if (net.activeVpnName case final vpnName?) {
      events.add(
        DynamicBarEvent(
          id: 'vpn',
          type: DynamicBarEventType.vpn,
          priority: _vpn,
          accent: dynamicBarIndigo,
          icon: Icons.vpn_key,
          text: 'VPN',
          label: vpnName,
          detail: 'Connected',
        ),
      );
    }

    if (!locked && shell.openAppWindows.isNotEmpty) {
      final count = shell.openAppWindows.length;
      events.add(
        DynamicBarEvent(
          id: 'app_switch',
          type: DynamicBarEventType.appSwitch,
          priority: _appSwitch,
          accent: dynamicBarBlue,
          icon: Icons.apps,
          text: '$count',
          label: 'Recent apps',
          detail: count == 1 ? '1 open' : '$count open',
        ),
      );
    }

    final active = ref.read(desktopNotificationsProvider).active;
    final clockWake = _notificationEvents(active, now, events);
    if (_clipboardEvent case final clipboard?) events.add(clipboard);
    // NotificationIslandManager: an ongoing notification with progress (a
    // download, an upload) is a promoted ongoing event while it lasts.
    for (final notification in active.values) {
      if (!notification.hasProgress ||
          (notification.clearable && !notification.resident) ||
          notification.groupSummary) {
        continue;
      }
      final base = notification.summary.isNotEmpty
          ? notification.summary
          : notification.appName;
      final percent = '${notification.progress.clamp(0, 100)}%';
      final body = notification.body.trim();
      events.add(
        DynamicBarEvent(
          id: 'promoted_${notification.id}',
          type: DynamicBarEventType.promoted,
          priority: _promoted,
          text: base.isEmpty ? percent : '$base \u00b7 $percent',
          label: base,
          detail:
              body.isEmpty ||
                  body.toLowerCase() == base.toLowerCase() ||
                  body.toLowerCase() == notification.appName.toLowerCase()
              ? ''
              : _take(body, 20),
          owner: notification.desktopEntry,
          notification: notification,
        ),
      );
    }
    DateTime? nextDecay;
    for (final MapEntry(key: id, value: at) in _notified.entries) {
      final notification = active[id];
      if (notification == null) continue;
      final fresh = now.difference(at) < _notificationDecay;
      if (fresh) {
        final decay = at.add(_notificationDecay);
        if (nextDecay == null || decay.isBefore(nextDecay)) nextDecay = decay;
      }
      events.add(
        DynamicBarEvent(
          id: 'notification_$id',
          type: DynamicBarEventType.notification,
          priority: fresh ? _freshNotification : _staleNotification,
          icon: Icons.notifications,
          text: notification.summary,
          owner: notification.desktopEntry,
          notification: notification,
        ),
      );
    }
    if (clockWake != null &&
        (nextDecay == null || clockWake.isBefore(nextDecay))) {
      nextDecay = clockWake;
    }
    _decay?.cancel();
    _decay = nextDecay == null
        ? null
        : Timer(nextDecay.difference(now), _update);

    _dismissed.retainWhere((id) => events.any((event) => event.id == id));
    events.removeWhere((event) => _dismissed.contains(event.id));

    final shown =
        events
            .where(
              (event) =>
                  settings.dynamicBarShows(event.type) &&
                  !(locked &&
                      (event.type == DynamicBarEventType.notification ||
                          event.type == DynamicBarEventType.charging ||
                          event.type == DynamicBarEventType.appSwitch)),
            )
            .toList()
          ..sort((a, b) => b.priority.compareTo(a.priority));

    // AxDynamicBarInteractor: a new event takes the chip; otherwise the
    // shown one stays where it went.
    final before = _last;
    final oldIds = {for (final event in before.events) event.id};
    final pinnedId = before.top?.id;
    var pinned = shown.indexWhere((event) => !oldIds.contains(event.id));
    if (pinned < 0) {
      pinned = pinnedId == null
          ? 0
          : shown.indexWhere((event) => event.id == pinnedId);
    }
    if (pinned < 0) pinned = 0;
    if (locked) _expanded = false;
    var next = DynamicBarState(
      events: shown,
      pinned: pinned,
      alert: _alert,
      locked: locked,
      expanded: _expanded,
    );
    if (!locked || next.keyguardEvent == null) _keyguardExpanded = false;
    next = DynamicBarState(
      events: shown,
      pinned: pinned,
      alert: _alert,
      locked: locked,
      expanded: _expanded,
      keyguardExpanded: _keyguardExpanded,
    );
    // Nothing left to list: the panel closes a moment later.
    _emptyPanel?.cancel();
    if (_expanded && next.panel.isEmpty) {
      _emptyPanel = Timer(const Duration(milliseconds: 200), collapse);
    }
    return _last = next;
  }

  static String _take(String text, int count) =>
      text.characters.take(count).toString();
}

/// The collapsed chip (AxDynamicBarChip), for the status bar's start side.
class StatusDynamicBar extends ConsumerStatefulWidget {
  const StatusDynamicBar({super.key, required this.dp, this.gap = 0});

  final double dp;

  /// Space before the chip (ongoing_activity_chip_margin_start when
  /// something stands before it).
  final double gap;

  @override
  ConsumerState<StatusDynamicBar> createState() => _StatusDynamicBarState();
}

class _StatusDynamicBarState extends ConsumerState<StatusDynamicBar>
    with SingleTickerProviderStateMixin {
  /// The media progress moves on its own: redraw while it plays.
  Timer? _tick;
  double _dragX = 0;
  late final AnimationController _squish = AnimationController(
    vsync: this,
    duration: androidDuration(400),
  );

  @override
  void dispose() {
    _tick?.cancel();
    _squish.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dynamicBarProvider);
    final alert = state.alert;
    final event = state.top;
    // AxDynamicBarInteractor.onPanelExpandedChanged: the shade hides the
    // chip while it is open.
    final shade = ref.watch(
      referenceShellProvider.select((s) => s.quickSettingsEngaged),
    );
    final visible = !state.locked && !shade && (alert != null || event != null);
    final dp = widget.dp;
    Widget chip = const SizedBox.shrink(key: ValueKey('none'));
    if (visible) {
      chip = _DynamicChip(
        key: ValueKey(alert == null ? event!.id : 'alert:${alert.id}'),
        event: alert == null ? event : null,
        alert: alert,
        count: state.count,
        dp: dp,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // A tap opens the panel, or closes it when open.
      onTap: visible
          ? () {
              unawaited(_squish.forward(from: 0));
              final controller = ref.read(dynamicBarProvider.notifier);
              if (state.expanded) {
                controller.collapse();
              } else {
                controller.expand();
              }
            }
          : null,
      onHorizontalDragStart: (_) => _dragX = 0,
      onHorizontalDragUpdate: (details) => _dragX += details.delta.dx,
      onHorizontalDragEnd: (_) {
        if (_dragX.abs() < 8 * dp) return;
        ref.read(dynamicBarProvider.notifier).cycle(_dragX > 0 ? -1 : 1);
      },
      child: AnimatedBuilder(
        animation: _squish,
        builder: (context, child) {
          if (!_squish.isAnimating) return child!;
          // Keyframes: 1 -> 0.95 at 120 ms -> 0.97 at 260 ms -> 1 at 400 ms.
          final t = _squish.value * 400;
          final double scale;
          if (t < 120) {
            scale = 1.0 - 0.05 * Curves.fastOutSlowIn.transform(t / 120);
          } else if (t < 260) {
            scale =
                0.95 + 0.02 * Curves.fastOutSlowIn.transform((t - 120) / 140);
          } else {
            scale =
                0.97 + 0.03 * Curves.fastOutSlowIn.transform((t - 260) / 140);
          }
          return Transform.scale(scale: scale, child: child);
        },
        child: AnimatedSize(
          duration: androidDuration(350),
          curve: AndroidInterpolators.emphasizedDecelerate,
          alignment: AlignmentDirectional.centerStart,
          child: AnimatedSwitcher(
            duration: androidDuration(250),
            reverseDuration: androidDuration(150),
            switchInCurve: AndroidInterpolators.emphasizedDecelerate,
            switchOutCurve: AndroidInterpolators.emphasizedAccelerate,
            layoutBuilder: (current, previous) => Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [...previous, ?current],
            ),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
                child: child,
              ),
            ),
            child: visible
                ? Padding(
                    key: chip.key,
                    // The chip's own 4 dp before and 2 dp after it.
                    padding: EdgeInsetsDirectional.only(
                      start: 4 * dp,
                      end: 2 * dp,
                    ),
                    child: chip,
                  )
                : chip,
          ),
        ),
      ),
    );
  }
}

/// AxDynamicBarChip as the owner's build draws it (2026-09-11): a 24 dp
/// pill in the event's colour (solid), 6 dp before and 8 dp after its
/// content, at least 25 and at most 90 dp wide: an icon, 4 dp, the text
/// (labelSmall semi-bold) and the event count; a 2 dp progress line along
/// the bottom for downloads and notifications with progress.
class _DynamicChip extends ConsumerWidget {
  const _DynamicChip({
    super.key,
    required this.event,
    required this.alert,
    required this.count,
    required this.dp,
  });

  final DynamicBarEvent? event;
  final DesktopNotification? alert;
  final int count;
  final double dp;

  // AOSP ongoing_activity_chip_max_text_width.
  static const double _maxText = 74;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notification = alert ?? event?.notification;
    final accent = dynamicBarAccent(ref, event, alert: alert);
    final content = dynamicBarContentOn(accent);
    final progress = _progress(notification);
    Widget body = Padding(
      padding: EdgeInsetsDirectional.only(start: 6 * dp, end: 8 * dp),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: alert != null
            ? [
                _appIcon(alert!),
                SizedBox(width: 4 * dp),
                _label(alert!.appName, content),
              ]
            : _eventRow(event!, content, accent),
      ),
    );
    if (progress != null) {
      body = CustomPaint(
        foregroundPainter: _ProgressPainter(
          progress: progress,
          track: Color.lerp(accent, content, 0.2)!,
          fill: Color.lerp(accent, content, 0.6)!,
          height: 2 * dp,
        ),
        child: body,
      );
    }
    return Center(
      widthFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: 25 * dp, maxWidth: 90 * dp),
        child: AnimatedContainer(
          duration: androidDuration(200),
          height: 24 * dp,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(12 * dp),
          ),
          clipBehavior: Clip.antiAlias,
          child: body,
        ),
      ),
    );
  }

  /// chipProgressFor without the media's: downloads and notifications.
  static double? _progress(DesktopNotification? notification) {
    if (notification == null || !notification.hasProgress) return null;
    return (notification.progress / 100).clamp(0.0, 1.0);
  }

  /// PillPrimary: labelSmall (11 sp) semi-bold, no font padding.
  TextStyle _text(Color color) => ShellText.base.copyWith(
    fontFamily: ShellText.clockFontFamily,
    fontSize: 11 * dp,
    height: 16 / 11,
    letterSpacing: 0.5 * dp,
    color: color,
    fontVariations: const [
      FontVariation('wght', 600),
      FontVariation('ROND', 100),
    ],
  );

  Widget _label(String text, Color color, {double? max}) => Flexible(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: (max ?? _maxText) * dp),
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
        textScaler: TextScaler.noScaling,
        style: _text(color),
      ),
    ),
  );

  Widget _appIcon(DesktopNotification notification) => SizedBox.square(
    dimension: 16 * dp,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8 * dp),
      child: NotificationAppIcon(notification: notification),
    ),
  );

  List<Widget> _eventRow(DynamicBarEvent event, Color content, Color accent) {
    final Widget icon;
    final notification = event.notification;
    final media = event.media;
    var text = event.text;
    var textColor = content;
    if (media != null) {
      icon = _MediaIcon(media: media, dp: dp);
      // MediaTitleText: the track (else the artist), dimmed while paused.
      text = media.title.isNotEmpty
          ? media.title
          : (media.artistLabel.isNotEmpty ? media.artistLabel : 'Music');
      if (!media.playing) textColor = content.withValues(alpha: 0.4);
    } else if (event.type == DynamicBarEventType.promoted &&
        notification != null) {
      // The notification's own icon, in the chip's text colour.
      final small = notification.smallIcon;
      icon = SizedBox.square(
        dimension: 16 * dp,
        child: small != null
            ? NotificationSmallIcon(image: small, color: content)
            : _appIcon(notification),
      );
    } else if (notification != null &&
        (event.type == DynamicBarEventType.notification ||
            event.type == DynamicBarEventType.call)) {
      // CallPillIcon: the app's icon too.
      icon = _appIcon(notification);
    } else {
      icon = Icon(event.icon, size: 14 * dp, color: content);
    }
    return [
      icon,
      SizedBox(width: 4 * dp),
      if (notification != null &&
          event.type == DynamicBarEventType.notification &&
          event.text.isEmpty)
        Icon(Icons.notifications, size: 14 * dp, color: dynamicBarBlue)
      else if (event.clock case final clock?)
        Flexible(
          child: DynamicBarClockText(
            clock: clock,
            // PillMono: tabular figures in Google Sans Flex so digits match
            // the chip face without jittering as the clock ticks.
            style: _text(textColor)
                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        )
      else
        _label(text, textColor, max: media != null ? 90 : null),
      if (count > 1) ...[
        SizedBox(width: 4 * dp),
        Container(
          height: 14 * dp,
          constraints: BoxConstraints(minWidth: 14 * dp),
          padding: EdgeInsets.symmetric(horizontal: 3 * dp),
          decoration: BoxDecoration(
            color: Color.lerp(accent, content, 0.3),
            borderRadius: BorderRadius.circular(7 * dp),
          ),
          alignment: Alignment.center,
          child: Text(
            '$count',
            maxLines: 1,
            textScaler: TextScaler.noScaling,
            style: _text(content).copyWith(fontSize: 8 * dp, height: 1),
          ),
        ),
      ],
    ];
  }
}

/// A [DynamicBarClock]'s text, redrawn as it changes.
class DynamicBarClockText extends StatefulWidget {
  const DynamicBarClockText({
    super.key,
    required this.clock,
    required this.style,
  });

  final DynamicBarClock clock;
  final TextStyle style;

  @override
  State<DynamicBarClockText> createState() => _DynamicBarClockTextState();
}

class _DynamicBarClockTextState extends State<DynamicBarClockText> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant DynamicBarClockText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clock != widget.clock) _start();
  }

  void _start() {
    _tick?.cancel();
    _tick = widget.clock.paused
        ? null
        : Timer.periodic(widget.clock.tick, (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    widget.clock.format(DateTime.now().millisecondsSinceEpoch),
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.clip,
    textScaler: TextScaler.noScaling,
    style: widget.style,
  );
}

/// The colour of [event]'s chip and cards (chipAccentColorFor): the
/// media's colour darkened to 0.35 (the default purple without one); a
/// notification's app icon colour, kept readable; else the event's own.
Color dynamicBarAccent(
  WidgetRef ref,
  DynamicBarEvent? event, {
  DesktopNotification? alert,
  bool chip = true,
}) {
  final notification = alert ?? event?.notification;
  if (alert != null || event?.type == DynamicBarEventType.notification) {
    final path = ref
        .watch(
          notificationIconPathProvider(
            NotificationIconRequest(
              appIcon: notification!.appIcon,
              desktopEntry: notification.desktopEntry,
              appName: notification.appName,
            ),
          ),
        )
        .value;
    final color = path == null
        ? null
        : ref.watch(dynamicBarIconColorProvider(path)).value;
    if (color != null) return dynamicBarEnsureContrast(color, dark: true);
    return dynamicBarBlue;
  }
  final media = event?.media;
  if (media != null) {
    final color = ref.watch(dynamicBarMediaColorProvider(media.artUrl)).value;
    if (color == null) return dynamicBarMediaDefault;
    return chip ? dynamicBarDarken(color) : color;
  }
  return event?.accent ?? dynamicBarBlue;
}

/// MediaPillIcon: the album art in a 16 dp circle, else the orange
/// waveform on orange at 0.42.
class _MediaIcon extends StatelessWidget {
  const _MediaIcon({required this.media, required this.dp});

  final MprisPlaybackState media;
  final double dp;

  @override
  Widget build(BuildContext context) {
    final art = _art(media.artUrl);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dynamicBarOrange.withValues(alpha: 0.42),
      ),
      child: Center(
        child: Icon(Icons.graphic_eq, size: 10 * dp, color: dynamicBarOrange),
      ),
    );
    return SizedBox.square(
      dimension: 16 * dp,
      child: art == null
          ? fallback
          : ClipOval(
              child: Image(
                image: ResizeImage(
                  art,
                  width: (16 * dp * 3).round(),
                  allowUpscaling: false,
                ),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => fallback,
              ),
            ),
    );
  }

  static ImageProvider? _art(String url) {
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    if (uri.scheme == 'file') return FileImage(File(uri.toFilePath()));
    if (uri.scheme.isEmpty && url.startsWith('/')) return FileImage(File(url));
    return null;
  }
}

/// The 2 dp progress line along the chip's bottom.
class _ProgressPainter extends CustomPainter {
  const _ProgressPainter({
    required this.progress,
    required this.track,
    required this.fill,
    required this.height,
  });

  final double progress;
  final Color track;
  final Color fill;
  final double height;

  @override
  void paint(Canvas canvas, Size size) {
    final top = size.height - height;
    canvas.drawRect(
      Rect.fromLTWH(0, top, size.width, height),
      Paint()..color = track,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, top, size.width * progress, height),
      Paint()..color = fill,
    );
  }

  @override
  bool shouldRepaint(_ProgressPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}
