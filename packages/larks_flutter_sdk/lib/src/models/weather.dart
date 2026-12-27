import 'package:meta/meta.dart';

/// What the sky does, by the pictures there are for it.
enum WeatherSky {
  clear,
  mostlyClear,
  partlyCloudy,
  cloudy,
  fog,
  drizzle,
  rain,
  heavyRain,
  sleet,
  snow,
  storm,
  unknown;

  /// OmniJaws' OpenMeteoProvider.mapWmoToCode.
  static WeatherSky ofWmo(int code) => switch (code) {
    0 => clear,
    1 => mostlyClear,
    2 => partlyCloudy,
    3 => cloudy,
    45 || 48 => fog,
    51 || 53 || 55 => drizzle,
    56 || 57 || 66 || 67 => sleet,
    61 || 63 || 80 || 81 => rain,
    65 || 82 => heavyRain,
    71 || 73 || 75 || 77 || 85 || 86 => snow,
    95 || 96 || 99 => storm,
    _ => unknown,
  };
}

/// The weather now.
@immutable
class WeatherNow {
  const WeatherNow({
    required this.temperature,
    required this.metric,
    required this.sky,
    required this.day,
    required this.humidity,
    required this.wind,
    required this.windFrom,
    required this.place,
    required this.taken,
  });

  /// In °C and km/h, or °F and mph.
  final double temperature;
  final bool metric;
  final WeatherSky sky;
  final bool day;

  /// Percent; null when the service did not say.
  final int? humidity;
  final double? wind;

  /// Degrees clockwise from north the wind comes from.
  final int? windFrom;

  /// The place's name; empty where only the position is known.
  final String place;
  final DateTime taken;

  /// Reads Open-Meteo's answer; null when it is not one.
  static WeatherNow? fromOpenMeteo(
    Object? json, {
    required bool metric,
    required String place,
    required DateTime taken,
  }) {
    final current = json is Map ? json['current'] : null;
    if (current is! Map) return null;
    final temperature = current['temperature_2m'];
    if (temperature is! num || !temperature.isFinite) return null;
    num? number(String key) {
      final value = current[key];
      return value is num && value.isFinite ? value : null;
    }

    return WeatherNow(
      temperature: temperature.toDouble(),
      metric: metric,
      sky: WeatherSky.ofWmo(number('weather_code')?.toInt() ?? -1),
      day: number('is_day') != 0,
      humidity: number('relative_humidity_2m')?.round(),
      wind: number('wind_speed_10m')?.toDouble(),
      windFrom: number('wind_direction_10m')?.round(),
      place: place,
      taken: taken,
    );
  }

  /// "21°C"; never "-0".
  String get degrees {
    final rounded = temperature.round();
    return '${rounded == 0 ? 0 : rounded}°${metric ? 'C' : 'F'}';
  }

  /// OmniJaws' pinwheel: the arrow the wind blows along.
  static const List<String> _arrows = <String>[
    '↓', '↙', '←', '↖', '↑', '↗', '→', '↘', //
  ];

  /// "14 km/h ↙"; empty when unknown.
  String get windText {
    final speed = wind;
    if (speed == null) return '';
    final from = windFrom;
    final arrow = from == null
        ? ''
        : ' ${_arrows[((from % 360) / 45).round() % 8]}';
    return '${speed.round()} ${metric ? 'km/h' : 'mph'}$arrow';
  }

  /// EvolutionX's line (WeatherViewController.buildWeatherText), with
  /// [condition] the sky in words.
  String line({
    required String condition,
    bool showPlace = false,
    bool showCondition = true,
    bool showWind = false,
    bool showHumidity = false,
  }) => <String>[
    degrees,
    if (showPlace) place,
    if (showCondition) condition,
    if (showWind) windText,
    if (showHumidity && humidity != null) '$humidity%',
  ].where((part) => part.isNotEmpty).join(' • ');

  @override
  bool operator ==(Object other) =>
      other is WeatherNow &&
      other.temperature == temperature &&
      other.metric == metric &&
      other.sky == sky &&
      other.day == day &&
      other.humidity == humidity &&
      other.wind == wind &&
      other.windFrom == windFrom &&
      other.place == place &&
      other.taken == taken;

  @override
  int get hashCode => Object.hash(
    temperature,
    metric,
    sky,
    day,
    humidity,
    wind,
    windFrom,
    place,
    taken,
  );
}

/// Open-Meteo's address for the weather at a position, to a hundredth of a
/// degree: about a kilometre, and no closer than the weather needs.
Uri openMeteoUri(double latitude, double longitude, {required bool metric}) =>
    Uri.https('api.open-meteo.com', '/v1/forecast', <String, String>{
      'latitude': latitude.toStringAsFixed(2),
      'longitude': longitude.toStringAsFixed(2),
      'current':
          'temperature_2m,relative_humidity_2m,weather_code,'
          'wind_speed_10m,wind_direction_10m,is_day',
      'temperature_unit': metric ? 'celsius' : 'fahrenheit',
      'wind_speed_unit': metric ? 'kmh' : 'mph',
    });
