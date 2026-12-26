import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../core/state/game_pad.dart';
import '../../core/state/game_pad_touches.dart';

const PadLook padAtRest = (down: false, ways: 0, dx: 0, dy: 0, base: null);
const PadLook padSwitchedOn = (down: true, ways: 0, dx: 0, dy: 0, base: null);

/// How one control of the on-screen controller looks, as large as its extent.
class PadFace extends StatelessWidget {
  const PadFace({
    super.key,
    required this.control,
    required this.labels,
    required this.opacity,
    this.look = padAtRest,
  });

  final PadControl control;
  final PadLabels labels;
  final double opacity;
  final PadLook look;

  static IconData? _icon(PadButton button) => switch (button) {
    PadButton.share => Icons.filter_none_rounded,
    PadButton.options => Icons.menu_rounded,
    PadButton.home => Icons.sports_esports_rounded,
    PadButton.touchpad => Icons.touch_app_rounded,
    PadButton.up => Icons.keyboard_arrow_up_rounded,
    PadButton.down => Icons.keyboard_arrow_down_rounded,
    PadButton.left => Icons.keyboard_arrow_left_rounded,
    PadButton.right => Icons.keyboard_arrow_right_rounded,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final (:w, :h) = control.extent;
    final ink = Color.fromRGBO(
      255,
      255,
      255,
      look.down ? math.min(1, opacity + 0.3) : opacity,
    );
    Widget? label;
    if (control.kind == PadKind.button) {
      final only = control.buttons.length == 1 ? control.buttons.first : null;
      final side = math.min(w, h);
      final icon = only == null ? null : _icon(only);
      final drawn = only != null && only.isFace;
      if (icon != null) {
        label = Icon(icon, size: side * 0.52, color: ink);
      } else if (!drawn || labels != PadLabels.playstation) {
        label = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              [for (final each in control.buttons) padButtonName(each, labels)]
                  .join('+'),
              maxLines: 1,
              style: TextStyle(
                fontSize: side * 0.4,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        );
      }
    }
    if (control.kind == PadKind.areas) {
      label = Icon(Icons.control_camera_rounded, size: w * 0.52, color: ink);
    }
    if (control.kind == PadKind.touch) {
      label = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.touch_app_rounded, size: h * 0.36, color: ink),
          Text(
            control.right ? 'R' : 'L',
            style: TextStyle(
              fontSize: h * 0.26,
              height: 1.1,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ],
      );
    }
    if (control.kind == PadKind.touchpad) {
      label = Icon(
        _icon(PadButton.touchpad),
        size: h * 0.26,
        color: ink.withValues(alpha: ink.a * 0.6),
      );
    }
    return SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
        painter: _PadPainter(
          control: control,
          look: look,
          opacity: opacity,
          shapes: labels == PadLabels.playstation,
        ),
        child: label == null ? null : Center(child: label),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter({
    required this.control,
    required this.look,
    required this.opacity,
    required this.shapes,
  });

  final PadControl control;
  final PadLook look;
  final double opacity;

  /// Face buttons wear PlayStation's shapes.
  final bool shapes;

  Paint _fill(bool down) => Paint()
    ..color = down
        ? Color.fromRGBO(255, 255, 255, 0.45 * opacity + 0.1)
        : Color.fromRGBO(0, 0, 0, 0.45 * opacity);

  Paint get _line => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = Color.fromRGBO(255, 255, 255, 0.75 * opacity);

