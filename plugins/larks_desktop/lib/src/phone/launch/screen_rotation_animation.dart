import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/state.dart';

import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';

import '../../core/motion/android_motion.dart';

/// Android's screen rotation (WM Shell ScreenRotationAnimation with
/// core/res anim screen_rotate_*): larksd freezes the frame shown before the
/// turn and lays the new orientation out at once. The frozen frame covers
/// the new layout until the app in front has drawn it (Android waits for the
/// apps' new buffers), then both turn together from the old orientation:
///
/// * 283 ms for a quarter turn, 383 ms for a half, curve (0.2, 0, 0, 1)
///   (interpolator/screen_rotation);
/// * the frozen frame fades out over the first 116 ms, curve
///   (0.57, 0, 0.71, 0.43) (screen_rotation_alpha_out);
/// * a solid layer over the new layout fades out from 83 ms for 200 ms,
///   curve (0.15, 0.45, 0.33, 1) (screen_rotation_alpha_in, ColorOverlay);
/// * the same colour, a grey at the frozen frame's border luma, fills the
///   corners behind (BackColorSurface); larksd measures it.
class ScreenRotationAnimation extends ConsumerStatefulWidget {
  const ScreenRotationAnimation({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ScreenRotationAnimation> createState() =>
      _ScreenRotationAnimationState();
}

class _ScreenRotationAnimationState
    extends ConsumerState<ScreenRotationAnimation>
    with SingleTickerProviderStateMixin {
  static final Duration _quarter = androidDuration(283);
  static final Duration _half = androidDuration(383);
  static const double _fadeOutMs = 116;
  static const double _overlayDelayMs = 83;
  static const double _overlayMs = 200;

  /// How long the frozen frame waits for the app to draw the new layout.
  static const Duration _drawTimeout = Duration(milliseconds: 2000);

  static const Curve _turn = Cubic(0.2, 0, 0, 1);
  static const Curve _alphaOut = Cubic(0.57, 0, 0.71, 0.43);
  static const Curve _alphaIn = Cubic(0.15, 0.45, 0.33, 1);

  late final AnimationController _controller = AnimationController(vsync: this)
    ..addStatusListener(_finished);
  late final StreamSubscription<LarksShellActionEvent> _actions;
  Ticker? _waiting;
  Duration _waited = Duration.zero;

  int? _textureId;
  int _turns = 0;
  Color _back = const Color(0xFF000000);

  /// The frozen frame waits for the new layout to be drawn.
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    _actions = ref.read(larksBridgeProvider).shellActions.listen((event) {
      final texture = event.textureId;
      if (event.action != LarksShellAction.rotationStarted ||
          texture == null ||
          event.quarterTurns == 0) {
        return;
      }
      final luma = event.backLuma.clamp(0, 255);
      _back = Color.fromARGB(255, luma, luma, luma);
      _start(texture, event.quarterTurns);
    });
  }

  @override
  void dispose() {
    unawaited(_actions.cancel());
    _waiting?.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _start(int texture, int turns) {
    _waiting?.dispose();
    _controller.stop();
    setState(() {
      _textureId = texture;
      _turns = turns;
      _holding = true;
    });
    _controller.duration = turns.abs() == 2 ? _half : _quarter;
    _controller.value = 0;
    _waited = Duration.zero;
    _waiting = createTicker((elapsed) {
      _waited = elapsed;
      if (_drawn() || elapsed >= _drawTimeout) {
        _waiting?.dispose();
        _waiting = null;
        if (!mounted) return;
        setState(() => _holding = false);
        _controller.forward(from: 0);
      }
    })..start();
  }

  /// The app in front has a buffer in the new orientation, or no app is in
  /// front (the shell draws home and the lock screen itself, at once).
  bool _drawn() {
    // The shell's own layers need a frame at the new size first.
    if (_waited < const Duration(milliseconds: 34)) return false;
    final view = MediaQuery.sizeOf(context);
    final window = ref.read(referenceShellProvider).primaryWindow;
    if (window == null) return true;
    final width = window.width;
    final height = window.height;
    if (width <= 0 || height <= 0) return false;
    return (width > height) == (view.width > view.height);
  }

  void _finished(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() => _textureId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texture = _textureId;
    // The tree around the child never changes shape, so the scene keeps its
    // state when a rotation starts or ends.
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final oldSize = _turns.isOdd ? Size(size.height, size.width) : size;
        return AnimatedBuilder(
          animation: _controller,
          child: widget.child,
          builder: (context, child) {
            final active = texture != null;
            final ms =
                _controller.value *
                (_controller.duration ?? _quarter).inMilliseconds;
            final angle = active
                ? _turns *
                      math.pi /
                      2 *
                      (1 - _turn.transform(_controller.value))
                : 0.0;
            final frameAlpha = !active
                ? 0.0
                : _holding
                ? 1.0
                : 1 - _alphaOut.transform((ms / _fadeOutMs).clamp(0.0, 1.0));
            final overlayAlpha = !active
                ? 0.0
                : _holding
                ? 1.0
                : 1 -
                      _alphaIn.transform(
                        ((ms - _overlayDelayMs) / _overlayMs).clamp(0.0, 1.0),
                      );
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: active ? _back : const Color(0x00000000)),
                AbsorbPointer(
                  absorbing: active,
                  child: Transform.rotate(angle: angle, child: child),
                ),
                if (overlayAlpha > 0)
                  IgnorePointer(
                    child: ColoredBox(
                      color: _back.withValues(alpha: overlayAlpha),
                    ),
                  ),
                if (active && frameAlpha > 0)
                  IgnorePointer(
                    child: Center(
                      child: Transform.rotate(
                        angle: angle,
                        child: Opacity(
                          opacity: frameAlpha,
                          child: SizedBox(
                            width: oldSize.width,
                            height: oldSize.height,
                            child: Texture(textureId: texture),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
