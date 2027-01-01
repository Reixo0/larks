import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_flutter_sdk/system_services.dart'
    show Haptic, mediaPlaybackProvider, mediaPlayerServiceProvider;
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/rendering.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/wallpaper.dart' show wallpaperAccentProvider;
import 'package:larks_flutter_sdk/state.dart';

import 'android_shortcuts.dart';
import 'android_widget_link.dart';
import 'android_widgets.dart';
import 'glance_cards.dart';
import 'home_back.dart';
import '../core/motion/android_motion.dart';
import '../core/state/flashlight.dart';
import '../core/state/reference_shell_controller.dart';
import '../core/state/reference_shell_presentation.dart';
import '../core/state/reference_shell_profile.dart';
import '../phone/shade/shade_drag_detector.dart';
import '../phone/shade/shade_progress.dart';
import 'home_drag_controller.dart';
import 'home_grid_geometry.dart';
import 'home_grid_moves.dart';
import 'home_icon_locator.dart';
import 'home_interactions.dart';
import 'home_item_menu.dart';
import 'home_launch.dart';
import 'home_pager.dart';
import 'home_picture.dart';
import 'home_popup.dart';
import 'home_popup_layout.dart';
import 'home_resize_controller.dart';
import 'icon_look.dart';
import 'launcher_profile.dart';
import 'launcher_tones.dart';
import 'widget_picker_model.dart';
import 'widgets/home_android_widget.dart';
import 'widgets/home_app_drawer.dart';
import 'widgets/home_backdrop.dart';
import 'widgets/home_dock.dart';
import 'widgets/home_drag_layer.dart';
import 'widgets/home_folder_panel.dart';
import 'widgets/home_spring_loaded.dart';
import 'widgets/home_wallpaper_carousel.dart';
import 'widgets/home_widget_picker.dart';
import 'widgets/home_resize_frame.dart';

/// The mobile home screen: paged apps, folders and widgets over the
/// wallpaper.
class HomeSurface extends ConsumerStatefulWidget {
  const HomeSurface({
    super.key,
    this.active = true,
    this.interactive = true,
    this.contentOpacity,
    required this.turning,
  });

  /// Whether home is part of the visible shell scene. Its laid-out subtree
  /// is retained offstage while inactive, avoiding a cold grid and icon
  /// rebuild on the first frame of a swipe back to home.
  final bool active;

  /// Whether pointer events may reach home. Home can stay visible behind
  /// shell-owned transitions without accepting accidental taps.
  final bool interactive;

  /// Fades icons, widgets and page indicators independently of the backdrop.
  /// The animation updates composited opacity without rebuilding the grid.
  final Animation<double>? contentOpacity;

  /// Set while the pages are between two of them. A pull of the drawer, the
  /// shade or recents does not stop them, as Launcher3's PagedView settles
  /// when a touch is taken from it.
  final ValueNotifier<bool> turning;

  @override
  ConsumerState<HomeSurface> createState() => _HomeSurfaceState();
}

