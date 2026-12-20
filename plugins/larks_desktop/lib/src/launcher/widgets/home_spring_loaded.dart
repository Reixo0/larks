import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:larks_flutter_sdk/effects.dart';

import '../home_drag_controller.dart';
import '../launcher_profile.dart';
import '../launcher_tones.dart';

/// Where a drop target's outline goes, in this widget's coordinates before
/// the pages shrink; [onPages] outlines shrink with the pages, the dock's
/// do not.
typedef HomeOutlinePlace = ({Rect rect, bool onPages});

/// Launcher3's spring-loaded home while an item is dragged on an upright
/// phone (SpringLoadedState, CellLayout), as Lawnchair 16 draws it:
/// - over 150 ms on the ZOOM_OUT curve, the pages shrink to 0.793 about a
///   point 0.646 down the workspace, the wallpaper blurs (depth 0.5) under a
///   20 % scrim of Neutral1_900 (getWorkspaceBackgroundAlpha);
/// - every page gets a panel (bg_celllayout): the workspace accent at 35 %,
///   28 dp corners; the page under the drag also a 2 dp accent border
///   (state_active). The panels follow the pager, so the neighbours peek in
///   at the sides and a page turn slides whole panels;
/// - the cell (or dock place) the drop would land in is outlined: an 8 px
///   accent stroke with 16 dp corners around the cell less 6 dp
///   (visualizeDropLocation). Each new outline fades in over 500 ms on a
///   quint ease-out while the last fades out, leaving a short trail;
/// - an outlined "Remove" pill (drop_target_bar) shows at the top, filled
///   while the drag rests on it.
///
/// The pages are really scaled, not just drawn smaller: a drop lands in the
/// cell under the finger.
class HomeSpringLoaded extends StatefulWidget {
  const HomeSpringLoaded({
    super.key,
    required this.drag,
    required this.metrics,
    required this.pages,
    required this.pageCount,
    required this.activePage,
    required this.outlinePlace,
    required this.child,
  });

  final ValueListenable<HomeDrag?> drag;
  final PhoneHomeMetrics metrics;

  /// Home's pager, which the page panels follow.
  final PageController pages;

  /// How many pages there are to draw panels for.
  final int Function() pageCount;

  /// The page under the drag, whose panel gets the border.
  final int? Function() activePage;

  /// Where [target]'s outline goes; null when it has none.
  final HomeOutlinePlace? Function(HomeDropTarget target) outlinePlace;
  final Widget child;

  @override
  State<HomeSpringLoaded> createState() => _HomeSpringLoadedState();
}

/// Launcher3's ZOOM_OUT interpolator: how an object's perceived scale
/// changes as it moves away from the camera.
class _ZoomOut extends Curve {
  const _ZoomOut();

  static const double _focal = 0.35;

  @override
  double transformInternal(double t) =>
      (1 - _focal / (_focal + t)) / (1 - _focal / (_focal + 1));
}

class _Tick extends ChangeNotifier {
  void tick() => notifyListeners();
}

class _Outline {
  _Outline(this.target, this.fade);

  final HomeDropTarget target;
  final AnimationController fade;
}

