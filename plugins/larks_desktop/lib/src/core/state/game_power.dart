import 'dart:convert';

/// How hard the phone works for a game: `nx809j-game-ctl` knows what each
/// means on this device.
enum GamePerformance {
  eco,

  /// The phone as it is without a game.
  balanced,
  performance,
  max,

  /// As [max], without the limits that keep the case comfortable.
  unlimited,

  /// The owner's own limits.
  custom;

  static GamePerformance? named(Object? name) {
    for (final mode in values) {
      if (mode.name == name) return mode;
    }
    return null;
  }

  /// The fan and the pump are the game's meanwhile, not quick settings'.
  bool get holdsCooling => switch (this) {
    eco || balanced => false,
    performance || max || unlimited || custom => true,
  };
}

const gameFanModes = ['auto', 'off', 'low', 'high', 'max'];
const gamePumpModes = ['auto', 'off', 'on'];

/// The limits of [GamePerformance.custom]. Null is the device's own.
class GameLimits {
  const GameLimits({
    this.cpuMaxKhz = const <int?>[],
    this.gpuMaxHz,
    this.fan = 'auto',
    this.pump = 'auto',
    this.lights = 1,
  });

  factory GameLimits.fromJson(Object? json) {
    if (json is! Map) return const GameLimits();
    final cpu = json['cpuMaxKhz'];
    final lights = json['lights'];
    return GameLimits(
      cpuMaxKhz: cpu is List ? [for (final khz in cpu) _clock(khz)] : const [],
      gpuMaxHz: _clock(json['gpuMaxHz']),
      fan: _mode(json['fan'], gameFanModes),
      pump: _mode(json['pump'], gamePumpModes),
      lights: lights is num && lights.isFinite
          ? lights.toDouble().clamp(0.0, 1.0)
          : 1,
    );
  }

  /// What a game starts from: the custom profile Phone Settings keeps in
  /// `gaming.json`.
  factory GameLimits.fromSettings(String text) {
    try {
      final json = jsonDecode(text);
      final profile = json is Map ? json['custom_profile'] : null;
      if (profile is! Map) return const GameLimits();
      return GameLimits(
        cpuMaxKhz: [
          _clock(profile['cpu0_max_khz']),
          _clock(profile['cpu6_max_khz']),
        ],
        gpuMaxHz: _clock(profile['gpu_max_hz']),
        fan: _mode(profile['fan'], gameFanModes),
        pump: _mode(profile['pump'], gamePumpModes),
      );
    } on FormatException {
      return const GameLimits();
    }
  }

  static int? _clock(Object? value) => value is int && value > 0 ? value : null;

  static String _mode(Object? value, List<String> known) =>
      value is String && known.contains(value) ? value : known.first;

  /// By group of cores, the slowest first.
  final List<int?> cpuMaxKhz;
  final int? gpuMaxHz;
  final String fan;
  final String pump;

  /// How bright the lights that are on shine, of what they are set to.
  final double lights;

  int? cpuMax(int group) => group < cpuMaxKhz.length ? cpuMaxKhz[group] : null;

  GameLimits withCpuMax(int group, int? khz) => _copy(
    cpuMaxKhz: [
      for (var at = 0; at <= group || at < cpuMaxKhz.length; at++)
        at == group ? khz : cpuMax(at),
    ],
  );

  GameLimits withGpuMax(int? hz) => GameLimits(
    cpuMaxKhz: cpuMaxKhz,
    gpuMaxHz: hz,
    fan: fan,
    pump: pump,
    lights: lights,
  );

  GameLimits withFan(String mode) => _copy(fan: mode);
  GameLimits withPump(String mode) => _copy(pump: mode);
  GameLimits withLights(double level) => _copy(lights: level);

  GameLimits _copy({
    List<int?>? cpuMaxKhz,
    String? fan,
    String? pump,
    double? lights,
  }) => GameLimits(
    cpuMaxKhz: cpuMaxKhz ?? this.cpuMaxKhz,
    gpuMaxHz: gpuMaxHz,
    fan: fan ?? this.fan,
    pump: pump ?? this.pump,
    lights: lights ?? this.lights,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'cpuMaxKhz': cpuMaxKhz,
    'gpuMaxHz': gpuMaxHz,
    'fan': fan,
    'pump': pump,
    'lights': lights,
  };

  @override
  bool operator ==(Object other) =>
      other is GameLimits && jsonEncode(other) == jsonEncode(this);

  @override
  int get hashCode => jsonEncode(this).hashCode;
}

/// The line that asks `nx809j-game-ctl` for [mode]; null where there is
/// nothing to ask.
String? gamePowerRequest(GamePerformance mode, GameLimits limits) =>
    switch (mode) {
      GamePerformance.balanced => null,
      GamePerformance.custom => jsonEncode({
        'profile': mode.name,
        'cpu_max_khz': [
          // It takes no null here; more than there is means all of it.
          for (final khz in limits.cpuMaxKhz) khz ?? 1 << 40,
        ],
        if (limits.gpuMaxHz != null) 'gpu_max_hz': limits.gpuMaxHz,
        'fan': limits.fan,
        'pump': limits.pump,
      }),
      _ => jsonEncode({'profile': mode.name}),
    };

/// What this device lets a game set.
class GamePowerParts {
  const GamePowerParts({
    this.cpuKhz = const [],
    this.gpuHz = const [],
    this.fan = false,
    this.pump = false,
    this.unlimited = false,
  });

  factory GamePowerParts.parse(String line) {
    try {
      final json = jsonDecode(line);
      if (json is! Map) return const GamePowerParts();
      final cpu = json['cpu_khz'];
      return GamePowerParts(
        cpuKhz: [
          if (cpu is List)
            for (final group in cpu) _steps(group),
        ],
        gpuHz: _steps(json['gpu_hz']),
        fan: json['fan'] == true,
        pump: json['pump'] == true,
        unlimited: json['unlimited'] == true,
      );
    } on FormatException {
      return const GamePowerParts();
    }
  }

  static List<int> _steps(Object? json) => [
    if (json is List)
      for (final step in json)
        if (step is int) step,
  ];

  /// The clocks each group of cores can take, from the lowest.
  final List<List<int>> cpuKhz;
  final List<int> gpuHz;
  final bool fan;
  final bool pump;

  /// Whether it can do without the case's limits.
  final bool unlimited;
}

/// Which of [steps] [value] is nearest to; the last for null.
int nearestStep(List<int> steps, int? value) {
  if (value == null) return steps.length - 1;
  var best = 0;
  for (var at = 1; at < steps.length; at++) {
    if ((steps[at] - value).abs() < (steps[best] - value).abs()) best = at;
  }
  return best;
}
