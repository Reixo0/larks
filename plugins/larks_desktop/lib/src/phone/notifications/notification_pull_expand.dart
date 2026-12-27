import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/motion.dart';

import '../../core/motion/android_motion.dart' show androidAnimatorScale;
import '../shade/shade_expansion_motion.dart'
    show AospFling, androidDuration, aospFling;

/// Android 16's notification movement (physicalNotificationMovement):
/// ExpandableViewState animates a row's height with
/// PhysicsPropertyAnimator's default spring, the standard spatial material
/// spring (stiffness 380, damping 0.68), as fast as the animator scale
/// makes it. Once it has overshot and turns back it loses its bounce
/// (avoidDoubleOvershoot), and a collapse overshoots at most a quarter of
/// the height it goes to (calculateMaxOvershoot). Measured on the owner's
/// EvolutionX: 22 px past a collapse, 23 past an expand, then a slow return.
class NotificationHeightSpring {
  NotificationHeightSpring._();

  static const double stiffness = 380;
  static const double damping = 0.68;

  static double get _scaledStiffness =>
      stiffness / (androidAnimatorScale * androidAnimatorScale);

  static const Tolerance tolerance = Tolerance(distance: 0.001, velocity: 0.01);

  /// The spring from [from] to [to] (fractions of the height range), its
  /// overshoot limited to [maxOvershoot] (a fraction too) as
  /// SpringForce.limitOvershoot does.
  static SpringDescription describe(
    double from,
    double to, {
    double? maxOvershoot,
  }) {
    var k = _scaledStiffness;
    var zeta = damping;
    final displacement = (from - to).abs();
    if (maxOvershoot != null && maxOvershoot > 0 && displacement > 0) {
      final ratio = maxOvershoot / displacement;
      if (ratio < 1) {
        final ln = math.log(ratio);
        final required = -ln / math.sqrt(math.pi * math.pi + ln * ln);
        if (required >= 1) {
          zeta = 1;
        } else if (required > zeta) {
          // Keep the time of the peak.
          final omegaD = math.sqrt(k) * math.sqrt(1 - zeta * zeta);
          final peak = (math.pi / 2 + math.asin(zeta)) / omegaD;
          final w =
              (math.pi / 2 + math.asin(required)) /
              (peak * math.sqrt(1 - required * required));
          k = w * w;
          zeta = required;
        }
      }
    }
    return SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: k,
      ratio: zeta,
    );
  }

  /// SpringForce.DAMPING_RATIO_NO_BOUNCY at the same stiffness.
  static SpringDescription get settle => SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: _scaledStiffness,
    ratio: 1,
  );
}

/// How far a notification (or a group) has opened, for what lays it out.
///
/// By hand it is a height the finger moves ([ExpandHelper]); a tap plays it
/// over AOSP's ANIMATION_DURATION_STANDARD, the height fast-out-slow-in and
/// the contents' own change linear (StackStateAnimator,
/// ViewTransformationHelper).
class NotificationExpandMotion extends ChangeNotifier {
  NotificationExpandMotion({required this._open});

  bool _open;
  bool _active = false;
  bool _byHand = false;
  bool _opening = false;
  double _pulled = 0;
  double _time = 0;

  /// What it shows at rest, or goes to.
  bool get open => _byHand ? _open : (_active ? _opening : _open);

  /// On the way: both layouts are needed.
  bool get active => _active;
  bool get showsCollapsed => _active || !_open;
  bool get showsExpanded => _active || _open;

  /// The finger moves it, or it settles after the finger.
  bool get byHand => _byHand;

  /// How much taller the expanded layout is, from the last layout.
  double range = 0;

  /// The collapsed height, from the last layout.
  double collapsedExtent = 0;

  /// The contents turn into the expanded layout, else back to the collapsed.
  bool get toExpanded => _byHand || _opening;

  /// How far the contents have turned.
  double get amount =>
      !_byHand ? _time : (range <= 0 ? 0.0 : (_pulled / range).clamp(0.0, 1.0));

  /// 0 collapsed, 1 expanded: the height.
  double get progress {
    if (_byHand) return amount;
    final eased = Curves.fastOutSlowIn.transform(_time);
    return _opening ? eased : 1 - eased;
  }

