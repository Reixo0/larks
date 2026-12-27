part of 'lock_screen_layer.dart';

/// EvolutionX's Pulse visualizer: the playing music's spectrum, moving at the
/// bottom of the lock screen.
///
/// It listens to the media stream alone (the media role's sink), so neither
/// notifications nor calls move it, and only while it is being drawn: with
/// the display off no frame comes, and the listening ends. The always-on
/// display does not have it: its panel keeps a still picture.
class _LockPulse extends ConsumerStatefulWidget {
  const _LockPulse({required this.hidden});

  /// Something covers the lock screen, or it is the always-on display.
  final bool hidden;

  @override
  ConsumerState<_LockPulse> createState() => _LockPulseState();
}

class _LockPulseState extends ConsumerState<_LockPulse>
    with TickerProviderStateMixin {
  static const String _source = 'input.loopback.sink.role.media.monitor';

  /// PulseAudioDataProcessor.CAPTURE_INTERVAL_MS.
  static const Duration _reading = Duration(milliseconds: 50);

  /// Without a frame for this long nobody sees it.
  static const Duration _unseen = Duration(milliseconds: 700);

  /// PulseViewController: how long it waits to show, and its fades.
  static const Duration _showDelay = Duration(milliseconds: 300);

  final _sound = PulseSound();
  final _bass = PulseBass();
  final _scene = _PulseScene();
  final _clock = Stopwatch()..start();
  late final Ticker _ticker;
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    reverseDuration: const Duration(milliseconds: 150),
  );

  Process? _listening;
  Timer? _reader;
  Timer? _show;
  bool _starting = false;
  bool _wanted = false;
  Duration _lastFrame = Duration.zero;
  Duration? _lastTick;
  String? _artUrl;
  String? _artWanted;
  Color? _artColor;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _fade.addStatusListener((status) {
      if (status != AnimationStatus.dismissed) return;
      // With animations removed the fade ends inside build.
      scheduleMicrotask(() {
        if (!mounted || _wanted) return;
        _ticker.stop();
        _quiet();
        setState(() {});
      });
    });
  }

  @override
  void dispose() {
    _wanted = false;
    _show?.cancel();
    _quiet();
    _ticker.dispose();
    _fade.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _want(bool wanted) {
    if (wanted == _wanted) return;
    _wanted = wanted;
    _show?.cancel();
    if (!wanted) {
      _fade.reverse();
      return;
    }
    _show = Timer(_showDelay, () {
      if (!mounted || !_wanted) return;
      _lastTick = null;
      if (!_ticker.isActive) unawaited(_ticker.start());
      _fade.forward();
      setState(() {});
    });
  }

  void _tick(Duration elapsed) {
    final last = _lastTick;
    _lastTick = elapsed;
    // The screen is turning off, over a lock screen just made: nothing here
    // may take time from that animation.
    if (ref.read(larksBridgeProvider).screenPowerOffActive) return _quiet();
    _lastFrame = _clock.elapsed;
    final artUrl = _artWanted;
    if (artUrl != null && artUrl != _artUrl) unawaited(_readArt(artUrl));
    if (_listening == null && !_starting && _wanted) unawaited(_listen());
    if (last == null) return;
    _scene.move((elapsed - last).inMicroseconds / 1e6);
  }

  Future<void> _listen() async {
    _starting = true;
    try {
      final process = await Process.start('parec', const <String>[
        '--device=$_source',
        '--client-name=Larks visualizer',
        '--format=s16le',
        '--channels=1',
        '--rate=48000',
        '--latency-msec=30',
        '--raw',
      ]);
      unawaited(process.stderr.drain<void>());
      if (!mounted || !_wanted) {
        process.kill(ProcessSignal.sigkill);
        unawaited(process.stdout.drain<void>());
        return;
      }
      _listening = process;
      process.stdout.listen((bytes) {
        if (identical(_listening, process)) _sound.add(bytes);
      }, onError: (Object _) {});
      _reader = Timer.periodic(_reading, (_) => _read());
    } on ProcessException {
      // Without the tool there is nothing to show; not asked again until
      // the visualizer is wanted anew.
      _ticker.stop();
    } finally {
      _starting = false;
    }
  }

  void _read() {
    if (_clock.elapsed - _lastFrame > _unseen) return _quiet();
    final lock = ref.read(shellSettingsProvider).lockScreen;
    final height = lock.pulseHeight / 100;
    if (lock.pulseCapture == 1) {
      _scene.targets = _sound.swings(lock.pulseBars, height: height);
      return;
    }
    final spectrum = _sound.spectrum(math.max(lock.pulseBars, PulseBass.bins));
    _scene.targets = _sound.bars(
      spectrum.sublist(0, lock.pulseBars),
      height: height,
    );
    if (lock.pulseHaptics > 0 && _bass.jumps(spectrum, _clock.elapsed)) {
      ref.read(hapticsServiceProvider).play(Haptic.tick);
    }
  }

  void _quiet() {
    _reader?.cancel();
    _reader = null;
    // larksd's processes hold SIGTERM back, and so do those they start: only
    // SIGKILL ends it.
    _listening?.kill(ProcessSignal.sigkill);
    _listening = null;
    _sound.reset();
  }

  Future<void> _readArt(String url) async {
    if (url == _artUrl) return;
    _artUrl = url;
    final scheme = await mediaOutputArtScheme(url, dark: true);
    if (!mounted || url != _artUrl) return;
    setState(() => _artColor = scheme?.primary);
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(shellSettingsProvider.select((s) => s.lockScreen));
    final playback = lock.pulse ? ref.watch(mediaPlaybackProvider).value : null;
    _want(
      lock.pulse &&
          !widget.hidden &&
          playback?.playing == true &&
          !MediaQuery.disableAnimationsOf(context),
    );
    _artWanted = lock.pulseColor == 'album' ? playback?.artUrl : null;
    if (!_ticker.isActive) return const SizedBox.shrink();
    final accent = phoneSchemeOf(context).primary;
    return IgnorePointer(
      child: RepaintBoundary(
        child: FadeTransition(
          opacity: _fade,
          child: CustomPaint(
            size: Size.infinite,
            painter: _PulsePainter(
              scene: _scene,
              style: lock.pulseStyle,
              rounded: lock.pulseRounded,
              // Null is the lava lamp.
              color: switch (lock.pulseColor) {
                'album' => _artColor ?? accent,
                'accent' => accent,
                'custom' => Color(lock.pulseCustomColor),
                _ => null,
              },
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
              dp: _KeyguardGeometry(MediaQuery.sizeOf(context)).dp,
            ),
          ),
        ),
      ),
    );
  }
}

