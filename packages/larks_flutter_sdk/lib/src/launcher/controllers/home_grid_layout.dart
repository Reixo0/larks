import 'dart:math' as math;
import 'dart:ui';

import '../../local_apps/local_flutter_application.dart';
import '../models/desktop_app.dart';
import '../models/home_grid_item.dart';

/// Pure operations on the home grid's slot list.
///
/// Slots are a row-major list of cells, [columns] wide and paged every
/// `pageSize` cells. An item occupies the cell at its index (its anchor) and
/// the cells its span covers; covered cells stay null. Every operation returns
/// a new list, or null when the change is not possible.
class HomeGridLayout {
  const HomeGridLayout._();

  /// Column count for the current viewport. 4 is the phone-tuned baseline;
  /// [columnsForViewport] raises it on wide panels (set once per layout pass
  /// by the home surface) so pages stay full-bleed instead of overflowing rows.
  static int columns = 5;

  static const double gridGap = 22;

  /// As in Launcher3, home has as many pages as its items fill; an empty
  /// page appears only while an item is dragged past the last.
  static const int minPages = 1;

  /// Tile content is fixed-size (92px icon + label ~= 131 tall), so cells
  /// gain nothing from growing: cap their footprint and let wide panels get
  /// more columns/rows instead. Phone-width viewports stay at 4 columns
  /// with uncapped-equivalent sizes.
  static const double maxTileWidth = 224;
  static const double maxTileHeight = 240;

  /// A cell never gets shorter than its icon and label.
  static const double minTileHeight = 131;
  static const int minRows = 3;
  static const int maxRows = 7;

  /// Column count so tiles stay at or under [maxTileWidth].
  static int columnsForViewport(double width) {
    final cols = ((width + gridGap) / (maxTileWidth + gridGap)).ceil();
    return cols.clamp(4, 14).toInt();
  }

  /// The rows of [tileHeight] that fit in [height]: never more than fit,
  /// and at least one.
  static int rowsForHeight(double height, double tileHeight) {
    // Cells sized to fill the height exactly must not lose a row to rounding.
    final rows = ((height + gridGap) / (tileHeight + gridGap) + 1e-6).floor();
    return rows.clamp(1, maxRows).toInt();
  }

  static int pageCountForSlots(List<HomeGridItem?> slots, int pageSize) {
    if (pageSize <= 0) {
      return minPages;
    }
    return math.max(minPages, (slots.length / pageSize).ceil());
  }

  /// Every application on the grid, folder contents included, in slot order.
  static Iterable<HomeGridItem> appsIn(List<HomeGridItem?> slots) sync* {
    for (final item in slots) {
      if (item != null) yield* item.apps;
    }
  }

  // Catalog ------------------------------------------------------------------

  static List<HomeGridItem?> initialSlotsForApps(
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps,
    List<HomeLayoutSlot?>? savedLayout, {
    Set<String> exclude = const {},
    bool showClock = true,
  }) {
    final appsById = _appItemsById(apps, localApps);
    final clock = HomeGridItem.clock();
    // Apps in the dock are not on the grid.
    final used = <String>{...exclude};
    var slots = <HomeGridItem?>[];

    for (var index = 0; index < (savedLayout?.length ?? 0); index += 1) {
      final slot = savedLayout![index];
      if (slot == null || used.contains(slot.id)) {
        continue;
      }
      final HomeGridItem? item;
      if (slot.id == HomeGridItem.clockId) {
        if (!showClock) continue;
        item = clock.resize(
          colSpan: slot.colSpan ?? clock.colSpan,
          rowSpan: slot.rowSpan ?? clock.rowSpan,
        );
      } else if (slot.id.startsWith(HomeGridItem.widgetIdPrefix)) {
        item = switch (slot.widget) {
          final widget? => HomeGridItem.widget(
            widget,
            colSpan: math.min(slot.colSpan ?? widget.minColSpan, columns),
            rowSpan: slot.rowSpan ?? widget.minRowSpan,
          ),
          null => null,
        };
      } else if (slot.id.startsWith(HomeGridItem.folderIdPrefix)) {
        item = _folderOrSingleApp(slot.id, slot.name ?? '', [
          for (final id in {...?slot.children})
            if (!used.contains(id)) ?appsById[id],
        ]);
      } else {
        item = appsById[slot.id];
      }
      if (item == null) {
        continue;
      }

      final placed = placeItemAt(slots, index, item);
      if (identical(placed, slots)) {
        continue;
      }
      slots = placed;
      used
        ..add(item.id)
        ..addAll(item.apps.map((app) => app.id));
    }

    if (showClock && !used.contains(clock.id)) {
      slots = placeItemInFirstFreeSlot(slots, clock);
    }
    for (final item in appsById.values) {
      if (used.contains(item.id)) {
        continue;
      }
      slots = placeItemAfter(slots, savedLayout?.length ?? 0, item);
    }
    return slots;
  }

