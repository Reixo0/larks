import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'adaptive_brightness_curve.dart';
import 'game_session.dart' show gameProfileProvider;

/// Adaptive brightness (Android's AutomaticBrightnessController with the
/// owner's EvolutionX values): while it is on and the screen is lit, the
/// light sensor sets the backlight through [AdaptiveBrightnessCurve]. The
/// ambient level follows the sensor only past hysteresis (10% up, 20% down,
/// config_ambient{Brightening,Darkening}Thresholds) held for 2 s up and 4 s
/// down (half of config_autoBrightness*LightDebounce, by the owner's choice), averaged over 1 s and 4 s
/// (ambientLightHorizonShort/Long). Moving the slider meanwhile sets the
/// user's adjustment, kept like Android's screen_auto_brightness_adj.
/// The switch is `display.adaptiveBrightness` in the settings, where Phone
/// Settings has it too; the adjustment is kept in
/// `~/.config/larks/adaptive-brightness.json`, which once held both.
class AdaptiveBrightnessState {
  const AdaptiveBrightnessState({
    this.enabled = false,
    this.available = false,
    this.hbmAllowed = false,
  });

  final bool enabled;

  /// The phone has a light sensor.
  final bool available;

  /// Direct sunlight (>= 14,000 lux) within Android's 5 min / 30 min HBM
  /// budget: allows levels above [AdaptiveBrightnessCurve.hbmTransition]
  /// even when auto-brightness is off.
  final bool hbmAllowed;

  double get maxLevel =>
      hbmAllowed ? 1.0 : AdaptiveBrightnessCurve.hbmTransition;

  @override
  bool operator ==(Object other) =>
      other is AdaptiveBrightnessState &&
      other.enabled == enabled &&
      other.available == available &&
      other.hbmAllowed == hbmAllowed;

  @override
  int get hashCode => Object.hash(enabled, available, hbmAllowed);
}

final adaptiveBrightnessProvider =
    NotifierProvider<AdaptiveBrightnessController, AdaptiveBrightnessState>(
      AdaptiveBrightnessController.new,
    );

class AdaptiveBrightnessController extends Notifier<AdaptiveBrightnessState> {
  static const Duration _sample = Duration(milliseconds: 250);
  static const Duration _frame = Duration(milliseconds: 33);
  static const int _shortHorizon = 1000;
  static const int _longHorizon = 4000;
  // Half of Android's 4 s and 8 s: the owner found those too slow.
  static const int _brighteningDebounce = 2000;
  static const int _darkeningDebounce = 4000;
  static const double _brightening = 0.10;
  static const double _darkening = 0.20;

  /// Ramp speeds in perceptual (cube-root) units per second.
  static const double _rampUp = 0.80;
  static const double _rampDown = 0.40;

  /// A level this far from the last one set here was set elsewhere; less is
  /// the backlight's own rounding.
  static const double _outsideStep = 0.015;

  /// After the screen comes back, larksd restores the backlight first.
  static const Duration _wakeSettle = Duration(milliseconds: 1200);

  /// Android HighBrightnessModeController timing (display_id_*.xml):
  /// at most 300 s of HBM in any rolling 1800 s window.
  static const int _hbmWindowMs = 1800 * 1000;
  static const int _hbmMaxMs = 300 * 1000;
  static const int _hbmEnterDebounceMs = 2000;
  static const int _hbmExitDebounceMs = 4000;

  double _adjustment = 0;
  bool _screenOn = false;
  bool _sensing = false;
  bool _starting = false;
  bool _dragging = false;

  /// The game in front asked for a steady screen.
  bool _held = false;
  int? _sunlightSince;
  int? _shadeSince;
  int? _hbmActiveSince;
  final List<(int, int)> _hbmSpans = <(int, int)>[];

  /// The screen just came on: the first level is set at once, as Android
  /// does on screen on; turning adaptive brightness on ramps instead.
  bool _jump = true;
  double? _latestLux;
  double? _ambient;
  final List<(int, double)> _samples = <(int, double)>[];
  int? _aboveSince;
  int? _belowSince;
  double? _target;
  double? _current;
  Timer? _screenPoll;
  Timer? _sampler;
  Timer? _ramp;
  Timer? _settle;
  File? _dpms;

  AmbientLightService get _sensor => ref.read(ambientLightServiceProvider);

