import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/taskbar.dart' show normalizedAppId;

import '../../launcher/android_widget_link.dart';
import '../../launcher/android_widgets.dart';
import 'desk_items.dart';

@immutable
class DeskItemsState {
  const DeskItemsState({required this.items, required this.locked});
  final List<DeskItem> items;

  /// Nothing is added, moved or removed.
  final bool locked;
}

/// The cells of a monitor's desktop, in scene coordinates.
@immutable
class DeskGrid {
  const DeskGrid(this.area, this.cells);

  /// Launcher3's desktop cells on CapivaOS, 190 by 110; stretched to fill.
  factory DeskGrid.of(Rect area) => DeskGrid(area, (
    columns: (area.width / 190).round().clamp(1, 60),
    rows: (area.height / 110).round().clamp(1, 60),
  ));

  final Rect area;
  final DeskCells cells;

  Size get cell => Size(area.width / cells.columns, area.height / cells.rows);

  Rect rect(DeskPlace place) => Rect.fromLTWH(
    area.left + place.column * cell.width,
    area.top + place.row * cell.height,
    place.columns * cell.width,
    place.rows * cell.height,
  );

  /// The place of a [columns] by [rows] item whose corner is at [corner].
  DeskPlace near(Offset corner, {int columns = 1, int rows = 1}) => (
    column: ((corner.dx - area.left) / cell.width).round().clamp(
      0,
      (cells.columns - columns).clamp(0, cells.columns),
    ),
    row: ((corner.dy - area.top) / cell.height).round().clamp(
      0,
      (cells.rows - rows).clamp(0, cells.rows),
    ),
    columns: columns,
    rows: rows,
  );

  @override
  bool operator ==(Object other) =>
      other is DeskGrid && other.area == area && other.cells == cells;
  @override
  int get hashCode => Object.hash(area, cells);
}

/// What stands on the desktop; kept in `~/.config/larks/desktop.json`.
final deskItemsProvider = NotifierProvider<DeskItems, DeskItemsState>(
  DeskItems.new,
);

class DeskItems extends Notifier<DeskItemsState> {
  /// The desktop's as last laid out.
  DeskGrid grid = DeskGrid.of(const Rect.fromLTWH(0, 0, 1900, 990));

  AndroidWidgets get _widgets => ref.read(androidWidgetsProvider);

  File? _file() {
    final home = Platform.environment['HOME'];
    return home == null ? null : File('$home/.config/larks/desktop.json');
  }

  @override
  DeskItemsState build() {
    final widgets = ref.watch(androidWidgetsProvider);
    widgets.onGone.add(_gone);
    ref.onDispose(() => widgets.onGone.remove(_gone));
    try {
      final data = jsonDecode(_file()!.readAsStringSync());
      final items = data is Map ? data['items'] : null;
      if (items is List) {
        final seen = <String>{};
        return DeskItemsState(
          items: List.unmodifiable([
            for (final json in items)
              if (DeskItem.fromJson(json) case final item?)
                // One Android never made is not kept.
                if ((item.kind != DeskItemKind.widget ||
                        HomeWidget.fromJson(item.widget) != null) &&
                    seen.add(item.id))
                  item,
          ]),
          locked: data['locked'] == true,
        );
      }
    } on Object {
      // Never changed, or unreadable.
    }
    return const DeskItemsState(items: [DeskItem.clock], locked: false);
  }

  void lock(bool locked) => _set(state.items, locked);

  void change(List<DeskItem> Function(List<DeskItem> items) by) {
    final items = by(state.items);
    if (!identical(items, state.items)) _set(items, state.locked);
  }

  /// Puts [item] at [at], or in the first free place.
  void add(DeskItem item, {Offset? at}) => change((items) {
    if (items.any((other) => other.id == item.id)) return items;
    if (at != null) {
      final place = grid.near(
        at - grid.cell.center(Offset.zero),
        columns: item.columns,
        rows: item.rows,
      );
      final placed = [...items, item.at(place)];
      if (deskDrop(
        placed,
        deskPlaces(items, grid.cells),
        item.id,
        place,
      ).allowed) {
        return placed;
      }
    }
    return deskAdded(
      items,
      item,
      grid.cells,
      last: item.kind == DeskItemKind.trash,
    );
  });

  /// What was dragged here from the launcher or a window, let go at [at].
  void bring(Iterable<DeskItem> brought, Offset at) {
    if (state.locked || !grid.area.contains(at)) return;
    change(
      (items) => brought.fold(
        items,
        (items, item) => deskBrought(items, grid.cells, item, under(at)),
      ),
    );
  }

  DeskPlace under(Offset at) => grid.near(at - grid.cell.center(Offset.zero));