  static List<HomeGridItem?> refreshSlotsForApps(
    List<HomeGridItem?> currentSlots,
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps, {
    Set<String> exclude = const {},
  }) {
    final appsById = _appItemsById(apps, localApps);
    final placedIds = <String>{...exclude};
    var next = <HomeGridItem?>[];

    for (var index = 0; index < currentSlots.length; index += 1) {
      final current = currentSlots[index];
      if (current == null || placedIds.contains(current.id)) {
        continue;
      }

      final item = switch (current.type) {
        HomeGridItemType.clock || HomeGridItemType.widget => current,
        HomeGridItemType.app => appsById[current.id],
        HomeGridItemType.folder => _folderOrSingleApp(
          current.id,
          current.folderName!,
          [
            for (final app in current.folderApps)
              if (!placedIds.contains(app.id)) ?appsById[app.id],
          ],
        ),
      };
      if (item == null) {
        continue;
      }

      final placed = placeItemAt(next, index, item);
      next = identical(placed, next)
          ? placeItemInFirstFreeSlot(next, item)
          : placed;
      placedIds
        ..add(item.id)
        ..addAll(item.apps.map((app) => app.id));
    }

    for (final item in appsById.values) {
      if (placedIds.contains(item.id)) {
        continue;
      }
      next = placeItemAfter(next, currentSlots.length, item);
      placedIds.add(item.id);
    }
    return next;
  }

  /// A first home: the clock across the top row, as Lawnchair's At a
  /// Glance, and nothing else on the grid.
  static List<HomeLayoutSlot?> freshLayout() => [
    HomeLayoutSlot(id: HomeGridItem.clockId, colSpan: columns, rowSpan: 1),
  ];

  /// A first dock, as on a phone: phone, messages, browser, camera and
  /// settings, each the first installed app that fits.
  static List<String> defaultDockIds(List<DesktopApp> apps) {
    String? pick(bool Function(DesktopApp app) fits) {
      for (final app in apps) {
        if (fits(app)) return 'app:${app.id}';
      }
      return null;
    }

    bool named(DesktopApp app, String name) => app.name.toLowerCase() == name;
    bool android(DesktopApp app) => app.id.startsWith('larksdroid-');
    return [
      ?pick((app) => app.categories.contains('Telephony')),
      ?(pick((app) => named(app, 'messages')) ??
          pick((app) => app.categories.contains('InstantMessaging'))),
      ?(pick((app) => android(app) && named(app, 'chrome')) ??
          pick(
            (app) =>
                app.categories.contains('WebBrowser') &&
                !app.categories.contains('KDE'),
          )),
      ?(pick((app) => named(app, 'camera')) ??
          pick((app) => app.categories.contains('Photography'))),
      ?(pick((app) => app.id == 'org.larks.Settings.desktop') ??
          pick((app) => app.categories.contains('Settings'))),
    ];
  }

  /// Every installed app, in no particular order.
  static List<HomeGridItem> catalogFor(
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps,
  ) => _appItemsById(apps, localApps).values.toList(growable: false);

  /// The apps of [ids] that are installed, in order, each once.
  static List<HomeGridItem> dockForApps(
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps,
    Iterable<String> ids,
  ) {
    final appsById = _appItemsById(apps, localApps);
    return [
      for (final id in {...ids}) ?appsById[id],
    ];
  }

  static Map<String, HomeGridItem> _appItemsById(
    List<DesktopApp> apps,
    Iterable<LocalFlutterApplication> localApps,
  ) {
    return <String, HomeGridItem>{
      for (final app in apps) 'app:${app.id}': HomeGridItem.app(app),
      for (final app in localApps)
        'local:${app.id}': HomeGridItem.localApp(app),
    };
  }

  /// A folder needs two apps; with one left it becomes that app.
  static HomeGridItem? _folderOrSingleApp(
    String id,
    String name,
    List<HomeGridItem> apps,
  ) {
    return switch (apps.length) {
      0 => null,
      1 => apps.single,
      _ => HomeGridItem.folder(id: id, name: name, apps: apps),
    };
  }

  /// [slots] placed one after another, in order, into the current columns
  /// and pages of [pageSize]: the first layout of an orientation, from the
  /// other's. A widget taller or wider than a page shrinks to fit it.
  static List<HomeGridItem?> reflowSlots(
    List<HomeGridItem?> slots,
    int pageSize,
  ) {
    final rows = math.max(1, pageSize ~/ columns);
    var next = <HomeGridItem?>[];
    var index = 0;
    for (final slot in slots) {
      if (slot == null) continue;
      final item = slot.resize(
        colSpan: math.min(slot.colSpan, columns),
        rowSpan: math.min(slot.rowSpan, rows),
      );
      while (!canPlaceAt(
        next,
        index,
        item,
        pageSize,
        ignoreAnchors: const {},
      )) {
        index += 1;
      }
      next = ensureListLength(next, cellsFor(index, item).last + 1);
      next[index] = item;
      index += 1;
    }
    return next;
  }

  /// [slots] laid out for [fromColumns] x [fromRows] pages, moved to the
  /// current columns and [toRows], as Launcher3's GridSizeMigration does:
  /// each item keeps its page, row and column where it still fits; the rest
  /// go to the first free cells of their page, or after. Widgets shrink to
  /// fit a page.
  static List<HomeGridItem?> regridSlots(
    List<HomeGridItem?> slots, {
    required int fromColumns,
    required int fromRows,
    required int toRows,
  }) {
    final toColumns = columns;
    final fromPage = fromColumns * fromRows;
    final toPage = toColumns * toRows;
    var next = <HomeGridItem?>[];
    final spilled = <({int page, HomeGridItem item})>[];
    void place(int index, HomeGridItem item) {
      next = ensureListLength(next, cellsFor(index, item).last + 1);
      next[index] = item;
    }

    for (var index = 0; index < slots.length; index++) {
      final slot = slots[index];
      if (slot == null) continue;
      final page = index ~/ fromPage;
      final local = index % fromPage;
      final row = local ~/ fromColumns;
      final column = local % fromColumns;
      final item = slot.resize(
        colSpan: math.min(slot.colSpan, toColumns),
        rowSpan: math.min(slot.rowSpan, toRows),
      );
      final target = page * toPage + row * toColumns + column;
      if (column + item.colSpan <= toColumns &&
          row + item.rowSpan <= toRows &&
          canPlaceAt(next, target, item, toPage, ignoreAnchors: const {})) {
        place(target, item);
      } else {
        spilled.add((page: page, item: item));
      }
    }
    for (final (:page, :item) in spilled) {
      var index = page * toPage;
      while (!canPlaceAt(next, index, item, toPage, ignoreAnchors: const {})) {
        index += 1;
      }
      place(index, item);
    }
    return next;
  }