  /// The height's own fraction while a tap plays it: the spring
  /// ([NotificationHeightSpring]), which may pass 0 or 1.
  double? _height;

  double get grown => _byHand
      ? _pulled.clamp(0.0, range).toDouble()
      : (_height ?? progress) * range;

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }
}

/// A pull of one notification that another gesture drives: the lock
/// screen's drag down (LockscreenShadeTransitionController.handleExpansion).
/// The card it started on grows with the finger, by half its travel
/// (RUBBERBAND_FACTOR_EXPANDABLE); let go, it opens fully if the shade
/// opens (goToLockedShade's expandView) and folds back if it springs back
/// (cancelChildExpansion, 375 ms).
class RemoteNotificationPull extends ChangeNotifier {
  RemoteNotificationPull._();

  static final RemoteNotificationPull instance = RemoteNotificationPull._();

  /// RUBBERBAND_FACTOR_EXPANDABLE.
  static const double rubberband = 0.5;

  /// Which notification: [NotificationPullExpand.pullKey].
  Object? get key => _key;
  Object? _key;

  /// How far the finger has gone.
  double get drag => _drag;
  double _drag = 0;

  /// The finger is still on.
  bool get held => _held;
  bool _held = false;

  /// Let go: whether the shade opens with it.
  bool? get opens => _opens;
  bool? _opens;

  void begin(Object key) {
    _key = key;
    _drag = 0;
    _held = true;
    _opens = null;
    notifyListeners();
  }

  void move(double drag) {
    if (!_held) return;
    _drag = math.max(0, drag);
    notifyListeners();
  }

  void end({required bool opens}) {
    if (!_held) return;
    _held = false;
    _opens = opens;
    notifyListeners();
  }

  void _clear() {
    _key = null;
    _held = false;
    _opens = null;
  }
}

/// Opens and closes a notification: Android's ExpandHelper (a downward pull
/// grows it with the finger, 1:1; let go, it settles open when it grew and
/// the finger was not moving up, else closes again, on FlingAnimationUtils'
/// curve, 0.3 s at most), and taps, through [open].
class NotificationPullExpand extends StatefulWidget {
  const NotificationPullExpand({
    required this.enabled,
    required this.open,
    required this.onOpen,
    required this.builder,
    this.onStart,
    this.pullKey,
    super.key,
  });

  /// Matches [RemoteNotificationPull.key] when a pull from the lock screen
  /// started on this notification.
  final Object? pullKey;

  /// Whether it can be pulled.
  final bool enabled;

  /// What it is to be; a change plays the animation.
  final bool open;

  /// A pull ended: open or closed.
  final ValueChanged<bool> onOpen;
  final VoidCallback? onStart;
  final Widget Function(BuildContext, NotificationExpandMotion) builder;

  @override
  State<NotificationPullExpand> createState() => _NotificationPullExpandState();
}

