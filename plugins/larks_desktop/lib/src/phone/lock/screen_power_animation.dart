import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../core/motion/android_motion.dart';
import '../scene/display_cutout_layer.dart'
    show phoneQuarterTurns, turnedPanelRect;

/// Plays EvolutionX's screen-off and AOSP's screen-on animations around the
/// mobile shell when Always-On Display is off:
/// - **Default (`SCREEN_OFF_FADE`)**: `ColorFade.MODE_FADE` — smooth fade to
///   black (`COLOR_FADE_OFF_ANIMATION_DURATION_MILLIS = 400 ms`, scaled by
///   [androidDuration] to 300 ms, `AccelerateDecelerateInterpolator`).
/// - **CRT (`SCREEN_OFF_CRT`)**: EvolutionX `ElectronBeam.MODE_COOL_DOWN` —
///   first half (`drawVStretch`): collapses vertically (`1 - a`) while widening
///   horizontally (`1 + a`) with an additive white flash (`a = scurve(s, 8)`);
///   second half (`drawHStretch`): thin horizontal white line shrinking from
///   `2 * width` inward to a dot at center (`c = 1 - 0.75 * a`).
/// - **Scale (`SCREEN_OFF_SCALE`)**: EvolutionX `ElectronBeam.MODE_SCALE_DOWN`
///   — `s = scurve(level, 8)` scaling and dimming into screen center.
/// - **Screen on**: AOSP `LightRevealScrim` (`PowerButtonReveal`) sweeping
///   radially open from the power button edge.
///
/// The widget tree around [child] stays structurally identical across all
/// modes (no reparenting), so the lock screen and its notifications never
/// remount or flash when an animation starts or finishes.
class ScreenPowerAnimation extends ConsumerStatefulWidget {
  const ScreenPowerAnimation({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ScreenPowerAnimation> createState() =>
      _ScreenPowerAnimationState();
}

enum _PowerAnimMode { idle, offFade, offCrt, offScale, dark, wake }

class _ScreenPowerAnimationState extends ConsumerState<ScreenPowerAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  StreamSubscription<bool>? _subscription;
  _PowerAnimMode _mode = _PowerAnimMode.idle;
  int? _frozenTextureId;
  bool _wakeFromFingerprint = false;
  Offset _fingerprintOrigin = const Offset(0.5, 0.753);

  // EvolutionX DisplayPowerController.COLOR_FADE_OFF_ANIMATION_DURATION_MILLIS = 400
  // (scaled by androidDuration 0.75x -> 300 ms); DOZING -> LOCKSCREEN = 500 ms.
  static const int _offDurationMs = 400;
  static const int _wakeDurationMs = 500;

  // Power button Y on NX809J right edge (physical_power_button_center_screen_location_y
  // = 620 px / 2688 px).
  static const double _powerButtonYFraction = 620 / 2688;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: androidDuration(_offDurationMs),
    )..addStatusListener(_onStatus);
    final bridge = ref.read(larksBridgeProvider);
    _subscription = bridge.screenPowerOff.listen(_onScreenPowerChanged);
    if (bridge.screenPowerOffActive) {
      _mode = _PowerAnimMode.dark;
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _mode == _PowerAnimMode.wake) {
      setState(() => _mode = _PowerAnimMode.idle);
    }
  }

  void _onScreenPowerChanged(bool turningOff) {
    if (!mounted) return;
    if (turningOff) {
      final style = ref.read(
        shellSettingsProvider.select((s) => s.animations.screenOffAnimation),
      );
      final mode = switch (style) {
        ScreenOffAnimation.defaultStyle => _PowerAnimMode.offFade,
        ScreenOffAnimation.crt => _PowerAnimMode.offCrt,
        ScreenOffAnimation.scale => _PowerAnimMode.offScale,
      };
      final frozenTexture = ref
          .read(larksBridgeProvider)
          .screenPowerOffTextureId;
      setState(() {
        _mode = mode;
        _frozenTextureId = frozenTexture;
      });
      final frames = _FrameGaps(_controller);
      _controller.duration = androidDuration(_offDurationMs);
      _controller.forward(from: 0.0)
        ..whenCompleteOrCancel(frames.done)
        ..then((_) async {
          if (!mounted || _mode != mode) return;
          setState(() {
            _mode = _PowerAnimMode.dark;
            _frozenTextureId = null;
          });
          // Wait two frames so the pure-black frame is scanned out before
          // larksd locks and cuts panel power.
          await SchedulerBinding.instance.endOfFrame;
          await SchedulerBinding.instance.endOfFrame;
          final bridge = ref.read(larksBridgeProvider);
          if (mounted &&
              _mode == _PowerAnimMode.dark &&
              bridge.screenPowerOffActive) {
            bridge.ambientDisplayReady();
          }
        });
    } else {
      final start = _mode == _PowerAnimMode.dark
          ? 0.0
          : (1.0 - _controller.value).clamp(0.0, 1.0);
      final auth = ref.read(authenticationProvider);
      final fp = ref.read(fingerprintSceneProvider);
      final fromFp = auth.unlockedByFingerprint || fp.black || fp.reveal;
      setState(() {
        _mode = _PowerAnimMode.wake;
        _frozenTextureId = null;
        _wakeFromFingerprint = fromFp;
        _fingerprintOrigin =
            auth.fingerprintSensor?.center ?? const Offset(0.5, 0.753);
      });
      _controller
        ..duration = androidDuration(_wakeDurationMs)
        ..forward(from: start);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthenticationState>(authenticationProvider, (previous, next) {
      if ((previous?.locked ?? false) &&
          !next.locked &&
          next.unlockedByFingerprint &&
          (_mode == _PowerAnimMode.wake || _mode == _PowerAnimMode.dark)) {
        setState(() {
          _wakeFromFingerprint = true;
          _fingerprintOrigin =
              (next.fingerprintSensor ?? previous?.fingerprintSensor)?.center ??
              const Offset(0.5, 0.753);
        });
      }
    });
    // Keep the exact same widget hierarchy around widget.child in every mode
    // so Flutter never unmounts/remounts the shell or lock-screen notifications.
    // When larksd provides a frozen GPU texture for screen-off, hide the live
    // shell (Opacity 0 skips painting children) and transform only that single
    // flat Texture quad — matching Android's ElectronBeam screenshot quad.
    // Android's ColorFade keeps its surface in the panel's natural
    // orientation (NaturalSurfaceLayout): over a landscape app the beam still
    // collapses along the panel's upright axes. The phone's panel is upright.
    final viewSize = MediaQuery.sizeOf(context);
    final turned = viewSize.width > viewSize.height;
    final fingerprint = turnedPanelRect(
      Rect.fromCenter(center: _fingerprintOrigin, width: 0, height: 0),
      phoneQuarterTurns(ref),
    ).center;
    return ColoredBox(
      color: const Color(0xFF000000),
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final rawT = _controller.value.clamp(0.0, 1.0);
          final frozenTexture = _frozenTextureId;
          final useFrozen =
              frozenTexture != null &&
              (_mode == _PowerAnimMode.offFade ||
                  _mode == _PowerAnimMode.offCrt ||
                  _mode == _PowerAnimMode.offScale);
          var scaleX = 1.0;
          var scaleY = 1.0;
          var contentVisible = true;
          var dimAlpha = 0.0;
          Widget? overlay;

          switch (_mode) {
            case _PowerAnimMode.idle:
              break;
            case _PowerAnimMode.dark:
              contentVisible = false;
              overlay = const ColoredBox(color: Color(0xFF000000));
            case _PowerAnimMode.offFade:
              // ColorFade.MODE_FADE: ObjectAnimator default AccelerateDecelerate
              // over 1.0 -> 0.0, drawing black scrim at (1.0 - level).
              dimAlpha = _accelerateDecelerate(rawT).clamp(0.0, 1.0);
            case _PowerAnimMode.offScale:
              // ElectronBeam.drawScaled(level): s = scurve(level, 8.0),
              // quad shrinks and dims by s (black scrim at 1 - s avoids saveLayer).
              final level = 1.0 - _accelerateDecelerate(rawT);
              final s = _scurve(level, 8.0).clamp(0.0, 1.0);
              scaleX = math.max(0.002, s);
              scaleY = math.max(0.002, s);
              dimAlpha = (1.0 - s).clamp(0.0, 1.0);
            case _PowerAnimMode.offCrt:
              // ElectronBeam.MODE_COOL_DOWN:
              // level goes 1.0 -> 0.0 (AccelerateDecelerate).
              // First half (level >= 0.5): drawVStretch — widens to 2x while
              // collapsing vertically to 0, plus white highlight.
              // Second half (level < 0.5): drawHStretch — thin white line
              // shrinking horizontally from 2x width to 0, dimming to 0.25.
              final level = 1.0 - _accelerateDecelerate(rawT);
              final physPx = 1.0 / MediaQuery.devicePixelRatioOf(context);
              if (level >= 0.5) {
                final stretch = (1.0 - (level - 0.5) / 0.5).clamp(0.0, 1.0);
                final ar = _scurve(stretch, 7.5).clamp(0.0, 1.0);
                final ag = _scurve(stretch, 8.0).clamp(0.0, 1.0);
                final ab = _scurve(stretch, 8.5).clamp(0.0, 1.0);
                scaleX = 1.0 + ag;
                scaleY = (1.0 - ag).clamp(0.002, 1.0);
                if (ab > 0.01) {
                  overlay = CustomPaint(
                    painter: _CrtVFlashPainter(
                      ar: ar,
                      ag: ag,
                      ab: ab,
                      lineHeight: physPx,
                    ),
                  );
                }
              } else {
                contentVisible = false;
                final stretch = (1.0 - level / 0.5).clamp(0.0, 1.0);
                if (stretch < 1.0) {
                  final ag = _scurve(stretch, 8.0).clamp(0.0, 1.0);
                  final brightness = (1.0 - ag * 0.75).clamp(0.0, 1.0);
                  overlay = CustomPaint(
                    painter: _CrtHLinePainter(
                      widthFactor: 2.0 * (1.0 - ag),
                      brightness: brightness,
                      lineHeight: physPx,
                    ),
                  );
                }
              }
            case _PowerAnimMode.wake:
              overlay = CustomPaint(
                painter: _wakeFromFingerprint
                    ? _PowerButtonRevealPainter(
                        revealAmount: rawT,
                        powerButtonYFraction: fingerprint.dy,
                        centerXFraction: fingerprint.dx,
                      )
                    : _PowerButtonRevealPainter(
                        revealAmount: rawT,
                        powerButtonYFraction: _powerButtonYFraction,
                      ),
              );
          }

          if (turned) {
            (scaleX, scaleY) = (scaleY, scaleX);
            if (_mode == _PowerAnimMode.offCrt && overlay != null) {
              overlay = RotatedBox(quarterTurns: 1, child: overlay);
            }
          }
          final liveVisible = contentVisible && !useFrozen;
          return Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: liveVisible ? 1.0 : 0.0,
                child: Transform(
                  alignment: Alignment.center,
                  transform: liveVisible && (scaleX != 1.0 || scaleY != 1.0)
                      ? Matrix4.diagonal3Values(scaleX, scaleY, 1.0)
                      : Matrix4.identity(),
                  child: child,
                ),
              ),
              if (useFrozen && contentVisible)
                IgnorePointer(
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.diagonal3Values(scaleX, scaleY, 1.0),
                    child: Texture(textureId: frozenTexture),
                  ),
                ),
              if (dimAlpha > 0.0)
                IgnorePointer(
                  child: ColoredBox(color: Color.fromRGBO(0, 0, 0, dimAlpha)),
                ),
              if (overlay != null) IgnorePointer(child: overlay),
            ],
          );
        },
      ),
    );
  }

  /// Android's `AccelerateDecelerateInterpolator`: `cos((t + 1) * pi) / 2 + 0.5`.
  static double _accelerateDecelerate(double t) =>
      math.cos((t + 1.0) * math.pi) * 0.5 + 0.5;

  /// Android `ElectronBeam.scurve(value, s)`.
  static double _scurve(double value, double s) {
    final x = value - 0.5;
    final y = _sigmoid(x, s) - 0.5;
    final v = _sigmoid(0.5, s) - 0.5;
    return y / (2.0 * v) + 0.5;
  }

  static double _sigmoid(double x, double s) => 1.0 / (1.0 + math.exp(-x * s));
}

