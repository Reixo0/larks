import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/motion.dart';

import '../../core/motion/android_motion.dart';
import '../home_drag_controller.dart';
import '../home_grid_geometry.dart';
import '../home_interactions.dart';
import 'home_item_icon.dart';
import 'home_tiles.dart';
import 'rect_follower.dart';

/// The tile lifted off home: it follows the finger, then settles into its
/// cell, or shrinks into the folder that takes it.
class HomeDragLayer extends StatefulWidget {
  const HomeDragLayer({super.key});

  @override
  State<HomeDragLayer> createState() => _HomeDragLayerState();
}

class _HomeDragLayerState extends State<HomeDragLayer>
    with TickerProviderStateMixin {
  /// Launcher3 `DragView.mEndScale`: (width + pre_drag_view_scale 6 dp) / width
  /// (~1.092 at 65 dp, 1.4625 logical px/dp).
  static const double _liftExtraPx = 6 * 1.4625;

  late final _lift = AnimationController(
    vsync: this,
    // LauncherDragController VIEW_ZOOM_DURATION = 150 ms.
    duration: androidDuration(150),
  );
  late final _land = AnimationController(
    vsync: this,
    duration: androidDuration(240),
  )..addStatusListener(_landed);
  final _rect = ValueNotifier(Rect.zero);
  late final _opacity = _land.drive(
    Animatable<double>.fromCallback(
      (t) => _absorbed ? 1 - AndroidInterpolators.accelerate.transform(t) : 1,
    ),
  );
  late HomeDragController _drag;
  bool _attached = false;
  HomeDrag? _shown;
  Rect _landFrom = Rect.zero;
  bool _absorbed = false;

  @override
  void initState() {
    super.initState();
    _lift.addListener(_place);
    _land.addListener(_place);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final drag = HomeInteractionScope.of(context).drag;
    if (_attached && identical(drag, _drag)) return;
    if (_attached) _detach();
    _drag = drag;
    _attached = true;
    _drag.drag.addListener(_dragChanged);
    _drag.pointer.addListener(_place);
    _dragChanged();
  }

  void _detach() {
    if (!_attached) return;
    _drag.drag.removeListener(_dragChanged);
    _drag.pointer.removeListener(_place);
  }

  @override
  void dispose() {
    _detach();
    _lift.dispose();
    _land.dispose();
    _rect.dispose();
    super.dispose();
  }

  void _dragChanged() {
    final drag = _drag.drag.value;
    final previous = _shown;
    if (drag == null) {
      if (previous != null) setState(() => _shown = null);
      return;
    }
    if (previous == null || previous.item.id != drag.item.id) {
      _land.value = 0;
      _lift.forward(from: 0);
      setState(() => _shown = drag);
    } else {
      _shown = drag;
    }
    final landing = drag.landing;
    if (landing != null && previous?.landing == null) {
      _landFrom = _liftedRect(drag);
      _absorbed = landing.absorbed;
      // DragLayer.animateViewIntoPosition: duration = 500 * DECELERATE_1_5(dist / 800),
      // clamped to [100, 500] ms (scaled by androidAnimatorScale).
      final dist = (_landFrom.center - landing.rect.center).distance;
      final progress = (dist / 800.0).clamp(0.0, 1.0);
      final rawMs =
          (500.0 * AndroidInterpolators.decelerate1_5.transform(progress))
              .clamp(100.0, 500.0);
      _land.duration = androidDuration(rawMs);
      _land.forward(from: 0);
    }
    _place();
  }

  void _landed(AnimationStatus status) {
    if (status == AnimationStatus.completed && _drag.drag.value != null) {
      _drag.landed();
    }
  }

  Rect _liftedRect(HomeDrag drag) {
    final rect = HomeDragController.visualRectFor(drag, _drag.pointer.value);
    if (drag.item.resizable) return rect;
    final targetScale = rect.width > 0
        ? (rect.width + _liftExtraPx) / rect.width
        : 1.092;
    final scale =
        1 + (targetScale - 1) * AndroidInterpolators.standard.transform(_lift.value);
    return Rect.fromCenter(
      center: rect.center,
      width: rect.width * scale,
      height: rect.height * scale,
    );
  }

  void _place() {
    final drag = _shown;
    final box = context.findRenderObject();
    if (drag == null || box is! RenderBox || !box.attached) return;
    final landing = drag.landing;
    final global = landing == null
        ? _liftedRect(drag)
        : Rect.lerp(
            _landFrom,
            landing.rect,
            AndroidInterpolators.decelerate1_5.transform(_land.value),
          )!;
    final origin = box.localToGlobal(Offset.zero);
    _rect.value = global.shift(-origin);
  }

  @override
  Widget build(BuildContext context) {
    final drag = _shown;
    if (drag == null) return const SizedBox.shrink();
    final item = drag.item;
    // Icons travel without their labels; a widget travels as it is.
    final size = item.resizable ? drag.size : Size.square(HomeTileMetrics.icon);
    return IgnorePointer(
      child: RectFollower(
        rect: _rect,
        size: size,
        child: FadeTransition(
          opacity: _opacity,
          child: item.resizable
              ? HomeGridItemCard(item: item)
              : HomeItemIcon(item: item, rasterize: true),
        ),
      ),
    );
  }
}
