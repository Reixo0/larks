import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show lerpDouble;

import 'package:larks_flutter_sdk/system_services.dart' show Haptic;
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../notifications/notification_banner.dart'
    show PixelNotificationMetrics, SwipeContentAlpha;
import '../notifications/notification_pull_expand.dart'
    show playNotificationSpring;
import 'notification_shade_list.dart';
import 'slider_haptics.dart' show hapticFeel;
import 'shade_expansion_motion.dart' show androidAnimatorScale, androidDuration;

enum _MagneticState { idle, pulling, detached }

final Stopwatch _pullClock = Stopwatch()..start();
int _pullLastMs = -60;

/// MagneticNotificationRowManagerImpl.playPullHaptics: while a row is
/// pulled towards detaching, DRAG_INDICATOR_CONTINUOUS (PRIMITIVE_LOW_TICK
/// at 0.3) at most every 60 ms, scaled by how far the row has come (0.2 for a
/// dismissible row, 0.4 for an undismissable row, times its share of the
/// detach threshold to the 1.27, perception compensated). The swiped row moves
/// half the finger's distance.
void _pullHaptics(double rawDx, {required bool clearable}) {
  final now = _pullClock.elapsedMilliseconds;
  if (now - _pullLastMs < 60) return;
  _pullLastMs = now;
  final normalized =
      (0.5 * rawDx).abs() / MagneticNotificationSwipeManager.detachThresholdDp;
  final scale = (clearable ? 0.2 : 0.4) * math.pow(normalized, 1.27);
  final compensated = math.min(math.pow(scale, 1 / 0.89).toDouble(), 1.0);
  Haptic.dragTexture.play(scale: hapticFeel(0.3 * compensated));
}

/// MagneticNotificationRowManagerImpl.DirectionEstimator: 10-sample
/// cosine-weighted estimator (`0.55 - 0.45 cos((i+1)π/10)`) used at detach to
/// determine the swipe direction for fling-back checks.
class _DirectionEstimator {
  static final Float64List _kernel = Float64List.fromList(<double>[
    for (var i = 0; i < 10; i++)
      0.55 - 0.45 * math.cos(((i + 1) / 10.0) * math.pi),
  ]);

  final Float64List _buffer = Float64List(10);
  int _head = 0;
  bool _accepting = true;

  void record(double translation) {
    if (!_accepting) return;
    _buffer[_head] = translation;
    _head = (_head + 1) % 10;
  }

  double estimate() {
    _accepting = false;
    var sum = 0.0;
    for (var i = 0; i < 10; i++) {
      sum += _buffer[(_head + i) % 10] * _kernel[i];
    }
    return sum == 0 ? 0 : sum.sign;
  }

  void reset() {
    _buffer.fillRange(0, _buffer.length, 0);
    _head = 0;
    _accepting = true;
  }
}

class _RowMagneticState {
  _RowMagneticState(TickerProvider vsync, VoidCallback onTick)
    : catchup = AnimationController.unbounded(vsync: vsync, value: 0),
      neighborFollow = AnimationController.unbounded(vsync: vsync, value: 1),
      topRound = AnimationController(vsync: vsync, value: 0),
      bottomRound = AnimationController(vsync: vsync, value: 0) {
    catchup.addListener(onTick);
    neighborFollow.addListener(onTick);
    topRound.addListener(onTick);
    bottomRound.addListener(onTick);
  }

  /// Delta added onto the live target translation (`base + catchup`), animated
  /// by AOSP detach/attach/snap springs so finger tracking stays 1:1 without
  /// jumps when crossing the detach/re-attach thresholds.
  final AnimationController catchup;

  /// Smooth blend (`0 -> 1`) for neighbors when transitioning onto a magnetic
  /// pull multiplier on re-attach.
  final AnimationController neighborFollow;
  final AnimationController topRound;
  final AnimationController bottomRound;

  /// Base translation driven directly by finger drag while coupled, or 0 when
  /// releasing/snapping back.
  double baseTx = 0;

  /// Snapshot starting offset used when `neighborFollow` blends toward `baseTx`.
  double fromTx = 0;

  double get translation =>
      lerpDouble(fromTx, baseTx, neighborFollow.value.clamp(0.0, 1.0))! +
      catchup.value;

  void stopTranslations() {
    catchup.stop();
    neighborFollow.stop();
  }

