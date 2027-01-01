import 'package:larks_desktop/src/core/android_text_scaler.dart';
import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_desktop/src/core/state/reference_shell_metrics.dart';

import 'package:larks_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../desktop/desktop_scene_layers.dart';
import '../../core/output/phone_desk.dart';

/// Larks's own overlay, such as the authentication prompt, above the
/// phone's shell and apps and below its keyboard, over a dimmed screen.
///
/// It sits where `ReferenceShellMetrics.systemOverlayRect` says, between the
/// status bar and the keyboard, and the input layout hands it the touches
/// there. The dimmed rest belongs to the shell: nothing under it takes a
/// touch, and a tap there or a swipe from an edge cancels, as with Android's
/// dialogs.
///
/// On a phone the overlay is its card and nothing more, which it draws
/// itself.
class MobileSystemOverlayLayer extends ConsumerWidget {
  const MobileSystemOverlayLayer({super.key});

  static const Color _dim = Color(0x99000000);
  static const Duration _fade = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overlay = ref.watch(
      referenceShellProvider.select((state) => state.systemOverlay),
    );
    final keyboard = ref.watch(
      referenceShellProvider.select((state) => state.edgePanelDragProgress),
    );
    final displayLayout = ref.watch(
      sceneDisplayLayoutProvider(ShellPart.of(context)),
    );
    final viewSize = MediaQuery.sizeOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: overlay == null,
          child: _Outside(
            onCancel: () =>
                ref.read(larksBridgeProvider).sendKeyboardKey('Escape'),
            child: AnimatedOpacity(
              opacity: overlay == null ? 0 : 1,
              duration: _fade,
              child: const ColoredBox(color: _dim),
            ),
          ),
        ),
        if (overlay != null)
          IgnorePointer(
            child: TweenAnimationBuilder<double>(
              key: ValueKey<String>('system-overlay-${overlay.surfaceId}'),
              tween: Tween(begin: 0, end: 1),
              duration: _fade,
              // The card settles its size in its first frames; it fades in
              // meanwhile.
              builder: (context, shown, layer) =>
                  Opacity(opacity: shown, child: layer),
              // The surface places itself, which takes a stack of its own.
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DesktopLayerShellSurface(
                    surface: overlay,
                    displayLayout: displayLayout,
                    rect: ReferenceShellMetrics.systemOverlayRect(
                      viewSize,
                      overlay.geometry!.size,
                      keyboard,
                    ),
                    material: false,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// What lies around the card: a tap cancels, and so does a swipe inward from
/// a side edge or up from the bottom one.
class _Outside extends StatefulWidget {
  const _Outside({required this.onCancel, required this.child});

  final VoidCallback onCancel;
  final Widget child;

  @override
  State<_Outside> createState() => _OutsideState();
}

class _OutsideState extends State<_Outside> {
  Offset? _from;
  Offset _moved = Offset.zero;

  void _start(DragStartDetails details) {
    _from = details.localPosition;
    _moved = Offset.zero;
  }

  void _update(DragUpdateDetails details) => _moved += details.delta;

  void _end(DragEndDetails _) {
    final from = _from;
    _from = null;
    final size = context.size;
    if (from == null || size == null) return;
    final edge = 32 * androidDp(size.shortestSide);
    final far = 24 * androidDp(size.shortestSide);
    if (from.dx < edge && _moved.dx > far ||
        from.dx > size.width - edge && _moved.dx < -far ||
        from.dy > size.height - edge && _moved.dy < -far) {
      widget.onCancel();
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: widget.onCancel,
    onPanStart: _start,
    onPanUpdate: _update,
    onPanEnd: _end,
    onPanCancel: () => _from = null,
    child: widget.child,
  );
}
