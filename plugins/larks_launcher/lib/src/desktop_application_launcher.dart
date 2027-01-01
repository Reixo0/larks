import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:larks_flutter_sdk/launcher.dart';
import 'package:larks_flutter_sdk/theme.dart';

import 'launcher_model.dart';

/// Every application, by category, in tiles or from A to Z, under a search
/// field that is ready to type in. The ones used last sit in a row on top.
class DesktopApplicationLauncher extends StatefulWidget {
  const DesktopApplicationLauncher({super.key, required this.launcher});
  final LauncherContext launcher;

  @override
  State<DesktopApplicationLauncher> createState() =>
      _DesktopApplicationLauncherState();
}

abstract final class _Metrics {
  static const int columns = 6;
  static const int tileColumns = 3;
  static const double padding = 16;
  static const double searchHeight = 53;
  static const double top = 36;
  static const double row = 101;
  static const double icon = 44;
  static const double recents = 92;
  static const double divider = 17;
  static const double tabs = 46;
  static const double hint = 31;
  static const double cardHeader = 43;
  static const double cardFoot = 4;
  static const double cardGap = 12;
  static const double tileRow = 239;
  static const double setting = 56;
  static const int settings = 6;
}

/// A titled or bare block of the list. [firstRow] is where its rows of
/// selectable tiles start, from the block's top.
class _Block {
  const _Block({
    required this.height,
    required this.build,
    this.count = 0,
    this.columns = 1,
    this.rowHeight = 0,
    this.firstRow = 0,
  });

  final double height;

  /// Builds the block; its first tile has the given position.
  final Widget Function(int first) build;
  final int count;
  final int columns;
  final double rowHeight;
  final double firstRow;
}

typedef _Group = ({LauncherCategory category, List<LauncherApplication> apps});