  void setRoundTarget(
    double top,
    double bottom, {
    required bool animate,
    required bool reduceMotion,
  }) {
    final t = top.clamp(0.0, 1.0);
    final b = bottom.clamp(0.0, 1.0);
    if (!animate || reduceMotion) {
      topRound.value = t;
      bottomRound.value = b;
      return;
    }
    final duration = androidDuration(200);
    if ((topRound.value - t).abs() > 0.005) {
      topRound.animateTo(t, duration: duration, curve: Curves.fastOutSlowIn);
    }
    if ((bottomRound.value - b).abs() > 0.005) {
      bottomRound.animateTo(b, duration: duration, curve: Curves.fastOutSlowIn);
    }
  }

  void dispose() {
    catchup.dispose();
    neighborFollow.dispose();
    topRound.dispose();
    bottomRound.dispose();
  }
}

/// Manages AOSP's magnetic swipe-to-dismiss coupling (`72 dp` detach, `56 dp`
/// re-attach, neighbor pull, corner roundness, and spring snap-back) across
/// top-level notification rows.
class MagneticNotificationSwipeManager extends ChangeNotifier {
  MagneticNotificationSwipeManager(this._vsync);

  /// A dismissed row's place closing past its end: the rows after
  /// [fillIndex] sit [fillShift] higher (Android 16 moves them with the
  /// notification spring, ANIMATION_TYPE_REMOVE_SWIPED_OUT's animateY).
  int get fillIndex => _fillIndex;
  int _fillIndex = -1;
  double get fillShift => _fillShift;
  double _fillShift = 0;

  void setFill(int index, double shift) {
    if (shift == 0 && _fillShift == 0) return;
    if (index == _fillIndex && shift == _fillShift) return;
    _fillIndex = shift == 0 ? -1 : index;
    _fillShift = shift;
    notifyListeners();
  }

  /// How far the row at [index] sits higher for a closing place above it.
  double fillShiftOf(int index) =>
      _fillIndex >= 0 && index > _fillIndex ? _fillShift : 0;

  /// AOSP `MagneticNotificationRowManagerImpl` constants.
  static const double detachThresholdDp = 72;
  static const double attachThresholdDp = 56;
  static const double dismissVelocityDpPerSec = 500;
  static const List<double> _translationMultipliers = <double>[
    0.04,
    0.12,
    0.5,
    0.12,
    0.04,
  ];
  static const List<double> _roundnessMultipliers = <double>[
    0.5,
    0.7,
    0.9,
    1.0,
    0.9,
    0.7,
    0.5,
  ];
  static const double _maxPreDetachRoundness = 0.8;

