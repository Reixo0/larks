import 'package:larks_desktop/src/phone/scene/cutout_ring_model.dart';
import 'package:test/test.dart';

CutoutRingItem _item(int id, int progress, [String label = 'a.zip']) =>
    CutoutRingItem(id: id, app: 'app', progress: progress, label: label);

void main() {
  late CutoutRingDownloads ring;
  setUp(() => ring = CutoutRingDownloads());

  void update(
    int now,
    List<CutoutRingItem> items, {
    Set<int> dismissed = const {},
  }) => ring.update(items, dismissed: dismissed, now: now, minimumMs: 500);
  bool advance(int now) => ring.advance(now, finishMs: 1000, errorMs: 600);

  test('a download runs, finishes and goes', () {
    update(0, []);
    update(10, [_item(1, 40)]);
    expect(ring.phase, CutoutRingPhase.running);
    expect(ring.progress, 40);
    update(2000, [_item(1, 100)]);
    expect(ring.phase, CutoutRingPhase.finishing);
    expect(ring.progress, 100);
    expect(advance(2999), isFalse);
    expect(advance(3000), isTrue);
    expect(ring.phase, CutoutRingPhase.idle);
    // Its notification stays, and leaves later: no second finish.
    update(4000, [_item(1, 100)]);
    expect(ring.phase, CutoutRingPhase.idle);
    update(5000, []);
    expect(ring.phase, CutoutRingPhase.idle);
  });

  test('a brief one shows for the minimum time', () {
    update(0, []);
    update(10, [_item(1, 40)]);
    update(100, []);
    expect(ring.phase, CutoutRingPhase.waiting);
    expect(ring.nextChange(100), 510);
    expect(ring.shows(100), isTrue);
    expect(advance(510), isTrue);
    expect(ring.phase, CutoutRingPhase.finishing);
    expect(ring.elapsed(510), 0);
  });

  test('one that was over before the ring came on is no news', () {
    update(0, [_item(1, 100)]);
    expect(ring.phase, CutoutRingPhase.idle);
    // It starts again.
    update(10, [_item(1, 20)]);
    expect(ring.phase, CutoutRingPhase.running);
  });

  test('removing a download by hand is an error once it got going', () {
    update(0, []);
    update(10, [_item(1, 50)]);
    update(20, [], dismissed: {1});
    expect(ring.phase, CutoutRingPhase.error);
    expect(advance(620), isTrue);
    expect(ring.phase, CutoutRingPhase.idle);
    update(700, [_item(2, 3)]);
    update(710, [], dismissed: {2});
    expect(ring.phase, CutoutRingPhase.idle);
  });

  test('several add up, and the furthest gives the name', () {
    update(0, [_item(1, 20, 'one'), _item(2, 61, 'two')]);
    expect((ring.progress, ring.count, ring.label), (40, 2, 'two'));
    // One is done: the finish plays, then the other goes on.
    update(1000, [_item(1, 20, 'one'), _item(2, 100, 'two')]);
    expect(ring.phase, CutoutRingPhase.finishing);
    advance(2000);
    expect(ring.phase, CutoutRingPhase.running);
    expect((ring.progress, ring.count), (20, 1));
    // Moving on ends another's finish.
    update(2100, [_item(1, 25, 'one'), _item(3, 100)]);
    expect(ring.phase, isNot(CutoutRingPhase.running));
    update(2200, [_item(1, 30, 'one'), _item(3, 100)]);
    expect(ring.phase, CutoutRingPhase.running);
  });

  test('something else changing does not end a finish', () {
    update(0, []);
    update(10, [_item(1, 50)]);
    update(1000, []);
    expect(ring.phase, CutoutRingPhase.finishing);
    update(1100, []);
    expect(ring.phase, CutoutRingPhase.finishing);
  });

  test('a download at zero shows nothing, a stuck one goes', () {
    update(0, [_item(1, 0)]);
    expect(ring.shows(0), isFalse);
    update(100, [_item(1, 1)]);
    expect(ring.shows(100), isTrue);
    expect(ring.nextChange(100), 10100);
    expect(ring.shows(10100), isFalse);
    expect(ring.nextChange(10100), isNull);
    update(20000, [_item(1, 2)]);
    expect(ring.shows(20000), isTrue);
  });

  test('a long stopped download leaves the sum to newer ones', () {
    update(0, [_item(1, 10)]);
    update(400000, [_item(1, 10), _item(2, 50)]);
    expect((ring.progress, ring.count), (50, 1));
  });

  test('untitled downloads have no name', () {
    update(0, [_item(1, 10, 'Untitled')]);
    expect(ring.label, isNull);
  });

  test('names are cut where the setting says', () {
    expect(cutoutTruncated('short', 5, 0), 'short');
    expect(cutoutTruncated('abcdefghij', 6, 0), 'abc…ij');
    expect(cutoutTruncated('abcdefghij', 6, 1), '…fghij');
    expect(cutoutTruncated('abcdefghij', 6, 2), 'abcde…');
  });

  test('easings start at nothing and end full', () {
    for (var easing = 0; easing < 4; easing++) {
      expect(cutoutEased(0, easing), closeTo(0, 1e-9));
      expect(cutoutEased(1, easing), closeTo(1, 1e-9));
    }
    expect(cutoutEased(0.5, 1), 0.25);
    expect(cutoutEased(0.5, 2), 0.75);
  });

  test('the finish ends gone', () {
    for (final style in [0, 1]) {
      final finish = CutoutFinish(
        style: style,
        holdMs: 500,
        exitMs: 500,
        pulse: true,
      );
      expect(finish.durationMs, 1600);
      expect(finish.at(0).alpha, closeTo(1, 1e-9));
      expect(finish.at(400).alpha, closeTo(0.7, 1e-9));
      expect(finish.at(800).alpha, closeTo(1, 1e-9));
      expect(finish.at(1600).alpha, closeTo(0, 1e-9));
    }
    const snap = CutoutFinish(style: 2, holdMs: 500, exitMs: 500, pulse: true);
    expect(snap.durationMs, 0);
    const none = CutoutFinish(style: 0, holdMs: 0, exitMs: 0, pulse: false);
    expect(none.durationMs, 0);
    expect(none.at(0).alpha, closeTo(0, 1e-9));
    // The shine runs over every segment.
    const cascade = CutoutFinish(
      style: 1,
      holdMs: 500,
      exitMs: 500,
      pulse: false,
    );
    expect(cascade.at(0).segment, 0);
    expect(cascade.at(479).segment, 13);
    expect(cascade.at(481).segment, -1);
  });

  test('the error flashes twice', () {
    expect(cutoutErrorAlpha(0), 0);
    expect(cutoutErrorAlpha(150), 1);
    expect(cutoutErrorAlpha(300), 0);
    expect(cutoutErrorAlpha(450), 1);
    expect(cutoutErrorAlpha(600), 0);
  });

  test('the charging pulse never jumps', () {
    expect(cutoutPulse(0), closeTo(1, 1e-9));
    expect(cutoutPulse(0.5), closeTo(0, 1e-9));
    expect(cutoutPulse(1), closeTo(1, 1e-9));
    for (var i = 0; i < 100; i++) {
      final step = cutoutPulse((i + 1) / 100) - cutoutPulse(i / 100);
      expect(step.abs(), lessThan(0.04));
    }
  });
}