  void arrange() {
    final names = {
      for (final item
          in ref.read(homeGridControllerProvider).value?.known ??
              const <HomeGridItem>[])
        if (item.app case final app?) normalizedAppId(app.id): app.name,
    };
    change(
      (items) => deskArranged(
        items,
        grid.cells,
        (item) => switch (item.kind) {
          DeskItemKind.folder => item.name,
          DeskItemKind.file => item.name,
          _ => names[normalizedAppId(item.apps.single)] ?? item.apps.single,
        },
      ),
    );
  }

  void remove(DeskItem item) {
    change((items) => [...items.where((other) => other.id != item.id)]);
    final id = HomeWidget.fromJson(item.widget)?.id;
    if (id != null) _widgets.remove(id);
  }

  /// Adds a new widget of [info], and has Android make it; not made, it
  /// leaves again.
  Future<void> addWidget(AndroidWidgetInfo info, WidgetSpans spans) async {
    final pending = HomeWidget(
      id: _widgets.pendingId(),
      provider: info.provider,
      label: info.label,
      minColSpan: spans.minColumns,
      minRowSpan: spans.minRows,
      maxColSpan: spans.maxColumns,
      maxRowSpan: spans.maxRows,
      adjustable: info.adjustable,
    );
    final waiting = 'widget:${pending.id}';
    add(
      DeskItem(
        id: waiting,
        kind: DeskItemKind.widget,
        columns: spans.columns,
        rows: spans.rows,
        widget: pending.toJson(),
      ),
    );
    bool there() => state.items.any((item) => item.id == waiting);
    if (!there()) return;
    final added = await _widgets.add(pending.provider);
    final id = added?.$1;
    final ready =
        added != null && (!added.$2.needsSetup || await _widgets.setup(id!));
    if (!ref.mounted) {
      if (id != null) _widgets.remove(id);
      return;
    }
    if (ready && there()) {
      _widgets.adopt(id!, pending.provider);
      change(
        (items) => [
          for (final item in items)
            if (item.id == waiting)
              DeskItem(
                id: 'widget:$id',
                kind: DeskItemKind.widget,
                widget: pending.withId(id).toJson(),
              ).at(item.place)
            else
              item,
        ],
      );
      return;
    }
    change((items) => [...items.where((item) => item.id != waiting)]);
    if (id != null) _widgets.remove(id);
  }

  void _gone(int id) => change(
    (items) => items.any((item) => item.id == 'widget:$id')
        ? [...items.where((item) => item.id != 'widget:$id')]
        : items,
  );

  void _set(List<DeskItem> items, bool locked) {
    state = DeskItemsState(items: List.unmodifiable(items), locked: locked);
    try {
      final file = _file()!;
      file.parent.createSync(recursive: true);
      final fresh = File('${file.path}.new')
        ..writeAsStringSync(
          jsonEncode({
            'items': [for (final item in state.items) item.toJson()],
            if (locked) 'locked': true,
          }),
        );
      fresh.renameSync(file.path);
    } on Object {
      // Not saved: it still holds for this session.
    }
  }
}

/// The desktop folder asked to open, to type its name when [naming].
typedef DeskFolderRequest = ({String id, bool naming});

final deskFolderRequestProvider =
    NotifierProvider<DeskFolderRequests, DeskFolderRequest?>(
      DeskFolderRequests.new,
    );

class DeskFolderRequests extends Notifier<DeskFolderRequest?> {
  @override
  DeskFolderRequest? build() => null;

  void open(String id, {bool naming = false}) =>
      state = (id: id, naming: naming);
  void done() => state = null;
}

/// Whether the trash holds anything.
final trashFullProvider = StreamProvider.autoDispose<bool>((ref) async* {
  final folder = trashFolder();
  while (true) {
    Stream<FileSystemEvent>? changes;
    var full = false;
    try {
      if (folder.existsSync()) {
        changes = folder.watch();
        full = !await folder.list().isEmpty;
      }
    } on FileSystemException {
      changes = null;
    }
    yield full;
    if (changes == null) {
      await Future<void>.delayed(const Duration(minutes: 1));
      continue;
    }
    try {
      await changes.first;
      // Many files at once are one change.
      await Future<void>.delayed(const Duration(milliseconds: 300));
    } on Object {
      await Future<void>.delayed(const Duration(minutes: 1));
    }
  }
});

/// Where every Linux app puts what it throws away.
Directory trashFolder() {
  final data = Platform.environment['XDG_DATA_HOME'];
  return Directory(
    '${data == null || data.isEmpty ? '${Platform.environment['HOME']}/.local/share' : data}'
    '/Trash/files',
  );
}