  // Placement ----------------------------------------------------------------

  static List<HomeGridItem?> placeItemAt(
    List<HomeGridItem?> slots,
    int index,
    HomeGridItem item,
  ) {
    if (!itemFitsAtColumn(item, index)) {
      return slots;
    }

    final cells = cellsFor(index, item);
    final blocked = cells.any((cell) => anchorForCell(cell, slots) != null);
    if (blocked) {
      return slots;
    }

    final next = ensureListLength([...slots], cells.last + 1);
    next[index] = item;
    return next;
  }

  static List<HomeGridItem?> placeItemInFirstFreeSlot(
    List<HomeGridItem?> slots,
    HomeGridItem item,
  ) {
    return placeItemAfter(slots, 0, item);
  }

  static List<HomeGridItem?> placeItemAfter(
    List<HomeGridItem?> slots,
    int startIndex,
    HomeGridItem item,
  ) {
    var next = [...slots];
    for (var index = math.max(0, startIndex); ; index += 1) {
      if (!itemFitsAtColumn(item, index)) {
        continue;
      }
      final cells = cellsFor(index, item);
      final blocked = cells.any((cell) => anchorForCell(cell, next) != null);
      if (blocked) {
        continue;
      }
      next = ensureListLength(next, cells.last + 1);
      next[index] = item;
      return next;
    }
  }

  /// [slots] with At a Glance across the first row of the first page; what
  /// was in that row moves to the first free cells it fits.
  static List<HomeGridItem?> withClockOnTop(
    List<HomeGridItem?> slots,
    int pageSize,
  ) {
    var next = withoutClock(slots);
    final moved = <HomeGridItem>[];
    for (var i = 0; i < math.min(columns, next.length); i++) {
      final item = next[i];
      if (item == null) continue;
      moved.add(item);
      next[i] = null;
    }
    next = placeItemAt(
      next,
      0,
      HomeGridItem.clock(colSpan: columns, rowSpan: 1),
    );
    for (final item in moved) {
      next = placeItemOnPage(next, item, 0, pageSize).slots;
    }
    return next;
  }

  /// [slots] without At a Glance, its row left free.
  static List<HomeGridItem?> withoutClock(List<HomeGridItem?> slots) => [
    for (final item in slots) item?.id == HomeGridItem.clockId ? null : item,
  ];

  /// [item] on the first cells it fits on [page] or a later one, which may be
  /// a new page. It shrinks to the grid, or it would never fit.
  static ({List<HomeGridItem?> slots, int index}) placeItemOnPage(
    List<HomeGridItem?> slots,
    HomeGridItem item,
    int page,
    int pageSize,
  ) {
    final fitted = item.resize(
      colSpan: math.min(item.colSpan, columns),
      rowSpan: math.min(item.rowSpan, math.max(1, pageSize ~/ columns)),
    );
    for (var index = page * pageSize; ; index += 1) {
      if (!canPlaceAt(
        slots,
        index,
        fitted,
        pageSize,
        ignoreAnchors: const {},
      )) {
        continue;
      }
      return (slots: placeItemAt(slots, index, fitted), index: index);
    }
  }

  /// [slots] with [widget] in the place and size of the one called [id].
  static List<HomeGridItem?>? replaceWidget(
    List<HomeGridItem?> slots,
    int id,
    HomeWidget widget,
  ) {
    final index = slots.indexWhere((item) => item?.widget?.id == id);
    if (index < 0) return null;
    final old = slots[index]!;
    return [...slots]
      ..[index] = HomeGridItem.widget(
        widget,
        colSpan: old.colSpan,
        rowSpan: old.rowSpan,
      );
  }

  /// The first free cell for a single-cell item at or after [index] on its
  /// page, else anywhere after it.
  static int freeCellNear(List<HomeGridItem?> slots, int index, int pageSize) {
    final pageStart = index - index % pageSize;
    for (var cell = index; cell < pageStart + pageSize; cell += 1) {
      if (anchorForCell(cell, slots) == null) return cell;
    }
    for (var cell = pageStart; cell < index; cell += 1) {
      if (anchorForCell(cell, slots) == null) return cell;
    }
    for (var cell = pageStart + pageSize; ; cell += 1) {
      if (anchorForCell(cell, slots) == null) return cell;
    }
  }

  static bool itemFitsAtColumn(HomeGridItem item, int index) {
    final column = index % columns;
    return column + item.colSpan <= columns;
  }

  static bool itemFitsInPage(
    int index,
    HomeGridItem item,
    int pageSize, {
    int? columns,
  }) {
    final columnCount = columns ?? HomeGridLayout.columns;
    if (index < 0 ||
        pageSize <= 0 ||
        index % columnCount + item.colSpan > columnCount) {
      return false;
    }
    final lastCell =
        index + (item.rowSpan - 1) * columnCount + item.colSpan - 1;
    return index ~/ pageSize == lastCell ~/ pageSize;
  }

