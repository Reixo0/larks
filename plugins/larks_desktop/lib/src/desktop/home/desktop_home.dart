import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_clock_ui/clock_face.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellOutputWallpaper;
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/services.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/taskbar.dart' show normalizedAppId;
import 'package:larks_flutter_sdk/tokens.dart';

import '../../core/motion/android_motion.dart';
import '../../launcher/android_widgets.dart';
import '../../launcher/launcher_tones.dart';
import '../../launcher/widgets/home_android_widget.dart';
import '../../phone/theme/phone_scheme.dart';
import '../desktop_menu.dart';
import 'desk_carried.dart';
import 'desk_file_icon.dart';
import 'desk_folder.dart';
import 'desk_items.dart';
import 'desk_items_controller.dart';
import 'desk_outlines.dart';
import 'desk_widget_picker.dart';

/// The icons, folders and widgets on a monitor's desktop, under its windows.
class DesktopHome extends ConsumerStatefulWidget {
  const DesktopHome({
    super.key,
    required this.output,
    required this.workArea,
    required this.hidden,
    required this.services,
  });

  final DisplayOutput output;
  final Rect workArea;

  /// The overview or the lock screen is over it.
  final bool hidden;
  final ShellServices services;

  @override
  ConsumerState<DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends ConsumerState<DesktopHome>
    with SingleTickerProviderStateMixin {
  /// Kept clear for the taskbar, shown or hidden: nothing moves with it.
  static const double _bar = 70;

  late final AndroidWidgets _widgets = ref.read(androidWidgetsProvider);

  /// The item under the pointer's button, and how far it went.
  String? _dragged;
  Offset _moved = Offset.zero;

  /// The item gliding to its place after a drag, still without its name.
  String? _settling;

  /// The widget whose frame is shown.
  String? _framed;

  /// The icons and folders marked by drawing a rectangle over them.
  Set<String> _selected = const {};
  Offset? _markFrom;
  Offset? _markTo;

  /// The open folder; [_growth] is how far, and it stays until it is back in
  /// its icon and nothing is dragged out of it.
  String? _folder;
  bool _naming = false;
  static const _folderCurve = Cubic(0.3, 0.3, 0.4, 0.8);
  late final _growth = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  )..addStatusListener(_grown);
  late final _grow = CurvedAnimation(
    parent: _growth,
    curve: _folderCurve,
    reverseCurve: _folderCurve.flipped,
  );

