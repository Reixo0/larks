import 'dart:math' as math;
import 'dart:ui';

part 'pointer_shapes.g.dart';

/// The saved cursor size is a physical-pixel target. The pointer is drawn at
/// this size on every output, independent of that output's display scale.
const double shellCursorMinimumSize = 16;
const double shellCursorDefaultSize = 24;
const double shellCursorMaximumSize = 64;

/// What the mouse pointer says; Android's pointer icon types.
enum ShellCursorKind {
  normal,
  help,
  link,
  text,
  verticalText,
  busy,
  precision,
  cell,
  unavailable,
  copy,
  alias,
  contextMenu,
  grab,
  grabbing,
  move,
  handwriting,
  zoomIn,
  zoomOut,
  verticalResize,
  horizontalResize,
  diagonalNwSeResize,
  diagonalNeSwResize,
}

/// One filled part of a pointer. [path] holds absolute moves, lines, cubics
/// and closes only.
class PointerInk {
  const PointerInk(this.color, this.path, {this.evenOdd = false});

  final int color;
  final String path;
  final bool evenOdd;
}

/// A pointer, drawn on a square of [extent] with its point at [hotspot].
class PointerShape {
  const PointerShape(this.hotspot, this.inks);

  static const double extent = 24;

  /// How long one picture of the waiting pointer shows.
  static const waitingFrame = Duration(milliseconds: 16);
  static int get waitingFrames => _waiting.length;

  final Offset hotspot;
  final List<PointerInk> inks;

  static final _drawn = <ShellCursorKind, List<(Path, Paint)>>{};

  static Offset hotspotOf(ShellCursorKind kind) =>
      _shapes[kind]?.hotspot ?? const Offset(extent / 2, extent / 2);

  /// Draws `kind` at [extent] a side; `frame` is for the waiting one.
  static void paint(Canvas canvas, ShellCursorKind kind, int frame) {
    final shape = _shapes[kind];
    if (shape == null) {
      return _paintWaiting(canvas, _waiting[frame % _waiting.length]);
    }
    final parts = _drawn[kind] ??= [
      for (final ink in shape.inks)
        (
          pointerPath(ink.path)
            ..fillType = ink.evenOdd
                ? PathFillType.evenOdd
                : PathFillType.nonZero,
          Paint()..color = Color(ink.color),
        ),
    ];
    for (final (path, paint) in parts) {
      canvas.drawPath(path, paint);
    }
  }

  static void _paintWaiting(Canvas canvas, List<int> dots) {
    final paint = Paint()..color = const Color(0xFFFFFFFF);
    for (final dot in dots) {
      final angle = dot * math.pi / 1800;
      canvas.drawCircle(
        Offset(12 + _ring * math.cos(angle), 12 + _ring * math.sin(angle)),
        _dot,
        paint,
      );
    }
  }

  static const double _ring = 8.44;
  static const double _dot = 1.78;
}

/// Reads a path of absolute M, L, C and Z steps.
Path pointerPath(String text) {
  final path = Path();
  for (final step in RegExp('([MLCZ])([^MLCZ]*)').allMatches(text)) {
    final v = [
      for (final number in step[2]!.trim().split(' '))
        if (number.isNotEmpty) double.parse(number),
    ];
    switch (step[1]) {
      case 'M':
        path.moveTo(v[0], v[1]);
      case 'L':
        path.lineTo(v[0], v[1]);
      case 'C':
        path.cubicTo(v[0], v[1], v[2], v[3], v[4], v[5]);
      default:
        path.close();
    }
  }
  return path;
}