/// Many round dots and lines in few draw calls: those alike in color, width
/// (to half a pixel) and light (to a sixteenth) go out together.
class _PulseDots {
  final Map<(bool, int, int, int), List<double>> _alike =
      <(bool, int, int, int), List<double>>{};

  List<double> _with(bool line, double width, double light, int color) =>
      _alike.putIfAbsent((
        line,
        color,
        math.max(1, (width * 2).round()),
        (light * 16).ceil().clamp(1, 16),
      ), () => <double>[]);

  void dot(Offset at, double radius, double light, [int color = 0]) =>
      _with(false, radius * 2, light, color)
        ..add(at.dx)
        ..add(at.dy);

  void line(
    Offset from,
    Offset to,
    double width,
    double light, [
    int color = 0,
  ]) => _with(true, width, light, color)
    ..add(from.dx)
    ..add(from.dy)
    ..add(to.dx)
    ..add(to.dy);

  void draw(Canvas canvas, List<Color> colors) {
    // Lines first: tails lie under their sparks.
    for (final lines in const [true, false]) {
      for (final MapEntry(:key, :value) in _alike.entries) {
        final (line, color, width, light) = key;
        if (line != lines) continue;
        final shade = colors[color];
        canvas.drawRawPoints(
          line ? ui.PointMode.lines : ui.PointMode.points,
          Float32List.fromList(value),
          Paint()
            ..color = shade.withValues(alpha: shade.a * light / 16)
            ..strokeWidth = width / 2
            ..strokeCap = line ? StrokeCap.butt : StrokeCap.round,
        );
      }
    }
  }
}

class _PulseSpark {
  _PulseSpark(this.at, this.speed, this.size, this.life, [this.kind = 0]);

  Offset at;
  Offset speed;
  final double size;
  double life;

  /// What a particle follows: 1 bass, 2 middle, 3 treble.
  final int kind;
}

/// What moves between two frames. Every measure is in the panel's pixels, as
/// in EvolutionX, and its steps a frame are taken at 60 frames a second.
class _PulseScene extends ChangeNotifier {
  final math.Random random = math.Random();

