import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/motion.dart' show SelectedListenable;

import 'home_grid_geometry.dart';
import 'home_interactions.dart';
import 'home_page_wrap.dart';
import 'launcher_profile.dart';
import 'widgets/home_empty_state.dart';
import 'widgets/home_grid_page.dart';
import 'widgets/page_dots.dart';

/// The paged home grid and its page dots.
class HomePager extends StatefulWidget {
  const HomePager({
    super.key,
    required this.slots,
    required this.hasError,
    required this.controller,
    required this.viewportKey,
    required this.onLayout,
    required this.onPageChanged,
    this.phone,
  });

  /// Lawnchair's upright phone layout; null keeps the panel layout.
  final PhoneHomeMetrics? phone;

  /// Null while the grid loads.
  final List<HomeGridItem?>? slots;
  final bool hasError;
  final PageController controller;

  /// Marks the grid viewport, whose coordinates [HomeGridGeometry] uses.
  final GlobalKey viewportKey;
  final ValueChanged<HomeGridGeometry> onLayout;
  final ValueChanged<int> onPageChanged;

  static const double inset = 22;
  static const double dotsReservedHeight = 7;

  /// Icon and label of a phone tile; rows below a taller cell show no more.
  static const double _rowVisualHeight = 126;

  @override
  State<HomePager> createState() => _HomePagerState();
}

typedef _PagerMode = ({bool locked, bool extraPage});

class _HomePagerState extends State<HomePager> {
  HomeInteractions? _interactions;
  SelectedListenable<_PagerMode>? _mode;

