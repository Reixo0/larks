import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/state.dart' show larksBridgeProvider;
import 'package:larks_flutter_sdk/settings.dart';

/// Android's ColorDisplayService and UiModeManagerService: turns Night Light
/// and the dark theme on and off by their schedules, and tints the screen
/// while Night Light is on. What the user switches by hand holds until the
/// schedule's next turn. The always-on display's schedule turns its setting
/// the same way (EvolutionX's AutoAODService). Extra dim and LiveDisplay share the tint. Night Light turns at
/// once; the dark theme waits
/// until the screen is off, so nothing changes under the user's eyes.
final daySchedulesProvider = NotifierProvider<DaySchedulesController, void>(
  DaySchedulesController.new,
);

class DaySchedulesController extends Notifier<void> {
  /// ColorDisplayService.TRANSITION_DURATION. Each step holds the
  /// compositor for a frame, so they are few.
  static const Duration _fade = Duration(seconds: 3);
  static const Duration _fadeStep = Duration(milliseconds: 60);

  /// A timer does not run while the phone sleeps and knows nothing of a
  /// clock set anew, so the schedules are looked at at least this often.
  static const Duration _look = Duration(minutes: 1);

  static const List<double> _plain = <double>[1, 1, 1];

  /// When each was last switched, by hand or by its schedule; null after
  /// its schedule changed, which then decides.
  DateTime? _nightChanged;
  DateTime? _darkChanged;
  DateTime? _alwaysOnChanged;

  /// When the dark schedule was last changed: it too waits for the screen.
  DateTime? _darkConfigured;

  ShellDisplaySettings? _display;
  (DaySchedule, bool)? _alwaysOn;
  bool _dark = true;
  bool _screenOn = true;
  DateTime _screenOnSince = DateTime.now();
  bool _syncing = false;

  List<double> _shown = _plain;
  List<double> _target = _plain;
  ScreenMixing _mixing = ScreenMixing.plain;
  Timer? _next;
  Timer? _fading;

  @override
  void build() {
    final (night, dark, alwaysOn) = _load();
    _nightChanged = night;
    _darkChanged = dark;
    _alwaysOnChanged = alwaysOn;
    ref.listen(
      shellSettingsProvider.select((s) => s.display),
      (_, _) => _soon(),
    );
    ref.listen(
      shellSettingsProvider.select((s) => s.accessibility),
      (_, _) => _soon(),
    );
    ref.listen(shellSettingsProvider.select(_isDark), (_, _) => _soon());
    ref.listen(shellSettingsProvider.select(_alwaysOnOf), (_, _) => _soon());
    ref.listen(shellSettingsSyncStatusProvider, (_, _) => _soon());
    final lifecycle = AppLifecycleListener(
      onStateChange: (state) => _screenChanged(_lit(state)),
    );
    final state = WidgetsBinding.instance.lifecycleState;
    _screenOn = state == null || _lit(state);
    // The always-on display keeps the shell drawing.
    final ambient = ref
        .read(larksBridgeProvider)
        .ambientDisplay
        .listen((on) => _screenChanged(!on));
    ref.onDispose(() {
      _next?.cancel();
      _fading?.cancel();
      lifecycle.dispose();
      unawaited(ambient.cancel());
    });
    _soon();
  }

  static bool _lit(AppLifecycleState state) =>
      state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;

  static bool _isDark(ShellSettings settings) =>
      settings.appearance.colorSchemePreference !=
      DesktopColorSchemePreference.preferLight;

  static (DaySchedule, bool) _alwaysOnOf(ShellSettings settings) => (
    settings.lockScreen.alwaysOnSchedule,
    settings.lockScreen.alwaysOnDisplay,
  );

  void _screenChanged(bool on) {
    if (on && ref.read(larksBridgeProvider).ambientDisplayActive) return;
    if (on == _screenOn) return;
    // Coming back, a turn that passed while it was dark still counts as
    // passed then.
    if (on) _screenOnSince = DateTime.now();
    _screenOn = on;
    _soon();
  }

  /// A change of settings can come in parts: they are looked at together.
  void _soon() {
    if (_syncing) return;
    _syncing = true;
    scheduleMicrotask(() {
      _syncing = false;
      if (ref.mounted) _sync();
    });
  }

  void _sync() {
    if (ref.read(shellSettingsSyncStatusProvider).phase !=
        ShellSettingsSyncPhase.ready) {
      return;
    }
    final settings = ref.read(shellSettingsProvider);
    final before = _display;
    if (before == null && _booted() && !settings.display.extraDimPersist) {
      if (settings.display.extraDim) {
        ref.read(shellSettingsProvider.notifier).setExtraDim(false);
        // The change comes back here.
        return;
      }
    }
    final display = settings.display;
    final dark = _isDark(settings);
    final alwaysOn = _alwaysOnOf(settings);
    final now = DateTime.now();
    if (before != null) {
      var changed = false;
      if (display.nightLightSchedule != before.nightLightSchedule) {
        _nightChanged = null;
        changed = true;
      } else if (display.nightLight != before.nightLight) {
        _nightChanged = now;
        changed = true;
      }
      if (display.darkSchedule != before.darkSchedule) {
        _darkChanged = null;
        _darkConfigured = now;
        changed = true;
      } else if (dark != _dark) {
        _darkChanged = now;
        changed = true;
      }
      if (_alwaysOn case (final schedule, final on)) {
        if (alwaysOn.$1 != schedule) {
          _alwaysOnChanged = null;
          changed = true;
        } else if (alwaysOn.$2 != on) {
          _alwaysOnChanged = now;
          changed = true;
        }
      }
      if (changed) _save();
    }
    _display = display;
    _dark = dark;
    _alwaysOn = alwaysOn;
    _tint(display, before);
    _turn(display, dark, alwaysOn, now);
  }

