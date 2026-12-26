import 'dart:math' as math;

import 'game_pad.dart';

/// What one control looks like while it is played.
typedef PadLook = ({bool down, int ways, double dx, double dy, PadPoint? base});

/// Turns fingers on the on-screen controller into what its buttons and sticks
/// do. A finger that landed on a button may roll on to the next one; one on
/// a stick, the D-pad or the touchpad stays with it.
class PadTouches {
  PadTouches(this.controls, this.width, this.height, {this.areas = true})
    : _middles = [for (final each in controls) padMiddle(each, width, height)];

  final List<PadControl> controls;

  /// Whether sticks start anywhere in their areas; without, those are like
  /// any other stick.
  bool areas;

  bool floats(int control) => areas && controls[control].floating;

  /// Of the screen, in dp.
  final double width;
  final double height;
  final List<PadPoint> _middles;

  final _fingers = <int, _Finger>{};
  final _latched = <int>{};

  /// When a stick was last tapped, in milliseconds.
  final _tapped = <int, int>{};

  /// Counts every press, for the ones that vibrate.
  int presses = 0;

  static const _secondTap = 260;

  /// How far a stick goes, of half its width.
  static const _travel = 0.72;

  /// Of half its width: nearer the middle no way of the D-pad is meant.
  static const _still = 0.22;

  /// Whether a finger at [at] would be on something that is seen: a stick's
  /// area is not.
  bool takes(PadPoint at) => _face(at) != null;

  /// The top and bottom of the screen, where the phone's own swipes start,
  /// are in no stick's area.
  static const edge = 24.0;

  PadPoint middleOf(int control) => _middles[control];

  void down(int finger, PadPoint at, int milliseconds) {
    final on = _at(at);
    if (on == null) return;
    final control = controls[on];
    switch (control.kind) {
      case PadKind.button when control.latch:
        presses++;
        if (!_latched.remove(on)) _latched.add(on);
        _fingers[finger] = _Finger(on, at, latch: true);
      case PadKind.button:
        presses++;
        _fingers[finger] = _Finger(on, at);
      case PadKind.areas:
        presses++;
        areas = !areas;
        _fingers[finger] = _Finger(on, at, latch: true);
      case PadKind.dpad || PadKind.stick:
        // A second finger on it does nothing.
        if (_fingers.values.any((other) => other.on == on)) return;
        final before = _tapped[on];
        final press =
            control.click &&
            before != null &&
            milliseconds - before <= _secondTap;
        if (press) presses++;
        _tapped[on] = milliseconds;
        final touch = _Finger(on, at, press: press);
        if (floats(on)) touch.base = at;
        _fingers[finger] = touch;
        if (control.kind == PadKind.dpad && _waysOf(touch) != 0) presses++;
      case PadKind.touchpad:
        final taken = {for (final other in _fingers.values) ?other.contact};
        // The controller knows two fingers.
        final free = [0, 1].where((each) => !taken.contains(each)).firstOrNull;
        if (free == null) return;
        final before = _tapped[on];
        final press =
            control.click &&
            // A second finger is no second tap.
            taken.isEmpty &&
            before != null &&
            milliseconds - before <= _secondTap;
        if (press) presses++;
        _tapped[on] = milliseconds;
        _fingers[finger] = _Finger(on, at, press: press)..contact = free;
      case PadKind.touch:
        break;
    }
  }

  void move(int finger, PadPoint at) {
    final touch = _fingers[finger];
    if (touch == null) return;
    final on = touch.on;
    final before = on == null || controls[on].kind != PadKind.dpad
        ? 0
        : _waysOf(touch);
    touch.at = at;
    if (on != null && controls[on].kind != PadKind.button) {
      if (controls[on].kind == PadKind.dpad) {
        final now = _waysOf(touch);
        if (now & ~before != 0) presses++;
      } else if (controls[on].follows) {
        _drag(touch);
      }
      return;
    }
    if (touch.latch) return;
    // A little further before it lets go than to get there.
    if (on != null && _off(on, at) <= 0.35) return;
    final next = _face(at);
    final roll =
        next != null &&
            controls[next].kind == PadKind.button &&
            !controls[next].latch
        ? next
        : null;
    if (roll != null && roll != on) presses++;
    touch.on = roll;
  }

  /// Brings the stick after a finger that is past its end.
  void _drag(_Finger finger) {
    final from = finger.base ?? _middles[finger.on!];
    final reach = controls[finger.on!].extent.w / 2 * _travel;
    final (dx, dy) = (finger.at.x - from.x, finger.at.y - from.y);
    final far = math.sqrt(dx * dx + dy * dy);
    if (far <= reach) return;
    final past = 1 - reach / far;
    finger.base = (x: from.x + dx * past, y: from.y + dy * past);
  }

  void up(int finger) => _fingers.remove(finger);

  /// Everything let go: the game went, or the layout changed.
  void clear() {
    _fingers.clear();
    _latched.clear();
    _tapped.clear();
  }

  int get buttons {
    var all = 0;
    for (final on in _latched) {
      all |= _mask(on);
    }
    for (final finger in _fingers.values) {
      final on = finger.on;
      if (on == null || finger.latch) continue;
      final control = controls[on];
      all |= switch (control.kind) {
        PadKind.button => _mask(on),
        PadKind.dpad => _waysOf(finger),
        PadKind.stick =>
          !finger.press
              ? 0
              : (control.right ? PadButton.r3 : PadButton.l3).mask,
        PadKind.touchpad => finger.press ? PadButton.touchpad.mask : 0,
        PadKind.areas || PadKind.touch => 0,
      };
    }
    // No game expects both at once.
    final across = PadButton.left.mask | PadButton.right.mask;
    final down = PadButton.up.mask | PadButton.down.mask;
    if (all & across == across) all &= ~across;
    if (all & down == down) all &= ~down;
    return all;
  }