  /// The desktop dims and steps back behind the folder, slower than that
  /// grows; all these times and curves are measured on CapivaOS.
  late final _dimming = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );
  late final _dim = CurvedAnimation(
    parent: _dimming,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  final _name = TextEditingController();

  /// The application dragged out of the folder: where the pointer is, and
  /// whether it has left the folder.
  ({String appId, Offset at, bool out})? _taken;

  /// Closes the folder that an application was dragged out of.
  Timer? _leaving;

  final _keys = FocusScopeNode(debugLabel: 'desktop-home');
  StreamSubscription<LarksShellActionEvent>? _presses;

  @override
  void initState() {
    super.initState();
    _widgets.deskVisible = !widget.hidden;
    // A click in a window is a click beside the folder and the selection.
    _presses = ref.read(larksBridgeProvider).shellActions.listen((event) {
      if (event.action == LarksShellAction.clientPointerPressed) _putAway();
    });
  }

  @override
  void didUpdateWidget(DesktopHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    _widgets.deskVisible = !widget.hidden;
    if (widget.hidden && !oldWidget.hidden) {
      _saveName();
      _dragged = null;
      _framed = null;
      _markFrom = null;
      _selected = const {};
      _taken = null;
      _folder = null;
      _growth.value = 0;
      _dimming.value = 0;
      _settling = null;
      _keys.unfocus();
    }
  }

  @override
  void dispose() {
    _leaving?.cancel();
    _widgets.deskVisible = false;
    unawaited(_presses?.cancel());
    _grow.dispose();
    _dim.dispose();
    _dimming.dispose();
    _growth.dispose();
    _name.dispose();
    _keys.dispose();
    super.dispose();
  }

  void _grown(AnimationStatus status) {
    if (status.isDismissed && _taken == null && _folder != null && mounted) {
      setState(() => _folder = null);
    }
  }

  void _openFolder(DeskItem item, {bool naming = false}) {
    setState(() {
      _folder = item.id;
      _naming = naming && !ref.read(deskItemsProvider).locked;
      _taken = null;
      _framed = null;
      _selected = const {};
      _name.text = item.name;
    });
    _keys.requestFocus();
    if (MediaQuery.disableAnimationsOf(context)) {
      _growth.value = _dimming.value = 1;
    } else {
      _growth.forward(from: 0);
      _dimming.forward();
    }
  }

  void _saveName() {
    final id = _folder;
    if (id == null) return;
    final name = _name.text.trim();
    _desk.change(
      (items) => items.any((item) => item.id == id && item.name != name)
          ? [
              for (final item in items)
                if (item.id == id) item.named(name) else item,
            ]
          : items,
    );
  }

  void _closeFolder() {
    _leaving?.cancel();
    _leaving = null;
    if (_folder == null || _growth.status == AnimationStatus.reverse) return;
    _saveName();
    _keys.unfocus();
    if (MediaQuery.disableAnimationsOf(context)) {
      _growth.value = _dimming.value = 0;
    } else {
      _growth.reverse();
      _dimming.reverse();
    }
  }

  void _putAway() {
    if (!mounted) return;
    _closeFolder();
    if (_selected.isNotEmpty) {
      setState(() => _selected = const {});
      _keys.unfocus();
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _putAway();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.delete &&
        _folder == null &&
        _selected.isNotEmpty) {
      final gone = _selected;
      if (!ref.read(deskItemsProvider).locked) {
        _desk.change(
          (items) => [...items.where((item) => !gone.contains(item.id))],
        );
      }
      _putAway();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _mark(Offset to, Iterable<(DeskItem, DeskPlace)> shown, DeskGrid grid) {
    final area = Rect.fromPoints(_markFrom!, to);
    setState(() {
      _markTo = to;
      _selected = {
        for (final (item, place) in shown)
          if ((item.kind == DeskItemKind.app ||
                  item.kind == DeskItemKind.folder ||
                  item.kind == DeskItemKind.file) &&
              area.overlaps(
                Rect.fromCenter(
                  center: grid.rect(place).center,
                  width: _Icon.width,
                  height: _Icon.height,
                ),
              ))
            item.id,
      };
    });
  }

  DeskItems get _desk => ref.read(deskItemsProvider.notifier);
  int get _monitor => widget.output.monitorId;

  LaunchableApplication? _application(String appId) {
    final key = normalizedAppId(appId);
    return ref
        .read(widget.services.applications)
        .where((app) => normalizedAppId(app.appId) == key)
        .firstOrNull;
  }

  void _launch(String appId) {
    final app = _application(appId);
    if (app == null) return;
    unawaited(widget.services.launchApplication(app.id, monitorId: _monitor));
  }

  void _appMenu(String appId, Rect anchor) =>
      widget.services.showApplicationMenu(
        _application(appId)?.id,
        appId: appId,
        anchor: anchor,
        monitorId: _monitor,
      );

  void _open(DeskItem item, Rect anchor) {
    switch (item.kind) {
      case DeskItemKind.app:
        _launch(item.apps.single);
      case DeskItemKind.folder:
        _openFolder(item);
      case DeskItemKind.file:
        ref
            .read(larksBridgeProvider)
            .launchApplication(
              FileSystemEntity.isDirectorySync(item.path)
                  ? ['larks-files', item.path]
                  : ['gio', 'open', item.path],
            );
      case DeskItemKind.trash:
        final folder = trashFolder();
        try {
          folder.createSync(recursive: true);
        } on FileSystemException {
          return;
        }
        ref.read(larksBridgeProvider).launchApplication([
          'larks-files',
          folder.path,
        ]);
      case DeskItemKind.clock || DeskItemKind.widget:
        break;
    }
  }

  void _menu(DeskItem item, Rect anchor) {
    final l10n = context.l10n;
    final locked = ref.read(deskItemsProvider).locked;
    if (item.kind == DeskItemKind.app) {
      return _appMenu(item.apps.single, anchor);
    }
    final adjustable =
        HomeWidget.fromJson(item.widget)?.adjustable == true &&
        !item.id.contains('-');
    final sized =
        item.kind == DeskItemKind.clock || item.kind == DeskItemKind.widget;
    showDesktopMenu(
      ref,
      anchor: anchor,
      groups: [
        [
          if (item.kind == DeskItemKind.folder ||
              item.kind == DeskItemKind.file ||
              item.kind == DeskItemKind.trash)
            DesktopMenuItem(
              icon: Icons.open_in_new_rounded,
              label: l10n.desktopMenuOpen,
              onSelected: () => _open(item, anchor),
            ),
          if (item.kind == DeskItemKind.folder && !locked)
            DesktopMenuItem(
              icon: Icons.edit_outlined,
              label: l10n.deskMenuRename,
              onSelected: () => _openFolder(item, naming: true),
            ),
          if (item.kind == DeskItemKind.trash &&
              (ref.read(trashFullProvider).value ?? false))
            DesktopMenuItem(
              icon: Icons.delete_forever_outlined,
              label: l10n.deskMenuTrashEmpty,
              onSelected: () => _emptyTrash(anchor),
            ),
          if (sized && !locked)
            DesktopMenuItem(
              icon: Icons.open_in_full_rounded,
              label: l10n.homeResizeWidget,
              onSelected: () => setState(() => _framed = item.id),
            ),
          if (adjustable)
            DesktopMenuItem(
              icon: Icons.settings_outlined,
              label: l10n.homeWidgetAdjust,
              onSelected: () => unawaited(
                _widgets.setup(HomeWidget.fromJson(item.widget)!.id),
              ),
            ),
          if (sized && !locked)
            DesktopMenuItem(
              icon: Icons.widgets_outlined,
              label: l10n.deskMenuWidgets,
              onSelected: () => showDeskWidgetPicker(ref),
            ),
          if (!locked)
            DesktopMenuItem(
              icon: Icons.close_rounded,
              label: l10n.deskMenuRemove,
              onSelected: () {
                setState(() => _framed = null);
                _desk.remove(item);
              },
            ),
        ],
      ],
    );
  }

  /// Asks again first: nothing brings the files back. The next frame, since
  /// the first menu is only closing now.
  void _emptyTrash(Rect anchor) {
    final asked = Stopwatch()..start();
    final l10n = context.l10n;
    Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      showDesktopMenu(
        ref,
        anchor: anchor,
        groups: [
          [
            DesktopMenuItem(
              icon: Icons.close_rounded,
              label: l10n.commonCancel,
              onSelected: () {},
            ),
            DesktopMenuItem(
              icon: Icons.delete_forever_outlined,
              label: l10n.deskTrashConfirm,
              onSelected: () {
                // The second click of a double click must not count.
                if (asked.elapsedMilliseconds < 700) return;
                unawaited(
                  Process.run('gio', const [
                    'trash',
                    '--empty',
                  ]).then((_) {}, onError: (Object _) {}),
                );
              },
            ),
          ],
        ],
      );
    });
  }

  DeskPlace _target(DeskGrid grid, DeskPlace from) => grid.near(
    grid.rect(from).topLeft + _moved,
    columns: from.columns,
    rows: from.rows,
  );

  void _letGo() => setState(() {
    if (_moved != Offset.zero && !MediaQuery.disableAnimationsOf(context)) {
      _settling = _dragged;
    }
    _dragged = null;
  });

  void _drop(DeskGrid grid, DeskItem item, DeskPlace from) {
    final to = _target(grid, from);
    _letGo();
    if (to == from) return;
    _desk.change((items) => deskDropped(items, grid.cells, item.id, to));
  }

  void _carry(Offset at, Rect panel) {
    final taken = _taken;
    if (taken == null) return;
    // The folder waits a moment before it closes, and stays when the
    // application comes back in time.
    final out = _growth.status != AnimationStatus.completed && taken.out
        ? true
        : !panel.contains(at);
    setState(() => _taken = (appId: taken.appId, at: at, out: out));
    if (!out) {
      _leaving?.cancel();
      _leaving = null;
    } else {
      _leaving ??= Timer(const Duration(milliseconds: 400), _closeFolder);
    }
  }

  void _dropTaken(DeskGrid grid) {
    final taken = _taken;
    final folder = _folder;
    _leaving?.cancel();
    _leaving = null;
    if (taken == null || folder == null) return;
    setState(() {
      _taken = null;
      if (_growth.isDismissed) _folder = null;
    });
    if (!taken.out) return;
    _closeFolder();
    _desk.change(
      (items) => deskTakenOut(
        items,
        grid.cells,
        folder,
        taken.appId,
        _desk.under(taken.at),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final output = widget.output.logicalRect;
    final grid = DeskGrid.of(
      Rect.fromLTRB(
        output.left + 10,
        math.max(output.top, widget.workArea.top) + 14,
        output.right - 10,
        output.bottom - _bar,
      ),
    );
    _desk.grid = grid;
    ref.listen(deskFolderRequestProvider, (_, request) {
      if (request == null) return;
      ref.read(deskFolderRequestProvider.notifier).done();
      final item = ref
          .read(deskItemsProvider)
          .items
          .where((item) => item.id == request.id)
          .firstOrNull;
      if (item != null && !widget.hidden) {
        _openFolder(item, naming: request.naming);
      }
    });
    final state = ref.watch(deskItemsProvider);
    // Installed or removed applications come and go here too.
    final applications = {
      for (final app in ref.watch(widget.services.applications))
        normalizedAppId(app.appId): app.name,
    };
    final places = deskPlaces(state.items, grid.cells);
    _noticeJoining(state.items);
    final shown = [
      for (final item in state.items)
        if (places[item.id] case final place?)
          if (item.kind != DeskItemKind.app ||
              applications.containsKey(normalizedAppId(item.apps.single)))
            (item, place),
    ]..sort((a, b) => _order(a.$1).compareTo(_order(b.$1)));
    final dragged = shown.where((entry) => entry.$1.id == _dragged).firstOrNull;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final folder = shown.where((entry) => entry.$1.id == _folder).firstOrNull;
    final landing = _landing(grid, dragged, state.items, places);
    final still = widget.hidden || (folder == null && _selected.isEmpty);
    final icons = Stack(
      children: [
        if (landing != null)
          DeskOutlines(targets: landing.targets)
        else
          const DeskOutlines(targets: {}),
        for (final (item, place) in shown)
          AnimatedPositioned.fromRect(
            key: ValueKey(item.id),
            rect: grid
                .rect(place)
                .shift(item.id == _dragged ? _moved : Offset.zero),
            duration: item.id == _dragged || reduced
                ? Duration.zero
                : Duration(milliseconds: item.id == _settling ? 120 : 200),
            curve: item.id == _settling
                ? Curves.easeOutQuad
                : Curves.easeOutCubic,
            onEnd: () {
              if (item.id == _settling) setState(() => _settling = null);
            },
            child: _Icon.reach(
              item.kind,
              _Movable(
                enabled: !state.locked,
                onStart: () => setState(() {
                  _dragged = item.id;
                  _settling = null;
                  _framed = null;
                  _moved = Offset.zero;
                  if (!_selected.contains(item.id)) _selected = const {};
                }),
                onMove: (moved) => setState(() => _moved = moved),
                onEnd: () => _drop(grid, item, place),
                onCancel: _letGo,
                // From the icon itself, over its name.
                onMenu: (anchor) => _menu(item, switch (item.kind) {
                  DeskItemKind.clock || DeskItemKind.widget => anchor,
                  _ => _Icon.pictureIn(anchor).inflate(9),
                }),
                onTap:
                    item.kind == DeskItemKind.clock ||
                        item.kind == DeskItemKind.widget
                    ? null
                    : (anchor) {
                        _putAway();
                        _open(item, anchor);
                      },
                child: _face(
                  item,
                  applications,
                  inviting: landing?.onto == item.id,
                ),
              ),
            ),
          ),
        if (_framed != null && dragged == null)
          for (final (item, place) in shown)
            if (item.id == _framed)
              _DeskAndroidResizeFrame(
                key: ValueKey('frame:${item.id}'),
                grid: grid,
                place: place,
                least: _limits(item).$1,
                most: _limits(item).$2,
                others: [
                  for (final MapEntry(:key, :value) in places.entries)
                    if (key != item.id) value,
                ],
                adjustable:
                    HomeWidget.fromJson(item.widget)?.adjustable == true &&
                    !item.id.contains('-'),
                onAdjust: () {
                  final id = HomeWidget.fromJson(item.widget)?.id;
                  if (id != null) unawaited(_widgets.setup(id));
                },
                onResize: (place) => _desk.change(
                  (items) => [
                    for (final other in items)
                      if (other.id == item.id) other.at(place) else other,
                  ],
                ),
              ),
      ],
    );
    final marking = switch ((_markFrom, _markTo)) {
      (final from?, final to?) => Rect.fromPoints(from, to).intersect(output),
      _ => null,
    };
    final accent = phoneSchemeOf(context).primaryFixedDim;
    return Positioned.fill(
      child: ShellInputRegion(
        debugLabel: 'desktop-home',
        active: !still,
        pointerPolicy: ShellPointerPolicy.none,
        keyboardPolicy: ShellKeyboardPolicy.capture,
        observeClientPointerPresses: true,
        child: IgnorePointer(
          ignoring: widget.hidden,
          child: AnimatedOpacity(
            opacity: widget.hidden ? 0 : 1,
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 200),
            child: FocusScope(
              node: _keys,
              onKeyEvent: _key,
              child: Stack(
                children: [
                  Positioned.fromRect(
                    rect: output,
                    child: GestureDetector(
                      // The desktop's menu under it still gets its clicks.
                      behavior: HitTestBehavior.translucent,
                      onTap: _putAway,
                      onPanStart: (details) {
                        _putAway();
                        setState(() {
                          _framed = null;
                          _markFrom = _markTo = details.globalPosition;
                        });
                      },
                      onPanUpdate: (details) {
                        if (_markFrom != null) {
                          _mark(details.globalPosition, shown, grid);
                        }
                      },
                      onPanEnd: (_) => _marked(),
                      onPanCancel: _marked,
                    ),
                  ),
                  if (_framed != null)
                    Positioned.fill(
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: (_) => setState(() => _framed = null),
                      ),
                    ),
                  // The wallpaper steps back too: a copy over the real one,
                  // which stays in the sliver around it.
                  Positioned.fromRect(
                    rect: output,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _dim,
                        builder: (context, child) => _dimming.isDismissed
                            ? const SizedBox.shrink()
                            : Transform.scale(
                                scale: 1 - 0.01 * _dim.value,
                                child: child,
                              ),
                        child: ShellOutputWallpaper(output: widget.output),
                      ),
                    ),
                  ),
                  // The desktop steps back a little behind an open folder.
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _dim,
                      builder: (context, child) => Transform.scale(
                        scale: 1 - 0.02 * _dim.value,
                        origin:
                            output.center -
                            (Offset.zero & MediaQuery.sizeOf(context)).center,
                        child: child,
                      ),
                      child: icons,
                    ),
                  ),
                  if (marking != null)
                    Positioned.fromRect(
                      rect: marking,
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: accent.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                  Positioned.fromRect(
                    rect: output,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _dim,
                        builder: (context, _) => _dimming.isDismissed
                            ? const SizedBox.shrink()
                            : ColoredBox(
                                color: Colors.black.withValues(
                                  alpha: 0.193 * _dim.value,
                                ),
                              ),
                      ),
                    ),
                  ),
                  if (folder case (final item, final place))
                    ..._openedFolder(
                      item,
                      grid,
                      place,
                      output,
                      applications,
                      state.locked,
                    ),
                  if (_taken case final taken?)
                    Positioned.fromRect(
                      rect: Rect.fromCenter(
                        center: taken.at,
                        width: DeskFolderIcon.size,
                        height: DeskFolderIcon.size,
                      ),
                      child: IgnorePointer(
                        child: widget.services.buildApplicationIcon(
                          context,
                          taken.appId,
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

  void _marked() {
    if (_markFrom == null) return;
    setState(() => _markFrom = _markTo = null);
    if (_selected.isNotEmpty) _keys.requestFocus();
  }

  List<Widget> _openedFolder(
    DeskItem item,
    DeskGrid grid,
    DeskPlace place,
    Rect output,
    Map<String, String> names,
    bool locked,
  ) {
    final from = _Icon.pictureIn(grid.rect(place));
    final apps = [
      for (final appId in item.apps)
        if (names[normalizedAppId(appId)] case final name?)
          (appId: appId, name: name),
    ];
    final panel = DeskFolderPanel.placed(from, output, apps.length);
    return [
      Positioned.fromRect(
        rect: output,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _closeFolder,
          onSecondaryTap: _closeFolder,
          onPanStart: (_) => _closeFolder(),
        ),
      ),
      Positioned.fill(
        child: AnimatedBuilder(
          animation: _growth,
          // Back in its icon, while an application of it is still dragged.
          builder: (context, child) => Opacity(
            opacity: _growth.isDismissed && (_taken?.out ?? false) ? 0 : 1,
            child: child,
          ),
          child: DeskFolderPanel(
            from: from,
            output: output,
            growth: _grow,
            apps: apps,
            name: _name,
            naming: _naming,
            taken: _taken?.appId,
            locked: locked,
            buildIcon: widget.services.buildApplicationIcon,
            onOpen: (appId) {
              _closeFolder();
              _launch(appId);
            },
            onMenu: _appMenu,
            onNamed: () {
              _saveName();
              _keys.requestFocus();
            },
            onTake: (appId, at) =>
                setState(() => _taken = (appId: appId, at: at, out: false)),
            onCarry: (at) => _carry(at, panel),
            onDrop: () => _dropTaken(grid),
            onKeep: () {
              _leaving?.cancel();
              _leaving = null;
              setState(() {
                _taken = null;
                if (_growth.isDismissed) _folder = null;
              });
            },
          ),
        ),
      ),
    ];
  }

  /// The one dragged is over the others.
  int _order(DeskItem item) => item.id == _dragged ? 1 : 0;

  (DeskCells, DeskCells) _limits(DeskItem item) {
    final widget = HomeWidget.fromJson(item.widget);
    return widget == null
        ? ((columns: 2, rows: 2), (columns: 6, rows: 5))
        : (
            (columns: widget.minColSpan, rows: widget.minRowSpan),
            (columns: widget.maxColSpan, rows: widget.maxRowSpan),
          );
  }

  /// Where what is dragged would land, or what it would go in with; null
  /// while nothing is.
  ({Set<Rect> targets, String? onto})? _landing(
    DeskGrid grid,
    (DeskItem, DeskPlace)? dragged,
    List<DeskItem> items,
    Map<String, DeskPlace> places,
  ) {
    final DeskItem item;
    final DeskPlace to;
    if (dragged case (final moving, final from)) {
      item = moving;
      to = _target(grid, from);
    } else if (_taken case final taken? when taken.out) {
      item = DeskItem.app(taken.appId);
      to = _desk.under(taken.at);
    } else if (ref.watch(deskCarriedProvider) case final carried?
        when carried.out && grid.area.contains(carried.at)) {
      item = carried.items.first;
      to = _desk.under(carried.at);
    } else {
      return null;
    }
    final drop = deskDrop([...items, item], places, item.id, to);
    Rect outline(DeskPlace place) => place.columns == 1 && place.rows == 1
        ? Rect.fromCenter(
            center: grid.rect(place).center,
            width: DeskOutlines.single.width,
            height: DeskOutlines.single.height,
          )
        : grid.rect(place).deflate(6);
    return (
      targets: drop.allowed && drop.onto == null ? {outline(to)} : const {},
      onto: drop.onto,
    );
  }

  /// The applications each folder held, and which joined it just now: only
  /// those shrink into its icon.
  final _held = <String, Set<String>>{};
  final _joined = <String, ({Set<String> apps, Stopwatch since})>{};
  bool _heldKnown = false;

  /// The last application of a folder that just went: it grows out of its
  /// small place there.
  final _left = <String, Stopwatch>{};

  void _noticeJoining(List<DeskItem> items) {
    final folders = {
      for (final item in items)
        if (item.kind == DeskItemKind.folder) item.id: item.apps.toSet(),
    };
    if (_heldKnown) {
      for (final MapEntry(key: id, value: apps) in folders.entries) {
        final fresh = apps.difference(_held[id] ?? const {});
        if (fresh.isNotEmpty) {
          _joined[id] = (apps: fresh, since: Stopwatch()..start());
        }
      }
      final gone = {
        for (final MapEntry(key: id, value: apps) in _held.entries)
          if (!folders.containsKey(id)) ...apps,
      };
      _left.removeWhere((_, since) => since.elapsedMilliseconds > 400);
      for (final item in items) {
        if (item.kind == DeskItemKind.app &&
            item.id != _settling &&
            gone.contains(item.apps.single)) {
          _left[item.id] = Stopwatch()..start();
        }
      }
    }
    _heldKnown = true;
    _held
      ..clear()
      ..addAll(folders);
  }

  bool _leftAlone(DeskItem item) =>
      (_left[item.id]?.elapsedMilliseconds ?? 400) < 200;

  Set<String> _joining(DeskItem item) => switch (_joined[item.id]) {
    final joined? when joined.since.elapsedMilliseconds < 200 => joined.apps,
    _ => const {},
  };

  Widget _face(
    DeskItem item,
    Map<String, String> names, {
    required bool inviting,
  }) {
    final dragged = item.id == _dragged || item.id == _settling;
    final selected = _selected.contains(item.id);
    switch (item.kind) {
      case DeskItemKind.app:
        final appId = item.apps.single;
        return _Icon(
          name: names[normalizedAppId(appId)] ?? '',
          held: dragged,
          selected: selected,
          fresh: _leftAlone(item),
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              DeskFolderPlate(inviting: inviting, folder: false),
              DeskLeftAlone(
                fresh: _leftAlone(item),
                child: widget.services.buildApplicationIcon(context, appId),
              ),
            ],
          ),
        );
      case DeskItemKind.folder:
        final icon = _Icon(
          name: item.name,
          held: dragged,
          selected: selected,
          child: DeskFolderIcon(
            apps: [
              for (final appId in item.apps)
                if (names.containsKey(normalizedAppId(appId)) &&
                    !(item.id == _folder &&
                        appId == _taken?.appId &&
                        _taken!.out))
                  appId,
            ],
            joining: _joining(item),
            buildIcon: widget.services.buildApplicationIcon,
            inviting: inviting,
          ),
        );
        // The open folder stands for it.
        return AnimatedBuilder(
          animation: _growth,
          builder: (context, child) => Opacity(
            opacity: item.id != _folder || _growth.isDismissed ? 1 : 0,
            child: child,
          ),
          child: icon,
        );
      case DeskItemKind.file:
        return _Icon(
          name: item.name,
          held: dragged,
          selected: selected,
          child: DeskFileIcon(path: item.path),
        );
      case DeskItemKind.trash:
        return Consumer(
          builder: (context, ref, _) => _Icon(
            name: context.l10n.deskTrash,
            held: dragged,
            child: Icon(
              ref.watch(trashFullProvider).value ?? false
                  ? Icons.delete_rounded
                  : Icons.delete_outline_rounded,
              size: 44,
              color: Colors.white,
              shadows: _shadows,
            ),
          ),
        );
      case DeskItemKind.clock:
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 30, 12, 66),
          child: Consumer(
            builder: (context, ref, _) =>
                HomeClockWidget(clock: ref.watch(homeClockProvider)),
          ),
        );
      case DeskItemKind.widget:
        final widget = HomeWidget.fromJson(item.widget);
        return Padding(
          padding: const EdgeInsets.all(6),
          child: HomeAndroidWidget(
            widget: widget ?? _pending(item),
            onDesk: true,
          ),
        );
    }
  }

  HomeWidget _pending(DeskItem item) => HomeWidget(
    // Any id below zero shows the provider's preview.
    id: -1,
    provider: item.widget?['provider'] as String? ?? '',
    label: item.widget?['label'] as String? ?? '',
  );
}

const _shadows = [Shadow(color: Color(0x99000000), blurRadius: 4)];

/// An icon with its name, as Launcher3 draws them on its desktop.
class _Icon extends StatefulWidget {
  const _Icon({
    required this.name,
    required this.child,
    this.held = false,
    this.selected = false,
    this.fresh = false,
  });

  static const double width = 107;
  static const double height = 102;

  /// An icon answers from its own top down to its name, as on CapivaOS, not
  /// in its whole cell.
  static Widget reach(DeskItemKind kind, Widget child) => switch (kind) {
    DeskItemKind.clock || DeskItemKind.widget => child,
    _ => Center(
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRect(
          clipper: const _IconReach(),
          clipBehavior: Clip.none,
          child: child,
        ),
      ),
    ),
  };

  /// Where the icon itself is in the [cell].
  static Rect pictureIn(Rect cell) => Rect.fromCenter(
    center: cell.center.translate(0, 40 - height / 2),
    width: DeskFolderIcon.size,
    height: DeskFolderIcon.size,
  );

  final String name;

  /// Dragged: without its name.
  final bool held;
  final bool selected;

  /// It comes out of a folder: its name follows when it is there.
  final bool fresh;
  final Widget child;

  @override
  State<_Icon> createState() => _IconState();
}

