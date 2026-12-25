import 'dart:convert';

import 'package:larks_desktop/src/core/state/game_profiles.dart';
import 'package:larks_desktop/src/core/state/game_stats_math.dart';
import 'package:test/test.dart';

void main() {
  test('a game starts balanced, which asks for nothing', () {
    const profile = GameProfile();
    expect(profile.performance, GamePerformance.balanced);
    expect(gamePowerRequest(profile.performance, const GameLimits()), isNull);
  });

  test('a profile and its limits are kept with the game', () {
    final profile = const GameProfile().copyWith(
      performance: GamePerformance.custom,
      stats: GameStatsLevel.full,
      limits: const GameLimits(gpuMaxHz: 902000000)
          .withCpuMax(1, 3398400)
          .withFan('low')
          .withLights(0.5),
    );
    final again = GameLibrary.parse(
      GameLibrary.empty.withProfile('a', profile).encode(),
    ).profile('a');
    expect(again, profile);
    expect(again.limits!.cpuMaxKhz, [null, 3398400]);
    // Another profile keeps the custom one's limits for later.
    expect(
      again.copyWith(performance: GamePerformance.eco).limits,
      profile.limits,
    );
  });

  test('odd files are no worse than none', () {
    final odd = GameLibrary.parse(
      '{"profiles":{"a":{"performance":"warp","stats":1,"limits":'
      '{"cpuMaxKhz":["x",-1],"gpuMaxHz":"y","fan":7,"lights":9}}}}',
    ).profile('a');
    expect(odd.performance, GamePerformance.balanced);
    expect(odd.stats, GameStatsLevel.off);
    expect(odd.limits, const GameLimits(cpuMaxKhz: [null, null]));
  });

  test('custom starts from what Phone Settings keeps', () {
    final limits = GameLimits.fromSettings(
      '{"custom_profile":{"cpu0_max_khz":0,"cpu6_max_khz":3398400,'
      '"gpu_max_hz":902000000,"fan":"high","pump":"on"}}',
    );
    expect(limits.cpuMaxKhz, [null, 3398400]);
    expect((limits.fan, limits.pump), ('high', 'on'));
    expect(GameLimits.fromSettings('nonsense'), const GameLimits());
    final asked =
        jsonDecode(gamePowerRequest(GamePerformance.custom, limits)!) as Map;
    expect((asked['cpu_max_khz'] as List).last, 3398400);
    expect(asked['gpu_max_hz'], 902000000);
  });

  test('what the device has', () {
    final parts = GamePowerParts.parse(
      '{"cpu_khz":[[1,2],[3]],"gpu_hz":[5],"fan":true,"pump":false}',
    );
    expect(parts.cpuKhz, [
      [1, 2],
      [3],
    ]);
    expect((parts.fan, parts.pump), (true, false));
    expect(GamePowerParts.parse('[]').cpuKhz, isEmpty);
    expect(nearestStep([10, 20, 30], 24), 1);
    expect(nearestStep([10, 20, 30], null), 2);
  });

  test('load and frame rate come from two looks', () {
    final a = cpuTimes('cpu  10 0 10 70 10 0 0 0 5 0\ncpu0 1');
    final b = cpuTimes('cpu  40 0 20 120 20 0 0 0 9 0');
    expect(a, (idle: 80, all: 100));
    expect(cpuLoad(a, b), closeTo(0.4, 1e-9));
    expect(cpuLoad(null, b), isNull);
    expect(cpuLoad(b, b), isNull);
    expect(framesPerSecond(100, 160, const Duration(seconds: 1)), 60);
    expect(framesPerSecond(100, 160, const Duration(milliseconds: 500)), 120);
    expect(framesPerSecond(100, 3, const Duration(seconds: 1)), isNull);
  });

  test('the stats stay where they were put', () {
    expect(GameLibrary.empty.statsSpot, isNull);
    final moved = GameLibrary.empty.withStatsSpot((x: 0.25, y: 1));
    expect(GameLibrary.parse(moved.encode()).statsSpot, (x: 0.25, y: 1.0));
    expect(GameLibrary.parse('{"stats":{"x":7,"y":-1}}').statsSpot, (
      x: 1.0,
      y: 0.0,
    ));
    expect(GameLibrary.parse('{"stats":true}').statsSpot, isNull);
  });

  test('a few slow frames show in the low, not in the rest', () {
    final times = FrameTimes()..add(List.filled(100, 10));
    expect(times.low, isNull, reason: 'too few');
    times
      ..add(List.filled(887, 10))
      ..add(List.filled(13, 50));
    expect(times.low, 20);
    expect(times.latest(3), [50, 50, 50]);
    times.add(List.filled(5000, 10));
    expect(times.low, 100);
    expect(times.latest(9999), hasLength(2000));
    times.clear();
    expect(times.latest(5), isEmpty);
  });

  test('memory in use', () {
    expect(
      usedGigabytes(
        'MemTotal:  4194304 kB\nMemFree: 1 kB\n'
        'MemAvailable:    1048576 kB\n',
      ),
      3,
    );
    expect(usedGigabytes(''), isNull);
  });

  test('custom stats and their place keep each other', () {
    expect(GameLibrary.empty.customStats.items, GameStatsLook.standard.items);
    final look = GameStatsLook.standard
        .toggled(GameStat.power)
        .toggled(GameStat.fan)
        .inLine(true);
    final kept = GameLibrary.parse(
      GameLibrary.empty
          .withStatsSpot((x: 0.5, y: 0.5))
          .withCustomStats(look)
          .withStatsSpot((x: 0, y: 1))
          .encode(),
    );
    expect(kept.statsSpot, (x: 0.0, y: 1.0));
    expect(kept.customStats.line, isTrue);
    expect(kept.customStats.items, {
      GameStat.fps,
      GameStat.range,
      GameStat.cpuHeat,
      GameStat.gpuHeat,
      GameStat.fan,
    });
    expect(
      GameStatsLook.of(GameStatsLevel.custom, kept.customStats).items,
      kept.customStats.items,
    );
    expect(
      GameLibrary.parse('{"stats":{"items":[7,"x"]}}').customStats.items,
      isEmpty,
    );
  });

  test('lowest, average and highest are of the last minute', () {
    final rates = FrameRates();
    expect(rates.range, isNull);
    rates.add(5);
    for (var i = 0; i < 60; i++) {
      rates
        ..add(40)
        ..add(60);
    }
    expect(rates.range, (min: 40, average: 50, max: 60));
  });

  test('unlimited has the cooling and is asked for by name', () {
    expect(GamePerformance.unlimited.holdsCooling, isTrue);
    expect(
      gamePowerRequest(GamePerformance.unlimited, const GameLimits()),
      '{"profile":"unlimited"}',
    );
    expect(GamePowerParts.parse('{"unlimited": true}').unlimited, isTrue);
    expect(GamePowerParts.parse('{"fan": true}').unlimited, isFalse);
  });

  test('heat slows a clock only where nobody asked for less', () {
    const gpu = [382, 578, 826, 902, 1000, 1200];
    expect(slowedByHeat(0, gpu, 1200), isFalse);
    expect(slowedByHeat(null, gpu, 1200), isFalse);
    expect(slowedByHeat(3, gpu, 826), isTrue);
    // A limit of the owner's below what heat allows.
    expect(slowedByHeat(3, gpu, 578), isFalse);
    expect(slowedByHeat(3, gpu, null), isTrue);
    expect(slowedByHeat(9, gpu, 382), isTrue);
  });

  test('the GPU load is over the time between two answers', () {
    final first = gpuTime('{"busy_ns": 100, "at_ns": 1000}');
    expect(gpuLoad(null, first), isNull);
    expect(gpuLoad(first, gpuTime('{"busy_ns": 600, "at_ns": 2000}')), 0.5);
    expect(gpuLoad(first, gpuTime('{"busy_ns": 9000, "at_ns": 2000}')), 1);
    // The service began anew.
    expect(gpuLoad(first, gpuTime('{"busy_ns": 0, "at_ns": 2000}')), isNull);
    expect(gpuTime('{"error": "profile"}'), isNull);
    expect(gpuTime('nonsense'), isNull);
  });
}
