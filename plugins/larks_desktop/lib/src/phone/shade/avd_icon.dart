import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/motion.dart';

import '../../core/motion/android_motion.dart';
import 'qs_tile_avds.dart';

// A player for Android's animated vector drawables, enough for SystemUI's
// quick settings tile icons (qs_tile_avds.dart): groups with pivot, rotation,
// scale and translation, clip paths, filled and stroked paths with alpha and
// trim, and animators on those (path morphs and motion along a path
// included), each with its start offset, duration, path interpolator and
// repeats, as AnimatedVectorDrawable plays them.

/// Plays the quick settings icon [name] (a key of [qsTileAvds]), tinted
/// [color], [size] square. A new [name] plays that icon's animation from its
/// start, as a tile's icon does when its state changes; the first one shows
/// its end state. Icons that loop keep looping while shown.
class AvdIcon extends StatefulWidget {
  const AvdIcon({
    super.key,
    required this.name,
    required this.size,
    required this.color,
  });

  final String name;
  final double size;
  final Color color;

  @override
  State<AvdIcon> createState() => _AvdIconState();
}

class _AvdIconState extends State<AvdIcon> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late _Avd _avd = _Avd.of(widget.name);

  /// Where in the animation the icon is, in Android ms.
  double _t = 0;
  Duration _startedAt = Duration.zero;
  bool _first = true;

  @override
  void initState() {
    super.initState();
    _show(animate: false);
  }

  @override
  void didUpdateWidget(AvdIcon old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) {
      _avd = _Avd.of(widget.name);
      _show(animate: true);
    }
  }

  void _show({required bool animate}) {
    _ticker.stop();
    if (_avd.loops) {
      _t = 0;
      _first = true;
      _ticker.start();
    } else if (animate && !animationsRemoved) {
      _t = 0;
      _first = true;
      _ticker.start();
    } else {
      _t = _avd.end;
    }
  }

  void _tick(Duration elapsed) {
    if (_first) {
      _startedAt = elapsed;
      _first = false;
    }
    // The phone plays animations at its animator duration scale.
    final t =
        (elapsed - _startedAt).inMicroseconds / 1000 / androidAnimatorScale;
    setState(() => _t = _avd.loops ? t : math.min(t, _avd.end));
    if (!_avd.loops && t >= _avd.end) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(widget.size),
    painter: _AvdPainter(_avd, _t, widget.color),
  );
}

/// Android's default interpolator, accelerate-decelerate.
double _accelerateDecelerate(double t) => math.cos((t + 1) * math.pi) / 2 + 0.5;

class _Animator {
  _Animator(Map<String, dynamic> j)
    : target = j['n'] as String,
      property = j['p'] as String,
      start = (j['s'] as num).toDouble(),
      duration = math.max(1, (j['d'] as num).toDouble()),
      repeats = j['rc'] as int,
      reverse = j['rv'] as bool,
      curve = j['i'] == null
          ? null
          : Cubic(
              (j['i'][0] as num).toDouble(),
              (j['i'][1] as num).toDouble(),
              (j['i'][2] as num).toDouble(),
              (j['i'][3] as num).toDouble(),
            ),
      from = j['f'],
      to = j['v'],
      motion = j['m'] == null ? null : _PathData.parse(j['m'] as String);

  final String target;
  final String property;
  final double start;
  final double duration;
  final int repeats;
  final bool reverse;
  final Curve? curve;
  final Object? from;
  final Object? to;
  final _PathData? motion;

  late final _PathData? fromPath = from is String
      ? _PathData.parse(from as String)
      : null;
  late final _PathData? toPath = to is String
      ? _PathData.parse(to as String)
      : null;

  double get end =>
      repeats < 0 ? double.infinity : start + duration * (repeats + 1);

