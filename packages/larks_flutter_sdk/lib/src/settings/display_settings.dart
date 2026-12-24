import 'package:meta/meta.dart';

import 'day_schedule.dart';
import 'display_cutout.dart';

/// Android's Clock and Colors screen savers.
enum ScreenSaverKind { clock, colors }

/// Larks's `display` settings: Night Light, when the dark theme comes and
/// goes, and adaptive brightness. Whether the theme is dark is
/// `appearance.colorSchemePreference`. Times are minutes from midnight;
/// defaults are Android's.
@immutable
class ShellDisplaySettings {
  const ShellDisplaySettings({
    this.nightLight = false,
    this.nightLightSchedule = const DaySchedule(),
    this.nightLightIntensity = defaultIntensity,
    this.darkSchedule = const DaySchedule(),
    this.adaptiveBrightness,
    this.adaptiveOneShot = false,
    this.minimumRefreshRate = 60,
    this.extremeRefreshRate = false,
    this.extraDim = false,
    this.extraDimStrength = defaultStrength,
    this.readingMode = false,
    this.colorCalibration = uncalibrated,
    this.cutout = DisplayCutout.standard,
    this.fullScreenApps = const <String>[],
    this.extraDimPersist = false,
    this.fontSize = 100,
    this.boldText = false,
    this.tapToWake = true,
    this.preventAccidentalWake = false,
    this.faceDownDetection = true,
    this.wakeOnPlug = false,
    this.screenSaver = false,
    this.screenSaverKind = ScreenSaverKind.clock,
  });

  /// config_nightDisplayColorTemperature{Min,Max}, and where the default of
  /// 2850 K lies between them: the higher the intensity, the warmer.
  static const double warmest = 2596;
  static const double coolest = 4082;
  static const double defaultIntensity = 0.829;

  final bool nightLight;
  final DaySchedule nightLightSchedule;
  final double nightLightIntensity;
  final DaySchedule darkSchedule;

  /// Null until it was ever set here: the shell kept it on its own before.
  final bool? adaptiveBrightness;

  /// EvolutionX's one shot auto-brightness: only as the screen turns on.
  final bool adaptiveOneShot;

  /// The rate in Hz an idle screen drops to at most, and whether it never
  /// drops. larksd's refresh_policy.rs reads both.
  final int minimumRefreshRate;
  final bool extremeRefreshRate;

  /// Dims the screen below its lowest brightness, by [extraDimStrength]
  /// percent; unless [extraDimPersist], a restart of the phone ends it.
  final bool extraDim;
  final int extraDimStrength;

  /// LiveDisplay's reading mode: the screen in greys.
  final bool readingMode;

  /// LiveDisplay's color calibration: how much of red, green and blue the
  /// screen shows, in percent, from [leastColor] on.
  final List<int> colorCalibration;
  static const List<int> uncalibrated = <int>[100, 100, 100];
  static const int leastColor = 10;

  final DisplayCutout cutout;

  /// The Android apps that fill the screen whatever aspect ratio they allow,
  /// by package; LarksDroid reads them.
  final List<String> fullScreenApps;
  final bool extraDimPersist;

  /// config_reduceBrightColorsStrength{Min,Max,Default}.
  static const int weakest = 25;
  static const int strongest = 90;
  static const int defaultStrength = 50;

  /// Android's font scale in percent, and its bold text.
  final int fontSize;
  final bool boldText;

  /// Whether a double tap on the dark screen turns it on; larksd reads it.
  final bool tapToWake;

  /// Whether that double tap is ignored while something covers the
  /// proximity sensor, whether the screen turns off soon after the phone is
  /// laid on it, and whether the charger coming or going lights it. larksd's
  /// dpms.rs reads all of them.
  final bool preventAccidentalWake;
  final bool faceDownDetection;
  final bool wakeOnPlug;

  /// Whether a charging phone shows [screenSaverKind] instead of a dark
  /// screen; larksd reads the first.
  final bool screenSaver;
  final ScreenSaverKind screenSaverKind;

