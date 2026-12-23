import 'package:flutter/widgets.dart';

/// Android's Display size: how much larger than by default everything is.
/// The panel's scale carries it, 2 being the default; the shell's environment
/// keeps it.
double androidDisplaySize = 1;

/// Logical pixels in an Android dp on a screen whose short side is [side]:
/// the phone's 1216 px are 415.7 dp at 468 dpi, and fewer at a larger
/// display size.
double androidDp(double side) => side / (1216 * 160 / 468) * androidDisplaySize;

/// What a screen's [side] is at the default display size. Tells a phone from
/// a larger screen: a smaller display size widens the phone's logical side.
double atDefaultDisplaySize(double side) => side * androidDisplaySize;

/// Android's font scale (FontScaleConverterFactory): small text grows by all
/// of it, large text by less, so headings do not outgrow the screen. Sizes
/// between the table's are interpolated.
@immutable
class AndroidTextScaler extends TextScaler {
  const AndroidTextScaler(this.percent, {this.lpPerDp = dp});

  final int percent;

  /// How many of the caller's units are in a dp.
  final double lpPerDp;

  AndroidTextScaler inUnitsOf(double lpPerDp) =>
      AndroidTextScaler(percent, lpPerDp: lpPerDp);

  /// Logical pixels in a dp on the phone.
  static const double dp = 234 / 160;

  static const List<double> _sp = [8, 10, 12, 14, 18, 20, 24, 30, 100];
  static const Map<int, List<double>> _dp = {
    115: [9.2, 11.5, 13.8, 16.4, 19.8, 21.8, 25.2, 30, 100],
    130: [10.4, 13, 15.6, 18.8, 21.6, 23.6, 26.4, 30, 100],
    150: [12, 15, 18, 22, 24, 26, 28, 30, 100],
    180: [14.4, 18, 21.6, 24.4, 27.6, 30.8, 32.8, 34.8, 100],
    200: [16, 20, 24, 26, 30, 34, 36, 38, 100],
  };

  @override
  double scale(double fontSize) {
    final table = _dp[percent];
    final sp = fontSize / lpPerDp;
    if (table == null || sp <= _sp.first) return fontSize * percent / 100;
    if (sp >= _sp.last) return fontSize;
    final above = _sp.indexWhere((size) => size >= sp);
    final t = (sp - _sp[above - 1]) / (_sp[above] - _sp[above - 1]);
    return (table[above - 1] + (table[above] - table[above - 1]) * t) * lpPerDp;
  }

  @override
  double get textScaleFactor => percent / 100;

  @override
  bool operator ==(Object other) =>
      other is AndroidTextScaler &&
      other.percent == percent &&
      other.lpPerDp == lpPerDp;

  @override
  int get hashCode => Object.hash(percent, lpPerDp);
}

/// Another scaler's sizes times a factor, for a scene drawn at a scale of
/// its own.
@immutable
class ScaledTextScaler extends TextScaler {
  const ScaledTextScaler(this.inner, this.factor);

  final TextScaler inner;
  final double factor;

  @override
  double scale(double fontSize) => inner.scale(fontSize) * factor;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is ScaledTextScaler &&
      other.inner == inner &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(inner, factor);
}
