import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../core/state/game_session.dart';
import '../../core/state/game_stats.dart';
import 'game_pad_area.dart' show gameStatsAt;

/// The stats over the game, in the space given. Held, they follow the
/// finger; the rest of the space is the game's.
class GameStatsOverlay extends ConsumerStatefulWidget {
  const GameStatsOverlay({super.key, required this.look});

  final GameStatsLook look;

  @override
  ConsumerState<GameStatsOverlay> createState() => _GameStatsOverlayState();
}

class _GameStatsOverlayState extends ConsumerState<GameStatsOverlay> {
  final _area = GlobalKey();
  final _box = GlobalKey();

  /// Where the finger is on them, and where they are, while held.
  Offset _grip = Offset.zero;
  GameStatsSpot? _held;

  @override
  void initState() {
    super.initState();
    gameStatsAt = _at;
  }

  @override
  void dispose() {
    if (gameStatsAt == _at) gameStatsAt = null;
    super.dispose();
  }

  bool _at(Offset global) {
    final box = _box.currentContext?.findRenderObject();
    return box is RenderBox &&
        box.hasSize &&
        box.size.contains(box.globalToLocal(global));
  }

  void _grab(LongPressStartDetails press) {
    Haptic.heavyClick.play();
    _grip = press.localPosition;
    _follow(press.globalPosition);
  }

  void _follow(Offset global) {
    final area = _area.currentContext?.findRenderObject();
    final box = _box.currentContext?.findRenderObject();
    if (area is! RenderBox || box is! RenderBox) return;
    final at = area.globalToLocal(global) - _grip;
    double along(double at, double way) =>
        way <= 0 ? 0 : (at / way).clamp(0.0, 1.0);
    setState(
      () => _held = (
        x: along(at.dx, area.size.width - box.size.width),
        y: along(at.dy, area.size.height - box.size.height),
      ),
    );
  }

  void _drop() {
    final held = _held;
    if (held == null) return;
    Haptic.click.play();
    ref.read(gameLibraryProvider.notifier).setStatsSpot(held);
    setState(() => _held = null);
  }

  @override
  Widget build(BuildContext context) {
    final (kept, right) = ref.watch(
      gameLibraryProvider.select((l) => (l.statsSpot, l.handle.right)),
    );
    final spot = _held ?? kept ?? (x: right ? 0.0 : 1.0, y: 0.0);
    return Align(
      key: _area,
      alignment: FractionalOffset(spot.x, spot.y),
      child: ShellInputRegion(
        key: _box,
        debugLabel: 'Game stats',
        child: HoldDetector(
          behavior: HitTestBehavior.opaque,
          onLongPressStart: _grab,
          onLongPressMoveUpdate: (press) => _follow(press.globalPosition),
          onLongPressEnd: (_) => _drop(),
          onLongPressCancel: _drop,
          child: AnimatedScale(
            scale: _held == null ? 1 : 1.06,
            duration: const Duration(milliseconds: 150),
            child: RepaintBoundary(child: _Stats(look: widget.look)),
          ),
        ),
      ),
    );
  }
}

const _plain = Color(0xffffffff);
const _cpu = Color(0xffa8c7fa);
const _gpu = Color(0xffa5d6a7);
const _phone = Color(0xffffcc80);
const _frames = Color(0xffef9a9a);

/// Beside what heat slows down; [GameNote] says what it means.
const gameHeatIcon = Icons.local_fire_department_rounded;
const gameHeatColor = Color(0xffff8a65);

typedef _Line = ({String name, Color color, List<String> values, bool slowed});

class _Stats extends ConsumerWidget {
  const _Stats({required this.look});