  static List<int> cellsFor(int index, HomeGridItem item, {int? columns}) {
    columns ??= HomeGridLayout.columns;
    final baseRow = index ~/ columns;
    final baseColumn = index % columns;
    return [
      for (var row = 0; row < item.rowSpan; row += 1)
        for (var column = 0; column < item.colSpan; column += 1)
          (baseRow + row) * columns + baseColumn + column,
    ];
  }

  static int? anchorForCell(int cell, List<HomeGridItem?> slots) {
    if (cell < 0) return null;
    final row = cell ~/ columns;
    final column = cell % columns;
    // Only anchors in the largest item's footprint can cover this cell.
    // Hit testing and drag placement allocate no temporary cell lists.
    final firstRow = math.max(0, row - HomeGridItem.largestRowSpan + 1);
    final firstColumn = math.max(0, column - HomeGridItem.largestColSpan + 1);
    for (var anchorRow = firstRow; anchorRow <= row; anchorRow++) {
      for (
        var anchorColumn = firstColumn;
        anchorColumn <= column;
        anchorColumn++
      ) {
        final index = anchorRow * columns + anchorColumn;
        if (index >= slots.length) break;
        final item = slots[index];
        if (item != null &&
            row - anchorRow < item.rowSpan &&
            column - anchorColumn < item.colSpan) {
          return index;
        }
      }
    }
    return null;
  }

  static List<HomeGridItem?> ensureListLength(
    List<HomeGridItem?> slots,
    int length,
  ) {
    if (slots.length >= length) {
      return slots;
    }
    return [...slots, for (var i = slots.length; i < length; i += 1) null];
  }

  static bool canPlaceAt(
    List<HomeGridItem?> slots,
    int index,
    HomeGridItem item,
    int pageSize, {
    required Set<int> ignoreAnchors,
  }) {
    if (!itemFitsInPage(index, item, pageSize)) {
      return false;
    }

    for (final cell in cellsFor(index, item)) {
      final occupant = anchorForCell(cell, slots);
      if (occupant != null && !ignoreAnchors.contains(occupant)) {
        return false;
      }
    }
    return true;
  }

  // Moving -------------------------------------------------------------------

  /// Moves the item at [fromIndex] so its anchor lands on [toIndex]. An item
  /// already there trades places with it.
  static bool canMoveSlot(
    List<HomeGridItem?> slots,
    int fromIndex,
    int toIndex,
    int pageSize,
  ) {
    if (fromIndex == toIndex ||
        fromIndex < 0 ||
        toIndex < 0 ||
        fromIndex >= slots.length) {
      return false;
    }

    final source = slots[fromIndex];
    if (source == null) {
      return false;
    }

    final targetAnchor = anchorForCell(toIndex, slots) ?? toIndex;
    if (targetAnchor == fromIndex) {
      return false;
    }
    final target = targetAnchor < slots.length ? slots[targetAnchor] : null;
    if (target == null) {
      return canPlaceAt(
        slots,
        toIndex,
        source,
        pageSize,
        ignoreAnchors: {fromIndex},
      );
    }

    return canPlaceAt(
          slots,
          targetAnchor,
          source,
          pageSize,
          ignoreAnchors: {fromIndex, targetAnchor},
        ) &&
        canPlaceAt(
          slots,
          fromIndex,
          target,
          pageSize,
          ignoreAnchors: {fromIndex, targetAnchor},
        );
  }

  /// Orders cardinal push directions from [delta] = `dropRegionCenter - dragCenter`,
  /// matching Launcher3's `CellLayout.getDirectionVectorForDrop` /
  /// `computeDirectionVector`: holding on the left side of a target (`dx > 0`)
  /// pushes right `(1, 0)`; holding on the right (`dx < 0`) pushes left `(-1, 0)`;
  /// above (`dy > 0`) pushes down `(0, 1)`; below (`dy < 0`) pushes up `(0, -1)`.
  static List<(int, int)> pushDirectionsForOffset(Offset delta) {
    const epsilon = 1e-3;
    final dx = delta.dx;
    final dy = delta.dy;
    final dirs = <(int, int)>[];
    if (dx.abs() >= epsilon || dy.abs() >= epsilon) {
      if (dx.abs() >= dy.abs()) {
        dirs.add((dx > 0 ? 1 : -1, 0));
        if (dy.abs() >= epsilon) {
          dirs.add((0, dy > 0 ? 1 : -1));
        }
      } else {
        dirs.add((0, dy > 0 ? 1 : -1));
        if (dx.abs() >= epsilon) {
          dirs.add((dx > 0 ? 1 : -1, 0));
        }
      }
    }
    for (final fallback in const [(1, 0), (0, 1), (-1, 0), (0, -1)]) {
      if (!dirs.contains(fallback)) dirs.add(fallback);
    }
    return dirs;
  }

