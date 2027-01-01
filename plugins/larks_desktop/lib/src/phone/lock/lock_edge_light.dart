part of 'lock_screen_layer.dart';

/// EvolutionX's EdgeLightView: lights up the left/right edges or full rounded
/// frame of the screen on notification pulse while on the lock screen or AOD.
class _LockEdgeLight extends ConsumerStatefulWidget {
  const _LockEdgeLight({required this.ambient, required this.pulse});

  final bool ambient;
  final bool pulse;

  @override
  ConsumerState<_LockEdgeLight> createState() => _LockEdgeLightState();
}

class _LockEdgeLightState extends ConsumerState<_LockEdgeLight>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  StreamSubscription<DesktopNotificationEvent>? _notifSub;
  bool _repeating = false;
  Color? _notifColor;

  @override
  void initState() {
    super.initState();
    _notifSub = ref.read(larksBridgeProvider).notificationEvents.listen((e) {
      if (!mounted) return;
      if (e.kind == DesktopNotificationEventKind.closed) return;
      final n = e.notification;
      if (n == null || n.historyOnly || !n.alert) return;
      if (n.color != 0) {
        final c = Color(n.color | 0xFF000000);
        _notifColor = c.computeLuminance() > 0.08 ? c : null;
      } else {
        _notifColor = null;
      }
      _triggerPulse(continuous: widget.pulse);
    });
    if (widget.pulse) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.pulse) {
          _triggerPulse(continuous: true);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant _LockEdgeLight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulse && !oldWidget.pulse) {
      _triggerPulse(continuous: true);
    } else if (!widget.pulse && oldWidget.pulse && _repeating) {
      _repeating = false;
      _controller?.stop();
      setState(() {});
    }
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  void _triggerPulse({required bool continuous}) {
    final ls = ref.read(shellSettingsProvider).lockScreen;
    if (!ls.edgeLight || MediaQuery.disableAnimationsOf(context)) return;
    final count = ls.edgeLightPulseCount.clamp(1, 5);
    final duration = continuous
        ? const Duration(milliseconds: 1600)
        : Duration(milliseconds: count * 1600);
    _controller ??= AnimationController(vsync: this, duration: duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {});
        }
      });
    _controller!.duration = duration;
    _repeating = continuous;
    if (continuous) {
      _controller!.repeat();
    } else {
      _controller!.forward(from: 0.0);
    }
    setState(() {});
  }

  static Color? _parseHexColor(String hex) {
    var cleaned = hex.trim();
    if (cleaned.startsWith('#')) cleaned = cleaned.substring(1);
    if (cleaned.length == 6) cleaned = 'FF$cleaned';
    if (cleaned.length != 8) return null;
    final value = int.tryParse(cleaned, radix: 16);
    return value == null ? null : Color(value);
  }

  @override
  Widget build(BuildContext context) {
    final ls = ref.watch(shellSettingsProvider.select((s) => s.lockScreen));
    final ctrl = _controller;
    if (!ls.edgeLight || ctrl == null || !ctrl.isAnimating) {
      return const SizedBox.shrink();
    }

    final scheme = phoneSchemeOf(context);
    final Color baseColor = switch (ls.edgeLightColorMode) {
      'wallpaper' => () {
        final seeds = ref.watch(wallpaperSeedsProvider);
        if (seeds.lock.isNotEmpty) return seeds.lock.first;
        if (seeds.home.isNotEmpty) return seeds.home.first;
        return scheme.primary;
      }(),
      'notification' => _notifColor ?? scheme.primary,
      'custom' => _parseHexColor(ls.edgeLightCustomColor) ?? scheme.primary,
      _ => scheme.primary,
    };

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            final size = MediaQuery.sizeOf(context);
            final dp = androidDp(size.shortestSide);
            return CustomPaint(
              painter: _EdgeLightPainter(
                progress: ctrl.value,
                pulseCount: _repeating ? 1 : ls.edgeLightPulseCount.clamp(1, 5),
                strokeWidth: ls.edgeLightStrokeWidth.clamp(2, 32) * dp,
                spread: ls.edgeLightSpread.clamp(0, 60) * dp,
                intensity: ls.edgeLightIntensity.clamp(0, 100) / 100.0,
                rainbow: ls.edgeLightColorMode == 'rainbow',
                roundedFrame: ls.edgeLightStyle == 'rounded',
                animationEffect: ls.edgeLightAnimation,
                baseColor: baseColor,
                cornerRadius: 42.0 * dp,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class _EdgeLightPainter extends CustomPainter {
  const _EdgeLightPainter({
    required this.progress,
    required this.pulseCount,
    required this.strokeWidth,
    required this.spread,
    required this.intensity,
    required this.rainbow,
    required this.roundedFrame,
    required this.animationEffect,
    required this.baseColor,
    required this.cornerRadius,
  });

  static const List<Color> _rainbow = <Color>[
    Color(0xFFFF0000),
    Color(0xFFFF7F00),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF0000FF),
    Color(0xFF4B0082),
    Color(0xFF9400D3),
    Color(0xFFFF0000),
  ];

  final double progress;
  final int pulseCount;
  final double strokeWidth;
  final double spread;
  final double intensity;
  final bool rainbow;
  final bool roundedFrame;
  final String animationEffect;
  final Color baseColor;
  final double cornerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // Pulse envelope: smooth sine fade in/out for each pulse cycle, keeping
    // a visible floor during wave/chase/comet so frames never flash blank.
    final cyclePos = (progress * pulseCount) % 1.0;
    var envelope = math.sin(cyclePos * math.pi).clamp(0.0, 1.0);
    if (animationEffect == 'breathing') {
      final breath =
          (math.sin(progress * pulseCount * math.pi * 4.0) + 1.0) / 2.0;
      envelope *= 0.6 + 0.4 * breath;
    }
    if (envelope <= 0.005) return;

    final effectiveStroke = animationEffect == 'breathing'
        ? strokeWidth * (0.7 + 0.5 * envelope)
        : strokeWidth;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = effectiveStroke
      ..strokeCap = StrokeCap.round;

    if (rainbow) {
      final rot = progress * math.pi * 2.0 * pulseCount;
      if (roundedFrame) {
        paint.shader = SweepGradient(
          colors: _rainbow
              .map((c) => c.withValues(alpha: envelope))
              .toList(growable: false),
          transform: GradientRotation(rot),
        ).createShader(Offset.zero & size);
      } else {
        final shift = (progress * pulseCount) % 1.0;
        paint.shader = LinearGradient(
          begin: Alignment(0, -1 + shift * 2),
          end: Alignment(0, 1 + shift * 2),
          tileMode: TileMode.repeated,
          colors: _rainbow
              .map((c) => c.withValues(alpha: envelope))
              .toList(growable: false),
        ).createShader(Offset.zero & size);
      }
    } else {
      paint.color = baseColor.withValues(alpha: envelope);
    }

    // Soft inward glow: always subtle when spread/intensity are 0, vivid when raised.
    final effectiveSpread = spread > 0 ? spread : effectiveStroke * 1.5;
    final effectiveIntensity = intensity > 0 ? intensity : 0.45;
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = effectiveStroke + effectiveSpread
      ..strokeCap = StrokeCap.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, effectiveSpread * 0.6)
      ..color = (rainbow ? _rainbow[(progress * 7).floor() % 7] : baseColor)
          .withValues(
            alpha: (envelope * effectiveIntensity * 0.72).clamp(0.0, 1.0),
          );

    if (roundedFrame) {
      final inset = effectiveStroke / 2.0;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTRB(inset, inset, size.width - inset, size.height - inset),
        Radius.circular(cornerRadius),
      );
      if (animationEffect == 'chase' ||
          animationEffect == 'comet' ||
          animationEffect == 'wave') {
        final path = Path()..addRRect(rrect);
        for (final metric in path.computeMetrics()) {
          final len = metric.length;
          final segLen =
              len *
              switch (animationEffect) {
                'wave' => 0.42,
                'comet' => 0.24,
                _ => 0.16,
              };
          final start = (progress * pulseCount * 1.5 % 1.0) * len;
          final end = start + segLen;
          final sub = end <= len
              ? metric.extractPath(start, end)
              : (metric.extractPath(start, len)
                  ..addPath(metric.extractPath(0, end - len), Offset.zero));
          canvas.drawPath(sub, glowPaint);
          canvas.drawPath(sub, paint);
        }
      } else {
        canvas.drawRRect(rrect, glowPaint);
        canvas.drawRRect(rrect, paint);
      }
    } else {
      final inset = effectiveStroke / 2.0;
      final top = size.height * 0.06;
      final bottom = size.height * 0.94;
      if (animationEffect == 'wave' ||
          animationEffect == 'chase' ||
          animationEffect == 'comet') {
        final span = bottom - top;
        final seg = span * (animationEffect == 'comet' ? 0.35 : 0.25);
        final travel = (progress * pulseCount * 1.4) % 1.0;
        final y0 = top + travel * (span - seg);
        final y1 = y0 + seg;
        for (final x in <double>[inset, size.width - inset]) {
          canvas.drawLine(Offset(x, y0), Offset(x, y1), glowPaint);
          canvas.drawLine(Offset(x, y0), Offset(x, y1), paint);
        }
      } else {
        for (final x in <double>[inset, size.width - inset]) {
          canvas.drawLine(Offset(x, top), Offset(x, bottom), glowPaint);
          canvas.drawLine(Offset(x, top), Offset(x, bottom), paint);
        }
      }
    }

    // Sparkle dots along the edges when sparkle effect is chosen.
    if (animationEffect == 'sparkle') {
      final dotPaint = Paint()
        ..color = (rainbow ? const Color(0xFFFFFFFF) : baseColor).withValues(
          alpha: envelope,
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      for (var i = 0; i < 16; i++) {
        final phase = (progress * pulseCount * 2.0 + i * 0.19) % 1.0;
        final r = math.sin(phase * math.pi) * (effectiveStroke * 0.75);
        if (r <= 0.5) continue;
        final y = size.height * (0.08 + ((i * 37) % 84) / 100.0);
        final x = i.isEven ? effectiveStroke : size.width - effectiveStroke;
        canvas.drawCircle(Offset(x, y), r, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EdgeLightPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.pulseCount != pulseCount ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.spread != spread ||
      oldDelegate.intensity != intensity ||
      oldDelegate.rainbow != rainbow ||
      oldDelegate.roundedFrame != roundedFrame ||
      oldDelegate.animationEffect != animationEffect ||
      oldDelegate.baseColor != baseColor;
}
