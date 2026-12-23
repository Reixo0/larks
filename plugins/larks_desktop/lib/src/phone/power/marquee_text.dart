import 'dart:async';

import 'package:flutter/widgets.dart';

/// One line of text that slides past when it does not fit, with Compose's
/// basicMarquee defaults: a 1200 ms wait, 30 dp a second, a gap of a third
/// of the width, three times over. Text that fits never animates.
class MarqueeText extends StatelessWidget {
  const MarqueeText(this.text, {required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final full = DefaultTextStyle.of(context).style.merge(style);
      final painter = TextPainter(
        text: TextSpan(text: text, style: full),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      if (width <= constraints.maxWidth ||
          MediaQuery.disableAnimationsOf(context)) {
        return Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      }
      return _Sliding(
        key: ValueKey<(String, double)>((text, constraints.maxWidth)),
        text: text,
        style: style,
        gap: constraints.maxWidth / 3,
        distance: width + constraints.maxWidth / 3,
      );
    },
  );
}

class _Sliding extends StatefulWidget {
  const _Sliding({
    required this.text,
    required this.style,
    required this.gap,
    required this.distance,
    super.key,
  });

  final String text;
  final TextStyle style;
  final double gap;
  final double distance;

  @override
  State<_Sliding> createState() => _SlidingState();
}

class _SlidingState extends State<_Sliding>
    with SingleTickerProviderStateMixin {
  static const Duration _wait = Duration(milliseconds: 1200);
  static const double _speed = 30;
  static const int _times = 3;

  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (widget.distance / _speed * 1000).round()),
  )..addStatusListener(_passed);
  Timer? _timer;
  int _passes = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_wait, () => _slide.forward(from: 0));
  }

  void _passed(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    // The second copy now stands where the first one started.
    _slide.value = 0;
    if (++_passes < _times) {
      _timer = Timer(_wait, () => _slide.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = Text(
      widget.text,
      maxLines: 1,
      softWrap: false,
      style: widget.style,
    );
    return RepaintBoundary(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _slide,
          builder: (context, child) => Transform.translate(
            offset: Offset(-widget.distance * _slide.value, 0),
            child: child,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            clipBehavior: Clip.none,
            child: Row(
              children: <Widget>[
                line,
                SizedBox(width: widget.gap),
                ExcludeSemantics(child: line),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
