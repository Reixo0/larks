import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/state/game_pad.dart';
import 'game_pad_link.dart';

/// While it is there, the shoulder triggers touch the game where its layout
/// says. It shows nothing and takes no touches itself.
class GameTriggerTouches extends StatefulWidget {
  const GameTriggerTouches({
    super.key,
    required this.pad,
    required this.link,
    required this.transform,
  });

  final GamePad pad;
  final GamePadLink link;

  /// How the screen is turned, the index of its `LarksOutputTransform`.
  final int transform;

  @override
  State<GameTriggerTouches> createState() => _GameTriggerTouchesState();
}

class _GameTriggerTouchesState extends State<GameTriggerTouches> {
  List<List<List<double>>> _touch = GamePadLink.noTouch;

  @override
  void didUpdateWidget(GameTriggerTouches old) {
    super.didUpdateWidget(old);
    if (!identical(old.link, widget.link)) old.link.touch = GamePadLink.noTouch;
  }

  @override
  void dispose() {
    widget.link.touch = GamePadLink.noTouch;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, box) {
        final Size(:width, :height) = box.biggest;
        _touch = triggerTouches(
          widget.pad.controls(wide: width > height),
          width,
          height,
          widget.transform,
        );
        scheduleMicrotask(() {
          if (mounted) widget.link.touch = _touch;
        });
        return const SizedBox.expand();
      },
    ),
  );
}
