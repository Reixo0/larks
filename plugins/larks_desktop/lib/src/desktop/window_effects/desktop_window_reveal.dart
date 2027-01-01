import 'dart:ui' show lerpDouble;
import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/rendering.dart';

import 'desktop_visibility_transition.dart';
import '../desktop_resize_veil.dart' show DesktopWindowMotion;

/// Remembers which native windows have already owned a desktop scene entry.
///
/// A window can temporarily leave the Flutter tree while overview, switching,
/// or minimized layers hand it back to the normal workspace. Its next mount is
/// still the same native window and must not replay the application entrance.
class DesktopWindowRevealMountRegistry {
  final Set<int> _mountedObjectIds = <int>{};

  /// Registers a scene mount and reports whether [objectId] mounted before.
  bool registerMount(int objectId) => !_mountedObjectIds.add(objectId);

  /// Forgets windows which no longer exist, allowing a reused ID to animate.
  void retainOnly(Set<int> activeObjectIds) {
    _mountedObjectIds.retainAll(activeObjectIds);
  }
}

/// Applies [DesktopWindowReveal] once across temporary scene remounts.
class TrackedDesktopWindowReveal extends StatefulWidget {
  const TrackedDesktopWindowReveal({
    super.key,
    required this.registry,
    required this.objectId,
    required this.child,
    this.enabled = true,
    this.suppressInitialAnimation = false,
  });

  final DesktopWindowRevealMountRegistry registry;
  final int objectId;
  final Widget child;
  final bool enabled;
  final bool suppressInitialAnimation;

  @override
  State<TrackedDesktopWindowReveal> createState() =>
      _TrackedDesktopWindowRevealState();
}

