import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:larks_flutter_sdk/state.dart';

import 'desktop_workspace.dart';

/// How far along an edge its corners reach.
const double _corner = 18;

/// Takes hold of a window by its edges and corners. Lies in the scene right
/// above its window, and takes nothing but [DesktopWindowPlacement.resizeStrips].
class DesktopResizeEdges extends ConsumerWidget {
  const DesktopResizeEdges({required this.window, super.key});

  final LarksWindow window;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The strips follow from these alone; the list itself is never equal.
    final placement = ref.watch(
      desktopWorkspaceProvider.select((state) {
        final placement = state.placements[window.objectId];
        if (placement == null || placement.resizeStrips.isEmpty) return null;
        return (placement.frame, placement.titleBarRect, placement.frameBorder);
      }),
    );
    final strips = placement == null
        ? const <Rect>[]
        : ref
                  .read(desktopWorkspaceProvider)
                  .placements[window.objectId]
                  ?.resizeStrips ??
              const <Rect>[];
    if (strips.isEmpty) return const SizedBox.shrink();
    final [top, bottom, left, right] = strips;
    final bridge = ref.read(larksBridgeProvider);

    Widget handle(
      Rect rect,
      MouseCursor cursor, {
      bool top = false,
      bool bottom = false,
      bool left = false,
      bool right = false,
    }) => Positioned.fromRect(
      rect: rect,
      child: MouseRegion(
        cursor: cursor,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (event.buttons != kPrimaryButton) return;
            bridge.beginWindowResize(
              window,
              top: top,
              bottom: bottom,
              left: left,
              right: right,
            );
          },
        ),
      ),
    );

    const upDown = ShellMouseCursors.verticalResize;
    const leftRight = ShellMouseCursors.horizontalResize;
    const falling = ShellMouseCursors.diagonalNwSeResize;
    const rising = ShellMouseCursors.diagonalNeSwResize;
    Rect start(Rect strip) => Rect.fromLTRB(
      strip.left,
      strip.top,
      left.right + _corner,
      strip.bottom,
    );
    Rect end(Rect strip) => Rect.fromLTRB(
      right.left - _corner,
      strip.top,
      strip.right,
      strip.bottom,
    );
    Rect upper(Rect strip) =>
        Rect.fromLTRB(strip.left, strip.top, strip.right, strip.top + _corner);
    Rect lower(Rect strip) => Rect.fromLTRB(
      strip.left,
      strip.bottom - _corner,
      strip.right,
      strip.bottom,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        handle(top, upDown, top: true),
        handle(bottom, upDown, bottom: true),
        handle(left, leftRight, left: true),
        handle(right, leftRight, right: true),
        for (final rect in [start(top), upper(left)])
          handle(rect, falling, top: true, left: true),
        for (final rect in [end(bottom), lower(right)])
          handle(rect, falling, bottom: true, right: true),
        for (final rect in [end(top), upper(right)])
          handle(rect, rising, top: true, right: true),
        for (final rect in [start(bottom), lower(left)])
          handle(rect, rising, bottom: true, left: true),
      ],
    );
  }
}
