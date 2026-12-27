import 'dart:ui' show Offset, Rect;

import 'package:flutter/animation.dart' show Cubic, Curves;
import 'package:flutter/physics.dart' show Simulation, SpringDescription;
import 'package:motor/motor.dart' as motor;

import 'motion.dart' show SettledSimulation, animationsRemoved;

/// A motion that arrives at once while Accessibility's "Remove animations"
/// is on. Every motion of [ShellSprings] is one: the motor package, and the
/// recents deck that steps these itself, know nothing of the setting.
class ShellSpring extends motor.Motion {
  ShellSpring(this._motion) : super(tolerance: _motion.tolerance);

  final motor.Motion _motion;

  @override
  bool get needsSettle => _motion.needsSettle;

  @override
  bool get unboundedWillSettle => _motion.unboundedWillSettle;

  @override
  Simulation createSimulation({
    double start = 0,
    double end = 1,
    double velocity = 0,
  }) => animationsRemoved
      ? SettledSimulation(end)
      : _motion.createSimulation(start: start, end: end, velocity: velocity);

  @override
  bool operator ==(Object other) =>
      other is ShellSpring && other._motion == _motion;

  @override
  int get hashCode => _motion.hashCode;
}

/// Android Launcher3 / Quickstep physical motion, scaled by the phone's
/// animator scale (0.75x: durations × 0.75, spring stiffness / 0.75²).
abstract final class ShellSprings {
  static const double _scale = 0.75;
  static const double _scale2 = _scale * _scale;

  /// Launcher's 500 ms launch timeline (scaled to 375 ms, decelerate curve).
  static final motor.Motion appOpen = ShellSpring(
    const motor.CurvedMotion(
      Duration(milliseconds: 375),
      Cubic(0.0, 0.0, 0.2, 1.0),
    ),
  );

  /// Launcher's RectFSpringAnim scale spring (`swipe_up_rect_scale`: stiffness
  /// 200, ratio 0.75, scaled by 0.75²). Used as the default single-motion
  /// close spring and for width/height in [appClosePerDimension].
  static final motor.Motion appClose = ShellSpring(
    motor.SpringMotion(
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 200.0 / _scale2,
        ratio: 0.75,
      ),
      snapToEnd: true,
    ),
  );

  /// Launcher's RectFSpringAnim per-dimension springs for
  /// [RectCenterSizeConverter] (`[centerX, centerY, width, height]`):
  /// `swipe_up_rect_x` (450 / 0.965), `swipe_up_rect_y` (400 / 0.95), and
  /// `swipe_up_rect_scale` (200 / 0.75), all scaled by 0.75².
  static final List<motor.Motion> appClosePerDimension = <motor.Motion>[
    ShellSpring(
      motor.SpringMotion(
        SpringDescription.withDampingRatio(
          mass: 1.0,
          stiffness: 450.0 / _scale2,
          ratio: 0.965,
        ),
        snapToEnd: true,
      ),
    ),
    ShellSpring(
      motor.SpringMotion(
        SpringDescription.withDampingRatio(
          mass: 1.0,
          stiffness: 400.0 / _scale2,
          ratio: 0.95,
        ),
        snapToEnd: true,
      ),
    ),
    appClose,
    appClose,
  ];

  /// Recents settling open (`swipe_up_rect_y`: stiffness 400, ratio 0.95)
  /// and closing back into an app (v2 stiffness 500, ratio 0.99).
  static final motor.Motion recentsOpen = ShellSpring(
    motor.SpringMotion(
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 400.0 / _scale2,
        ratio: 0.95,
      ),
      snapToEnd: true,
    ),
  );
  static final motor.Motion recentsClose = ShellSpring(
    motor.SpringMotion(
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 500.0 / _scale2,
        ratio: 0.99,
      ),
      snapToEnd: true,
    ),
  );

  /// The row of apps moving sideways (RectFSpringAnim x: 450 / 0.965).
  static final motor.Motion appStrip = ShellSpring(
    motor.SpringMotion(
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 450.0 / _scale2,
        ratio: 0.965,
      ),
      snapToEnd: true,
    ),
  );

  /// Recents edge bounce (RectFSpringAnim scale: 200 / 0.75).
  static final motor.Motion recentsEdge = ShellSpring(
    motor.SpringMotion(
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 200.0 / _scale2,
        ratio: 0.75,
      ),
      snapToEnd: true,
    ),
  );

  /// A recents card returning to its slot (200 / 0.75) or dismissing
  /// (500 / 0.99).
  static final motor.Motion cardReturn = ShellSpring(
    motor.SpringMotion(
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 200.0 / _scale2,
        ratio: 0.75,
      ),
    ),
  );
  static final motor.Motion cardDismiss = ShellSpring(
    motor.SpringMotion(
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 500.0 / _scale2,
        ratio: 0.99,
      ),
    ),
  );

  /// Content fade (Launcher recents 217 ms LINEAR, scaled to 163 ms).
  static final motor.Motion contentFade = ShellSpring(
    const motor.CurvedMotion(Duration(milliseconds: 163), Curves.linear),
  );
}

/// Animates a [Rect] as its centre and size rather than its four edges.
///
/// Edge springs would let opposite sides settle at different moments and
/// skew the shape; centre and size keep a card's proportions coherent, and
/// carry a finger's velocity as one centre velocity.
class RectCenterSizeConverter extends motor.MotionConverter<Rect> {
  const RectCenterSizeConverter();

  @override
  List<double> normalize(Rect value) => [
    value.center.dx,
    value.center.dy,
    value.width,
    value.height,
  ];

  @override
  Rect denormalize(List<double> values) => Rect.fromCenter(
    center: Offset(values[0], values[1]),
    width: values[2] < 0 ? 0 : values[2],
    height: values[3] < 0 ? 0 : values[3],
  );
}
