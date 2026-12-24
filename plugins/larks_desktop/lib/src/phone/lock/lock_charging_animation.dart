part of 'lock_screen_layer.dart';

/// How long the animation plays on the always-on display, its fade out at the
/// end included. The panel then keeps the still picture without it: it cannot
/// keep one that moves. larksd's LIVE_LIMIT is a little longer.
const Duration kAmbientChargingRun = Duration(milliseconds: 8800);
const Duration _ambientChargingFade = Duration(milliseconds: 1000);

/// What is left of the animation's run on the always-on display that entered
/// at [since].
Duration ambientChargingLeft(DateTime? since, DateTime now) {
  if (since == null) return Duration.zero;
  final left = kAmbientChargingRun - now.difference(since);
  if (left.isNegative) return Duration.zero;
  // A clock set back does not make it longer.
  return left > kAmbientChargingRun ? kAmbientChargingRun : left;
}

/// EvolutionX's ChargingAnimationView (styles 0..7): visual charging effects
/// on the lock screen and/or AOD.
///
/// The ticker runs only while the phone is charging, the setting is enabled,
/// and the current mode (lock screen vs AOD) allows it.
class _LockChargingAnimation extends ConsumerStatefulWidget {
  const _LockChargingAnimation({required this.ambient});

  final bool ambient;

  @override
  ConsumerState<_LockChargingAnimation> createState() =>
      _LockChargingAnimationState();
}

