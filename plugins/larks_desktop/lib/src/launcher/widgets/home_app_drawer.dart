import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/effects.dart';
import 'package:larks_flutter_sdk/rendering.dart' show MotionSnapshot;
import 'package:larks_flutter_sdk/state.dart';

import '../../core/motion/android_motion.dart';
import '../../core/state/reference_shell_metrics.dart';
import '../home_grid_geometry.dart';
import '../../phone/theme/phone_scheme.dart' show phoneSchemeOf;
import '../launcher_layout_rules.dart';
import '../launcher_profile.dart';
import '../launcher_tones.dart';
import '../widget_picker_model.dart' show foldForSearch;
import 'home_app_tile.dart';
import 'home_item_icon.dart';
import 'home_notification_dots.dart';
import 'sheet_pull.dart';

/// Every installed app, by name, over home: the ones taken off home too.
/// A swipe up on home pulls it up. Pulling down on its search field, or on
/// the list scrolled to its top, brings it down with the finger.
class HomeAppDrawer extends ConsumerStatefulWidget {
  const HomeAppDrawer({
    super.key,
    required this.progress,
    required this.onPull,
    required this.onRelease,
    required this.onLaunch,
    required this.onHold,
    required this.takeSearch,
  });

  /// 0 put away, 1 open.
  final Animation<double> progress;

  /// The finger pulled it down by this many pixels (up when negative).
  final ValueChanged<double> onPull;

  /// The finger let go at this speed, in pixels a second downwards.
  final ValueChanged<double> onRelease;

  /// An app tapped or held, with its icon in global coordinates.
  final void Function(HomeGridItem app, Rect iconRect) onLaunch;
  final void Function(HomeGridItem app, Rect iconRect, Offset pointer) onHold;

  /// Whether this opening goes straight to the search; asked once.
  final bool Function() takeSearch;

  @override
  ConsumerState<HomeAppDrawer> createState() => _HomeAppDrawerState();
}

class _HomeAppDrawerState extends ConsumerState<HomeAppDrawer> with SheetPull {
  /// Lawnchair's all apps sheet, sampled on the emulator: rgb(36, 41, 54)
  /// ([LauncherTones.drawerSheet]) at [drawerSheetAlpha] over home, from
  /// under the status bar, with 28 dp corners. Its labels and divider are
  /// [LauncherTones.drawerSecondary].
  static const double _corner = 41;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();
  final _metricsTick = ValueNotifier<int>(0);
  String _query = '';
  bool _active = false;

  /// It has been all the way up since it was last put away.
  bool _up = false;

  @override
  void pull(double dy) => widget.onPull(dy);
  @override
  void letGo(double velocity) => widget.onRelease(velocity);

  @override
  void initState() {
    super.initState();
    _active = widget.progress.value > 0;
    _search.addListener(() {
      final query = _search.text.trim();
      if (query != _query) setState(() => _query = query);
    });
    widget.progress.addListener(_progressValueChanged);
  }