  @override
  AdaptiveBrightnessState build() {
    final saved = _load();
    _adjustment = saved.$2;
    ref.onDispose(() {
      _screenPoll?.cancel();
      _sampler?.cancel();
      _ramp?.cancel();
      _settle?.cancel();
      unawaited(_sensor.stop());
    });
    ref.listen(
      shellSettingsProvider.select((s) => s.display.adaptiveBrightness),
      (_, on) {
        if (on != null) _setEnabled(on);
      },
    );
    // Moved from the outside (Phone Settings' slider, a keyboard's keys):
    // the user's choice as much as the shade's slider.
    ref.listen(displayBrightnessProvider.select(_mainLevel), (_, level) {
      final ours = _current;
      if (level == null || ours == null || !_screenOn || _dragging) return;
      if (_settle?.isActive ?? false) return;
      if ((level - ours).abs() < _outsideStep) return;
      _ramp?.cancel();
      userSet(level);
    });
    ref.listen(
      gameProfileProvider.select((game) => game?.steadyBrightness ?? false),
      (_, held) {
        _held = held;
        _samples.clear();
        _aboveSince = null;
        _belowSince = null;
      },
      fireImmediately: true,
    );
    unawaited(_probe());
    return AdaptiveBrightnessState(
      enabled:
          ref.read(shellSettingsProvider).display.adaptiveBrightness ??
          saved.$1,
    );
  }

  Future<void> _probe() async {
    final available = await _sensor.available();
    state = AdaptiveBrightnessState(
      enabled: state.enabled,
      available: available,
      hbmAllowed: state.hbmAllowed,
    );
    if (!available) return;
    _screenPoll = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    _poll();
  }

  void toggle() => ref
      .read(shellSettingsProvider.notifier)
      .setAdaptiveBrightness(!state.enabled);

  void _setEnabled(bool enabled) {
    if (state.enabled == enabled) return;
    state = AdaptiveBrightnessState(
      enabled: enabled,
      available: state.available,
      hbmAllowed: state.hbmAllowed,
    );
    _save();
    if (enabled) {
      _ambient = null;
      _current = null;
      _jump = false;
      _poll();
    } else {
      _ramp?.cancel();
      _ramp = null;
    }
  }

  /// The slider is held: the ramp leaves the backlight to it.
  void setDragging(bool dragging) {
    _dragging = dragging;
    if (dragging) _ramp?.cancel();
  }

  /// The user set [level] with the slider: in auto mode it moves the curve
  /// so this light gives that level.
  void userSet(double level) {
    if (!state.enabled) return;
    final ambient = _ambient ?? _latestLux;
    if (ambient == null) return;
    _adjustment = AdaptiveBrightnessCurve.adjustmentFor(
      AdaptiveBrightnessCurve.level(ambient),
      level,
    );
    _current = level;
    _target = level;
    _save();
  }

  void _poll() {
    // Turned on before the settings had it: Phone Settings shows it too now.
    if (state.enabled &&
        ref.read(shellSettingsSyncStatusProvider).phase ==
            ShellSettingsSyncPhase.ready &&
        ref.read(shellSettingsProvider).display.adaptiveBrightness == null) {
      ref.read(shellSettingsProvider.notifier).setAdaptiveBrightness(true);
    }
    final on = _readScreenOn();
    if (on != _screenOn) {
      _screenOn = on;
      _settle?.cancel();
      if (on) {
        _settle = Timer(_wakeSettle, () {
          _ambient = null;
          _jump = true;
          _poll();
        });
        return;
      }
      unawaited(_stopSensing());
      return;
    }
    if (_settle?.isActive ?? false) return;
    // Keep the light sensor running while the screen is on so sunlight HBM
    // works even when auto-brightness is off (matching AOSP).
    if (_screenOn && !_sensing) unawaited(_startSensing());
  }

  bool _readScreenOn() {
    final file = _dpms ??= _findPanel();
    if (file == null) return true;
    try {
      return file.readAsStringSync().trim() == 'On';
    } on FileSystemException {
      _dpms = null;
      return true;
    }
  }

