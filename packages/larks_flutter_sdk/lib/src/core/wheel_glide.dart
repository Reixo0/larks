import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/painting.dart' show Offset;

/// A mouse wheel turns in notches. Here a notch is not a jump: its distance
/// is handed out over the next frames, most of it at once and the rest ever
/// more slowly. Notches that follow add to what is left, so a fast turn is
/// one long glide. The applications' toolkit does the same (larks-gpui's
/// wheel.rs). Touchpads and fingers never come here.
class WheelGlide {
  /// How long the way left takes to shrink to a third, in microseconds.
  static const double _settle = 45000;

  /// The first step comes with the notch itself, as if a frame had passed.
  static const Duration _first = Duration(milliseconds: 8);

  /// What is left when the glide ends, in logical pixels.
  static const double _rest = 0.5;

  /// Whether the scroll being delivered only carries a notch on. What steps
  /// once a notch, such as a slider, passes those by.
  static bool carrying = false;

  PointerScrollEvent? _event;
  Offset _left = Offset.zero;
  Duration _stepped = Duration.zero;

  bool get going => _event != null;

  /// Takes a notch at [now].
  void turn(PointerScrollEvent event, Duration now) {
    final delta = event.scrollDelta;
    final sameWay =
        going &&
        _event!.viewId == event.viewId &&
        _left.dx * delta.dx >= 0 &&
        _left.dy * delta.dy >= 0;
    _left = sameWay ? _left + delta : delta;
    _event = event;
    _stepped = now - _first;
  }

  /// The part of the way due at [now].
  PointerScrollEvent? step(Duration now) {
    final event = _event;
    if (event == null) return null;
    final passed = math.max(0, (now - _stepped).inMicroseconds);
    _stepped = now;
    final after = _left * math.exp(-passed / _settle);
    final ended = after.dx.abs() < _rest && after.dy.abs() < _rest;
    final delta = ended ? _left : _left - after;
    _left = after;
    if (ended) stop();
    return PointerScrollEvent(
      viewId: event.viewId,
      timeStamp: event.timeStamp,
      kind: event.kind,
      device: event.device,
      position: event.position,
      scrollDelta: delta,
      embedderId: event.embedderId,
    );
  }

  void stop() => _event = null;
}
