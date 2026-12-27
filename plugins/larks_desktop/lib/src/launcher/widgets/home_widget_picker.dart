import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/rendering.dart' show MotionSnapshot;

import '../../core/motion/android_motion.dart';
import '../../core/state/reference_shell_metrics.dart';
import '../android_widget_link.dart';
import '../android_widgets.dart';
import '../launcher_profile.dart';
import '../launcher_tones.dart';
import '../widget_picker_model.dart';
import 'launcher_icon.dart';
import 'sheet_pull.dart';

/// Every widget Android's apps offer, after Launcher3's WidgetsFullSheet: a
/// row for each app, which opens to previews of its widgets. A tap on one
/// offers to add it; held, it is dragged onto home.
class HomeWidgetPicker extends StatefulWidget {
  const HomeWidgetPicker({
    super.key,
    required this.progress,
    required this.apps,
    required this.cells,
    required this.onPull,
    required this.onRelease,
    required this.onClose,
    required this.onAdd,
    required this.onDrag,
  });

  /// 0 put away, 1 open.
  final Animation<double> progress;

  /// Null until Android has first answered.
  final ValueListenable<List<PickerApp>?> apps;
  final WidgetCells? Function() cells;

  /// As the app drawer's.
  final ValueChanged<double> onPull;
  final ValueChanged<double> onRelease;
  final VoidCallback onClose;

  final ValueChanged<PickerWidget> onAdd;

  /// Held at a point of its preview's rectangle, both in global coordinates.
  final void Function(PickerWidget widget, Rect preview, Offset at) onDrag;

  @override
  State<HomeWidgetPicker> createState() => _HomeWidgetPickerState();
}

class _HomeWidgetPickerState extends State<HomeWidgetPicker> {
  bool _active = false;

  @override
  void initState() {
    super.initState();
    widget.progress.addListener(_moved);
  }

  @override
  void didUpdateWidget(covariant HomeWidgetPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress == widget.progress) return;
    oldWidget.progress.removeListener(_moved);
    widget.progress.addListener(_moved);
  }

  @override
  void dispose() {
    widget.progress.removeListener(_moved);
    super.dispose();
  }

  void _moved() {
    final active = widget.progress.value > 0;
    if (active != _active) setState(() => _active = active);
  }

  @override
  Widget build(BuildContext context) {
    final cells = _active ? widget.cells() : null;
    // Put away, nothing of it stays: it opens fresh next time.
    if (cells == null) return const SizedBox.shrink();
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          // Swipes on the scrim are not home's.
          onVerticalDragUpdate: (_) {},
          child: FadeTransition(
            opacity: widget.progress,
            // WidgetsPickerScrim.
            child: const ColoredBox(color: Color(0x52000000)),
          ),
        ),
        SlideTransition(
          position: widget.progress.drive(
            Tween(begin: const Offset(0, 1), end: Offset.zero),
          ),
          child: MotionSnapshot(
            motion: widget.progress,
            moving: () =>
                widget.progress.value > 0 && widget.progress.value < 1,
            child: _Sheet(picker: widget, cells: cells),
          ),
        ),
      ],
    );
  }
}

class _Sheet extends StatefulWidget {
  const _Sheet({required this.picker, required this.cells});