  /// The built-in panel's connector (DSI or eDP).
  static File? _findPanel() {
    try {
      for (final entry in Directory('/sys/class/drm').listSync()) {
        final name = entry.path.split('/').last;
        if (!RegExp(r'^card\d+-(DSI|eDP)-\d+$').hasMatch(name)) continue;
        final dpms = File('${entry.path}/dpms');
        if (dpms.existsSync()) return dpms;
      }
    } on FileSystemException {
      return null;
    }
    return null;
  }

  Future<void> _startSensing() async {
    if (_starting) return;
    _starting = true;
    _samples.clear();
    _aboveSince = null;
    _belowSince = null;
    _latestLux = null;
    final started = await _sensor.start((lux) => _latestLux = lux);
    _starting = false;
    if (!started || !_screenOn) {
      if (started) await _sensor.stop();
      return;
    }
    _sensing = true;
    _sampler?.cancel();
    _sampler = Timer.periodic(_sample, (_) => _onSample());
    _onSample();
  }

  Future<void> _stopSensing() async {
    _sampler?.cancel();
    _sampler = null;
    _ramp?.cancel();
    _ramp = null;
    _sensing = false;
    _samples.clear();
    _sunlightSince = null;
    _shadeSince = null;
    _closeHbmSpan(DateTime.now().millisecondsSinceEpoch);
    if (state.hbmAllowed) {
      state = AdaptiveBrightnessState(
        enabled: state.enabled,
        available: state.available,
        hbmAllowed: false,
      );
    }
    await _sensor.stop();
  }

  void _closeHbmSpan(int now) {
    final start = _hbmActiveSince;
    if (start != null) {
      if (now > start) _hbmSpans.add((start, now));
      _hbmActiveSince = null;
    }
  }

  int _hbmUsedMs(int now) {
    final cutoff = now - _hbmWindowMs;
    _hbmSpans.removeWhere((span) => span.$2 <= cutoff);
    var used = 0;
    for (final (s, e) in _hbmSpans) {
      used += e - math.max(s, cutoff);
    }
    final active = _hbmActiveSince;
    if (active != null) {
      used += now - math.max(active, cutoff);
    }
    return used;
  }

  void _updateHbm(int now, double lux) {
    final current = _readLevel() ?? _current ?? 0.0;
    if (current > AdaptiveBrightnessCurve.hbmTransition + 0.002) {
      _hbmActiveSince ??= now;
    } else {
      _closeHbmSpan(now);
    }
    final budgetOk = _hbmUsedMs(now) < _hbmMaxMs;
    var allow = state.hbmAllowed;
    if (!budgetOk) {
      allow = false;
      _sunlightSince = null;
    } else if (lux >= AdaptiveBrightnessCurve.hbmMinimumLux) {
      _shadeSince = null;
      _sunlightSince ??= now;
      if (now - _sunlightSince! >= _hbmEnterDebounceMs) {
        allow = true;
      }
    } else {
      _sunlightSince = null;
      if (allow) {
        _shadeSince ??= now;
        if (now - _shadeSince! >= _hbmExitDebounceMs) {
          allow = false;
        }
      }
    }
    if (allow == state.hbmAllowed) return;
    state = AdaptiveBrightnessState(
      enabled: state.enabled,
      available: state.available,
      hbmAllowed: allow,
    );
    if (!state.enabled && !_dragging) {
      if (allow && current >= AdaptiveBrightnessCurve.hbmTransition - 0.01) {
        // Manual slider is at top in direct sunlight: boost into HBM.
        _target = 1.0;
        _current = current;
        _startRamp();
      } else if (!allow && current > AdaptiveBrightnessCurve.hbmTransition) {
        // Left sunlight or HBM budget exhausted: ramp back to normal max.
        _target = AdaptiveBrightnessCurve.hbmTransition;
        _current = current;
        _startRamp();
      }
    } else if (state.enabled &&
        !allow &&
        current > AdaptiveBrightnessCurve.hbmTransition) {
      _target = AdaptiveBrightnessCurve.hbmTransition;
      _current = current;
      _startRamp();
    }
  }

