/// What stands on a monitor's desktop, and in which cells. Without Flutter,
/// so `dart test` can run it.
library;

import 'dart:math' as math;

import 'package:larks_flutter_sdk/taskbar_ids.dart';

enum DeskItemKind { app, folder, file, trash, clock, widget }

typedef DeskCells = ({int columns, int rows});
typedef DeskPlace = ({int column, int row, int columns, int rows});

class DeskItem {
  const DeskItem({
    required this.id,
    required this.kind,
    this.column = 0,
    this.row = 0,
    this.columns = 1,
    this.rows = 1,
    this.apps = const [],
    this.name = '',
    this.widget,
    this.path = '',
  });

  /// Stands for a file or folder, which stays where it is.
  factory DeskItem.file(String path) =>
      DeskItem(
        id: 'file:$path',
        kind: DeskItemKind.file,
        name: path.split('/').last,
        path: path,
      );

  factory DeskItem.app(String appId) => DeskItem(
    id: 'app:${normalizedAppId(appId)}',
    kind: DeskItemKind.app,
    apps: [appId],
  );

  static const clock = DeskItem(
    id: 'clock',
    kind: DeskItemKind.clock,
    columns: 3,
    rows: 3,
  );
  static const trash = DeskItem(id: 'trash', kind: DeskItemKind.trash);

  static DeskItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final kind = DeskItemKind.values.asNameMap()[json['kind']];
    if (id is! String || id.isEmpty || kind == null) return null;
    int number(String key, int least) => switch (json[key]) {
      final int value when value >= least && value < 1000 => value,
      _ => least,
    };
    final apps = json['apps'];
    final name = json['name'];
    final widget = json['widget'];
    final path = json['path'];
    final item = DeskItem(
      id: id,
      kind: kind,
      column: number('column', 0),
      row: number('row', 0),
      columns: number('columns', 1),
      rows: number('rows', 1),
      apps: [if (apps is List) ...apps.whereType<String>()],
      name: name is String ? name : '',
      widget: widget is Map ? widget.cast<String, Object?>() : null,
      path: path is String ? path : '',
    );
    if (kind == DeskItemKind.file && !item.path.startsWith('/')) return null;
    if (kind == DeskItemKind.app && item.apps.length != 1) return null;
    if (kind == DeskItemKind.widget && item.widget == null) return null;
    return item;
  }

  final String id;
  final DeskItemKind kind;
  final int column;
  final int row;
  final int columns;
  final int rows;

  /// Its one application, or a folder's.
  final List<String> apps;

  /// A folder's; empty for the default one.
  final String name;

  /// An Android widget, as the phone's home saves it.
  final Map<String, Object?>? widget;

  /// Of a file.
  final String path;

  DeskPlace get place =>
      (column: column, row: row, columns: columns, rows: rows);

  DeskItem at(DeskPlace place) => DeskItem(
    id: id,
    kind: kind,
    column: place.column,
    row: place.row,
    columns: place.columns,
    rows: place.rows,
    apps: apps,
    name: name,
    widget: widget,
    path: path,
  );

  DeskItem holding(List<String> apps) => DeskItem(
    id: id,
    kind: kind,
    column: column,
    row: row,
    apps: List.unmodifiable(apps),
    name: name,
  );

  DeskItem named(String name) => DeskItem(
    id: id,
    kind: kind,
    column: column,
    row: row,
    apps: apps,
    name: name,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'column': column,
    'row': row,
    if (columns > 1) 'columns': columns,
    if (rows > 1) 'rows': rows,
    if (apps.isNotEmpty) 'apps': apps,
    if (name.isNotEmpty) 'name': name,
    'widget': ?widget,
    if (path.isNotEmpty) 'path': path,
  };
}

bool deskOverlap(DeskPlace a, DeskPlace b) =>
    a.column < b.column + b.columns &&
    b.column < a.column + a.columns &&
    a.row < b.row + b.rows &&
    b.row < a.row + a.rows;

DeskPlace _within(DeskPlace place, DeskCells cells) {
  final columns = place.columns.clamp(1, cells.columns);
  final rows = place.rows.clamp(1, cells.rows);
  return (
    column: place.column.clamp(0, cells.columns - columns),
    row: place.row.clamp(0, cells.rows - rows),
    columns: columns,
    rows: rows,
  );
}

/// The first free place for [columns] by [rows], down each column from the
/// left; null on a full desktop.
DeskPlace? freePlace(
  Iterable<DeskPlace> taken,
  DeskCells cells, {
  int columns = 1,
  int rows = 1,
}) {
  final wide = math.min(columns, cells.columns);
  final tall = math.min(rows, cells.rows);
  for (var column = 0; column + wide <= cells.columns; column++) {
    for (var row = 0; row + tall <= cells.rows; row++) {
      final place = (column: column, row: row, columns: wide, rows: tall);
      if (!taken.any((other) => deskOverlap(place, other))) return place;
    }
  }
  return null;
}