  List<double> _targets = const <double>[];
  List<double> heights = const <double>[];

  /// The sound was read since the last frame.
  bool fresh = false;

  /// How far the last frame went, in sixtieths of a second.
  double steps = 0;

  /// The style's own: sparks and particles, the blocks' light, digits.
  String _style = '';
  final List<_PulseSpark> sparks = <_PulseSpark>[];
  List<List<double>> blocks = const <List<double>>[];
  List<List<int>> digits = const <List<int>>[];
  double digitsAge = 0;

  List<double> get targets => _targets;
  set targets(List<double> value) {
    _targets = value;
    fresh = true;
  }

  void move(double seconds) {
    steps += (seconds * 60).clamp(0, 4);
    notifyListeners();
  }

  /// Begins a frame of [style] on a panel [height] high, the bars going
  /// [smoothing] of their way in a sixtieth of a second. Painting again
  /// without a new frame moves nothing.
  double begin(String style, double height, double smoothing) {
    if (style != _style) {
      _style = style;
      sparks.clear();
      blocks = const <List<double>>[];
      digits = const <List<int>>[];
    }
    final passed = steps;
    steps = 0;
    final go = 1 - math.pow(1 - smoothing, passed).toDouble();
    if (heights.length != _targets.length) {
      heights = List<double>.filled(_targets.length, 2);
    }
    for (var i = 0; i < heights.length; i++) {
      heights[i] = (heights[i] + (_targets[i] - heights[i]) * go).clamp(
        2.0,
        math.max(2.0, height),
      );
    }
    return passed;
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter({
    required this.scene,
    required this.style,
    required this.rounded,
    required this.color,
    required this.pixelRatio,
    required this.dp,
  }) : super(repaint: scene);

  final _PulseScene scene;
  final String style;
  final bool rounded;
  final Color? color;
  final double pixelRatio;
  final double dp;

  /// PulseRenderer.getPulseColor.
  Color get _now {
    final ms = DateTime.now().millisecondsSinceEpoch;
    return (color ?? HSVColor.fromAHSV(1, (ms ~/ 50) % 360, 1, 1).toColor())
        .withValues(alpha: 0.88);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(1 / pixelRatio);
    final panel = size * pixelRatio;
    final smoothing = switch (style) {
      'neon' || 'waveform' || 'sparkle' => 0.25,
      'minimal' => 0.3,
      'retro' => 0.15,
      'matrix' => 0.22,
      _ => 0.2,
    };
    final passed = scene.begin(style, panel.height, smoothing);
    if (scene.heights.isNotEmpty) {
      switch (style) {
        case 'fading':
          _blocks(canvas, panel);
        case 'neon':
          _neon(canvas, panel);
        case 'retro':
          _retro(canvas, panel);
        case 'minimal':
          _minimal(canvas, panel);
        case 'sparkle':
          _sparkle(canvas, panel, passed);
        case 'matrix':
          _matrix(canvas, panel, passed);
        case 'particle':
          _particles(canvas, panel, passed);
        case 'waveform':
          _wave(canvas, panel);
        case 'dotwave':
          _dots(canvas, panel);
        default:
          _bars(canvas, panel);
      }
    }
    scene.fresh = false;
    canvas.restore();
  }

  /// One dp in the panel's pixels.
  double get _dp => dp * pixelRatio;
  double get _gap => 2 * _dp;
  int get _count => scene.heights.length;

  double _barWidth(Size panel) =>
      math.max(1, (panel.width - (_count - 1) * _gap) / _count);

  void _bars(Canvas canvas, Size panel) {
    final width = _barWidth(panel);
    final paint = Paint()..color = _now;
    for (var i = 0; i < _count; i++) {
      final rect = Rect.fromLTRB(
        i * (width + _gap),
        panel.height - scene.heights[i],
        i * (width + _gap) + width,
        panel.height,
      );
      if (rounded) {
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            rect,
            topLeft: const Radius.circular(32),
            topRight: const Radius.circular(32),
          ),
          paint,
        );
      } else {
        canvas.drawRect(rect, paint);
      }
    }
  }

  /// Blocks light up with each reading and go out over the next ones.
  void _blocks(Canvas canvas, Size panel) {
    final step = 5 * _dp;
    final rows = (panel.height / step).ceil();
    if (scene.blocks.length != _count) {
      scene.blocks = List<List<double>>.generate(
        _count,
        (_) => List<double>.filled(rows, 0),
      );
    }
    if (scene.fresh) {
      for (var i = 0; i < _count; i++) {
        final lit = scene.targets[i] / step;
        final column = scene.blocks[i];
        for (var row = 0; row < column.length; row++) {
          column[row] = (row < lit ? 1.0 : column[row]) * 200 / 255;
        }
      }
    }
    final width = _barWidth(panel);
    final dots = _PulseDots();
    for (var i = 0; i < _count; i++) {
      for (var row = 0; row < scene.blocks[i].length; row++) {
        final light = scene.blocks[i][row];
        if (light < 0.02) continue;
        final from = Offset(
          i * (width + _gap),
          panel.height - row * step - 2 * _dp,
        );
        dots.line(from, from + Offset(width, 0), 4 * _dp, light);
      }
    }
    dots.draw(canvas, <Color>[_now]);
  }

  void _neon(Canvas canvas, Size panel) {
    final width = _barWidth(panel);
    final path = Path();
    for (var i = 0; i < _count; i++) {
      final x = i * (width + _gap) + width / 2;
      path
        ..moveTo(x, panel.height)
        ..lineTo(x, panel.height - scene.heights[i]);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(
        path,
        paint
          ..color = _now.withValues(alpha: 180 / 255)
          ..strokeWidth = math.max(4, width * 0.8)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawPath(
        path,
        paint
          ..color = const Color(0xffffffff)
          ..strokeWidth = math.max(2, width * 0.3)
          ..maskFilter = null,
      );
  }

  void _retro(Canvas canvas, Size panel) {
    const segments = 12;
    const between = 2.0;
    final width = _barWidth(panel);
    final tall = (panel.height - (segments - 1) * between) / segments;
    final paint = Paint();
    for (var i = 0; i < _count; i++) {
      final lit = (scene.heights[i] / panel.height * segments).toInt();
      for (var row = 0; row < segments; row++) {
        if (row > lit && row >= segments ~/ 2) break;
        paint.color = row > lit
            ? const Color(0x28646464)
            : row < 7
            ? const Color(0xff32dc50)
            : row < 10
            ? const Color(0xffffc832)
            : const Color(0xffff3232);
        canvas.drawRect(
          Rect.fromLTWH(
            i * (width + _gap),
            panel.height - (row + 1) * (tall + between) + between,
            width,
            tall,
          ),
          paint,
        );
      }
    }
  }

  /// The bars' tops as one curve across the panel.
  Path _curve(Size panel, {Path? from}) {
    final spacing = panel.width / math.max(1, _count - 1);
    var before = Offset(0, panel.height - scene.heights[0]);
    final path = from ?? Path();
    if (from == null) {
      path.moveTo(before.dx, before.dy);
    } else {
      path.lineTo(before.dx, before.dy);
    }
    for (var i = 1; i < _count; i++) {
      final next = Offset(i * spacing, panel.height - scene.heights[i]);
      final middle = (before + next) / 2;
      path.quadraticBezierTo(before.dx, before.dy, middle.dx, middle.dy);
      before = next;
    }
    return path..lineTo(before.dx, before.dy);
  }

  void _minimal(Canvas canvas, Size panel) => canvas.drawPath(
    _curve(panel),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.5
      ..color = _now.withValues(alpha: 180 / 255),
  );

  void _wave(Canvas canvas, Size panel) {
    final now = _now;
    final fill = _curve(panel, from: Path()..moveTo(0, panel.height))
      ..lineTo(panel.width, panel.height)
      ..close();
    canvas
      ..drawPath(
        fill,
        Paint()..color = now.withValues(alpha: (now.a / 2.5).clamp(0.14, 0.43)),
      )
      ..drawPath(
        _curve(panel),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = rounded ? StrokeCap.round : StrokeCap.butt
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = math.max(3 * _dp, panel.height * 0.003)
          ..color = now,
      );
  }

  void _dots(Canvas canvas, Size panel) {
    final width = _barWidth(panel);
    final paint = Paint()..color = _now;
    for (var i = 0; i < _count; i++) {
      final y = (panel.height - scene.heights[i]).clamp(
        width / 2,
        panel.height,
      );
      canvas.drawCircle(
        Offset(i * (width + _gap) + width / 2, y),
        width / 2,
        paint,
      );
    }
  }

  void _sparkle(Canvas canvas, Size panel, double passed) {
    final random = scene.random;
    final seconds = passed / 60;
    final spacing = panel.width / _count;
    final most = math.max(128, _count * 30);
    // EvolutionX's bars throw sparks until all are out, then none until the
    // first ones die. Here they never throw more than can live at once.
    final wish =
        scene.heights.fold(0.0, (sum, height) => sum + height) /
        panel.height *
        10;
    final rate = math.min(1.0, most / 0.7 / 60 / math.max(wish, 0.001));
    // From any bar on, so a full panel does not favor the first ones.
    final first = random.nextInt(_count);
    for (var n = 0; n < _count; n++) {
      final i = (first + n) % _count;
      final energy = scene.heights[i] / panel.height;
      final due = energy * 10 * rate * passed;
      final born = due.toInt() + (random.nextDouble() < due % 1 ? 1 : 0);
      for (var k = 0; k < born && scene.sparks.length < most; k++) {
        scene.sparks.add(
          _PulseSpark(
            Offset(
              (i + 0.5) * spacing + (random.nextDouble() - 0.5) * spacing * .45,
              panel.height - scene.heights[i],
            ),
            Offset(
              (random.nextDouble() - 0.5) * (40 + 50 * energy),
              -(60 + 220 * energy) * (0.6 + 0.8 * random.nextDouble()),
            ),
            (2.5 + 3.5 * energy) * (0.7 + 0.6 * random.nextDouble()),
            0.65 + 0.7 * energy,
          ),
        );
      }
    }
    final now = _now;
    final dots = _PulseDots();
    for (final spark in scene.sparks) {
      spark
        ..speed += Offset(0, -20 * seconds)
        ..at += spark.speed * seconds
        ..life -= 1.4 * seconds;
      final light = spark.life.clamp(0.0, 1.0);
      final tail = spark.speed.dy * -0.03;
      if (tail > 0) {
        dots.line(
          spark.at,
          spark.at - Offset(0, tail),
          spark.size * 0.7,
          light * 0.6,
        );
      }
      // Its soft edge as a second, fainter circle: hundreds of blurs a frame
      // are too many.
      dots
        ..dot(spark.at, spark.size * 1.8, light * 0.25)
        ..dot(spark.at, spark.size, light);
    }
    dots.draw(canvas, <Color>[now]);
    scene.sparks.removeWhere(
      (spark) => spark.life <= 0 || spark.at.dy + spark.size < 0,
    );
  }

  void _particles(Canvas canvas, Size panel, double passed) {
    const gate = 0.08;
    final random = scene.random;
    void spawn() {
      if (scene.sparks.length >= 300) return;
      final kind = random.nextDouble();
      scene.sparks.add(
        _PulseSpark(
          Offset(
            random.nextDouble() * panel.width,
            random.nextDouble() * panel.height,
          ),
          Offset(random.nextDouble() - 0.5, random.nextDouble() - 0.5) * 4,
          random.nextDouble() * 2 + 3 * _dp,
          1,
          kind < 0.3
              ? 1
              : kind < 0.6
              ? 2
              : kind < 0.8
              ? 3
              : 0,
        ),
      );
    }

    final targets = scene.targets;
    final peak = targets.fold(1.0, math.max);
    double band(int from, int to) =>
        (targets
                    .skip(from)
                    .take(to - from)
                    .fold(0.0, (sum, value) => sum + value) /
                math.max(1, to - from) /
                peak)
            .clamp(0.0, 1.0);
    final bass = band(0, _count ~/ 4);
    final middle = band(_count ~/ 4, _count * 3 ~/ 4);
    final treble = band(_count * 3 ~/ 4, _count);
    final all = (bass + middle + treble) / 3;
    if (scene.fresh && all > gate) {
      if (random.nextDouble() < 0.42 * all) spawn();
      for (var i = 0; i < (all * 5).toInt(); i++) {
        spawn();
      }
    }
    final now = _now;
    int channel(double value, int more) =>
        ((value * 255).round() + more).clamp(0, 255);
    Color shade(int red, int green, int blue) => Color.fromARGB(
      255,
      channel(now.r, red),
      channel(now.g, green),
      channel(now.b, blue),
    );
    final colors = <Color>[
      shade(0, 0, 0),
      shade(50, 0, -30),
      shade(0, 30, 0),
      shade(-30, 0, 50),
    ];
    final damping = math.pow(0.99, passed).toDouble();
    final dots = _PulseDots();
    for (final spark in scene.sparks) {
      double jitter() => random.nextDouble() - 0.5;
      var speed = spark.speed + Offset(0, 0.04 * passed);
      if (spark.kind == 1 && bass > gate) {
        speed += Offset(jitter() * bass, -bass * 2) * passed;
      } else if (spark.kind == 2 && middle > gate) {
        speed += Offset(jitter(), jitter()) * middle * passed;
      } else if (spark.kind == 3 && treble > gate) {
        speed *= math.pow(1 + 0.1 * treble, passed).toDouble();
      }
      speed *= damping;
      var at = spark.at + speed * passed;
      if (at.dx < 0 || at.dx > panel.width) {
        speed = Offset(speed.dx * -0.8, speed.dy);
      }
      if (at.dy < 0 || at.dy > panel.height) {
        speed = Offset(speed.dx, speed.dy * -0.8);
      }
      at = Offset(
        at.dx.clamp(0.0, panel.width),
        at.dy.clamp(0.0, panel.height),
      );
      spark
        ..speed = speed
        ..at = at
        ..life -= 0.012 * passed;
      if (spark.life <= 0) continue;
      final fast = speed.distance;
      final length = math.min(35.0, fast * 12);
      if (fast >= 0.2 && length >= 1) {
        dots.line(
          at,
          at - speed / fast * length,
          1.5 * _dp,
          spark.life / 2,
          spark.kind,
        );
      }
      for (final (size, light) in const [(1.9, 0.2), (1.3, 0.5), (1.0, 1.0)]) {
        dots.dot(at, spark.size * size, spark.life * light, spark.kind);
      }
    }
    dots.draw(canvas, colors);
    scene.sparks.removeWhere((spark) => spark.life <= 0);
  }

  void _matrix(Canvas canvas, Size panel, double passed) {
    final width = _barWidth(panel);
    final charSize = (width * 0.7).clamp(16.0, 36.0);
    final line = charSize * 1.15;
    final rows = math.max(1, (panel.height / (charSize * 1.1)).toInt());
    final random = scene.random;
    if (scene.digits.length != _count) {
      scene.digits = List<List<int>>.generate(
        _count,
        (_) => List<int>.generate(rows, (_) => random.nextInt(10)),
      );
    }
    scene.digitsAge += passed;
    final change = scene.digitsAge >= 3;
    if (change) scene.digitsAge = 0;
    final now = _now.withValues(alpha: 1);
    Color shade(double light, double alpha) => Color.from(
      alpha: alpha,
      red: now.r * light,
      green: now.g * light,
      blue: now.b * light,
    );
    // The ten digits, bright, fainter and dark, laid out once a frame.
    final shades = <List<TextPainter>>[
      for (final color in [shade(1, 1), shade(.86, .78), shade(.63, .47)])
        <TextPainter>[
          for (var digit = 0; digit < 10; digit++)
            TextPainter(
              text: TextSpan(
                text: '$digit',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: charSize,
                  height: 1,
                  color: color,
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout(),
        ],
    ];
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    for (var i = 0; i < _count; i++) {
      final height = scene.heights[i];
      if (height < 10) continue;
      final column = scene.digits[i];
      if (change && random.nextDouble() < 0.4) {
        for (var n = random.nextInt(3); n >= 0; n--) {
          column[random.nextInt(column.length)] = random.nextInt(10);
        }
      }
      final x = i * (width + _gap) + width / 2;
      canvas.drawRect(
        Rect.fromLTRB(
          x - width * 0.425,
          panel.height - height,
          x + width * 0.425,
          panel.height,
        ),
        glow..color = shade(0.78, 0.63 * height / panel.height),
      );
      final shown = (height / line).toInt().clamp(1, rows);
      for (var row = 0; row < shown; row++) {
        final up = row / shown;
        final digit =
            shades[up < 0.25
                ? 0
                : up < 0.6
                ? 1
                : 2][column[row]];
        digit.paint(
          canvas,
          Offset(x - digit.width / 2, panel.height - (row + 1) * line),
        );
      }
    }
    for (final digits in shades) {
      for (final digit in digits) {
        digit.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) =>
      old.style != style ||
      old.rounded != rounded ||
      old.color != color ||
      old.pixelRatio != pixelRatio;
}
