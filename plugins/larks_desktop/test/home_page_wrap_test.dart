import 'package:larks_desktop/src/launcher/home_page_wrap.dart';
import 'package:test/test.dart';

void main() {
  // Three pages of 100.
  double target(double pixels, double velocity) => wrappingTarget(
    pixels: pixels,
    velocity: velocity,
    end: 200,
    width: 100,
    flingAt: 10,
  );

  test('a swipe settles on a page, or one past an end', () {
    expect(target(130, 0), 100);
    expect(target(110, 50), 200);
    expect(target(205, 50), 300);
    expect(target(-5, -50), -100);
    expect(target(-30, 50), 0);
    expect(target(230, -50), 200);
    expect(target(290, 900), 300);
  });

  test('the pages stop one page past an end', () {
    expect(wrappingExcess(290, 295, 200, 100), 0);
    expect(wrappingExcess(290, 320, 200, 100), 20);
    expect(wrappingExcess(-90, -130, 200, 100), -30);
    expect(wrappingExcess(310, 305, 200, 100), 0);
    expect(wrappingExcess(310, 315, 200, 100), 5);
  });

  test('past an end they continue at the other', () {
    expect(wrappedPlace(300, 200, 100), 0);
    expect(wrappedPlace(-100, 200, 100), 200);
    expect(wrappedPlace(280, 200, 100), -20);
    expect(wrappedPlace(200, 200, 100), isNull);
    expect(wrappedPlace(230, 200, 100), isNull);
    expect(pagesPastEnd(250, 200, 100), 0.5);
    expect(pagesPastEnd(-25, 200, 100), -0.25);
    expect(pagesPastEnd(150, 200, 100), 0);
  });
}
