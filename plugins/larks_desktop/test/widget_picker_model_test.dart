import 'package:larks_desktop/src/launcher/android_widget_link.dart';
import 'package:larks_desktop/src/launcher/widget_picker_model.dart';
import 'package:test/test.dart';

const cells = (
  width: 200.0,
  height: 200.0,
  gap: 0.0,
  padding: 0.0,
  columns: 5,
  rows: 6,
);

AndroidWidgetInfo info(
  String provider, {
  String app = '',
  String label = '',
  int columns = 1,
  int rows = 1,
  bool hidden = false,
  int category = 1,
}) => AndroidWidgetInfo(
  provider: provider,
  label: label,
  app: app,
  minWidth: columns * 200,
  minHeight: rows * 200,
  hidden: hidden,
  category: category,
);

void main() {
  final apps = pickerApps([
    info('b.maps/.One', app: 'Maps', label: 'Traffic'),
    info('a.agua/.One', app: 'Água', label: 'Drink'),
    info('b.maps/.Two', app: 'Maps', label: 'Places'),
    info('c.none/.One', label: 'Bare'),
    info('d.lock/.One', app: 'Lock', category: 2),
    info('d.lock/.Two', app: 'Lock', hidden: true),
  ], cells);

  test('groups by app, sorted, without what is not for home', () {
    expect(apps.map((app) => app.name), ['Água', 'c.none', 'Maps']);
    expect(apps.last.widgets.map((w) => w.info.label), ['Traffic', 'Places']);
  });

  test('search finds apps whole and widgets alone', () {
    expect(searchPicker(apps, ' ').length, 3);
    expect(searchPicker(apps, 'agua').single.widgets.length, 1);
    expect(searchPicker(apps, 'MAP').single.widgets.length, 2);
    expect(
      searchPicker(apps, 'traf').single.widgets.single.info.label,
      'Traffic',
    );
    expect(searchPicker(apps, 'zzz'), isEmpty);
  });

  test('previews stand in the sizes Launcher3 has', () {
    expect(previewCells(2, 2), (columns: 2, rows: 2));
    expect(previewCells(5, 1), (columns: 4, rows: 1));
    expect(previewCells(1, 1), (columns: 1, rows: 1));
    expect(previewCells(5, 5), (columns: 4, rows: 3));
    // Every size there can be ends with a place no wider than the widget.
    for (var columns = 1; columns <= 10; columns++) {
      for (var rows = 1; rows <= 10; rows++) {
        final size = previewCells(columns, rows);
        expect(size.columns <= columns && size.rows <= rows, isTrue);
      }
    }
  });

  test('rows hold alike previews while they fit', () {
    PickerWidget widget(String name, int columns, int rows) {
      final made = info('p/.$name', columns: columns, rows: rows);
      return PickerWidget(made, widgetSpans(made, cells));
    }

    final widgets = [
      widget('big', 4, 2),
      widget('a', 2, 2),
      widget('tiny1', 1, 1),
      widget('b', 2, 2),
      widget('tiny2', 1, 1),
      widget('tiny3', 1, 1),
      widget('tiny4', 1, 1),
      widget('c', 2, 2),
    ];
    final rows = pickerRows(
      widgets,
      width: 1000,
      gap: 4,
      cell: (columns) => columns * 200,
    );
    expect(
      [
        for (final row in rows)
          [for (final w in row) w.info.provider.substring(3)],
      ],
      [
        ['tiny4'],
        ['tiny1', 'tiny2', 'tiny3'],
        ['c'],
        ['a', 'b'],
        ['big'],
      ],
    );
    // Narrower than one preview: each still gets its row.
    expect(
      pickerRows(widgets, width: 10, gap: 4, cell: (c) => c * 200).length,
      widgets.length,
    );
  });
}