  static const double _scale = androidAnimatorScale * androidAnimatorScale;
  static final SpringDescription _detachSpring =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 800 / _scale,
        ratio: 0.95,
      );
  static final SpringDescription _snapSpring =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 550 / _scale,
        ratio: 0.6,
      );
  static final SpringDescription _attachSpring =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 850 / _scale,
        ratio: 0.95,
      );
  static const Tolerance _txTolerance = Tolerance(distance: 0.1, velocity: 2.0);
  static const Tolerance _unitTolerance = Tolerance(
    distance: 0.002,
    velocity: 0.01,
  );

  final TickerProvider _vsync;
  final Map<int, _RowMagneticState> _rows = <int, _RowMagneticState>{};
  final Map<int, int> _sections = <int, int>{};
  final Map<int, bool> _clearable = <int, bool>{};
  final _DirectionEstimator _directionEstimator = _DirectionEstimator();

  int? _activeIndex;
  int? _swipedIndex;
  _MagneticState _state = _MagneticState.idle;
  double _rawDx = 0;
  double _detachSign = 0;
  bool _disposed = false;

  static const double _undismissableFactor = 0.65;

  _RowMagneticState _row(int index) =>
      _rows.putIfAbsent(index, () => _RowMagneticState(_vsync, _onRowTick));

  void _onRowTick() {
    if (!_disposed) notifyListeners();
  }

  /// Registers the section index of each top-level notification card so
  /// magnetic coupling stops cleanly at section headers.
  void syncSections(Iterable<(int index, int section)> entries) {
    _sections.clear();
    for (final (index, section) in entries) {
      _sections[index] = section;
    }
  }

  /// Registers the section index of top-level row [index] (e.g. alerting vs
  /// silent) and whether it can be dismissed, so magnetic coupling stops at
  /// section headers and resists undismissable rows.
  void registerRow(int index, int section, {bool clearable = true}) {
    _sections[index] = section;
    _clearable[index] = clearable;
  }

  bool _isClearable(int index) => _clearable[index] ?? true;

  bool isSwipedRow(int index) =>
      _swipedIndex == index && translationOf(index).abs() > 0.01;

  bool _sameSection(int a, int b) =>
      _sections.containsKey(a) && _sections[a] == _sections[b];

  double translationOf(int index) => _rows[index]?.translation ?? 0;

  double topRadiusFor(int index, double baseRadius) {
    final roundness = _rows[index]?.topRound.value ?? 0;
    return lerpDouble(baseRadius, PixelNotificationMetrics.radius, roundness)!;
  }

  double bottomRadiusFor(int index, double baseRadius) {
    final roundness = _rows[index]?.bottomRound.value ?? 0;
    return lerpDouble(baseRadius, PixelNotificationMetrics.radius, roundness)!;
  }

  void beginDrag(int index) {
    if (_disposed) return;
    _activeIndex = index;
    _swipedIndex = index;
    _state = _MagneticState.pulling;
    _rawDx = 0;
    _detachSign = 0;
    _directionEstimator.reset();
    final factor = _isClearable(index) ? 1.0 : _undismissableFactor;
    for (var k = -3; k <= 3; k++) {
      final row = _rows[index + k];
      if (row == null) continue;
      final prev = row.translation;
      row
        ..stopTranslations()
        ..catchup.value = 0
        ..fromTx = prev
        ..baseTx = prev
        ..neighborFollow.value = 1;
      if (k == 0) _rawDx = prev / (0.5 * factor);
    }
  }

  void updateDrag(int index, double deltaDx, {required bool reduceMotion}) {
    if (_disposed || _activeIndex != index || deltaDx == 0) return;
    _rawDx += deltaDx;
    final swipedClearable = _isClearable(index);

    if (_state == _MagneticState.pulling) {
      _directionEstimator.record(_rawDx);
      if (swipedClearable && _rawDx.abs() >= detachThresholdDp) {
        _state = _MagneticState.detached;
        final estimated = _directionEstimator.estimate();
        _detachSign = estimated != 0 ? estimated : _rawDx.sign;
        // MagneticNotificationRowManagerImpl: SWIPE_THRESHOLD_INDICATOR on
        // detaching, re-attaching and dismissing; the stock driver's
        // strongest click, so it stands out after the pull's textures
        // (owner: Android's is clearly stronger than the texture).
        Haptic.heavyClick.play();

        final swiped = _row(index);
        final current = swiped.translation;
        swiped
          ..stopTranslations()
          ..fromTx = _rawDx
          ..baseTx = _rawDx
          ..neighborFollow.value = 1;
        if (reduceMotion) {
          swiped.catchup.value = 0;
        } else {
          swiped.catchup.animateWith(
            SpringSimulation(
              _detachSpring,
              current - _rawDx,
              0,
              0,
              tolerance: _txTolerance,
              snapToEnd: true,
            ),
          );
        }

        _snapNeighbors(index, reduceMotion: reduceMotion);
        _setDetachedRoundness(index, reduceMotion: reduceMotion);
      } else {
        _pullHaptics(_rawDx, clearable: swipedClearable);
        _applyCoupledPull(index, _rawDx);
        _updatePreDetachRoundness(
          index,
          animate: false,
          reduceMotion: reduceMotion,
        );
      }
    } else if (_state == _MagneticState.detached) {
      if (_rawDx.abs() <= attachThresholdDp) {
        _state = _MagneticState.pulling;
        _detachSign = 0;
        _directionEstimator.reset();
        Haptic.heavyClick.play();

        final swiped = _row(index);
        final current = swiped.translation;
        final coupledTarget = 0.5 * _rawDx;
        swiped
          ..stopTranslations()
          ..fromTx = coupledTarget
          ..baseTx = coupledTarget
          ..neighborFollow.value = 1;
        if (reduceMotion) {
          swiped.catchup.value = 0;
        } else {
          swiped.catchup.animateWith(
            SpringSimulation(
              _attachSpring,
              current - coupledTarget,
              0,
              0,
              tolerance: _txTolerance,
              snapToEnd: true,
            ),
          );
        }

        // Pull neighbors back smoothly into their coupled fractions.
        for (var k = -2; k <= 2; k++) {
          if (k == 0) continue;
          final targetIdx = index + k;
          if (!_sameSection(index, targetIdx)) continue;
          final neighbor = _row(targetIdx);
          final prev = neighbor.translation;
          final factor = (swipedClearable && _isClearable(targetIdx))
              ? 1.0
              : _undismissableFactor;
          neighbor
            ..stopTranslations()
            ..catchup.value = 0
            ..fromTx = prev
            ..baseTx = _translationMultipliers[k + 2] * _rawDx * factor;
          if (reduceMotion) {
            neighbor.neighborFollow.value = 1;
          } else {
            neighbor.neighborFollow.value = 0;
            neighbor.neighborFollow.animateWith(
              SpringSimulation(
                _attachSpring,
                0,
                1,
                0,
                tolerance: _unitTolerance,
                snapToEnd: true,
              ),
            );
          }
        }
        _updatePreDetachRoundness(
          index,
          animate: true,
          reduceMotion: reduceMotion,
        );
      } else {
        final swiped = _row(index);
        swiped
          ..fromTx = _rawDx
          ..baseTx = _rawDx;
      }
    }
    notifyListeners();
  }

  /// Finishes the horizontal drag. Returns the dismiss slide direction (`-1` or
  /// `1`) if the row should dismiss, or `null` if it snaps back to rest.
  double? endDrag(int index, double velocityDx, {required bool reduceMotion}) {
    if (_disposed || _activeIndex != index) return null;
    final state = _state;
    final rawDx = _rawDx;
    final detachSign = _detachSign;
    final swipedClearable = _isClearable(index);
    _activeIndex = null;
    _state = _MagneticState.idle;
    _rawDx = 0;
    _detachSign = 0;
    _directionEstimator.reset();

    final flingEnough = velocityDx.abs() >= dismissVelocityDpPerSec;
    final flungBack =
        state == _MagneticState.detached &&
        flingEnough &&
        detachSign != 0 &&
        velocityDx.sign != detachSign;
    final flungOut =
        state == _MagneticState.pulling &&
        flingEnough &&
        (rawDx == 0 || velocityDx.sign == rawDx.sign);
    final shouldDismiss =
        swipedClearable &&
        ((state == _MagneticState.detached && !flungBack) || flungOut);

    _snapNeighbors(index, velocityDx: velocityDx, reduceMotion: reduceMotion);

    if (shouldDismiss) {
      if (state == _MagneticState.pulling) Haptic.heavyClick.play();
      _setDetachedRoundness(index, reduceMotion: reduceMotion);
      // Exposed neighbor edges smoothly return to inner radius after collapse.
      for (final offset in const <int>[-1, 1]) {
        _rows[index + offset]?.setRoundTarget(
          0,
          0,
          animate: true,
          reduceMotion: reduceMotion,
        );
      }
      final swiped = _row(index);
      final current = swiped.translation;
      swiped
        ..stopTranslations()
        ..fromTx = current
        ..baseTx = current
        ..catchup.value = 0
        ..neighborFollow.value = 1;
      notifyListeners();
      if (detachSign != 0) return detachSign;
      if (velocityDx != 0) return velocityDx.sign;
      return rawDx >= 0 ? 1.0 : -1.0;
    }

    // Snap swiped row back to rest on attach spring.
    final swiped = _row(index);
    final current = swiped.translation;
    swiped
      ..stopTranslations()
      ..fromTx = 0
      ..baseTx = 0
      ..neighborFollow.value = 1;
    if (reduceMotion) {
      swiped.catchup.value = 0;
    } else {
      swiped.catchup.animateWith(
        SpringSimulation(
          _attachSpring,
          current,
          0,
          velocityDx,
          tolerance: _txTolerance,
          snapToEnd: true,
        ),
      );
    }
    _clearRoundness(index, animate: true, reduceMotion: reduceMotion);
    notifyListeners();
    return null;
  }

  /// Resets the swiped translation slot once [MagneticSwipeRow] takes over the
  /// exit/collapse animation or finishes cancelling.
  void clearRowTranslation(int index) {
    if (_swipedIndex == index) _swipedIndex = null;
    final row = _rows[index];
    if (row == null) return;
    row
      ..stopTranslations()
      ..fromTx = 0
      ..baseTx = 0
      ..catchup.value = 0
      ..neighborFollow.value = 1;
  }

  void reset() {
    if (_disposed) return;
    _activeIndex = null;
    _swipedIndex = null;
    _state = _MagneticState.idle;
    _rawDx = 0;
    _detachSign = 0;
    _directionEstimator.reset();
    for (final row in _rows.values) {
      row
        ..stopTranslations()
        ..fromTx = 0
        ..baseTx = 0
        ..catchup.value = 0
        ..neighborFollow.value = 1
        ..topRound.value = 0
        ..bottomRound.value = 0;
    }
    notifyListeners();
  }

  void _applyCoupledPull(int index, double translation) {
    final swipedClearable = _isClearable(index);
    for (var k = -2; k <= 2; k++) {
      final targetIdx = index + k;
      if (k != 0 && !_sameSection(index, targetIdx)) continue;
      final row = _row(targetIdx);
      final factor = (swipedClearable && _isClearable(targetIdx))
          ? 1.0
          : _undismissableFactor;
      final value = _translationMultipliers[k + 2] * translation * factor;
      if (!row.neighborFollow.isAnimating) {
        row.fromTx = value;
      }
      row.baseTx = value;
    }
  }

  void _snapNeighbors(
    int index, {
    double? velocityDx,
    required bool reduceMotion,
  }) {
    for (var k = -2; k <= 2; k++) {
      if (k == 0) continue;
      final neighbor = _rows[index + k];
      if (neighbor == null) continue;
      final current = neighbor.translation;
      neighbor
        ..stopTranslations()
        ..fromTx = 0
        ..baseTx = 0
        ..neighborFollow.value = 1;
      if (reduceMotion || current.abs() < 0.05) {
        neighbor.catchup.value = 0;
      } else {
        neighbor.catchup.animateWith(
          SpringSimulation(
            _snapSpring,
            current,
            0,
            (velocityDx ?? 0) * _translationMultipliers[k + 2],
            tolerance: _txTolerance,
            snapToEnd: true,
          ),
        );
      }
    }
  }

  void _updatePreDetachRoundness(
    int index, {
    required bool animate,
    required bool reduceMotion,
  }) {
    final normalized = (0.5 * _rawDx.abs()) / detachThresholdDp;
    final capped = normalized.clamp(0.0, _maxPreDetachRoundness);
    for (var k = -3; k <= 3; k++) {
      final targetIdx = index + k;
      final mult = _roundnessMultipliers[k + 3];
      final r = mult * capped;
      final row = _rows[targetIdx];
      if (row == null && !_sameSection(index, targetIdx)) continue;
      final target = _row(targetIdx);
      if (!_sameSection(index, targetIdx) && k != 0) {
        target.setRoundTarget(
          0,
          0,
          animate: animate,
          reduceMotion: reduceMotion,
        );
        continue;
      }
      if (k == -3) {
        target.setRoundTarget(
          0,
          r,
          animate: animate,
          reduceMotion: reduceMotion,
        );
      } else if (k == 3) {
        target.setRoundTarget(
          r,
          0,
          animate: animate,
          reduceMotion: reduceMotion,
        );
      } else {
        target.setRoundTarget(
          r,
          r,
          animate: animate,
          reduceMotion: reduceMotion,
        );
      }
    }
  }

  void _setDetachedRoundness(int index, {required bool reduceMotion}) {
    for (var k = -3; k <= 3; k++) {
      final row = _rows[index + k];
      if (k == 0) {
        _row(index)
            .setRoundTarget(1, 1, animate: true, reduceMotion: reduceMotion);
      } else if (k == -1 && _sameSection(index, index - 1)) {
        _row(index - 1)
            .setRoundTarget(0, 1, animate: true, reduceMotion: reduceMotion);
      } else if (k == 1 && _sameSection(index, index + 1)) {
        _row(index + 1)
            .setRoundTarget(1, 0, animate: true, reduceMotion: reduceMotion);
      } else {
        row?.setRoundTarget(0, 0, animate: true, reduceMotion: reduceMotion);
      }
    }
  }

  void _clearRoundness(
    int index, {
    required bool animate,
    required bool reduceMotion,
  }) {
    for (var k = -3; k <= 3; k++) {
      _rows[index + k]?.setRoundTarget(
        0,
        0,
        animate: animate,
        reduceMotion: reduceMotion,
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final row in _rows.values) {
      row.dispose();
    }
    _rows.clear();
    super.dispose();
  }
}

