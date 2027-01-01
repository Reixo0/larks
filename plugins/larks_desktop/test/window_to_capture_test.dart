import 'package:larks_desktop/src/phone/screenshot/window_to_capture.dart';
import 'package:test/test.dart';

void main() {
  test('the topmost window under the pointer is taken', () {
    const low = (left: 0.0, top: 0.0, right: 100.0, bottom: 100.0, z: 2);
    const high = (left: 50.0, top: 50.0, right: 150.0, bottom: 150.0, z: 5);
    expect(windowToCapture(60, 60, [high, low]), high);
    expect(windowToCapture(10, 10, [high, low]), low);
    expect(windowToCapture(300, 10, [high, low]), isNull);
  });
}
