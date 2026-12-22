import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// A sheet over home whose list, pulled down past its top, takes the whole
/// sheet with the finger from then on.
mixin SheetPull<T extends StatefulWidget> on State<T> {
  bool _pulling = false;
  VelocityTracker? _velocity;

  /// The finger pulls the sheet instead of scrolling the list.
  bool get pulling => _pulling;

  /// A finger is on the list.
  bool get touched => _velocity != null;

  /// The finger pulled the sheet down by [dy] pixels (up when negative).
  void pull(double dy);

  /// The finger let go at [velocity] pixels a second downwards.
  void letGo(double velocity);

  bool pullScrolled(ScrollNotification notification) {
    if (notification is OverscrollNotification &&
        notification.overscroll < 0 &&
        notification.dragDetails != null &&
        !_pulling) {
      _pulling = true;
      pull(-notification.overscroll);
    }
    return false;
  }

  void pullDown(PointerDownEvent event) {
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  void pullMove(PointerMoveEvent event) {
    _velocity?.addPosition(event.timeStamp, event.position);
    if (_pulling) pull(event.delta.dy);
  }

  void pullUp(PointerEvent event) {
    final velocity = _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
    _velocity = null;
    if (!_pulling) return;
    letGo(event is PointerCancelEvent ? 0 : velocity);
    // The list settles after this event: it must not fling with the pull.
    scheduleMicrotask(() => _pulling = false);
  }
}

/// The list holds still while the finger pulls the sheet.
class PullLockPhysics extends ScrollPhysics {
  const PullLockPhysics({required this.locked, super.parent});

  final bool Function() locked;

  @override
  PullLockPhysics applyTo(ScrollPhysics? ancestor) =>
      PullLockPhysics(locked: locked, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      locked() ? 0 : super.applyPhysicsToUserOffset(position, offset);

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) => locked() ? null : super.createBallisticSimulation(position, velocity);
}
