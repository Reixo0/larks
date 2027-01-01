import 'package:larks_desktop/src/desktop/desk_strip_math.dart';
import 'package:test/test.dart';

void main() {
  test('the desks fit between the edges, up to nine of them', () {
    for (var count = 1; count <= 9; count++) {
      final places = deskStripPlaces(
        monitorLeft: 1344,
        monitorWidth: 1920,
        monitorHeight: 1080,
        count: count,
      );
      expect(places.length, count < 9 ? count + 1 : count);
      expect(places.first.left, greaterThanOrEqualTo(1344 + 232));
      expect(
        places.last.left + places.last.width,
        lessThanOrEqualTo(1344 + 1920 - 232 + 0.01),
      );
      for (var i = 1; i < places.length; i++) {
        expect(
          places[i].left,
          closeTo(places[i - 1].left + places[i - 1].width + 12, 0.01),
        );
      }
      final desks = places.take(count).toList();
      for (var i = 0; i < count; i++) {
        expect(deskStripAt(desks[i].left + desks[i].width / 2, desks), i + 1);
      }
      expect(deskStripAt(1344, desks), isNull);
    }
  });

  test('a removed desk gives its windows to the one before', () {
    for (final removed in [1, 2]) {
      expect(
        [
          for (var desk = 1; desk <= 4; desk++)
            deskAfterRemoval(desk, removed: removed),
        ],
        [1, 1, 2, 3],
      );
    }
  });

  test('a dragged window is whole below the desks and small on them', () {
    expect(deskStripShrink(700, windowHeight: 560), 1);
    expect(deskStripShrink(-30, windowHeight: 560), closeTo(0.1, 0.001));
    expect(deskStripShrink(-30, windowHeight: 40), 1);
  });
}