  /// The interpolated fraction at [t] (Android ms), or null before start.
  double? fraction(double t) {
    if (t < start) return null;
    var cycle = ((t - start) / duration).floor();
    var f = ((t - start) - cycle * duration) / duration;
    if (repeats >= 0 && cycle > repeats) {
      cycle = repeats;
      f = 1;
    }
    if (reverse && cycle.isOdd) f = 1 - f;
    final c = curve;
    return c == null ? _accelerateDecelerate(f) : c.transform(f);
  }
}

class _Avd {
  _Avd._(Map<String, dynamic> j)
    : viewportWidth = (j['vw'] as num).toDouble(),
      viewportHeight = (j['vh'] as num).toDouble(),
      nodes = (j['c'] as List).cast<Map<String, dynamic>>(),
      animators = [
        for (final a in (j['a'] as List).cast<Map<String, dynamic>>())
          _Animator(a),
      ]..sort((a, b) => a.start.compareTo(b.start));

  static final Map<String, _Avd> _cache = {};

  static _Avd of(String name) => _cache.putIfAbsent(
    name,
    () => _Avd._(jsonDecode(qsTileAvds[name]!) as Map<String, dynamic>),
  );

  final double viewportWidth;
  final double viewportHeight;
  final List<Map<String, dynamic>> nodes;
  final List<_Animator> animators;

  bool get loops => animators.any((a) => a.repeats < 0);

  double get end => animators.fold(0.0, (e, a) => math.max(e, a.end));

  /// The animated values at [t]: target name -> property -> value. Later
  /// animators that have started override earlier ones, as on Android.
  Map<String, Map<String, Object>> valuesAt(double t) {
    final out = <String, Map<String, Object>>{};
    for (final a in animators) {
      final f = a.fraction(t);
      if (f == null) continue;
      final props = out.putIfAbsent(a.target, () => {});
      final motion = a.motion;
      if (motion != null) {
        final p = motion.pointAt(f);
        props['translateX'] = p.dx;
        props['translateY'] = p.dy;
      } else if (a.fromPath != null && a.toPath != null) {
        props[a.property] = _PathData.lerp(a.fromPath!, a.toPath!, f);
      } else {
        final from = (a.from as num).toDouble();
        final to = (a.to as num).toDouble();
        props[a.property] = from + (to - from) * f;
      }
    }
    return out;
  }
}

class _AvdPainter extends CustomPainter {
  _AvdPainter(this.avd, this.t, this.color);