/// Additive R, G, B phosphor planes (scurve 7.5 / 8.0 / 8.5) and white
/// highlight drawn over the vertically collapsing CRT quad
/// (`ElectronBeam.drawVStretch` with `GL_ONE, GL_ONE`).
class _CrtVFlashPainter extends CustomPainter {
  const _CrtVFlashPainter({
    required this.ar,
    required this.ag,
    required this.ab,
    required this.lineHeight,
  });

  final double ar;
  final double ag;
  final double ab;
  final double lineHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    void plane(double a, Color color) {
      if (a <= 0.005) return;
      final rect = Rect.fromCenter(
        center: center,
        width: size.width * (1.0 + a),
        height: math.max(lineHeight, size.height * (1.0 - a)),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = color
          ..blendMode = BlendMode.plus,
      );
    }

    plane(ar, Color.fromRGBO(255, 0, 0, ag));
    plane(ag, Color.fromRGBO(0, 255, 0, ag));
    plane(ab, Color.fromRGBO(0, 0, 255, ag));
  }

  @override
  bool shouldRepaint(_CrtVFlashPainter oldDelegate) =>
      oldDelegate.ar != ar ||
      oldDelegate.ag != ag ||
      oldDelegate.ab != ab ||
      oldDelegate.lineHeight != lineHeight;
}

