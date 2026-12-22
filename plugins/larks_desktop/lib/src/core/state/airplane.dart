import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Airplane mode, as Android's (ConnectivityService.setAirplaneMode with
/// BluetoothAirplaneModeListener and Wi-Fi's apm state): the modem's radio
/// goes off, and so do Wi-Fi and Bluetooth, except
/// - Bluetooth while a media device (headset, earbuds, speaker, hearing aid)
///   is connected;
/// - a radio the user turned back on during the last airplane mode (Android
///   14's apm_wifi_enabled / apm_bt_enabled), until they turn it off in one.
/// Turning it off brings back what it turned off. The switch is dmail's, so
/// Phone Settings flips the same one and the shell follows it. dmail keeps the modem's
/// switch across restarts; the rest is in
/// `$XDG_STATE_HOME/larks/airplane.json`.
class AirplaneModeState {
  const AirplaneModeState({
    this.on = false,
    this.available = false,
    this.changing = false,
  });

  final bool on;

  /// A modem service answers.
  final bool available;
  final bool changing;

  @override
  bool operator ==(Object other) =>
      other is AirplaneModeState &&
      other.on == on &&
      other.available == available &&
      other.changing == changing;

  @override
  int get hashCode => Object.hash(on, available, changing);
}

final airplaneModeProvider =
    NotifierProvider<AirplaneModeController, AirplaneModeState>(
      AirplaneModeController.new,
    );

class AirplaneModeController extends Notifier<AirplaneModeState> {
  bool _changing = false;

  /// The modem's switch as last read from a running dmail; null until then.
  bool? _known;

  /// The radios' work, one switch after the other.
  Future<void> _work = Future<void>.value();

  @override
  AirplaneModeState build() {
    final mobile = ref.watch(mobileNetworkProvider).value;
    final available = mobile != null && mobile.managerAvailable;
    final on = mobile?.airplane ?? false;
    if (available) {
      // Whoever flipped it (this shell, Phone Settings), the radios follow.
      // The first reading is how things already are, not a switch; but if
      // airplane mode ended while the shell was away, what it had turned off
      // comes back now.
      final before = _known;
      _known = on;
      if (before != null && before != on) {
        _work = _work.then((_) => _follow(on));
      } else if (before == null && !on) {
        _work = _work.then((_) => _follow(false, late: true));
      }
    }
    return AirplaneModeState(
      on: on,
      available: available,
      changing: _changing,
    );
  }

  Future<void> toggle() => setOn(!state.on);

  Future<void> setOn(bool on) async {
    if (_changing || !state.available || state.on == on) return;
    _setChanging(true);
    try {
      await ref.read(mobileNetworkServiceProvider).setAirplane(on);
    } on Object {
      // The modem refused (a call is on) or went away: the tile shows the
      // state dmail reports, and no other radio changes.
    } finally {
      _setChanging(false);
    }
  }

  /// Turns Wi-Fi and Bluetooth off or on after the modem's switch.
  Future<void> _follow(bool on, {bool late = false}) async {
    try {
      final network = ref.read(networkConnectivityProvider.notifier);
      final bluetooth = ref.read(bluetoothProvider.notifier);
      final memory = await _load();
      if (late) {
        if (memory['restore'] == null) return;
        // The radios' services have not answered yet this early.
        await Future<void>.delayed(const Duration(seconds: 10));
        if (_known ?? false) return;
      }
      final keep = _flags(memory['keep']);
      final wifiOn = ref
          .read(networkConnectivityProvider)
          .snapshot
          .wirelessEnabled;
      final bt = ref.read(bluetoothProvider);
      if (on) {
        // Already done: dmail only went away and came back.
        if (memory['restore'] != null) return;
        final media = bt.devices.any(
          (d) => d.connected && d.icon.startsWith('audio-'),
        );
        final turnOff = <String, bool>{
          'wifi': wifiOn && !(keep['wifi'] ?? false),
          'bluetooth': bt.powered && !media && !(keep['bluetooth'] ?? false),
        };
        await _save({
          'keep': keep,
          'restore': turnOff,
          'left': {
            'wifi': wifiOn && !turnOff['wifi']!,
            'bluetooth': bt.powered && !turnOff['bluetooth']!,
          },
        });
        if (turnOff['wifi']!) await network.setWirelessEnabled(false);
        if (turnOff['bluetooth']!) await bluetooth.setPowered(false);
      } else {
        if (memory['restore'] == null) return;
        final restore = _flags(memory['restore']);
        final left = _flags(memory['left']);
        // A radio switched during airplane mode is remembered for the next.
        final now = <String, bool>{'wifi': wifiOn, 'bluetooth': bt.powered};
        for (final radio in now.keys) {
          // Late, the radios may not have been read yet.
          if (late) break;
          if (left.containsKey(radio) && now[radio] != left[radio]) {
            keep[radio] = now[radio]!;
          }
        }
        if ((restore['wifi'] ?? false) && !wifiOn) {
          await network.setWirelessEnabled(true);
        }
        if ((restore['bluetooth'] ?? false) && !bt.powered) {
          await bluetooth.setPowered(true);
        }
        await _save({'keep': keep});
      }
    } on Object {
      // A radio's service went away: its own tile shows how it is.
    }
  }

  void _setChanging(bool changing) {
    _changing = changing;
    state = AirplaneModeState(
      on: state.on,
      available: state.available,
      changing: changing,
    );
  }

  static File _file() {
    final env = Platform.environment;
    final base = env['XDG_STATE_HOME'] ?? '${env['HOME']}/.local/state';
    return File('$base/larks/airplane.json');
  }

  static Map<String, bool> _flags(Object? value) => {
    if (value is Map)
      for (final MapEntry(:key, :value) in value.entries)
        if (key is String && value is bool) key: value,
  };

  static Future<Map<String, Object?>> _load() async {
    try {
      final decoded = jsonDecode(await _file().readAsString());
      return decoded is Map<String, Object?> ? decoded : const {};
    } on Object {
      return const {};
    }
  }

  static Future<void> _save(Map<String, Object?> memory) async {
    try {
      final file = _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(memory), flush: true);
    } on FileSystemException {
      // Not remembered: airplane mode off leaves Wi-Fi and Bluetooth off.
    }
  }
}
