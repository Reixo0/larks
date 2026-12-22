import 'dart:math' as math;

import 'android_widget_link.dart';

/// Folds common Latin diacritics and lowercases for locale-friendly sorting
/// and search (e.g. "Ábaco" sorts under A, "Música" matches "musica").
String foldForSearch(String input) {
  const map = <String, String>{
    'á': 'a',
    'à': 'a',
    'ä': 'a',
    'â': 'a',
    'ã': 'a',
    'å': 'a',
    'é': 'e',
    'è': 'e',
    'ë': 'e',
    'ê': 'e',
    'í': 'i',
    'ì': 'i',
    'ï': 'i',
    'î': 'i',
    'ó': 'o',
    'ò': 'o',
    'ö': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ù': 'u',
    'ü': 'u',
    'û': 'u',
    'ñ': 'n',
    'ç': 'c',
    'ý': 'y',
    'ÿ': 'y',
  };
  final lower = input.toLowerCase();
  final buffer = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final ch = lower[i];
    buffer.write(map[ch] ?? ch);
  }
  return buffer.toString();
}

/// A widget in the picker, with the cells it would take on home.
class PickerWidget {
  const PickerWidget(this.info, this.spans);

  final AndroidWidgetInfo info;
  final WidgetSpans spans;
}

/// The widgets of one app.
class PickerApp {
  const PickerApp({
    required this.package,
    required this.name,
    required this.widgets,
  });

  final String package;
  final String name;
  final List<PickerWidget> widgets;
}

/// [offered] by app, both in the order the picker shows them.
List<PickerApp> pickerApps(List<AndroidWidgetInfo> offered, WidgetCells cells) {
  final apps = <String, List<AndroidWidgetInfo>>{};
  for (final info in offered) {
    if (!info.forHome || info.hidden) continue;
    (apps[info.package] ??= []).add(info);
  }
  final result = [
    for (final MapEntry(key: package, value: infos) in apps.entries)
      PickerApp(
        package: package,
        name: infos.first.app.isEmpty ? package : infos.first.app,
        widgets: [
          for (final info in infos)
            PickerWidget(info, widgetSpans(info, cells)),
        ],
      ),
  ];
  return result..sort(
    (a, b) => switch (foldForSearch(a.name).compareTo(foldForSearch(b.name))) {
      0 => a.package.compareTo(b.package),
      final order => order,
    },
  );
}

/// Launcher3's SimpleWidgetsSearchAlgorithm: an app found by its name shows
/// all its widgets, any other the ones found by theirs.
List<PickerApp> searchPicker(List<PickerApp> apps, String query) {
  final wanted = foldForSearch(query.trim());
  if (wanted.isEmpty) return apps;
  final found = <PickerApp>[];
  for (final app in apps) {
    if (foldForSearch(app.name).contains(wanted)) {
      found.add(app);
      continue;
    }
    final widgets = [
      for (final widget in app.widgets)
        if (foldForSearch(widget.info.label).contains(wanted)) widget,
    ];
    if (widgets.isEmpty) continue;
    found.add(
      PickerApp(package: app.package, name: app.name, widgets: widgets),
    );
  }
  return found;
}

typedef PreviewCells = ({int columns, int rows});

/// Launcher3's HANDHELD_WIDGET_PREVIEW_SIZES.
const _previewSizes = <PreviewCells>[
  (columns: 4, rows: 3),
  (columns: 4, rows: 2),
  (columns: 2, rows: 3),
  (columns: 2, rows: 2),
  (columns: 4, rows: 1),
  (columns: 3, rows: 1),
  (columns: 2, rows: 1),
  (columns: 1, rows: 1),
];

/// The cells the preview of a widget is drawn in, scaled to fit
/// (WidgetPreviewContainerSize.forItem).
PreviewCells previewCells(int columns, int rows) {
  for (var index = 0; index < _previewSizes.length; index++) {
    final size = _previewSizes[index];
    if (size.columns > columns || size.rows > rows) continue;
    if (size.columns == columns && size.rows == rows) return size;
    // Of this and the smaller ones still close, the nearest in shape.
    var match = size;
    var nearest = double.infinity;
    for (var at = index; at < _previewSizes.length; at++) {
      final next = _previewSizes[at];
      if (next.columns > columns ||
          next.rows > rows ||
          rows - next.rows > 1 ||
          columns - next.columns > 1) {
        break;
      }
      final off = (columns / rows - next.columns / next.rows).abs();
      if (off < nearest) {
        nearest = off;
        match = next;
      }
    }
    return match;
  }
  return _previewSizes.first;
}

/// The rows an app's widgets stand in, [width] wide with [gap] beside each
/// preview (WidgetsTableUtils.groupWidgetItemsUsingRowPxWithReordering).
/// [cell] is the width of [columns] of home's cells.
List<List<PickerWidget>> pickerRows(
  List<PickerWidget> widgets, {
  required double width,
  required double gap,
  required double Function(int columns) cell,
}) {
  final order =
      [
        for (var index = 0; index < widgets.length; index++)
          (index: index, widget: widgets[index]),
      ]..sort((a, b) {
        final rows = a.widget.spans.rows.compareTo(b.widget.spans.rows);
        if (rows != 0) return rows;
        final columns = a.widget.spans.columns.compareTo(
          b.widget.spans.columns,
        );
        return columns != 0 ? columns : a.index.compareTo(b.index);
      });
  final table = <List<PickerWidget>>[];
  PreviewCells? shape;
  var used = 0.0;
  for (final (index: _, :widget) in order) {
    final size = previewCells(widget.spans.columns, widget.spans.rows);
    final needs = cell(size.columns) + 2 * gap;
    if (table.isNotEmpty &&
        table.last.length < 3 &&
        size == shape &&
        used + needs <= width) {
      table.last.add(widget);
      used += needs;
      continue;
    }
    table.add([widget]);
    shape = size;
    used = needs;
  }
  int area(List<PickerWidget> row) =>
      row.fold(0, (sum, widget) => sum + widget.spans.columns) *
      math.max(1, row.first.spans.rows);
  final sorted =
      [
        for (var index = 0; index < table.length; index++)
          (index: index, row: table[index]),
      ]..sort((a, b) {
        final size = area(a.row).compareTo(area(b.row));
        return size != 0 ? size : a.index.compareTo(b.index);
      });
  return [for (final entry in sorted) entry.row];
}