/// Thin horizontal white electron beam shrinking inward to a center dot
/// (`ElectronBeam.drawHStretch`: `setHStretchQuad(ag)` -> width `2*W*(1-ag)`,
/// 1 physical px height, color `1 - 0.75 * ag`).
class _CrtHLinePainter extends CustomPainter {
  const _CrtHLinePainter({
    required this.widthFactor,
    required this.brightness,
    required this.lineHeight,
  });

  final double widthFactor;
  final double brightness;
  final double lineHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * widthFactor;
    if (w <= 0.5) return;
    final rect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.5),
      width: w,
      height: lineHeight,
    );
    final c = (brightness * 255.0).round().clamp(0, 255);
    canvas.drawRect(rect, Paint()..color = Color.fromARGB(255, c, c, c));
  }

  @override
  bool shouldRepaint(_CrtHLinePainter oldDelegate) =>
      oldDelegate.widthFactor != widthFactor ||
      oldDelegate.brightness != brightness ||
      oldDelegate.lineHeight != lineHeight;
}

/// Exact AOSP `PowerButtonReveal` + `LightRevealScrim` math
/// (`com.android.systemui.statusbar.PowerButtonReveal` & `LightRevealScrim`).
class _PowerButtonRevealPainter extends CustomPainter {
  const _PowerButtonRevealPainter({
    required this.revealAmount,
    required this.powerButtonYFraction,
    this.centerXFraction = 1.05,
  });

