import 'package:flutter/material.dart';

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart' show WeatherNow, WeatherSky;

/// The sky in words.
String weatherWords(AppLocalizations l10n, WeatherSky sky) => switch (sky) {
  WeatherSky.clear => l10n.weatherClear,
  WeatherSky.mostlyClear => l10n.weatherMostlyClear,
  WeatherSky.partlyCloudy => l10n.weatherPartlyCloudy,
  WeatherSky.cloudy => l10n.weatherCloudy,
  WeatherSky.fog => l10n.weatherFog,
  WeatherSky.drizzle => l10n.weatherDrizzle,
  WeatherSky.rain => l10n.weatherRain,
  WeatherSky.heavyRain => l10n.weatherHeavyRain,
  WeatherSky.sleet => l10n.weatherSleet,
  WeatherSky.snow => l10n.weatherSnow,
  WeatherSky.storm => l10n.weatherStorm,
  WeatherSky.unknown => '',
};

/// The sky's picture and its color.
(IconData, Color) weatherIcon(WeatherNow weather) => switch (weather.sky) {
  WeatherSky.clear || WeatherSky.mostlyClear =>
    weather.day
        ? (Icons.wb_sunny_rounded, const Color(0xffffc93c))
        : (Icons.nightlight_round, const Color(0xffd6e0ff)),
  WeatherSky.partlyCloudy => (Icons.wb_cloudy_rounded, const Color(0xffe3ecf7)),
  WeatherSky.cloudy ||
  WeatherSky.unknown => (Icons.cloud_rounded, const Color(0xffd3dbe6)),
  WeatherSky.fog => (Icons.foggy, const Color(0xffd3dbe6)),
  WeatherSky.drizzle ||
  WeatherSky.rain => (Icons.water_drop_rounded, const Color(0xff8ec5ff)),
  WeatherSky.heavyRain => (Icons.water_rounded, const Color(0xff6db3ff)),
  WeatherSky.sleet => (Icons.grain_rounded, const Color(0xffbfe0ff)),
  WeatherSky.snow => (Icons.ac_unit_rounded, const Color(0xffe6f4ff)),
  WeatherSky.storm => (Icons.thunderstorm_rounded, const Color(0xffffd76a)),
};