class _LockChargingAnimationState extends ConsumerState<_LockChargingAnimation>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  double _elapsed = 0.0;
  Duration? _lastTick;
  bool _active = false;

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  void _syncTicker(bool shouldRun) {
    if (shouldRun == _active) return;
    _active = shouldRun;
    if (shouldRun) {
      _lastTick = null;
      _ticker ??= createTicker(_onTick);
      if (!_ticker!.isActive) {
        _ticker!.start();
      }
    } else {
      _ticker?.stop();
      _lastTick = null;
    }
  }

  void _onTick(Duration elapsed) {
    final prev = _lastTick;
    _lastTick = elapsed;
    if (prev == null) return;
    final dt = (elapsed - prev).inMicroseconds / 1e6;
    if (dt <= 0 || dt > 0.25) return;
    setState(() {
      _elapsed += dt;
    });
  }

  @override
  Widget build(BuildContext context) {
    final charging = ref.watch(batteryProvider.select((b) => b.charging));
    final ls = ref.watch(shellSettingsProvider.select((s) => s.lockScreen));
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    var opacity = 1.0;
    if (widget.ambient) {
      final bridge = ref.read(larksBridgeProvider);
      if (!bridge.ambientDisplayPulse) {
        final left = ambientChargingLeft(
          bridge.ambientDisplayLiveSince,
          DateTime.now(),
        );
        opacity = (left.inMilliseconds / _ambientChargingFade.inMilliseconds)
            .clamp(0.0, 1.0);
      }
    }
    final visible =
        charging &&
        ls.chargingAnimation &&
        !disableAnimations &&
        opacity > 0.0 &&
        (widget.ambient ? ls.chargingShowOnAod : ls.chargingShowOnLockscreen);

    _syncTicker(visible);

    if (!visible) {
      return const SizedBox.shrink();
    }

    final scheme = phoneSchemeOf(context);
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _ChargingAnimationPainter(
            time: _elapsed,
            style: ls.chargingAnimationStyle,
            colorMode: ls.chargingColorMode,
            rippleOpacity: ls.chargingRippleOpacity / 100.0 * opacity,
            glowIntensity: ls.chargingGlowIntensity / 100.0 * opacity,
            arcCount: ls.chargingArcCount,
            accentColor: scheme.primary,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _ChargingAnimationPainter extends CustomPainter {
  const _ChargingAnimationPainter({
    required this.time,
    required this.style,
    required this.colorMode,
    required this.rippleOpacity,
    required this.glowIntensity,
    required this.arcCount,
    required this.accentColor,
  });

  /// Material Green 500 (-11751600 in EvolutionX ChargingAnimationView).
  static const Color _defaultGreen = Color(0xFF4CAF50);

  final double time;
  final int style;
  final int colorMode;
  final double rippleOpacity;
  final double glowIntensity;
  final int arcCount;
  final Color accentColor;

  Color _color([double hueOffset = 0.0]) {
    if (colorMode == 1) return accentColor;
    if (colorMode == 2) {
      final hue = ((time * 48.0) + hueOffset) % 360.0;
      return HSVColor.fromAHSV(1.0, hue, 0.8, 0.9).toColor();
    }
    return _defaultGreen;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (style) {
      case 0:
        _paintBubbleStream(canvas, size);
      case 1:
        _paintNeonGlowSpray(canvas, size);
      case 2:
        _paintBeamEffects(canvas, size);
      case 3:
        _paintPlasmaEffect(canvas, size);
      case 4:
        _paintQuantumSparks(canvas, size);
      case 5:
        _paintNebulaDiffusion(canvas, size);
      case 6:
        _paintDigitalMatrix(canvas, size);
      case 7:
        _paintGeoflow(canvas, size);
      default:
        _paintPlasmaEffect(canvas, size);
    }
  }

  /// Style 3 (default): Plasma effect — 5 soft radial-gradient orbs drifting
  /// gently across the screen with sinusoidal radius pulsing.
  void _paintPlasmaEffect(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final baseRadius = math.min(w, h) * 0.14;
    for (var i = 0; i < 5; i++) {
      final seed = i * 1.256637 + 0.4;
      final phase = time * (0.55 + i * 0.11) + seed * 2.1;
      final xFrac =
          0.5 + 0.34 * math.sin(time * (0.28 + i * 0.07) + seed * 3.1);
      final yFrac =
          0.18 +
          0.68 * (0.5 + 0.5 * math.cos(time * (0.22 + i * 0.05) + seed * 1.7));
      final cx = w * xFrac;
      final cy = h * yFrac;
      final radius =
          baseRadius * (0.72 + (i % 3) * 0.18) * (1.0 + 0.2 * math.sin(phase));
      final heightFade = 1.0 - (((h - cy) / h).clamp(0.0, 1.0) * 0.45);
      final alpha = (glowIntensity * 0.62 * heightFade).clamp(0.0, 1.0);
      final c = _color(i * 72.0);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            c.withValues(alpha: alpha),
            c.withValues(alpha: alpha * 0.45),
            c.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: radius));
      canvas.drawCircle(Offset(cx, cy), radius, paint);
    }
  }

  /// Style 0: Bubble Stream — rising glowing bubbles with horizontal wobble.
  void _paintBubbleStream(Canvas canvas, Size size) {
    final count = 18 + arcCount * 3;
    for (var i = 0; i < count; i++) {
      final speed = 0.14 + (i % 5) * 0.035;
      final progress = (time * speed + i * 0.137) % 1.0;
      final y = size.height * (1.05 - progress * 1.15);
      final baseX = size.width * (0.12 + ((i * 37) % 76) / 100.0);
      final wobble = math.sin(time * 2.4 + i * 1.9) * 16.0;
      final x = baseX + wobble;
      final r = 5.0 + (i % 4) * 4.5;
      final lifeAlpha = math.sin(progress * math.pi).clamp(0.0, 1.0);
      final alpha = (glowIntensity * 0.7 * lifeAlpha).clamp(0.0, 1.0);
      final c = _color(i * 22.0);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            c.withValues(alpha: alpha),
            c.withValues(alpha: alpha * 0.3),
            c.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: Offset(x, y), radius: r * 1.8));
      canvas.drawCircle(Offset(x, y), r * 1.8, paint);
    }
  }

  /// Style 1: Neon glow spray — bottom radial arcs + rising neon sparks.
  void _paintNeonGlowSpray(Canvas canvas, Size size) {
    final origin = Offset(size.width * 0.5, size.height);
    final maxR = size.height * 0.42;
    for (var i = 0; i < arcCount; i++) {
      final t = (time * 0.45 + i / arcCount) % 1.0;
      final r = maxR * (0.2 + 0.8 * t);
      final a = ((1.0 - t) * rippleOpacity * 0.75).clamp(0.0, 1.0);
      final c = _color(i * 45.0);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0 + (1.0 - t) * 4.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
        ..color = c.withValues(alpha: a);
      canvas.drawArc(
        Rect.fromCircle(center: origin, radius: r),
        math.pi,
        math.pi,
        false,
        paint,
      );
    }
    for (var i = 0; i < 20; i++) {
      final t = (time * (0.4 + (i % 4) * 0.12) + i * 0.19) % 1.0;
      final angle = -math.pi * (0.15 + ((i * 29) % 70) / 100.0);
      final dist = t * size.height * 0.48;
      final p = Offset(
        origin.dx + math.cos(angle) * dist * 0.7,
        origin.dy + math.sin(angle) * dist,
      );
      final a = ((1.0 - t) * glowIntensity * 0.85).clamp(0.0, 1.0);
      final paint = Paint()
        ..color = _color(i * 18.0).withValues(alpha: a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawCircle(p, 2.5 + (i % 3) * 1.2, paint);
    }
  }

  /// Style 2: Beam effects — rising vertical luminous trails.
  void _paintBeamEffects(Canvas canvas, Size size) {
    final count = 10 + arcCount * 2;
    for (var i = 0; i < count; i++) {
      final t = (time * (0.45 + (i % 4) * 0.12) + i * 0.17) % 1.0;
      final x = size.width * (0.08 + ((i * 53) % 84) / 100.0);
      final headY = size.height * (1.0 - t * 1.1);
      final tailLen = size.height * 0.14;
      final a = (math.sin(t * math.pi) * glowIntensity * 0.8).clamp(0.0, 1.0);
      final c = _color(i * 25.0);
      final paint = Paint()
        ..strokeWidth = 2.5 + (i % 3) * 1.2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            c.withValues(alpha: a),
            c.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTRB(x - 4, headY, x + 4, headY + tailLen));
      canvas.drawLine(Offset(x, headY), Offset(x, headY + tailLen), paint);
    }
  }

  /// Style 4: Quantum Sparks — expanding energy rings + fast upward sparks.
  void _paintQuantumSparks(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.82;
    for (var i = 0; i < arcCount; i++) {
      final t = (time * 0.6 + i / arcCount) % 1.0;
      final r = size.width * 0.45 * t;
      final a = ((1.0 - t) * rippleOpacity * 0.7).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = _color(i * 50.0).withValues(alpha: a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    for (var i = 0; i < 24; i++) {
      final t = (time * (0.55 + (i % 5) * 0.1) + i * 0.11) % 1.0;
      final angle = (i / 24.0) * math.pi * 2.0 + time * 0.5;
      final dist = t * size.width * 0.55;
      final x = cx + math.cos(angle) * dist;
      final y = cy + math.sin(angle) * dist - t * size.height * 0.25;
      final a = ((1.0 - t) * glowIntensity * 0.9).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(x, y),
        2.2 + (i % 3),
        Paint()
          ..color = _color(i * 15.0).withValues(alpha: a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
  }

  /// Style 5: Nebula Diffusion — broad soft overlapping radial clouds.
  void _paintNebulaDiffusion(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rBase = math.min(w, h) * 0.36;
    for (var i = 0; i < 4; i++) {
      final cx = w * (0.5 + 0.32 * math.sin(time * (0.2 + i * 0.06) + i * 1.7));
      final cy =
          h * (0.45 + 0.3 * math.cos(time * (0.18 + i * 0.05) + i * 2.3));
      final r = rBase * (0.85 + 0.25 * math.sin(time * 0.4 + i));
      final a = (glowIntensity * 0.36).clamp(0.0, 1.0);
      final c = _color(i * 90.0);
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              c.withValues(alpha: a),
              c.withValues(alpha: a * 0.4),
              c.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r)),
      );
    }
  }

  /// Style 6: Digital Matrix — falling glowing vertical columns of segments.
  void _paintDigitalMatrix(Canvas canvas, Size size) {
    const cols = 14;
    final colW = size.width / cols;
    for (var i = 0; i < cols; i++) {
      final speed = 0.28 + (i % 5) * 0.07;
      final t = (time * speed + i * 0.21) % 1.0;
      final x = colW * (i + 0.5);
      final headY = size.height * t;
      for (var s = 0; s < 6; s++) {
        final y = headY - s * 18.0;
        if (y < 0 || y > size.height) continue;
        final fade = (1.0 - s / 6.0) * glowIntensity * 0.75;
        final c = _color(i * 20.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x, y), width: 6, height: 10),
            const Radius.circular(2),
          ),
          Paint()..color = c.withValues(alpha: fade.clamp(0.0, 1.0)),
        );
      }
    }
  }

  /// Style 7: Geoflow — rising rotating geometric outlines.
  void _paintGeoflow(Canvas canvas, Size size) {
    final count = 8 + arcCount;
    for (var i = 0; i < count; i++) {
      final t = (time * (0.16 + (i % 3) * 0.05) + i / count) % 1.0;
      final x = size.width * (0.15 + ((i * 43) % 70) / 100.0);
      final y = size.height * (1.05 - t * 1.15);
      final r = 14.0 + (i % 3) * 8.0;
      final sides = 3 + (i % 4);
      final rot = time * (0.8 + (i % 3) * 0.3) + i;
      final a = (math.sin(t * math.pi) * glowIntensity * 0.65).clamp(0.0, 1.0);
      final path = Path();
      for (var k = 0; k < sides; k++) {
        final ang = rot + (k / sides) * math.pi * 2.0;
        final px = x + math.cos(ang) * r;
        final py = y + math.sin(ang) * r;
        if (k == 0) {
          path.moveTo(px, py);
        } else {
          path.lineTo(px, py);
        }
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = _color(i * 35.0).withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChargingAnimationPainter oldDelegate) =>
      oldDelegate.time != time ||
      oldDelegate.style != style ||
      oldDelegate.colorMode != colorMode ||
      oldDelegate.rippleOpacity != rippleOpacity ||
      oldDelegate.glowIntensity != glowIntensity ||
      oldDelegate.arcCount != arcCount ||
      oldDelegate.accentColor != accentColor;
}