class _IconState extends State<_Icon> {
  bool _hovered = false;
  bool _pressed = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final accent = phoneSchemeOf(context).primaryFixedDim;
    return Semantics(
      button: true,
      label: widget.name,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          onPointerDown: (_) => _press(true),
          onPointerUp: (_) => _press(false),
          onPointerCancel: (_) => _press(false),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              width: _Icon.width,
              height: _Icon.height,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: widget.selected ? 0.36 : 0),
                borderRadius: BorderRadius.circular(20),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  width: 2,
                  color: accent.withValues(alpha: widget.selected ? 1 : 0),
                ),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 18),
                  SizedBox.square(
                    dimension: DeskFolderIcon.size,
                    // Launcher3's hover: the icon itself, a tenth larger, and
                    // back to its own size while it is pressed.
                    child: AnimatedScale(
                      scale: _hovered && !_pressed && !widget.held ? 1.1 : 1,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      curve: const Cubic(0.05, 0.7, 0.1, 1),
                      child: widget.child,
                    ),
                  ),
                  const SizedBox(height: 9),
                  if (!widget.held)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: widget.fresh ? 0 : 1, end: 1),
                        duration: DeskLeftAlone.time(context),
                        curve: const Interval(0.8, 1),
                        builder: (context, shown, child) =>
                            Opacity(opacity: shown, child: child),
                        child: Text(
                          widget.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: context.shellTheme.text.base.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                            shadows: _shadows,
                          ),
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

