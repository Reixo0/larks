import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/state.dart' show larksBridgeProvider;

import '../input_deck/touchpad_bar_layout.dart';
import 'game_performance.dart';
import 'game_session.dart';
import 'game_stats_math.dart';

export 'game_stats_math.dart' show GameStats;

/// The phone, once a second, and the frames of the game in front, twice, while
/// anyone looks.
final gameStatsProvider =
    NotifierProvider.autoDispose<GameStatsWatch, GameStats>(GameStatsWatch.new);

typedef _Brake = ({File state, List<int> clocks, File most});

class GameStatsWatch extends Notifier<GameStats> {
  final _zones = <HeatZone, List<File>>{};
  File? _gpuClock;
  Directory? _battery;

  /// What heat does to the clocks: how far down, the clocks there are, and
  /// the limit that holds.
  final _cpuBrakes = <_Brake>[];
  final _gpuBrakes = <_Brake>[];
  final _gpu = GpuLoadWatch();

  File? _cpuClock;
  File? _fan;

  int? _window;

  /// The last counts and when they were read: the rate is over a second, or
  /// half a frame more or less would show.
  final _counts = <({int frames, Duration at})>[];
  final _clock = Stopwatch()..start();
  final _times = FrameTimes();
  final _rates = FrameRates();
  bool _whole = false;
  ({int idle, int all})? _cpu;
  bool _busy = false;

