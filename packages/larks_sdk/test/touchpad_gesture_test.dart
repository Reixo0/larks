import 'package:larks_sdk/input.dart';
import 'package:test/test.dart';

void main() {
  late List<Object> events;
  late TouchpadGesture pad;
  setUp(() {
    events = [];
    pad = TouchpadGesture(
      motion: (x, y) => events.add(('motion', x, y)),
      scroll: (x, y, stop) => events.add(('scroll', x, y, stop)),
      button: (code, pressed) => events.add(('button', code, pressed)),
      hold: const Duration(milliseconds: 20),
    );
  });

  test(
    'relative motion does not warp to the finger or click after dragging',
    () {
      pad.down(1, 500, 200, Duration.zero);
      pad.move(1, 520, 190);
      pad.up(1, const Duration(milliseconds: 100));
      expect(events, [('motion', 20.0, -10.0)]);
    },
  );

  test('two-finger tap produces a right click and never a left click', () {
    pad.down(1, 10, 10, Duration.zero);
    pad.down(2, 20, 10, const Duration(milliseconds: 10));
    pad.up(2, const Duration(milliseconds: 100));
    pad.up(1, const Duration(milliseconds: 120));
    expect(events, [('button', 0x111, true), ('button', 0x111, false)]);
  });

  test(
    'two-finger scroll ends when one finger lifts without moving the cursor',
    () {
      pad.down(1, 10, 10, Duration.zero);
      pad.down(2, 20, 10, Duration.zero);
      pad.move(1, 10, 30);
      pad.move(2, 20, 30);
      pad.up(2, const Duration(milliseconds: 100));
      pad.move(1, 10, 50);
      pad.up(1, const Duration(milliseconds: 150));
      expect(events, [
        ('scroll', 0.0, 10.0, false),
        ('scroll', 0.0, 10.0, false),
        ('scroll', 0.0, 0.0, true),
      ]);
    },
  );

  test(
    'a tap and a held touch drag until release, and cancellation balances it',
    () async {
      pad.down(1, 0, 0, Duration.zero);
      pad.up(1, const Duration(milliseconds: 80));
      pad.down(2, 0, 0, const Duration(milliseconds: 150));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      pad.move(2, 30, 0);
      pad.cancel();
      pad.up(2, const Duration(milliseconds: 200));
      expect(events, [
        ('button', 0x110, true),
        ('button', 0x110, false),
        ('button', 0x110, true),
        ('motion', 30.0, 0.0),
        ('button', 0x110, false),
      ]);
    },
  );

  test(
    'a touch that moves off right after a tap only moves the pointer',
    () async {
      pad.down(1, 0, 0, Duration.zero);
      pad.up(1, const Duration(milliseconds: 80));
      pad.down(2, 0, 0, const Duration(milliseconds: 150));
      pad.move(2, 30, 0);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      pad.move(2, 40, 0);
      pad.up(2, const Duration(milliseconds: 400));
      expect(events, [
        ('button', 0x110, true),
        ('button', 0x110, false),
        ('motion', 30.0, 0.0),
        ('motion', 10.0, 0.0),
      ]);
    },
  );

  test(
    'two quick taps are a double click, and nothing is held after',
    () async {
      for (final at in [0, 150]) {
        pad.down(1, 0, 0, Duration(milliseconds: at));
        pad.up(1, Duration(milliseconds: at + 80));
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(events, [
        for (var tap = 0; tap < 2; tap++) ...[
          ('button', 0x110, true),
          ('button', 0x110, false),
        ],
      ]);
    },
  );

  test('a second finger after a tap scrolls and picks nothing up', () async {
    pad.down(1, 0, 0, Duration.zero);
    pad.up(1, const Duration(milliseconds: 80));
    pad.down(1, 0, 0, const Duration(milliseconds: 150));
    pad.down(2, 20, 0, const Duration(milliseconds: 160));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    pad.move(1, 0, 20);
    pad.cancel();
    expect(events.skip(2), [
      ('scroll', 0.0, 10.0, false),
      ('scroll', 0.0, 0.0, true),
    ]);
  });

  test('cancelled and three-finger sequences never become clicks', () {
    pad.down(1, 0, 0, Duration.zero);
    pad.up(1, const Duration(milliseconds: 30), cancelled: true);
    for (final id in [1, 2, 3]) {
      pad.down(id, 0, 0, const Duration(milliseconds: 100));
    }
    for (final id in [1, 2, 3]) {
      pad.up(id, const Duration(milliseconds: 130));
    }
    expect(events, isEmpty);
  });

  test("a tap's wobble does not move the pointer", () {
    pad.down(1, 10, 10, Duration.zero);
    pad.move(1, 12, 11);
    pad.move(1, 11, 9);
    pad.up(1, const Duration(milliseconds: 90));
    expect(events, [('button', 0x110, true), ('button', 0x110, false)]);
  });

  test('a fast finger carries the pointer further than a slow one', () {
    double carried(int millisecondsPerStep) {
      events.clear();
      pad.down(1, 0, 0, Duration.zero);
      for (var i = 1; i <= 20; i++) {
        pad.move(1, i * 10, 0, Duration(milliseconds: i * millisecondsPerStep));
      }
      pad.up(1, Duration(milliseconds: 21 * millisecondsPerStep));
      return events.cast<(String, double, double)>().fold(
        0,
        (sum, event) => sum + event.$2,
      );
    }

    final slow = carried(90);
    final fast = carried(5);
    expect(slow, lessThan(200));
    expect(fast, greaterThan(350));
    expect(pointerGain(0), 0.6);
    expect(pointerGain(9), 2.5);
  });
}
