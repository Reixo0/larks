import 'package:flutter/widgets.dart';

/// Draws [child] as one picture while it moves.
///
/// Nothing keeps a layer's pixels between frames here: content that only
/// slides or scales is drawn again, tile by tile, on every frame. While
/// [moving] holds, this renders [child] into an image once and draws only
/// that; otherwise the child paints live and the image is released.
///
/// The picture is taken when the motion begins and is not refreshed during
/// it: a change made meanwhile shows when it ends.
class MotionSnapshot extends StatefulWidget {
  const MotionSnapshot({
    super.key,
    required this.motion,
    required this.moving,
    required this.child,
  });

  /// Tells when to ask [moving] again.
  final Listenable motion;
  final bool Function() moving;
  final Widget child;

  @override
  State<MotionSnapshot> createState() => _MotionSnapshotState();
}

class _MotionSnapshotState extends State<MotionSnapshot> {
  final _controller = SnapshotController();

  @override
  void initState() {
    super.initState();
    widget.motion.addListener(_update);
    _update();
  }

  @override
  void didUpdateWidget(covariant MotionSnapshot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion != widget.motion) {
      oldWidget.motion.removeListener(_update);
      widget.motion.addListener(_update);
    }
    _update();
  }

  @override
  void dispose() {
    widget.motion.removeListener(_update);
    _controller.dispose();
    super.dispose();
  }

  void _update() => _controller.allowSnapshotting = widget.moving();

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SnapshotWidget(
      controller: _controller,
      mode: SnapshotMode.permissive,
      autoresize: true,
      child: widget.child,
    ),
  );
}
