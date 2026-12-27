import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// ViewConfiguration.getLongPressTimeout: Accessibility's "Touch and hold
/// delay". The shell's root keeps it; every hold reads it as a finger goes
/// down.
Duration androidLongPress = const Duration(milliseconds: 400);

/// A long press after [androidLongPress], or [share] of it (Launcher3's
/// CheckLongPressHelper waits three quarters).
class HoldGestureRecognizer extends LongPressGestureRecognizer {
  HoldGestureRecognizer({this.share = 1, super.debugOwner});

  final double share;

  @override
  Duration get deadline => androidLongPress * share;
}

/// A [GestureDetector] whose long press waits as long as the user chose.
class HoldDetector extends StatelessWidget {
  const HoldDetector({
    this.behavior,
    this.dragStartBehavior = DragStartBehavior.start,
    this.onTapDown,
    this.onTapUp,
    this.onTapCancel,
    this.onTap,
    this.onHorizontalDragDown,
    this.onHorizontalDragUpdate,
    this.onHorizontalDragEnd,
    this.onLongPress,
    this.onLongPressStart,
    this.onLongPressMoveUpdate,
    this.onLongPressEnd,
    this.onLongPressCancel,
    required this.child,
    super.key,
  });

  final HitTestBehavior? behavior;
  final DragStartBehavior dragStartBehavior;
  final GestureTapDownCallback? onTapDown;
  final GestureTapUpCallback? onTapUp;
  final GestureTapCancelCallback? onTapCancel;
  final GestureTapCallback? onTap;
  final GestureDragDownCallback? onHorizontalDragDown;
  final GestureDragUpdateCallback? onHorizontalDragUpdate;
  final GestureDragEndCallback? onHorizontalDragEnd;
  final GestureLongPressCallback? onLongPress;
  final GestureLongPressStartCallback? onLongPressStart;
  final GestureLongPressMoveUpdateCallback? onLongPressMoveUpdate;
  final GestureLongPressEndCallback? onLongPressEnd;
  final GestureLongPressCancelCallback? onLongPressCancel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final holds = onLongPress != null || onLongPressStart != null;
    return GestureDetector(
      behavior: behavior,
      dragStartBehavior: dragStartBehavior,
      onTapDown: onTapDown,
      onTapUp: onTapUp,
      onTapCancel: onTapCancel,
      onTap: onTap,
      onHorizontalDragDown: onHorizontalDragDown,
      onHorizontalDragUpdate: onHorizontalDragUpdate,
      onHorizontalDragEnd: onHorizontalDragEnd,
      child: RawGestureDetector(
        behavior: behavior,
        gestures: <Type, GestureRecognizerFactory>{
          if (holds)
            LongPressGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  LongPressGestureRecognizer
                >(
                  () => HoldGestureRecognizer(debugOwner: this),
                  (recognizer) => recognizer
                    ..onLongPress = onLongPress
                    ..onLongPressStart = onLongPressStart
                    ..onLongPressMoveUpdate = onLongPressMoveUpdate
                    ..onLongPressEnd = onLongPressEnd
                    ..onLongPressCancel = onLongPressCancel,
                ),
        },
        child: child,
      ),
    );
  }
}