  /// How much red, green and blue Night Light leaves while it is on
  /// (config_nightDisplayColorTemperatureCoefficientsNative).
  List<double> get nightLightGains {
    final kelvin = coolest - (coolest - warmest) * nightLightIntensity;
    double gain(double a, double b, double c) =>
        (a * kelvin * kelvin + b * kelvin + c).clamp(0.0, 1.0);
    return <double>[
      1,
      gain(-0.00000000962353339, 0.000153045476, 0.390782778),
      gain(-0.0000000189359041, 0.000302412211, -0.198650895),
    ];
  }

  /// How much of every colour Extra dim leaves
  /// (config_reduceBrightColorsCoefficientsNonlinear).
  double get extraDimGain {
    final strength = extraDimStrength / 100;
    return -0.4429953456 * strength * strength -
        0.2434077725 * strength +
        0.9809063061;
  }

  /// What Night Light, Extra dim and the calibration leave of red, green and
  /// blue together.
  List<double> get tint {
    final dim = extraDim ? extraDimGain : 1.0;
    return <double>[
      for (final (i, gain)
          in (nightLight ? nightLightGains : const <double>[1, 1, 1]).indexed)
        gain * dim * colorCalibration[i] / 100,
    ];
  }

  ShellDisplaySettings copyWith({
    bool? nightLight,
    bool? adaptiveBrightness,
    bool? extraDim,
  }) => ShellDisplaySettings(
    nightLight: nightLight ?? this.nightLight,
    nightLightSchedule: nightLightSchedule,
    nightLightIntensity: nightLightIntensity,
    darkSchedule: darkSchedule,
    adaptiveBrightness: adaptiveBrightness ?? this.adaptiveBrightness,
    adaptiveOneShot: adaptiveOneShot,
    minimumRefreshRate: minimumRefreshRate,
    extremeRefreshRate: extremeRefreshRate,
    extraDim: extraDim ?? this.extraDim,
    extraDimStrength: extraDimStrength,
    readingMode: readingMode,
    colorCalibration: colorCalibration,
    cutout: cutout,
    fullScreenApps: fullScreenApps,
    extraDimPersist: extraDimPersist,
    fontSize: fontSize,
    boldText: boldText,
    tapToWake: tapToWake,
    preventAccidentalWake: preventAccidentalWake,
    faceDownDetection: faceDownDetection,
    wakeOnPlug: wakeOnPlug,
    screenSaver: screenSaver,
    screenSaverKind: screenSaverKind,
  );

  Map<String, Object> toJson() => <String, Object>{
    'nightLight': nightLight,
    ...nightLightSchedule.toJson('nightLight'),
    'nightLightIntensity': nightLightIntensity,
    ...darkSchedule.toJson('dark'),
    'adaptiveBrightness': ?adaptiveBrightness,
    'adaptiveOneShot': adaptiveOneShot,
    'minimumRefreshRate': minimumRefreshRate,
    'extremeRefreshRate': extremeRefreshRate,
    'extraDim': extraDim,
    'extraDimStrength': extraDimStrength,
    'readingMode': readingMode,
    'colorCalibration': colorCalibration,
    'cutout': cutout.name,
    'fullScreenApps': fullScreenApps,
    'extraDimPersist': extraDimPersist,
    'fontSize': fontSize,
    'boldText': boldText,
    'tapToWake': tapToWake,
    'preventAccidentalWake': preventAccidentalWake,
    'faceDownDetection': faceDownDetection,
    'wakeOnPlug': wakeOnPlug,
    'screenSaver': screenSaver,
    'screenSaverKind': screenSaverKind.name,
  };