/// SwipeHelper.getSwipeAlpha (config_fadeDependingOnAmountSwiped = false):
/// fades linearly from 1 at rest to 0 at 60 % of the row's width.
double _swipeAlpha(double dx, double width) {
  if (width <= 0) return 1;
  return (1 - (dx.abs() / width / 0.6)).clamp(0.0, 1.0);
}

/// SwipeHelper.dismissChild: velocity-based slide to the row's width at
/// max(2000 dp/s, |fling velocity|) in the swipe direction, capped at 400 ms,
/// scaled by Android's animator scale.
Duration _dismissSlideDuration({
  required double width,
  required double startTx,
  required double dir,
  required double velocityDx,
}) {
  final remaining = (dir * width - startTx).abs();
  final speed = velocityDx * dir > 0
      ? math.max(2000.0, velocityDx.abs())
      : 2000.0;
  final unscaledMs = (remaining * 1000 / speed).clamp(1.0, 400.0).round();
  return androidDuration(unscaledMs);
}

/// A swiped-out row's place closes once the row is most of the way out, on
/// the notification spring.
Future<void> _closePlace(
  AnimationController collapse,
  Duration slideDuration,
  bool Function() mounted,
) async {
  await Future<void>.delayed(
    Duration(milliseconds: (slideDuration.inMilliseconds * 0.7).round()),
  );
  if (!mounted()) return;
  collapse.value = 1;
  await playNotificationSpring(collapse, 0);
}