  @override
  void paint(Canvas canvas, Size size) {
    switch (control.kind) {
      case PadKind.button || PadKind.areas || PadKind.touch:
        _button(canvas, size);
      case PadKind.dpad:
        _dpad(canvas, size);
      case PadKind.stick:
        _stick(canvas, size);
      case PadKind.touchpad:
        final shape = RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          Radius.circular(size.shortestSide * 0.14),
        );
        canvas
          ..drawRRect(shape, _fill(look.down))
          ..drawRRect(shape, _line);
    }
  }

  void _button(Canvas canvas, Size size) {
    final around = (Offset.zero & size).deflate(1);
    final shape = RRect.fromRectAndRadius(
      around,
      Radius.circular(around.shortestSide / 2),
    );
    canvas
      ..drawRRect(shape, _fill(look.down))
      ..drawRRect(shape, _line);
    if (control.latch) {
      canvas.drawCircle(
        Offset(size.width / 2, size.height - 6),
        1.8,
        Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
      );
    }
    if (!shapes || control.buttons.length != 1) return;
    final button = control.buttons.first;
    if (!button.isFace) return;
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.2;
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide * 0.045
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = Color.fromRGBO(
        255,
        255,
        255,
        look.down ? math.min(1, opacity + 0.3) : opacity,
      );
    switch (button) {
      case PadButton.a:
        canvas
          ..drawLine(c + Offset(-r, -r), c + Offset(r, r), ink)
          ..drawLine(c + Offset(r, -r), c + Offset(-r, r), ink);
      case PadButton.b:
        canvas.drawCircle(c, r * 1.15, ink);
      case PadButton.x:
        canvas.drawRect(Rect.fromCircle(center: c, radius: r), ink);
      default:
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - r * 1.2)
            ..lineTo(c.dx + r * 1.15, c.dy + r * 0.8)
            ..lineTo(c.dx - r * 1.15, c.dy + r * 0.8)
            ..close(),
          ink,
        );
    }
  }

  void _dpad(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final half = size.width / 2 - 1;
    final arm = half * 0.34;
    const round = Radius.circular(8);
    final cross = Path.combine(
      PathOperation.union,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: half * 2, height: arm * 2),
          round,
        ),
      ),
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: arm * 2, height: half * 2),
          round,
        ),
      ),
    );
    canvas
      ..drawPath(cross, _fill(false))
      ..drawPath(cross, _line);
    for (final (button, angle) in const [
      (PadButton.right, 0.0),
      (PadButton.down, math.pi / 2),
      (PadButton.left, math.pi),
      (PadButton.up, -math.pi / 2),
    ]) {
      final on = look.ways & button.mask != 0;
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..rotate(angle);
      if (on) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(arm, -arm, half, arm).deflate(2),
            round,
          ),
          _fill(true),
        );
      }
      canvas
        ..drawPath(
          Path()
            ..moveTo(half * 0.82, 0)
            ..lineTo(half * 0.62, -half * 0.13)
            ..lineTo(half * 0.62, half * 0.13)
            ..close(),
          Paint()
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              on ? math.min(1, opacity + 0.3) : opacity,
            ),
        )
        ..restore();
    }
  }

  void _stick(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final half = size.width / 2 - 1;
    // One line around both: two would look bolder where they meet.
    final ring = Path.combine(
      PathOperation.union,
      Path()..addOval(Rect.fromCircle(center: c, radius: half)),
      _bump(c, half),
    );
    final knob = c + Offset(look.dx, look.dy) * half * 0.55;
    canvas
      ..drawPath(ring, _fill(false))
      ..drawPath(ring, _line)
      ..drawCircle(knob, half * 0.44, _fill(true))
      ..drawCircle(knob, half * 0.44, _line);
    if (look.down) canvas.drawCircle(knob, half * 0.36, _fill(true));
  }

  /// Says which stick it is: a soft corner that grows out of the ring, on the
  /// left one's upper left and the other way. Its sides leave the ring along
  /// it, so that nothing shows where they start.
  Path _bump(Offset c, double half) {
    const middle = 146 * math.pi / 180;
    const side = math.pi / 6;
    Offset at(double angle, double far) =>
        c +
        Offset((control.right ? -1 : 1) * math.cos(angle), -math.sin(angle)) *
            half *
            far;
    final (from, to) = (at(middle - side, 1), at(middle + side, 1));
    final tip = at(middle, 1 / math.cos(side));
    final (before, after) = (
      Offset.lerp(from, tip, 0.6)!,
      Offset.lerp(to, tip, 0.6)!,
    );
    return Path()
      ..moveTo(from.dx, from.dy)
      ..lineTo(before.dx, before.dy)
      ..quadraticBezierTo(tip.dx, tip.dy, after.dx, after.dy)
      ..lineTo(to.dx, to.dy)
      ..close();
  }

  @override
  bool shouldRepaint(_PadPainter old) =>
      old.control != control ||
      old.look != look ||
      old.opacity != opacity ||
      old.shapes != shapes;
}
