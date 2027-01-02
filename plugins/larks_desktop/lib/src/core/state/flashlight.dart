import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The rear flash as a torch: the `*:flash-*` LEDs (group video may write
/// them, see the image's 70-nx809j-leds.rules). The level follows the
/// slider's Flashlight strength in `~/.config/larks/slider.json`, as
/// nx809j-slider and Phone Settings map it.
final flashlightProvider =
    NotifierProvider<FlashlightController, FlashlightState>(
      FlashlightController.new,
    );

class FlashlightState {
  const FlashlightState({
    this.available = false,
    this.on = false,
    this.level = 1,
  });

  final bool available;
  final bool on;

  /// The strength level, 1 to [FlashlightController.maxLevel], kept while
  /// the torch is off (EvolutionX's FLASHLIGHT_BRIGHTNESS_SETTING).
  final int level;

  /// FlashlightController.getCurrentPercent: at least 1%.
  double get percent =>
      (level / FlashlightController.maxLevel).clamp(0.01, 1.0);

  @override
  bool operator ==(Object other) =>
      other is FlashlightState &&
      other.available == available &&
      other.on == on &&
      other.level == level;

  @override
  int get hashCode => Object.hash(available, on, level);
}

class FlashlightController extends Notifier<FlashlightState> {
  static final Directory _leds = Directory('/sys/class/leds');

  /// There while braun has the light on for a photo: that is not the torch.
  static final File _flashing = File('/run/braun/flash');

  /// The torch level at full strength, of each LED's 255 (nx809j-slider's
  /// TORCH_MAX); the strength is 0.4 unless set.
  static const int maxLevel = 150;
  static const double _defaultStrength = 0.4;

  @override
  FlashlightState build() {
    // The game mode slider (nx809j-slider) writes the LEDs itself and the
    // LED class sends no change event: read them twice a second, so the
    // tile and the Dynamic Bar follow it as Android's torch callback does.
    final timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => refresh(),
    );
    ref.onDispose(timer.cancel);
    return _read();
  }

  /// Reads the LEDs again (the slider may have changed them).
  void refresh() {
    if (_flashing.existsSync()) return;
    final next = _read();
    if (next != state) state = next;
  }

  /// Sets the strength (the flashlight dialog's slider): live while the
  /// torch is on, kept for the next time while it is off, as EvolutionX's
  /// setFlashlightStrengthLevel. Saved as the Slider page's `strength`, so
  /// the game mode slider and Phone Settings use it too.
  Future<void> setLevel(int level) async {
    level = level.clamp(1, maxLevel);
    _saveStrength((level - 1) / (maxLevel - 1));
    if (state.on) await _write(level);
    state = _read();
  }

  /// Turns the torch on (at the kept strength) or off.
  Future<void> setOn(bool on) async {
    if (on == state.on) return;
    await toggle();
  }

  Future<void> _write(int level) async {
    for (final file in _files()) {
      try {
        await file.writeAsString('$level');
      } on FileSystemException {
        // A LED the user may not write: the state read after shows it.
      }
    }
  }

  static File? _sliderFile() {
    final home = Platform.environment['HOME'];
    return home == null ? null : File('$home/.config/larks/slider.json');
  }

  /// Writes `strength` into slider.json, keeping its other keys.
  static void _saveStrength(double strength) {
    final file = _sliderFile();
    if (file == null) return;
    Map<String, Object?> settings = <String, Object?>{};
    try {
      final data = jsonDecode(file.readAsStringSync());
      if (data is Map) settings = Map<String, Object?>.from(data);
    } on Object {
      // No settings yet: only the strength.
    }
    settings['strength'] = double.parse(strength.toStringAsFixed(4));
    try {
      file.parent.createSync(recursive: true);
      final temp = File('${file.path}.tmp')
        ..writeAsStringSync(jsonEncode(settings), flush: true);
      temp.renameSync(file.path);
    } on FileSystemException {
      // Not saved: the torch still takes the level now.
    }
  }

  Future<void> toggle() async {
    await _write(state.on ? 0 : _level());
    state = _read();
  }

  List<File>? _cachedFiles;
  DateTime? _sliderMtime;
  int _cachedLevel = (1 + _defaultStrength * (maxLevel - 1)).round();

  List<File> _files() {
    final cached = _cachedFiles;
    if (cached != null) return cached;
    try {
      final found = <File>[
        for (final entry in _leds.listSync())
          if (entry.path.split('/').last.contains(':flash-'))
            File('${entry.path}/brightness'),
      ];
      // None yet: the LED driver may load after Larks, so look again.
      if (found.isNotEmpty) _cachedFiles = found;
      return found;
    } on FileSystemException {
      return const <File>[];
    }
  }

  FlashlightState _read() {
    final files = _files();
    if (files.isEmpty) return const FlashlightState();
    var on = false;
    for (final file in files) {
      try {
        if ((int.tryParse(file.readAsStringSync().trim()) ?? 0) > 0) on = true;
      } on FileSystemException {
        // Unreadable: invalidate cache once and count as off.
        _cachedFiles = null;
      }
    }
    return FlashlightState(available: true, on: on, level: _level());
  }

  int _level() {
    final file = _sliderFile();
    if (file == null) return _cachedLevel;
    try {
      final stat = file.statSync();
      if (stat.type == FileSystemEntityType.notFound) {
        _sliderMtime = null;
        _cachedLevel = (1 + _defaultStrength * (maxLevel - 1)).round();
        return _cachedLevel;
      }
      if (_sliderMtime == stat.modified) return _cachedLevel;
      _sliderMtime = stat.modified;
      var strength = _defaultStrength;
      final settings = jsonDecode(file.readAsStringSync());
      final value = settings is Map ? settings['strength'] : null;
      if (value is num) strength = value.toDouble();
      _cachedLevel = (1 + strength.clamp(0.0, 1.0) * (maxLevel - 1)).round();
    } on Object {
      // No slider settings: keep the cached/default strength.
    }
    return _cachedLevel;
  }
}
