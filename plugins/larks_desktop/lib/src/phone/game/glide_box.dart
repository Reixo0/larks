import 'package:larks_flutter_sdk/motion.dart';

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'glide.dart';

/// Tells a [GlideBox] that its shape goes elsewhere.
class GlideControl extends ChangeNotifier {
  int _turn = 0;

  /// To another place, gliding.
  void go() {
    _turn++;
    notifyListeners();
  }

  /// The place itself moved, as in a list that scrolls.
  void follow() => notifyListeners();
}

/// Draws a shape over [child], or under it with [beds], that glides from
/// place to place.
class GlideBox extends StatefulWidget {
  const GlideBox({
    super.key,
    required this.control,
    required this.target,
    required this.color,
    this.beds,
    this.bedColor,
    required this.child,
  });

  final GlideControl control;

  /// Where it belongs, in the box given; null for nowhere.
  final RRect? Function(RenderBox box) target;
  final Color color;

  /// The places it can go to, filled with [bedColor] under it. It is filled
  /// too, then; else it is an outline.
  final List<RRect> Function(RenderBox box)? beds;
  final Color? bedColor;
  final Widget child;

  @override
  State<GlideBox> createState() => _GlideBoxState();
}

class _GlideBoxState extends State<GlideBox>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _glide = Glide();
  final _drawn = _Drawn();
  Duration _last = Duration.zero;
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _turn = widget.control._turn;
    widget.control.addListener(_told);
  }

  @override
  void didUpdateWidget(GlideBox old) {
    super.didUpdateWidget(old);
    if (old.control == widget.control) return;
    old.control.removeListener(_told);
    _turn = widget.control._turn;
    widget.control.addListener(_told);
  }

  @override
  void dispose() {
    widget.control.removeListener(_told);
    _ticker.dispose();
    _drawn.dispose();
    super.dispose();
  }

  RenderBox? get _box {
    final box = context.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize ? box : null;
  }

  void _told() {
    if (!mounted) return;
    if (_turn != widget.control._turn) {
      _turn = widget.control._turn;
      final box = _box;
      final next = box == null ? null : widget.target(box);
      if (next == null || animationsRemoved) {
        _glide.stop();
      } else {
        final from = _drawn.shape;
        // Out of nowhere, it closes in from a little around it.
        _glide.go(
          from == null
              ? const [-8, -8, 8, 8, 8]
              : [
                  from.left - next.left,
                  from.top - next.top,
                  from.right - next.right,
                  from.bottom - next.bottom,
                  from.tlRadiusX - next.tlRadiusX,
                ],
        );
        if (!_ticker.isActive) {
          _last = Duration.zero;
          _ticker.start();
        }
      }
    }
    _drawn.again();
  }

  void _tick(Duration elapsed) {
    _glide.step((elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    if (_glide.resting) _ticker.stop();
    _drawn.again();
  }

  @override
  Widget build(BuildContext context) {
    final shape = Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _GlidePainter(
              drawn: _drawn,
              glide: _glide,
              widget: widget,
              box: () => _box,
            ),
          ),
        ),
      ),
    );
    final child = RepaintBoundary(child: widget.child);
    return Stack(
      fit: StackFit.passthrough,
      children: widget.beds == null ? [child, shape] : [shape, child],
    );
  }
}

/// What is on the screen now.
class _Drawn extends ChangeNotifier {
  RRect? shape;

  void again() => notifyListeners();
}

class _GlidePainter extends CustomPainter {
  _GlidePainter({
    required this.drawn,
    required this.glide,
    required this.widget,
    required this.box,
  }) : super(repaint: drawn);

  final _Drawn drawn;
  final Glide glide;
  final GlideBox widget;
  final RenderBox? Function() box;

  @override
  void paint(Canvas canvas, Size size) {
    final box = this.box();
    if (box == null) return;
    final fill = Paint();
    if (widget.beds case final beds?) {
      fill.color = widget.bedColor ?? widget.color;
      for (final bed in beds(box)) {
        canvas.drawRRect(bed, fill);
      }
    }
    final at = widget.target(box);
    if (at == null) {
      drawn.shape = null;
      return;
    }
    final [left, top, right, bottom, radius] = glide.off;
    final around = Rect.fromLTRB(
      at.left + left,
      at.top + top,
      math.max(at.left + left, at.right + right),
      math.max(at.top + top, at.bottom + bottom),
    );
    final shape = RRect.fromRectAndRadius(
      around,
      Radius.circular(
        (at.tlRadiusX + radius).clamp(0.0, around.shortestSide / 2),
      ),
    );
    drawn.shape = shape;
    fill.color = widget.color;
    if (widget.beds == null) {
      fill
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
    }
    canvas.drawRRect(shape, fill);
  }

  @override
  bool shouldRepaint(_GlidePainter old) => true;
}

/// Says what shape [child] has to the eye, where it draws none itself.
class PadShape extends StatelessWidget {
  const PadShape({super.key, required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

Rect? _place(RenderObject? object, RenderBox within) {
  if (object is! RenderBox || !object.attached || !object.hasSize) return null;
  if (object.size.isEmpty) return null;
  return MatrixUtils.transformRect(
    object.getTransformTo(within),
    Offset.zero & object.size,
  );
}

double? _radiusOf(RenderObject? object) {
  if (object is! RenderDecoratedBox) return null;
  final decoration = object.decoration;
  if (decoration is! BoxDecoration) return null;
  if (decoration.border == null && (decoration.color?.a ?? 0) < 0.03) {
    return null;
  }
  if (decoration.shape == BoxShape.circle) return double.infinity;
  return decoration.borderRadius?.resolve(TextDirection.ltr).topLeft.x ?? 0;
}

/// The outline for [spot]: around what is seen of it, which is often smaller
/// than what can be touched, with its corners. A row that draws nothing gets
/// a rounded frame inside its bounds.
RRect? outlineOf(Element? spot, RenderBox within) {
  if (spot == null || !spot.mounted) return null;
  final touched = _place(spot.renderObject, within);
  if (touched == null) return null;
  (Rect, double)? seen;
  void visit(Element element) {
    if (seen != null) return;
    final widget = element.widget;
    final radius = widget is PadShape
        ? widget.radius
        : element is RenderObjectElement
        ? _radiusOf(element.renderObject)
        : null;
    if (radius != null) {
      final place = _place(element.renderObject, within);
      // Not the badge or the icon in a row.
      if (place != null &&
          place.width * place.height > touched.width * touched.height * 0.4) {
        seen = (place, radius);
        return;
      }
    }
    element.visitChildren(visit);
  }

  visit(spot);
  if (seen == null) {
    // Or it lies right in its card.
    var steps = 0;
    spot.visitAncestorElements((element) {
      if (element is RenderObjectElement) {
        final place = _place(element.renderObject, within);
        if (place == null ||
            (place.width - touched.width).abs() > 2 ||
            (place.height - touched.height).abs() > 2) {
          return false;
        }
        final radius = _radiusOf(element.renderObject);
        if (radius != null) {
          seen = (place, radius);
          return false;
        }
      }
      return ++steps < 24;
    });
  }
  if (seen case (final place, final radius)) {
    return RRect.fromRectAndRadius(
      place.inflate(4),
      Radius.circular(math.min(radius, place.shortestSide / 2) + 4),
    );
  }
  final inside = touched.deflate(2);
  return RRect.fromRectAndRadius(
    inside,
    Radius.circular(math.min(16, inside.shortestSide / 2)),
  );
}