  /// Computes a Launcher3-style CellLayout push-reorder solution on the target
  /// page for placing [item] at [toIndex]. Returns a map of displaced item IDs
  /// to their new anchor indices on that page, an empty map if [toIndex] is
  /// already free, or null if no valid layout exists on that page.
  static Map<String, int>? pushReorderSolution(
    List<HomeGridItem?> slots,
    HomeGridItem item,
    int toIndex,
    int pageSize, {
    int? fromIndex,
    int? columns,
    List<(int, int)>? preferredDirections,
  }) {
    final cols = columns ?? HomeGridLayout.columns;
    if (toIndex < 0 || pageSize <= 0 || cols <= 0) return null;
    if (!itemFitsInPage(toIndex, item, pageSize, columns: cols)) return null;
    final page = toIndex ~/ pageSize;
    final pageStart = page * pageSize;
    final rows = pageSize ~/ cols;
    final targetCells = cellsFor(toIndex, item, columns: cols).toSet();

    // Collect existing items on the target page (excluding fromIndex if same page).
    final items = <String, ({HomeGridItem item, int anchor})>{};
    for (var i = pageStart; i < pageStart + pageSize && i < slots.length; i++) {
      if (i == fromIndex) continue;
      final existing = slots[i];
      if (existing == null) continue;
      items[existing.id] = (item: existing, anchor: i);
    }

    // Build initial occupancy map for the page (cell index -> item id).
    final occupied = <int, String>{};
    for (final entry in items.values) {
      for (final cell in cellsFor(entry.anchor, entry.item, columns: cols)) {
        occupied[cell] = entry.item.id;
      }
    }

    // Find colliding items overlapping the target footprint.
    final colliding = <String>{};
    for (final cell in targetCells) {
      final id = occupied[cell];
      if (id != null) {
        // At a Glance (clock widget) is fixed on row 0 on phones and cannot
        // be displaced or overlapped by dragged apps.
        if (id == HomeGridItem.clockId) return null;
        colliding.add(id);
      }
    }
    if (colliding.isEmpty) return const <String, int>{};

    // Preferred push directions: approach direction first (from Launcher3's
    // getDirectionVectorForDrop), then cardinal fallbacks.
    final directions = <(int, int)>[];
    if (preferredDirections != null) {
      for (final dir in preferredDirections) {
        if (!directions.contains(dir)) directions.add(dir);
      }
    }
    for (final dir in const [(1, 0), (0, 1), (-1, 0), (0, -1)]) {
      if (!directions.contains(dir)) directions.add(dir);
    }

    // Helper: try pushing a set of items in direction (dx, dy) recursively.
    Map<String, int>? tryDirectionalPush(int dx, int dy) {
      final positions = <String, int>{
        for (final entry in items.values) entry.item.id: entry.anchor,
      };
      final grid = Map<int, String>.from(occupied);
      // Reserve targetCells for the dragged item.
      final reserved = targetCells;

      bool pushItem(String id, Set<String> visiting) {
        if (id == HomeGridItem.clockId) return false;
        if (!visiting.add(id)) return false;
        final curAnchor = positions[id]!;
        final curItem = items[id]!.item;
        final local = curAnchor - pageStart;
        final nextCol = (local % cols) + dx;
        final nextRow = (local ~/ cols) + dy;
        if (nextCol < 0 ||
            nextRow < 0 ||
            nextCol + curItem.colSpan > cols ||
            nextRow + curItem.rowSpan > rows) {
          return false;
        }
        final nextAnchor = pageStart + nextRow * cols + nextCol;
        final nextCells = cellsFor(nextAnchor, curItem, columns: cols);
        for (final c in nextCells) {
          if (reserved.contains(c)) return false;
        }
        // Clear curItem's old cells temporarily.
        final oldCells = cellsFor(curAnchor, curItem, columns: cols);
        for (final c in oldCells) {
          if (grid[c] == id) grid.remove(c);
        }
        // Push any blockers in nextCells first.
        final blockers = <String>{};
        for (final c in nextCells) {
          final blocker = grid[c];
          if (blocker != null && blocker != id) blockers.add(blocker);
        }
        for (final blocker in blockers) {
          if (!pushItem(blocker, visiting)) {
            return false;
          }
        }
        // Place curItem in nextCells.
        positions[id] = nextAnchor;
        for (final c in nextCells) {
          grid[c] = id;
        }
        return true;
      }

      for (final id in colliding) {
        // Re-check if still colliding with reserved.
        final curAnchor = positions[id]!;
        final curCells = cellsFor(curAnchor, items[id]!.item, columns: cols);
        if (curCells.any(reserved.contains)) {
          if (!pushItem(id, <String>{})) return null;
        }
      }
      return <String, int>{
        for (final entry in items.values)
          if (positions[entry.item.id] != entry.anchor)
            entry.item.id: positions[entry.item.id]!,
      };
    }

    for (final (dx, dy) in directions) {
      final solved = tryDirectionalPush(dx, dy);
      if (solved != null) return solved;
    }

    // Fallback 1: relocate each colliding item to the nearest free area on page.
    final grid = Map<int, String>.from(occupied);
    for (final id in colliding) {
      for (final c in cellsFor(
        items[id]!.anchor,
        items[id]!.item,
        columns: cols,
      )) {
        if (grid[c] == id) grid.remove(c);
      }
    }
    for (final c in targetCells) {
      grid[c] = item.id;
    }
    final relocated = <String, int>{};
    var allPlaced = true;
    for (final id in colliding) {
      final cur = items[id]!;
      final origLocal = cur.anchor - pageStart;
      final origCol = origLocal % cols;
      final origRow = origLocal ~/ cols;
      int? bestAnchor;
      var bestDist = 1 << 30;
      for (var r = 0; r <= rows - cur.item.rowSpan; r++) {
        for (var c = 0; c <= cols - cur.item.colSpan; c++) {
          final cand = pageStart + r * cols + c;
          final candCells = cellsFor(cand, cur.item, columns: cols);
          if (candCells.any(grid.containsKey)) continue;
          final dist =
              (c - origCol) * (c - origCol) + (r - origRow) * (r - origRow);
          if (dist < bestDist) {
            bestDist = dist;
            bestAnchor = cand;
          }
        }
      }
      if (bestAnchor == null) {
        allPlaced = false;
        break;
      }
      relocated[id] = bestAnchor;
      for (final c in cellsFor(bestAnchor, cur.item, columns: cols)) {
        grid[c] = id;
      }
    }
    if (allPlaced) return relocated;

    // Fallback 2: swap with fromIndex if on the same page and single partner.
    if (fromIndex != null &&
        fromIndex ~/ pageSize == page &&
        colliding.length == 1) {
      final partnerId = colliding.first;
      final partner = items[partnerId]!;
      if (itemFitsInPage(fromIndex, partner.item, pageSize, columns: cols)) {
        final swapCells = cellsFor(fromIndex, partner.item, columns: cols);
        final blocked = swapCells.any(
          (c) =>
              targetCells.contains(c) ||
              (occupied[c] != null && occupied[c] != partnerId),
        );
        if (!blocked) {
          return {partnerId: fromIndex};
        }
      }
    }
    return null;
  }

