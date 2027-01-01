import 'dart:async';

import 'package:flutter/material.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../core/motion/android_motion.dart';
import 'retained_animated_positioned.dart';
import '../core/shell_plugin_services.dart' show ShellApplicationIcon;

/// How a window on the desktop takes a new place: Android's resize animation.
abstract final class DesktopWindowMotion {
  static const Duration resize = Duration(milliseconds: 300);
  static final Curve resizeCurve = AndroidInterpolators.emphasized;

  /// Appearing, and coming back from the bar.
  static const Duration appear = Duration(milliseconds: 300);
  static const Curve appearCurve = Cubic(0, 0, 0, 1);

  /// Going to the bar, and closing.
  static const Duration leave = Duration(milliseconds: 200);
  static const Curve leaveCurve = Cubic(0.3, 0, 1, 1);
  static const Duration fade = Duration(milliseconds: 100);
  static const double scale = 0.97;
  static const double rise = 12;
}

/// Covers a window with a plain card and its app's icon while it takes a new
/// size, until the app has drawn itself at that size.
class DesktopResizeVeil extends StatefulWidget {
  const DesktopResizeVeil({
    super.key,
    required this.appId,
    required this.arrangement,
    required this.enabled,
    required this.settled,
    required this.radius,
  });

  final String appId;

  /// The veil comes up when this changes: maximized, snapped to a side.
  final Object arrangement;
  final bool enabled;

  /// The app's picture has the window's size.
  final bool settled;
  final double radius;

  @override
  State<DesktopResizeVeil> createState() => _DesktopResizeVeilState();
}

class _DesktopResizeVeilState extends State<DesktopResizeVeil>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  Timer? _wait;
  bool _moved = false;

  @override
  void didUpdateWidget(DesktopResizeVeil oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _wait?.cancel();
      _fade.value = 0;
      return;
    }
    if (widget.arrangement != oldWidget.arrangement &&
        !MediaQuery.disableAnimationsOf(context)) {
      _wait?.cancel();
      _fade
        ..stop()
        ..value = 1;
      _moved = false;
      _wait = Timer(DesktopWindowMotion.resize, () {
        _moved = true;
        // An app that never takes the size is shown all the same.
        _wait = Timer(const Duration(milliseconds: 500), _reveal);
        if (widget.settled) _reveal();
      });
    } else if (_moved && widget.settled && !oldWidget.settled) {
      _reveal();
    }
  }

  void _reveal() {
    _wait?.cancel();
    _moved = false;
    if (mounted) _fade.reverse();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _fade,
    builder: (context, child) => _fade.isDismissed
        ? const SizedBox.shrink()
        : IgnorePointer(
            child: FadeTransition(opacity: _fade, child: child),
          ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        // Never see-through: the app is still drawn at its old size below.
        color: Color.alphaBlend(
          context.shellColors.surfaceContainerHigh,
          context.shellColors.windowFrameSurface.withValues(alpha: 1),
        ),
        borderRadius: BorderRadius.circular(widget.radius),
      ),
      child: Center(
        child: Unstretched(
          child: SizedBox.square(
            dimension: 72,
            child: ShellApplicationIcon(appId: widget.appId),
          ),
        ),
      ),
    ),
  );
}
