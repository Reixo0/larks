import 'dart:math' as math;

import 'package:meta/meta.dart';

/// Which colors Android's color correction helps to tell apart, by the
/// number its settings keep.
enum ColorCorrection {
  deuteranomaly(12),
  protanomaly(11),
  tritanomaly(13),
  grayscale(0);

  const ColorCorrection(this.number);

  final int number;
}

/// Larks's `accessibility` settings, with Android's defaults. The sound's
/// are larksd's (sound_mix.rs).
@immutable
class ShellAccessibilitySettings {
  const ShellAccessibilitySettings({
    this.colorCorrection = false,
    this.colorCorrectionMode = ColorCorrection.deuteranomaly,
    this.colorCorrectionLevel = defaultLevel,
    this.colorInversion = false,
    this.removeAnimations = false,
    this.touchHoldDelay = defaultHold,
    this.actionTimeout = 0,
    this.monoAudio = false,
    this.audioBalance = 0,
  });

  final bool colorCorrection;
  final ColorCorrection colorCorrectionMode;

  /// From 1 to 10.
  final int colorCorrectionLevel;
  static const int defaultLevel = 7;

  final bool colorInversion;
  final bool removeAnimations;

  /// Milliseconds: 400, 1000 or 1500.
  final int touchHoldDelay;
  static const int defaultHold = 400;

  /// Milliseconds a message that asks for something stays at least.
  final int actionTimeout;

  final bool monoAudio;

  /// From -1, only the left, to 1, only the right.
  final double audioBalance;

  /// How long to show a message that would go after [usual]
  /// (AccessibilityManager.getRecommendedTimeoutMillis).
  Duration timeout(Duration usual) => usual.inMilliseconds >= actionTimeout
      ? usual
      : Duration(milliseconds: actionTimeout);

  Map<String, Object> toJson() => <String, Object>{
    'colorCorrection': colorCorrection,
    'colorCorrectionMode': colorCorrectionMode.number,
    'colorCorrectionLevel': colorCorrectionLevel,
    'colorInversion': colorInversion,
    'removeAnimations': removeAnimations,
    'touchHoldDelay': touchHoldDelay,
    'actionTimeout': actionTimeout,
    'monoAudio': monoAudio,
    'audioBalance': audioBalance,
  };

  factory ShellAccessibilitySettings.fromJson(Object? value) {
    final json = value is Map ? value : const <Object?, Object?>{};
    num number(String key, num usual, num low, num high) {
      final kept = json[key];
      return kept is num ? kept.clamp(low, high) : usual;
    }

    return ShellAccessibilitySettings(
      colorCorrection: json['colorCorrection'] == true,
      colorCorrectionMode: ColorCorrection.values.firstWhere(
        (mode) => mode.number == json['colorCorrectionMode'],
        orElse: () => ColorCorrection.deuteranomaly,
      ),
      colorCorrectionLevel: number(
        'colorCorrectionLevel',
        defaultLevel,
        1,
        10,
      ).round(),
      colorInversion: json['colorInversion'] == true,
      removeAnimations: json['removeAnimations'] == true,
      touchHoldDelay: number('touchHoldDelay', defaultHold, 100, 3000).round(),
      actionTimeout: number('actionTimeout', 0, 0, 120000).round(),
      monoAudio: json['monoAudio'] == true,
      audioBalance: number('audioBalance', 0, -1, 1).toDouble(),
    );
  }

  List<Object> get _all => <Object>[
    colorCorrection,
    colorCorrectionMode,
    colorCorrectionLevel,
    colorInversion,
    removeAnimations,
    touchHoldDelay,
    actionTimeout,
    monoAudio,
    audioBalance,
  ];