class _NotificationPullExpandState extends State<NotificationPullExpand>
    with TickerProviderStateMixin {
  late final NotificationExpandMotion _motion = NotificationExpandMotion(
    open: widget.open,
  );
  late final AnimationController _run = AnimationController(vsync: this)
    ..addListener(_onTick);

  /// The height's spring on a tap (the contents keep their timed change).
  late final AnimationController _spring = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
  )..addListener(_onSpring);
  double _springTarget = 0;
  double _springStart = 0;
  bool _springSettling = false;

  void _onSpring() {
    final value = _spring.value;
    _motion._set(() => _motion._height = value);
    // avoidDoubleOvershoot: past the end and turning back, no more bounce.
    if (_springSettling) return;
    final startSign = (_springStart - _springTarget).sign;
    final offset = value - _springTarget;
    final overshooting = offset != 0 && offset.sign != startSign;
    final turningBack = _spring.velocity.sign == startSign;
    if (overshooting && turningBack) {
      _springSettling = true;
      _watchSpring(
        _spring.play(
          SpringSimulation(
            NotificationHeightSpring.settle,
            value,
            _springTarget,
            _spring.velocity,
            tolerance: NotificationHeightSpring.tolerance,
            snapToEnd: true,
          ),
        ),
      );
    }
  }

  /// A tap's animation ends when both its timed contents and its height
  /// spring have (the spring may be replaced on the way: only the run that
  /// finishes counts).
  bool _runDone = false;
  bool _springDone = false;
  int _playing = 0;

  void _watchSpring(TickerFuture future) {
    final playing = _playing;
    future.then((_) {
      if (playing != _playing) return;
      _springDone = true;
      _maybeRest();
    });
  }

  void _maybeRest() {
    if (!_runDone || !_springDone || !mounted) return;
    final open = _motion._opening;
    setState(() => _rest(open));
  }

  /// What the running animation moves.
  void Function(double value)? _follow;

  void _onTick() => _follow?.call(_run.value);

  @override
  void initState() {
    super.initState();
    RemoteNotificationPull.instance.addListener(_remote);
    // The pull may have started before this row was built.
    Future<void>.microtask(() {
      if (mounted) _remote();
    });
  }

  void _remote() {
    final pull = RemoteNotificationPull.instance;
    if (widget.pullKey == null || pull.key != widget.pullKey) return;
    if (pull.held) {
      if (!_motion._active) {
        if (_motion._open) return;
        _run.stop();
        _spring.stop();
        _playing++;
        _follow = null;
        setState(() {
          _motion._set(() {
            _motion
              .._active = true
              .._byHand = true
              .._pulled = 0
              ..range = 0;
          });
        });
        widget.onStart?.call();
      }
      if (!_held) return;
      final limit = _motion.range > 0 ? _motion.range : double.infinity;
      _motion._set(
        () => _motion._pulled = (pull.drag * RemoteNotificationPull.rubberband)
            .clamp(0.0, limit),
      );
      return;
    }
    final opens = pull.opens;
    if (opens == null) return;
    pull._clear();
    if (!_held) return;
    final range = _motion.range;
    final current = _motion._pulled.clamp(0.0, range);
    final target = opens ? range : 0.0;
    if (target == current) {
      _finish(opens);
      return;
    }
    // ANIMATION_DURATION_GO_TO_FULL_SHADE, or the spring back.
    _follow = (value) => _motion._set(
      () => _motion._pulled =
          current + (target - current) * Curves.fastOutSlowIn.transform(value),
    );
    _run
      ..duration = androidDuration(opens ? 448 : 375)
      ..value = 0;
    _run.forward().whenComplete(() {
      if (mounted) _finish(opens);
    });
  }

  @override
  void didUpdateWidget(NotificationPullExpand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_motion._byHand) return;
    if (widget.open != _motion.open) _toggle(widget.open);
  }

  void _toggle(bool open) {
    // Taken back on its way: the rest of the time, the other way.
    final from = _motion._active ? 1 - _motion._time : 0.0;
    final height = _motion._active
        ? (_motion._height ?? _motion.progress)
        : (open ? 0.0 : 1.0);
    final velocity = _motion._active && !_motion._byHand
        ? _spring.velocity
        : 0.0;
    _run.stop();
    _spring.stop();
    _follow = null;
    _motion._set(() {
      _motion
        .._active = true
        .._byHand = false
        .._opening = open
        .._time = from
        .._height = height;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _rest(open);
      return;
    }
    _follow = (value) => _motion._set(() => _motion._time = value);
    _run
      ..duration = androidDuration(360)
      ..value = from;
    final target = open ? 1.0 : 0.0;
    _springTarget = target;
    _springStart = height;
    _springSettling = false;
    final range = _motion.range;
    // calculateMaxOvershoot: a collapse, a quarter of the collapsed height.
    final collapsed = _motion.collapsedExtent;
    final spring = NotificationHeightSpring.describe(
      height,
      target,
      maxOvershoot: !open && range > 0 && collapsed > 0
          ? collapsed / 4 / range
          : null,
    );
    final playing = ++_playing;
    _runDone = false;
    _springDone = false;
    _run.forward().then((_) {
      if (playing != _playing) return;
      _runDone = true;
      _maybeRest();
    });
    _watchSpring(
      _spring.play(
        SpringSimulation(
          spring,
          height,
          target,
          velocity,
          tolerance: NotificationHeightSpring.tolerance,
          snapToEnd: true,
        ),
      ),
    );
  }

  void _rest(bool open) {
    _follow = null;
    _motion._set(() {
      _motion
        .._active = false
        .._byHand = false
        .._open = open
        .._pulled = 0
        .._time = 0
        .._height = null;
    });
  }

  @override
  void dispose() {
    RemoteNotificationPull.instance.removeListener(_remote);
    _run.dispose();
    _spring.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _start(DragStartDetails details) {
    if (_motion._active || _motion._open) return;
    HapticFeedback.lightImpact();
    _run.stop();
    _spring.stop();
    _playing++;
    _follow = null;
    setState(() {
      _motion._set(() {
        _motion
          .._active = true
          .._byHand = true
          .._pulled = 0
          ..range = 0;
      });
    });
    widget.onStart?.call();
  }

  bool get _held => _motion._active && _motion._byHand && _follow == null;

  void _update(DragUpdateDetails details) {
    if (!_held) return;
    final limit = _motion.range > 0 ? _motion.range : double.infinity;
    _motion._set(
      () => _motion._pulled = (_motion._pulled + details.delta.dy).clamp(
        0.0,
        limit,
      ),
    );
  }

  void _end(double velocity) {
    if (!_held) return;
    final range = _motion.range;
    final current = _motion._pulled.clamp(0.0, range);
    final open = range <= 0 || (current > 0 && velocity >= 0);
    final target = open ? range : 0.0;
    if (target == current) {
      _finish(open);
      return;
    }
    final fling = aospFling(
      AospFling.expand,
      distance: target - current,
      velocity: open == velocity >= 0 ? velocity : 0,
      dp: 1,
    );
    _follow = (value) => _motion._set(
      () => _motion._pulled =
          current + (target - current) * fling.curve.transform(value),
    );
    _run
      ..duration = fling.duration
      ..value = 0;
    _run.forward().whenComplete(() {
      if (mounted) _finish(open);
    });
  }

  void _finish(bool open) {
    setState(() => _rest(open));
    widget.onOpen(open);
  }

  @override
  Widget build(BuildContext context) {
    final pulls = _motion._active || (widget.enabled && !_motion._open);
    // Always there, so that the content keeps its place in the tree.
    return RawGestureDetector(
      // Anywhere on the row, not only on its text.
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        if (pulls)
          _PullDownRecognizer:
              GestureRecognizerFactoryWithHandlers<_PullDownRecognizer>(
                _PullDownRecognizer.new,
                (recognizer) => recognizer
                  ..onStart = _start
                  ..onUpdate = _update
                  ..onEnd = ((details) => _end(details.primaryVelocity ?? 0))
                  ..onCancel = (() => _end(0)),
              ),
      },
      child: widget.builder(context, _motion),
    );
  }
}