class _DesktopApplicationLauncherState
    extends State<DesktopApplicationLauncher> {
  final _search = TextEditingController();
  final _scroll = ScrollController();

  /// The tile the keyboard is on. A search starts on its first result; the
  /// whole list starts with none, so Enter does nothing by accident.
  int? _selected;
  String _query = '';

  /// Applications can be dragged into folders.
  bool _editing = false;

  /// The open folder, by its position in the host's list.
  int? _folder;

  final _folderName = TextEditingController();
  final _panel = GlobalKey();

  /// The dragged application, under the pointer in scene coordinates.
  final _carried = ValueNotifier<({String app, Offset at})?>(null);

  /// The category opened from its tile.
  LauncherCategory? _opened;
  List<LauncherApplication>? _source;
  List<LauncherApplication> _all = const [];
  List<_Group> _groups = const [];
  ({
    List<LauncherApplication> source,
    List<LauncherSetting> settings,
    String query,
  })?
  _foundFor;
  List<LauncherApplication> _found = const [];
  List<LauncherSetting> _foundSettings = const [];

  @override
  void initState() {
    super.initState();
    _search.addListener(_queryChanged);
  }

  @override
  void didUpdateWidget(DesktopApplicationLauncher oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Cleaned on the next opening, not on closing: the results must not
    // change to the whole list while the panel still fades out.
    if (!oldWidget.launcher.visible && widget.launcher.visible) {
      _query = '';
      _selected = null;
      _opened = null;
      _editing = false;
      _folder = null;
      _carried.value = null;
      _search.clear();
      _toTop();
    }
    if (oldWidget.launcher.view != widget.launcher.view) {
      _editing = false;
      _folder = null;
      _selected = null;
      _opened = null;
      _toTop();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _folderName.dispose();
    _carried.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _queryChanged() {
    if (_search.text == _query) return;
    setState(() {
      _query = _search.text;
      _folder = null;
      _selected = _query.trim().isEmpty ? null : 0;
    });
    _toTop();
  }

  void _open(LauncherCategory? category) {
    setState(() {
      _opened = category;
      _selected = null;
    });
    _toTop();
    widget.launcher.searchFocusNode.requestFocus();
  }

  void _dismiss() {
    if (_folder != null) {
      _closeFolder();
    } else if (_editing) {
      setState(() => _editing = false);
    } else if (_opened != null && _query.trim().isEmpty) {
      _open(null);
    } else {
      widget.launcher.onDismiss();
    }
  }

  List<LauncherFolder> get _folders => widget.launcher.folders;

  void _change(List<LauncherFolder> folders) =>
      widget.launcher.onFoldersChanged?.call(folders);

  void _openFolder(int index) => setState(() {
    _folder = index;
    _folderName.text = _folders[index].name;
    _selected = null;
  });

  void _closeFolder() {
    final index = _folder;
    if (index == null) return;
    if (_editing && index < _folders.length) {
      final renamed = folderRenamed(_folders, index, _folderName.text);
      if (renamed[index].name != _folders[index].name) _change(renamed);
    }
    setState(() => _folder = null);
    widget.launcher.searchFocusNode.requestFocus();
  }

  void _makeFolder(String app, LauncherApplication onto) {
    final folders = folderMade(
      _folders,
      app,
      onto.id,
      // As Android names a new folder: after what is in it.
      widget.launcher.strings.categoryName(
        LauncherCategory.values.byName(
          launcherCategoryOf(onto.categories, android: onto.android),
        ),
      ),
    );
    _change(folders);
    setState(() {
      _folder = folders.length - 1;
      _folderName.text = folders.last.name;
      _selected = null;
    });
  }

  void _takeOut(String app) {
    final index = _folder;
    if (index == null) return;
    final rest = _folders[index].apps.where((id) => id != app);
    final stays = rest.where((id) => _all.any((app) => app.id == id));
    if (stays.length < 2) _closeFolder();
    _change(folderWithout(_folders, app));
  }

  void _carry(String app, Offset at) => _carried.value = (app: app, at: at);

  /// The applications and folders of A–Z.
  ({_Block block, List<VoidCallback> actions}) _everything() {
    final byId = {for (final app in _all) app.id: app};
    final shown = shownFolders(_folders, byId.containsKey);
    final loose = _all.where((app) => !shown.kept.contains(app.id)).toList();
    final count = shown.folders.length + loose.length;

    Widget tile(int i, int position) {
      if (i < shown.folders.length) {
        final folder = shown.folders[i];
        final name = _folders[folder.index].name;
        Widget build(bool inviting) => _Tile(
          key: ValueKey('folder ${folder.index}'),
          name: name,
          label: name,
          launcher: widget.launcher,
          selected: position == _selected,
          inviting: inviting,
          onTap: () => _openFolder(folder.index),
          icon: _FolderIcon(apps: folder.apps, launcher: widget.launcher),
        );
        if (!_editing) return build(false);
        return DragTarget<String>(
          onAcceptWithDetails: (details) =>
              _change(folderJoined(_folders, details.data, folder.index)),
          builder: (_, candidates, _) => build(candidates.isNotEmpty),
        );
      }
      final app = loose[i - shown.folders.length];
      if (!_editing) return _tile(app, position);
      return _Movable(
        app: app.id,
        onMoved: (at) => _carry(app.id, at),
        onEnd: () => _carried.value = null,
        child: DragTarget<String>(
          onWillAcceptWithDetails: (details) => details.data != app.id,
          onAcceptWithDetails: (details) => _makeFolder(details.data, app),
          builder: (_, candidates, _) =>
              _tile(app, position, inviting: candidates.isNotEmpty),
        ),
      );
    }

    return (
      block: _Block(
        height: _rowsOf(count, _Metrics.columns) * _Metrics.row,
        count: count,
        columns: _Metrics.columns,
        rowHeight: _Metrics.row,
        build: (first) => _grid(count, (i) => tile(i, first + i)),
      ),
      actions: [
        for (final folder in shown.folders) () => _openFolder(folder.index),
        for (final app in loose) () => widget.launcher.onLaunch(app.id),
      ],
    );
  }

  /// Categories, Tiles and A–Z, with Edit beside A–Z.
  Widget _tabs() {
    final strings = widget.launcher.strings;
    final theme = ShellTheme.of(context);
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: _ViewSwitch(launcher: widget.launcher),
        ),
        if (widget.launcher.view == LauncherView.all &&
            widget.launcher.onFoldersChanged != null)
          Positioned(
            right: 0,
            top: 7,
            height: 32,
            child: Semantics(
              button: true,
              child: MouseRegion(
                cursor: widget.launcher.linkCursor,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() {
                    _editing = !_editing;
                    _selected = null;
                  }),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                      _editing ? strings.done : strings.edit,
                      style: theme.text.base.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: theme.accentPalette.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _openedFolder(int index) {
    final byId = {for (final app in _all) app.id: app};
    return _FolderCard(
      key: ValueKey(index),
      launcher: widget.launcher,
      name: _folderName,
      editing: _editing,
      apps: [for (final id in _folders[index].apps) ?byId[id]],
      onClose: _closeFolder,
      onCarry: _carry,
      onCarried: () => _carried.value = null,
      onTakeOut: _takeOut,
      onMove: (app, other) => _change(folderMoved(_folders, app, other)),
    );
  }

  void _updateApplications() {
    final source = widget.launcher.applications;
    if (!identical(source, _source)) {
      _source = source;
      _all = source.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _groups = [
        for (final group in launcherGroups(
          _all,
          [for (final category in LauncherCategory.values) category.name],
          categoryOf: (app) =>
              launcherCategoryOf(app.categories, android: app.android),
        ))
          (
            category: LauncherCategory.values.byName(group.category),
            apps: group.applications,
          ),
      ];
      if (!_groups.any((group) => group.category == _opened)) _opened = null;
    }
    final settings = widget.launcher.settings;
    final wanted = (source: _all, settings: settings, query: _query);
    if (_foundFor != wanted) {
      _foundFor = wanted;
      _found = searchApplications(
        _all,
        _query,
        name: (app) => app.name,
        searchableText: (app) => app.searchableText,
      );
      _foundSettings = searchApplications(
        settings,
        _query,
        name: (setting) => setting.name,
        searchableText: (setting) => setting.searchableText,
      ).take(_Metrics.settings).toList();
    }
  }

  Widget _tile(
    LauncherApplication app,
    int position, {
    bool inviting = false,
  }) => _Tile.application(
    app,
    key: ValueKey('$position:${app.id}'),
    launcher: widget.launcher,
    selected: position == _selected,
    inviting: inviting,
  );

  Widget _rows(
    List<LauncherApplication> apps,
    int first, {
    double height = _Metrics.row,
  }) => _grid(apps.length, (i) => _tile(apps[i], first + i), height: height);

  Widget _grid(
    int count,
    Widget Function(int i) tile, {
    double height = _Metrics.row,
  }) => Column(
    children: [
      for (var row = 0; row < count; row += _Metrics.columns)
        SizedBox(
          height: height,
          child: Row(
            children: [
              for (var i = row; i < row + _Metrics.columns; i++)
                Expanded(child: i < count ? tile(i) : const SizedBox.shrink()),
            ],
          ),
        ),
    ],
  );

  static int _rowsOf(int count, int columns) =>
      (count + columns - 1) ~/ columns;

  _Block _plain(List<LauncherApplication> apps, {double row = _Metrics.row}) =>
      _Block(
        height: _rowsOf(apps.length, _Metrics.columns) * row,
        count: apps.length,
        columns: _Metrics.columns,
        rowHeight: row,
        build: (first) => _rows(apps, first, height: row),
      );

  _Block _card(_Group group, {VoidCallback? onBack}) {
    final height =
        _Metrics.cardHeader +
        _rowsOf(group.apps.length, _Metrics.columns) * _Metrics.row +
        _Metrics.cardFoot;
    return _Block(
      height: height + _Metrics.cardGap,
      firstRow: _Metrics.cardHeader,
      count: group.apps.length,
      columns: _Metrics.columns,
      rowHeight: _Metrics.row,
      build: (first) => Padding(
        padding: const EdgeInsets.only(bottom: _Metrics.cardGap),
        child: _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: _Metrics.cardHeader,
                child: _CardTitle(
                  text: widget.launcher.strings.categoryName(group.category),
                  cursor: widget.launcher.linkCursor,
                  onBack: onBack,
                ),
              ),
              _rows(group.apps, first),
            ],
          ),
        ),
      ),
    );
  }

  _Block _settings(List<LauncherSetting> found) => _Block(
    height:
        _Metrics.cardHeader +
        found.length * _Metrics.setting +
        _Metrics.cardFoot +
        _Metrics.cardGap,
    firstRow: _Metrics.cardHeader,
    count: found.length,
    rowHeight: _Metrics.setting,
    build: (first) => Padding(
      padding: const EdgeInsets.only(bottom: _Metrics.cardGap),
      child: _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _Metrics.cardHeader,
              child: _CardTitle(
                text: widget.launcher.strings.settingsTitle,
                cursor: widget.launcher.linkCursor,
              ),
            ),
            for (final (index, setting) in found.indexed)
              SizedBox(
                height: _Metrics.setting,
                child: _SettingRow(
                  setting: setting,
                  launcher: widget.launcher,
                  selected: first + index == _selected,
                ),
              ),
          ],
        ),
      ),
    ),
  );

  _Block get _tiles => _Block(
    height: _rowsOf(_groups.length, _Metrics.tileColumns) * _Metrics.tileRow,
    count: _groups.length,
    columns: _Metrics.tileColumns,
    rowHeight: _Metrics.tileRow,
    build: (first) => Column(
      children: [
        for (var row = 0; row < _groups.length; row += _Metrics.tileColumns)
          SizedBox(
            height: _Metrics.tileRow,
            child: Row(
              children: [
                for (var i = row; i < row + _Metrics.tileColumns; i++)
                  Expanded(
                    child: i < _groups.length
                        ? _CategoryTile(
                            launcher: widget.launcher,
                            group: _groups[i],
                            selected: first + i == _selected,
                            onOpen: () => _open(_groups[i].category),
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
      ],
    ),
  );

  /// What the list shows now, and what Enter does on each tile.
  ({List<_Block> blocks, List<VoidCallback> actions}) _content() {
    _updateApplications();
    final launcher = widget.launcher;
    List<VoidCallback> launching(List<LauncherApplication> apps) => [
      for (final app in apps) () => launcher.onLaunch(app.id),
    ];
    if (_query.trim().isNotEmpty) {
      return (
        blocks: [
          if (_found.isNotEmpty) _plain(_found),
          if (_foundSettings.isNotEmpty) _settings(_foundSettings),
        ],
        actions: [
          ...launching(_found),
          for (final setting in _foundSettings)
            () => launcher.onOpenSetting?.call(setting.id),
        ],
      );
    }
    final opened = launcher.view == LauncherView.tiles
        ? _groups.where((group) => group.category == _opened).firstOrNull
        : null;
    if (opened != null) {
      return (
        blocks: [_card(opened, onBack: () => _open(null))],
        actions: launching(opened.apps),
      );
    }
    final recents = recentApplications(
      _all,
      launcher.recentApplicationIds,
      _Metrics.columns,
      id: (app) => app.id,
    );
    final everything = launcher.view == LauncherView.all ? _everything() : null;
    return (
      blocks: [
        if (recents.isNotEmpty) ...[
          _plain(recents, row: _Metrics.recents),
          _Block(
            height: _Metrics.divider,
            build: (_) => Center(
              child: SizedBox(
                width: 128,
                height: 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.shellColors.textPrimary,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
          ),
        ],
        _Block(height: _Metrics.tabs, build: (_) => _tabs()),
        if (_editing)
          _Block(
            height: _Metrics.hint,
            build: (_) => Center(child: _Hint(launcher.strings.folderHint)),
          ),
        ...switch (launcher.view) {
          LauncherView.all => [everything!.block],
          LauncherView.tiles => [_tiles],
          LauncherView.categories => _groups.map(_card),
        },
      ],
      actions: [
        ...launching(recents),
        ...switch (launcher.view) {
          LauncherView.all => everything!.actions,
          LauncherView.tiles => [
            for (final group in _groups) () => _open(group.category),
          ],
          LauncherView.categories => launching([
            for (final group in _groups) ...group.apps,
          ]),
        },
      ],
    );
  }

  void _move(LauncherMove move) {
    final blocks = _content().blocks;
    final grid = LauncherGrid([
      for (final block in blocks) (count: block.count, columns: block.columns),
    ]);
    final next = grid.move(_selected, move);
    if (next == _selected) return;
    setState(() => _selected = next);
    if (next == null) return;
    final place = grid.placeOf(next);
    var top = _Metrics.top;
    for (final block in blocks.take(place.section)) {
      top += block.height;
    }
    final block = blocks[place.section];
    _reveal(
      top + block.firstRow + place.row * block.rowHeight,
      block.rowHeight,
      first:
          place.row == 0 &&
          blocks.indexWhere((b) => b.count > 0) == place.section,
    );
  }

  void _reveal(double top, double height, {required bool first}) {
    if (!_scroll.hasClients) return;
    final view = _scroll.position;
    final target = switch (view.pixels) {
      final at when first && at > 0 => 0.0,
      final at when top < at => top,
      final at when top + height > at + view.viewportDimension =>
        top + height - view.viewportDimension + _Metrics.padding / 2,
      _ => null,
    }?.clamp(view.minScrollExtent, view.maxScrollExtent);
    if (target == null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      unawaited(
        _scroll.animateTo(
          target,
          duration: Motion.tile,
          curve: Motion.standard,
        ),
      );
    }
  }

  void _activateSelected() {
    final selected = _selected;
    if (selected == null) return;
    final actions = _content().actions;
    if (selected < actions.length) actions[selected]();
  }

  @override
  Widget build(BuildContext context) {
    final launcher = widget.launcher;
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final radius = BorderRadius.circular(theme.panelRadius);
    final still = MediaQuery.disableAnimationsOf(context);
    final blocks = _content().blocks;

    final Widget list;
    if (blocks.every((block) => block.count == 0)) {
      list = Align(
        alignment: const Alignment(0, -0.7),
        child: Text(
          _all.isEmpty
              ? launcher.strings.loadingApplications
              : launcher.strings.noApplicationsFound,
          style: theme.text.base.copyWith(
            fontSize: 16,
            color: colors.textSecondary,
          ),
        ),
      );
    } else {
      final firsts = <int>[];
      var tiles = 0;
      for (final block in blocks) {
        firsts.add(tiles);
        tiles += block.count;
      }
      list = RawScrollbar(
        controller: _scroll,
        thickness: 6,
        radius: const Radius.circular(3),
        thumbColor: theme.accentPalette.primary,
        child: ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(
            _Metrics.padding,
            _Metrics.top,
            _Metrics.padding,
            _Metrics.padding / 2,
          ),
          itemCount: blocks.length,
          itemExtentBuilder: (index, _) =>
              index < blocks.length ? blocks[index].height : null,
          itemBuilder: (context, index) => blocks[index].build(firsts[index]),
        ),
      );
    }

    return MouseRegion(
      onEnter: (_) => launcher.onEnter(),
      onExit: (_) => launcher.onExit(),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _dismiss,
          // An open folder has none: its name takes the arrows.
          if (_folder == null) ...{
            for (final (key, move) in const [
              (LogicalKeyboardKey.arrowLeft, LauncherMove.left),
              (LogicalKeyboardKey.arrowRight, LauncherMove.right),
              (LogicalKeyboardKey.arrowUp, LauncherMove.up),
              (LogicalKeyboardKey.arrowDown, LauncherMove.down),
              (LogicalKeyboardKey.tab, LauncherMove.next),
            ])
              SingleActivator(key): () => _move(move),
            const SingleActivator(LogicalKeyboardKey.tab, shift: true): () =>
                _move(LauncherMove.previous),
          },
        },
        child: Stack(
          key: _panel,
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.panelColor(colors.surfaceContainer),
                borderRadius: radius,
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            _Metrics.padding,
                            _Metrics.padding,
                            _Metrics.padding,
                            0,
                          ),
                          child: _SearchField(
                            launcher: launcher,
                            controller: _search,
                            onSubmit: _activateSelected,
                          ),
                        ),
                        Expanded(child: list),
                      ],
                    ),
                    AnimatedSwitcher(
                      duration: still ? Duration.zero : _FolderCard.opening,
                      reverseDuration: still
                          ? Duration.zero
                          : _FolderCard.closing,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: _FolderGrowth(
                          animation: animation,
                          child: child,
                        ),
                      ),
                      layoutBuilder: (current, previous) => Stack(
                        fit: StackFit.expand,
                        children: [...previous, ?current],
                      ),
                      child: switch (_folder) {
                        final index? when index < _folders.length =>
                          _openedFolder(index),
                        _ => const IgnorePointer(child: SizedBox.expand()),
                      },
                    ),
                  ],
                ),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: _carried,
              builder: (context, carried, _) {
                final panel = _panel.currentContext?.findRenderObject();
                if (carried == null || panel is! RenderBox) {
                  return const SizedBox.shrink();
                }
                return Positioned.fromRect(
                  rect: Rect.fromCircle(
                    center: panel.globalToLocal(carried.at),
                    radius: _Metrics.icon / 2,
                  ),
                  child: IgnorePointer(
                    child: launcher.buildIcon(context, carried.app),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A setting that the search found.
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.setting,
    required this.launcher,
    required this.selected,
  });

  final LauncherSetting setting;
  final LauncherContext launcher;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected
              ? colors.textPrimary.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            mouseCursor: launcher.linkCursor,
            canRequestFocus: false,
            onTap: () => launcher.onOpenSetting?.call(setting.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(
                    Icons.settings_outlined,
                    size: 22,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (text, size, color) in [
                          (setting.name, 14.0, colors.textPrimary),
                          (setting.place, 12.0, colors.textSecondary),
                        ])
                          if (text.isNotEmpty)
                            Text(
                              text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.text.base.copyWith(
                                fontSize: size,
                                height: 1.35,
                                color: color,
                              ),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Categories, Tiles or A–Z.
class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.launcher});
  final LauncherContext launcher;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    return Container(
      height: 32,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: theme.cardColor(colors.surfaceContainerHigh),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.hairlineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final view in LauncherView.values)
            Semantics(
              button: true,
              selected: view == launcher.view,
              child: MouseRegion(
                cursor: launcher.linkCursor,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => launcher.onViewChanged(view),
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 84),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: view == launcher.view
                          ? colors.textPrimary.withValues(alpha: 0.14)
                          : null,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      launcher.strings.viewName(view),
                      style: theme.text.base.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: ShellTheme.of(context)
          .cardColor(context.shellColors.surfaceContainerHigh),
      borderRadius: BorderRadius.circular(24),
    ),
    child: child,
  );
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.text, required this.cursor, this.onBack});
  final String text;
  final MouseCursor cursor;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final color = context.shellColors.textPrimary;
    final title = Padding(
      padding: EdgeInsets.only(left: onBack == null ? 20 : 12, top: 6),
      child: Row(
        children: [
          if (onBack != null)
            Icon(Icons.chevron_left_rounded, size: 22, color: color),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.shellTheme.text.base.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
    return onBack == null
        ? title
        : Semantics(
            button: true,
            child: MouseRegion(
              cursor: cursor,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onBack,
                child: title,
              ),
            ),
          );
  }
}