  factory ShellDisplaySettings.fromJson(Object? value) {
    final json = value is Map ? value : const <Object?, Object?>{};
    final intensity = json['nightLightIntensity'];
    final adaptive = json['adaptiveBrightness'];
    final minimum = json['minimumRefreshRate'];
    final strength = json['extraDimStrength'];
    final font = json['fontSize'];
    return ShellDisplaySettings(
      nightLight: json['nightLight'] == true,
      nightLightSchedule: DaySchedule.fromJson(json, 'nightLight'),
      nightLightIntensity: intensity is num
          ? intensity.toDouble().clamp(0.0, 1.0)
          : defaultIntensity,
      darkSchedule: DaySchedule.fromJson(json, 'dark'),
      adaptiveBrightness: adaptive is bool ? adaptive : null,
      adaptiveOneShot: json['adaptiveOneShot'] == true,
      minimumRefreshRate: minimum is num ? minimum.round().clamp(60, 1000) : 60,
      extremeRefreshRate: json['extremeRefreshRate'] == true,
      extraDim: json['extraDim'] == true,
      extraDimStrength: strength is num
          ? strength.round().clamp(weakest, strongest)
          : defaultStrength,
      extraDimPersist: json['extraDimPersist'] == true,
      readingMode: json['readingMode'] == true,
      colorCalibration: _calibration(json['colorCalibration']),
      cutout: DisplayCutout.fromJson(json['cutout']),
      fullScreenApps: switch (json['fullScreenApps']) {
        final List<Object?> apps => apps.whereType<String>().toList(),
        _ => const <String>[],
      },
      fontSize: font is num ? font.round().clamp(85, 200) : 100,
      boldText: json['boldText'] == true,
      tapToWake: json['tapToWake'] != false,
      preventAccidentalWake: json['preventAccidentalWake'] == true,
      faceDownDetection: json['faceDownDetection'] != false,
      wakeOnPlug: json['wakeOnPlug'] == true,
      screenSaver: json['screenSaver'] == true,
      screenSaverKind:
          ScreenSaverKind.values.asNameMap()[json['screenSaverKind']] ??
          ScreenSaverKind.clock,
    );
  }

  static List<int> _calibration(Object? json) =>
      json is List && json.length == 3 && json.every((each) => each is num)
      ? <int>[
          for (final each in json)
            (each as num).round().clamp(leastColor, 100),
        ]
      : uncalibrated;

  @override
  bool operator ==(Object other) =>
      other is ShellDisplaySettings &&
      other.nightLight == nightLight &&
      other.nightLightSchedule == nightLightSchedule &&
      other.nightLightIntensity == nightLightIntensity &&
      other.darkSchedule == darkSchedule &&
      other.adaptiveBrightness == adaptiveBrightness &&
      other.adaptiveOneShot == adaptiveOneShot &&
      other.minimumRefreshRate == minimumRefreshRate &&
      other.extremeRefreshRate == extremeRefreshRate &&
      other.extraDim == extraDim &&
      other.extraDimStrength == extraDimStrength &&
      other.readingMode == readingMode &&
      other.colorCalibration[0] == colorCalibration[0] &&
      other.colorCalibration[1] == colorCalibration[1] &&
      other.colorCalibration[2] == colorCalibration[2] &&
      other.cutout == cutout &&
      other.fullScreenApps.join(',') == fullScreenApps.join(',') &&
      other.extraDimPersist == extraDimPersist &&
      other.fontSize == fontSize &&
      other.boldText == boldText &&
      other.tapToWake == tapToWake &&
      other.preventAccidentalWake == preventAccidentalWake &&
      other.faceDownDetection == faceDownDetection &&
      other.wakeOnPlug == wakeOnPlug &&
      other.screenSaver == screenSaver &&
      other.screenSaverKind == screenSaverKind;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    nightLight,
    nightLightSchedule,
    nightLightIntensity,
    darkSchedule,
    adaptiveBrightness,
    adaptiveOneShot,
    minimumRefreshRate,
    extremeRefreshRate,
    extraDim,
    extraDimStrength,
    readingMode,
    ...colorCalibration,
    cutout,
    ...fullScreenApps,
    extraDimPersist,
    fontSize,
    boldText,
    tapToWake,
    preventAccidentalWake,
    faceDownDetection,
    wakeOnPlug,
    screenSaver,
    screenSaverKind,
  ]);
}
