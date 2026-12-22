import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/applications.dart';

import 'glance_cards.dart';
import 'home_drag_controller.dart';
import 'home_grid_geometry.dart';
import 'home_resize_controller.dart';

/// What home's tiles ask of the surface, and the state they present.
abstract interface class HomeInteractions {
  HomeDragController get drag;
  HomeResizeController get resize;
  HomeFolderController get folders;

  /// The items window transitions draw in home's place.
  ValueListenable<Set<String>> get hiddenItems;

  /// Opens [app] from its icon at [iconRect], in global coordinates.
  void launch(HomeGridItem app, Rect iconRect);

  void openFolder(HomeGridItem folder, Rect iconRect);

  /// Opens the setup screen of [widget], on home already.
  void adjustWidget(HomeWidget widget);

  /// A tap on At a Glance's [card], at [rect] in global coordinates.
  void tapGlance(GlanceCardKind card, Rect rect);

  /// A long press on [item], anchored at [index] (or held in the folder
  /// at [index], or at [index] in the dock), whose tile is at [tileRect] in
  /// global coordinates.
  void hold(
    HomeGridItem item,
    int index,
    Rect tileRect,
    Offset pointer, {
    bool inFolder = false,
    bool inDock = false,
  });
}

/// Provides [HomeInteractions] to the tiles below.
class HomeInteractionScope extends InheritedWidget {
  const HomeInteractionScope({
    super.key,
    required this.interactions,
    required super.child,
  });

  final HomeInteractions interactions;

  static HomeInteractions of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<HomeInteractionScope>()!
      .interactions;

  @override
  bool updateShouldNotify(HomeInteractionScope oldWidget) =>
      interactions != oldWidget.interactions;
}

/// What the gesture controllers need from the surface.
abstract interface class HomeGridHost {
  /// The grid as last loaded, null while loading.
  HomeGridState? get grid;
  HomeGridController get gridController;

  /// The pager's layout, null before its first.
  HomeGridGeometry? get geometry;

  /// The dock's layout, in global coordinates; null before its first.
  HomeDockGeometry? get dock;

  /// Launcher3's Remove drop target while a drag shows it, in global
  /// coordinates; null where home has none.
  Rect? get removeTarget;

  Offset globalToGrid(Offset global);
  Rect gridToGlobal(Rect rect);

  /// Moves to the next page in [direction], when there is one.
  void turnPage(int direction);

  /// The name a new folder of [apps] starts with.
  String folderNameFor(List<HomeGridItem> apps);

  HomeFolderController get folders;

  /// [widget], dragged out of the picker, is on home: Android has yet to
  /// make it.
  void widgetPlaced(HomeWidget widget);

  /// Opens Phone Settings at [page].
  void openSettings(String page);
}

/// The open folder.
@immutable
class HomeOpenFolder {
  const HomeOpenFolder({required this.id, required this.origin});

  final String id;

  /// The folder's icon on the grid, in global coordinates: the panel grows
  /// out of it and shrinks back into it.
  final Rect origin;
}

/// Where the open folder's panel draws its apps, in global coordinates.
abstract interface class HomeFolderLayout {
  Rect get bounds;

  /// The position under [global], clamped to the folder's apps.
  int positionAt(Offset global);
  Rect tileRect(int position);
}

class HomeFolderController {
  final open = ValueNotifier<HomeOpenFolder?>(null);

  /// Open progress [0..1] driven by [HomeFolderPanel]'s spring, used to scale
  /// the workspace and dock to Lawnchair 16's `LAUNCHER_SCALE` (0.975).
  final progress = ValueNotifier<double>(0);

  /// Incremented by [closeImmediately] so [HomeFolderPanel] snaps closed even
  /// if [open] was already null during a mid-flight close spring.
  final snapCloseToken = ValueNotifier<int>(0);

  /// The panel's layout while it is shown.
  HomeFolderLayout? layout;

  void show(String id, Rect origin) {
    open.value = HomeOpenFolder(id: id, origin: origin);
  }

  void close() {
    open.value = null;
  }

  void closeImmediately() {
    if (open.value == null && progress.value == 0) return;
    open.value = null;
    progress.value = 0;
    snapCloseToken.value += 1;
  }

  void dispose() {
    open.dispose();
    progress.dispose();
    snapCloseToken.dispose();
  }
}
