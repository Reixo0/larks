import 'dart:typed_data';

import 'package:flutter/services.dart' show ServicesBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/larks_bridge.dart';
import '../platform/larks_bridge_provider.dart';

final hapticsServiceProvider = Provider<HapticsService>((ref) {
  final service = HapticsService(ref.watch(larksBridgeProvider));
  ref.onDispose(service.dispose);
  return service;
});

/// Android's haptic feedback as this phone plays it: the predefined
/// effects, and SystemUI's MSDL tokens as their primitive compositions
/// (PRIMITIVE_CLICK the 20 ms click, PRIMITIVE_TICK the 10 ms one,
/// PRIMITIVE_LOW_TICK the 5 ms one) at the primitive's scale. larksd turns
/// each into the stock haptic driver's clicks by length (5 and 10 ms its
/// light click, 20 ms the middle one, 30 ms the strong one); the scale sets
/// the driver's gain.
enum Haptic {
  /// EFFECT_CLICK: VIRTUAL_KEY, KEYBOARD_TAP, CONFIRM, GESTURE_START; the
  /// LONG_PRESS, SWIPE_THRESHOLD_INDICATOR and TAP_* tokens.
  click(1),

  /// EFFECT_TICK: CONTEXT_CLICK, GESTURE_THRESHOLD_ACTIVATE, SEGMENT_TICK;
  /// the DRAG_INDICATOR_DISCRETE and DRAG_THRESHOLD_INDICATOR_LIMIT tokens.
  tick(2),

  /// EFFECT_TEXTURE_TICK: CLOCK_TICK, TEXT_HANDLE_MOVE,
  /// GESTURE_THRESHOLD_DEACTIVATE.
  textureTick(3),

  /// EFFECT_HEAVY_CLICK: LONG_PRESS, DRAG_START, LONG_PRESS_POWER_BUTTON.
  heavyClick(4),

  /// EFFECT_DOUBLE_CLICK: REJECT.
  doubleClick(5),

  /// POSITIVE_CONFIRMATION_MEDIUM_EMPHASIS: the SWITCH_ON, SWITCH_OFF,
  /// STOP and CANCEL tokens.
  switchToggle(6),

  /// POSITIVE_CONFIRMATION_LOW_EMPHASIS: the UNLOCK and LOCK tokens.
  unlock(7),

  /// POSITIVE_CONFIRMATION_HIGH_EMPHASIS: the SUCCESS token.
  success(8),

  /// NEGATIVE_CONFIRMATION_MEDIUM_EMPHASIS: the FAILURE token.
  failure(9),

  /// A drag texture (DRAG_INDICATOR_CONTINUOUS): as Android plays it on
  /// this motor, 60 ms of the stock driver's sine at f0; textures delivered
  /// while the finger moves replace each other and run into a hum.
  dragTexture(10),

  /// KEYBOARD_TAP from the on-screen keyboard: [click], but allowed by
  /// "Keyboard vibration" rather than "Touch feedback".
  keyTap(11);

  const Haptic(this.code);

  final int code;

  static final Stopwatch _clock = Stopwatch()..start();
  static int _lastUs = -18000;
  static Haptic? _last;

  /// Plays this effect at [scale] (0 to 1, Android's primitive scale) on
  /// larksd's haptics channel; the same effect at most once per 18 ms (as
  /// [HapticsService.pulse]). Another effect always plays and takes over
  /// (a threshold click right after a drag texture).
  void play({double scale = 1}) {
    final nowUs = _clock.elapsedMicroseconds;
    if (_last == this && nowUs - _lastUs < 18000) return;
    _lastUs = nowUs;
    _last = this;
    final strength = (scale.clamp(0.0, 1.0) * 255).round();
    if (strength == 0) return;
    ServicesBinding.instance.defaultBinaryMessenger.send(
      'larks/haptics',
      ByteData.sublistView(
        Uint8List.fromList(strength == 255 ? [code] : [code, strength]),
      ),
    );
  }
}

class HapticsService {
  HapticsService(this._bridge) {
    _clock.start();
  }

  final LarksBridge _bridge;
  final Stopwatch _clock = Stopwatch();
  int _lastPulseUs = -_minGapUs;

  static const int _minGapUs = 18000;

  void prewarm() {
    _bridge.prewarmHaptics();
  }

  void pulse() {
    final nowUs = _clock.elapsedMicroseconds;
    if (nowUs - _lastPulseUs < _minGapUs) {
      return;
    }

    _lastPulseUs = nowUs;
    _bridge.sendHapticTap();
  }

  /// Plays [haptic], at most once per 18 ms like [pulse].
  void play(Haptic haptic) {
    final nowUs = _clock.elapsedMicroseconds;
    if (nowUs - _lastPulseUs < _minGapUs) {
      return;
    }

    _lastPulseUs = nowUs;
    _bridge.sendHaptic(haptic.code);
  }

  void dispose() {
    // Native larksd owns the haptic transport.
  }
}