class _HomeSurfaceState extends ConsumerState<HomeSurface>
    with TickerProviderStateMixin
    implements HomeGridHost, HomeInteractions {
  static const double _top = 66;

  /// The dock clears the bottom gesture handle, and sideways, the screen's
  /// right edge.
  static const double _dockBottom = 56;
  static const double _dockSide = 12;

  /// Where the pages go: above the dock, or beside it when sideways.
  static EdgeInsets _contentPadding({required bool sideways}) => sideways
      ? EdgeInsets.fromLTRB(
          0,
          _top,
          _dockSide + HomeDockGeometry.thickness + 4,
          4,
        )
      : EdgeInsets.fromLTRB(
          0,
          _top,
          0,
          _dockBottom + HomeDockGeometry.thickness + 14,
        );

  /// A held icon's menu gives way to a drag past this distance.
  static const double _menuSlop = 14;

  /// A held icon lifts first; its menu follows if the finger stays put, so
  /// starting a drag never flashes it.
  static const Duration _menuDelay = Duration.zero;

  /// How long the menu of an Android app not asked about before waits for
  /// its shortcuts, so that it opens at its full height.
  static const Duration _shortcutWait = Duration(milliseconds: 150);

  /// Launcher3 `AbstractStateChangeTouchController`: commits at
  /// `SUCCESS_TRANSITION_PROGRESS = 0.5`, or on a fling faster than
  /// `base_swift_detector_fling_release_velocity = 1000 dp/s`.
  static const double _drawerFlingDp = 1000;
  static const double _drawerTravel = 0.5;

  /// A widget held in its resize frame starts moving past this distance.
  static const double _widgetDragSlop = 28;

  final _pages = PageController();
  final _viewportKey = GlobalKey();
  final _surfaceKey = GlobalKey();
  final _dockKey = GlobalKey();
  final _menuKey = GlobalKey();
  late final _drawer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  late final _drawerOrPages = Listenable.merge([_drawer, widget.turning]);
  late final _homeMotion = Listenable.merge([_drawerOrPages, _picker]);
  bool _moving = false;

  /// The drawer opens at its search, once.
  bool _searchInDrawer = false;

  /// Before the frame that takes home's picture for the drawer, so that the
  /// icon an app was flying to is in it.
  void _homeMoved() {
    final moving =
        _drawer.value > 0 || _picker.value > 0 || widget.turning.value;
    if (moving == _moving) return;
    _moving = moving;
    if (moving) _locator.homeStartsMoving();
  }

  void _pagesMoved() {
    // Not PageController.page, which stops at the last page.
    final page = _pages.hasClients && _pages.position.haveDimensions
        ? _pages.position.pixels / _pages.position.viewportDimension
        : 0.0;
    widget.turning.value = (page - page.round()).abs() > 0.002;
  }

  /// The widget picker: 0 put away, 1 open.
  late final _picker = AnimationController(vsync: this);

  /// What the picker offers; null until Android has first answered.
  final _offered = ValueNotifier<List<PickerApp>?>(null);

  /// The menu of the held icon, while it shows.
  final _menu = ValueNotifier<HomeItemMenuRequest?>(null);

  late final _android = AndroidShortcutStore(
    onChanged: () => _androidChanges.value++,
  );
  final _androidChanges = ValueNotifier(0);
  late final AndroidWidgets _widgets = ref.read(androidWidgetsProvider);

  /// Lawnchair's home options, opened by holding home's background, or At a
  /// Glance's; null while neither shows.
  final _options = ValueNotifier<_OptionsRequest?>(null);
  final _optionsKey = GlobalKey();

  /// The rows as last drawn, which a closing popup keeps.
  List<HomePopupEntry>? _shownOptions;
  _MenuEntries? _shownMenu;
  Timer? _optionsTimer;
  Offset? _optionsStart;

  /// Where the finger was when it held an icon; null once it moved on to
  /// drag.
  Offset? _menuHold;

  /// The menu the held icon opens once [_menuDelay] passes, or the finger
  /// lifts without moving.
  HomeItemMenuRequest? _pendingMenu;
  Timer? _menuTimer;

  /// An app held in the drawer: moving the finger drags it onto home.
  ({HomeGridItem app, Rect iconRect})? _drawerHold;

  /// A text field on home, such as the drawer's search or a folder's name,
  /// is being edited: the keyboard types into the shell.
  final _editing = ValueNotifier(false);

  /// The grid's columns upright: the dock takes as many apps either way.
  int _uprightColumns = HomeGridLayout.columns;
  late final HomeIconLocator _locator = ref.read(homeIconLocatorProvider);
  late final _taps = _BackgroundTaps(onDoubleTap: _doubleTapped);

  @override
  final folders = HomeFolderController();
  @override
  late final drag = HomeDragController(this);
  @override
  late final resize = HomeResizeController(this);

  HomeGridGeometry? _geometry;
  int? _pointer;

  /// A widget whose long press opened its resize frame; moving the finger
  /// on lifts it instead.
  ({HomeGridItem item, int index, Rect rect, Offset start})? _heldWidget;

  /// The press that dismissed a resize frame does nothing else.
  bool _swallowTap = false;

  /// For the Colours page in Phone Settings.
  late final HomePicture _picture = HomePicture(
    moves: _triedGrid,
    clear: () => gridController.clearPages(),
  );

  @override
  void initState() {
    super.initState();
    _locator.attach(_iconFor);
    _widgets
      ..visible = widget.active
      ..onGone.add(_widgetGone);
    FocusManager.instance.addListener(_focusChanged);
    _pages.addListener(_pagesMoved);
    _homeMotion.addListener(_homeMoved);
    _drawer.addStatusListener((_) => _syncBack());
    _picker.addStatusListener((_) => _syncBack());
    folders.open.addListener(_syncBack);
    _menu.addListener(_syncBack);
    _options.addListener(_syncBack);
    unawaited(_picture.start());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(homeGridControllerProvider.notifier)
          .setLauncherActive(widget.active && widget.interactive);
    });
  }

  @override
  void didUpdateWidget(covariant HomeSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasVisible = oldWidget.active && oldWidget.interactive;
    final visible = widget.active && widget.interactive;
    if (wasVisible != visible) {
      ref.read(homeGridControllerProvider.notifier).setLauncherActive(visible);
    }
    if (wasVisible && !visible) {
      _cancelInteraction();
      // As on Android, the shade covers the drawer instead of closing it.
      if (!ref.read(referenceShellProvider).quickSettingsEngaged) {
        _drawer.value = 0;
        _picker.value = 0;
      }
    }
    _widgets.visible = widget.active;
    if (oldWidget.active && !widget.active) {
      _drawer.value = 0;
      _picker.value = 0;
      // Launcher3 AbstractFloatingView.closeAllOpenViews on launch end:
      // once the app covers home (offstage), close any open folder silently
      // after the current build frame so listeners never setState mid-build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.active) folders.closeImmediately();
      });
    }
  }

  @override
  void dispose() {
    _locator.detach(_iconFor);
    _picture.dispose();
    _widgets
      ..visible = false
      ..onGone.remove(_widgetGone);
    FocusManager.instance.removeListener(_focusChanged);
    _menuTimer?.cancel();
    _cancelOptionsHold();
    _options.dispose();
    _android.dispose();
    _androidChanges.dispose();
    _editing.dispose();
    drag.dispose();
    resize.dispose();
    folders.dispose();
    _pages.dispose();
    _homeMotion.removeListener(_homeMoved);
    _drawer.dispose();
    _picker.dispose();
    _offered.dispose();
    _menu.dispose();
    super.dispose();
  }

  void _cancelInteraction() {
    _pointer = null;
    _heldWidget = null;
    _clearHold();
    _cancelOptionsHold();
    _menu.value = null;
    _options.value = null;
    _taps.reset();
    resize.exit();
    drag.abandon();
  }

  // HomeGridHost -------------------------------------------------------------

  @override
  HomeGridState? get grid => ref.read(homeGridControllerProvider).asData?.value;

  @override
  HomeGridController get gridController =>
      ref.read(homeGridControllerProvider.notifier);

  @override
  HomeGridGeometry? get geometry => _geometry;

  @override
  HomeDockGeometry? get dock {
    final box = _boxOf(_dockKey);
    if (box == null) return null;
    return HomeDockGeometry(
      bounds: MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      ),
      capacity: _dockCapacity(),
    );
  }

  int _dockCapacity() {
    final size = _boxOf(_surfaceKey)?.size;
    return size != null && PhoneHomeMetrics.applies(size)
        ? LauncherProfile.current.dockIcons
        : _uprightColumns;
  }

  RenderBox? _boxOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  @override
  Offset globalToGrid(Offset global) =>
      _boxOf(_viewportKey)?.globalToLocal(global) ?? global;

  @override
  Rect gridToGlobal(Rect rect) {
    final box = _boxOf(_viewportKey);
    // Through any scale the pages are drawn at (a drag shrinks them).
    return box == null
        ? rect
        : MatrixUtils.transformRect(box.getTransformTo(null), rect);
  }

  @override
  Rect? get removeTarget {
    final size = _boxOf(_surfaceKey)?.size;
    if (size == null || !PhoneHomeMetrics.applies(size)) return null;
    final surface = _boxOf(_surfaceKey)!;
    return PhoneHomeMetrics(size).removeTarget
        .shift(surface.localToGlobal(Offset.zero));
  }

  Rect _globalToSurface(Rect rect) {
    final surface = _boxOf(_surfaceKey);
    return surface == null
        ? rect
        : rect.shift(surface.globalToLocal(Offset.zero));
  }

  Rect _gridToSurface(Rect rect) {
    final surface = _boxOf(_surfaceKey);
    final global = gridToGlobal(rect);
    return surface == null
        ? global
        : global.shift(surface.globalToLocal(Offset.zero));
  }

  @override
  void turnPage(int direction) {
    final page = grid?.page ?? 0;
    final target = page + direction;
    if (target < 0) return;
    unawaited(
      _pages.animateToPage(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  String folderNameFor(List<HomeGridItem> apps) {
    final l10n = context.l10n;
    Set<String> categoriesOf(HomeGridItem app) => {
      for (final category in [
        ...?app.app?.categories,
        ...?app.localApp?.categories,
      ])
        category.toLowerCase(),
    };
    final shared = apps.map(categoriesOf).reduce((a, b) => a.intersection(b));
    // Freedesktop main categories, most specific first.
    final names = <String, String>{
      'game': l10n.homeFolderGames,
      'development': l10n.homeFolderDevelopment,
      'graphics': l10n.homeFolderGraphics,
      'audiovideo': l10n.homeFolderMedia,
      'audio': l10n.homeFolderMedia,
      'video': l10n.homeFolderMedia,
      'office': l10n.homeFolderOffice,
      'network': l10n.homeFolderInternet,
      'education': l10n.homeFolderEducation,
      'science': l10n.homeFolderScience,
      'settings': l10n.homeFolderSettings,
      'system': l10n.homeFolderSystem,
      'utility': l10n.homeFolderUtilities,
    };
    for (final MapEntry(key: category, value: name) in names.entries) {
      if (shared.contains(category)) return name;
    }
    return l10n.homeFolderDefaultName;
  }

  // HomeInteractions ---------------------------------------------------------

  @override
  ValueListenable<Set<String>> get hiddenItems => _locator.hidden;

  @override
  void launch(HomeGridItem app, Rect iconRect) {
    if (_swallowTap || drag.active) return;
    unawaited(launchHomeApp(context, ref, app, iconRect));
  }

  @override
  void openSettings(String page) => ref
      .read(larksBridgeProvider)
      .launchApplication(<String>['larks-phone-settings', page]);

  @override
  void tapGlance(GlanceCardKind card, Rect rect) {
    if (_swallowTap || drag.active) return;
    switch (card) {
      case GlanceCardKind.torch:
        unawaited(ref.read(flashlightProvider.notifier).setOn(false));
      case GlanceCardKind.media:
        final media = ref.read(mediaPlaybackProvider).value;
        if (media == null) return;
        final app = _appWhere(
          (app) => media.androidPackage.isNotEmpty
              ? app.androidPackage == media.androidPackage
              : media.desktopEntry.isNotEmpty &&
                    app.id == '${media.desktopEntry}.desktop',
        );
        if (app != null) {
          unawaited(launchHomeApp(context, ref, app, rect));
        } else {
          unawaited(ref.read(mediaPlayerServiceProvider).playPause());
        }
      case GlanceCardKind.date:
        // BcSmartSpaceUtil.getOpenCalendarIntent.
        final app =
            _appWhere(
              (app) => app.androidPackage == 'com.google.android.calendar',
            ) ??
            _appWhere(
              (app) =>
                  app.categories.contains('Calendar') ||
                  (app.androidPackage?.endsWith('.calendar') ?? false),
            );
        if (app != null) unawaited(launchHomeApp(context, ref, app, rect));
      case GlanceCardKind.batteryLow || GlanceCardKind.charging:
        break;
    }
  }

  HomeGridItem? _appWhere(bool Function(DesktopApp app) test) => grid?.catalog
      .where((item) => item.app != null && test(item.app!))
      .firstOrNull;

  @override
  void openFolder(HomeGridItem folder, Rect iconRect) {
    if (_swallowTap || drag.active) return;
    folders.show(folder.id, iconRect);
  }

  @override
  void hold(
    HomeGridItem item,
    int index,
    Rect tileRect,
    Offset pointer, {
    bool inFolder = false,
    bool inDock = false,
  }) {
    if (drag.active) return;
    if (item.resizable) {
      // Lawnchair 16: At a Glance is a fixed first-row smartspace on phones
      // and cannot be moved or resized like a widget.
      if (item.id == HomeGridItem.clockId &&
          PhoneHomeMetrics.applies(MediaQuery.sizeOf(context))) {
        // SmartspaceViewContainer.openOptions.
        _taps.reset();
        Haptic.heavyClick.play();
        _options.value = (at: pointer, glance: tileRect);
        return;
      }
      if (LauncherProfile.current.locked) return;
      resize.enter(index);
      _heldWidget = (item: item, index: index, rect: tileRect, start: pointer);
      return;
    }
    resize.exit();
    final request = HomeItemMenuRequest(
      item: item,
      place: inDock
          ? HomeItemPlace.dock
          : inFolder
          ? HomeItemPlace.folder
          : HomeItemPlace.grid,
      iconRect: HomeTileMetrics.iconRectIn(tileRect),
    );
    // Launcher3: a folder has no menu and drags at once; an app opens its
    // menu and home stays as it is until the finger moves on.
    final menu = !item.isFolder && _entriesFor(request).isNotEmpty;
    if (LauncherProfile.current.locked) {
      if (!menu) return;
      Haptic.heavyClick.play();
      _holdForMenu(request, pointer);
      return;
    }
    drag.start(
      item: item,
      source: index,
      inFolder: inFolder,
      inDock: inDock,
      tileRect: tileRect,
      global: pointer,
      preDrag: menu,
    );
    if (!menu) return;
    _holdForMenu(request, pointer);
  }

  // Menu and drawer ----------------------------------------------------------

  /// The rows [request]'s menu has: the system options, then the app's
  /// shortcuts.
  _MenuEntries _entriesFor(HomeItemMenuRequest request) {
    final grid = this.grid;
    if (grid == null) return const _MenuEntries([], []);
    final app = request.item.app;
    final package = app?.androidPackage;
    final android = package == null ? null : _android[package];
    final home = (grid: grid, android: android);
    void Function() run(VoidCallback action) => () {
      if (_menu.value == null) return;
      _menu.value = null;
      action();
    };
    void Function() start(
      Future<bool> Function(AppLauncher launcher, DesktopApp app, int? id)
      start,
    ) => run(
      () => unawaited(
        launchHomeAppShortcut(ref, request.item, request.iconRect, start),
      ),
    );
    final shortcuts = <HomePopupEntry>[
      if (app != null && package == null && request.item.isApp) ...[
        HomePopupEntry(
          label: context.l10n.homeMenuNewWindow,
          icon: Icons.open_in_new_rounded,
          onSelected: run(
            () => unawaited(
              launchHomeAppNewWindow(ref, request.item, request.iconRect),
            ),
          ),
        ),
        for (final action in app.actions)
          HomePopupEntry(
            label: action.name,
            icon: Icons.arrow_outward_rounded,
            image: switch (action.iconPath) {
              final path? when !path.endsWith('.svg') => FileImage(File(path)),
              _ => null,
            },
            onSelected: start(
              (launcher, app, id) =>
                  launcher.launchAction(app, action, launchRequestId: id),
            ),
          ),
      ],
      if (package != null)
        for (final shortcut in android?.shortcuts ?? const <AndroidShortcut>[])
          HomePopupEntry(
            label: shortcut.label,
            longLabel: shortcut.longLabel,
            icon: Icons.arrow_outward_rounded,
            image: switch (shortcut.icon) {
              final icon? => MemoryImage(icon),
              null => null,
            },
            onSelected: start(
              (launcher, app, id) => launcher.launchCommand(app, [
                'larksdroidctl',
                'shortcut',
                '--user',
                '0',
                '--',
                package,
                shortcut.id,
              ], launchRequestId: id),
            ),
          ),
    ];
    return _MenuEntries([
      for (final action in homeItemActions)
        if (action.appliesTo(request, home))
          HomePopupEntry(
            label: action.label(context),
            icon: action.icon,
            onSelected: run(() => action.invoke(request, this)),
          ),
    ], shortcuts.take(homePopupMaxShortcuts).toList(growable: false));
  }

  /// Asks for the shortcuts of the Android app under the finger, so its menu
  /// has them if the press becomes a hold.
  void _askShortcuts(Offset global) {
    final grid = this.grid;
    if (grid == null) return;
    HomeGridItem? item;
    final dock = this.dock;
    final geometry = _geometry;
    if (dock != null && dock.bounds.contains(global)) {
      for (var index = 0; index < grid.dock.length; index++) {
        if (dock.iconRect(index, grid.dock.length).contains(global)) {
          item = grid.dock[index];
        }
      }
    } else if (geometry != null) {
      final cell = geometry.cellAt(globalToGrid(global), grid.page);
      final anchor = cell == null
          ? null
          : HomeGridLayout.anchorForCell(cell, grid.slots);
      if (anchor != null) item = grid.slots[anchor];
    }
    final package = item?.app?.androidPackage;
    if (package != null) unawaited(_android.refresh(package));
  }

  /// The menu shows while the finger rests; moving it on drags instead.
  void _holdForMenu(HomeItemMenuRequest request, Offset pointer) {
    _menuHold = pointer;
    _pendingMenu = request;
    _menuTimer?.cancel();
    final package = request.item.app?.androidPackage;
    final known = package == null || _android[package] != null;
    void open() {
      _menuTimer?.cancel();
      _menuTimer = null;
      // Only for the hold that asked: it may have moved on since.
      if (mounted && identical(_pendingMenu, request) && _menu.value == null) {
        _openMenu(request);
      }
    }

    _menuTimer = Timer(known ? _menuDelay : _shortcutWait, open);
    if (package != null) {
      final asked = _android.refresh(package);
      if (!known) unawaited(asked.whenComplete(open));
    }
  }

  void _clearHold() {
    _menuHold = null;
    _pendingMenu = null;
    _drawerHold = null;
    _menuTimer?.cancel();
    _menuTimer = null;
  }

  /// Opens the menu for [request] when any option applies to it.
  bool _openMenu(HomeItemMenuRequest request) {
    if (_entriesFor(request).isEmpty) return false;
    _menu.value = request;
    return true;
  }

  bool _onOptions(Offset global) {
    final box = _optionsKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    return (box.localToGlobal(Offset.zero) & box.size).contains(global);
  }

  void _cancelOptionsHold() {
    _optionsTimer?.cancel();
    _optionsTimer = null;
    _optionsStart = null;
  }

  /// Where everything on the shown page would go on a grid of [columns] by
  /// [rows], for its preview; null off the upright phone.
  List<HomeMove>? _triedGrid(int columns, int rows) {
    final grid = this.grid;
    final size = _contentSize;
    final profile = _contentProfile;
    if (grid == null ||
        size == null ||
        profile == null ||
        !PhoneHomeMetrics.applies(size)) {
      return null;
    }
    return homeGridMoves(
      slots: grid.slots,
      page: grid.page,
      metrics: PhoneHomeMetrics(size, profile: profile),
      columns: columns,
      rows: rows,
    );
  }

  /// LauncherOptionsPopup.DEFAULT_ORDER, with the rows Home settings has on.
  List<HomePopupEntry> _homeOptions() {
    final l10n = context.l10n;
    final home = ref.read(shellSettingsProvider).home;
    HomePopupEntry option(IconData icon, String label, VoidCallback action) =>
        HomePopupEntry(
          icon: icon,
          label: label,
          onSelected: () {
            if (_options.value == null) return;
            _options.value = null;
            action();
          },
        );
    if (_options.value?.glance != null) {
      return [
        option(
          Icons.settings_outlined,
          l10n.homeMenuCustomize,
          () => openSettings('glance:glance.time'),
        ),
      ];
    }
    final rows = HomeOption.ordered(home.optionOrder);
    return [
      for (final row in rows)
        ...switch (row) {
          HomeOption.lock => [
            if (home.optionLock)
              option(
                home.locked
                    ? Icons.lock_open_rounded
                    : Icons.lock_outline_rounded,
                home.locked ? l10n.homeOptionUnlock : l10n.homeOptionLock,
                () => ref
                    .read(shellSettingsProvider.notifier)
                    .setHome(home.copyWith(locked: !home.locked)),
              ),
          ],
          HomeOption.wallpaper => [
            if (home.optionStyle)
              option(
                Icons.palette_outlined,
                l10n.homeOptionWallpaper,
                () => openSettings('style'),
              ),
          ],
          HomeOption.widgets => [
            if (!home.locked && home.optionWidgets)
              option(
                Icons.widgets_outlined,
                l10n.homeOptionWidgets,
                _openPicker,
              ),
            if (!home.locked && !gridController.hasClock)
              option(
                Icons.schedule_rounded,
                l10n.homeOptionGlance,
                home.layout.glance
                    ? gridController.restoreClock
                    : () => ref
                          .read(shellSettingsProvider.notifier)
                          .setHome(
                            home.copyWith(layout: home.layout.withGlance(true)),
                          ),
              ),
          ],
          HomeOption.apps => [
            if (home.optionApps)
              option(
                Icons.apps_rounded,
                l10n.homeOptionApps,
                () => _settleDrawer(1),
              ),
          ],
          HomeOption.home => [
            option(
              Icons.home_outlined,
              l10n.homeOptionSettings,
              () => openSettings('launcher'),
            ),
          ],
          HomeOption.system => [
            if (home.optionSystemSettings)
              option(
                Icons.settings_outlined,
                l10n.homeOptionSystemSettings,
                () => ref.read(larksBridgeProvider).launchApplication(
                  const <String>['larks-phone-settings'],
                ),
              ),
          ],
        },
    ];
  }

  /// The home options, or At a Glance's own.
  Widget _optionsPopup(
    BuildContext context,
    WidgetRef ref,
    _OptionsRequest request,
    HomePopupMotion motion,
  ) {
    final glance = request.glance;
    final options = _shownOptions ?? const <HomePopupEntry>[];
    if (glance != null) {
      return HomeItemPopup(
        anchor: _globalToSurface(glance),
        system: options,
        shortcuts: const [],
        motion: motion,
        popupKey: _optionsKey,
      );
    }
    return HomeOptionsPopup(
      at: _globalToSurface(request.at & Size.zero).topLeft,
      options: options,
      motion: motion,
      popupKey: _optionsKey,
      header:
          ref.read(shellSettingsProvider).home.optionWallpapers &&
              (ref.watch(homeCarouselWallpapersProvider).value?.isNotEmpty ??
                  false)
          ? const HomeWallpaperCarousel()
          : null,
    );
  }

  bool _onMenu(Offset global) {
    final box = _menuKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    return (box.localToGlobal(Offset.zero) & box.size).contains(global);
  }

  Widget _itemMenu(
    BuildContext context,
    HomeItemMenuRequest request,
    HomePopupMotion motion,
  ) => ListenableBuilder(
    listenable: _androidChanges,
    builder: (context, _) {
      // Removing an app must not change its menu while that closes.
      final entries = _menu.value == null
          ? _shownMenu ?? _entriesFor(request)
          : _shownMenu = _entriesFor(request);
      return HomeItemPopup(
        anchor: HomeItemPopup.iconAnchor(_globalToSurface(request.iconRect)),
        system: entries.system,
        shortcuts: entries.shortcuts,
        motion: motion,
        popupKey: _menuKey,
      );
    },
  );

  bool get _drawerShown => _drawer.value > 0;

  double get _height => _boxOf(_surfaceKey)?.size.height ?? 800;

  /// Settles the drawer open (1) or put away (0) on the system's springs,
  /// carrying the finger's speed in pixels a second downwards.
  void _settleDrawer(double target, {double velocity = 0}) {
    if (target == 0) _menu.value = null;
    // AllAppsTransitionController: going to all apps from home vibrates
    // (Lawnchair's app_drawer_haptic_feedback, on by default).
    if (target == 1 && _drawer.value == 0) Haptic.click.play(scale: 0.7);
    final motion = target == 1
        ? ShellSprings.recentsOpen
        : ShellSprings.recentsClose;
    unawaited(
      _drawer.play(
        motion.createSimulation(
          start: _drawer.value,
          end: target,
          velocity: -velocity / _height,
        ),
      ),
    );
  }

  void _closeDrawer() => _settleDrawer(0);

  /// The finger moved the drawer by [dy] pixels downwards.
  void _pullDrawer(double dy) {
    // A swipe from home towards the drawer: the state animation starts, and
    // with it the haptic.
    if (_drawer.value == 0 && dy < 0) Haptic.click.play(scale: 0.7);
    _drawer.value -= dy / _height;
  }

  /// Let go at [velocity] pixels a second downwards: Launcher3 commits past
  /// 0.5 progress or on a 1000 dp/s fling; a cancelled swipe reverts over
  /// 200 ms (`REVERT_SWIPE_ALL_APPS_TO_HOME_ANIMATION_DURATION_MS`).
  void _releaseDrawer(double velocity, {required bool opening}) {
    final size = _boxOf(_surfaceKey)?.size;
    final dp = size != null && PhoneHomeMetrics.applies(size)
        ? PhoneHomeMetrics(size).dp
        : 1.0;
    final fling = _drawerFlingDp * dp;
    final open = velocity < -fling
        ? true
        : velocity > fling
        ? false
        : _drawer.value >= _drawerTravel;
    final cancelled = (opening && !open) || (!opening && open);
    if (cancelled) {
      if (!open) _menu.value = null;
      unawaited(
        open
            ? _drawer.animateTo(
                1.0,
                duration: androidDuration(200),
                curve: AndroidInterpolators.decelerate,
              )
            : _drawer.animateBack(
                0.0,
                duration: androidDuration(200),
                curve: AndroidInterpolators.decelerate,
              ),
      );
      return;
    }
    _settleDrawer(open ? 1 : 0, velocity: velocity);
  }

  void _launchFromDrawer(HomeGridItem app, Rect iconRect) {
    if (_swallowTap) return;
    unawaited(launchHomeApp(context, ref, app, iconRect));
  }

  void _holdInDrawer(HomeGridItem app, Rect iconRect, Offset pointer) {
    _holdForMenu(
      HomeItemMenuRequest(
        item: app,
        place: HomeItemPlace.drawer,
        iconRect: iconRect,
      ),
      pointer,
    );
    _drawerHold = (app: app, iconRect: iconRect);
  }

  /// The drawer gives way to home, and the app held in it goes with the
  /// finger: from where it is on home, or new to home.
  void _dragFromDrawer(HomeGridItem app, Rect iconRect, Offset start) {
    final grid = this.grid;
    if (grid == null) return;
    var source = -1;
    var inFolder = false;
    var inDock = false;
    final docked = grid.dock.indexWhere((item) => item.id == app.id);
    if (docked >= 0) {
      source = docked;
      inDock = true;
    } else {
      for (var index = 0; index < grid.slots.length; index++) {
        final item = grid.slots[index];
        if (item == null) continue;
        if (item.id == app.id ||
            item.folderApps.any((inside) => inside.id == app.id)) {
          source = index;
          inFolder = item.isFolder;
          break;
        }
      }
    }
    _closeDrawer();
    drag.start(
      item: app,
      source: source,
      inFolder: inFolder,
      inDock: inDock,
      fromDrawer: true,
      tileRect: Rect.fromCenter(
        center: iconRect.center,
        width: HomeTileMetrics.iconBox,
        height: HomeTileMetrics.iconBox,
      ),
      global: start,
    );
  }

  /// Tells the system Back action what home has open, innermost first.
  void _syncBack() {
    final VoidCallback? back = _menu.value != null
        ? () => _menu.value = null
        : _options.value != null
        ? () => _options.value = null
        : _pickerShown
        ? () => unawaited(_closePicker())
        : _drawerShown
        ? _closeDrawer
        : folders.open.value != null
        ? folders.close
        : null;
    // Providers change outside the frame that changed home.
    scheduleMicrotask(() {
      if (mounted) ref.read(homeBackProvider.notifier).set(back);
    });
  }

  void _focusChanged() {
    final context = FocusManager.instance.primaryFocus?.context;
    _editing.value =
        context != null &&
        context.mounted &&
        context.findAncestorWidgetOfExactType<EditableText>() != null &&
        context.findAncestorStateOfType<_HomeSurfaceState>() == this;
  }

  bool get _canPullDrawer =>
      !drag.active && !resize.active && folders.open.value == null;

  /// What the current vertical drag on home moves: decided by its first
  /// movement. Down with the drawer away pulls the shade, as Android's home
  /// does; anything else the drawer.
  _HomeVerticalDrag? _verticalDrag;

  void _drawerDragStart(DragStartDetails _) => _verticalDrag = null;

  void _drawerDragUpdate(DragUpdateDetails details) {
    final dy = details.primaryDelta ?? 0;
    if (_verticalDrag == null) {
      if (dy == 0) return;
      final phone =
          ref.read(referenceShellPresentationProvider) ==
          ReferenceShellProfile.mobile;
      if (dy > 0 && phone && !_drawerShown && _canPullDrawer) {
        // Android's launcher: a pull down on home opens the shade, unless
        // another finger already moves it.
        final took =
            ref
                .read(shadeExpansionProvider)
                .current
                ?.beginDrag(fromStatusBar: true) ??
            false;
        if (!took) return;
        _verticalDrag = _HomeVerticalDrag.shade;
        _menu.value = null;
      } else {
        _verticalDrag = _HomeVerticalDrag.drawer;
      }
    }
    switch (_verticalDrag!) {
      case _HomeVerticalDrag.shade:
        ref.read(shadeExpansionProvider).current?.dragBy(dy);
      case _HomeVerticalDrag.drawer:
        if (!_canPullDrawer) return;
        _pullDrawer(dy);
    }
  }

  void _drawerDragEnd(DragEndDetails details) {
    final mode = _verticalDrag;
    _verticalDrag = null;
    if (mode == _HomeVerticalDrag.shade) {
      ref
          .read(shadeExpansionProvider)
          .current
          ?.endDrag(details.primaryVelocity ?? 0);
      return;
    }
    if (!_drawerShown) return;
    _releaseDrawer(
      (details.primaryVelocity ?? 0).clamp(-8000.0, 8000.0),
      opening: true,
    );
  }

  void _drawerDragCancel() =>
      _drawerDragEnd(DragEndDetails(primaryVelocity: 0));

  // Input --------------------------------------------------------------------

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _swallowTap = false;
    if (_options.value != null && !_onOptions(event.position)) {
      _options.value = null;
      _swallowTap = true;
    }
    if (_menu.value != null && !_onMenu(event.position)) {
      // A press away from the menu only closes it.
      _menu.value = null;
      _swallowTap = true;
    }
    if (resize.active && !_onResizeFrame(event.position)) {
      resize.exit();
      _swallowTap = true;
    }
    final onBackground =
        !_swallowTap &&
        _menu.value == null &&
        _options.value == null &&
        !resize.active &&
        !_drawerShown &&
        !_pickerShown &&
        folders.open.value == null &&
        !_onItem(event.position);
    _taps.down(event, onBackground: onBackground);
    if (!_swallowTap &&
        !_drawerShown &&
        !_pickerShown &&
        folders.open.value == null) {
      _askShortcuts(event.position);
    }
    _cancelOptionsHold();
    final size = _boxOf(_surfaceKey)?.size;
    if (onBackground && size != null && PhoneHomeMetrics.applies(size)) {
      // ViewConfiguration.getLongPressTimeout.
      _optionsStart = event.position;
      if (ref.read(shellSettingsProvider).home.optionWallpapers) {
        ref.invalidate(homeCarouselWallpapersProvider);
        unawaited(ref.read(homeCarouselWallpapersProvider.future));
      }
      _optionsTimer = Timer(androidLongPress, () {
        _optionsTimer = null;
        if (!mounted || _pointer != event.pointer || drag.active) return;
        _taps.reset();
        // WorkspaceTouchListener: LONG_PRESS.
        Haptic.heavyClick.play();
        _options.value = (at: _optionsStart!, glance: null);
      });
    }
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _taps.move(event);
    final optionsStart = _optionsStart;
    if (optionsStart != null &&
        (event.position - optionsStart).distance > _menuSlop) {
      _cancelOptionsHold();
    }
    final menuHold = _menuHold;
    if (menuHold != null && (event.position - menuHold).distance > _menuSlop) {
      final drawerHold = _drawerHold;
      _clearHold();
      _menu.value = null;
      drag.endPreDrag();
      if (drawerHold != null && !LauncherProfile.current.locked) {
        _dragFromDrawer(drawerHold.app, drawerHold.iconRect, menuHold);
      }
    }
    final held = _heldWidget;
    if (held != null &&
        !drag.active &&
        (event.position - held.start).distance > _widgetDragSlop) {
      _heldWidget = null;
      resize.exit();
      drag.start(
        item: held.item,
        source: held.index,
        inFolder: false,
        tileRect: held.rect,
        global: held.start,
      );
    }
    drag.move(event.position);
  }

  void _pointerUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _cancelOptionsHold();
    _heldWidget = null;
    // A hold released where it began keeps its menu open, and the icon
    // goes back to its place.
    final keepsMenu = _menuHold != null;
    final pending = _pendingMenu;
    _clearHold();
    if (keepsMenu && pending != null && _menu.value == null) {
      _openMenu(pending);
    }
    if (drag.active) {
      if (!keepsMenu) drag.move(event.position);
      drag.end(cancelled: keepsMenu || event is PointerCancelEvent);
    }
    if (event is PointerUpEvent) {
      _taps.up(event);
    } else {
      _taps.reset();
    }
  }

  bool _onItem(Offset global) {
    if (dock?.bounds.contains(global) ?? false) return true;
    final grid = this.grid;
    final geometry = _geometry;
    if (grid == null || geometry == null) return false;
    final cell = geometry.cellAt(globalToGrid(global), grid.page);
    return cell != null &&
        HomeGridLayout.anchorForCell(cell, grid.slots) != null;
  }

  bool _onResizeFrame(Offset global) {
    final index = resize.target.value;
    final grid = this.grid;
    final geometry = _geometry;
    final item = index == null || grid == null ? null : grid.slots[index];
    if (geometry == null || item == null) return false;
    return gridToGlobal(geometry.itemRect(index!, item))
        .inflate(HomeResizeFrame.handleExtent / 2)
        .contains(global);
  }

  /// EvolutionX's tap to sleep on home (DoubleTapToSleepController): off
  /// with its setting, and never in the top band (At a Glance and the
  /// status bar, 160 dp but at most a fifth of the screen) or the bottom
  /// one (search bar and dock, 200 dp but at most a quarter).
  /// Lawnchair's `double_tap_gesture_handler`.
  void _doubleTapped() {
    final shell = ref.read(referenceShellProvider.notifier);
    switch (HomeGesture.values[LauncherProfile.current.layout.doubleTap]) {
      case HomeGesture.nothing:
        break;
      case HomeGesture.sleep:
        shell.blankDisplays();
      case HomeGesture.recents:
        shell.openOverview();
      case HomeGesture.notifications:
        shell.openNotificationShade();
      case HomeGesture.quickSettings:
        shell.openFullQuickSettings();
      case HomeGesture.drawer:
        _settleDrawer(1);
      case HomeGesture.drawerSearch:
        _searchInDrawer = true;
        _settleDrawer(1);
    }
  }

  void _pageChanged(int page) {
    resize.exit();
    gridController.setPage(page);
    drag.refresh();
  }

  void _layout(HomeGridGeometry geometry) {
    _geometry = geometry;
    if (geometry.orientation == HomeOrientation.portrait) {
      _uprightColumns = geometry.columns;
    }
    final grid = this.grid;
    if (grid == null || drag.active) return;
    // Follow the grid just laid out, not the surface's size: in the frame
    // the screen turns, that is still the old one, and a landscape grid
    // would be migrated into (and saved as) the upright layout.
    if (geometry.lawnchair) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) gridController.regrid(geometry.columns, geometry.rows);
      });
    }
    // Lawnchair's At a Glance spans the whole first row, whatever the
    // column count.
    final clock = grid.slots.indexWhere(
      (item) => item?.id == HomeGridItem.clockId,
    );
    final glance = LauncherProfile.current.layout.glance;
    if (geometry.lawnchair ? glance != clock >= 0 : !glance && clock >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          gridController.showClock(glance, pageSize: geometry.pageSize);
        }
      });
    } else if (clock >= 0 &&
        geometry.lawnchair &&
        grid.slots[clock]!.colSpan != geometry.columns) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          gridController.resizeSlot(
            clock,
            clock,
            geometry.columns,
            1,
            geometry.pageSize,
          );
        }
      });
    }
    if (geometry.orientation != gridController.orientation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          gridController.arrange(geometry.orientation, geometry.pageSize);
        }
      });
      return;
    }
    final last =
        HomeGridLayout.pageCountForSlots(grid.slots, geometry.pageSize) - 1;
    if (grid.page > last) {
      // The last page emptied: return to the one before it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) gridController.setPage(last);
      });
    }
  }

  /// The icon a window transition starts or ends on: in the open folder, or
  /// on the current page.
  HomeIconTarget? _iconFor(LarksWindow window) {
    final grid = this.grid;
    final geometry = _geometry;
    if (grid == null || geometry == null) return null;
    final launcher = ref.read(appLauncherProvider);
    bool shows(HomeGridItem app) =>
        launcherAppShowsWindow(app, window, launcher);

    final open = folders.open.value;
    final layout = folders.layout;
    if (open != null && layout != null) {
      final folder = grid.slots
          .where((item) => item?.id == open.id)
          .firstOrNull;
      final apps = folder?.folderApps ?? const <HomeGridItem>[];
      final position = apps.indexWhere(shows);
      if (position >= 0) {
        return HomeIconTarget(
          item: apps[position],
          rect: HomeTileMetrics.iconRectIn(layout.tileRect(position)),
        );
      }
    }

    final dock = this.dock;
    final docked = grid.dock.indexWhere(shows);
    if (dock != null && docked >= 0) {
      return HomeIconTarget(
        item: grid.dock[docked],
        rect: dock.iconRect(docked, grid.dock.length),
      );
    }

    final start = grid.page * geometry.pageSize;
    for (var index = start; index < start + geometry.pageSize; index++) {
      if (index >= grid.slots.length) break;
      final item = grid.slots[index];
      if (item == null) continue;
      if ((item.isApp && shows(item)) ||
          (item.isFolder && item.folderApps.any(shows))) {
        return HomeIconTarget(
          item: item,
          rect: gridToGlobal(
            HomeTileMetrics.iconRectIn(geometry.rectAt(index)),
          ),
        );
      }
    }
    return null;
  }

  // Building -----------------------------------------------------------------

  /// Launcher3's spring-loaded state while an item is dragged on an upright
  /// phone: the pages shrink, outlined; Remove shows at the top; the cell the
  /// drop would land in is outlined.
  Widget _springLoaded(PhoneHomeMetrics? phone, Widget pages) {
    if (phone == null) return pages;
    return HomeSpringLoaded(
      drag: drag.drag,
      metrics: phone,
      pages: _pages,
      // The pages a drag can reach: the last one is the empty one it adds.
      pageCount: () {
        final grid = this.grid;
        final geometry = _geometry;
        if (grid == null || geometry == null) return 1;
        return HomeGridLayout.pageCountForSlots(grid.slots, geometry.pageSize) +
            (drag.active ? 1 : 0);
      },
      activePage: () => drag.pageUnderDrag,
      outlinePlace: (target) => _outlinePlace(target, phone),
      child: pages,
    );
  }

  /// Launcher3's drop outline (CellLayout.visualizeDropLocation): the
  /// target cell less min(its margin around the icon, 6 dp) on each side,
  /// on its page as the pager shows it now; or the dock place.
  HomeOutlinePlace? _outlinePlace(
    HomeDropTarget target,
    PhoneHomeMetrics phone,
  ) {
    final geometry = _geometry;
    final grid = this.grid;
    if (geometry == null || grid == null) return null;
    Rect inset(Rect cell) {
      final icon = HomeTileMetrics.iconBox;
      final x = math.min((cell.width - icon) / 2, 6 * phone.dp);
      final y = math.min((cell.height - icon) / 2, 6 * phone.dp);
      final dx = math.max(x, 0.0), dy = math.max(y, 0.0);
      return Rect.fromLTRB(
        cell.left + dx,
        cell.top + dy,
        cell.right - dx,
        cell.bottom - dy,
      );
    }

    switch (target.kind) {
      case HomeDropKind.cell:
        final page = target.index ~/ geometry.pageSize;
        final scroll = _pages.hasClients && _pages.position.hasPixels
            ? _pages.position.pixels
            : grid.page * geometry.width;
        final item = drag.drag.value?.item;
        final cell = geometry
            .rectAt(
              target.index,
              colSpan: item?.colSpan ?? 1,
              rowSpan: item?.rowSpan ?? 1,
            )
            .shift(Offset(page * geometry.width - scroll, phone.workspaceTop));
        return (rect: inset(cell), onPages: true);
      case HomeDropKind.dock:
        final dock = this.dock;
        final surface = _boxOf(_surfaceKey);
        final current = drag.drag.value;
        if (dock == null || surface == null || current == null) return null;
        final others = grid.dock.length - (current.inDock ? 1 : 0);
        final count = others < dock.capacity ? others + 1 : others;
        final bounds = dock.bounds.shift(surface.globalToLocal(Offset.zero));
        final local = HomeDockGeometry(bounds: bounds, capacity: dock.capacity);
        final cell = Rect.fromCenter(
          center: Offset(
            local.iconRect(target.index, count).center.dx,
            bounds.center.dy,
          ),
          width: bounds.width / math.max(count, 1),
          height: bounds.height,
        );
        return (rect: inset(cell), onPages: false);
      default:
        return null;
    }
  }

  Widget? _content;
  List<HomeGridItem?>? _contentSlots;
  bool? _contentError;
  bool? _contentSideways;
  Size? _contentSize;
  LauncherProfile? _contentProfile;

  /// The same grid widget while its slots hold: visibility, interactivity and
  /// opacity changes then rebuild only the wrappers above it, not each tile.
  Widget _contentFor(
    List<HomeGridItem?>? slots,
    bool hasError, {
    required bool sideways,
    required Size size,
  }) {
    final phone = PhoneHomeMetrics.applies(size)
        ? PhoneHomeMetrics(size, profile: LauncherProfile.current)
        : null;
    if (_content == null ||
        !identical(slots, _contentSlots) ||
        hasError != _contentError ||
        sideways != _contentSideways ||
        size != _contentSize ||
        LauncherProfile.current != _contentProfile) {
      _contentProfile = LauncherProfile.current;
      _contentSlots = slots;
      _contentError = hasError;
      _contentSideways = sideways;
      _contentSize = size;
      final dock = HomeDock(key: _dockKey, capacity: _dockCapacity);
      final workspaceAndDock = Stack(
        fit: StackFit.expand,
        children: [
          if (phone != null && phone.profile.layout.dockBackground)
            // Lawnchair's Hotseat.setUpBackground: the whole band down to
            // the screen's edge.
            Positioned(
              left: 0,
              right: 0,
              top: phone.dockTop,
              bottom: 0,
              child: _DockPlate(layout: phone.profile.layout, dp: phone.dp),
            ),
          _springLoaded(
            phone,
            Padding(
              padding: phone != null
                  ? EdgeInsets.only(
                      top: phone.pages.top,
                      bottom: size.height - phone.pages.bottom,
                    )
                  : _contentPadding(sideways: sideways),
              child: HomePager(
                phone: phone,
                slots: slots,
                hasError: hasError,
                controller: _pages,
                viewportKey: _viewportKey,
                onLayout: _layout,
                onPageChanged: _pageChanged,
              ),
            ),
          ),
          Positioned.fill(
            child: HomeResizeFrame(
              geometry: () => _geometry,
              gridToLocal: _gridToSurface,
            ),
          ),
          if (phone != null)
            // Lawnchair's dock: no plate, one icon centred under each
            // column. HomeDockGeometry spreads icons from 1 px inside its
            // bounds with a 2 px wider step, so these bounds land each
            // centre on its column's.
            Positioned(
              left: phone.side + 1,
              right: phone.side + 1,
              top: phone.dockTop,
              height: phone.dockHeight,
              child: dock,
            )
          else if (sideways)
            Positioned(
              top: _top,
              bottom: _dockBottom,
              right: _dockSide,
              width: HomeDockGeometry.thickness,
              child: dock,
            )
          else
            Positioned(
              left: HomePager.inset - HomeDockGeometry.inset,
              right: HomePager.inset - HomeDockGeometry.inset,
              bottom: _dockBottom,
              height: HomeDockGeometry.thickness,
              child: dock,
            ),
        ],
      );
      _content = HomeInteractionScope(
        interactions: this,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Lawnchair 16 FolderSpringAnimatorSet (0.975) + AllApps slight
            // workspace scale behind the blurred drawer (no fade-out).
            AnimatedBuilder(
              key: const ValueKey('home_folder_scale'),
              animation: Listenable.merge([folders.progress, _drawer]),
              // Behind the drawer home only scales and blurs.
              child: MotionSnapshot(
                motion: _drawerOrPages,
                moving: () => _drawer.value > 0 && !widget.turning.value,
                child: workspaceAndDock,
              ),
              builder: (context, child) {
                final folderScale = 1.0 - 0.025 * folders.progress.value;
                final drawerScale = 1.0 - 0.05 * _drawer.value;
                return Transform.scale(
                  scale: folderScale * drawerScale,
                  alignment: Alignment.center,
                  child: child,
                );
              },
            ),
            const Positioned.fill(child: HomeFolderPanel()),
            const Positioned.fill(child: HomeDragLayer()),
          ],
        ),
      );
    }
    return _content!;
  }

  void _widgetGone(int id) {
    if (mounted) gridController.forgetWidget(id);
  }

  /// A widget that left every layout is deleted in Android too.
  void _slotsChanged(List<HomeGridItem?>? before, List<HomeGridItem?>? now) {
    if (before == null || now == null || identical(before, now)) return;
    Set<int>? kept;
    for (final item in before) {
      final id = item?.widget?.id;
      if (id == null || id < 0) continue;
      kept ??= gridController.widgetIds;
      if (!kept.contains(id)) _widgets.remove(id);
    }
  }

  /// Home's cells in the pixels Android measures widgets in.
  WidgetCells? _widgetCells() {
    final geometry = _geometry;
    if (geometry == null) return null;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final padding = HomeAndroidWidget.paddingFor(MediaQuery.sizeOf(context));
    return (
      width: geometry.tileSize.width * ratio,
      height: geometry.tileSize.height * ratio,
      gap: geometry.gap * ratio,
      padding: padding * ratio,
      columns: geometry.columns,
      rows: geometry.rows,
    );
  }

  bool get _pickerShown => _picker.value > 0;

  void _openPicker() {
    final cells = _widgetCells();
    if (cells == null) return;
    unawaited(
      _widgets.providers().then((offered) {
        if (mounted) _offered.value = pickerApps(offered, cells);
      }),
    );
    unawaited(
      _picker.animateTo(
        1,
        duration: androidDuration(267),
        curve: AndroidInterpolators.linearOutSlowIn,
      ),
    );
  }

  /// Completes once the picker is away; never when home itself went first.
  TickerFuture _closePicker() => _picker.animateBack(
    0,
    duration: androidDuration(267),
    curve: AndroidInterpolators.accelerate,
  );

  void _pullPicker(double dy) => _picker.value -= dy / _height;

  /// AbstractSlideInView.onDragEnd: closes on a fling, or past half way.
  void _releasePicker(double velocity) {
    final size = _boxOf(_surfaceKey)?.size;
    final dp = size == null ? 1.0 : PhoneHomeMetrics(size).dp;
    final fling = velocity.abs() > _drawerFlingDp * dp;
    final close = fling ? velocity > 0 : _picker.value < 0.5;
    // What is left at the finger's speed, 200 ms when it only goes back.
    final left = (close ? _picker.value : 1 - _picker.value) * _height;
    final duration = androidDuration(
      fling ? (2000 * left / velocity.abs()).clamp(100.0, 267.0) : 200,
    );
    unawaited(
      close
          ? _picker.animateBack(
              0,
              duration: duration,
              curve: AndroidInterpolators.decelerate,
            )
          : _picker.animateTo(
              1,
              duration: duration,
              curve: AndroidInterpolators.decelerate,
            ),
    );
  }

  HomeWidget _pendingWidget(PickerWidget picked) => HomeWidget(
    id: _widgets.pendingId(),
    provider: picked.info.provider,
    label: picked.info.label,
    minColSpan: picked.spans.minColumns,
    minRowSpan: picked.spans.minRows,
    maxColSpan: picked.spans.maxColumns,
    maxRowSpan: picked.spans.maxRows,
    adjustable: picked.info.adjustable,
  );

  /// BaseWidgetSheet.addWidget: the picker closes, then the widget goes where
  /// there is room.
  void _addFromPicker(PickerWidget picked) {
    _closePicker().orCancel.then((_) {
      final geometry = _geometry;
      if (!mounted || geometry == null) return;
      final widget = _pendingWidget(picked);
      final page = gridController.addWidget(
        widget,
        picked.spans.columns,
        picked.spans.rows,
        columns: geometry.columns,
        rows: geometry.rows,
      );
      if (page == null) return;
      if (page != grid?.page) {
        // Once the pager knows the page.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) turnPage(page - (grid?.page ?? 0));
        });
      }
      widgetPlaced(widget);
    }, onError: (Object _) {});
  }

  /// The picker gives way to home, and the widget held in it goes with the
  /// finger, at the size it will have there.
  void _dragFromPicker(PickerWidget picked, Rect preview, Offset at) {
    final geometry = _geometry;
    if (geometry == null || drag.active || !_pickerShown) return;
    unawaited(_closePicker());
    if (_pointer == null) return;
    final item = HomeGridItem.widget(
      _pendingWidget(picked),
      colSpan: picked.spans.columns,
      rowSpan: picked.spans.rows,
    );
    final size = geometry.itemRect(0, item).size;
    final grip = Offset(
      size.width * ((at.dx - preview.left) / preview.width).clamp(0.0, 1.0),
      size.height * ((at.dy - preview.top) / preview.height).clamp(0.0, 1.0),
    );
    drag.start(
      item: item,
      source: -1,
      inFolder: false,
      fromDrawer: true,
      tileRect: at - grip & size,
      global: at,
    );
  }

  @override
  void widgetPlaced(HomeWidget widget) => unawaited(_makeWidget(widget));

  /// Has Android make [pending], and its app set it up when it wants to. Not
  /// made, it leaves home again.
  Future<void> _makeWidget(HomeWidget pending) async {
    final added = await _widgets.add(pending.provider);
    if (added == null) {
      if (mounted) gridController.forgetWidget(pending.id);
      return;
    }
    final (id, info) = added;
    final ready = !info.needsSetup || await _widgets.setup(id);
    if (!mounted) {
      _widgets.remove(id);
      return;
    }
    _widgets.adopt(id, pending.provider);
    // It may have been taken off home meanwhile.
    if (ready && gridController.replaceWidget(pending.id, pending.withId(id))) {
      return;
    }
    gridController.forgetWidget(pending.id);
    _widgets.remove(id);
  }

  @override
  void adjustWidget(HomeWidget widget) {
    resize.exit();
    unawaited(_widgets.setup(widget.id));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      homeGridControllerProvider,
      (before, now) =>
          _slotsChanged(before?.asData?.value.slots, now.asData?.value.slots),
    );
    final contents = ref.watch(
      homeGridControllerProvider.select(
        (value) => (slots: value.asData?.value.slots, hasError: value.hasError),
      ),
    );
    final opacity = widget.contentOpacity;
    final size = MediaQuery.sizeOf(context);
    // Lawnchair's Home screen settings, from the Settings app.
    LauncherProfile.current = LauncherProfile.of(
      ref.watch(shellSettingsProvider.select((settings) => settings.home)),
      darkText: ref.watch(homeDarkTextProvider),
      look: ref.watch(iconLookProvider),
    );
    final content = RepaintBoundary(
      key: _picture.boundary,
      child: _contentFor(
        contents.slots,
        contents.hasError,
        sideways: size.width > size.height,
        size: size,
      ),
    );
    final surface = Offstage(
      offstage: !widget.active,
      child: TickerMode(
        enabled: widget.active,
        child: IgnorePointer(
          ignoring: !widget.interactive,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: _pointerUp,
            child: Stack(
              key: _surfaceKey,
              fit: StackFit.expand,
              children: [
                CustomPaint(painter: HomeBackdropPainter(opacity: opacity)),
                if (LauncherProfile.current.layout.topShadow)
                  CustomPaint(
                    painter: HomeTopShadowPainter(
                      height: 70 * PhoneHomeMetrics(size).dp,
                      opacity: opacity,
                    ),
                  ),
                // A swipe up anywhere on home pulls up the app drawer.
                ShadeDragDetector(
                  behavior: HitTestBehavior.translucent,
                  onStart: _drawerDragStart,
                  onUpdate: _drawerDragUpdate,
                  onEnd: _drawerDragEnd,
                  onCancel: _drawerDragCancel,
                  child: opacity == null
                      ? content
                      : FadeSnapshot(
                          opacity: opacity,
                          moving: widget.turning,
                          child: content,
                        ),
                ),
                HomeAppDrawer(
                  progress: _drawer,
                  onPull: _pullDrawer,
                  onRelease: (velocity) =>
                      _releaseDrawer(velocity, opening: false),
                  onLaunch: _launchFromDrawer,
                  onHold: _holdInDrawer,
                  takeSearch: () {
                    final search = _searchInDrawer;
                    _searchInDrawer = false;
                    return search;
                  },
                ),
                HomeWidgetPicker(
                  progress: _picker,
                  apps: _offered,
                  cells: _widgetCells,
                  onPull: _pullPicker,
                  onRelease: _releasePicker,
                  onClose: _closePicker,
                  onAdd: _addFromPicker,
                  onDrag: _dragFromPicker,
                ),
                HomePopupHost<_OptionsRequest>(
                  request: _options,
                  builder: (context, request, motion) => Consumer(
                    builder: (context, ref, _) {
                      if (_options.value != null) {
                        _shownOptions = _homeOptions();
                      }
                      return _optionsPopup(context, ref, request, motion);
                    },
                  ),
                ),
                HomePopupHost<HomeItemMenuRequest>(
                  request: _menu,
                  builder: _itemMenu,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Home's own text fields type only while the shell takes the keyboard.
    return ValueListenableBuilder<bool>(
      valueListenable: _editing,
      builder: (context, editing, child) => ShellInputRegion(
        debugLabel: 'Home text field',
        active: editing,
        pointerPolicy: ShellPointerPolicy.none,
        keyboardPolicy: ShellKeyboardPolicy.capture,
        child: child!,
      ),
      child: surface,
    );
  }
}

/// The plate behind the dock.
class _DockPlate extends ConsumerWidget {
  const _DockPlate({required this.layout, required this.dp});

  final ShellHomeLayoutSettings layout;
  final double dp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tones = LauncherTones.of(context);
    final color = switch (layout.dockColor) {
      1 => tones.dockAccent,
      2 => ref.watch(wallpaperAccentProvider).color,
      3 => Color(layout.dockColorCustom),
      _ => tones.drawerSheet,
    };
    // Lawnchair's margins are pixels of the panel.
    final pixel = 1 / MediaQuery.devicePixelRatioOf(context);
    return IgnorePointer(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          layout.dockMarginLeft * pixel,
          layout.dockMarginTop * pixel,
          layout.dockMarginRight * pixel,
          layout.dockMarginBottom * pixel,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color.withValues(alpha: layout.dockOpacity),
            borderRadius: BorderRadius.circular(layout.dockRadius * dp),
          ),
        ),
      ),
    );
  }
}

