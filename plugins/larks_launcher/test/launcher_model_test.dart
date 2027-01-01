import 'package:larks_launcher/src/launcher_model.dart';
import 'package:test/test.dart';

typedef App = ({String name, String text});

App app(String name, [String text = '']) =>
    (name: name, text: '$name $text'.toLowerCase());

List<String> search(List<App> apps, String query) => [
  for (final found in searchApplications(
    apps,
    query,
    name: (app) => app.name,
    searchableText: (app) => app.text,
  ))
    found.name,
];

void main() {
  final apps = [
    app('Calculator'),
    app('Calendar'),
    app('Files', 'local folders'),
    app('LarksCal'),
    app('My Cal-ibrator'),
  ];

  test('names that start with the query come first', () {
    expect(search(apps, ' CAL '), [
      'Calculator',
      'Calendar',
      'My Cal-ibrator',
      'LarksCal',
      'Files',
    ]);
  });

  test('an empty query finds everything, an unknown one nothing', () {
    expect(search(apps, '  '), hasLength(5));
    expect(search(apps, 'zzq'), isEmpty);
  });

  test('recents skip what is gone and what is doubled', () {
    expect(
      recentApplications(
        ['a', 'b', 'c'],
        ['c', 'gone', 'c', 'a', 'b'],
        2,
        id: (id) => id,
      ),
      ['c', 'a'],
    );
  });

  // recents 0 1, apps 2..7 / 8..9
  const grid = LauncherGrid([
    (count: 2, columns: 6),
    (count: 0, columns: 1),
    (count: 8, columns: 6),
  ]);

  test('any move from nothing selects the first tile', () {
    expect(grid.move(null, LauncherMove.down), 0);
    expect(grid.move(null, LauncherMove.previous), 9);
    expect(grid.move(42, LauncherMove.right), 0);
  });

  test('up and down keep the column where the row has it', () {
    expect(grid.move(1, LauncherMove.down), 3);
    expect(grid.move(3, LauncherMove.up), 1);
    expect(grid.move(7, LauncherMove.up), 1);
    expect(grid.move(7, LauncherMove.down), 9);
    expect(grid.move(2, LauncherMove.down), 8);
  });

  test('arrows stop at the edges, Tab goes round', () {
    expect(grid.move(0, LauncherMove.left), 0);
    expect(grid.move(0, LauncherMove.up), 0);
    expect(grid.move(9, LauncherMove.right), 9);
    expect(grid.move(9, LauncherMove.down), 9);
    expect(grid.move(9, LauncherMove.next), 0);
    expect(grid.move(0, LauncherMove.previous), 9);
  });

  test('without recents the apps start at row 0', () {
    const plain = LauncherGrid([(count: 7, columns: 6)]);
    expect(plain.placeOf(6), (section: 0, row: 1, column: 0));
    expect(plain.move(5, LauncherMove.down), 6);
    expect(plain.move(6, LauncherMove.up), 0);
  });

  test('nothing to select', () {
    const none = LauncherGrid([(count: 0, columns: 6)]);
    for (final move in LauncherMove.values) {
      expect(none.move(null, move), isNull);
      expect(none.move(3, move), isNull);
    }
  });

  test('sections with other column counts', () {
    // recents 0..5, tiles 6 7 8 / 9
    const tiles = LauncherGrid([
      (count: 6, columns: 6),
      (count: 0, columns: 1),
      (count: 4, columns: 3),
    ]);
    expect(tiles.move(5, LauncherMove.down), 8);
    expect(tiles.move(8, LauncherMove.down), 9);
    expect(tiles.move(9, LauncherMove.up), 6);
    expect(tiles.move(7, LauncherMove.up), 1);
  });

  test('the more telling category wins', () {
    String of(List<String> names, {bool android = false}) =>
        launcherCategoryOf(names, android: android);
    expect(of(['Office', 'Network', 'Email']), 'communication');
    expect(of(['Qt', 'KDE', 'System', 'FileManager']), 'system');
    expect(of(['Game', 'Emulator', 'Qt']), 'games');
    expect(of(['Network', 'WebBrowser']), 'internet');
    expect(of(const [], android: true), 'android');
    expect(of(const []), 'other');
  });

  test('groups keep the order and leave out the empty ones', () {
    final groups = launcherGroups(
      ['b1', 'x1', 'a1', 'b2'],
      ['a', 'c', 'b', 'rest'],
      categoryOf: (name) => name[0],
    );
    expect([for (final g in groups) g.category], ['a', 'b', 'rest']);
    expect(groups[1].applications, ['b1', 'b2']);
    expect(groups[2].applications, ['x1']);
  });

  group('folders', () {
    const music = (name: 'Music', apps: ['a', 'b']);
    const games = (name: 'games', apps: ['c', 'd', 'e']);
    List<List<String>> apps(List<FolderApps> folders) => [
      for (final folder in folders) folder.apps,
    ];

    test('are listed by name, without what is gone', () {
      final shown = shownFolders([music, games], (id) => id != 'd');
      expect([for (final f in shown.folders) f.index], [1, 0]);
      expect(shown.folders.first.apps, ['c', 'e']);
      expect(shown.kept, {'a', 'b', 'c', 'e'});
    });
    test('one application left is loose, but not forgotten', () {
      final shown = shownFolders([music], (id) => id == 'a');
      expect(shown.folders, isEmpty);
      expect(shown.kept, isEmpty);
    });
    test('made, joined and taken out of', () {
      expect(apps(folderMade([music], 'x', 'y', 'New')), [
        ['a', 'b'],
        ['y', 'x'],
      ]);
      expect(folderMade([music], 'x', 'x', 'New'), [music]);
      expect(apps(folderJoined([music, games], 'x', 0)), [
        ['a', 'b', 'x'],
        ['c', 'd', 'e'],
      ]);
      expect(apps(folderWithout([music, games], 'd')), [
        ['a', 'b'],
        ['c', 'e'],
      ]);
      expect(folderWithout([music], 'a'), isEmpty);
    });
    test('an application is in one folder only', () {
      expect(apps(folderJoined([music, games], 'a', 1)), [
        ['c', 'd', 'e', 'a'],
      ]);
    });
    test('moved inside, forwards and backwards', () {
      expect(apps(folderMoved([games], 'c', 'e')), [
        ['d', 'e', 'c'],
      ]);
      expect(apps(folderMoved([games], 'e', 'c')), [
        ['e', 'c', 'd'],
      ]);
      expect(folderMoved([games], 'a', 'c'), [games]);
    });
    test('a blank name is not taken', () {
      expect(folderRenamed([music], 0, '  '), [music]);
      expect(folderRenamed([music], 0, ' Songs ').single.name, 'Songs');
    });
  });
}