class _HomeSpringLoadedState extends State<HomeSpringLoaded>
    with TickerProviderStateMixin {
  late final _spring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  late final _eased = CurvedAnimation(parent: _spring, curve: const _ZoomOut());
  bool _active = false;

  /// The outlines on screen, the newest last (CellLayout keeps four).
  final _outlines = <_Outline>[];
  final _outlinesChanged = _Tick();

  static const Duration _outlineFade = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    _spring.addStatusListener(_statusChanged);
    widget.drag.addListener(_dragChanged);
  }

  void _statusChanged(AnimationStatus status) {
    final next = status != AnimationStatus.dismissed;
    if (next != _active) setState(() => _active = next);
  }

  @override
  void didUpdateWidget(covariant HomeSpringLoaded oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.drag != widget.drag) {
      oldWidget.drag.removeListener(_dragChanged);
      widget.drag.addListener(_dragChanged);
    }
  }

  @override
  void dispose() {
    widget.drag.removeListener(_dragChanged);
    for (final outline in _outlines) {
      outline.fade.dispose();
    }
    _outlinesChanged.dispose();
    _eased.dispose();
    _spring.dispose();
    super.dispose();
  }

  void _dragChanged() {
    final drag = widget.drag.value;
    // A drag inside an open folder keeps home as it is until it exits the
    // folder panel, and so does a held app whose menu is open until the
    // finger moves on.
    final springs =
        drag != null && drag.landing == null && drag.overGrid && !drag.preDrag;
    if (springs) {
      _spring.forward();
    } else {
      _spring.reverse();
    }
    final target = springs ? drag.target : null;
    final outlined = switch (target?.kind) {
      HomeDropKind.cell || HomeDropKind.dock => target,
      _ => null,
    };
    _outlineTo(outlined);
  }

  void _outlineTo(HomeDropTarget? target) {
    final current = _outlines.isEmpty ? null : _outlines.last;
    if (current != null && current.target == target) {
      // Back on the place it was leaving: it fades in again from where it is.
      if (target != null) current.fade.animateTo(1, curve: Curves.easeOutQuint);
      return;
    }
    if (current != null) {
      current.fade.animateTo(0, curve: Curves.easeOutQuint);
    }
    if (target == null) return;
    final fade = AnimationController(vsync: this, duration: _outlineFade);
    final outline = _Outline(target, fade);
    fade
      ..addListener(_outlinesChanged.tick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            !identical(_outlines.lastOrNull, outline) &&
            _outlines.remove(outline)) {
          fade.dispose();
        }
      });
    _outlines.add(outline);
    while (_outlines.length > 4) {
      _outlines.removeAt(0).fade.dispose();
    }
    fade.animateTo(1, curve: Curves.easeOutQuint);
  }

  /// Every page's panel on screen: page k sits k page widths along from
  /// the first, less the pager's scroll, all shrunk by [transform].
  List<({Rect rect, int page})> _panels(Matrix4 transform) {
    final metrics = widget.metrics;
    final pages = widget.pages;
    final scroll = pages.hasClients && pages.position.hasPixels
        ? pages.position.pixels
        : 0.0;
    final width = metrics.size.width;
    final screen = Offset.zero & metrics.size;
    return [
      for (var page = 0; page < widget.pageCount(); page++)
        (
          rect: MatrixUtils.transformRect(
            transform,
            metrics.workspace.shift(Offset(page * width - scroll, 0)),
          ),
          page: page,
        ),
    ].where((panel) => screen.overlaps(panel.rect)).toList();
  }

  Matrix4 _transformFor(double t, PhoneHomeMetrics metrics) {
    final scale = 1 - (1 - metrics.springScale) * t;
    final pivot = metrics.springPivot;
    return Matrix4.identity()
      ..translateByDouble(pivot.dx, pivot.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final dp = metrics.dp;
    final tones = LauncherTones.of(context);
    final accent = tones.workspaceAccent;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_active) ...[
          // Constant-sigma blur faded via compositor opacity: avoids rebuilding
          // the blur kernel on every frame of the 150 ms zoom.
          Positioned.fill(
            child: IgnorePointer(
              child: ShellBackdropBlur(
                edgeless: true,
                separateChild: true,
                strength: 0.5,
                opacity: _eased,
                borderRadius: BorderRadius.zero,
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                opacity: _eased,
                child: ColoredBox(
                  color: tones.dragScrim.withValues(alpha: 0.2),
                ),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: Listenable.merge([_eased, widget.pages, widget.drag]),
            builder: (context, _) {
              final t = _eased.value;
              if (t <= 0) return const SizedBox.shrink();
              final scale = 1 - (1 - metrics.springScale) * t;
              final transform = _transformFor(t, metrics);
              final active = widget.activePage();
              return Stack(
                fit: StackFit.expand,
                children: [
                  for (final panel in _panels(transform))
                    Positioned.fromRect(
                      rect: panel.rect,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.35 * t),
                            border: panel.page == active
                                ? Border.all(
                                    color: accent.withValues(alpha: t),
                                    width: 2 * dp * scale,
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(
                              28 * dp * scale,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        AnimatedBuilder(
          key: const ValueKey('home_spring_workspace'),
          animation: _eased,
          child: RepaintBoundary(child: widget.child),
          builder: (context, child) {
            final t = _eased.value;
            return Transform(
              transform: t == 0 ? Matrix4.identity() : _transformFor(t, metrics),
              child: child,
            );
          },
        ),
        if (_active) ...[
          AnimatedBuilder(
            animation: Listenable.merge([_eased, _outlinesChanged]),
            builder: (context, _) {
              final t = _eased.value;
              if (t <= 0 || _outlines.isEmpty) return const SizedBox.shrink();
              final scale = 1 - (1 - metrics.springScale) * t;
              final transform = _transformFor(t, metrics);
              return Stack(
                fit: StackFit.expand,
                children: [
                  for (final outline in _outlines)
                    if (widget.outlinePlace(outline.target) case final place?)
                      if (outline.fade.value * t > 0)
                        Positioned.fromRect(
                          rect: place.onPages
                              ? MatrixUtils.transformRect(transform, place.rect)
                              : place.rect,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: accent.withValues(
                                    alpha: outline.fade.value * t,
                                  ),
                                  // 8 device px (CellLayout.visualizeGrid).
                                  width: 4 * (place.onPages ? scale : 1),
                                ),
                                borderRadius: BorderRadius.circular(
                                  16 * dp * (place.onPages ? scale : 1),
                                ),
                              ),
                            ),
                          ),
                        ),
                ],
              );
            },
          ),
          Positioned.fromRect(
            rect: metrics.removeTarget,
            child: IgnorePointer(
              child: FadeTransition(
                opacity: _eased,
                child: ValueListenableBuilder<HomeDrag?>(
                  valueListenable: widget.drag,
                  builder: (context, drag, _) => _RemovePill(
                    dp: dp,
                    accent: accent,
                    hoverText: tones.dropTargetHoverText,
                    armed: drag?.target?.kind == HomeDropKind.remove,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RemovePill extends StatelessWidget {
  const _RemovePill({
    required this.dp,
    required this.accent,
    required this.hoverText,
    required this.armed,
  });

  final double dp;

  /// The workspace accent (Accent1_100): outline and text, and the fill
  /// while an item hovers over it.
  final Color accent;

  /// Text on the hovered pill (DropTargetHoverTextColor, Accent1_900).
  final Color hoverText;
  final bool armed;

  @override
  Widget build(BuildContext context) {
    final foreground = armed ? hoverText : accent;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: armed ? accent : const Color(0x00000000),
        border: Border.all(color: accent, width: dp),
        borderRadius: BorderRadius.circular(41),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.close_rounded, size: 24 * dp, color: foreground),
          SizedBox(width: 8 * dp),
          Text(
            'Remove',
            style: TextStyle(color: foreground, fontSize: 16 * dp),
          ),
        ],
      ),
    );
  }
}
