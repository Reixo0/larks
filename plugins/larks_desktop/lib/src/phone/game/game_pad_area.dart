import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Whether a control of the on-screen controller is at a place on the
/// screen; null while none shows.
bool Function(Offset global)? gamePadTakes;

/// Whether the game's stats are at a place on the screen; null while none
/// show.
bool Function(Offset global)? gameStatsAt;

/// Lets what touches a control of the on-screen controller through, for the
/// strips along the edges that lie over it. The game's stats hear a touch
/// together with the strip: held, it is theirs, and pulled, the strip's.
class BesideGamePad extends SingleChildRenderObjectWidget {
  const BesideGamePad({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBesideGamePad();
}

class _RenderBesideGamePad extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final global = localToGlobal(position);
    if (gamePadTakes?.call(global) ?? false) return false;
    return super.hitTest(result, position: position) &&
        !(gameStatsAt?.call(global) ?? false);
  }
}