class _TrackedDesktopWindowRevealState
    extends State<TrackedDesktopWindowReveal> {
  late bool _previouslyMounted;

  @override
  void initState() {
    super.initState();
    _previouslyMounted = widget.registry.registerMount(widget.objectId);
  }

  @override
  void didUpdateWidget(covariant TrackedDesktopWindowReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.registry != widget.registry ||
        oldWidget.objectId != widget.objectId) {
      _previouslyMounted = widget.registry.registerMount(widget.objectId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DesktopWindowReveal(
      enabled: widget.enabled,
      suppressInitialAnimation:
          _previouslyMounted || widget.suppressInitialAnimation,
      child: widget.child,
    );
  }
}

/// Brings a newly inserted desktop window up into its place, as Android does.
///
/// The state belongs to the window's keyed scene entry, so focus changes,
/// overview transitions, and minimize/restore never replay the entrance. Its
/// duration is fixed.
class DesktopWindowReveal extends StatefulWidget {
  const DesktopWindowReveal({
    super.key,
    required this.child,
    this.enabled = true,
    this.suppressInitialAnimation = false,
  });

  final Widget child;

  /// False for transient surfaces, such as XWayland menus and tooltips, which
  /// should appear immediately like native xdg_popup surfaces.
  final bool enabled;

  /// Completes a newly mounted reveal immediately without changing the
  /// window's lasting animation policy.
  ///
  /// Workspace-hidden windows leave the scene until their workspace is
  /// presented again. They must resume as existing windows, rather than
  /// replaying the application entrance when their keyed entry is remounted.
  final bool suppressInitialAnimation;

  @override
  State<DesktopWindowReveal> createState() => _DesktopWindowRevealState();
}

class _DesktopWindowRevealState extends State<DesktopWindowReveal>
    with SingleTickerProviderStateMixin {
  static const double _textureWarmupProgress = 0.01;

  late final AnimationController _controller;
  Timer? _leadInTimer;
  var _revealScheduled = false;
  var _revealStarted = false;
  var _revealComplete = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: DesktopWindowMotion.appear,
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener(_handleAnimationStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.enabled ||
        widget.suppressInitialAnimation ||
        MediaQuery.disableAnimationsOf(context)) {
      _completeImmediately();
      return;
    }
    _scheduleReveal();
  }

  @override
  void didUpdateWidget(covariant DesktopWindowReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.enabled && !widget.enabled) ||
        (!oldWidget.suppressInitialAnimation &&
            widget.suppressInitialAnimation)) {
      _completeImmediately();
      return;
    }
    if (!oldWidget.enabled && widget.enabled) {
      // XWayland metadata can settle over more than one snapshot. If a normal
      // root was briefly classified as transient, give it its one entrance as
      // soon as the authoritative classification arrives.
      if (widget.suppressInitialAnimation ||
          MediaQuery.disableAnimationsOf(context)) {
        _completeImmediately();
      } else {
        _resetReveal();
        _scheduleReveal();
      }
    }
  }

  @override
  void dispose() {
    _leadInTimer?.cancel();
    _controller
      ..removeStatusListener(_handleAnimationStatus)
      ..dispose();
    super.dispose();
  }

  void _scheduleReveal() {
    if (_revealScheduled ||
        _revealComplete ||
        !widget.enabled ||
        widget.suppressInitialAnimation) {
      return;
    }

    // Give placement and a new external texture a short, fixed warm-up before
    // making the entrance visible. The controller starts only after the
    // initial clipped state has itself reached a frame; this prevents a busy
    // first client frame from swallowing the transition.
    _revealScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _revealComplete ||
          !widget.enabled ||
          widget.suppressInitialAnimation) {
        return;
      }
      _leadInTimer = Timer(Motion.desktopWindowRevealLeadIn, () {
        if (!mounted ||
            _revealComplete ||
            !widget.enabled ||
            widget.suppressInitialAnimation) {
          return;
        }
        setState(() => _revealStarted = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              _revealComplete ||
              !widget.enabled ||
              widget.suppressInitialAnimation) {
            return;
          }
          MotionTelemetry.observe(
            _controller,
            _controller.forward(from: 0.0),
            'desktop_window_reveal',
            target: 1.0,
          );
        });
      });
    });
  }

  void _resetReveal() {
    _leadInTimer?.cancel();
    _leadInTimer = null;
    _controller
      ..stop()
      ..value = 0.0;
    _revealScheduled = false;
    _revealStarted = false;
    _revealComplete = false;
  }

  void _completeImmediately() {
    _leadInTimer?.cancel();
    _leadInTimer = null;
    _revealStarted = true;
    _revealComplete = true;
    _controller
      ..stop()
      ..value = 1.0;
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted && !_revealComplete) {
      setState(() => _revealComplete = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final revealActive =
        widget.enabled &&
        !_revealComplete &&
        !MediaQuery.disableAnimationsOf(context);
    final transitionChild = DesktopWindowSnapshotScope(
      snapshotting: revealActive,
      child: widget.child,
    );
    return AnimatedBuilder(
      animation: _controller,
      child: transitionChild,
      builder: (context, child) {
        // Android's: a short fade while it comes up into its place.
        final elapsed = DesktopWindowMotion.appear * _controller.value;
        final moved = DesktopWindowMotion.appearCurve.transform(
          revealActive ? _controller.value : 1,
        );
        final faded =
            elapsed.inMicroseconds / DesktopWindowMotion.fade.inMicroseconds;
        return DesktopPresentationOpacity(
          opacity: !revealActive
              ? 1
              : _revealStarted
              ? faded.clamp(_textureWarmupProgress, 1.0)
              : _textureWarmupProgress,
          child: Transform(
            alignment: Alignment.center,
            transform:
                Matrix4.translationValues(
                  0,
                  DesktopWindowMotion.rise * (1 - moved),
                  0,
                )..scaleByDouble(
                  lerpDouble(DesktopWindowMotion.scale, 1, moved)!,
                  lerpDouble(DesktopWindowMotion.scale, 1, moved)!,
                  1,
                  1,
                ),
            child: child,
          ),
        );
      },
    );
  }
}