  @override
  void didUpdateWidget(covariant HomeAppDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress != widget.progress) {
      oldWidget.progress.removeListener(_progressValueChanged);
      widget.progress.addListener(_progressValueChanged);
      _progressValueChanged();
    }
  }

  @override
  void dispose() {
    widget.progress.removeListener(_progressValueChanged);
    _metricsTick.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Goes by the place, not the animation's status: a spring says it
  /// completed at either end.
  void _progressValueChanged() {
    final value = widget.progress.value;
    final next = value > 0;
    if (next != _active) {
      setState(() => _active = next);
      if (!next) {
        _up = false;
        _putAway();
      }
    }
    if (!_up && value >= 0.99) {
      _up = true;
      _opened();
    } else if (value < 0.9 && _searchFocus.hasFocus) {
      _searchFocus.unfocus();
    }
  }

  /// All the way up, once each time it opens.
  void _opened() {
    final drawer = LauncherProfile.current.drawer;
    final search = widget.takeSearch();
    if (drawer.searchBar && (search || drawer.showKeyboard)) {
      _searchFocus.requestFocus();
    }
  }

  /// Put away, it opens fresh next time: without a search, and at the top
  /// unless it remembers its place.
  void _putAway() {
    _searchFocus.unfocus();
    // A search leaves the list at its own results' place.
    final searched = _query.isNotEmpty;
    _search.clear();
    if (_scroll.hasClients &&
        (searched || !LauncherProfile.current.drawer.rememberPosition)) {
      _scroll.jumpTo(0);
    }
  }

  void _searchWeb(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final url =
        'https://www.google.com/search?q=${Uri.encodeQueryComponent(trimmed)}';
    ref.read(larksBridgeProvider).launchApplication(<String>['xdg-open', url]);
  }

  @override
  Widget build(BuildContext context) {
    final drawer = LauncherProfile.current.drawer;
    final catalog = [
      for (final item in ref.watch(
        homeGridControllerProvider.select(
          (value) => value.asData?.value.catalog ?? const <HomeGridItem>[],
        ),
      ))
        if (!drawer.hiddenApps.contains(item.app?.id)) item,
    ];
    // Lawnchair's side factor counts in steps of 100 px.
    final side = 50 * drawer.sideFactor;
    // The drawer's icons have a size of their own; narrow columns hold them
    // smaller rather than overlapping.
    final icon = math.min(
      87.5 * drawer.iconSizeFactor,
      (MediaQuery.sizeOf(context).width - 2 * side - 10) / drawer.columns - 6,
    );
    final rows = DrawerRows(
      heightFactor: drawer.rowHeightFactor,
      icon: icon,
      labelFactor: drawer.showLabels ? drawer.labelSizeFactor : 0,
      twoLines: drawer.showLabels && drawer.twoLines,
    );
    final named = [
      for (final app in catalog)
        (app: app, key: foldForSearch(HomeAppTile.nameOf(context, app))),
    ]..sort((a, b) => a.key.compareTo(b.key));
    final foldedQuery = foldForSearch(_query);
    final List<({HomeGridItem app, String key})> shown;
    if (foldedQuery.isEmpty) {
      shown = named;
    } else {
      final scored = <({({HomeGridItem app, String key}) entry, int score})>[];
      for (final entry in named) {
        final score = _fuzzyScore(entry.key, foldedQuery);
        if (score != null) scored.add((entry: entry, score: score));
      }
      scored.sort((a, b) {
        final byScore = a.score.compareTo(b.score);
        return byScore != 0 ? byScore : a.entry.key.compareTo(b.entry.key);
      });
      shown = [for (final item in scored) item.entry];
    }
    final apps = [for (final entry in shown) entry.app];
    // Lawnchair's prediction row: the apps used last.
    final recents = ref.watch(applicationRecentsProvider);
    final suggested = foldedQuery.isNotEmpty || !drawer.suggestions
        ? const <HomeGridItem>[]
        : [
            for (final id in recents)
              ?catalog
                  .where(
                    (app) =>
                        app.app != null &&
                        desktopApplicationRecentId(app.app!.id) == id,
                  )
                  .firstOrNull,
          ].take(drawer.columns).toList(growable: false);
    final statusInset = ReferenceShellMetrics.appStatusInset(
      MediaQuery.sizeOf(context),
    );
    final tones = LauncherTones.of(context);

    final sheet = Padding(
      // Measured in Lawnchair 16 on the emulator (1 emulator px is half a
      // logical px here): the sheet from under the status bar; its handle
      // 32 x 4 dp, 16 dp down; the search pill 52 dp tall, 24.6 dp in from
      // each side, 40 dp down; the list from 50 dp down; rows of 120 dp,
      // 5 logical px in from the sides.
      padding: EdgeInsets.only(top: statusInset),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(_corner),
        ),
        child: ColoredBox(
          color: tones.drawerSheet.withValues(
            alpha: drawerSheetAlpha(drawer.opacity),
          ),
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragUpdate: (details) =>
                    widget.onPull(details.primaryDelta ?? 0),
                onVerticalDragEnd: (details) =>
                    widget.onRelease(details.primaryVelocity ?? 0),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(36, 23.5, 36, 11.5),
                  child: Column(
                    children: [
                      Container(
                        width: 47,
                        height: 6,
                        decoration: BoxDecoration(
                          color: tones.drawerHandle,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      if (drawer.searchBar) const SizedBox(height: 29),
                      if (drawer.searchBar)
                        _SearchField(
                          background: drawer.searchBackground,
                          controller: _search,
                          focus: _searchFocus,
                          hasQuery: _query.isNotEmpty,
                          onClear: _search.clear,
                          onSubmitted: (_) {
                            if (_query.isEmpty) return;
                            if (apps.isNotEmpty) {
                              final box = context.findRenderObject();
                              final rect = box is RenderBox && box.hasSize
                                  ? Rect.fromCenter(
                                      center: box.localToGlobal(
                                        box.size.center(Offset.zero),
                                      ),
                                      width: icon,
                                      height: icon,
                                    )
                                  : Rect.zero;
                              widget.onLaunch(apps.first, rect);
                            } else {
                              _searchWeb(_query);
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: Listener(
                          onPointerDown: pullDown,
                          onPointerMove: pullMove,
                          onPointerUp: pullUp,
                          onPointerCancel: pullUp,
                          // Notify only the fast scroller when metrics change,
                          // avoiding full-drawer rebuilds during scroll.
                          child: NotificationListener<ScrollMetricsNotification>(
                            onNotification: (_) {
                              _metricsTick.value += 1;
                              return false;
                            },
                            child: NotificationListener<ScrollNotification>(
                              onNotification: pullScrolled,
                              child: ScrollConfiguration(
                                behavior: const ScrollBehavior().copyWith(
                                  overscroll: false,
                                  scrollbars: false,
                                ),
                                child: NotificationListener<OverscrollIndicatorNotification>(
                                  onNotification: (notification) {
                                    // Dragging down at top pulls the drawer
                                    // closed instead of stretching; flinging
                                    // up to top still stretches cleanly.
                                    if (notification.leading && touched) {
                                      notification.disallowIndicator();
                                    }
                                    return false;
                                  },
                                  // OpenGL ES flips shader texture Y, so
                                  // AxisDirection.up maps top/bottom stretch
                                  // to the matching visual edges.
                                  child: StretchingOverscrollIndicator(
                                    axisDirection: AxisDirection.up,
                                    child: CustomScrollView(
                                      controller: _scroll,
                                      physics: PullLockPhysics(
                                        locked: () => pulling,
                                        parent:
                                            const AlwaysScrollableScrollPhysics(
                                              parent: ClampingScrollPhysics(),
                                            ),
                                      ),
                                      slivers: [
                                        SliverToBoxAdapter(
                                          // DeviceProfile adds the icon's size
                                          // times what is over 1.
                                          child: SizedBox(
                                            height:
                                                HomeTileMetrics.iconBox *
                                                (drawer.topFactor - 1),
                                          ),
                                        ),
                                        if (suggested.isNotEmpty) ...[
                                          SliverPadding(
                                            padding: EdgeInsets.fromLTRB(
                                              side + 5,
                                              6,
                                              side + 5,
                                              0,
                                            ),
                                            sliver: SliverGrid(
                                              gridDelegate:
                                                  SliverGridDelegateWithFixedCrossAxisCount(
                                                    crossAxisCount:
                                                        drawer.columns,
                                                    mainAxisExtent:
                                                        rows.suggestedHeight,
                                                  ),
                                              delegate: SliverChildBuilderDelegate(
                                                (context, index) => _DrawerTile(
                                                  key: ValueKey(
                                                    'suggested ${suggested[index].id}',
                                                  ),
                                                  app: suggested[index],
                                                  icon: icon,
                                                  iconTop:
                                                      rows.suggestedIconTop,
                                                  onLaunch: widget.onLaunch,
                                                  onHold: widget.onHold,
                                                ),
                                                childCount: suggested.length,
                                              ),
                                            ),
                                          ),
                                          SliverToBoxAdapter(
                                            child: SizedBox(
                                              height: 63,
                                              child: Center(
                                                child: Text(
                                                  'All apps',
                                                  style: TextStyle(
                                                    color:
                                                        tones.drawerSecondary,
                                                    fontSize: 20.5,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                        if (apps.isNotEmpty)
                                          SliverPadding(
                                            padding: EdgeInsets.fromLTRB(
                                              side,
                                              0,
                                              side,
                                              _query.isNotEmpty ? 16 : 72,
                                            ),
                                            sliver: SliverGrid(
                                              gridDelegate:
                                                  SliverGridDelegateWithFixedCrossAxisCount(
                                                    crossAxisCount:
                                                        drawer.columns,
                                                    mainAxisExtent: rows.height,
                                                  ),
                                              delegate:
                                                  SliverChildBuilderDelegate(
                                                    (context, index) =>
                                                        _DrawerTile(
                                                          key: ValueKey(
                                                            apps[index].id,
                                                          ),
                                                          app: apps[index],
                                                          icon: icon,
                                                          iconTop: rows.iconTop,
                                                          onLaunch:
                                                              widget.onLaunch,
                                                          onHold: widget.onHold,
                                                        ),
                                                    childCount: apps.length,
                                                  ),
                                            ),
                                          ),
                                        if (_query.isNotEmpty)
                                          SliverPadding(
                                            padding: const EdgeInsets.fromLTRB(
                                              24,
                                              8,
                                              24,
                                              72,
                                            ),
                                            sliver: SliverToBoxAdapter(
                                              child: _SearchWebRow(
                                                query: _query,
                                                onTap: () => _searchWeb(_query),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Launcher3's RecyclerViewFastScroller: thumb (6 dp idle ->
                    // 8 dp dragged), full-height track while dragging, and
                    // tear-drop letter bubble.
                    if (drawer.scrollbar)
                      _FastScroller(
                        controller: _scroll,
                        metricsTick: _metricsTick,
                        color: tones.accent,
                        trackColor: tones.drawerSecondary.withValues(
                          alpha: 0.18,
                        ),
                        names: [for (final entry in shown) entry.key],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Offstage(
      offstage: !_active,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Progressive blur behind the rising sheet (matching Android's
          // qs-slow.mp4 00:37-00:39: blur radius ramps with pull rather than
          // fading a full blur over sharp icons). Kept outside the sliding
          // sheet so scrolling the app list never invalidates the blur.
          if (_active)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: widget.progress,
                  builder: (context, _) => ShellBackdropBlur(
                    edgeless: true,
                    separateChild: true,
                    strength: (widget.progress.value * 1.5).clamp(0.0, 1.0),
                    borderRadius: BorderRadius.zero,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          AnimatedBuilder(
            key: const ValueKey('drawer_sheet_motion'),
            animation: widget.progress,
            child: MotionSnapshot(
              motion: widget.progress,
              moving: () =>
                  widget.progress.value > 0 && widget.progress.value < 1,
              child: sheet,
            ),
            builder: (context, child) {
              final progress = widget.progress.value;
              return IgnorePointer(
                ignoring: progress < 0.5,
                child: FractionalTranslation(
                  translation: Offset(0, 1 - progress),
                  child: child,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Scores [target] against [query] (both already folded): lower is better,
/// null means no match. Prefers prefix (0), word-boundary match (1),
/// substring (2), then ordered-character fuzzy subsequence (3 + gap penalty).
int? _fuzzyScore(String target, String query) {
  if (query.isEmpty) return 0;
  if (target.startsWith(query)) return 0;
  final idx = target.indexOf(query);
  if (idx > 0) {
    final prev = target.codeUnitAt(idx - 1);
    final isBoundary = prev == 32 || prev == 45 || prev == 95;
    return isBoundary ? 1 : 2;
  }
  var qi = 0;
  var gaps = 0;
  var lastMatch = -1;
  for (var ti = 0; ti < target.length && qi < query.length; ti++) {
    if (target.codeUnitAt(ti) == query.codeUnitAt(qi)) {
      if (lastMatch >= 0 && ti > lastMatch + 1) gaps += ti - lastMatch - 1;
      lastMatch = ti;
      qi += 1;
    }
  }
  return qi == query.length ? 3 + gaps : null;
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.background,
    required this.controller,
    required this.focus,
    required this.hasQuery,
    required this.onClear,
    required this.onSubmitted,
  });

  /// Whether the pill shows behind it.
  final bool background;
  final TextEditingController controller;
  final FocusNode focus;
  final bool hasQuery;
  final VoidCallback onClear;
  final ValueChanged<String> onSubmitted;

  /// Lawnchair's search pill: [LauncherTones.searchPill] (#2F3035), search
  /// icon 24 dp, "Search apps" hint, clear button when typing.
  @override
  Widget build(BuildContext context) {
    final tones = LauncherTones.of(context);
    return SizedBox(
      height: 76,
      child: TextField(
        controller: controller,
        focusNode: focus,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.search,
        onSubmitted: onSubmitted,
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(color: tones.searchText, fontSize: 23.4),
        cursorColor: tones.accent,
        expands: true,
        maxLines: null,
        decoration: InputDecoration(
          isDense: true,
          filled: background,
          fillColor: tones.searchPill,
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 23.5, right: 18),
            child: Icon(
              Icons.search_rounded,
              color: tones.searchIcon,
              size: 35,
            ),
          ),
          prefixIconConstraints: const BoxConstraints(minHeight: 76),
          suffixIcon: hasQuery
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClear,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 20),
                    child: Icon(
                      Icons.close_rounded,
                      color: tones.searchIcon,
                      size: 32,
                    ),
                  ),
                )
              : null,
          suffixIconConstraints: const BoxConstraints(minHeight: 76),
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(38),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _SearchWebRow extends StatelessWidget {
  const _SearchWebRow({required this.query, required this.onTap});

  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tones = LauncherTones.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          color: tones.searchPill,
          borderRadius: BorderRadius.circular(38),
        ),
        child: Row(
          children: [
            Icon(Icons.public_rounded, color: tones.accent, size: 32),
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                'Search the web for "$query"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: tones.searchText, fontSize: 21),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    super.key,
    required this.app,
    required this.icon,
    required this.iconTop,
    required this.onLaunch,
    required this.onHold,
  });

  final HomeGridItem app;

  /// The icon's side.
  final double icon;

  /// From the cell's top to its icon's.
  final double iconTop;
  final void Function(HomeGridItem app, Rect iconRect) onLaunch;
  final void Function(HomeGridItem app, Rect iconRect, Offset pointer) onHold;

  Rect? _iconRect(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final tile = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    return Rect.fromLTWH(
      tile.center.dx - icon / 2,
      tile.top + iconTop,
      icon,
      icon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final drawer = LauncherProfile.current.drawer;
    final name = HomeAppTile.nameOf(context, app);
    final broken = drawer.twoLines ? twoLineLabel(name) : null;
    return Semantics(
      button: true,
      label: HomeAppTile.nameOf(context, app),
      excludeSemantics: true,
      child: HoldDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_iconRect(context) case final rect?) onLaunch(app, rect);
        },
        onLongPressStart: (details) {
          if (_iconRect(context) case final rect?) {
            onHold(app, rect, details.globalPosition);
          }
        },
        child: Column(
          children: [
            SizedBox(height: iconTop),
            SizedBox.square(
              dimension: icon,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(child: HomeItemIcon(item: app)),
                  ),
                  HomeNotificationDot(item: app, stack: icon, icon: icon),
                ],
              ),
            ),
            if (drawer.showLabels) const SizedBox(height: DrawerRows.labelGap),
            if (drawer.showLabels)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  broken ?? name,
                  maxLines: broken == null ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: HomeAppTile.labelStyle.copyWith(
                    color: LauncherTones.of(context).drawerSecondary,
                    fontSize: 19 * drawer.labelSizeFactor,
                    shadows: const [],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Launcher3's fast scroller (RecyclerViewFastScroller, all_apps_fast_scroller
/// layout). The thumb is 7 x 52 dp at the right edge, 8 dp under the list's
/// top at its start. The touch strip is fastscroll_width (58 dp) wide and
/// reaches 24 dp past the thumb (fastscroll_thumb_touch_inset). Dragging it
/// moves the list to the same fraction and shows the first letter of the
/// apps there in a tear-drop bubble (FastScrollThumbDrawable: 62 dp tall,
/// at least 75 dp wide, text 32 dp, 13 dp end padding, 19 dp from the end,
/// in the thumb colour; fades in over 200 ms and out over 150 ms).
class _FastScroller extends StatefulWidget {
  const _FastScroller({
    required this.controller,
    required this.metricsTick,
    required this.color,
    required this.trackColor,
    required this.names,
  });

  final ScrollController controller;
  final Listenable metricsTick;
  final Color color;
  final Color trackColor;
  final List<String> names;

  @override
  State<_FastScroller> createState() => _FastScrollerState();
}

class _FastScrollerState extends State<_FastScroller> {
  /// Logical pixels per dp in the drawer (468 dpi panel).
  static const double _dp = 1.4625;

  /// Launcher3 `RecyclerViewFastScroller`: 6 dp idle, 8 dp while dragged.
  static const double _idleWidth = 6 * _dp;
  static const double _dragWidth = 8 * _dp;
  static const double _thumbHeight = 76;
  static const double _trackTop = 11.5;
  static const double _trackBottom = 11.5;

  /// Where the finger grabbed the thumb, from the thumb's top.
  double? _grab;
  String _letter = '';

  double _travel(double height) =>
      height - _trackTop - _trackBottom - _thumbHeight;

  String _letterAtFraction(double fraction) {
    final names = widget.names;
    if (names.isEmpty) return '';
    final index = (fraction * (names.length - 1)).round().clamp(
      0,
      names.length - 1,
    );
    final name = names[index];
    return name.isEmpty ? '' : name.characters.first.toUpperCase();
  }

  void _drag(double y, double height) {
    if (!widget.controller.hasClients) return;
    final position = widget.controller.position;
    if (!position.hasContentDimensions || position.maxScrollExtent <= 0) {
      return;
    }
    final travel = _travel(height);
    if (travel <= 0) return;
    final fraction = ((y - _grab! - _trackTop) / travel).clamp(0.0, 1.0);
    widget.controller.jumpTo(fraction * position.maxScrollExtent);
    final letter = _letterAtFraction(fraction);
    if (letter != _letter) {
      // AllAppsFastScrollHelper: CLOCK_TICK (EFFECT_TEXTURE_TICK) as the
      // section changes under the thumb.
      if (_letter.isNotEmpty && letter.isNotEmpty) Haptic.textureTick.play();
      setState(() => _letter = letter);
    }
  }

  void _engage(
    double globalY,
    double thumbTop,
    double height, {
    required bool onThumb,
  }) {
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    final localY = box.globalToLocal(Offset(0, globalY)).dy;
    setState(() {
      _grab = onThumb
          ? (localY - thumbTop).clamp(0.0, _thumbHeight)
          : _thumbHeight / 2;
    });
    _drag(localY, height);
  }

  void _end() {
    if (_grab != null) setState(() => _grab = null);
  }

  @override
  Widget build(BuildContext context) {
    // textColorPrimaryInverse: dark text on the dark theme's light thumb.
    final inverse = phoneSchemeOf(context).surface;
    final dragging = _grab != null;
    final width = dragging ? _dragWidth : _idleWidth;
    return AnimatedBuilder(
      animation: Listenable.merge([widget.controller, widget.metricsTick]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final position = widget.controller.hasClients
              ? widget.controller.position
              : null;
          if (position == null ||
              !position.hasContentDimensions ||
              position.maxScrollExtent <= 0) {
            return const SizedBox.shrink();
          }
          final height = constraints.maxHeight;
          final fraction = (position.pixels / position.maxScrollExtent).clamp(
            0.0,
            1.0,
          );
          final thumbTop = _trackTop + _travel(height) * fraction;
          const touchInset = 24 * _dp;
          const popupHeight = 62 * _dp;
          return Stack(
            children: [
              // Full-height scrollbar track rail behind the thumb (Launcher3
              // RecyclerViewFastScroller mTrackPaint, always visible in
              // Lawnchair 16's 02-drawer.png / 03-drawer-scrolled.png).
              Positioned(
                right: 0,
                top: _trackTop,
                bottom: _trackBottom,
                width: _idleWidth,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.trackColor,
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(_idleWidth / 2),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: thumbTop,
                height: _thumbHeight,
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: androidDuration(150),
                    curve: AndroidInterpolators.standard,
                    width: width,
                    decoration: BoxDecoration(
                      color: widget.color,
                      borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(width / 2),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 19 * _dp,
                top: (thumbTop + _thumbHeight / 2 - popupHeight).clamp(
                  0.0,
                  math.max(0.0, height - popupHeight),
                ),
                height: popupHeight,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: dragging && _letter.isNotEmpty ? 1 : 0,
                    duration: androidDuration(dragging ? 200 : 150),
                    child: CustomPaint(
                      painter: _TearDropPainter(widget.color),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 75 * _dp),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 13 * _dp),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              _letter,
                              style: TextStyle(
                                color: inverse,
                                fontSize: 32 * _dp,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Narrow full-height edge track so tapping/dragging anywhere on
              // the right edge jumps and scrubs immediately.
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 22 * _dp,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onVerticalDragDown: (details) => _engage(
                    details.globalPosition.dy,
                    thumbTop,
                    height,
                    onThumb: false,
                  ),
                  onVerticalDragUpdate: (details) {
                    if (_grab == null) return;
                    final box = context.findRenderObject()! as RenderBox;
                    _drag(box.globalToLocal(details.globalPosition).dy, height);
                  },
                  onVerticalDragEnd: (_) => _end(),
                  onVerticalDragCancel: _end,
                ),
              ),
              // Wider touch strip around the thumb itself.
              Positioned(
                right: 0,
                top: thumbTop - touchInset,
                width: 48 * _dp,
                height: _thumbHeight + 2 * touchInset,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onVerticalDragDown: (details) => _engage(
                    details.globalPosition.dy,
                    thumbTop,
                    height,
                    onThumb: true,
                  ),
                  onVerticalDragUpdate: (details) {
                    if (_grab == null) return;
                    final box = context.findRenderObject()! as RenderBox;
                    _drag(box.globalToLocal(details.globalPosition).dy, height);
                  },
                  onVerticalDragEnd: (_) => _end(),
                  onVerticalDragCancel: _end,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// FastScrollThumbDrawable: a circle as tall as the bubble with its
/// bottom-right corner at a fifth of the radius, turned 45 degrees so the
/// point faces the thumb.
class _TearDropPainter extends CustomPainter {
  const _TearDropPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    final left = size.width - 2 * r;
    final rect = RRect.fromLTRBAndCorners(
      left,
      0,
      left + 2 * r,
      2 * r,
      topLeft: Radius.circular(r),
      topRight: Radius.circular(r),
      bottomRight: Radius.circular(r / 5),
      bottomLeft: Radius.circular(r),
    );
    canvas
      ..save()
      ..translate(left + r, r)
      ..rotate(-math.pi / 4)
      ..translate(-(left + r), -r)
      ..drawRRect(rect, Paint()..color = color)
      ..restore();
    if (left > 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(0, 0, left + r, 2 * r, Radius.circular(r)),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_TearDropPainter old) => old.color != color;
}