  /// Built pages, reused while slots and geometry hold: locking the pager
  /// for a drag must not rebuild every tile on its pages.
  final _pages = <int, Widget>{};
  List<HomeGridItem?>? _pagesSlots;
  HomeGridGeometry? _pagesGeometry;
  LauncherProfile? _pagesProfile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final interactions = HomeInteractionScope.of(context);
    if (identical(interactions, _interactions)) return;
    _interactions = interactions;
    _mode?.dispose();
    // A held tile or widget frame owns the finger: the pager stays put, and
    // a drag gets an empty page past the last to drop onto.
    _mode = SelectedListenable<_PagerMode>(
      Listenable.merge([interactions.drag.drag, interactions.resize.target]),
      () => (
        locked: interactions.drag.active || interactions.resize.active,
        extraPage: interactions.drag.active,
      ),
    );
  }

  @override
  void dispose() {
    _mode?.dispose();
    super.dispose();
  }

  /// Past an end the pages go on at the other: once they rest there.
  bool _rested(ScrollEndNotification end) {
    if (end.depth == 0 && LauncherProfile.current.layout.infiniteScroll) {
      // The position is still changing what it does.
      scheduleMicrotask(() {
        if (!mounted || !widget.controller.hasClients) return;
        final position = widget.controller.position;
        final place = wrappedPlace(
          position.pixels,
          position.maxScrollExtent,
          position.viewportDimension,
        );
        if (place != null) widget.controller.jumpTo(place);
      });
    }
    return false;
  }

  Widget _page(int page, List<HomeGridItem?> slots, HomeGridGeometry geometry) {
    final profile = LauncherProfile.current;
    if (!identical(slots, _pagesSlots) ||
        geometry != _pagesGeometry ||
        profile != _pagesProfile) {
      _pages.clear();
      _pagesSlots = slots;
      _pagesGeometry = geometry;
      _pagesProfile = profile;
    }
    return _pages[page] ??= _KeptAlivePage(
      child: HomeGridPage(slots: slots, page: page, geometry: geometry),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final phone = widget.phone;
        final geometry = phone != null
            ? HomeGridGeometry.phone(phone, constraints.maxWidth)
            : HomeGridGeometry.forViewport(
                Size(
                  constraints.maxWidth,
                  constraints.maxHeight - HomePager.dotsReservedHeight,
                ),
                inset: HomePager.inset,
              );
        HomeGridLayout.columns = geometry.columns;
        widget.onLayout(geometry);

        final slots = widget.slots;
        final rowVisualHeight = geometry.tileSize.height.clamp(
          0.0,
          HomePager._rowVisualHeight,
        );
        final visualHeight =
            (geometry.rows - 1) * geometry.stepY + rowVisualHeight;
        final dotsTop =
            visualHeight +
            (constraints.maxHeight -
                        visualHeight -
                        HomePager.dotsReservedHeight)
                    .clamp(0.0, double.infinity) /
                3;

        final Widget content;
        if (slots == null) {
          // Launcher3 shows an empty workspace while it loads, never a
          // "Loading" label.
          content = widget.hasError
              ? HomeEmptyState(label: context.l10n.commonError)
              : const SizedBox.shrink();
        } else {
          final pageCount = HomeGridLayout.pageCountForSlots(
            slots,
            geometry.pageSize,
          );
          final wraps =
              pageCount > 1 && LauncherProfile.current.layout.infiniteScroll;
          final pages = ValueListenableBuilder<_PagerMode>(
            valueListenable: _mode!,
            builder: (context, mode, _) => ScrollConfiguration(
              behavior: const ScrollBehavior().copyWith(
                overscroll: false,
                scrollbars: false,
              ),
              child: StretchingOverscrollIndicator(
                axisDirection: AxisDirection.right,
                child: PageView.builder(
                  controller: widget.controller,
                  pageSnapping: !wraps,
                  physics: mode.locked
                      ? const NeverScrollableScrollPhysics()
                      : wraps
                      ? const _WrappingPhysics()
                      : null,
                  // Keep the neighbors built, and every visited page alive: a
                  // swipe would otherwise build its incoming page's tiles, and
                  // re-decode their vector icons, on its first frame.
                  allowImplicitScrolling: true,
                  itemCount: pageCount + (mode.extraPage ? 1 : 0),
                  onPageChanged: widget.onPageChanged,
                  itemBuilder: (context, page) => _page(page, slots, geometry),
                ),
              ),
            ),
          );
          // The same around the pages either way: built anew, two page views
          // would share the controller for a frame.
          content = NotificationListener<ScrollEndNotification>(
            onNotification: _rested,
            child: Stack(
              fit: StackFit.expand,
              children: [
                pages,
                if (wraps)
                  for (final last in const [false, true])
                    _PageBeyond(
                      key: ValueKey(last),
                      controller: widget.controller,
                      before: last,
                      child: HomeGridPage(
                        slots: slots,
                        page: last ? pageCount - 1 : 0,
                        geometry: geometry,
                      ),
                    ),
              ],
            ),
          );
        }

        return Stack(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                key: widget.viewportKey,
                width: double.infinity,
                height: geometry.height,
                child: content,
              ),
            ),
            if (slots != null && phone != null)
              // Launcher3's page indicator: its own 24 dp band under the
              // workspace, the dots centred in it.
              Positioned(
                top: geometry.height + phone.indicatorGap,
                height: phone.indicatorHeight,
                left: 0,
                right: 0,
                child: Center(
                  // Launcher3 keeps the indicator up while an item is
                  // dragged, the page the drag adds counted.
                  child: ValueListenableBuilder<_PagerMode>(
                    valueListenable: _mode!,
                    builder: (context, mode, _) => _WorkspaceDots(
                      controller: widget.controller,
                      count:
                          HomeGridLayout.pageCountForSlots(
                            slots,
                            geometry.pageSize,
                          ) +
                          (mode.extraPage ? 1 : 0),
                      held: mode.extraPage,
                      dp: phone.dp,
                    ),
                  ),
                ),
              )
            else if (slots != null)
              Positioned(
                top: dotsTop,
                left: 0,
                right: 0,
                child: _HomePageDots(
                  count: HomeGridLayout.pageCountForSlots(
                    slots,
                    geometry.pageSize,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Lets the pages slide one page past either end.
class _WrappingPhysics extends ScrollPhysics {
  const _WrappingPhysics({super.parent});

  @override
  _WrappingPhysics applyTo(ScrollPhysics? ancestor) =>
      _WrappingPhysics(parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) =>
      wrappingExcess(
        position.pixels,
        value,
        position.maxScrollExtent,
        position.viewportDimension,
      );

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.viewportDimension <= 0) return null;
    final tolerance = toleranceFor(position);
    final target = wrappingTarget(
      pixels: position.pixels,
      velocity: velocity,
      end: position.maxScrollExtent,
      width: position.viewportDimension,
      flingAt: tolerance.velocity,
    );
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// The page from the other end, beside the last page or [before] the first,
/// while the pages slide past there. Kept built: a swipe would otherwise
/// build it on its first frame.
class _PageBeyond extends StatelessWidget {
  const _PageBeyond({
    super.key,
    required this.controller,
    required this.before,
    required this.child,
  });

  final PageController controller;
  final bool before;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          final position = controller.hasClients ? controller.position : null;
          final width = position != null && position.haveDimensions
              ? position.viewportDimension
              : 0.0;
          final past = position == null || width == 0
              ? 0.0
              : pagesPastEnd(position.pixels, position.maxScrollExtent, width);
          final shown = before ? past < 0 : past > 0;
          return Offstage(
            offstage: !shown,
            child: Transform.translate(
              offset: Offset((before ? -1 - past : 1 - past) * width, 0),
              child: child,
            ),
          );
        },
        child: RepaintBoundary(child: child),
      ),
    ),
  );
}