  final GameStatsLook look;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(gameStatsProvider);
    final l10n = context.l10n;
    final GameStatsLook(:items, :line) = look;
    String? told(GameStat item) => !items.contains(item)
        ? null
        : switch (item) {
            GameStat.fps => '${stats.fps ?? '–'}',
            GameStat.range => switch (stats.range) {
              final range? => '${range.min}/${range.average}/${range.max}',
              null => '–',
            },
            GameStat.low => _with(stats.lowFps, ''),
            GameStat.cpuLoad => switch (stats.cpuLoad) {
              final load? => '${(load * 100).round()}%',
              null => null,
            },
            GameStat.cpuClock => _with(stats.cpuMhz, ' MHz'),
            GameStat.cpuHeat => _with(stats.cpuCelsius, '°'),
            GameStat.gpuLoad => switch (stats.gpuLoad) {
              final load? => '${(load * 100).round()}%',
              null => null,
            },
            GameStat.gpuClock => _with(stats.gpuMhz, ' MHz'),
            GameStat.gpuHeat => _with(stats.gpuCelsius, '°'),
            GameStat.phoneHeat => _with(stats.skinCelsius, '°'),
            GameStat.power => _with(stats.watts?.toStringAsFixed(1), ' W'),
            GameStat.battery => _with(stats.batteryPercent, '%'),
            GameStat.batteryHeat => _with(stats.batteryCelsius, '°'),
            GameStat.memory => _with(
              stats.usedGigabytes?.toStringAsFixed(1),
              ' GB',
            ),
            GameStat.fan => _with(stats.fanRpm, ' rpm'),
            GameStat.frameTime => switch (stats.frameTimes.lastOrNull) {
              final last? => '${last.toStringAsFixed(1)} ms',
              null => '–',
            },
            GameStat.graph => null,
          };
    final lines = <_Line>[
      for (final (name, color, group) in [
        ('FPS', _frames, const [GameStat.fps]),
        (l10n.gameStatsRange, _frames, const [GameStat.range]),
        ('1% low', _frames, const [GameStat.low]),
        (
          'CPU',
          _cpu,
          const [GameStat.cpuLoad, GameStat.cpuClock, GameStat.cpuHeat],
        ),
        (
          'GPU',
          _gpu,
          const [GameStat.gpuLoad, GameStat.gpuClock, GameStat.gpuHeat],
        ),
        (l10n.gameStatsPhone, _phone, const [GameStat.phoneHeat]),
        (l10n.gameStatsPower, _phone, const [GameStat.power]),
        (
          l10n.gameStatsBattery,
          _phone,
          const [GameStat.battery, GameStat.batteryHeat],
        ),
        (l10n.gameStatsMemory, _phone, const [GameStat.memory]),
        (l10n.gameStatsFan, _phone, const [GameStat.fan]),
        (l10n.gameStatsFrame, _frames, const [GameStat.frameTime]),
      ])
        if ([for (final item in group) ?told(item)] case final values
            when values.isNotEmpty)
          (
            name: name,
            color: color,
            values: values,
            slowed: switch (color) {
              _cpu => stats.cpuSlowed,
              _gpu => stats.gpuSlowed,
              _ => false,
            },
          ),
    ];
    final graph = items.contains(GameStat.graph)
        ? CustomPaint(painter: _Graph(stats.frameTimes))
        : null;
    if (lines.isEmpty && graph == null) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(line ? 11 : 10),
        color: const Color(0xa6000000),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          fontSize: 11,
          height: 1.3,
          fontWeight: FontWeight.w500,
          // The figures keep their places as they change.
          fontFeatures: [FontFeature.tabularFigures()],
          color: _plain,
          decoration: TextDecoration.none,
        ),
        maxLines: 1,
        softWrap: false,
        child: line
            ? Container(
                height: 22,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final each in lines)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${each.name} ',
                                  style: TextStyle(color: each.color),
                                ),
                                TextSpan(text: each.values.join(' ')),
                                if (each.slowed)
                                  const WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: EdgeInsets.only(left: 2),
                                      child: _Heat(),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (graph != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: SizedBox(width: 72, height: 16, child: graph),
                        ),
                    ],
                  ),
                ),
              )
            : Container(
                // Room for the longest line there can be, so that it never
                // changes while the figures do.
                width:
                    items.contains(GameStat.cpuClock) ||
                        items.containsAll(const {
                          GameStat.gpuLoad,
                          GameStat.gpuClock,
                        })
                    ? 190
                    : items.contains(GameStat.graph)
                    ? 172
                    : 148,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final each in lines)
                      Row(
                        children: [
                          Text(each.name, style: TextStyle(color: each.color)),
                          if (each.slowed)
                            const Padding(
                              padding: EdgeInsets.only(left: 3),
                              child: _Heat(),
                            ),
                          const Spacer(),
                          Text(each.values.join('  ')),
                        ],
                      ),
                    if (graph != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: SizedBox(height: 32, child: graph),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Heat extends StatelessWidget {
  const _Heat();

  @override
  Widget build(BuildContext context) => Icon(
    gameHeatIcon,
    size: 12,
    color: gameHeatColor,
    semanticLabel: context.l10n.gameStatsHeatNote,
  );
}

String? _with(Object? value, String unit) =>
    value == null ? null : '$value$unit';

/// The latest frame times, the newest at the right: flat is smooth.
class _Graph extends CustomPainter {
  _Graph(this.times);

  final List<double> times;

  @override
  void paint(Canvas canvas, Size size) {
    if (times.length < 2) return;
    // Room for twice a 60 Hz frame, or what a stutter takes, up to 100 ms.
    final top = times.reduce(math.max).clamp(33.4, 100.0);
    double down(double ms) => size.height * (1 - math.min(ms, top) / top);
    final middle = down(16.7);
    canvas.drawLine(
      Offset(0, middle),
      Offset(size.width, middle),
      Paint()..color = const Color(0x40ffffff),
    );
    final step = size.width / 119;
    final start = size.width - step * (times.length - 1);
    final path = Path()..moveTo(start, down(times.first));
    for (var at = 1; at < times.length; at++) {
      path.lineTo(start + step * at, down(times[at]));
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _gpu,
    );
  }

  @override
  bool shouldRepaint(_Graph old) => old.times != times;
}