class _IconReach extends CustomClipper<Rect> {
  const _IconReach();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, 16, size.width, size.height);

  @override
  bool shouldReclip(_IconReach oldClipper) => false;
}

/// Click, right click and dragging, for any item.
class _Movable extends StatelessWidget {
  const _Movable({
    required this.enabled,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
    required this.onCancel,
    required this.onMenu,
    required this.onTap,
    required this.child,
  });

  final bool enabled;
  final VoidCallback onStart;
  final ValueChanged<Offset> onMove;
  final VoidCallback onEnd;
  final VoidCallback onCancel;
  final ValueChanged<Rect> onMenu;
  final ValueChanged<Rect>? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Rect rect() {
      final box = context.findRenderObject()! as RenderBox;
      return box.localToGlobal(Offset.zero) & box.size;
    }

    final tap = onTap;
    return DeskHold(
      onHold: () => onMenu(rect()),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: tap == null ? null : (_) => DeskHold.pressed(),
        onTap: tap == null
            ? null
            : () {
                if (!DeskHold.held) tap(rect());
              },
        onSecondaryTap: () => onMenu(rect()),
        onPanStart: enabled
            ? (details) {
                _start = details.globalPosition;
                onStart();
              }
            : null,
        onPanUpdate: enabled
            ? (details) => onMove(details.globalPosition - _start)
            : null,
        onPanEnd: enabled ? (_) => onEnd() : null,
        onPanCancel: enabled ? onCancel : null,
        child: child,
      ),
    );
  }

  /// One pointer drags at a time.
  static Offset _start = Offset.zero;
}