class _HomePageDots extends ConsumerWidget {
  const _HomePageDots({required this.count});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(
      homeGridControllerProvider.select(
        (value) => value.asData?.value.page ?? 0,
      ),
    );
    return PageDots(count: count, active: page.clamp(0, count - 1));
  }
}

class _KeptAlivePage extends StatefulWidget {
  const _KeptAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeptAlivePage> createState() => _KeptAlivePageState();
}

class _KeptAlivePageState extends State<_KeptAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Launcher3's workspace PageIndicatorDots (visual refresh): 6 dp dots 4 dp
/// apart, the current page a 12 dp pill at full opacity, the rest at half.
/// Home in its normal state auto-hides them (setShouldAutoHide): they fade
/// in over 83 ms while the pages scroll and out over 167 ms once scrolling
/// has stopped for 300 ms (ViewConfiguration.getScrollDefaultDelay).
class _WorkspaceDots extends StatefulWidget {
  const _WorkspaceDots({
    required this.controller,
    required this.count,
    required this.dp,
    this.held = false,
  });

  final PageController controller;
  final int count;
  final double dp;

  /// Shown throughout, not only while the pages move.
  final bool held;

  @override
  State<_WorkspaceDots> createState() => _WorkspaceDotsState();
}

class _WorkspaceDotsState extends State<_WorkspaceDots> {
  bool _shown = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_scrolled);
  }

  @override
  void didUpdateWidget(covariant _WorkspaceDots oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_scrolled);
      widget.controller.addListener(_scrolled);
    }
  }

  @override
  void dispose() {
    _hide?.cancel();
    widget.controller.removeListener(_scrolled);
    super.dispose();
  }

  void _scrolled() {
    if (!_shown) setState(() => _shown = true);
    _hide?.cancel();
    _hide = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _shown = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count < 2) return const SizedBox.shrink();
    final dp = widget.dp;
    final diameter = 6 * dp;
    final shown = _shown || widget.held;
    return AnimatedOpacity(
      opacity: shown ? 1 : 0,
      duration: Duration(milliseconds: shown ? 83 : 167),
      child: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final pages = widget.controller.hasClients
              ? widget.controller.position
              : null;
          final ready = pages != null && pages.haveDimensions;
          final position = ready ? widget.controller.page ?? 0 : 0.0;
          // Past an end the pill goes over to the other one.
          final past = ready
              ? pagesPastEnd(
                  pages.pixels,
                  pages.maxScrollExtent,
                  pages.viewportDimension,
                ).clamp(-1.0, 1.0)
              : 0.0;
          final beyond = past > 0 ? 0 : widget.count - 1;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < widget.count; index++) ...[
                if (index > 0) SizedBox(width: 4 * dp),
                Builder(
                  builder: (context) {
                    final near = (1 - (position - index).abs()).clamp(0.0, 1.0);
                    final active =
                        near * (1 - past.abs()) +
                        (index == beyond ? past.abs() : 0);
                    return Container(
                      width: diameter * (1 + active),
                      height: diameter,
                      decoration: BoxDecoration(
                        color: LauncherProfile.current.textColor.withValues(
                          alpha: 0.5 + 0.5 * active,
                        ),
                        borderRadius: BorderRadius.circular(diameter / 2),
                      ),
                    );
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
