import 'package:larks_desktop/src/phone/game/pad_spots.dart';
import 'package:test/test.dart';

void main() {
  // The Bluetooth panel: a switch, two devices with a gear each, a row to
  // pair, and Done at the end.
  const spots = <PadSpot>[
    (left: 0, top: 0, right: 360, bottom: 72),
    (left: 16, top: 72, right: 344, bottom: 144),
    (left: 288, top: 72, right: 344, bottom: 144),
    (left: 16, top: 144, right: 344, bottom: 216),
    (left: 288, top: 144, right: 344, bottom: 216),
    (left: 16, top: 216, right: 344, bottom: 272),
    (left: 270, top: 304, right: 344, bottom: 352),
  ];

  test('down goes from row to row, past the gears', () {
    expect(spotToward(spots, 0, dy: 1), 1);
    expect(spotToward(spots, 1, dy: 1), 3);
    expect(spotToward(spots, 3, dy: 1), 5);
    expect(spotToward(spots, 5, dy: 1), 6);
    expect(spotToward(spots, 6, dy: 1), 6);
  });

  test('up comes back the same way', () {
    expect(spotToward(spots, 6, dy: -1), 5);
    expect(spotToward(spots, 5, dy: -1), 3);
    expect(spotToward(spots, 0, dy: -1), 0);
  });

  test('a gear is beside its row, and under the gear above', () {
    expect(spotToward(spots, 1, dx: 1), 2);
    expect(spotToward(spots, 2, dx: -1), 1);
    expect(spotToward(spots, 2, dx: 1), 2);
    expect(spotToward(spots, 2, dy: 1), 4);
    expect(spotToward(spots, 0, dx: 1), 0);
  });
}