/// Android Launcher3-style widget resize frame (AppWidgetResizeFrame) for the
/// monitor desktop: 24 px rounded accent outline, 16 px circular edge handles
/// that fade the other handles while one is dragged, translucent target-cell
/// preview beneath a live-tracking border, and 150 ms snap-back on release.
class _DeskAndroidResizeFrame extends StatefulWidget {
  const _DeskAndroidResizeFrame({
    super.key,
    required this.grid,
    required this.place,
    required this.least,
    required this.most,
    required this.others,
    required this.adjustable,
    required this.onAdjust,
    required this.onResize,
  });

  final DeskGrid grid;
  final DeskPlace place;
  final DeskCells least;
  final DeskCells most;
  final List<DeskPlace> others;
  final bool adjustable;
  final VoidCallback onAdjust;
  final ValueChanged<DeskPlace> onResize;

  static const double _handleExtent = 48;
  static const double _dotSize = 16;
  static const double _strokeWidth = 2;
  static const double _radius = 24;

  @override
  State<_DeskAndroidResizeFrame> createState() =>
      _DeskAndroidResizeFrameState();
}

class _DeskAndroidResizeFrameState extends State<_DeskAndroidResizeFrame>
    with TickerProviderStateMixin {
  late final _settle = AnimationController(
    vsync: this,
    duration: androidDuration(150),
    value: 1,
  );
  late final _appear = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();
  late final _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );
  late final _appearOpacity = _appear.drive(CurveTween(curve: Curves.easeOut));
  late final _fillOpacity = _fill.drive(CurveTween(curve: Curves.easeOut));
  late final _others = CurvedAnimation(
    parent: _settle,
    curve: AndroidInterpolators.accelerateDecelerate,
  );

  Alignment? _heldSide;
  DeskPlace? _from;
  Offset _moved = Offset.zero;
  Rect? _liveRect;
  Rect? _releasedRect;

  @override
  void dispose() {
    _others.dispose();
    _settle.dispose();
    _appear.dispose();
    _fill.dispose();
    super.dispose();
  }

  Rect _draggedRect(Alignment side, Rect base) {
    final area = widget.grid.area;
    final cell = widget.grid.cell;
    final minW = widget.least.columns * cell.width;
    final maxW = widget.most.columns * cell.width;
    final minH = widget.least.rows * cell.height;
    final maxH = widget.most.rows * cell.height;
    var left = base.left;
    var top = base.top;
    var right = base.right;
    var bottom = base.bottom;
    if (side.x < 0) {
      left = (base.left + _moved.dx).clamp(
        math.max(area.left, base.right - maxW),
        base.right - minW,
      );
    } else if (side.x > 0) {
      right = (base.right + _moved.dx).clamp(
        base.left + minW,
        math.min(area.right, base.left + maxW),
      );
    }
    if (side.y < 0) {
      top = (base.top + _moved.dy).clamp(
        math.max(area.top, base.bottom - maxH),
        base.bottom - minH,
      );
    } else if (side.y > 0) {
      bottom = (base.bottom + _moved.dy).clamp(
        base.top + minH,
        math.min(area.bottom, base.top + maxH),
      );
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  void _begin(Alignment side) {
    setState(() {
      _heldSide = side;
      _from = widget.place;
      _moved = Offset.zero;
      _liveRect = widget.grid.rect(widget.place);
      _releasedRect = null;
    });
    _settle.value = 0;
    _fill.forward();
  }

  void _drag(Alignment side, Offset delta) {
    if (_from == null) return;
    _moved += delta;
    final base = widget.grid.rect(_from!);
    final live = _draggedRect(side, base);
    setState(() => _liveRect = live);
    final cell = widget.grid.cell;
    final columns = (_moved.dx / cell.width).round();
    final rows = (_moved.dy / cell.height).round();
    final place = deskResized(
      _from!,
      left: side.x < 0 ? columns : 0,
      right: side.x > 0 ? columns : 0,
      top: side.y < 0 ? rows : 0,
      bottom: side.y > 0 ? rows : 0,
      least: widget.least,
      most: widget.most,
      cells: widget.grid.cells,
      others: widget.others,
    );
    if (place != null && place != widget.place) widget.onResize(place);
  }

  void _end() {
    setState(() {
      _releasedRect = _liveRect;
      _liveRect = null;
      _heldSide = null;
      _from = null;
      _moved = Offset.zero;
    });
    _settle.forward(from: 0);
    _fill.reverse();
  }

  Widget _handle(Alignment side, Rect frame, Color accent) {
    final center = switch (side) {
      Alignment.centerLeft => frame.centerLeft,
      Alignment.centerRight => frame.centerRight,
      Alignment.topCenter => frame.topCenter,
      _ => frame.bottomCenter,
    };
    return Positioned.fromRect(
      rect: Rect.fromCenter(
        center: center,
        width: _DeskAndroidResizeFrame._handleExtent,
        height: _DeskAndroidResizeFrame._handleExtent,
      ),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: MouseRegion(
          cursor: side.x == 0
              ? SystemMouseCursors.resizeUpDown
              : SystemMouseCursors.resizeLeftRight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => _begin(side),
            onPanUpdate: (details) => _drag(side, details.delta),
            onPanEnd: (_) => _end(),
            onPanCancel: _end,
            child: Semantics(
              label: context.l10n.homeResizeWidget,
              child: Center(
                child: FadeTransition(
                  opacity: side == _heldSide
                      ? kAlwaysCompleteAnimation
                      : _others,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(
                      dimension: _DeskAndroidResizeFrame._dotSize,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _adjustButton(Rect frame) {
    final tones = LauncherTones.of(context);
    const size = 36.0;
    return Positioned(
      left: frame.right - size - 12,
      top: frame.bottom - size - 12,
      width: size,
      height: size,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: Semantics(
          button: true,
          label: context.l10n.homeWidgetAdjust,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onAdjust,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tones.pickerButton,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.edit_outlined,
                color: tones.pickerButtonText,
                size: size - 12,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = LauncherTones.of(context).workspaceAccent;
    final across = widget.least.columns < widget.most.columns;
    final down = widget.least.rows < widget.most.rows;
    final span = widget.grid.rect(widget.place);
    return Positioned.fill(
      child: FadeTransition(
        opacity: _appearOpacity,
        child: AnimatedBuilder(
          animation: _settle,
          builder: (context, _) {
            final frame = _liveRect != null
                ? _liveRect!
                : _releasedRect != null && _settle.isAnimating
                ? Rect.lerp(
                    _releasedRect!,
                    span,
                    Curves.easeOutCubic.transform(_settle.value),
                  )!
                : span;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedPositioned.fromRect(
                  rect: span,
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutCubic,
                  child: IgnorePointer(
                    child: FadeTransition(
                      opacity: _fillOpacity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: ShellMediaColors.lightForeground.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(
                            _DeskAndroidResizeFrame._radius,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: frame,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          _DeskAndroidResizeFrame._radius,
                        ),
                        border: Border.all(
                          color: accent,
                          width: _DeskAndroidResizeFrame._strokeWidth,
                          strokeAlign: BorderSide.strokeAlignCenter,
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.adjustable) _adjustButton(frame),
                if (across) ...[
                  _handle(Alignment.centerLeft, frame, accent),
                  _handle(Alignment.centerRight, frame, accent),
                ],
                if (down) ...[
                  _handle(Alignment.topCenter, frame, accent),
                  _handle(Alignment.bottomCenter, frame, accent),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