  final double revealAmount;
  final double powerButtonYFraction;
  final double centerXFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final f = revealAmount.clamp(0.0, 1.0);
    if (f <= 0.0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF000000),
      );
      return;
    }
    if (f >= 1.0) return;

    final interp = AndroidInterpolators.fastOutSlowInReverse.transform(f);
    final endAlpha = (1.0 - 2.0 * math.max(0.0, interp - 0.5)).clamp(0.0, 1.0);
    if (endAlpha <= 0.0) return;

    final w = size.width;
    final h = size.height;
    final cx = w * centerXFraction;
    final cy = h * powerButtonYFraction;
    final rx = w * 1.25 * interp;
    final ry = h * interp;

    if (rx <= 0.5 || ry <= 0.5) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF000000),
      );
      return;
    }

    final matrix = Matrix4.identity()
      ..translateByDouble(cx, cy, 0.0, 1.0)
      ..scaleByDouble(rx, ry, 1.0, 1.0);
    final shader = ui.Gradient.radial(
      Offset.zero,
      1.0,
      <Color>[const Color(0x00000000), Color.fromRGBO(0, 0, 0, endAlpha)],
      const <double>[0.0, 1.0],
      TileMode.clamp,
      matrix.storage,
    );
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_PowerButtonRevealPainter oldDelegate) =>
      oldDelegate.revealAmount != revealAmount ||
      oldDelegate.powerButtonYFraction != powerButtonYFraction ||
      oldDelegate.centerXFraction != centerXFraction;
}

/// Notes in the log when an animation stalled: how many frames it had, and
/// the longest wait between two.
class _FrameGaps {
  _FrameGaps(this._animation) {
    _animation.addListener(_frame);
  }

  final Animation<double> _animation;
  final Stopwatch _clock = Stopwatch()..start();
  int _frames = 0;
  int _last = 0;
  int _longest = 0;

  void _frame() {
    final now = _clock.elapsedMilliseconds;
    _longest = math.max(_longest, now - _last);
    _last = now;
    _frames++;
  }

  void done() {
    _animation.removeListener(_frame);
    if (_longest < 50) return;
    debugPrint(
      'screen-off animation stalled: $_frames frames in '
      '${_clock.elapsedMilliseconds} ms, longest wait $_longest ms',
    );
  }
}