/// Tells a double tap on home's empty background.
class _BackgroundTaps {
  _BackgroundTaps({required this.onDoubleTap});

  final VoidCallback onDoubleTap;

  static const Duration _maxTapDuration = Duration(milliseconds: 260);
  static const Duration _maxInterval = Duration(milliseconds: 360);
  static const double _moveTolerance = 18;
  static const double _distanceTolerance = 72;

  Offset? _start;
  Duration? _startTime;
  bool _valid = false;
  Offset? _lastTap;
  Duration? _lastTapTime;
  DateTime _lastFired = DateTime.fromMillisecondsSinceEpoch(0);

  void down(PointerDownEvent event, {required bool onBackground}) {
    _start = event.position;
    _startTime = event.timeStamp;
    _valid = onBackground;
  }

  void move(PointerMoveEvent event) {
    final start = _start;
    if (start != null && (event.position - start).distance > _moveTolerance) {
      _valid = false;
    }
  }

  void up(PointerUpEvent event) {
    final startTime = _startTime;
    final isTap =
        _valid &&
        startTime != null &&
        event.timeStamp - startTime <= _maxTapDuration;
    _start = null;
    _startTime = null;
    _valid = false;
    if (!isTap) {
      _lastTap = null;
      _lastTapTime = null;
      return;
    }
    final lastTap = _lastTap;
    final lastTime = _lastTapTime;
    if (lastTap != null &&
        lastTime != null &&
        event.timeStamp - lastTime <= _maxInterval &&
        (event.position - lastTap).distance <= _distanceTolerance) {
      _lastTap = null;
      _lastTapTime = null;
      final now = DateTime.now();
      if (now.difference(_lastFired) >= const Duration(seconds: 1)) {
        _lastFired = now;
        onDoubleTap();
      }
      return;
    }
    _lastTap = event.position;
    _lastTapTime = event.timeStamp;
  }

  void reset() {
    _start = null;
    _startTime = null;
    _valid = false;
  }
}

enum _HomeVerticalDrag { shade, drawer }

/// Where home's options open: at the finger, or beside At a Glance, in
/// global coordinates.
typedef _OptionsRequest = ({Offset at, Rect? glance});

class _MenuEntries {
  const _MenuEntries(this.system, this.shortcuts);

  final List<HomePopupEntry> system;
  final List<HomePopupEntry> shortcuts;

  bool get isEmpty => system.isEmpty && shortcuts.isEmpty;
  bool get isNotEmpty => !isEmpty;
}