/// A category as a square of its first applications, which open directly;
/// the rest are a small cluster that opens the category.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.launcher,
    required this.group,
    required this.selected,
    required this.onOpen,
  });

  final LauncherContext launcher;
  final _Group group;
  final bool selected;
  final VoidCallback onOpen;

  static const double _side = 198;
  static const double _cell = 83;
  static const double _icon = 64;

  Widget _app(BuildContext context, LauncherApplication app) => Semantics(
    button: true,
    label: launcher.strings.launchApplication(app.name),
    child: Tooltip(
      message: app.name,
      waitDuration: const Duration(milliseconds: 600),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => launcher.onLaunch(app.id),
        onSecondaryTapUp: (_) {
          final box = context.findRenderObject()! as RenderBox;
          launcher.onShowMenu(
            app.id,
            box.localToGlobal(Offset.zero) & box.size,
          );
        },
        child: Center(
          child: SizedBox.square(
            dimension: _icon,
            child: launcher.buildIcon(context, app.id),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final apps = group.apps;
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final whole = apps.length <= 4 ? apps.length : 3;
    final cells = <Widget>[
      for (final app in apps.take(whole))
        Builder(builder: (context) => _app(context, app)),
      if (apps.length > 4)
        Center(
          child: SizedBox.square(
            dimension: _icon,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final app in apps.skip(3).take(4))
                  SizedBox.square(
                    dimension: 29,
                    child: launcher.buildIcon(context, app.id),
                  ),
              ],
            ),
          ),
        ),
    ];
    return Semantics(
      button: true,
      selected: selected,
      child: MouseRegion(
        cursor: launcher.linkCursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onOpen,
          child: Column(
            children: [
              const SizedBox(height: 14),
              Container(
                width: _side,
                height: _side,
                padding: const EdgeInsets.all((_side - _cell * 2) / 2),
                decoration: BoxDecoration(
                  color: theme.cardColor(colors.surfaceContainerHigh),
                  borderRadius: BorderRadius.circular(36),
                  border: selected
                      ? Border.all(
                          color: theme.accentPalette.primary,
                          width: 2,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        )
                      : null,
                ),
                child: Wrap(
                  children: [
                    for (final cell in cells)
                      SizedBox.square(dimension: _cell, child: cell),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              Text(
                launcher.strings.categoryName(group.category),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.text.base.copyWith(
                  fontSize: 12,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.launcher,
    required this.controller,
    required this.onSubmit,
  });

  final LauncherContext launcher;
  final TextEditingController controller;
  final VoidCallback onSubmit;

  /// Shortcuts and text input are separate channels, and an input method may
  /// commit a control character.
  static final _noControls = [
    FilteringTextInputFormatter.deny(RegExp(r'[\u0000-\u001F\u007F]')),
  ];

  void _clear() {
    controller.clear();
    launcher.searchFocusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final accent = theme.accentPalette;
    final style = theme.text.base.copyWith(
      fontSize: 20,
      color: colors.textPrimary,
    );
    return Container(
      height: _Metrics.searchHeight,
      padding: const EdgeInsets.only(left: 16, right: 8),
      decoration: BoxDecoration(
        color: theme.cardColor(colors.surfaceContainerHigh),
        borderRadius: BorderRadius.circular(_Metrics.searchHeight / 2),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 24, color: colors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              textField: true,
              label: launcher.strings.searchApplications,
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, field) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    if (controller.text.isEmpty)
                      IgnorePointer(
                        child: ExcludeSemantics(
                          child: Text(
                            launcher.strings.searchApplications,
                            maxLines: 1,
                            style: style.copyWith(color: colors.textSecondary),
                          ),
                        ),
                      ),
                    field!,
                  ],
                ),
                child: EditableText(
                  controller: controller,
                  focusNode: launcher.searchFocusNode,
                  mouseCursor: launcher.textCursor,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  // Keeps the focus: Enter with nothing found changes nothing.
                  onEditingComplete: () {},
                  onSubmitted: (_) => onSubmit(),
                  style: style,
                  cursorColor: accent.primary,
                  backgroundCursorColor: colors.textSecondary,
                  selectionColor: accent.selection,
                  inputFormatters: _noControls,
                ),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => controller.text.isEmpty
                ? const SizedBox.shrink()
                : Semantics(
                    button: true,
                    label: launcher.strings.clearSearch,
                    child: MouseRegion(
                      cursor: launcher.linkCursor,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _clear,
                        child: SizedBox.square(
                          dimension: 36,
                          child: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// An icon over its name: an application or a folder.
class _Tile extends StatefulWidget {
  const _Tile({
    super.key,
    required this.name,
    required this.label,
    required this.launcher,
    required this.onTap,
    this.icon,
    this.selected = false,
    this.inviting = false,
  }) : app = null,
       leaves = false;

  _Tile.application(
    LauncherApplication app, {
    super.key,
    required this.launcher,
    this.selected = false,
    this.inviting = false,
    this.leaves = true,
  }) : app = app.id,
       name = app.name,
       label = launcher.strings.launchApplication(app.name),
       icon = null,
       onTap = (() => launcher.onLaunch(app.id));

  final String name;
  final String label;
  final VoidCallback onTap;

  /// The application, which has a menu; a folder brings its [icon] instead.
  final String? app;
  final Widget? icon;
  final LauncherContext launcher;
  final bool selected;

  /// What is dragged would go in here.
  final bool inviting;

  /// Not while a drag sorts it into folders.
  final bool leaves;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  void didUpdateWidget(_Tile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The panel closes under the pointer after a click, and no exit follows.
    if (oldWidget.launcher.visible && !widget.launcher.visible) {
      _hovered = _pressed = false;
    }
  }

  /// The mouse can drag it to the desktop.
  Widget _carriable(Widget child) {
    final app = widget.app;
    final carry = widget.launcher.onCarry;
    if (app == null || carry == null || !widget.leaves) return child;
    return GestureDetector(
      supportedDevices: const {PointerDeviceKind.mouse},
      onPanStart: (details) => carry(app, details.globalPosition),
      child: child,
    );
  }

  void _showMenu() {
    final app = widget.app;
    if (app == null) return;
    final box = context.findRenderObject()! as RenderBox;
    setState(() => _pressed = false);
    widget.launcher.onShowMenu(app, box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final launcher = widget.launcher;
    final colors = context.shellColors;
    final still = MediaQuery.disableAnimationsOf(context);
    final tint = widget.selected
        ? context.shellTheme.accentPalette.primary
        : colors.textPrimary;
    final alpha = widget.selected ? 0.18 : 0.0;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: MouseRegion(
        cursor: launcher.linkCursor,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          onSecondaryTapUp: (_) => _showMenu(),
          onLongPress: _showMenu,
          child: _carriable(
            AnimatedContainer(
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 120),
              margin: const EdgeInsets.all(2),
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
              decoration: BoxDecoration(
                color: tint.withValues(alpha: alpha),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  AnimatedScale(
                    // As on the desktop: larger under the mouse, back while
                    // pressed.
                    scale: _hovered && !_pressed ? 1.1 : 1,
                    duration: still
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                    curve: const Cubic(0.05, 0.7, 0.1, 1),
                    child: SizedBox.square(
                      dimension: _Metrics.icon,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (widget.inviting)
                            Positioned.fill(
                              left: -5,
                              top: -5,
                              right: -5,
                              bottom: -5,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: context
                                      .shellTheme
                                      .accentPalette
                                      .primary
                                      .withValues(alpha: 0.35),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          Positioned.fill(
                            child:
                                widget.icon ??
                                launcher.buildIcon(context, widget.app!),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  ExcludeSemantics(
                    child: Text(
                      widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: context.shellTheme.text.base.copyWith(
                        fontSize: 14.5,
                        height: 1.2,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The first applications of a folder on a round plate.
class _FolderIcon extends StatelessWidget {
  const _FolderIcon({required this.apps, required this.launcher});
  final List<String> apps;
  final LauncherContext launcher;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.shellColors.textPrimary.withValues(alpha: 0.14),
      shape: BoxShape.circle,
    ),
    child: Center(
      child: SizedBox(
        width: 31,
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 3,
          runSpacing: 3,
          children: [
            for (final app in apps.take(4))
              SizedBox.square(
                dimension: 14,
                child: launcher.buildIcon(context, app),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: ShellTheme.of(context).text.base.copyWith(
      fontSize: 13,
      height: 1.3,
      color: context.shellColors.textSecondary,
    ),
  );
}

/// An application that can be dragged: at once with a mouse, after holding it
/// with a finger, which otherwise scrolls. The one it came from pales.
class _Movable extends StatelessWidget {
  const _Movable({
    super.key,
    required this.app,
    required this.onMoved,
    required this.onEnd,
    required this.child,
    this.onOutside,
  });

  final String app;
  final ValueChanged<Offset> onMoved;
  final VoidCallback onEnd;

  /// Dropped where nothing takes it.
  final VoidCallback? onOutside;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget draggable(Widget child, {required bool held}) => _Carry(
      held: held,
      data: app,
      onDragUpdate: (details) => onMoved(details.globalPosition),
      onDragEnd: (_) => onEnd(),
      onDraggableCanceled: (_, _) => onOutside?.call(),
      childWhenDragging: Opacity(opacity: 0.4, child: child),
      child: child,
    );
    return draggable(draggable(child, held: true), held: false);
  }
}

class _Carry extends Draggable<String> {
  const _Carry({
    required this.held,
    required String super.data,
    required super.child,
    super.childWhenDragging,
    super.onDragUpdate,
    super.onDragEnd,
    super.onDraggableCanceled,
  }) : super(feedback: const SizedBox.shrink(), maxSimultaneousDrags: 1);

  final bool held;

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => held
      ? (DelayedMultiDragGestureRecognizer(
          delay: const Duration(milliseconds: 300),
          supportedDevices: const {
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
          },
        )..onStart = onStart)
      : (ImmediateMultiDragGestureRecognizer(
          supportedDevices: const {
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
          },
        )..onStart = onStart);
}

/// Only the card grows; the shade behind it fades.
class _FolderGrowth extends InheritedWidget {
  const _FolderGrowth({required this.animation, required super.child});
  final Animation<double> animation;

  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FolderGrowth>()!.animation;

  @override
  bool updateShouldNotify(_FolderGrowth old) => old.animation != animation;
}

/// The open folder, over the list.
class _FolderCard extends StatefulWidget {
  const _FolderCard({
    super.key,
    required this.launcher,
    required this.name,
    required this.editing,
    required this.apps,
    required this.onClose,
    required this.onCarry,
    required this.onCarried,
    required this.onTakeOut,
    required this.onMove,
  });

  static const Duration opening = Duration(milliseconds: 130);
  static const Duration closing = Duration(milliseconds: 100);

  final LauncherContext launcher;
  final TextEditingController name;
  final bool editing;
  final List<LauncherApplication> apps;
  final VoidCallback onClose;
  final void Function(String app, Offset at) onCarry;
  final VoidCallback onCarried;
  final ValueChanged<String> onTakeOut;
  final void Function(String app, String other) onMove;

  @override
  State<_FolderCard> createState() => _FolderCardState();
}

class _FolderCardState extends State<_FolderCard> {
  static const double _cell = 115;
  final _nameFocus = FocusNode(debugLabel: 'launcher-folder-name');

  /// The dragged one has left the card, and comes out when dropped.
  bool _leaving = false;

  @override
  void dispose() {
    _nameFocus.dispose();
    super.dispose();
  }

  void _setLeaving(bool leaving) {
    if (_leaving != leaving) setState(() => _leaving = leaving);
  }

  Widget _app(LauncherApplication app) {
    Widget tile(bool inviting) => _Tile.application(
      app,
      launcher: widget.launcher,
      inviting: inviting,
      leaves: !widget.editing,
    );
    if (!widget.editing) return tile(false);
    return _Movable(
      key: ValueKey(app.id),
      app: app.id,
      onMoved: (at) => widget.onCarry(app.id, at),
      onEnd: () {
        widget.onCarried();
        if (mounted) _setLeaving(false);
      },
      onOutside: () => widget.onTakeOut(app.id),
      child: DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != app.id,
        onAcceptWithDetails: (details) => widget.onMove(details.data, app.id),
        builder: (_, candidates, _) => tile(candidates.isNotEmpty),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final colors = context.shellColors;
    final strings = widget.launcher.strings;
    final columns = widget.apps.length.clamp(2, 4);
    final title = theme.text.base.copyWith(
      fontSize: 20,
      height: 1.3,
      color: colors.textPrimary,
    );
    final card = Container(
      width: columns * _cell + 32,
      constraints: const BoxConstraints(maxHeight: 520),
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.shadowSoft,
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.editing)
            EditableText(
              controller: widget.name,
              focusNode: _nameFocus,
              mouseCursor: widget.launcher.textCursor,
              textAlign: TextAlign.center,
              style: title,
              cursorColor: theme.accentPalette.primary,
              backgroundCursorColor: colors.textSecondary,
              selectionColor: theme.accentPalette.selection,
              inputFormatters: _SearchField._noControls,
              onSubmitted: (_) => widget.onClose(),
            )
          else
            Text(
              widget.name.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: title,
            ),
          if (widget.editing) ...[
            const SizedBox(height: 12),
            _Hint(strings.folderDragHint),
          ],
          const SizedBox(height: 14),
          Flexible(
            child: SingleChildScrollView(
              child: Wrap(
                children: [
                  for (final app in widget.apps)
                    SizedBox(
                      width: _cell,
                      height: _Metrics.row - 12,
                      child: _app(app),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          onSecondaryTap: widget.onClose,
          child: ColoredBox(color: Colors.black.withValues(alpha: 0.32)),
        ),
        Center(
          child: ScaleTransition(
            scale: Tween(
              begin: 0.95,
              end: 1.0,
            ).animate(_FolderGrowth.of(context)),
            child: DragTarget<String>(
              onMove: (_) => _setLeaving(false),
              onLeave: (_) => _setLeaving(true),
              onAcceptWithDetails: (_) {},
              builder: (_, _, _) => AnimatedOpacity(
                opacity: _leaving ? 0.4 : 1,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 50),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: card,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
