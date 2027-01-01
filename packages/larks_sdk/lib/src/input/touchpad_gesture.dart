import 'dart:async';
import 'dart:math' as math;

/// How far the pointer goes for a finger at [speed], in pixels a millisecond:
/// less than the finger when slow, for small targets, and more when fast, to
/// cross a monitor in one stroke.
double pointerGain(double speed) {
  const slow = 0.08, fast = 1.6;
  return 0.6 + 1.9 * ((speed - slow) / (fast - slow)).clamp(0.0, 1.0);
}

/// Relative motion, two-finger scrolling/taps, and a tap followed by a touch
/// held still that carries things. A touch after a tap that moves off at once
/// only moves the pointer: glass has no click to tell the two apart.
/// Pointer IDs remain captured until their complete contact sequence ends.
class TouchpadGesture {
  TouchpadGesture({
    required this.motion,
    required this.scroll,
    required this.button,
    this.hold = const Duration(milliseconds: 200),
  });

  /// How long the touch after a tap stays still to pick up what is there.
  final Duration hold;
  final void Function(double dx, double dy) motion;
  final void Function(double dx, double dy, bool stop) scroll;
  final void Function(int button, bool pressed) button;
  final _contacts = <int, _Contact>{};
  Duration _started = Duration.zero;
  Duration? _lastTap;
  Timer? _holding;
  int _peak = 0;
  bool _moved = false;
  bool _scrolling = false;
  bool _dragging = false;
  bool _cancelled = false;

  void down(int id, double x, double y, Duration time) {
    if (_contacts.containsKey(id)) return;
    if (_contacts.isEmpty) {
      _started = time;
      _peak = 0;
      _moved = false;
      _cancelled = false;
      if (_lastTap != null &&
          time - _lastTap! <= const Duration(milliseconds: 300)) {
        _holding = Timer(hold, () {
          _holding = null;
          _dragging = true;
          button(0x110, true);
        });
      }
      _lastTap = null;
    } else {
      _release();
    }
    _contacts[id] = _Contact(x, y);
    _peak = math.max(_peak, _contacts.length);
    if (_contacts.length > 1 && _dragging) {
      button(0x110, false);
      _dragging = false;
      _cancelled = true;
    }
  }

  /// With the event's [time] the pointer follows [pointerGain], else the
  /// finger.
  void move(int id, double x, double y, [Duration? time]) {
    final contact = _contacts[id];
    if (contact == null) return;
    final dx = x - contact.x;
    final dy = y - contact.y;
    contact.x = x;
    contact.y = y;
    contact.travel += math.sqrt(dx * dx + dy * dy);
    if (contact.travel > 8) _moved = true;
    if (_contacts.length == 1 && _peak == 1) {
      // A tap's own wobble must not carry the pointer off its target.
      if (!contact.left && !contact.leaves(x, y)) return;
      if (!contact.left) _release();
      contact.left = true;
      final gain = time == null
          ? 1.0
          : pointerGain(contact.speed(dx, dy, time));
      motion(dx * gain, dy * gain);
    } else if (_contacts.length == 2 && _peak == 2) {
      _scrolling = true;
      scroll(dx / 2, dy / 2, false);
    }
  }

  void up(int id, Duration time, {bool cancelled = false}) {
    if (_contacts.remove(id) == null) return;
    _release();
    _cancelled |= cancelled;
    if (_scrolling && _contacts.length < 2) {
      scroll(0, 0, true);
      _scrolling = false;
    }
    if (_contacts.isNotEmpty) return;
    if (_dragging) {
      button(0x110, false);
      _dragging = false;
    } else if (!_cancelled &&
        !_moved &&
        _peak <= 2 &&
        time - _started <= const Duration(milliseconds: 250)) {
      final code = _peak == 2 ? 0x111 : 0x110;
      button(code, true);
      button(code, false);
      if (_peak == 1) _lastTap = time;
    }
  }

  /// The touch after a tap did not stay: it carries nothing.
  void _release() {
    _holding?.cancel();
    _holding = null;
  }

  void cancel() {
    _release();
    if (_dragging) button(0x110, false);
    if (_scrolling) scroll(0, 0, true);
    _contacts.clear();
    _lastTap = null;
    _dragging = false;
    _scrolling = false;
  }
}

class _Contact {
  _Contact(this.x, this.y) : _startX = x, _startY = y;
  static const _slop = 4.0;
  final double _startX;
  final double _startY;

  /// Whether it went far enough to be more than a tap.
  bool left = false;
  Duration? _at;
  double _speed = 0;
  double x;
  double y;
  double travel = 0;

  bool leaves(double x, double y) =>
      math.sqrt(math.pow(x - _startX, 2) + math.pow(y - _startY, 2)) > _slop;

  /// Pixels a millisecond, evened out over the last few events.
  double speed(double dx, double dy, Duration time) {
    final before = _at;
    _at = time;
    if (before == null) return _speed;
    final milliseconds = (time - before).inMicroseconds / 1000;
    if (milliseconds <= 0) return _speed;
    final now = math.sqrt(dx * dx + dy * dy) / milliseconds;
    return _speed = milliseconds > 100 ? now : _speed * 0.6 + now * 0.4;
  }
}
