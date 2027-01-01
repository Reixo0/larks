import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/popups.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../core/output/phone_desk.dart';

/// The part of [area] a window let go now would take, or null for none.
Rect? desktopSnapArea(Rect area, LarksWindowAction action) => switch (action) {
  LarksWindowAction.snapPreviewLeft => Rect.fromLTRB(
    area.left,
    area.top,
    area.center.dx,
    area.bottom,
  ),
  LarksWindowAction.snapPreviewRight => Rect.fromLTRB(
    area.center.dx,
    area.top,
    area.right,
    area.bottom,
  ),
  LarksWindowAction.snapPreviewMaximize => area,
  _ => null,
};

/// Where the window being dragged would go, in scene coordinates.
final desktopSnapPreviewProvider =
    NotifierProvider<DesktopSnapPreviewNotifier, Rect?>(
      DesktopSnapPreviewNotifier.new,
    );

class DesktopSnapPreviewNotifier extends Notifier<Rect?> {
  @override
  Rect? build() => null;

  void show(Rect? area) => state = area;
}

/// How often each window was put in a new place in one step, by object id.
final desktopArrangedWindowsProvider =
    NotifierProvider<DesktopArrangedWindowsNotifier, Map<int, int>>(
      DesktopArrangedWindowsNotifier.new,
    );

class DesktopArrangedWindowsNotifier extends Notifier<Map<int, int>> {
  @override
  Map<int, int> build() => const {};

  void arranged(int objectId) =>
      state = {...state, objectId: (state[objectId] ?? 0) + 1};
}

/// The tint over the place a dragged window would take.
class DesktopSnapPreview extends ConsumerStatefulWidget {
  const DesktopSnapPreview({super.key});

  @override
  ConsumerState<DesktopSnapPreview> createState() => _DesktopSnapPreviewState();
}

class _DesktopSnapPreviewState extends ConsumerState<DesktopSnapPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  Rect? _area;

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(desktopSnapPreviewProvider, (_, area) {
      if (area == null) {
        _shown.reverse();
        return;
      }
      if (area != _area) _shown.value = 0;
      setState(() => _area = area);
      _shown.forward();
    });
    final area = _area;
    if (area == null) return const SizedBox.shrink();
    final color = context.shellColors.surfaceContainerHighest;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _shown,
        builder: (context, child) {
          if (_shown.isDismissed) return const SizedBox.shrink();
          final grown = Curves.easeOutCubic.transform(_shown.value);
          // Android's indicator grows from nine tenths into its place.
          final inset = Size(area.width, area.height) * 0.05 * (1 - grown);
          return Stack(
            children: [
              Positioned.fromRect(
                rect: Rect.fromLTRB(
                  area.left + inset.width,
                  area.top + inset.height,
                  area.right - inset.width,
                  area.bottom - inset.height,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.6 * _shown.value),
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The choices under the maximize button while the pointer rests on it.
/// [button] is the button in scene coordinates.
void showDesktopLayoutMenu(
  WidgetRef ref, {
  required Rect button,
  required LarksWindow window,
}) {
  final outputs = ref.read(deskDisplayLayoutProvider)?.outputs;
  final bounds = outputs
      ?.where((output) => output.logicalRect.contains(button.center))
      .firstOrNull
      ?.logicalRect;
  final bridge = ref.read(larksBridgeProvider);
  ref
      .read(shellPopupControllerProvider.notifier)
      .show(
        keyName: 'desktop-layout-menu',
        debugLabel: 'Window layout menu',
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 150),
        builder: (context, handle) => _LayoutMenu(
          button: button,
          bounds: bounds,
          onClose: handle.close,
          onMaximize: () => bridge.toggleMaximizeWindow(window),
          onFullscreen: () => bridge.toggleFullscreenWindow(window),
          onHalf: (left) => bridge.snapWindow(window, left: left),
        ),
      );
}

class _LayoutMenu extends StatefulWidget {
  const _LayoutMenu({
    required this.button,
    required this.bounds,
    required this.onClose,
    required this.onMaximize,
    required this.onFullscreen,
    required this.onHalf,
  });

  final Rect button;
  final Rect? bounds;
  final VoidCallback onClose;
  final VoidCallback onMaximize;
  final VoidCallback onFullscreen;
  final ValueChanged<bool> onHalf;

  @override
  State<_LayoutMenu> createState() => _LayoutMenuState();
}

class _LayoutMenuState extends State<_LayoutMenu> {
  static const Size _size = Size(372, 113);
  static const Size _tile = Size(108, 60);
  Timer? _leaving;
  bool _closed = false;

  @override
  void dispose() {
    _leaving?.cancel();
    super.dispose();
  }

  /// Closes the menu a moment after the pointer went elsewhere. It rests on
  /// the button as the menu opens, and tells nothing until it moves.
  void _follow(Offset pointer, List<Rect> kept) {
    if (kept.any((rect) => rect.contains(pointer))) {
      _leaving?.cancel();
      _leaving = null;
    } else {
      _leaving ??= Timer(const Duration(milliseconds: 250), _close);
    }
  }

  void _close() {
    _leaving?.cancel();
    if (_closed) return;
    _closed = true;
    widget.onClose();
  }

  void _pick(VoidCallback action) {
    _close();
    action();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final within = (widget.bounds ?? Offset.zero & constraints.biggest)
          .deflate(8);
      final left = (widget.button.center.dx - _size.width / 2).clamp(
        within.left,
        within.right - _size.width,
      );
      final top = widget.button.bottom + 6;
      final l10n = context.l10n;
      // The button itself, and the way from it to the menu.
      final way = Rect.fromLTRB(
        widget.button.left,
        widget.button.top,
        widget.button.right,
        top,
      );
      final menu = Offset(left, top) & _size;
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerHover: (event) => _follow(event.localPosition, [way, menu]),
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: way,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _pick(widget.onMaximize),
              ),
            ),
            Positioned.fromRect(
              rect: menu,
              child: MouseRegion(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.shellColors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: context.shellColors.hairlineWindow,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: context.shellColors.shadowSoft,
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _Choice(
                        label: l10n.desktopWindowFullScreen,
                        child: _Tile(
                          size: _tile,
                          inset: 0,
                          onTap: () => _pick(widget.onFullscreen),
                        ),
                      ),
                      _Choice(
                        label: l10n.desktopWindowMaximize,
                        child: _Tile(
                          size: _tile,
                          inset: 4,
                          onTap: () => _pick(widget.onMaximize),
                        ),
                      ),
                      _Choice(
                        label: l10n.desktopWindowResize,
                        child: Row(
                          children: [
                            for (final half in [true, false])
                              _Tile(
                                size: Size(_tile.width / 2, _tile.height),
                                inset: 4,
                                onTap: () => _pick(() => widget.onHalf(half)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      child,
      const SizedBox(height: 6),
      Text(
        label,
        style: TextStyle(
          color: context.shellColors.textPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );
}

class _Tile extends StatefulWidget {
  const _Tile({required this.size, required this.inset, required this.onTap});

  final Size size;
  final double inset;
  final VoidCallback onTap;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox.fromSize(
          size: widget.size,
          child: Padding(
            padding: EdgeInsets.all(widget.inset),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              decoration: BoxDecoration(
                color: _hovered
                    ? ShellTheme.of(context).accent
                    : colors.textPrimary.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
