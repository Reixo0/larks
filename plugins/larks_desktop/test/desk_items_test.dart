import 'package:larks_desktop/src/desktop/home/desk_items.dart';
import 'package:test/test.dart';

const cells = (columns: 10, rows: 8);
DeskPlace cell(int column, int row, [int columns = 1, int rows = 1]) =>
    (column: column, row: row, columns: columns, rows: rows);

void main() {
  test('new icons go down each column, past the clock', () {
    var items = const <DeskItem>[DeskItem.clock];
    for (final app in ['a', 'b', 'c', 'd', 'e', 'f']) {
      items = deskAdded(items, DeskItem.app('$app.desktop'), cells);
    }
    final places = deskPlaces(items, cells);
    expect(places['app:a'], cell(0, 3));
    expect(places['app:e'], cell(0, 7));
    expect(places['app:f'], cell(1, 3));
    expect(deskAdded(items, DeskItem.app('A'), cells), same(items));
    final trash = deskAdded(items, DeskItem.trash, cells, last: true);
    expect(trash.last.place, cell(9, 7));
  });

  test('a smaller monitor moves what does not fit, and forgets nothing', () {
    final items = [
      DeskItem.app('a').at(cell(0, 0)),
      DeskItem.app('b').at(cell(9, 0)),
      DeskItem.app('c').at(cell(9, 7)),
    ];
    final places = deskPlaces(items, (columns: 1, rows: 2));
    expect(places, {'app:a': cell(0, 0), 'app:b': cell(0, 1)});
    expect(deskPlaces(items, cells)['app:b'], cell(9, 0));
  });

  test('dropping moves, joins or is refused', () {
    final items = [
      DeskItem.clock,
      DeskItem.app('a').at(cell(5, 0)),
      DeskItem.app('b').at(cell(6, 0)),
      DeskItem.app('c').at(cell(7, 0)),
    ];
    expect(deskDropped(items, cells, 'app:a', cell(1, 1)), same(items));
    final moved = deskDropped(items, cells, 'app:a', cell(5, 4));
    expect(deskPlaces(moved, cells)['app:a'], cell(5, 4));
    final joined = deskDropped(items, cells, 'app:a', cell(6, 0));
    expect(joined.last.id, 'app:c');
    final folder = joined.singleWhere((i) => i.kind == DeskItemKind.folder);
    expect(folder.apps, ['b', 'a']);
    expect(folder.place, cell(6, 0));
    final more = deskDropped(joined, cells, 'app:c', cell(6, 0));
    expect(more.last.apps, ['b', 'a', 'c']);
    expect(more, hasLength(2));
    expect(deskHolds(more, 'C.desktop'), isTrue);
    expect(deskWithout(more, 'c').last.apps, ['b', 'a']);
    // A clock does not go into a folder.
    expect(
      deskDrop(more, deskPlaces(more, cells), 'clock', cell(6, 0)).allowed,
      isFalse,
    );
  });

  test('what is dragged in lands, joins or finds a free place', () {
    final items = [
      DeskItem.clock,
      DeskItem.app('a').at(cell(5, 0)),
      DeskItem.file('/tmp/x.png').at(cell(6, 0)),
    ];
    List<DeskItem> bring(DeskItem item, DeskPlace to) =>
        deskBrought(items, cells, item, to);
    Map<String, DeskPlace> places(List<DeskItem> all) => deskPlaces(all, cells);

    expect(places(bring(DeskItem.app('b'), cell(5, 4)))['app:b'], cell(5, 4));
    // On another application it makes a folder of the two.
    final joined = bring(DeskItem.app('b'), cell(5, 0));
    expect(joined.singleWhere((i) => i.kind == DeskItemKind.folder).apps, [
      'a',
      'b',
    ]);
    // One that is here already moves.
    final moved = bring(DeskItem.app('a'), cell(5, 4));
    expect(moved, hasLength(3));
    expect(places(moved)['app:a'], cell(5, 4));
    // A file joins nothing: its place is taken, so it gets a free one.
    final file = bring(DeskItem.file('/tmp/y'), cell(5, 0));
    expect(file, hasLength(4));
    expect(places(file).values.toSet(), hasLength(4));
    expect(bring(DeskItem.app('b'), cell(6, 0)), hasLength(4));
  });

  test('a file is kept with its path', () {
    final file = DeskItem.file('/tmp/a b.png').at(cell(1, 1));
    final back = DeskItem.fromJson(file.toJson())!;
    expect(
      (back.kind, back.path, back.name),
      (DeskItemKind.file, '/tmp/a b.png', 'a b.png'),
    );
    expect(back.place, cell(1, 1));
    expect(DeskItem.fromJson({'id': 'file:', 'kind': 'file'}), isNull);
  });

  test('arranging sorts icons only', () {
    final items = [
      DeskItem.trash.at(cell(0, 1)),
      DeskItem.app('b').at(cell(4, 4)),
      DeskItem.app('A').at(cell(9, 7)),
    ];
    final places = deskPlaces(
      deskArranged(items, cells, (item) => item.apps.single),
      cells,
    );
    expect(places, {
      'trash': cell(0, 1),
      'app:a': cell(0, 0),
      'app:b': cell(0, 2),
    });
  });

  test('resizing keeps to its limits and off the others', () {
    DeskPlace? resize({int left = 0, int right = 0, int bottom = 0}) =>
        deskResized(
          cell(3, 3, 2, 2),
          left: left,
          right: right,
          bottom: bottom,
          least: (columns: 1, rows: 1),
          most: (columns: 4, rows: 4),
          cells: cells,
          others: [cell(6, 3)],
        );
    expect(resize(right: 1), cell(3, 3, 3, 2));
    expect(resize(right: 2), isNull);
    expect(resize(left: 5), cell(4, 3, 1, 2));
    expect(resize(left: -1), cell(2, 3, 3, 2));
    expect(resize(bottom: 9), cell(3, 3, 2, 4));
  });

  test('an application dragged out of a folder', () {
    final items = [
      DeskItem(
        id: 'folder:1',
        kind: DeskItemKind.folder,
        apps: const ['a', 'b'],
      ).at(cell(2, 2)),
      DeskItem.app('c').at(cell(4, 2)),
      DeskItem.clock.at(cell(6, 0, 3, 3)),
    ];
    List<DeskItem> out(DeskPlace to, [List<DeskItem>? from]) =>
        deskTakenOut(from ?? items, cells, 'folder:1', 'a', to);
    // The one left takes the folder's place.
    final free = deskPlaces(out(cell(3, 3)), cells);
    expect(free['app:b'], cell(2, 2));
    expect(free['app:a'], cell(3, 3));
    expect(free.containsKey('folder:1'), isFalse);
    // Onto its own folder, or a widget: nothing changes.
    expect(out(cell(2, 2)), same(items));
    expect(out(cell(7, 1)), same(items));
    // Onto another application: a new folder there.
    final joined = out(cell(4, 2));
    expect(joined.where((i) => i.kind == DeskItemKind.folder).single.apps, [
      'c',
      'a',
    ]);
    expect(joined.any((i) => i.id == 'app:b'), isTrue);
    // Three: the folder stays.
    final three = [
      items.first.holding(const ['a', 'b', 'd']),
      ...items.skip(1),
    ];
    expect(out(cell(3, 3), three).first.apps, ['b', 'd']);
    // The only one: the folder goes.
    final one = [
      items.first.holding(const ['a']),
    ];
    expect(out(cell(3, 3), one).map((i) => i.id), ['app:a']);
  });

  test('small icons of a folder, side by side and in reading order', () {
    final left = folderPreview(0, 2, 44);
    final right = folderPreview(1, 2, 44);
    expect(left.left, lessThan(right.left));
    expect(left.top, closeTo(right.top, 0.01));
    expect(left.size, closeTo(22.4, 0.1));
    final four = [for (var i = 0; i < 4; i++) folderPreview(i, 4, 44)];
    expect(four[0].left, lessThan(four[1].left));
    expect(four[0].top, lessThan(four[2].top));
    expect(four[2].left, lessThan(four[3].left));
    expect([1, 2, 4, 5, 10, 40].map(folderColumns), [2, 2, 2, 3, 4, 4]);
  });

  test('items survive saving; nonsense is dropped', () {
    final item = DeskItem.app('a.desktop').at(cell(2, 3));
    final read = DeskItem.fromJson(item.toJson())!;
    expect(read.place, item.place);
    expect(read.apps, ['a.desktop']);
    expect(DeskItem.fromJson({'id': 'x', 'kind': 'widget'}), isNull);
    expect(DeskItem.fromJson({'id': 'x', 'kind': 'app'}), isNull);
    expect(DeskItem.fromJson(3), isNull);
  });

  test('a new folder never takes the name of one that just went', () {
    final items = [
      DeskItem(
        id: 'folder:1',
        kind: DeskItemKind.folder,
        apps: const ['a', 'b'],
      ).at((column: 2, row: 2, columns: 1, rows: 1)),
      DeskItem.app('c').at((column: 0, row: 0, columns: 1, rows: 1)),
    ];
    final after = deskTakenOut(items, cells, 'folder:1', 'a', (
      column: 0,
      row: 0,
      columns: 1,
      rows: 1,
    ));
    final folder = after.singleWhere((i) => i.kind == DeskItemKind.folder);
    expect(folder.apps, ['c', 'a']);
    expect(folder.id, isNot('folder:1'));
  });
}
