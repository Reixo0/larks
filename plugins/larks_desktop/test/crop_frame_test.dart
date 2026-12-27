import 'package:larks_desktop/src/phone/screenshot/crop_frame.dart';
import 'package:test/test.dart';

void main() {
  const w = 300.0, h = 600.0;
  const frame = CropFrame(0.2, 0.2, 0.8, 0.8); // 60..240, 120..480
  CropGrip? at(double x, double y) => frame.gripAt(x, y, w, h);
  CropFrame drag(CropGrip grip, double dx, double dy, [CropFrame from = frame]) =>
      from.moved(grip, dx, dy, w, h);
  void close(CropFrame a, CropFrame b) {
    for (final (x, y) in [
      (a.left, b.left),
      (a.top, b.top),
      (a.right, b.right),
      (a.bottom, b.bottom),
    ]) {
      expect(x, closeTo(y, 1e-9));
    }
  }

  test('a finger takes the nearest edges, the middle or nothing', () {
    expect(at(60, 120), (left: true, top: true, right: false, bottom: false));
    expect(at(230, 490), (left: false, top: false, right: true, bottom: true));
    expect(at(150, 100), (left: false, top: true, right: false, bottom: false));
    expect(at(40, 300), (left: true, top: false, right: false, bottom: false));
    expect(at(150, 300), cropMiddle);
    expect(at(150, 40), isNull);
  });

  test('edges follow the finger and stop at the picture and each other', () {
    const left = (left: true, top: false, right: false, bottom: false);
    close(drag(left, 30, 99), const CropFrame(0.3, 0.2, 0.8, 0.8));
    close(drag(left, -999, 0), const CropFrame(0, 0.2, 0.8, 0.8));
    close(drag(left, 999, 0), const CropFrame(0.72, 0.2, 0.8, 0.8));
    const corner = (left: false, top: false, right: true, bottom: true);
    close(drag(corner, 999, -999), const CropFrame(0.2, 0.2, 1, 0.24));
  });

  test('the middle moves the frame whole and keeps its size', () {
    close(drag(cropMiddle, 30, 60), const CropFrame(0.3, 0.3, 0.9, 0.9));
    close(drag(cropMiddle, 999, -999), const CropFrame(0.4, 0, 1, 0.6));
    expect(drag(cropMiddle, 50, 50, CropFrame.full), CropFrame.full);
  });

  test('a picture too small for its handles does not break', () {
    const all = (left: true, top: true, right: false, bottom: false);
    expect(CropFrame.full.moved(all, 5, 5, 10, 10), CropFrame.full);
    expect(CropFrame.full.moved(all, 5, 5, 0, 0), CropFrame.full);
  });

  test('a purpose is taken once and not late', () {
    final (hand, now) = (CropHandover(), DateTime(2026));
    hand.leave(CropPurpose.edit, now);
    expect(hand.take(now), CropPurpose.edit);
    expect(hand.take(now), isNull);
    hand.leave(CropPurpose.save, now);
    expect(hand.take(now.add(const Duration(seconds: 3))), isNull);
  });
}