  /// Applies a [pushReorderSolution] map, placing [item] at [toIndex] and
  /// optionally clearing [fromIndex].
  static List<HomeGridItem?> applyPushReorder(
    List<HomeGridItem?> slots,
    HomeGridItem item,
    int toIndex,
    int pageSize,
    Map<String, int> displacements, {
    int? fromIndex,
    int? columns,
  }) {
    final cols = columns ?? HomeGridLayout.columns;
    var maxCell = cellsFor(toIndex, item, columns: cols).reduce(math.max);
    final movedItems = <(int oldAnchor, int newAnchor, HomeGridItem item)>[];
    for (var i = 0; i < slots.length; i++) {
      final existing = slots[i];
      if (existing == null || i == fromIndex) continue;
      final dest = displacements[existing.id];
      if (dest != null) {
        movedItems.add((i, dest, existing));
        final end = cellsFor(dest, existing, columns: cols).reduce(math.max);
        if (end > maxCell) maxCell = end;
      }
    }
    final next = ensureListLength([...slots], maxCell + 1);
    if (fromIndex != null && fromIndex >= 0 && fromIndex < next.length) {
      next[fromIndex] = null;
    }
    for (final (oldAnchor, _, _) in movedItems) {
      next[oldAnchor] = null;
    }
    for (final (_, newAnchor, moved) in movedItems) {
      next[newAnchor] = moved;
    }
    next[toIndex] = item;
    return next;
  }

  /// The anchor an item displaced by a move from [fromIndex] to [toIndex]
  /// had, or null when that cell is empty.
  static int? swapPartner(
    List<HomeGridItem?> slots,
    int fromIndex,
    int toIndex,
  ) {
    final anchor = anchorForCell(toIndex, slots);
    return anchor == fromIndex ? null : anchor;
  }

  static List<HomeGridItem?>? moveSlot(
    List<HomeGridItem?> slots,
    int fromIndex,
    int toIndex,
    int pageSize, {
    int? columns,
    List<(int, int)>? preferredDirections,
  }) {
    if (fromIndex < 0 || fromIndex >= slots.length || toIndex < 0) return null;
    final source = slots[fromIndex];
    if (source == null || fromIndex == toIndex) return null;
    final solution = pushReorderSolution(
      slots,
      source,
      toIndex,
      pageSize,
      fromIndex: fromIndex,
      columns: columns,
      preferredDirections: preferredDirections,
    );
    if (solution == null) return null;
    return applyPushReorder(
      slots,
      source,
      toIndex,
      pageSize,
      solution,
      fromIndex: fromIndex,
      columns: columns,
    );
  }

  // Resizing -----------------------------------------------------------------

  /// Whether the item at [index] can take [colSpan] x [rowSpan] with its
  /// anchor moved to [anchor]: a widget grows from its left or top edge by
  /// moving its anchor. The anchor stays on the item's page.
  static bool canResizeSlot(
    List<HomeGridItem?> slots,
    int index,
    int anchor,
    int colSpan,
    int rowSpan,
    int pageSize,
  ) {
    if (index < 0 || index >= slots.length || anchor < 0) {
      return false;
    }

    final source = slots[index];
    if (source == null || !source.resizable) {
      return false;
    }
    if (anchor ~/ pageSize != index ~/ pageSize ||
        colSpan < source.minColSpan ||
        colSpan > source.maxColSpan ||
        rowSpan < source.minRowSpan ||
        rowSpan > source.maxRowSpan) {
      return false;
    }

    final resized = source.resize(colSpan: colSpan, rowSpan: rowSpan);
    return canPlaceAt(slots, anchor, resized, pageSize, ignoreAnchors: {index});
  }

  static List<HomeGridItem?>? resizeSlot(
    List<HomeGridItem?> slots,
    int index,
    int anchor,
    int colSpan,
    int rowSpan,
    int pageSize,
  ) {
    if (!canResizeSlot(slots, index, anchor, colSpan, rowSpan, pageSize)) {
      return null;
    }

    final resized = slots[index]!.resize(colSpan: colSpan, rowSpan: rowSpan);
    final next = ensureListLength([
      ...slots,
    ], cellsFor(anchor, resized).last + 1);
    next[index] = null;
    next[anchor] = resized;
    return next;
  }

  // Folders ------------------------------------------------------------------