  final _Avd avd;
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final values = avd.valuesAt(t);
    final bounds = Offset.zero & size;
    canvas.saveLayer(
      bounds,
      Paint()..colorFilter = ColorFilter.mode(color, BlendMode.srcIn),
    );
    canvas.scale(
      size.width / avd.viewportWidth,
      size.height / avd.viewportHeight,
    );
    _children(canvas, avd.nodes, values);
    canvas.restore();
  }

  double _v(Map<String, Object>? props, String key, Object? base) =>
      ((props?[key] ?? base) as num).toDouble();

  void _children(
    Canvas canvas,
    List<Map<String, dynamic>> nodes,
    Map<String, Map<String, Object>> values,
  ) {
    canvas.save();
    for (final n in nodes) {
      final props = values[n['n']];
      switch (n['t']) {
        case 'g':
          final px = _v(props, 'pivotX', n['px']);
          final py = _v(props, 'pivotY', n['py']);
          canvas.save();
          canvas.translate(
            _v(props, 'translateX', n['tx']) + px,
            _v(props, 'translateY', n['ty']) + py,
          );
          canvas.rotate(_v(props, 'rotation', n['r']) * math.pi / 180);
          canvas.scale(
            _v(props, 'scaleX', n['sx']),
            _v(props, 'scaleY', n['sy']),
          );
          canvas.translate(-px, -py);
          _children(
            canvas,
            (n['c'] as List).cast<Map<String, dynamic>>(),
            values,
          );
          canvas.restore();
        case 'c':
          final data =
              props?['pathData'] as _PathData? ??
              _PathData.parse(n['d'] as String);
          canvas.clipPath(data.toPath());
        default:
          _path(canvas, n, props);
      }
    }
    canvas.restore();
  }

  void _path(
    Canvas canvas,
    Map<String, dynamic> n,
    Map<String, Object>? props,
  ) {
    final data =
        props?['pathData'] as _PathData? ?? _PathData.parse(n['d'] as String);
    var path = data.toPath()
      ..fillType = n['eo'] == true
          ? PathFillType.evenOdd
          : PathFillType.nonZero;
    final ts = _v(props, 'trimPathStart', n['ts']);
    final te = _v(props, 'trimPathEnd', n['te']);
    final to = _v(props, 'trimPathOffset', n['to']);
    if (ts != 0 || te != 1 || to != 0) path = _trim(path, ts, te, to);
    final fill = n['f'] as num?;
    if (fill != null) {
      final a = (fill * _v(props, 'fillAlpha', n['fa'])).clamp(0.0, 1.0);
      if (a > 0) {
        canvas.drawPath(
          path,
          Paint()..color = Color.fromRGBO(255, 255, 255, a.toDouble()),
        );
      }
    }
    final stroke = n['s'] as num?;
    final width = _v(props, 'strokeWidth', n['sw']);
    if (stroke != null && width > 0) {
      final a = (stroke * _v(props, 'strokeAlpha', n['sa'])).clamp(0.0, 1.0);
      if (a > 0) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeCap = switch (n['cap']) {
              'round' => StrokeCap.round,
              'square' => StrokeCap.square,
              _ => StrokeCap.butt,
            }
            ..strokeJoin = switch (n['join']) {
              'round' => StrokeJoin.round,
              'bevel' => StrokeJoin.bevel,
              _ => StrokeJoin.miter,
            }
            ..color = Color.fromRGBO(255, 255, 255, a.toDouble()),
        );
      }
    }
  }

  /// VectorDrawable's trim: the part from start to end (plus offset, both
  /// wrapping) of the whole path's length, all contours counted together.
  static Path _trim(Path path, double start, double end, double offset) {
    final metrics = path.computeMetrics().toList();
    final total = metrics.fold(0.0, (s, m) => s + m.length);
    if (total == 0) return path;
    var a = (start + offset) % 1;
    var b = (end + offset) % 1;
    if (a < 0) a += 1;
    if (b < 0) b += 1;
    final out = Path();
    void take(double from, double to) {
      var at = 0.0;
      for (final m in metrics) {
        final s = math.max(from, at) - at;
        final e = math.min(to, at + m.length) - at;
        if (e > s) out.addPath(m.extractPath(s, e), Offset.zero);
        at += m.length;
      }
    }

    if ((end - start).abs() >= 1) return path;
    if (end <= start) return out;
    if (a <= b) {
      take(a * total, b * total);
    } else {
      take(a * total, total);
      take(0, b * total);
    }
    return out;
  }

  @override
  bool shouldRepaint(_AvdPainter old) =>
      old.t != t || old.avd != avd || old.color != color;
}

/// SVG path data as commands and numbers, for morphing between two paths of
/// the same shape (PathParser.interpolatePathDataNodes).
class _PathData {
  _PathData(this.commands, this.args);

  final List<String> commands;
  final List<List<double>> args;

  static final Map<String, _PathData> _cache = {};
  static final RegExp _token = RegExp(
    r'[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
  );

  static final RegExp _command = RegExp('[MmLlHhVvCcSsQqTtAaZz]');

  static _PathData parse(String d) => _cache.putIfAbsent(d, () {
    final commands = <String>[];
    final args = <List<double>>[];
    for (final m in _token.allMatches(d)) {
      final s = m.group(0)!;
      if (s.length == 1 && _command.hasMatch(s)) {
        commands.add(s);
        args.add(<double>[]);
      } else {
        args.last.add(double.parse(s));
      }
    }
    return _PathData(commands, args);
  });