Widget _buildSwipeChild({
  required double width,
  required bool exiting,
  required bool fade,
  required Animation<double> dismissAnimation,
  required double currentTx,
  required double exitStartTx,
  required double exitDir,
  required Widget child,
  double collapse = 1,
}) {
  if (!exiting) {
    final alpha = fade ? _swipeAlpha(currentTx, width) : 1.0;
    final moved = Transform.translate(
      offset: Offset(currentTx, 0),
      child: child,
    );
    return alpha < 1 ? SwipeContentAlpha(alpha: alpha, child: moved) : moved;
  }
  final t = dismissAnimation.value;
  final slideT = const Cubic(0.4, 0, 1, 1).transform(t);
  final dx = lerpDouble(exitStartTx, exitDir * width, slideT)!;
  final opacity = _swipeAlpha(dx, width);
  return ClipRect(
    clipBehavior: t > 0 ? Clip.hardEdge : Clip.none,
    child: Align(
      alignment: Alignment.topCenter,
      heightFactor: collapse.clamp(0.0, 1.0),
      child: SwipeContentAlpha(
        alpha: opacity,
        child: Transform.translate(offset: Offset(dx, 0), child: child),
      ),
    ),
  );
}

/// Top-level notification swipe row driven by [MagneticNotificationSwipeManager]
/// with smooth post-swipe exit slide and height collapse.
class MagneticSwipeRow extends StatefulWidget {
  const MagneticSwipeRow({
    super.key,
    required this.manager,
    required this.index,
    required this.section,
    required this.clearable,
    required this.onDismiss,
    required this.child,
  });