/// A vertical drag that only starts downward, so the list still scrolls up
/// from a row. It starts a pixel before the drags around it, so that a row
/// always takes its pull before the shade does.
class _PullDownRecognizer extends VerticalDragGestureRecognizer {
  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      globalDistanceMoved >
      computeHitSlop(pointerDeviceKind, gestureSettings) - 1;
}

/// Plays [NotificationHeightSpring] on [controller] from its value to
/// [target], losing its bounce once it has overshot and turns back
/// (avoidDoubleOvershoot). Completes when it rests; never if stopped.
Future<void> playNotificationSpring(
  AnimationController controller,
  double target, {
  double velocity = 0,
}) {
  final done = Completer<void>();
  final start = controller.value;
  final startSign = (start - target).sign;
  var settling = false;
  void watch(TickerFuture future) {
    future.then((_) {
      if (!done.isCompleted) done.complete();
    });
  }

  void onTick() {
    if (settling) return;
    final offset = controller.value - target;
    final overshooting = offset != 0 && offset.sign != startSign;
    if (overshooting && controller.velocity.sign == startSign) {
      settling = true;
      watch(
        controller.play(
          SpringSimulation(
            NotificationHeightSpring.settle,
            controller.value,
            target,
            controller.velocity,
            tolerance: NotificationHeightSpring.tolerance,
            snapToEnd: true,
          ),
        ),
      );
    }
  }

  controller.addListener(onTick);
  watch(
    controller.play(
      SpringSimulation(
        NotificationHeightSpring.describe(start, target),
        start,
        target,
        velocity,
        tolerance: NotificationHeightSpring.tolerance,
        snapToEnd: true,
      ),
    ),
  );
  return done.future.whenComplete(() => controller.removeListener(onTick));
}
