import 'package:meta/meta.dart';

import 'day_schedule.dart';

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

  ShellDisplaySettings copyWith({bool? nightLight, bool? adaptiveBrightness}) =>
      ShellDisplaySettings(
        nightLight: nightLight ?? this.nightLight,
        nightLightSchedule: nightLightSchedule,
        nightLightIntensity: nightLightIntensity,
        darkSchedule: darkSchedule,
        adaptiveBrightness: adaptiveBrightness ?? this.adaptiveBrightness,
        adaptiveOneShot: adaptiveOneShot,
        minimumRefreshRate: minimumRefreshRate,
        extremeRefreshRate: extremeRefreshRate,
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
  };

  factory ShellDisplaySettings.fromJson(Object? value) {
    final json = value is Map ? value : const <Object?, Object?>{};
    final intensity = json['nightLightIntensity'];
    final adaptive = json['adaptiveBrightness'];
    final minimum = json['minimumRefreshRate'];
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
    );
  }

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
      other.extremeRefreshRate == extremeRefreshRate;

  @override
  int get hashCode => Object.hash(
    nightLight,
    nightLightSchedule,
    nightLightIntensity,
    darkSchedule,
    adaptiveBrightness,
    adaptiveOneShot,
    minimumRefreshRate,
    extremeRefreshRate,
  );
}