  final MagneticNotificationSwipeManager manager;
  final int index;
  final int section;
  final bool clearable;
  final bool Function() onDismiss;
  final Widget child;

  @override
  State<MagneticSwipeRow> createState() => _MagneticSwipeRowState();
}

class _MagneticSwipeRowState extends State<MagneticSwipeRow>
    with TickerProviderStateMixin {
  late final AnimationController _dismissController = AnimationController(
    vsync: this,
    duration: androidDuration(360),
  );

  /// What is left of the row's place as it closes (below 0: past its end).
  late final AnimationController _collapse = AnimationController.unbounded(
    vsync: this,
    value: 1,
  )..addListener(_onCollapse);
  double _height = 0;

  void _onCollapse() {
    widget.manager.setFill(
      widget.index,
      math.max(0.0, -_collapse.value) * _height,
    );
  }

  double _exitStartTx = 0;
  double _exitDir = 1;
  bool _exiting = false;
  double _lastTx = 0;

  @override
  void initState() {
    super.initState();
    widget.manager.registerRow(
      widget.index,
      widget.section,
      clearable: widget.clearable,
    );
    widget.manager.addListener(_onMagneticChanged);
    _dismissController.addListener(_invalidateOcclusion);
  }

  @override
  void didUpdateWidget(MagneticSwipeRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.manager, widget.manager)) {
      oldWidget.manager.removeListener(_onMagneticChanged);
      widget.manager.addListener(_onMagneticChanged);
    }
    widget.manager.registerRow(
      widget.index,
      widget.section,
      clearable: widget.clearable,
    );
  }

  void _onMagneticChanged() {
    final tx = widget.manager.translationOf(widget.index);
    if (tx != _lastTx) {
      _lastTx = tx;
      _invalidateOcclusion();
    }
  }

  void _invalidateOcclusion() {
    if (mounted) NotificationShadeList.invalidateOcclusion(context);
  }

  Future<void> _runDismiss(
    double startTx,
    double dir,
    double velocityDx,
  ) async {
    if (_exiting || !mounted) return;
    final rowWidth = context.size?.width ?? MediaQuery.sizeOf(context).width;
    final slideDuration = _dismissSlideDuration(
      width: rowWidth,
      startTx: startTx,
      dir: dir,
      velocityDx: velocityDx,
    );
    setState(() {
      _exiting = true;
      _exitStartTx = startTx;
      _exitDir = dir;
    });
    widget.manager.clearRowTranslation(widget.index);
    _height = context.size?.height ?? 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _dismissController.value = 1;
      _collapse.value = 0;
    } else {
      _dismissController.duration = slideDuration;
      await Future.wait<void>([
        _dismissController.forward(from: 0).orCancel.catchError((_) {}),
        _closePlace(_collapse, slideDuration, () => mounted),
      ]);
    }
    if (!mounted) return;
    widget.manager.setFill(widget.index, 0);
    final ok = widget.onDismiss();
    if (!ok && mounted) {
      setState(() {
        _exiting = false;
      });
      _dismissController.value = 0;
      _collapse.value = 1;
    }
  }

  @override
  void dispose() {
    widget.manager.removeListener(_onMagneticChanged);
    _dismissController
      ..removeListener(_invalidateOcclusion)
      ..dispose();
    _collapse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return AnimatedBuilder(
          animation: Listenable.merge([
            widget.manager,
            _dismissController,
            _collapse,
          ]),
          child: widget.child,
          builder: (context, child) => _buildSwipeChild(
            width: width,
            exiting: _exiting,
            fade: widget.clearable && widget.manager.isSwipedRow(widget.index),
            dismissAnimation: _dismissController,
            currentTx: widget.manager.translationOf(widget.index),
            exitStartTx: _exitStartTx,
            exitDir: _exitDir,
            collapse: _collapse.value,
            child: child!,
          ),
        );
      },
    );

    if (_exiting) return content;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => widget.manager.beginDrag(widget.index),
      onHorizontalDragUpdate: (d) => widget.manager.updateDrag(
        widget.index,
        d.delta.dx,
        reduceMotion: reduceMotion,
      ),
      onHorizontalDragEnd: (d) {
        final currentTx = widget.manager.translationOf(widget.index);
        final velocityDx = d.velocity.pixelsPerSecond.dx;
        final dir = widget.manager.endDrag(
          widget.index,
          velocityDx,
          reduceMotion: reduceMotion,
        );
        if (dir != null) {
          _runDismiss(currentTx, dir, velocityDx);
        }
      },
      onHorizontalDragCancel: () =>
          widget.manager.endDrag(widget.index, 0, reduceMotion: reduceMotion),
      child: content,
    );
  }
}

