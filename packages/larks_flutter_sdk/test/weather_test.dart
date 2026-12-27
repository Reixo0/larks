import 'package:larks_flutter_sdk/src/models/weather.dart';
import 'package:larks_flutter_sdk/src/settings/weather_settings.dart';
import 'package:test/test.dart';

WeatherNow? read(Map<String, Object?> current, {bool metric = true}) =>
    WeatherNow.fromOpenMeteo(
      <String, Object?>{'current': current},
      metric: metric,
      place: 'Springfield',
      taken: DateTime(2026),
    );

void main() {
  const full = <String, Object?>{
    'temperature_2m': 20.6,
    'relative_humidity_2m': 55,
    'weather_code': 3,
    'wind_speed_10m': 14.4,
    'wind_direction_10m': 50,
    'is_day': 1,
  };

  test('the line has the parts asked for, in EvolutionX\'s order', () {
    final now = read(full)!;
    expect(now.line(condition: 'Clouds'), '21°C • Clouds');
    expect(
      now.line(
        condition: 'Clouds',
        showPlace: true,
        showWind: true,
        showHumidity: true,
      ),
      '21°C • Springfield • Clouds • 14 km/h ↙ • 55%',
    );
    expect(now.line(condition: 'Clouds', showCondition: false), '21°C');
  });

  test('what the service leaves out is left out', () {
    final now = read(<String, Object?>{'temperature_2m': -0.3}, metric: false)!;
    expect(now.sky, WeatherSky.unknown);
    expect(now.line(condition: '', showWind: true, showHumidity: true), '0°F');
  });

  test('an answer without a temperature is none', () {
    expect(read(<String, Object?>{'weather_code': 3}), isNull);
    expect(
      WeatherNow.fromOpenMeteo(
        <String, Object?>{'error': true},
        metric: true,
        place: '',
        taken: DateTime(2026),
      ),
      isNull,
    );
  });

  test('the service learns the position to a hundredth only', () {
    final uri = openMeteoUri(12.345678, -98.765432, metric: true);
    expect(uri.queryParameters['latitude'], '12.35');
    expect(uri.queryParameters['longitude'], '-98.77');
  });

  test('settings survive a round trip and start off', () {
    expect(const ShellWeatherSettings().enabled, isFalse);
    const kept = ShellWeatherSettings(
      enabled: true,
      metric: false,
      intervalHours: 6,
      customPlace: true,
      place: WeatherPlace(name: 'X', latitude: 1, longitude: 2),
    );
    expect(ShellWeatherSettings.fromJson(kept.toJson()), kept);
    expect(
      ShellWeatherSettings.fromJson(<String, Object?>{
        'place': <String, Object?>{'name': 'X', 'latitude': 91, 'longitude': 0},
      }).place,
      isNull,
    );
  });
}
