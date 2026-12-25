import 'package:larks_desktop/src/phone/shade/qs_tile_places.dart';
import 'package:test/test.dart';

void main() {
  // [0 0][1 1] / [2][3][4]. / [5 5]
  final places = placeTiles([true, true, false, false, false, true]);

  test('a large tile that does not fit goes to the next row', () {
    expect(places, [
      (column: 0, row: 0, span: 2),
      (column: 2, row: 0, span: 2),
      (column: 0, row: 1, span: 1),
      (column: 1, row: 1, span: 1),
      (column: 2, row: 1, span: 1),
      (column: 0, row: 2, span: 2),
    ]);
  });

  test(
    'a controller moves in order sideways and to the nearest up or down',
    () {
      expect(tileToward(places, 1, dx: 1), 2);
      expect(tileToward(places, 0, dx: -1), 0);
      expect(tileToward(places, 5, dx: 1), 5);
      expect(tileToward(places, 1, dy: 1), 4);
      expect(tileToward(places, 4, dy: 1), 5);
      expect(tileToward(places, 5, dy: 1), 5);
      expect(tileToward(places, 3, dy: -1), 0);
    },
  );
}