  final HomeWidgetPicker picker;
  final WidgetCells cells;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> with SheetPull {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _focus = FocusNode();

  /// An app folding up above the one just opened: the list scrolls along, so
  /// that the row tapped stays under the finger.
  String? _foldingAbove;

  /// The app showing its widgets, and the widget showing its Add button.
  String? _open;
  String? _chosen;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      final query = _search.text.trim();
      if (query == _query) return;
      setState(() {
        _query = query;
        _open = _chosen = null;
      });
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void pull(double dy) => widget.picker.onPull(dy);
  @override
  void letGo(double velocity) => widget.picker.onRelease(velocity);

  /// WidgetsFullSheet.onControllerInterceptTouchEvent: a finger that came
  /// down on a scrolled list only scrolls it, up to the top and no further.
  bool _fromTop = true;

  @override
  void pullDown(PointerDownEvent event) {
    _fromTop = _scroll.offset <= 0;
    super.pullDown(event);
  }

  @override
  bool pullScrolled(ScrollNotification notification) =>
      _fromTop && super.pullScrolled(notification);

  void _folded(double by) {
    final position = _scroll.position;
    position.correctBy(-math.min(by, position.pixels));
  }

  /// One app at a time.
  void _toggle(List<PickerApp> shown, PickerApp app) {
    _focus.unfocus();
    final opening = _open != app.package;
    int at(String? package) =>
        shown.indexWhere((app) => app.package == package);
    final above = opening && _open != null && at(_open) < at(app.package);
    setState(() {
      _foldingAbove = above ? _open : null;
      _open = opening ? app.package : null;
      _chosen = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dp = PhoneHomeMetrics(size).dp;
    final tones = LauncherTones.of(context);
    final l10n = context.l10n;
    return Padding(
      // BottomSheetProfile: the status bar and the 8 dp edge margin.
      padding: EdgeInsets.only(
        top: ReferenceShellMetrics.appStatusInset(size) + 8 * dp,
      ),
      child: Material(
        color: tones.pickerSheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28 * dp)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (details) =>
                  pull(details.primaryDelta ?? 0),
              onVerticalDragEnd: (details) =>
                  letGo(details.primaryVelocity ?? 0),
              onVerticalDragCancel: () {},
              child: SizedBox(
                height: 36 * dp,
                width: double.infinity,
                child: Align(
                  alignment: Alignment(0, -1 + 2 * 16 / 32),
                  child: Container(
                    width: 32 * dp,
                    height: 4 * dp,
                    decoration: BoxDecoration(
                      color: tones.drawerSecondary,
                      borderRadius: BorderRadius.circular(2 * dp),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Listener(
                onPointerDown: pullDown,
                onPointerMove: pullMove,
                onPointerUp: pullUp,
                onPointerCancel: pullUp,
                child: NotificationListener<ScrollNotification>(
                  onNotification: pullScrolled,
                  child: ScrollConfiguration(
                    behavior: const ScrollBehavior().copyWith(
                      overscroll: false,
                      scrollbars: false,
                    ),
                    child: CustomScrollView(
                      controller: _scroll,
                      physics: PullLockPhysics(
                        locked: () => pulling,
                        parent: const AlwaysScrollableScrollPhysics(
                          parent: ClampingScrollPhysics(),
                        ),
                      ),
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.only(top: 8 * dp),
                            child: Text(
                              l10n.homeOptionWidgets,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: tones.searchText,
                                fontSize: 24 * dp,
                              ),
                            ),
                          ),
                        ),
                        PinnedHeaderSliver(
                          child: ColoredBox(
                            color: tones.pickerSheet,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                11 * dp,
                                24 * dp,
                                11 * dp,
                                8 * dp,
                              ),
                              child: _PickerSearch(
                                controller: _search,
                                focus: _focus,
                                dp: dp,
                              ),
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: ValueListenableBuilder(
                            valueListenable: widget.picker.apps,
                            builder: (context, apps, _) => apps == null
                                ? const SizedBox.shrink()
                                : _list(context, apps, size, dp, tones),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<PickerApp> apps,
    Size size,
    double dp,
    LauncherTones tones,
  ) {
    final shown = searchPicker(apps, _query);
    if (shown.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(24 * dp, 48 * dp, 24 * dp, 0),
        child: Text(
          apps.isEmpty
              ? context.l10n.homeWidgetsNone
              : context.l10n.homeWidgetsNoMatch,
          textAlign: TextAlign.center,
          style: TextStyle(color: tones.drawerSecondary, fontSize: 18 * dp),
        ),
      );
    }
    final inset = math.max(
      ReferenceShellMetrics.appNavigationInset(size),
      MediaQuery.viewInsetsOf(context).bottom,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(11 * dp, 0, 11 * dp, inset + 16 * dp),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, app) in shown.indexed)
            Padding(
              key: ValueKey(app.package),
              padding: EdgeInsets.only(top: index == 0 ? 0 : 2 * dp),
              child: _AppEntry(
                app: app,
                open: app.package == _open,
                onFolded: app.package == _foldingAbove ? _folded : null,
                first: index == 0,
                last: index == shown.length - 1,
                width: size.width - 22 * dp,
                dp: dp,
                cells: widget.cells,
                chosen: _chosen,
                onToggle: () => _toggle(shown, app),
                onChoose: (picked) => setState(
                  () => _chosen = _chosen == picked.info.provider
                      ? null
                      : picked.info.provider,
                ),
                picker: widget.picker,
              ),
            ),
        ],
      ),
    );
  }
}

class _PickerSearch extends StatelessWidget {
  const _PickerSearch({
    required this.controller,
    required this.focus,
    required this.dp,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final double dp;

  @override
  Widget build(BuildContext context) {
    final tones = LauncherTones.of(context);
    return Container(
      height: 48 * dp,
      decoration: BoxDecoration(
        color: tones.pickerRow,
        borderRadius: BorderRadius.circular(24 * dp),
      ),
      child: Row(
        children: [
          SizedBox(width: 12 * dp),
          Icon(Icons.search_rounded, color: tones.searchIcon, size: 24 * dp),
          SizedBox(width: 8 * dp),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              style: TextStyle(color: tones.searchText, fontSize: 16 * dp),
              cursorColor: tones.accent,
              decoration: InputDecoration.collapsed(
                hintText: context.l10n.homeWidgetsSearch,
                hintStyle: TextStyle(
                  color: tones.drawerSecondary,
                  fontSize: 16 * dp,
                ),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => controller.text.isEmpty
                ? SizedBox(width: 12 * dp)
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: controller.clear,
                    child: Padding(
                      padding: EdgeInsets.all(12 * dp),
                      child: Icon(
                        Icons.close_rounded,
                        color: tones.searchIcon,
                        size: 24 * dp,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// An app's row, and its widgets below it while [open].
class _AppEntry extends StatelessWidget {
  const _AppEntry({
    required this.app,
    required this.open,
    required this.onFolded,
    required this.first,
    required this.last,
    required this.width,
    required this.dp,
    required this.cells,
    required this.chosen,
    required this.onToggle,
    required this.onChoose,
    required this.picker,
  });

  final PickerApp app;
  final bool open;

  /// Told how much lower its widgets became, while they fold up.
  final ValueChanged<double>? onFolded;
  final bool first;
  final bool last;
  final double width;
  final double dp;
  final WidgetCells cells;
  final String? chosen;
  final VoidCallback onToggle;
  final ValueChanged<PickerWidget> onChoose;
  final HomeWidgetPicker picker;

  @override
  Widget build(BuildContext context) {
    final tones = LauncherTones.of(context);
    Radius corner(bool outer) => Radius.circular((outer ? 28 : 4) * dp);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tones.pickerRow,
        borderRadius: BorderRadius.vertical(
          top: corner(first),
          bottom: corner(last),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 20 * dp),
                child: Row(
                  children: [
                    SizedBox(width: 16 * dp),
                    SizedBox.square(
                      dimension: 48 * dp,
                      child: _AppIcon(package: app.package),
                    ),
                    SizedBox(width: 16 * dp),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            app.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tones.searchText,
                              fontSize: 16 * dp,
                              height: 24 / 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            context.l10n.homeWidgetsCount(app.widgets.length),
                            maxLines: 1,
                            style: TextStyle(
                              color: tones.drawerSecondary,
                              fontSize: 14 * dp,
                              height: 20 / 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 16 * dp),
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: androidDuration(200),
                      child: Icon(
                        Icons.expand_more_rounded,
                        color: tones.searchText.withValues(alpha: 0.6),
                        size: 24 * dp,
                      ),
                    ),
                    SizedBox(width: 16 * dp),
                  ],
                ),
              ),
            ),
          ),
          _Unfold(
            open: open,
            onFolded: onFolded,
            builder: (context) => Padding(
              padding: EdgeInsets.fromLTRB(11 * dp, 0, 11 * dp, 8 * dp),
              child: _table(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _table() {
    final room = width - 22 * dp;
    final ratio = _ratio;
    double across(int columns) =>
        (columns * cells.width +
            (columns - 1) * cells.gap -
            2 * cells.padding) /
        ratio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in pickerRows(
          app.widgets,
          width: room,
          gap: 4 * dp,
          cell: across,
        ))
          _CellRow(
            key: ValueKey([for (final w in row) w.info.provider].join(' ')),
            row: row,
            cells: cells,
            room: room / row.length - 8 * dp,
            dp: dp,
            chosen: chosen,
            onChoose: onChoose,
            picker: picker,
          ),
      ],
    );
  }

  double get _ratio =>
      ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1;
}

/// Grows its child in below the row that opened it, and folds it up again.
/// Folded up, the child is gone.
class _Unfold extends StatefulWidget {
  const _Unfold({
    required this.open,
    required this.onFolded,
    required this.builder,
  });

  final bool open;
  final ValueChanged<double>? onFolded;
  final WidgetBuilder builder;

  @override
  State<_Unfold> createState() => _UnfoldState();
}

class _UnfoldState extends State<_Unfold> with SingleTickerProviderStateMixin {
  final _child = GlobalKey();
  late final _controller = AnimationController(
    vsync: this,
    duration: androidDuration(250),
    value: widget.open ? 1 : 0,
  );
  late final _size = CurvedAnimation(
    parent: _controller,
    curve: AndroidInterpolators.fastOutSlowIn,
    reverseCurve: AndroidInterpolators.fastOutSlowIn.flipped,
  );
  double _last = 0;

  @override
  void initState() {
    super.initState();
    _last = _size.value;
    _controller
      ..addListener(_moved)
      ..addStatusListener((status) {
        if (status.isDismissed) setState(() {});
      });
  }

  @override
  void didUpdateWidget(covariant _Unfold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open == widget.open) return;
    widget.open ? _controller.forward() : _controller.reverse();
  }

  void _moved() {
    final now = _size.value;
    final box = _child.currentContext?.findRenderObject();
    if (now < _last && box is RenderBox && box.hasSize) {
      widget.onFolded?.call((_last - now) * box.size.height);
    }
    _last = now;
  }

  @override
  void dispose() {
    _size.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.open && _controller.isDismissed) return const SizedBox.shrink();
    return SizeTransition(
      sizeFactor: _size,
      alignment: const Alignment(0, -1),
      child: KeyedSubtree(key: _child, child: widget.builder(context)),
    );
  }
}

class _AppIcon extends ConsumerWidget {
  const _AppIcon({required this.package});

  final String package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(
      homeGridControllerProvider.select(
        (value) => value.asData?.value.catalog
            .where((item) => item.app?.androidPackage == package)
            .firstOrNull,
      ),
    );
    return app == null
        ? const LauncherIcon(icon: Icons.widgets_outlined)
        : LauncherIcon.of(app);
  }
}

/// Widgets side by side, their previews as tall as the tallest one's content
/// (WidgetTableRow). It shows once Android has laid them out.
class _CellRow extends ConsumerStatefulWidget {
  const _CellRow({
    super.key,
    required this.row,
    required this.cells,
    required this.room,
    required this.dp,
    required this.chosen,
    required this.onChoose,
    required this.picker,
  });

  final List<PickerWidget> row;
  final WidgetCells cells;

  /// The widest a preview may be.
  final double room;
  final double dp;
  final String? chosen;
  final ValueChanged<PickerWidget> onChoose;
  final HomeWidgetPicker picker;

  @override
  ConsumerState<_CellRow> createState() => _CellRowState();
}

class _CellRowState extends ConsumerState<_CellRow> {
  late final AndroidWidgets _widgets = ref.read(androidWidgetsProvider);
  late final List<int> _ids = [
    for (final picked in widget.row) _widgets.previewOf(picked.info.provider),
  ];

  /// Android took too long: the names show without the previews.
  bool _late = false;
  late final Timer _patience;

  @override
  void initState() {
    super.initState();
    _ids.forEach(_widgets.hold);
    _patience = Timer(const Duration(milliseconds: 1500), () {
      setState(() => _late = true);
    });
  }

  @override
  void dispose() {
    _patience.cancel();
    _ids.forEach(_widgets.release);
    super.dispose();
  }

  /// The pixels [columns] x [rows] cells leave a widget.
  Size _pixels(int columns, int rows) {
    final cells = widget.cells;
    double along(int count, double cell) =>
        count * cell + (count - 1) * cells.gap - 2 * cells.padding;
    return Size(along(columns, cells.width), along(rows, cells.height));
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final sizes = <({Size frame, Size drawn, double scale})>[];
    for (final (index, picked) in widget.row.indexed) {
      final spans = picked.spans;
      final whole = _pixels(spans.columns, spans.rows);
      _widgets.resize(_ids[index], whole.width.round(), whole.height.round());
      final shape = previewCells(spans.columns, spans.rows);
      var frame = _pixels(shape.columns, shape.rows) / ratio;
      if (frame.width > widget.room) {
        frame = frame * (widget.room / frame.width);
      }
      final drawn = applyBoxFit(BoxFit.contain, whole, frame).destination;
      sizes.add((frame: frame, drawn: drawn, scale: drawn.width / whole.width));
    }
    return ListenableBuilder(
      listenable: Listenable.merge([
        for (final id in _ids) ...[
          _widgets.contentHeight(id),
          _widgets.plain(id),
        ],
      ]),
      builder: (context, _) {
        var ready = true;
        var tall = 0.0;
        for (final (index, size) in sizes.indexed) {
          final content = _widgets.contentHeight(_ids[index]).value;
          final double height;
          if (_widgets.plain(_ids[index]).value) {
            height = 64 * widget.dp;
          } else if (content != null) {
            height = content * size.scale;
          } else {
            ready = false;
            height = size.frame.height;
          }
          tall = math.max(tall, math.min(height, size.frame.height));
        }
        return AnimatedOpacity(
          opacity: ready || _late ? 1 : 0,
          // WidgetCell.FADE_IN_DURATION_MS.
          duration: androidDuration(90),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (index, picked) in widget.row.indexed)
                Expanded(
                  child: _WidgetCell(
                    picked: picked,
                    id: _ids[index],
                    preview: sizes[index].drawn,
                    height: tall,
                    dp: widget.dp,
                    chosen: widget.chosen == picked.info.provider,
                    onChoose: () => widget.onChoose(picked),
                    onAdd: () => widget.picker.onAdd(picked),
                    onDrag: (preview, at) =>
                        widget.picker.onDrag(picked, preview, at),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A widget's preview over its name, size and description, or its Add button
/// (WidgetCell).
class _WidgetCell extends ConsumerStatefulWidget {
  const _WidgetCell({
    required this.picked,
    required this.id,
    required this.preview,
    required this.height,
    required this.dp,
    required this.chosen,
    required this.onChoose,
    required this.onAdd,
    required this.onDrag,
  });

  final PickerWidget picked;

  /// Its preview's, which the row keeps drawn.
  final int id;
  final Size preview;

  /// What shows of the preview, around its middle.
  final double height;
  final double dp;
  final bool chosen;
  final VoidCallback onChoose;
  final VoidCallback onAdd;
  final void Function(Rect preview, Offset at) onDrag;

  @override
  ConsumerState<_WidgetCell> createState() => _WidgetCellState();
}

class _WidgetCellState extends ConsumerState<_WidgetCell> {
  final _previewKey = GlobalKey();
  late final AndroidWidgets _widgets = ref.read(androidWidgetsProvider);
  int get _id => widget.id;

  /// BaseWidgetSheet.scrollToWidgetCell: its button shows whole, 24 dp clear.
  void _choose() {
    widget.onChoose();
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final screen = MediaQuery.sizeOf(context);
    final hidden =
        box.localToGlobal(Offset(0, box.size.height)).dy +
        24 * widget.dp -
        (screen.height - ReferenceShellMetrics.appNavigationInset(screen));
    if (hidden <= 0) return;
    final position = Scrollable.of(context).position;
    unawaited(
      position.animateTo(
        math.min(position.pixels + hidden, position.maxScrollExtent),
        duration: androidDuration(250),
        curve: AndroidInterpolators.fastOutSlowIn,
      ),
    );
  }

  void _held(LongPressStartDetails details) {
    final box = _previewKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    widget.onDrag(
      box.localToGlobal(Offset.zero) & box.size,
      details.globalPosition,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dp = widget.dp;
    final info = widget.picked.info;
    final spans = widget.picked.spans;
    final tones = LauncherTones.of(context);
    final small = TextStyle(
      color: tones.drawerSecondary,
      fontSize: 14 * dp,
      height: 20 / 14,
    );
    return Semantics(
      button: true,
      label: info.label,
      child: HoldDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _choose,
        onLongPressStart: _held,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 4 * dp, vertical: 8 * dp),
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(vertical: 8 * dp),
                child: SizedBox(
                  height: widget.height,
                  child: OverflowBox(
                    maxWidth: widget.preview.width,
                    maxHeight: widget.preview.height,
                    child: SizedBox.fromSize(
                      key: _previewKey,
                      size: widget.preview,
                      child: _picture(info),
                    ),
                  ),
                ),
              ),
              // The button takes the place of the text, which keeps its room.
              Stack(
                alignment: Alignment.center,
                children: [
                  _FadeThrough(
                    shown: !widget.chosen,
                    child: Column(
                      children: [
                        Text(
                          info.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: small.copyWith(
                            color: tones.searchText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text('${spans.columns} × ${spans.rows}', style: small),
                        if (info.description.isNotEmpty)
                          Text(
                            info.description,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: small.copyWith(
                              fontSize: 12 * dp,
                              height: 16 / 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _FadeThrough(
                    shown: widget.chosen,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onAdd,
                      child: Container(
                        height: 40 * dp,
                        padding: EdgeInsets.only(left: 12 * dp, right: 16 * dp),
                        decoration: BoxDecoration(
                          color: tones.pickerButton,
                          borderRadius: BorderRadius.circular(20 * dp),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_rounded,
                              color: tones.pickerButtonText,
                              size: 19 * dp,
                            ),
                            SizedBox(width: 8 * dp),
                            Text(
                              context.l10n.homeWidgetAdd,
                              style: TextStyle(
                                color: tones.pickerButtonText,
                                fontSize: 14 * dp,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _picture(AndroidWidgetInfo info) => ListenableBuilder(
    listenable: Listenable.merge([_widgets.picture(_id), _widgets.plain(_id)]),
    builder: (context, _) {
      final picture = _widgets.picture(_id).value;
      return AnimatedSwitcher(
        // WidgetCell.FADE_IN_DURATION_MS.
        duration: androidDuration(90),
        child: picture != null
            ? RawImage(
                key: const ValueKey('preview'),
                image: picture,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                width: double.infinity,
                height: double.infinity,
              )
            : _widgets.plain(_id).value
            ? Center(
                child: SizedBox.square(
                  dimension: 48 * widget.dp,
                  child: _AppIcon(package: info.package),
                ),
              )
            : const SizedBox.expand(),
      );
    },
  );
}

/// WidgetCell.fadeThrough: out in 100 ms, then the other in.
class _FadeThrough extends StatelessWidget {
  const _FadeThrough({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !shown,
    child: AnimatedOpacity(
      opacity: shown ? 1 : 0,
      duration: androidDuration(200),
      curve: shown ? const Interval(0.5, 1) : const Interval(0, 0.5),
      child: child,
    ),
  );
}