/// Where every item stands on a desktop of [cells]: in its own place when it
/// fits, else in a free one. What has no room at all is left out; the saved
/// places stay for a larger monitor.
Map<String, DeskPlace> deskPlaces(List<DeskItem> items, DeskCells cells) {
  final places = <String, DeskPlace>{};
  final displaced = <DeskItem>[];
  for (final item in items) {
    final place = _within(item.place, cells);
    if (place != item.place ||
        places.values.any((o) => deskOverlap(place, o))) {
      displaced.add(item);
    } else {
      places[item.id] = place;
    }
  }
  for (final item in displaced) {
    final wanted = _within(item.place, cells);
    final place = places.values.any((other) => deskOverlap(wanted, other))
        ? freePlace(
            places.values,
            cells,
            columns: item.columns,
            rows: item.rows,
          )
        : wanted;
    if (place != null) places[item.id] = place;
  }
  return places;
}

/// [items] with [item] in the first free place; unchanged when there is none
/// or it is there already.
List<DeskItem> deskAdded(
  List<DeskItem> items,
  DeskItem item,
  DeskCells cells, {
  bool last = false,
}) {
  if (items.any((other) => other.id == item.id)) return items;
  final taken = deskPlaces(items, cells).values;
  final corner = (
    column: cells.columns - 1,
    row: cells.rows - 1,
    columns: 1,
    rows: 1,
  );
  final place = last && !taken.any((other) => deskOverlap(corner, other))
      ? corner
      : freePlace(taken, cells, columns: item.columns, rows: item.rows);
  return place == null ? items : [...items, item.at(place)];
}

/// What dropping [id] in [to] does: an application over another, or over a
/// folder, goes in with it ([onto]); any other taken place refuses it.
({bool allowed, String? onto}) deskDrop(
  List<DeskItem> items,
  Map<String, DeskPlace> places,
  String id,
  DeskPlace to,
) {
  final hit = [
    for (final MapEntry(:key, :value) in places.entries)
      if (key != id && deskOverlap(value, to)) key,
  ];
  if (hit.isEmpty) return (allowed: true, onto: null);
  DeskItemKind? kind(String id) =>
      items.where((item) => item.id == id).firstOrNull?.kind;
  final onto = hit.length == 1 ? kind(hit.first) : null;
  final joins =
      kind(id) == DeskItemKind.app &&
      (onto == DeskItemKind.app || onto == DeskItemKind.folder);
  return (allowed: joins, onto: joins ? hit.first : null);
}

/// [items] once [id] was dropped in [to].
List<DeskItem> deskDropped(
  List<DeskItem> items,
  DeskCells cells,
  String id,
  DeskPlace to, {
  String? spent,
}) {
  final places = deskPlaces(items, cells);
  final drop = deskDrop(items, places, id, to);
  if (!drop.allowed) return items;
  final onto = drop.onto;
  if (onto == null) {
    // The others stay where they are seen, not where a larger monitor had
    // them, or one of those could claim this place again.
    return [
      for (final item in items)
        if (item.id == id)
          item.at(to)
        else if (places[item.id] case final place?)
          item.at(place)
        else
          item,
    ];
  }
  final moved = items.firstWhere((item) => item.id == id);
  return [
    for (final item in items)
      if (item.id == onto)
        item.kind == DeskItemKind.folder
            ? item.holding([...item.apps, ...moved.apps])
            : DeskItem(
                id: newFolderId(items, spent: spent),
                kind: DeskItemKind.folder,
                apps: [...item.apps, ...moved.apps],
              ).at((
                column: places[onto]!.column,
                row: places[onto]!.row,
                columns: 1,
                rows: 1,
              ))
      else if (item.id != id)
        item,
  ];
}

/// [items] once [item] was dropped in [to] from elsewhere: one that is on the
/// desktop already moves there, and one whose place is taken goes into the
/// first free one.
List<DeskItem> deskBrought(
  List<DeskItem> items,
  DeskCells cells,
  DeskItem item,
  DeskPlace to,
) {
  if (items.any((other) => other.id == item.id)) {
    return deskDropped(items, cells, item.id, to);
  }
  final drop = deskDrop([...items, item], deskPlaces(items, cells), item.id, to);
  if (!drop.allowed) return deskAdded(items, item, cells);
  if (drop.onto case final onto?) {
    final folder = items.firstWhere((other) => other.id == onto);
    if (item.apps.any((app) => deskHolds([folder], app))) return items;
  }
  return deskDropped([...items, item.at(to)], cells, item.id, to);
}

/// A folder's name nothing in [items] has, nor [spent]: a folder that has
/// just gone must not seem to be the new one, or this would glide over from
/// where that was.
String newFolderId(List<DeskItem> items, {String? spent}) {
  final taken = {for (final item in items) item.id, ?spent};
  var number = 1;
  while (taken.contains('folder:$number')) {
    number++;
  }
  return 'folder:$number';
}

bool deskHolds(List<DeskItem> items, String appId) {
  final key = normalizedAppId(appId);
  return items.any((item) => item.apps.any((a) => normalizedAppId(a) == key));
}