  @override
  bool operator ==(Object other) {
    if (other is! ShellAccessibilitySettings) return false;
    final (mine, theirs) = (_all, other._all);
    for (var i = 0; i < mine.length; i++) {
      if (mine[i] != theirs[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_all);
}

/// How the screen mixes its red, green and blue out of the picture's: a row
/// for each, and whether light then turns to dark.
@immutable
class ScreenMixing {
  const ScreenMixing(this.rows, {this.inverted = false});

  /// What [accessibility] and LiveDisplay's reading mode make of the screen,
  /// in Android's order: the correction (SurfaceFlinger's daltonizer), the
  /// greys, the inversion (DisplayTransformManager).
  factory ScreenMixing.of(
    ShellAccessibilitySettings accessibility, {
    bool readingMode = false,
  }) {
    final mode = accessibility.colorCorrectionMode;
    var rows = _identity;
    if (accessibility.colorCorrection && mode != ColorCorrection.grayscale) {
      rows = _corrected(mode, accessibility.colorCorrectionLevel / 10);
    }
    if (readingMode ||
        (accessibility.colorCorrection && mode == ColorCorrection.grayscale)) {
      rows = _times(_grey, rows);
    }
    if (!accessibility.colorInversion) return ScreenMixing(rows);
    return ScreenMixing(_times(_inversion, rows), inverted: true);
  }

  static const ScreenMixing plain = ScreenMixing(_identity);

  final List<double> rows;
  final bool inverted;

  static const List<double> _identity = <double>[1, 0, 0, 0, 1, 0, 0, 0, 1];

  /// Every row the picture's luminance.
  static const List<double> _grey = <double>[
    0.2126, 0.7152, 0.0722, //
    0.2126, 0.7152, 0.0722,
    0.2126, 0.7152, 0.0722,
  ];

  /// MATRIX_INVERT_COLOR, which turns the brightness round and keeps the
  /// hue, is one less these.
  static const List<double> _inversion = <double>[
    -0.402, 1.174, 0.228, //
    0.598, 0.174, 0.228,
    0.599, 1.175, -0.772,
  ];

  static List<double> _times(List<double> a, List<double> b) => <double>[
    for (var row = 0; row < 3; row++)
      for (var column = 0; column < 3; column++)
        a[row * 3] * b[column] +
            a[row * 3 + 1] * b[3 + column] +
            a[row * 3 + 2] * b[6 + column],
  ];

  /// Daltonizer::updateColorTransformNew: what an eye with the weakness
  /// misses of the picture goes to the colors it sees.
  static List<double> _corrected(ColorCorrection mode, double level) {
    final (parameters, spread) = _weaknesses[mode]!;
    final seen = <double>[
      for (final (a, b, c) in parameters) a * level * level + b * level + c,
    ];
    final missed = <double>[for (var i = 0; i < 9; i++) _identity[i] - seen[i]];
    final added = _times(spread, missed);
    return <double>[for (var i = 0; i < 9; i++) _identity[i] + added[i]];
  }

  /// SurfaceFlinger's kSimulationParams, and where the error goes.
  static const _weaknesses =
      <ColorCorrection, (List<(double, double, double)>, List<double>)>{
        ColorCorrection.protanomaly: (
          [
            (0.4720, -1.2946, 0.9857),
            (-0.6128, 1.6326, 0.0187),
            (0.1407, -0.3380, -0.0044),
            (-0.1420, 0.2488, 0.0044),
            (0.1872, -0.3908, 0.9942),
            (-0.0451, 0.1420, 0.0013),
            (0.0222, -0.0253, -0.0004),
            (-0.0290, -0.0201, 0.0006),
            (0.0068, 0.0454, 0.9990),
          ],
          [0, 0, 0, 0.7, 1, 0, 0.7, 0, 1],
        ),
        ColorCorrection.deuteranomaly: (
          [
            (0.5442, -1.1454, 0.9818),
            (-0.7091, 1.5287, 0.0238),
            (0.1650, -0.3833, -0.0055),
            (-0.1664, 0.4368, 0.0056),
            (0.2178, -0.5327, 0.9927),
            (-0.0514, 0.0958, 0.0017),
            (0.0180, -0.0288, -0.0006),
            (-0.0232, -0.0649, 0.0007),
            (0.0052, 0.0360, 0.9998),
          ],
          [1, 0.7, 0, 0, 0, 0, 0, 0.7, 1],
        ),
        ColorCorrection.tritanomaly: (
          [
            (0.4275, -0.0181, 0.9307),
            (-0.2454, 0.0013, 0.0827),
            (-0.1821, 0.0168, -0.0134),
            (-0.1280, 0.0047, 0.0202),
            (0.0233, -0.0398, 0.9728),
            (0.1048, 0.0352, 0.0070),
            (-0.0156, 0.0061, 0.0071),
            (0.3841, 0.2947, 0.0151),
            (-0.3685, -0.3008, 0.9778),
          ],
          [1, 0, 0.7, 0, 1, 0.7, 0, 0, 0],
        ),
      };

  /// What the screen shows of [color], each from 0 to 1.
  List<double> shown(List<double> color) => <double>[
    for (var row = 0; row < 3; row++)
      _side(
        math.min(
          1,
          math.max(
            0,
            rows[row * 3] * color[0] +
                rows[row * 3 + 1] * color[1] +
                rows[row * 3 + 2] * color[2],
          ),
        ),
      ),
  ];

  double _side(double value) => inverted ? 1 - value : value;

  @override
  bool operator ==(Object other) {
    if (other is! ScreenMixing || other.inverted != inverted) return false;
    for (var i = 0; i < 9; i++) {
      if (other.rows[i] != rows[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(inverted, Object.hashAll(rows));
}
