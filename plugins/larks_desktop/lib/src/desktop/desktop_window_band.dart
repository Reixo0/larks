import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../core/shell_plugin_services.dart' show ShellApplicationIcon;
import 'state/desktop_window_switcher.dart';

/// Alt+Tab over freely placed windows: a band of small windows along the top
/// of the monitor, while the windows themselves stay where they are.
class DesktopWindowBand extends StatefulWidget {
  const DesktopWindowBand({
    super.key,
    required this.switcher,
    required this.windowsById,
    required this.bounds,
    required this.buildPreview,
  });

  final DesktopWindowSwitcherState switcher;
  final Map<int, LarksWindow> windowsById;

  /// The monitor the band is on.
  final Rect bounds;
  final Widget Function(BuildContext context, int windowId) buildPreview;

  @override
  State<DesktopWindowBand> createState() => _DesktopWindowBandState();
}

class _DesktopWindowBandState extends State<DesktopWindowBand>
    with TickerProviderStateMixin {
  static const double _tileWidth = 218;
  static const double _tileHeight = 136;
  static const double _gap = 16;
  static const double _margin = 16;
  static const double _top = 56;

  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final AnimationController _close = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(DesktopWindowBand oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
    if (oldWidget.switcher.selectedIndex != widget.switcher.selectedIndex) {
      _reveal();
    }
  }

  void _follow() {
    if (widget.switcher.expandedChromeVisible) {
      if (_open.isDismissed) _open.forward();
    } else if (!_open.isDismissed && _close.isDismissed) {
      _close.forward();
    }
  }

  /// Keeps the selected window inside a band that is too full to show all.
  void _reveal() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final left = widget.switcher.selectedIndex * (_tileWidth + _gap);
    final target = position.pixels.clamp(
      left + _tileWidth + _gap * 2 - position.viewportDimension,
      left,
    );
    _scroll.animateTo(
      target.clamp(0, position.maxScrollExtent).toDouble(),
      duration: const Duration(milliseconds: 250),
      curve: Motion.md3Emphasized,
    );
  }

  @override
  void dispose() {
    _open.dispose();
    _close.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// How far a part that starts [from] ms in and lasts [length] ms has come.
  double _part(AnimationController of, int from, int length, Curve curve) {
    final ms = of.value * of.duration!.inMilliseconds;
    return curve.transform(((ms - from) / length).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final colors = context.shellColors;
    final switcher = widget.switcher;
    final selected = widget.windowsById[switcher.selectedObjectId];
    const height = _tileHeight + _gap * 2;
    final band = SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(_gap),
      child: Row(
        children: [
          for (final (index, id) in switcher.objectIds.indexed)
            if (widget.windowsById[id] case final window?)
              Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : _gap),
                child: _Tile(
                  window: window,
                  selected: id == switcher.selectedObjectId,
                  child: widget.buildPreview(context, id),
                ),
              ),
        ],
      ),
    );
    return Positioned.fill(
      child: ShellInputRegion(
        debugLabel: 'Desktop window band',
        active: switcher.isSelecting,
        pointerPolicy: ShellPointerPolicy.fullScene,
        keyboardPolicy: ShellKeyboardPolicy.capture,
        compositorPolicy: ShellCompositorPolicy.exclusive,
        child: IgnorePointer(
          child: Stack(
            children: [
              Positioned(
                left: widget.bounds.left + _margin,
                width: (widget.bounds.width - _margin * 2).clamp(
                  0,
                  double.infinity,
                ),
                top: widget.bounds.top + _top,
                height: height,
                child: Semantics(
                  liveRegion: true,
                  label: selected == null
                      ? null
                      : context.l10n.windowSwitcherSelected(
                          localizedWindowTitle(context, selected),
                        ),
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_open, _close]),
                    child: band,
                    builder: (context, child) {
                      final leaving = _close.value > 0;
                      final shown = still
                          ? (_open.isDismissed || leaving ? 0.0 : 1.0)
                          : _part(_open, 0, 83, Curves.linear) *
                                (1 - _part(_close, 67, 83, Curves.linear));
                      if (shown == 0) return const SizedBox.shrink();
                      final grown = still
                          ? 1.0
                          : _part(
                              _open,
                              0,
                              333,
                              Motion.md3EmphasizedDecelerate,
                            );
                      final content = still
                          ? 1.0
                          : _part(_open, 83, 83, Curves.linear) *
                                (1 - _part(_close, 0, 83, Curves.linear));
                      final x = still
                          ? 0.0
                          : -32 *
                                (1 -
                                    _part(_open, 0, 500, Motion.md3Emphasized));
                      final y = still
                          ? 0.0
                          : -40 * (1 - grown) -
                                40 *
                                    _part(
                                      _close,
                                      0,
                                      333,
                                      Motion.md3EmphasizedAccelerate,
                                    );
                      final radius = BorderRadius.circular(
                        lerpDouble(7, 28, grown)!,
                      );
                      return Align(
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                          width: double.infinity,
                          height: height * lerpDouble(0.45, 1, grown)!,
                          child: Opacity(
                            opacity: shown,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh.withValues(
                                  alpha: 1,
                                ),
                                borderRadius: radius,
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.shadowSoft,
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: radius,
                                child: OverflowBox(
                                  alignment: Alignment.topCenter,
                                  minHeight: height,
                                  maxHeight: height,
                                  child: Transform.translate(
                                    offset: Offset(x, y),
                                    child: Opacity(
                                      opacity: content,
                                      child: child,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.window,
    required this.selected,
    required this.child,
  });

  final LarksWindow window;
  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = window.presentationCoordinateRect.size;
    return SizedBox(
      width: _DesktopWindowBandState._tileWidth,
      height: _DesktopWindowBandState._tileHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ColoredBox(
                color: context.shellColors.surfaceContainerHighest,
                child: size.isEmpty
                    ? null
                    : FittedBox(
                        fit: BoxFit.cover,
                        clipBehavior: Clip.hardEdge,
                        alignment: Alignment.topCenter,
                        child: SizedBox.fromSize(size: size, child: child),
                      ),
              ),
            ),
          ),
          Center(
            child: SizedBox.square(
              dimension: 48,
              child: ShellApplicationIcon(appId: window.appId),
            ),
          ),
          if (selected)
            Positioned.fill(
              left: -5,
              top: -5,
              right: -5,
              bottom: -5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(21),
                  border: Border.all(
                    color: context.shellTheme.accentPalette.primary,
                    width: 3,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
