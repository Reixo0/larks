import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show VertexMode, Vertices;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';

import '../../core/android_text_scaler.dart';

/// Android's screen saver: over everything on a charging phone once the
/// display timeout passed. larksd says when; the first touch ends it and
/// reaches nothing under it.
class ScreenSaverLayer extends ConsumerStatefulWidget {
  const ScreenSaverLayer({super.key});

  @override
  ConsumerState<ScreenSaverLayer> createState() => _ScreenSaverLayerState();
}

class _ScreenSaverLayerState extends ConsumerState<ScreenSaverLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    reverseDuration: const Duration(milliseconds: 250),
  );
  late final ValueListenable<ScreenSaverPhase> _phase;
  StreamSubscription<bool>? _ambient;

  @override
  void initState() {
    super.initState();
    final bridge = ref.read(larksBridgeProvider);
    _phase = bridge.screenSaver..addListener(_follow);
    // The always-on picture takes over from the saver under it.
    _ambient = bridge.ambientDisplay.listen((on) {
      if (on) _fade.reverse();
    });
    _follow();
  }

  void _follow() {
    switch (_phase.value) {
      case ScreenSaverPhase.shown:
        _fade.forward();
      case ScreenSaverPhase.leaving:
        _fade.reverse();
      case ScreenSaverPhase.gone:
        _fade.value = 0;
    }
  }

  @override
  void dispose() {
    _phase.removeListener(_follow);
    unawaited(_ambient?.cancel());
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = ref.watch(
      shellSettingsProvider.select((s) => s.display.screenSaverKind),
    );
    // The saver is built only while any of it shows.
    return AnimatedBuilder(
      animation: _fade,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: switch (kind) {
            ScreenSaverKind.clock => const _ClockSaver(),
            ScreenSaverKind.colors => const _ColorsSaver(),
          },
        ),
      ),
      builder: (context, child) => _fade.isDismissed
          ? const SizedBox.shrink()
          : ShellInputRegion(
              debugLabel: 'screen saver',
              pointerPolicy: ShellPointerPolicy.fullScene,
              child: FadeTransition(opacity: _fade, child: child),
            ),
    );
  }
}

/// The time, the date and the next alarm, which fade over to another place
/// each minute so nothing burns in (DeskClock's MoveScreensaverRunnable).
class _ClockSaver extends ConsumerStatefulWidget {
  const _ClockSaver();

  @override
  ConsumerState<_ClockSaver> createState() => _ClockSaverState();
}

class _ClockSaverState extends ConsumerState<_ClockSaver> {
  final math.Random _random = math.Random();
  Timer? _minute;
  DateTime _now = DateTime.now();
  Alignment _place = Alignment.center;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  void _wait() {
    final now = DateTime.now();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _minute = Timer(next.difference(now), () {
      setState(() {
        _now = DateTime.now();
        _place = Alignment(
          _random.nextDouble() * 2 - 1,
          _random.nextDouble() * 1.6 - 0.8,
        );
      });
      _wait();
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alarm = ref.watch(nextAlarmProvider).value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final whole = localizedClockIs24Hour(context);
    final dp = androidDp(MediaQuery.sizeOf(context).shortestSide);
    const ink = Color(0xB3FFFFFF);
    final small = TextStyle(color: ink, fontSize: 16 * dp);
    return MediaQuery.withNoTextScaling(
      child: AnimatedSwitcher(
        duration: const Duration(seconds: 3),
        switchInCurve: const Interval(0.5, 1),
        switchOutCurve: const Interval(0.5, 1),
        child: Padding(
          key: ValueKey(_now),
          padding: EdgeInsets.all(24 * dp),
          child: Align(
            alignment: _place,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(
                    text: DateFormat(
                      whole ? 'HH:mm' : 'h:mm',
                      locale,
                    ).format(_now),
                    children: [
                      if (!whole)
                        TextSpan(
                          text: ' ${DateFormat('a', locale).format(_now)}',
                          style: TextStyle(fontSize: 24 * dp),
                        ),
                    ],
                  ),
                  style: TextStyle(color: ink, fontSize: 88 * dp, height: 1.1),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(DateFormat.MMMEd(locale).format(_now), style: small),
                    if (alarm != null) ...[
                      SizedBox(width: 10 * dp),
                      Icon(Icons.alarm_rounded, color: ink, size: 18 * dp),
                      SizedBox(width: 4 * dp),
                      Text(
                        DateFormat(
                          whole ? 'E HH:mm' : 'E h:mm a',
                          locale,
                        ).format(alarm),
                        style: small,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Four corners of slowly turning colour. The colours change too slowly to
/// need the panel's full rate.
class _ColorsSaver extends StatefulWidget {
  const _ColorsSaver();

  @override
  State<_ColorsSaver> createState() => _ColorsSaverState();
}

class _ColorsSaverState extends State<_ColorsSaver> {
  static const Duration _step = Duration(milliseconds: 50);
  static const double _turnSeconds = 60;

  final Stopwatch _clock = Stopwatch()..start();
  final ValueNotifier<double> _turn = ValueNotifier(0);
  late final Timer _timer = Timer.periodic(
    _step,
    (_) => _turn.value = _clock.elapsedMilliseconds / 1000 / _turnSeconds % 1,
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _ColorsPainter(_turn), size: Size.infinite),
  );
}

class _ColorsPainter extends CustomPainter {
  _ColorsPainter(this.turn) : super(repaint: turn);

  final ValueNotifier<double> turn;

  static const int _cells = 8;

  @override
  void paint(Canvas canvas, Size size) {
    Color corner(double offset) => HSVColor.fromAHSV(
      1,
      (turn.value + offset) % 1 * 360,
      0.8,
      0.8,
    ).toColor();
    final topLeft = corner(0);
    final topRight = corner(0.25);
    final bottomLeft = corner(0.75);
    final bottomRight = corner(0.5);
    final positions = <Offset>[];
    final colors = <Color>[];
    for (var y = 0; y <= _cells; y++) {
      final left = Color.lerp(topLeft, bottomLeft, y / _cells)!;
      final right = Color.lerp(topRight, bottomRight, y / _cells)!;
      for (var x = 0; x <= _cells; x++) {
        positions.add(
          Offset(size.width * x / _cells, size.height * y / _cells),
        );
        colors.add(Color.lerp(left, right, x / _cells)!);
      }
    }
    final indices = <int>[
      for (var y = 0; y < _cells; y++)
        for (var x = 0; x < _cells; x++)
          for (final (dx, dy) in const [
            (0, 0), (1, 0), (0, 1), //
            (1, 0), (1, 1), (0, 1),
          ])
            (y + dy) * (_cells + 1) + x + dx,
    ];
    canvas.drawVertices(
      Vertices(
        VertexMode.triangles,
        positions,
        colors: colors,
        indices: indices,
      ),
      BlendMode.dst,
      Paint(),
    );
  }

  @override
  bool shouldRepaint(_ColorsPainter old) => old.turn != turn;
}