  /// Whether dropping the item at [fromIndex] on [targetIndex] makes or fills
  /// a folder: an app dropped on another app or on a folder.
  static bool canMerge(
    List<HomeGridItem?> slots,
    int fromIndex,
    int targetIndex,
  ) {
    if (fromIndex == targetIndex ||
        fromIndex < 0 ||
        fromIndex >= slots.length ||
        targetIndex < 0 ||
        targetIndex >= slots.length) {
      return false;
    }
    final source = slots[fromIndex];
    final target = slots[targetIndex];
    return source != null &&
        source.isApp &&
        target != null &&
        (target.isApp || target.isFolder);
  }

  /// Drops the app at [fromIndex] on [targetIndex]. Two apps become a new
  /// folder [folderId] named [folderName] in the target's cell; a folder
  /// takes the app as its last entry.
  static List<HomeGridItem?>? merge(
    List<HomeGridItem?> slots,
    int fromIndex,
    int targetIndex, {
    required String folderId,
    required String folderName,
  }) {
    if (!canMerge(slots, fromIndex, targetIndex)) {
      return null;
    }
    final next = [...slots];
    next[targetIndex] = _withApp(
      slots[targetIndex]!,
      slots[fromIndex]!,
      folderId: folderId,
      folderName: folderName,
    );
    next[fromIndex] = null;
    return next;
  }

  static HomeGridItem _withApp(
    HomeGridItem target,
    HomeGridItem app, {
    required String folderId,
    required String folderName,
  }) {
    return target.isFolder
        ? target.withFolder(apps: [...target.folderApps, app])
        : HomeGridItem.folder(
            id: folderId,
            name: folderName,
            apps: [target, app],
          );
  }

  /// Takes [appId] out of the folder at [folderIndex]. A folder left with
  /// one app becomes that app, in the folder's cell.
  static ({List<HomeGridItem?> slots, HomeGridItem app})? takeFromFolder(
    List<HomeGridItem?> slots,
    int folderIndex,
    String appId,
  ) {
    final folder = folderIndex >= 0 && folderIndex < slots.length
        ? slots[folderIndex]
        : null;
    if (folder == null || !folder.isFolder) {
      return null;
    }
    final app = folder.folderApps.where((item) => item.id == appId).firstOrNull;
    if (app == null) {
      return null;
    }
    final next = [...slots];
    next[folderIndex] = _folderOrSingleApp(folder.id, folder.folderName!, [
      for (final item in folder.folderApps)
        if (item.id != appId) item,
    ]);
    return (slots: next, app: app);
  }

  /// Moves [appId] out of the folder at [folderIndex] to the grid. It lands
  /// on [toIndex] when that cell is free, else in the nearest free cell.
  static List<HomeGridItem?>? moveOutOfFolder(
    List<HomeGridItem?> slots,
    int folderIndex,
    String appId,
    int toIndex,
    int pageSize,
  ) {
    final taken = takeFromFolder(slots, folderIndex, appId);
    if (taken == null) {
      return null;
    }
    final cell = freeCellNear(taken.slots, toIndex, pageSize);
    final next = ensureListLength([...taken.slots], cell + 1);
    next[cell] = taken.app;
    return next;
  }

  /// Moves [appId] from the folder at [folderIndex] into the app or folder
  /// at [targetIndex].
  static List<HomeGridItem?>? moveFromFolderInto(
    List<HomeGridItem?> slots,
    int folderIndex,
    String appId,
    int targetIndex, {
    required String folderId,
    required String folderName,
  }) {
    if (folderIndex == targetIndex) {
      return null;
    }
    final target = targetIndex >= 0 && targetIndex < slots.length
        ? slots[targetIndex]
        : null;
    if (target == null || !(target.isApp || target.isFolder)) {
      return null;
    }
    final taken = takeFromFolder(slots, folderIndex, appId);
    if (taken == null) {
      return null;
    }
    final next = [...taken.slots];
    next[targetIndex] = _withApp(
      target,
      taken.app,
      folderId: folderId,
      folderName: folderName,
    );
    return next;
  }

  /// Moves [appId] to [position] within the folder at [folderIndex].
  static List<HomeGridItem?>? reorderFolder(
    List<HomeGridItem?> slots,
    int folderIndex,
    String appId,
    int position,
  ) {
    final folder = slots[folderIndex];
    if (folder == null || !folder.isFolder) {
      return null;
    }
    final apps = [...folder.folderApps];
    final from = apps.indexWhere((item) => item.id == appId);
    if (from < 0) {
      return null;
    }
    final to = position.clamp(0, apps.length - 1).toInt();
    if (from == to) {
      return null;
    }
    apps.insert(to, apps.removeAt(from));
    return [...slots]..[folderIndex] = folder.withFolder(apps: apps);
  }

  static List<HomeGridItem?>? renameFolder(
    List<HomeGridItem?> slots,
    int folderIndex,
    String name,
  ) {
    final folder = slots[folderIndex];
    if (folder == null || !folder.isFolder || folder.folderName == name) {
      return null;
    }
    return [...slots]..[folderIndex] = folder.withFolder(name: name);
  }

  /// A folder id no slot uses yet.
  static String newFolderId(List<HomeGridItem?> slots) {
    final used = {for (final item in slots) ?item?.id};
    var seed = DateTime.now().microsecondsSinceEpoch;
    while (used.contains(
      '${HomeGridItem.folderIdPrefix}${seed.toRadixString(36)}',
    )) {
      seed += 1;
    }
    return '${HomeGridItem.folderIdPrefix}${seed.toRadixString(36)}';
  }

  // Dock ---------------------------------------------------------------------

