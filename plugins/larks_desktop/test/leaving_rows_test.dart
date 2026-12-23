import 'package:larks_desktop/src/phone/shade/leaving_rows.dart';
import 'package:test/test.dart';

/// A row: "a" is one notification, "g:ab" a group of a and b.
LeavingRows<String> _rows() => LeavingRows<String>(
  keyOf: (row) => row,
  idsOf: (row) => row.startsWith('g:') ? row.substring(2).split('') : [row],
);

void main() {
  test('a removed row keeps its place until it is dropped', () {
    final rows = _rows()..update(['a', 'b', 'c'], animate: false);
    expect(rows.update(['a', 'c'], animate: true), ['a', 'b', 'c']);
    expect(rows.isLeaving('b'), isTrue);
    expect(rows.isLeaving('c'), isFalse);
    // Rebuilding changes nothing.
    expect(rows.update(['a', 'c'], animate: true), ['a', 'b', 'c']);
    expect(rows.drop('b'), isTrue);
    expect(rows.drop('b'), isFalse);
    expect(rows.update(['a', 'c'], animate: true), ['a', 'c']);
  });

  test('a new one coming while the top one leaves goes over it', () {
    final rows = _rows()..update(['a', 'b'], animate: false);
    expect(rows.update(['n', 'b'], animate: true), ['n', 'a', 'b']);
    expect(rows.isArriving('n'), isTrue);
    expect(rows.isLeaving('a'), isTrue);
    expect(rows.isArriving('b'), isFalse);
    // Its place still closes when yet another comes.
    expect(rows.update(['m', 'n', 'b'], animate: true), ['m', 'n', 'a', 'b']);
  });

  test('several leaving rows keep their order', () {
    final rows = _rows()..update(['a', 'b', 'c', 'd'], animate: false);
    expect(rows.update(['d'], animate: true), ['a', 'b', 'c', 'd']);
    expect(rows.update([], animate: true), ['a', 'b', 'c', 'd']);
  });

  test('one that comes again is no longer leaving', () {
    final rows = _rows()..update(['a', 'b'], animate: false);
    rows.update(['b'], animate: true);
    expect(rows.update(['a', 'b'], animate: true), ['a', 'b']);
    expect(rows.isLeaving('a'), isFalse);
  });

  test('off screen, or not laid out, rows go at once', () {
    final rows = _rows()..update(['a', 'b'], animate: false);
    expect(rows.update(['b', 'c'], animate: false), ['b', 'c']);
    expect(rows.isArriving('c'), isFalse);
    expect(rows.update(['c'], animate: true, canLeave: (key) => key != 'b'), [
      'c',
    ]);
  });

  test('a card that turns into a group, or back, neither leaves nor comes', () {
    final rows = _rows()..update(['a', 'x'], animate: false);
    expect(rows.update(['g:na', 'x'], animate: true), ['g:na', 'x']);
    expect(rows.isArriving('g:na'), isFalse);
    expect(rows.update(['n', 'x'], animate: true), ['n', 'x']);
    expect(rows.isArriving('n'), isFalse);
  });

  test('a row that moves to the other section is not shown twice', () {
    final alerting = _rows()..update(['a', 'b'], animate: false);
    expect(
      alerting.update(
        ['b'],
        animate: true,
        allKeys: {'a', 'b'},
        allIds: {'a', 'b'},
      ),
      ['b'],
    );
  });

  test('an arrival is over once the list has shown it', () {
    final rows = _rows()..update(['a'], animate: false);
    rows
      ..update(['n', 'a'], animate: true)
      ..settleArrivals();
    expect(rows.isArriving('n'), isFalse);
    rows.update(['n', 'a'], animate: true);
    expect(rows.isArriving('n'), isFalse);
  });

  test('a group that turns into a card takes over its place, and back', () {
    final rows = _rows()..update(['g:ab', 'c'], animate: false);
    expect(rows.update(['b', 'c'], animate: true), ['b', 'c']);
    expect(rows.turnedFrom('b'), 'g:ab');
    expect(rows.turnedFrom('c'), isNull);
    expect(rows.isArriving('b'), isFalse);
    // Only until the frame is over.
    rows.settleArrivals();
    expect(rows.turnedFrom('b'), isNull);
    expect(rows.update(['g:bd', 'c'], animate: true), ['g:bd', 'c']);
    expect(rows.turnedFrom('g:bd'), 'b');
  });

  test('nothing turns while the list is not on screen', () {
    final rows = _rows()..update(['g:ab'], animate: false);
    rows.update(['b'], animate: false);
    expect(rows.turnedFrom('b'), isNull);
  });
}