  int _mask(int on) =>
      controls[on].buttons.fold(0, (all, button) => all | button.mask);

  /// -1 to 1 each way.
  PadPoint stick({required bool right}) {
    for (final finger in _fingers.values) {
      final on = finger.on;
      if (on == null) continue;
      final control = controls[on];
      if (control.kind == PadKind.stick && control.right == right) {
        return _pushed(finger);
      }
    }
    return (x: 0, y: 0);
  }

  /// Where the two fingers the controller knows are on its touchpad, 0 to
  /// [padWide] and [padHigh]; -1 for one that is not there.
  List<int> get contacts {
    final all = [-1, -1, -1, -1];
    for (final finger in _fingers.values) {
      final (on, contact) = (finger.on, finger.contact);
      if (on == null || contact == null) continue;
      final (:w, :h) = controls[on].extent;
      final middle = _middles[on];
      int part(double off, double side, int most) =>
          ((off / side + 0.5) * most).round().clamp(0, most);
      all[contact * 2] = part(finger.at.x - middle.x, w, padWide);
      all[contact * 2 + 1] = part(finger.at.y - middle.y, h, padHigh);
    }
    return all;
  }

  /// The DualSense's touchpad.
  static const padWide = 1919;
  static const padHigh = 1079;

  /// The line `nx809j-gamepad` takes.
  String get line {
    int byte(double push) => (128 + push * 127.5).round().clamp(0, 255);
    final (left, right) = (stick(right: false), stick(right: true));
    return '$buttons ${byte(left.x)} ${byte(left.y)} '
        '${byte(right.x)} ${byte(right.y)} ${contacts.join(' ')}';
  }

  /// With nothing touched.
  static const rest = '0 128 128 128 128 -1 -1 -1 -1';

  PadLook look(int control) {
    var down =
        _latched.contains(control) ||
        areas && controls[control].kind == PadKind.areas;
    var ways = 0;
    var push = (x: 0.0, y: 0.0);
    PadPoint? base;
    for (final finger in _fingers.values) {
      if (finger.on != control || finger.latch) continue;
      switch (controls[control].kind) {
        case PadKind.button:
          down = true;
        case PadKind.dpad:
          ways = _waysOf(finger);
        case PadKind.stick:
          down = finger.press;
          push = _pushed(finger);
          base = finger.base;
        case PadKind.touchpad:
          down = down || finger.press;
        case PadKind.areas || PadKind.touch:
          break;
      }
    }
    return (down: down, ways: ways, dx: push.x, dy: push.y, base: base);
  }

  PadPoint _pushed(_Finger finger) {
    final control = controls[finger.on!];
    final from = finger.base ?? _middles[finger.on!];
    final reach = control.extent.w / 2 * _travel;
    final (dx, dy) = (
      (finger.at.x - from.x) / reach,
      (finger.at.y - from.y) / reach,
    );
    final far = math.sqrt(dx * dx + dy * dy);
    return far <= 1 ? (x: dx, y: dy) : (x: dx / far, y: dy / far);
  }

  /// Eight ways, each an eighth of the round.
  int _waysOf(_Finger finger) {
    final middle = _middles[finger.on!];
    final half = controls[finger.on!].extent.w / 2;
    final (dx, dy) = (finger.at.x - middle.x, finger.at.y - middle.y);
    if (math.sqrt(dx * dx + dy * dy) < half * _still) return 0;
    final eighth = (math.atan2(dy, dx) / (math.pi / 4)).round() & 7;
    final (right, down, left, up) = (
      PadButton.right.mask,
      PadButton.down.mask,
      PadButton.left.mask,
      PadButton.up.mask,
    );
    return [
      right,
      right | down,
      down,
      down | left,
      left,
      left | up,
      up,
      up | right,
    ][eighth];
  }

  /// The control at [at]. What lies in a stick's area comes before it.
  int? _at(PadPoint at) => _face(at) ?? _area(at);

  int? _face(PadPoint at) => _nearest(at, floating: false);

  int? _area(PadPoint at) =>
      at.y < edge || at.y > height - edge ? null : _nearest(at, floating: true);

  /// How far [at] is from the middle of [control], of half [w] and [h].
  double _within(int control, PadPoint at, double w, double h) {
    final middle = _middles[control];
    return math.max(
      (at.x - middle.x).abs() / (w / 2),
      (at.y - middle.y).abs() / (h / 2),
    );
  }

  /// The nearest where two reach there.
  int? _nearest(PadPoint at, {required bool floating}) {
    int? best;
    var least = double.infinity;
    for (var each = 0; each < controls.length; each++) {
      if (floats(each) != floating || controls[each].kind == PadKind.touch) {
        continue;
      }
      final (:w, :h) = controls[each].reachWith(areas: areas);
      final off = _within(each, at, w, h);
      if (off <= 1 && off < least) {
        least = off;
        best = each;
      }
    }
    return best;
  }

  /// How far [at] is outside what [control] reaches, of half its size.
  double _off(int control, PadPoint at) {
    final (:w, :h) = controls[control].extent;
    // On another one's face it is that one's.
    final other = _face(at);
    if (other != null && other != control) return double.infinity;
    return _within(control, at, w, h) - 1;
  }
}

class _Finger {
  _Finger(this.on, this.at, {this.latch = false, this.press = false});

  int? on;
  PadPoint at;

  /// It switched a button that stays down.
  final bool latch;

  /// The second tap on a stick or a touchpad.
  final bool press;

  /// The middle of a stick that is not where it rests.
  PadPoint? base;

  /// Which of the touchpad's two fingers it is.
  int? contact;
}