  static _PathData lerp(_PathData a, _PathData b, double f) {
    if (a.commands.length != b.commands.length) return f < 0.5 ? a : b;
    final args = <List<double>>[];
    for (var i = 0; i < a.args.length; i++) {
      final x = a.args[i];
      final y = b.args[i];
      if (x.length != y.length) return f < 0.5 ? a : b;
      args.add([for (var j = 0; j < x.length; j++) x[j] + (y[j] - x[j]) * f]);
    }
    return _PathData(a.commands, args);
  }

  /// A point [f] of the way along the path, by length (PathKeyframes).
  Offset pointAt(double f) {
    final metrics = toPath().computeMetrics().toList();
    final total = metrics.fold(0.0, (s, m) => s + m.length);
    var d = f.clamp(0.0, 1.0) * total;
    for (final m in metrics) {
      if (d <= m.length) return m.getTangentForOffset(d)!.position;
      d -= m.length;
    }
    final last = metrics.isEmpty ? null : metrics.last;
    return last?.getTangentForOffset(last.length)?.position ?? Offset.zero;
  }

  Path toPath() {
    final p = Path();
    var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
    var cx = 0.0, cy = 0.0; // last control point, for S and T
    var last = '';
    for (var i = 0; i < commands.length; i++) {
      final c = commands[i];
      final a = args[i];
      final rel = c == c.toLowerCase();
      final up = c.toUpperCase();
      if (up == 'Z') {
        p.close();
        x = sx;
        y = sy;
        last = 'Z';
        continue;
      }
      final n = switch (up) {
        'M' || 'L' || 'T' => 2,
        'H' || 'V' => 1,
        'C' => 6,
        'S' || 'Q' => 4,
        'A' => 7,
        _ => 0,
      };
      // An unknown command (none in SystemUI's icons) draws nothing.
      if (n == 0) continue;
      for (var k = 0; k + n <= a.length; k += n) {
        final v = a.sublist(k, k + n);
        final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
        var cmd = up;
        if (cmd == 'M' && k > 0) cmd = 'L';
        switch (cmd) {
          case 'M':
            x = ox + v[0];
            y = oy + v[1];
            sx = x;
            sy = y;
            p.moveTo(x, y);
          case 'L':
            x = ox + v[0];
            y = oy + v[1];
            p.lineTo(x, y);
          case 'H':
            x = ox + v[0];
            p.lineTo(x, y);
          case 'V':
            y = oy + v[0];
            p.lineTo(x, y);
          case 'C':
            p.cubicTo(
              ox + v[0],
              oy + v[1],
              ox + v[2],
              oy + v[3],
              ox + v[4],
              oy + v[5],
            );
            cx = ox + v[2];
            cy = oy + v[3];
            x = ox + v[4];
            y = oy + v[5];
          case 'S':
            final r = last == 'C' || last == 'S';
            final x1 = r ? 2 * x - cx : x, y1 = r ? 2 * y - cy : y;
            p.cubicTo(x1, y1, ox + v[0], oy + v[1], ox + v[2], oy + v[3]);
            cx = ox + v[0];
            cy = oy + v[1];
            x = ox + v[2];
            y = oy + v[3];
          case 'Q':
            p.quadraticBezierTo(ox + v[0], oy + v[1], ox + v[2], oy + v[3]);
            cx = ox + v[0];
            cy = oy + v[1];
            x = ox + v[2];
            y = oy + v[3];
          case 'T':
            final r = last == 'Q' || last == 'T';
            cx = r ? 2 * x - cx : x;
            cy = r ? 2 * y - cy : y;
            x = ox + v[0];
            y = oy + v[1];
            p.quadraticBezierTo(cx, cy, x, y);
          case 'A':
            x = ox + v[5];
            y = oy + v[6];
            p.arcToPoint(
              Offset(x, y),
              radius: Radius.elliptical(v[0], v[1]),
              rotation: v[2],
              largeArc: v[3] != 0,
              clockwise: v[4] != 0,
            );
        }
        last = cmd;
      }
      if (a.isEmpty) last = up;
    }
    return p;
  }
}
