import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'game_performance.dart' show gamePerformanceProvider;

/// The fan and the liquid cooling pump as Quick Settings tiles: each is
/// Auto (its thermal zone runs it) or Off (`pwm1_enable` 1 or 0; group
/// video may write it, see the image's 70-nx809j-cooling.rules).
///
/// Game Mode wins: while the profile of the game in front has the fan and
/// pump, the tiles show that and do nothing.
///
/// The user's choice is kept in `$XDG_STATE_HOME/larks/cooling.json` and
/// set again whenever a part's switch appears (at start, after a reboot or
/// a driver reload, which start it on Auto), as RedMagic keeps its fan
/// setting. A part never switched is left to the kernel.
enum CoolingPart {
  fan('pwmfan'),
  pump('awp1921');

  const CoolingPart(this.hwmonName);

  final String hwmonName;
}

final coolingProvider = NotifierProvider<CoolingController, CoolingState>(
  CoolingController.new,
);

class CoolingState {
  const CoolingState({this.fan, this.pump, this.gameMode = false});

  /// Auto (true), Off (false), or null when the part is missing.
  final bool? fan;
  final bool? pump;

  /// Game Mode holds the fan and pump.
  final bool gameMode;

  bool? auto(CoolingPart part) => switch (part) {
    CoolingPart.fan => fan,
    CoolingPart.pump => pump,
  };

  @override
  bool operator ==(Object other) =>
      other is CoolingState &&
      other.fan == fan &&
      other.pump == pump &&
      other.gameMode == gameMode;

  @override
  int get hashCode => Object.hash(fan, pump, gameMode);
}

class CoolingController extends Notifier<CoolingState> {
  final Map<CoolingPart, File?> _switches = <CoolingPart, File?>{};

  /// The user's choice per part (true Auto), from the state file.
  final Map<CoolingPart, bool> _saved = <CoolingPart, bool>{};

  /// The switch each part's choice was last set on.
  final Map<CoolingPart, String> _restored = <CoolingPart, String>{};

  @override
  CoolingState build() {
    _load();
    _restore();
    // Game Mode (and a root shell) may change them; sysfs sends no event.
    // gamePerformanceProvider triggers an immediate refresh on profile changes.
    final timer = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
    ref.onDispose(timer.cancel);
    Timer? soon;
    ref.onDispose(() => soon?.cancel());
    ref.listen(gamePerformanceProvider, (_, _) {
      refresh();
      // The switches themselves go back a moment later.
      soon?.cancel();
      soon = Timer(const Duration(milliseconds: 300), refresh);
    });
    return _read();
  }

  void refresh() {
    _restore();
    final next = _read();
    if (next != state) state = next;
  }

  Future<void> toggle(CoolingPart part) async {
    final current = _read();
    final auto = current.auto(part);
    if (current.gameMode || auto == null) return;
    final file = _switch(part);
    try {
      await file?.writeAsString(auto ? '0' : '1');
    } on FileSystemException {
      // Not writable: the state read below shows it unchanged.
    }
    state = _read();
    final now = state.auto(part);
    if (file != null && now != null && now != auto) {
      _saved[part] = now;
      _restored[part] = file.path;
      _save();
    }
  }

  /// Sets the saved choice on a part's switch the first time it is seen.
  /// Not while Game Mode holds the cooling: after it lets go.
  void _restore() {
    if (_saved.isEmpty || _gameModeHolds()) return;
    for (final MapEntry(key: part, value: auto) in _saved.entries) {
      final file = _switch(part);
      if (file == null || _restored[part] == file.path) continue;
      try {
        if ((file.readAsStringSync().trim() != '0') != auto) {
          file.writeAsStringSync(auto ? '1' : '0');
        }
        _restored[part] = file.path;
      } on FileSystemException {
        // Not writable yet (udev may not have run): tried at the next poll.
      }
    }
  }

  static File? _stateFile() {
    final env = Platform.environment;
    final home = env['HOME'];
    final base =
        env['XDG_STATE_HOME'] ?? (home == null ? null : '$home/.local/state');
    return base == null ? null : File('$base/larks/cooling.json');
  }

  void _load() {
    try {
      final data = jsonDecode(_stateFile()!.readAsStringSync());
      if (data is! Map) return;
      for (final part in CoolingPart.values) {
        final value = data[part.name];
        if (value is bool) _saved[part] = value;
      }
    } on Object {
      // Never switched: the kernel's Auto stays.
    }
  }

  void _save() {
    final file = _stateFile();
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      final temp = File('${file.path}.tmp')
        ..writeAsStringSync(
          jsonEncode(<String, bool>{
            for (final MapEntry(:key, :value) in _saved.entries)
              key.name: value,
          }),
          flush: true,
        );
      temp.renameSync(file.path);
    } on FileSystemException {
      // Not kept: the next boot starts on Auto.
    }
  }

  CoolingState _read() => CoolingState(
    fan: _auto(CoolingPart.fan),
    pump: _auto(CoolingPart.pump),
    gameMode: _gameModeHolds(),
  );

  bool? _auto(CoolingPart part) {
    final file = _switch(part);
    if (file == null) return null;
    try {
      return file.readAsStringSync().trim() != '0';
    } on FileSystemException {
      _switches.remove(part);
      return null;
    }
  }

  /// `/sys/class/hwmon/hwmonN/pwm1_enable` of [part]'s driver; the number
  /// changes between boots and module reloads.
  File? _switch(CoolingPart part) {
    final cached = _switches[part];
    if (cached != null && cached.existsSync()) return cached;
    File? found;
    try {
      for (final entry in Directory('/sys/class/hwmon').listSync()) {
        try {
          final name = File('${entry.path}/name').readAsStringSync().trim();
          if (name != part.hwmonName) continue;
          final file = File('${entry.path}/pwm1_enable');
          if (file.existsSync()) found = file;
          break;
        } on FileSystemException {
          continue;
        }
      }
    } on FileSystemException {
      found = null;
    }
    _switches[part] = found;
    return found;
  }

  bool _gameModeHolds() => ref.read(gamePerformanceProvider);
}
