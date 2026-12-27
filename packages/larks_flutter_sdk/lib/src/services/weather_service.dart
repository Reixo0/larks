import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/weather.dart';
import '../settings/weather_settings.dart';
import '../settings/settings_controller.dart';

/// The weather now, from Open-Meteo; null while it is off or not known yet.
/// It is asked for every few hours, as OmniJaws does in EvolutionX, and
/// only while the weather is on in Settings.
final weatherProvider = NotifierProvider<WeatherService, WeatherNow?>(
  WeatherService.new,
);

class WeatherService extends Notifier<WeatherNow?> {
  /// OmniJaws' RETRY_DELAY grows here instead of ending after five tries: a
  /// phone without a network finds one again.
  static const Duration _firstRetry = Duration(minutes: 1);
  static const Duration _lastRetry = Duration(minutes: 30);

  /// How old the shown weather may get before it is worse than none.
  static const Duration _stale = Duration(hours: 24);

  Timer? _timer;
  Duration _retry = _firstRetry;

  /// Goes up with every change of settings, so late answers are dropped.
  int _turn = 0;

  @override
  WeatherNow? build() {
    final settings = ref.watch(
      shellSettingsProvider.select((settings) => settings.weather),
    );
    final turn = ++_turn;
    _retry = _firstRetry;
    ref.onDispose(() {
      _turn++;
      _timer?.cancel();
    });
    if (settings.enabled) {
      _timer = Timer(Duration.zero, () => unawaited(_update(settings, turn)));
    }
    return null;
  }

  Future<void> _update(ShellWeatherSettings settings, int turn) async {
    WeatherNow? found;
    try {
      found = await _ask(settings);
    } on Object {
      // No network, no position, or no answer: tried again below.
    }
    if (turn != _turn) return;
    if (found != null) {
      state = found;
      _retry = _firstRetry;
      _next(Duration(hours: settings.intervalHours), settings, turn);
      return;
    }
    final old = state;
    if (old != null && DateTime.now().difference(old.taken) > _stale) {
      state = null;
    }
    _next(_retry, settings, turn);
    _retry = _retry * 2 > _lastRetry ? _lastRetry : _retry * 2;
  }

  void _next(Duration wait, ShellWeatherSettings settings, int turn) {
    _timer?.cancel();
    _timer = Timer(wait, () => unawaited(_update(settings, turn)));
  }

  Future<WeatherNow?> _ask(ShellWeatherSettings settings) async {
    final place = settings.customPlace ? settings.place : null;
    if (settings.customPlace && place == null) return null;
    final (latitude, longitude) = place == null
        ? await _position()
        : (place.latitude, place.longitude);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'Larks-Weather/1.0';
    try {
      return await () async {
        final request = await client.getUrl(
          openMeteoUri(latitude, longitude, metric: settings.metric),
        );
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) return null;
        return WeatherNow.fromOpenMeteo(
          jsonDecode(await response.transform(utf8.decoder).join()),
          metric: settings.metric,
          place: place?.name ?? '',
          taken: DateTime.now(),
        );
      }().timeout(const Duration(seconds: 20));
    } finally {
      client.close(force: true);
    }
  }

  static const String _geoclue = 'org.freedesktop.GeoClue2';

  /// Roughly where the phone is, once, from geoclue: a city's
  /// accuracy (4) is asked for. It refuses while Location is off.
  Future<(double, double)> _position() async {
    final bus = DBusClient.system();
    try {
      final manager = DBusRemoteObject(
        bus,
        name: _geoclue,
        path: DBusObjectPath('/org/freedesktop/GeoClue2/Manager'),
      );
      final made = await manager.callMethod(
        '$_geoclue.Manager',
        'CreateClient',
        const <DBusValue>[],
        replySignature: DBusSignature('o'),
      );
      final client = DBusRemoteObject(
        bus,
        name: _geoclue,
        path: made.values.first.asObjectPath(),
      );
      const interface = '$_geoclue.Client';
      await client.setProperty(
        interface,
        'DesktopId',
        const DBusString('org.larks.Weather'),
      );
      await client.setProperty(
        interface,
        'RequestedAccuracyLevel',
        const DBusUint32(4),
      );
      final moved = DBusRemoteObjectSignalStream(
        object: client,
        interface: interface,
        name: 'LocationUpdated',
      ).first;
      // A refusal below leaves nobody waiting for it.
      unawaited(moved.then((_) {}, onError: (Object _) {}));
      await client.callMethod(interface, 'Start', const <DBusValue>[]);
      final signal = await moved.timeout(const Duration(seconds: 45));
      final location = DBusRemoteObject(
        bus,
        name: _geoclue,
        path: signal.values[1].asObjectPath(),
      );
      final all = await location.getAllProperties('$_geoclue.Location');
      return (all['Latitude']!.asDouble(), all['Longitude']!.asDouble());
    } finally {
      // geoclue drops the client with its connection.
      await bus.close();
    }
  }
}
