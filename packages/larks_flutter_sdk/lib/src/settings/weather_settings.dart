import 'package:meta/meta.dart';

/// A place picked for the weather by its name.
@immutable
class WeatherPlace {
  const WeatherPlace({
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final double latitude;
  final double longitude;

  static WeatherPlace? fromJson(Object? value) {
    if (value is! Map) return null;
    final (name, latitude, longitude) = (
      value['name'],
      value['latitude'],
      value['longitude'],
    );
    if (name is! String || latitude is! num || longitude is! num) return null;
    if (latitude.abs() > 90 || longitude.abs() > 180) return null;
    return WeatherPlace(
      name: name,
      latitude: latitude.toDouble(),
      longitude: longitude.toDouble(),
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
  };

  @override
  bool operator ==(Object other) =>
      other is WeatherPlace &&
      other.name == name &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(name, latitude, longitude);
}

/// Larks's `weather` settings, OmniJaws' in EvolutionX. Off until asked for:
/// the service is told roughly where the phone is.
@immutable
class ShellWeatherSettings {
  const ShellWeatherSettings({
    this.enabled = false,
    this.metric = true,
    this.intervalHours = 2,
    this.customPlace = false,
    this.place,
  });

  final bool enabled;
  final bool metric;

  /// 1, 2, 4, 6 or 12.
  final int intervalHours;

  /// The weather of [place] instead of where the phone is.
  final bool customPlace;
  final WeatherPlace? place;

  factory ShellWeatherSettings.fromJson(Object? value) {
    final json = value is Map ? value : const <Object?, Object?>{};
    final hours = json['intervalHours'];
    return ShellWeatherSettings(
      enabled: json['enabled'] == true,
      metric: json['units'] != 'imperial',
      intervalHours: hours is num ? hours.round().clamp(1, 24) : 2,
      customPlace: json['customPlace'] == true,
      place: WeatherPlace.fromJson(json['place']),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    'units': metric ? 'metric' : 'imperial',
    'intervalHours': intervalHours,
    'customPlace': customPlace,
    'place': place?.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is ShellWeatherSettings &&
      other.enabled == enabled &&
      other.metric == metric &&
      other.intervalHours == intervalHours &&
      other.customPlace == customPlace &&
      other.place == place;

  @override
  int get hashCode =>
      Object.hash(enabled, metric, intervalHours, customPlace, place);
}
