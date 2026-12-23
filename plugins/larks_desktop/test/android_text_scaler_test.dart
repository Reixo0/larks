import 'package:flutter_test/flutter_test.dart';
import 'package:larks_desktop/src/core/android_text_scaler.dart';

void main() {
  double dp(int percent, double sp) =>
      AndroidTextScaler(percent).scale(sp * AndroidTextScaler.dp) /
      AndroidTextScaler.dp;

  test("text grows as Android's, large text by less", () {
    expect(dp(100, 14), closeTo(14, 1e-9));
    expect(dp(85, 20), closeTo(17, 1e-9));
    expect(dp(200, 14), closeTo(26, 1e-9));
    expect(dp(200, 24), closeTo(36, 1e-9));
    expect(dp(130, 16), closeTo((18.8 + 21.6) / 2, 1e-9));
    expect(dp(200, 120), closeTo(120, 1e-9));
    expect(dp(150, 6), closeTo(9, 1e-9));
  });

  test("a scene in Android's own units", () {
    expect(
      const AndroidTextScaler(200).inUnitsOf(1).scale(14),
      closeTo(26, 1e-9),
    );
  });

  test('a scene of its own scale keeps the sizes', () {
    const inner = AndroidTextScaler(200);
    const scaled = ScaledTextScaler(inner, 1.5);
    expect(scaled.scale(20), closeTo(inner.scale(20) * 1.5, 1e-9));
  });
}
