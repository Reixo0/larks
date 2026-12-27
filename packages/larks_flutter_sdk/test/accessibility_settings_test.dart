import 'package:larks_flutter_sdk/src/settings/accessibility_settings.dart';
import 'package:test/test.dart';

void main() {
  Matcher near(List<double> color) => pairwiseCompare<double, double>(
    color,
    (a, b) => (a - b).abs() < 0.03,
    '',
  );

  test('settings keep what they are given and stay in range', () {
    const plain = ShellAccessibilitySettings();
    expect(ShellAccessibilitySettings.fromJson(null), plain);
    expect(ShellAccessibilitySettings.fromJson(plain.toJson()), plain);
    final read = ShellAccessibilitySettings.fromJson(const <String, Object>{
      'colorCorrection': true,
      'colorCorrectionMode': 13,
      'colorCorrectionLevel': 40,
      'touchHoldDelay': 1500,
      'actionTimeout': 30000,
      'audioBalance': -3,
      'monoAudio': true,
    });
    expect(read.colorCorrectionMode, ColorCorrection.tritanomaly);
    expect(read.colorCorrectionLevel, 10);
    expect(read.audioBalance, -1);
    expect(ShellAccessibilitySettings.fromJson(read.toJson()), read);
    expect(read == plain, isFalse);
  });

  test('a message stays for the longer of the two', () {
    const usual = Duration(seconds: 6);
    expect(const ShellAccessibilitySettings().timeout(usual), usual);
    const long = ShellAccessibilitySettings(actionTimeout: 10000);
    expect(long.timeout(usual), const Duration(seconds: 10));
    expect(
      long.timeout(const Duration(seconds: 15)),
      const Duration(seconds: 15),
    );
  });

  test('nothing chosen leaves the colors alone', () {
    expect(
      ScreenMixing.of(const ShellAccessibilitySettings()),
      ScreenMixing.plain,
    );
  });

  test('inversion turns the brightness round and keeps the hue', () {
    final mixing = ScreenMixing.of(
      const ShellAccessibilitySettings(colorInversion: true),
    );
    expect(mixing.inverted, isTrue);
    expect(mixing.shown([1, 1, 1]), near([0, 0, 0]));
    expect(mixing.shown([0, 0, 0]), near([1, 1, 1]));
    final red = mixing.shown([1, 0, 0]);
    expect(red[0], greaterThan(red[1]));
  });

  test('correction keeps white and grey and moves only colors', () {
    for (final mode in ColorCorrection.values) {
      final mixing = ScreenMixing.of(
        ShellAccessibilitySettings(
          colorCorrection: true,
          colorCorrectionMode: mode,
        ),
      );
      expect(mixing.shown([1, 1, 1]), near([1, 1, 1]), reason: mode.name);
      expect(mixing.shown([0.5, 0.5, 0.5]), near([0.5, 0.5, 0.5]));
      const color = [0.8, 0.3, 0.3];
      const other = [0.3, 0.3, 0.8];
      expect([
        ...mixing.shown(color),
        ...mixing.shown(other),
      ], isNot(near([...color, ...other])));
    }
    final grey = ScreenMixing.of(
      const ShellAccessibilitySettings(
        colorCorrection: true,
        colorCorrectionMode: ColorCorrection.grayscale,
      ),
    );
    expect(grey.shown([0, 1, 0]), near([0.7152, 0.7152, 0.7152]));
    expect(
      grey,
      ScreenMixing.of(const ShellAccessibilitySettings(), readingMode: true),
    );
  });

  test('no weight is more than the screen can take', () {
    for (final mode in ColorCorrection.values) {
      for (var level = 1; level <= 10; level++) {
        for (final inversion in [false, true]) {
          final mixing = ScreenMixing.of(
            ShellAccessibilitySettings(
              colorCorrection: true,
              colorCorrectionMode: mode,
              colorCorrectionLevel: level,
              colorInversion: inversion,
            ),
          );
          for (final weight in mixing.rows) {
            expect(weight.abs(), lessThan(3.9));
          }
        }
      }
    }
  });
}
