import 'dart:convert';

/// What the stats over a game show; null where the device does not say.
class GameStats {
  const GameStats({
    this.fps,
    this.cpuLoad,
    this.cpuCelsius,
    this.gpuMhz,
    this.gpuCelsius,
    this.skinCelsius,
    this.watts,
    this.lowFps,
    this.range,
    this.frameTimes = const [],
    this.cpuMhz,
    this.usedGigabytes,
    this.fanRpm,
    this.gpuLoad,
    this.batteryPercent,
    this.batteryCelsius,
    this.cpuSlowed = false,
    this.gpuSlowed = false,
  });

  final int? fps;

  /// 0 to 1, of all cores together.
  final double? cpuLoad;
  final int? cpuCelsius;
  final int? gpuMhz;
  final int? gpuCelsius;

  /// The case, as the hand feels it.
  final int? skinCelsius;

  /// What the battery gives; none while it charges.
  final double? watts;

  /// The frame rate that all but the slowest hundredth of the frames keep.
  final int? lowFps;

  /// Of the last minute.
  final FpsRange? range;

  /// The milliseconds of the latest frames, the newest last.
  final List<double> frameTimes;

  /// The clock of the fastest cores.
  final int? cpuMhz;
  final double? usedGigabytes;

  /// None while it stands still.
  final int? fanRpm;

  /// 0 to 1, for all apps together.
  final double? gpuLoad;
  final int? batteryPercent;
  final int? batteryCelsius;

  /// Whether heat keeps their clocks down.
  final bool cpuSlowed;
  final bool gpuSlowed;
}

typedef GpuTime = ({int busy, int at});

/// What `nx809j-game-ctl` answers about the GPU, in nanoseconds.
GpuTime? gpuTime(String line) {
  try {
    final json = jsonDecode(line);
    if (json case {'busy_ns': final int busy, 'at_ns': final int at}) {
      return (busy: busy, at: at);
    }
  } on FormatException {
    // Not one that knows.
  }
  return null;
}

/// None when the service began anew.
double? gpuLoad(GpuTime? before, GpuTime? now) {
  if (before == null || now == null) return null;
  if (now.at <= before.at || now.busy < before.busy) return null;
  return ((now.busy - before.busy) / (now.at - before.at)).clamp(0.0, 1.0);
}

/// Whether heat is what keeps a clock down: the kernel counts its [state]
/// from the top of the [clocks]. Where [most], the limit that holds, is lower
/// still, someone asked for that.
bool slowedByHeat(int? state, List<int> clocks, int? most) {
  if (state == null || state <= 0) return false;
  if (most == null || state >= clocks.length) return true;
  final down = [...clocks]..sort((a, b) => b.compareTo(a));
  return most >= down[state];
}

typedef FpsRange = ({int min, int average, int max});

/// The frame rates of one game over the last minute, told twice a second.
class FrameRates {
  static const _kept = 120;

  final _all = <int>[];

  void add(int fps) {
    _all.add(fps);
    if (_all.length > _kept) _all.removeAt(0);
  }

  void clear() => _all.clear();

  FpsRange? get range {
    if (_all.isEmpty) return null;
    var (min, max, sum) = (_all.first, _all.first, 0);
    for (final fps in _all) {
      if (fps < min) min = fps;
      if (fps > max) max = fps;
      sum += fps;
    }
    return (min: min, average: (sum / _all.length).round(), max: max);
  }
}

/// The frame times of one game.
class FrameTimes {
  /// About half a minute at 60.
  static const _kept = 2000;

  /// Fewer say nothing about a hundredth of them.
  static const _enough = 200;

  final _all = <double>[];

  void add(List<double> gaps) {
    _all.addAll(gaps);
    if (_all.length > _kept) _all.removeRange(0, _all.length - _kept);
  }

  void clear() => _all.clear();

  List<double> latest(int count) =>
      _all.sublist(_all.length > count ? _all.length - count : 0);

  int? get low {
    if (_all.length < _enough) return null;
    final slowest = [..._all]..sort();
    final gap = slowest[slowest.length - 1 - slowest.length ~/ 100];
    return gap <= 0 ? null : (1000 / gap).round();
  }
}

/// What is in use of `/proc/meminfo`, in GiB.
double? usedGigabytes(String meminfo) {
  int? kilobytes(String name) => int.tryParse(
    RegExp(
          '^$name:\\s+(\\d+) kB',
          multiLine: true,
        ).firstMatch(meminfo)?.group(1) ??
        '',
  );
  final all = kilobytes('MemTotal');
  final free = kilobytes('MemAvailable');
  return all == null || free == null ? null : (all - free) / (1 << 20);
}

/// The idle and the whole time of `/proc/stat`'s first line.
({int idle, int all})? cpuTimes(String stat) {
  final line = stat.split('\n').first.trim().split(RegExp(r'\s+'));
  if (line.length < 6 || line.first != 'cpu') return null;
  final times = [for (final part in line.skip(1)) int.tryParse(part) ?? 0];
  // Guest time is in user time already.
  final all = times.take(8).fold(0, (sum, time) => sum + time);
  return (idle: times[3] + times[4], all: all);
}

double? cpuLoad(({int idle, int all})? before, ({int idle, int all})? now) {
  if (before == null || now == null || now.all <= before.all) return null;
  return (1 - (now.idle - before.idle) / (now.all - before.all)).clamp(
    0.0,
    1.0,
  );
}

/// Frames a second, from two counts [elapsed] apart. Null when the count
/// began anew.
int? framesPerSecond(int? before, int? now, Duration elapsed) {
  if (before == null || now == null || now < before) return null;
  if (elapsed < const Duration(milliseconds: 200)) return null;
  return ((now - before) * 1e6 / elapsed.inMicroseconds).round();
}

enum HeatZone { cpu, gpu, skin }

/// What a thermal zone of the kernel measures, by its name.
HeatZone? heatZone(String type) {
  if (type.startsWith('cpu-') || type == 'cpu-thermal') return HeatZone.cpu;
  if (type.startsWith('gpu')) return HeatZone.gpu;
  if (type.startsWith('skin')) return HeatZone.skin;
  return null;
}