  /// Moves the app at grid [fromIndex] into the dock at [position]. With
  /// the dock at [capacity], it trades places with the app at [position].
  static ({List<HomeGridItem?> slots, List<HomeGridItem> dock})? moveToDock(
    List<HomeGridItem?> slots,
    List<HomeGridItem> dock,
    int fromIndex,
    int position,
    int capacity,
  ) {
    final app = fromIndex >= 0 && fromIndex < slots.length
        ? slots[fromIndex]
        : null;
    if (app == null || !app.isApp || position < 0) {
      return null;
    }
    final nextSlots = [...slots];
    final nextDock = [...dock];
    if (dock.length < capacity) {
      nextSlots[fromIndex] = null;
      nextDock.insert(position.clamp(0, dock.length), app);
    } else {
      if (position >= dock.length) {
        return null;
      }
      nextSlots[fromIndex] = dock[position];
      nextDock[position] = app;
    }
    return (slots: nextSlots, dock: nextDock);
  }

  /// Moves [appId] out of the folder at [folderIndex] into the dock at
  /// [position], when the dock has room below [capacity].
  static ({List<HomeGridItem?> slots, List<HomeGridItem> dock})?
  moveFromFolderToDock(
    List<HomeGridItem?> slots,
    List<HomeGridItem> dock,
    int folderIndex,
    String appId,
    int position,
    int capacity,
  ) {
    if (dock.length >= capacity || position < 0) {
      return null;
    }
    final taken = takeFromFolder(slots, folderIndex, appId);
    if (taken == null) {
      return null;
    }
    final nextDock = [...dock]
      ..insert(position.clamp(0, dock.length), taken.app);
    return (slots: taken.slots, dock: nextDock);
  }

  static List<HomeGridItem>? reorderDock(
    List<HomeGridItem> dock,
    int from,
    int to,
  ) {
    if (from < 0 || from >= dock.length) {
      return null;
    }
    final next = [...dock];
    final app = next.removeAt(from);
    next.insert(to.clamp(0, next.length), app);
    return next;
  }

  /// Moves the dock's app at [position] to the free grid cell [toIndex].
  static ({List<HomeGridItem?> slots, List<HomeGridItem> dock})? moveFromDock(
    List<HomeGridItem?> slots,
    List<HomeGridItem> dock,
    int position,
    int toIndex,
  ) {
    if (position < 0 || position >= dock.length) {
      return null;
    }
    final placed = placeItemAt(slots, toIndex, dock[position]);
    if (identical(placed, slots)) {
      return null;
    }
    return (slots: placed, dock: [...dock]..removeAt(position));
  }

  /// Drops the dock's app at [position] on the app or folder at
  /// [targetIndex], as [merge] does.
  static ({List<HomeGridItem?> slots, List<HomeGridItem> dock})? mergeFromDock(
    List<HomeGridItem?> slots,
    List<HomeGridItem> dock,
    int position,
    int targetIndex, {
    required String folderId,
    required String folderName,
  }) {
    final target = targetIndex >= 0 && targetIndex < slots.length
        ? slots[targetIndex]
        : null;
    if (position < 0 ||
        position >= dock.length ||
        target == null ||
        !(target.isApp || target.isFolder)) {
      return null;
    }
    final next = [...slots];
    next[targetIndex] = _withApp(
      target,
      dock[position],
      folderId: folderId,
      folderName: folderName,
    );
    return (slots: next, dock: [...dock]..removeAt(position));
  }

  // Removing and adding --------------------------------------------------------

  /// Takes the item [id] off home: from the dock, the grid or a folder. A
  /// folder goes with its apps. [removed] lists the apps that left.
  static ({
    List<HomeGridItem?> slots,
    List<HomeGridItem> dock,
    Set<String> removed,
  })?
  removeFromHome(
    List<HomeGridItem?> slots,
    List<HomeGridItem> dock,
    String id,
  ) {
    final docked = dock.indexWhere((app) => app.id == id);
    if (docked >= 0) {
      return (slots: slots, dock: [...dock]..removeAt(docked), removed: {id});
    }
    for (var index = 0; index < slots.length; index += 1) {
      final item = slots[index];
      if (item == null || item.type == HomeGridItemType.clock) {
        continue;
      }
      if (item.id == id) {
        return (
          slots: [...slots]..[index] = null,
          dock: dock,
          removed: {for (final app in item.apps) app.id},
        );
      }
      if (item.isFolder && item.folderApps.any((app) => app.id == id)) {
        final taken = takeFromFolder(slots, index, id);
        return taken == null
            ? null
            : (slots: taken.slots, dock: dock, removed: {id});
      }
    }
    return null;
  }

  /// Lawnchair's Clear home screen: every page's items go, the dock stays.
  /// At a Glance is a setting of its own, not an item.
  static ({List<HomeGridItem?> slots, Set<String> removed}) clearPages(
    List<HomeGridItem?> slots,
  ) => (
    slots: [
      for (final item in slots)
        item?.type == HomeGridItemType.clock ? item : null,
    ],
    removed: {
      for (final item in slots.nonNulls)
        if (item.type != HomeGridItemType.clock)
          for (final app in item.apps) app.id,
    },
  );

  static double rectOverlapArea(Rect a, Rect b) {
    final left = math.max(a.left, b.left);
    final right = math.min(a.right, b.right);
    final top = math.max(a.top, b.top);
    final bottom = math.min(a.bottom, b.bottom);
    if (right <= left || bottom <= top) {
      return 0;
    }
    return (right - left) * (bottom - top);
  }
}