  void _onSample() {
    final lux = _latestLux;
    if (lux == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _updateHbm(now, lux);
    if (!state.enabled) return;
    _samples
      ..add((now, lux))
      ..removeWhere((s) => now - s.$1 > _longHorizon);
    final ambient = _ambient;
    if (ambient == null) {
      // config_autoBrightnessResetAmbientLuxAfterWarmUp: the first reading.
      _setAmbient(lux, instant: _jump);
      _jump = true;
      return;
    }
    if (_held || ref.read(shellSettingsProvider).display.adaptiveOneShot) {
      return;
    }
    final fast = _average(now, _shortHorizon);
    final slow = _average(now, _longHorizon);
    final up = ambient * (1 + _brightening);
    final down = ambient * (1 - _darkening);
    if (lux > up || (ambient == 0 && lux > 0)) {
      _aboveSince ??= now;
    } else {
      _aboveSince = null;
    }
    if (lux < down) {
      _belowSince ??= now;
    } else {
      _belowSince = null;
    }
    final above = _aboveSince;
    final below = _belowSince;
    if (above != null &&
        now - above >= _brighteningDebounce &&
        fast > up &&
        slow > up) {
      _setAmbient(fast);
    } else if (below != null &&
        now - below >= _darkeningDebounce &&
        fast < down &&
        slow < down) {
      _setAmbient(fast);
    }
  }

  double _average(int now, int horizon) {
    var sum = 0.0;
    var count = 0;
    for (final (time, lux) in _samples) {
      if (now - time <= horizon) {
        sum += lux;
        count++;
      }
    }
    return count == 0 ? (_latestLux ?? 0) : sum / count;
  }

  void _setAmbient(double lux, {bool instant = false}) {
    _ambient = lux;
    _aboveSince = null;
    _belowSince = null;
    var level = AdaptiveBrightnessCurve.levelFor(
      lux,
      _adjustment,
    ).clamp(0.01, 1.0);
    if (!state.hbmAllowed) {
      level = math.min(level, AdaptiveBrightnessCurve.hbmTransition);
    }
    _target = level;
    // The slider may have moved it since (in manual mode, or a drag).
    _current = _readLevel() ?? _current ?? level;
    if (!_dragging) _startRamp(instant: instant);
  }

  double? _readLevel() => _mainLevel(ref.read(displayBrightnessProvider));

  double? _mainLevel(DisplayBrightnessState brightness) {
    final output = ref.read(displayLayoutProvider)?.mainOutput;
    return output == null ? null : brightness.levels[output.monitorId];
  }

  void _startRamp({bool instant = false}) {
    _ramp?.cancel();
    if (instant) {
      _apply(_target!, commit: true);
      return;
    }
    var last = DateTime.now();
    _ramp = Timer.periodic(_frame, (timer) {
      final target = _target;
      final current = _current;
      if (target == null || current == null || _dragging) {
        timer.cancel();
        return;
      }
      final now = DateTime.now();
      final seconds = now.difference(last).inMicroseconds / 1e6;
      last = now;
      final from = _cbrt(current);
      final to = _cbrt(target);
      final step = (to > from ? _rampUp : _rampDown) * seconds;
      final next = (to - from).abs() <= step
          ? to
          : from + (to > from ? step : -step);
      final done = next == to;
      _apply(done ? target : next * next * next, commit: done);
      if (done) timer.cancel();
    });
  }

  void _apply(double level, {required bool commit}) {
    _current = level;
    final output = ref.read(displayLayoutProvider)?.mainOutput;
    if (output == null) return;
    final brightness = ref.read(displayBrightnessProvider.notifier);
    if (commit) {
      brightness.commitLevel(output, level);
    } else {
      brightness.setLevel(output, level);
    }
  }

  static double _cbrt(double v) => math.pow(math.max(0.0, v), 1 / 3).toDouble();

  static File? _file() {
    final home = Platform.environment['HOME'];
    return home == null
        ? null
        : File('$home/.config/larks/adaptive-brightness.json');
  }

  static (bool, double) _load() {
    try {
      final data = jsonDecode(_file()!.readAsStringSync());
      if (data is! Map) return (false, 0);
      final enabled = data['enabled'] == true;
      final adjustment = data['adjustment'];
      return (
        enabled,
        adjustment is num ? adjustment.toDouble().clamp(-1.0, 1.0) : 0.0,
      );
    } on Object {
      return (false, 0);
    }
  }

  void _save() {
    final file = _file();
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode(<String, Object>{
          'enabled': state.enabled,
          'adjustment': _adjustment,
        }),
      );
    } on FileSystemException {
      // Not saved: it holds for this session.
    }
  }
}
