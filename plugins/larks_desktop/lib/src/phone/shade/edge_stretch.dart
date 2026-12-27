import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Scrolls even when everything fits, so that the ends can be pulled.
const stretchingScroll = AlwaysScrollableScrollPhysics(
  parent: ClampingScrollPhysics(),
);

/// Goes around what a list scrolls: has all of it drawn anew as it moves.
/// Around what fades, it keeps the tails of letters from being cut off.
///
/// Only what changed is drawn, and the engine takes text for smaller than it
/// is: the tails of the lowest letters stayed behind. This is next to nothing
/// to see, but as large as the list. In front, as an icon that fades splits
/// the picture and what is behind the first part does not cover the rest; and
/// inside the list, as what does not move does not count as changed.
class RedrawnWhole extends StatelessWidget {
  const RedrawnWhole({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: const BoxDecoration(color: Color(0x01000000)),
    child: child,
  );
}

/// Android's stretch at the ends of the vertical list in [child].
///
/// Flutter's own ([StretchingOverscrollIndicator]) is a shader on the
/// screen's pixels: with the phone on its side it pulls sideways.
class EdgeStretch extends StatefulWidget {
  const EdgeStretch({super.key, required this.child});

  final Widget child;

  /// How much taller the list is after a pull of [pulled] of its height.
  static double scaleOf(double pulled) =>
      1 + 0.1 * (1 - math.exp(-2.5 * pulled.abs()));

  @override
  State<EdgeStretch> createState() => _EdgeStretchState();
}

class _EdgeStretchState extends State<EdgeStretch>
    with SingleTickerProviderStateMixin {
  /// The pull, in heights of the list: under 0 at the top, over 0 at the
  /// bottom.
  late final AnimationController _pull = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
    value: 0,
  );

  /// A fling ran into the end: the scroll's own end is not to stop it.
  bool _hit = false;

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  void _release() {
    if (_hit || _pull.value == 0 || _pull.isAnimating) return;
    _pull.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _absorb(double velocity) async {
    _hit = true;
    await _pull
        .animateTo(
          (velocity / 12000).clamp(-0.4, 0.4),
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
        )
        .orCancel
        .catchError((Object _) {});
    if (!mounted) return;
    _hit = false;
    _release();
  }

  bool _scrolled(ScrollNotification scroll) {
    if (scroll.depth != 0 || scroll.metrics.axis != Axis.vertical) return false;
    if (scroll is OverscrollNotification) {
      final height = scroll.metrics.viewportDimension;
      if (scroll.dragDetails != null && height > 0) {
        _hit = false;
        // Stops what was running and goes on from there.
        _pull.value = (_pull.value + scroll.overscroll / height).clamp(-1, 1);
      } else if (scroll.velocity != 0) {
        _absorb(scroll.velocity);
      }
    } else if (scroll is ScrollUpdateNotification ||
        scroll is ScrollEndNotification) {
      _release();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _scrolled,
        child: AnimatedBuilder(
          animation: _pull,
          // The desktop's scroll bar is not for here.
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: widget.child,
          ),
          builder: (context, child) => Transform.scale(
            scaleY: EdgeStretch.scaleOf(_pull.value),
            alignment: _pull.value < 0
                ? Alignment.topCenter
                : Alignment.bottomCenter,
            child: child,
          ),
        ),
      );
}
