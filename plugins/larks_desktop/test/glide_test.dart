import 'package:larks_desktop/src/phone/game/glide.dart';
import 'package:test/test.dart';

void main() {
  test('it stretches on its way right and comes together there', () {
    final glide = Glide()..go([-100, 0, -100, 0, 0]);
    var widest = 0.0;
    var last = -100.0;
    var frames = 0;
    while (!glide.resting) {
      glide.step(1 / 120);
      final [left, _, right, _, _] = glide.off;
      expect(left, greaterThanOrEqualTo(last), reason: 'never back');
      expect(right, lessThanOrEqualTo(0), reason: 'never past it');
      last = left;
      if (right - left > widest) widest = right - left;
      frames++;
    }
    expect(widest, inInclusiveRange(15, 50));
    expect(frames, inInclusiveRange(30, 80));
    expect(glide.off, everyElement(0));
  });

  test('sent back half way, it keeps its speed at first', () {
    final glide = Glide()..go([0, -100, 0, -100, 0]);
    for (var i = 0; i < 6; i++) {
      glide.step(1 / 120);
    }
    final low = glide.off[3];
    glide
      ..go([0, 100 + glide.off[1], 0, 100 + low, 0])
      ..step(1 / 120);
    expect(glide.off[3], greaterThan(100 + low));
  });

  test('a long pause ends it', () {
    final glide = Glide()..go([-900, -300, -900, -300, 9]);
    glide.step(2);
    expect(glide.resting, isTrue);
  });
}