/// [items] without [appId], in a folder too. A folder left with one
/// application stays a folder, as on Android it would not be, so that an
/// empty new one can be filled.
List<DeskItem> deskWithout(List<DeskItem> items, String appId) {
  final key = normalizedAppId(appId);
  bool stays(String app) => normalizedAppId(app) != key;
  return [
    for (final item in items)
      if (item.kind == DeskItemKind.folder)
        item.apps.every(stays)
            ? item
            : item.holding([...item.apps.where(stays)])
      else if (item.apps.every(stays))
        item,
  ];
}

/// Icons and folders by [name], down each column from the left. Widgets, the
/// clock and the trash keep their places.
List<DeskItem> deskArranged(
  List<DeskItem> items,
  DeskCells cells,
  String Function(DeskItem item) name,
) {
  bool sorts(DeskItem item) =>
      item.kind == DeskItemKind.app ||
      item.kind == DeskItemKind.folder ||
      item.kind == DeskItemKind.file;
  final fixed = [...items.where((item) => !sorts(item))];
  final places = deskPlaces(fixed, cells);
  final result = [
    for (final item in fixed)
      if (places[item.id] case final place?) item.at(place) else item,
  ];
  final taken = [...places.values];
  final sorted = [...items.where(sorts)]
    ..sort((a, b) => name(a).toLowerCase().compareTo(name(b).toLowerCase()));
  for (final item in sorted) {
    final place = freePlace(taken, cells);
    if (place == null) {
      result.add(item);
      continue;
    }
    taken.add(place);
    result.add(item.at(place));
  }
  return result;
}

/// The place of [from] with the edge moved by [cells]' worth, kept within
/// [least] and [most], or null when something is in the way.
DeskPlace? deskResized(
  DeskPlace from, {
  int left = 0,
  int top = 0,
  int right = 0,
  int bottom = 0,
  required DeskCells least,
  required DeskCells most,
  required DeskCells cells,
  required Iterable<DeskPlace> others,
}) {
  final int columns = (from.columns - left + right).clamp(
    least.columns,
    math.max(least.columns, most.columns),
  );
  final int rows = (from.rows - top + bottom).clamp(
    least.rows,
    math.max(least.rows, most.rows),
  );
  final place = (
    column: left == 0 ? from.column : from.column + from.columns - columns,
    row: top == 0 ? from.row : from.row + from.rows - rows,
    columns: columns,
    rows: rows,
  );
  if (place.column < 0 ||
      place.row < 0 ||
      place.column + columns > cells.columns ||
      place.row + rows > cells.rows ||
      others.any((other) => deskOverlap(place, other))) {
    return null;
  }
  return place;
}

/// [items] once [appId] was dragged out of [folder] and dropped in [to]:
/// in a free place, or in with the application or folder there. The last
/// application left in a folder takes its place.
List<DeskItem> deskTakenOut(
  List<DeskItem> items,
  DeskCells cells,
  String folder,
  String appId,
  DeskPlace to,
) {
  final from = items.where((item) => item.id == folder).firstOrNull;
  if (from == null || !from.apps.contains(appId)) return items;
  final taken = DeskItem.app(appId);
  // An application is on the desktop once.
  if (items.any((item) => item.id == taken.id)) return items;
  final places = deskPlaces(items, cells);
  final hit = deskDrop([...items, taken], places, taken.id, to);
  if (!hit.allowed || hit.onto == folder) return items;
  final rest = [...from.apps.where((app) => app != appId)];
  final without = [
    for (final item in items)
      if (item.id != folder)
        item
      else if (rest.length > 1)
        item.holding(rest)
      else if (rest.length == 1 &&
          !items.any((other) => other.id == DeskItem.app(rest.single).id))
        DeskItem.app(rest.single).at(places[folder] ?? item.place),
  ];
  // It has no place yet, so none of its own is in the way.
  return deskDropped(
    [...without, taken.at(to)],
    cells,
    taken.id,
    to,
    spent: folder,
  );
}

/// Where a folder's icon of [size] shows the application [index] of [count],
/// four at most, as Launcher3 draws them: on a circle, in reading order.
({double left, double top, double size}) folderPreview(
  int index,
  int count,
  double size,
) {
  final shown = count.clamp(2, 4);
  final small = size * (shown < 4 ? 0.51 : 0.44);
  if (index >= 4) {
    return (left: (size - small) / 2, top: (size - small) / 2, size: small);
  }
  final radius = size / 2 * 1.15 * (1 + 0.25 * (shown - 2) / 2) / 2;
  final place = shown == 4 && index > 1 ? 5 - index : index;
  final start = switch (shown) {
    3 => math.pi / 2,
    4 => math.pi * 3 / 4,
    _ => math.pi,
  };
  final angle = start - place * 2 * math.pi / shown;
  return (
    left: size / 2 + radius * math.cos(angle) - small / 2,
    top: size / 2 - radius * math.sin(angle) - small / 2,
    size: small,
  );
}

/// A folder's columns when open: as square as its applications allow.
int folderColumns(int count) => math.sqrt(count).ceil().clamp(2, 4);