  /// Switches what its schedule wants otherwise, then waits for the next
  /// turn. A switch comes back through the settings.
  void _turn(
    ShellDisplaySettings display,
    bool dark,
    (DaySchedule, bool) alwaysOn,
    DateTime now,
  ) {
    _next?.cancel();
    _next = null;
    final sun =
        display.nightLightSchedule.sun ||
        display.darkSchedule.sun ||
        alwaysOn.$1.sun;
    final place = sun ? _place() : null;
    final controller = ref.read(shellSettingsProvider.notifier);
    final night = display.nightLightSchedule.at(now, place: place);
    if (night != null) {
      final on = night.wanted(
        current: display.nightLight,
        changed: _nightChanged,
      );
      if (on != display.nightLight) controller.setNightLight(on);
    }
    final theme = display.darkSchedule.at(now, place: place);
    if (theme != null) {
      final on = theme.wanted(current: dark, changed: _darkChanged);
      if (on != dark && _unseen(theme.since)) controller.setDarkTheme(on);
    }
    final ambient = alwaysOn.$1.at(now, place: place);
    if (ambient != null) {
      final on = ambient.wanted(
        current: alwaysOn.$2,
        changed: _alwaysOnChanged,
      );
      if (on != alwaysOn.$2) controller.setAlwaysOnDisplay(on);
    }
    if (night == null && theme == null && ambient == null) return;
    var wait = _look;
    for (final until in [night?.until, theme?.until, ambient?.until]) {
      if (until == null) continue;
      final left = until.difference(now) + const Duration(milliseconds: 50);
      if (left < wait) wait = left;
    }
    _next = Timer(wait, _soon);
  }

  /// Whether the theme may change now: the screen is off, or was when the
  /// change was due.
  bool _unseen(DateTime due) {
    if (!_screenOn) return true;
    final configured = _darkConfigured;
    return due.isBefore(_screenOnSince) &&
        (configured == null || configured.isBefore(_screenOnSince));
  }

  void _tint(ShellDisplaySettings display, ShellDisplaySettings? before) {
    final target = display.tint;
    final mixing = ScreenMixing.of(
      ref.read(shellSettingsProvider).accessibility,
      readingMode: display.readingMode,
    );
    final mixed = mixing != _mixing;
    _mixing = mixing;
    if (listEquals(target, _target)) {
      if (mixed) _show(_shown);
      return;
    }
    _target = target;
    _fading?.cancel();
    _fading = null;
    // They fade in and out; the intensities follow their sliders, and a
    // restart comes back as it was.
    final switched =
        before != null &&
        (before.nightLight != display.nightLight ||
            before.extraDim != display.extraDim);
    if (!switched || !_screenOn) {
      _show(target);
      return;
    }
    final from = _shown;
    final watch = Stopwatch()..start();
    _fading = Timer.periodic(_fadeStep, (timer) {
      final t = (watch.elapsedMicroseconds / _fade.inMicroseconds).clamp(
        0.0,
        1.0,
      );
      if (t == 1) timer.cancel();
      _show(<double>[
        for (var i = 0; i < 3; i++) from[i] + (target[i] - from[i]) * t,
      ]);
    });
  }

  /// Whether this is the first shell since the phone started: the runtime
  /// folder is made anew with each start.
  static bool _booted() {
    final folder = Platform.environment['XDG_RUNTIME_DIR'];
    if (folder == null) return false;
    try {
      final mark = File('$folder/larks-extra-dim');
      if (mark.existsSync()) return false;
      mark.createSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  void _show(List<double> gains) {
    _shown = gains;
    ref.read(larksBridgeProvider).setDisplayTint(gains, mixing: _mixing);
  }

  /// The time zone's city: near enough for the sunset, and no app or
  /// service learns where the phone is.
  static GeoPlace? _place() {
    try {
      final zone = Link('/etc/localtime').targetSync().split('zoneinfo/').last;
      if (zone == _zone) return _zonePlace;
      _zonePlace = GeoPlace.ofZone(
        zone,
        File('/usr/share/zoneinfo/zone.tab').readAsStringSync(),
      );
      _zone = zone;
      return _zonePlace;
    } on FileSystemException {
      return null;
    }
  }

  static String? _zone;
  static GeoPlace? _zonePlace;

  static File? _file() {
    final home = Platform.environment['HOME'];
    return home == null ? null : File('$home/.config/larks/day-schedules.json');
  }

  static (DateTime?, DateTime?, DateTime?) _load() {
    try {
      final data = jsonDecode(_file()!.readAsStringSync());
      DateTime? time(String key) {
        final value = data is Map ? data[key] : null;
        return value is int ? DateTime.fromMillisecondsSinceEpoch(value) : null;
      }

      return (time('nightLight'), time('dark'), time('alwaysOn'));
    } on Object {
      return (null, null, null);
    }
  }

  void _save() {
    try {
      final file = _file();
      file?.parent.createSync(recursive: true);
      file?.writeAsStringSync(
        jsonEncode(<String, int>{
          'nightLight': ?_nightChanged?.millisecondsSinceEpoch,
          'dark': ?_darkChanged?.millisecondsSinceEpoch,
          'alwaysOn': ?_alwaysOnChanged?.millisecondsSinceEpoch,
        }),
      );
    } on FileSystemException catch (error) {
      debugPrint('schedules not saved: $error');
    }
  }
}
