import 'package:larks_desktop/src/launcher/launcher_layout_rules.dart';
import 'package:test/test.dart';

void main() {
  test('a 4 x 4 folder grows as before', () {
    for (final (count, columns, rows, pages) in [
      (1, 3, 1, 1),
      (4, 3, 2, 1),
      (9, 3, 3, 1),
      (10, 4, 3, 1),
      (12, 4, 3, 1),
      (13, 4, 4, 1),
      (17, 4, 4, 2),
      (33, 4, 4, 3),
    ]) {
      expect(folderGrid(count, maxColumns: 4, maxRows: 4), (
        columns: columns,
        rows: rows,
        pages: pages,
      ), reason: '$count apps');
    }
  });

  test('every size holds every app within its limits', () {
    for (var columns = 2; columns <= 5; columns++) {
      for (var rows = 2; rows <= 5; rows++) {
        for (var count = 0; count <= 60; count++) {
          final grid = folderGrid(count, maxColumns: columns, maxRows: rows);
          expect(grid.columns, inInclusiveRange(1, columns));
          expect(grid.rows, inInclusiveRange(1, rows));
          final page = grid.columns * grid.rows;
          expect(page * grid.pages, greaterThanOrEqualTo(count));
          if (grid.pages > 1) expect(page, columns * rows);
        }
      }
    }
  });

  test('drawer rows keep the measured sizes and never cut an icon', () {
    const plain = DrawerRows(
      heightFactor: 1,
      icon: 87.5,
      labelFactor: 1,
      twoLines: false,
    );
    expect(plain.height, 175.5);
    expect(plain.iconTop, closeTo(24.25, 0.01));
    expect(plain.suggestedHeight, 161);
    for (final factor in [0.3, 1.0, 1.5]) {
      for (final icon in [43.75, 131.25]) {
        for (final label in [0.0, 0.5, 1.5]) {
          final rows = DrawerRows(
            heightFactor: factor,
            icon: icon,
            labelFactor: label,
            twoLines: true,
          );
          expect(rows.iconTop, greaterThanOrEqualTo(0));
          expect(rows.suggestedIconTop, greaterThanOrEqualTo(0));
          expect(rows.height, greaterThanOrEqualTo(icon));
        }
      }
    }
  });

  test('the sheet: clear, as sampled, solid', () {
    expect(drawerSheetAlpha(0), 0);
    expect(drawerSheetAlpha(0.5), closeTo(0.69, 0.005));
    expect(drawerSheetAlpha(1), 1);
  });

  test('names break where Launcher3 breaks them', () {
    expect(twoLineLabel('Dolphin Emulator'), 'Dolphin Emulator');
    expect(twoLineLabel('PaysafeCard'), 'Paysafe\u200bCard');
    expect(twoLineLabel('Wi-Fi'), 'Wi-\u200bFi');
    expect(twoLineLabel('3DMark'), '3\u200bDMark');
    expect(twoLineLabel('Authenticator'), isNull);
    expect(twoLineLabel(' Clock '), isNull);
    expect(twoLineLabel(''), isNull);
  });
}