  @override
  GameStats build() {
    _find();
    final timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => unawaited(_look()),
    );
    ref.onDispose(timer.cancel);
    ref.onDispose(_gpu.close);
    unawaited(_look());
    return const GameStats();
  }

  void _find() {
    _zones.clear();
    for (final zone in _list('/sys/class/thermal')) {
      final measures = heatZone(_now(File('$zone/type')) ?? '');
      if (measures != null) {
        (_zones[measures] ??= []).add(File('$zone/temp'));
      }
    }
    _cpuBrakes.clear();
    _gpuBrakes.clear();
    for (final brake in _list('/sys/class/thermal')) {
      final type = _now(File('$brake/type')) ?? '';
      final state = File('$brake/cur_state');
      if (type.startsWith('cpufreq-')) {
        final cores =
            '/sys/devices/system/cpu/${type.substring('cpufreq-'.length)}'
            '/cpufreq';
        _cpuBrakes.add((
          state: state,
          clocks: [
            ..._clocks('$cores/scaling_available_frequencies'),
            ..._clocks('$cores/scaling_boost_frequencies'),
          ],
          most: File('$cores/scaling_max_freq'),
        ));
      } else if (type.startsWith('devfreq-') && type.endsWith('.gpu')) {
        final gpu = '/sys/class/devfreq/${type.substring('devfreq-'.length)}';
        _gpuBrakes.add((
          state: state,
          clocks: _clocks('$gpu/available_frequencies'),
          most: File('$gpu/max_freq'),
        ));
      }
    }
    for (final device in _list('/sys/class/devfreq')) {
      if (device.endsWith('.gpu')) _gpuClock = File('$device/cur_freq');
    }
    var fastest = 0;
    for (final cores in _list('/sys/devices/system/cpu/cpufreq')) {
      final top = int.tryParse(_now(File('$cores/cpuinfo_max_freq')) ?? '');
      if (top == null || top <= fastest) continue;
      fastest = top;
      _cpuClock = File('$cores/scaling_cur_freq');
    }
    for (final part in _list('/sys/class/hwmon')) {
      final speed = File('$part/fan1_input');
      if (speed.existsSync()) _fan = speed;
    }
    for (final supply in _list('/sys/class/power_supply')) {
      if (_now(File('$supply/type')) == 'Battery' &&
          File('$supply/voltage_now').existsSync()) {
        _battery = Directory(supply);
      }
    }
  }

  static List<int> _clocks(String file) => [
    for (final clock in (_now(File(file)) ?? '').split(RegExp(r'\s+')))
      ?int.tryParse(clock),
  ];

  static Future<bool> _slowed(List<_Brake> brakes) async {
    for (final brake in brakes) {
      final state = await _number(brake.state);
      if (state == null || state == 0) continue;
      if (slowedByHeat(state, brake.clocks, await _number(brake.most))) {
        return true;
      }
    }
    return false;
  }

  static List<String> _list(String folder) {
    try {
      return [for (final entry in Directory(folder).listSync()) entry.path];
    } on FileSystemException {
      return const [];
    }
  }

  static String? _now(File file) {
    try {
      return file.readAsStringSync().trim();
    } on FileSystemException {
      return null;
    }
  }

  static Future<String?> _read(File? file) async {
    try {
      return (await file?.readAsString())?.trim();
    } on FileSystemException {
      return null;
    }
  }

  static Future<int?> _number(File? file) async =>
      int.tryParse(await _read(file) ?? '');

  /// The hottest of them.
  Future<int?> _heat(HeatZone zone) async {
    final all = await Future.wait([
      for (final file in _zones[zone] ?? const <File>[]) _number(file),
    ]);
    int? hottest;
    for (final heat in all) {
      if (heat != null && heat > (hottest ?? 0)) hottest = heat;
    }
    return hottest == null ? null : (hottest / 1000).round();
  }

  Future<double?> _watts() async {
    final battery = _battery;
    if (battery == null) return null;
    if (await _read(File('${battery.path}/status')) != 'Discharging') {
      return null;
    }
    final (volts, amps) = await (
      _number(File('${battery.path}/voltage_now')),
      _number(File('${battery.path}/current_now')),
    ).wait;
    return volts == null || amps == null ? null : (volts * amps).abs() / 1e12;
  }

  Future<int?> _fps() async {
    final window = ref.read(gameInFrontProvider)?.windowObjectId;
    if (window == null) return null;
    final now = await ref.read(larksBridgeProvider).windowFrames(window);
    final at = _clock.elapsed;
    if (window != _window || now == null) {
      _window = window;
      _counts.clear();
      _times.clear();
      _rates.clear();
    }
    if (now == null) return null;
    final first = _counts.firstOrNull;
    if (_counts.length == 2) _counts.removeAt(0);
    _counts.add((frames: now.frames, at: at));
    _times.add(now.gaps);
    if (first == null) return null;
    final fps = framesPerSecond(first.frames, now.frames, at - first.at);
    // The first is over half a second only: too rough for a lowest.
    if (fps != null && at - first.at > const Duration(milliseconds: 900)) {
      _rates.add(fps);
    }
    return fps;
  }

  Future<void> _look() async {
    // Slower than a second: this one is left out.
    if (_busy) return;
    _busy = true;
    try {
      final shown = {
        ...ref.read(gameStatsLookProvider).items,
        ...ref.read(touchpadStatsProvider),
      };
      _whole = !_whole;
      if (!_whole) {
        if (ref.read(gameInFrontProvider) == null &&
            state.fps == null &&
            state.frameTimes.isEmpty) {
          return;
        }
        final fps = await _fps();
        if (ref.mounted) state = _with(state, fps);
        return;
      }
      final wantGpuLoad = shown.contains(GameStat.gpuLoad);
      if (!wantGpuLoad) _gpu.drop();
      final battery = _battery?.path;
      final (cpuSlowed, gpuSlowed, gpuLoad, percent, tenths) = await (
        _slowed(_cpuBrakes),
        _slowed(_gpuBrakes),
        wantGpuLoad ? _gpu.look() : Future<double?>.value(),
        _number(battery == null ? null : File('$battery/capacity')),
        _number(battery == null ? null : File('$battery/temp')),
      ).wait;
      if (!ref.mounted) return;
      final (cores, memory, fan) = await (
        _number(shown.contains(GameStat.cpuClock) ? _cpuClock : null),
        _read(shown.contains(GameStat.memory) ? File('/proc/meminfo') : null),
        _number(shown.contains(GameStat.fan) ? _fan : null),
      ).wait;
      if (!ref.mounted) return;
      final (fps, stat, cpu, gpu, skin, clock, watts) = await (
        _fps(),
        _read(File('/proc/stat')),
        _heat(HeatZone.cpu),
        _heat(HeatZone.gpu),
        _heat(HeatZone.skin),
        _number(_gpuClock),
        _watts(),
      ).wait;
      if (!ref.mounted) return;
      final times = stat == null ? null : cpuTimes(stat);
      final load = cpuLoad(_cpu, times);
      _cpu = times;
      state = _with(
        GameStats(
          cpuLoad: load,
          cpuCelsius: cpu,
          gpuMhz: clock == null ? null : clock ~/ 1000000,
          gpuCelsius: gpu,
          skinCelsius: skin,
          watts: watts,
          cpuMhz: cores == null ? null : cores ~/ 1000,
          usedGigabytes: memory == null ? null : usedGigabytes(memory),
          fanRpm: fan == 0 ? null : fan,
          gpuLoad: gpuLoad,
          batteryPercent: percent,
          batteryCelsius: tenths == null ? null : (tenths / 10).round(),
          cpuSlowed: cpuSlowed,
          gpuSlowed: gpuSlowed,
        ),
        fps,
      );
    } finally {
      _busy = false;
    }
  }

  GameStats _with(GameStats phone, int? fps) => GameStats(
    fps: fps,
    lowFps: _times.low,
    range: _rates.range,
    frameTimes: _times.latest(120),
    cpuLoad: phone.cpuLoad,
    cpuCelsius: phone.cpuCelsius,
    gpuMhz: phone.gpuMhz,
    gpuCelsius: phone.gpuCelsius,
    skinCelsius: phone.skinCelsius,
    watts: phone.watts,
    cpuMhz: phone.cpuMhz,
    usedGigabytes: phone.usedGigabytes,
    fanRpm: phone.fanRpm,
    gpuLoad: phone.gpuLoad,
    batteryPercent: phone.batteryPercent,
    batteryCelsius: phone.batteryCelsius,
    cpuSlowed: phone.cpuSlowed,
    gpuSlowed: phone.gpuSlowed,
  );
}
