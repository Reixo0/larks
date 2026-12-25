import 'dart:math' as math;

/// A shape on its way to another place: how far its left, top, right and
/// bottom edges still are from there. The edges in front hurry and the ones
/// behind trail, so it grows longer the faster it goes and comes together
/// as it slows down.
class Glide {
  static const double _quick = 34;
  static const double _slow = 17;

  /// Left, top, right, bottom and the corners' radius.
  List<double> _off = List.filled(5, 0);
  final List<double> _speed = List.filled(5, 0);
  final List<double> _pace = List.filled(5, _quick);

  bool _resting = true;
  bool get resting => _resting;

  /// Still to go: left, top, right, bottom, radius.
  List<double> get off => _off;

  /// It is now [off] from a new place; it keeps the speed it has.
  void go(List<double> off) {
    _off = List.of(off);
    for (final (before, after) in const [(0, 2), (1, 3)]) {
      final middle = off[before] + off[after];
      _pace[before] = middle > 1 ? _quick : _slow;
      _pace[after] = middle < -1 ? _quick : _slow;
      if (middle.abs() <= 1) _pace[before] = _pace[after] = _quick;
    }
    _resting = false;
  }

  void stop() {
    _off.fillRange(0, 5, 0);
    _speed.fillRange(0, 5, 0);
    _resting = true;
  }

  void step(double seconds) {
    if (_resting || seconds <= 0) return;
    var moving = false;
    for (var i = 0; i < 5; i++) {
      // Critically damped: x(t) = (x0 + (v0 + w x0) t) e^-wt.
      final w = _pace[i];
      final bend = _speed[i] + w * _off[i];
      final fade = math.exp(-w * seconds);
      final off = (_off[i] + bend * seconds) * fade;
      _speed[i] = bend * fade - w * off;
      _off[i] = off;
      if (off.abs() > 0.2 || _speed[i].abs() > 4) moving = true;
    }
    if (!moving) stop();
  }
}
