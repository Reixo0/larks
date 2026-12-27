import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shows the piece of [child], laid out as large as the [screen], that lies
/// where this widget is: a window onto it. The caller clips it.
class ScreenAligned extends SingleChildRenderObjectWidget {
  const ScreenAligned({required this.screen, super.key, super.child});

  final Size screen;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderScreenAligned(screen);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderScreenAligned).screen = screen;
}

class _RenderScreenAligned extends RenderProxyBox {
  _RenderScreenAligned(this._screen);

  Size _screen;
  set screen(Size value) {
    if (value == _screen) return;
    _screen = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    child?.layout(BoxConstraints.tight(_screen));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      false;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final origin = localToGlobal(Offset.zero);
    transform.translateByDouble(-origin.dx, -origin.dy, 0, 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    context.paintChild(child, offset - localToGlobal(Offset.zero));
  }
}
