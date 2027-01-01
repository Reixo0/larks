import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../core/shell_plugin_services.dart';
import 'desktop_window_snapping.dart';
import 'desktop_workspace.dart';
import 'window_effects/desktop_visibility_transition.dart';

const double _buttonExtent = 32;
const double _buttonGap = 4;
const double _sidePadding = 8;

/// What a window is called on the desk: its title, or the application's name
/// when the title is only the application's id.
String desktopWindowName(
  BuildContext context,
  WidgetRef ref,
  LarksWindow window,
) {
  final title = localizedWindowTitle(context, window);
  if (title != window.appId) return title;
  return ref.watch(shellApplicationNameProvider(window.appId)) ?? title;
}

/// The picture of a window's title bar: icon, title and the three buttons.
///
/// Drawn inside the window's frame, so it follows every movement the window
/// makes. It lies outside the frame's own bounds, where nothing can be
/// pressed: [DesktopTitleBarInput] takes the presses.
class DesktopTitleBar extends ConsumerWidget {
  const DesktopTitleBar({
    required this.window,
    required this.active,
    required this.maximized,
    required this.radius,
    super.key,
  });

  /// The bar above a frame of [frameBorder], reaching down behind the rounded
  /// top corners of the window's content.
  static Widget above({
    required LarksWindow window,
    required bool active,
    required bool maximized,
    required double radius,
    required double frameBorder,
  }) => Positioned(
    left: 0,
    right: 0,
    top: frameBorder - DesktopMetrics.titleBarHeight,
    height: DesktopMetrics.titleBarHeight + radius,
    child: DesktopVisibilityFade(
      child: DesktopTitleBar(
        window: window,
        active: active,
        maximized: maximized,
        radius: radius,
      ),
    ),
  );

  final LarksWindow window;
  final bool active;
  final bool maximized;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = desktopWindowName(context, ref, window);
    final colors = context.shellColors;
    final foreground = active ? colors.textPrimary : colors.textSecondary;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          // Never see-through: another window's bar may lie right below.
          color: Color.alphaBlend(
            colors.surfaceContainer,
            colors.windowFrameSurface.withValues(alpha: 1),
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: DesktopMetrics.titleBarHeight,
            child: Row(
              children: [
                const SizedBox(width: 12),
                SizedBox.square(
                  dimension: 20,
                  child: FittedBox(
                    child: SizedBox.square(
                      dimension: 28,
                      child: ShellApplicationIcon(appId: window.appId),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                for (final icon in [
                  Icons.remove_rounded,
                  maximized
                      ? Icons.filter_none_rounded
                      : Icons.crop_square_rounded,
                  Icons.close_rounded,
                ]) ...[
                  const SizedBox(width: _buttonGap),
                  SizedBox.square(
                    dimension: _buttonExtent,
                    child: Icon(
                      icon,
                      size: icon == Icons.filter_none_rounded ? 14 : 18,
                      color: foreground,
                    ),
                  ),
                ],
                const SizedBox(width: _sidePadding),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Takes the presses on a window's title bar: drag to move, double click to
/// maximize, and the buttons. Lies in the scene right above its window.
class DesktopTitleBarInput extends ConsumerWidget {
  const DesktopTitleBarInput({
    required this.window,
    required this.onClose,
    super.key,
  });

  final LarksWindow window;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rect = ref.watch(
      desktopWorkspaceProvider.select(
        (state) => state.placements[window.objectId]?.titleBarRect,
      ),
    );
    if (rect == null) return const SizedBox.shrink();
    final bridge = ref.read(larksBridgeProvider);
    return Positioned.fromRect(
      rect: rect,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerDown: (_) => bridge.focusWindow(window),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onDoubleTap: () => bridge.toggleMaximizeWindow(window),
              onPanStart: (_) => bridge.beginWindowMove(window),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: _sidePadding),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: _buttonGap,
                children: [
                  _TitleBarButton(onTap: () => bridge.minimizeWindow(window)),
                  _TitleBarButton(
                    onTap: () => bridge.toggleMaximizeWindow(window),
                    onRest: (button) => showDesktopLayoutMenu(
                      ref,
                      button: button,
                      window: window,
                    ),
                  ),
                  _TitleBarButton(onTap: onClose),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The highlight over a button the bar already shows.
class _TitleBarButton extends StatefulWidget {
  const _TitleBarButton({required this.onTap, this.onRest});

  final VoidCallback onTap;

  /// The pointer rests on the button, whose place on the scene is given.
  final ValueChanged<Rect>? onRest;

  @override
  State<_TitleBarButton> createState() => _TitleBarButtonState();
}

class _TitleBarButtonState extends State<_TitleBarButton> {
  bool _hovered = false;
  bool _pressed = false;
  Timer? _rest;

  @override
  void dispose() {
    _rest?.cancel();
    super.dispose();
  }

  void _hover(bool hovered) {
    setState(() => _hovered = hovered);
    _rest?.cancel();
    final onRest = widget.onRest;
    if (!hovered || onRest == null) return;
    // As long as Android waits.
    _rest = Timer(const Duration(milliseconds: 350), () {
      final box = context.findRenderObject();
      if (!mounted || _pressed || box is! RenderBox) return;
      onRest(box.localToGlobal(Offset.zero) & box.size);
    });
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _hover(true),
    onExit: (_) => _hover(false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        _rest?.cancel();
        widget.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: _buttonExtent,
        height: _buttonExtent,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: context.shellColors.textPrimary.withValues(
            alpha: _pressed
                ? 0.18
                : _hovered
                ? 0.1
                : 0,
          ),
        ),
      ),
    ),
  );
}
