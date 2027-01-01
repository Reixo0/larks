import 'package:flutter/material.dart';

import '../../phone/theme/phone_scheme.dart';

/// Marks where dragged items would land. A place left behind fades out, so
/// that a drag draws a short trail.
class DeskOutlines extends StatefulWidget {
  const DeskOutlines({super.key, required this.targets});

  final Set<Rect> targets;

  /// The outline of one cell on CapivaOS.
  static const Size single = Size(100, 98);

  @override
  State<DeskOutlines> createState() => _DeskOutlinesState();
}

class _DeskOutlinesState extends State<DeskOutlines> {
  final Set<Rect> _shown = {};

  @override
  Widget build(BuildContext context) {
    _shown.addAll(widget.targets);
    if (_shown.isEmpty) return const SizedBox.shrink();
    final still = MediaQuery.disableAnimationsOf(context);
    final color = phoneSchemeOf(context).primaryFixed;
    return Stack(
      children: [
        for (final rect in _shown)
          Positioned.fromRect(
            key: ValueKey(rect),
            rect: rect,
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: 0,
                end: widget.targets.contains(rect) ? 1 : 0,
              ),
              duration: still
                  ? Duration.zero
                  : Duration(
                      milliseconds: widget.targets.contains(rect) ? 167 : 250,
                    ),
              curve: Curves.easeOut,
              onEnd: () {
                if (mounted && !widget.targets.contains(rect)) {
                  setState(() => _shown.remove(rect));
                }
              },
              builder: (context, shown, _) =>
                  _outline(color.withValues(alpha: shown)),
            ),
          ),
      ],
    );
  }

  static Widget _outline(Color color) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      border: Border.all(width: 8, color: color),
    ),
  );
}