/// Single-row magnetic swipe (`72 dp` detach, `56 dp` re-attach, `500 dp/s`
/// fling dismiss, smooth exit slide and height collapse) for embedded group
/// members.
class MagneticSingleSwipeRow extends StatefulWidget {
  const MagneticSingleSwipeRow({
    super.key,
    required this.clearable,
    required this.onDismiss,
    required this.child,
  });

  final bool clearable;
  final bool Function() onDismiss;
  final Widget child;

  @override
  State<MagneticSingleSwipeRow> createState() => _MagneticSingleSwipeRowState();
}

class _MagneticSingleSwipeRowState extends State<MagneticSingleSwipeRow>
    with TickerProviderStateMixin {
  static const double _scale = androidAnimatorScale * androidAnimatorScale;
  static final SpringDescription _detachSpring =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 800 / _scale,
        ratio: 0.95,
      );
  static final SpringDescription _attachSpring =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 850 / _scale,
        ratio: 0.95,
      );
  static const Tolerance _tolerance = Tolerance(distance: 0.1, velocity: 2.0);

  late final AnimationController _catchup = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _dismissController = AnimationController(
    vsync: this,
    duration: androidDuration(360),
  );

  /// What is left of the row's place as it closes.
  late final AnimationController _collapse = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  final _DirectionEstimator _directionEstimator = _DirectionEstimator();
  _MagneticState _state = _MagneticState.idle;
  double _rawDx = 0;
  double _detachSign = 0;
  double _baseTx = 0;
  bool _exiting = false;
  double _exitStartTx = 0;
  double _exitDir = 1;

  double get _tx => _baseTx + _catchup.value;

  @override
  void dispose() {
    _catchup.dispose();
    _dismissController.dispose();
    _collapse.dispose();
    super.dispose();
  }

  void _onDragStart() {
    final current = _tx;
    _catchup.stop();
    _state = _MagneticState.pulling;
    _rawDx = 0;
    _detachSign = 0;
    _baseTx = 0;
    _directionEstimator.reset();
    _catchup.value = current;
  }

  void _onDragUpdate(double deltaDx, {required bool reduceMotion}) {
    _rawDx += deltaDx;
    final factor = widget.clearable ? 1.0 : 0.65;
    if (_state == _MagneticState.pulling) {
      _directionEstimator.record(_rawDx);
      if (widget.clearable &&
          _rawDx.abs() >= MagneticNotificationSwipeManager.detachThresholdDp) {
        _state = _MagneticState.detached;
        final estimated = _directionEstimator.estimate();
        _detachSign = estimated != 0 ? estimated : _rawDx.sign;
        // MagneticNotificationRowManagerImpl: SWIPE_THRESHOLD_INDICATOR on
        // detaching, re-attaching and dismissing; the stock driver's
        // strongest click, so it stands out after the pull's textures
        // (owner: Android's is clearly stronger than the texture).
        Haptic.heavyClick.play();
        final current = _tx;
        _baseTx = _rawDx;
        if (reduceMotion) {
          _catchup.value = 0;
        } else {
          _catchup.animateWith(
            SpringSimulation(
              _detachSpring,
              current - _rawDx,
              0,
              0,
              tolerance: _tolerance,
              snapToEnd: true,
            ),
          );
        }
      } else {
        _pullHaptics(_rawDx, clearable: widget.clearable);
        setState(() => _baseTx = 0.5 * factor * _rawDx);
        return;
      }
    } else if (_state == _MagneticState.detached) {
      if (_rawDx.abs() <= MagneticNotificationSwipeManager.attachThresholdDp) {
        _state = _MagneticState.pulling;
        _detachSign = 0;
        _directionEstimator.reset();
        Haptic.heavyClick.play();
        final current = _tx;
        final target = 0.5 * _rawDx;
        _baseTx = target;
        if (reduceMotion) {
          _catchup.value = 0;
        } else {
          _catchup.animateWith(
            SpringSimulation(
              _attachSpring,
              current - target,
              0,
              0,
              tolerance: _tolerance,
              snapToEnd: true,
            ),
          );
        }
      } else {
        setState(() => _baseTx = _rawDx);
        return;
      }
    }
    setState(() {});
  }

  Future<void> _onDragEnd(
    double velocityDx, {
    required bool reduceMotion,
  }) async {
    final flingEnough =
        velocityDx.abs() >=
        MagneticNotificationSwipeManager.dismissVelocityDpPerSec;
    final flungBack =
        _state == _MagneticState.detached &&
        flingEnough &&
        _detachSign != 0 &&
        velocityDx.sign != _detachSign;
    final flungOut =
        _state == _MagneticState.pulling &&
        flingEnough &&
        (_rawDx == 0 || velocityDx.sign == _rawDx.sign);
    final shouldDismiss =
        widget.clearable &&
        ((_state == _MagneticState.detached && !flungBack) || flungOut);

    final current = _tx;
    final dir = _detachSign != 0
        ? _detachSign
        : velocityDx != 0
        ? velocityDx.sign
        : (_rawDx >= 0 ? 1.0 : -1.0);
    _state = _MagneticState.idle;
    _rawDx = 0;
    _detachSign = 0;
    _directionEstimator.reset();

    if (!shouldDismiss) {
      _baseTx = 0;
      if (reduceMotion) {
        _catchup.value = 0;
      } else {
        _catchup.animateWith(
          SpringSimulation(
            _attachSpring,
            current,
            0,
            velocityDx,
            tolerance: _tolerance,
            snapToEnd: true,
          ),
        );
      }
      setState(() {});
      return;
    }

    if (flungOut) Haptic.heavyClick.play();
    final rowWidth = context.size?.width ?? MediaQuery.sizeOf(context).width;
    final slideDuration = _dismissSlideDuration(
      width: rowWidth,
      startTx: current,
      dir: dir,
      velocityDx: velocityDx,
    );
    setState(() {
      _exiting = true;
      _exitStartTx = current;
      _exitDir = dir;
      _baseTx = 0;
      _catchup.value = 0;
    });
    if (reduceMotion) {
      _dismissController.value = 1;
      _collapse.value = 0;
    } else {
      _dismissController.duration = slideDuration;
      await Future.wait<void>([
        _dismissController.forward(from: 0).orCancel.catchError((_) {}),
        _closePlace(_collapse, slideDuration, () => mounted),
      ]);
    }
    if (!mounted) return;
    final ok = widget.onDismiss();
    if (!ok && mounted) {
      setState(() => _exiting = false);
      _dismissController.value = 0;
      _collapse.value = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return AnimatedBuilder(
          animation: Listenable.merge([
            _catchup,
            _dismissController,
            _collapse,
          ]),
          child: widget.child,
          builder: (context, child) => _buildSwipeChild(
            width: width,
            exiting: _exiting,
            fade: widget.clearable && _tx.abs() > 0.01,
            dismissAnimation: _dismissController,
            currentTx: _tx,
            exitStartTx: _exitStartTx,
            exitDir: _exitDir,
            collapse: _collapse.value,
            child: child!,
          ),
        );
      },
    );

    if (_exiting) return content;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _onDragStart(),
      onHorizontalDragUpdate: (d) =>
          _onDragUpdate(d.delta.dx, reduceMotion: reduceMotion),
      onHorizontalDragEnd: (d) =>
          _onDragEnd(d.velocity.pixelsPerSecond.dx, reduceMotion: reduceMotion),
      onHorizontalDragCancel: () => _onDragEnd(0, reduceMotion: reduceMotion),
      child: content,
    );
  }
}
