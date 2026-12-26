import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Whether a control of the on-screen controller is at a place on the
/// screen; null while none shows.
bool Function(Offset global)? gamePadTakes;

/// Lets what touches a control of the on-screen controller through, for the
/// strips along the edges that lie over it.
class BesideGamePad extends SingleChildRenderObjectWidget {
  const BesideGamePad({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBesideGamePad();
}

class _RenderBesideGamePad extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (gamePadTakes?.call(localToGlobal(position)) ?? false) return false;
    return super.hitTest(result, position: position);
  }
}
