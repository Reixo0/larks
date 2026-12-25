import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../shade/quick_settings_dialogs.dart' show QsDialogButton;
import '../theme/phone_scheme.dart';
import 'game_menu_link.dart';
import 'glide_box.dart';
import 'pad_spots.dart';

/// The keyboard's way through the game menu and its panels.
Map<ShortcutActivator, VoidCallback> gameMenuShortcuts(
  void Function(GameMenuKey key) onKey,
) => <ShortcutActivator, VoidCallback>{
  for (final (key, step) in const [
    (LogicalKeyboardKey.escape, GameMenuKey.back),
    (LogicalKeyboardKey.arrowUp, GameMenuKey.up),
    (LogicalKeyboardKey.arrowDown, GameMenuKey.down),
    (LogicalKeyboardKey.arrowLeft, GameMenuKey.left),
    (LogicalKeyboardKey.arrowRight, GameMenuKey.right),
    (LogicalKeyboardKey.enter, GameMenuKey.accept),
  ])
    SingleActivator(key): () => onKey(step),
};

/// One of quick settings' panels over the game menu, which hands it the
/// controller's keys. The panels are made for touch: this goes through
/// whatever in them can be tapped, with a ring around the one it is on.
class GamePanel extends StatefulWidget {
  const GamePanel({
    super.key,
    required this.onClose,
    required this.ringed,
    required this.child,
  });

  final VoidCallback onClose;

  /// Opened with a controller: the ring is there from the start.
  final bool ringed;
  final Widget child;

  @override
  State<GamePanel> createState() => GamePanelState();
}

class GamePanelState extends State<GamePanel> {
  final _ring = GlideControl();

  Element? _on;

  /// Where [_on] was, for when it goes: a device that is no longer listed.
  Rect? _was;

  @override
  void initState() {
    super.initState();
    if (widget.ringed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _on != null) return;
        final spots = _spots();
        if (spots.isEmpty) return;
        // Done may be at the top.
        _go(
          spots.firstWhere(
            (spot) =>
                spot.findAncestorWidgetOfExactType<QsDialogButton>() == null,
            orElse: () => spots.first,
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  void close() => widget.onClose();

  /// Everything to tap now, from the top.
  List<Element> _spots() {
    final found = <Element>[];
    void visit(Element element) {
      final widget = element.widget;
      if (widget is Offstage && widget.offstage ||
          widget is IgnorePointer && widget.ignoring ||
          widget is AbsorbPointer && widget.absorbing) {
        return;
      }
      if (widget is GestureDetector &&
          widget.onTap != null &&
          _rectOf(element) != null) {
        found.add(element);
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  Rect? _rectOf(Element? element) {
    if (element == null || !element.mounted) return null;
    final box = element.renderObject;
    final panel = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    if (box.size.isEmpty || panel == null) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(panel),
      Offset.zero & box.size,
    );
  }

  void _go(Element spot) {
    _on = spot;
    _was = _rectOf(spot);
    _ring.go();
    unawaited(
      Scrollable.ensureVisible(
        spot,
        alignment: 0.5,
        duration: const Duration(milliseconds: 150),
      ),
    );
  }

  void key(GameMenuKey key) {
    if (!mounted) return;
    if (key == GameMenuKey.back) {
      close();
      return;
    }
    final spots = _spots();
    if (spots.isEmpty) return;
    var at = _on == null ? -1 : spots.indexOf(_on!);
    if (at < 0) {
      // Not on anything yet, or that is gone: the nearest to where it was.
      final was = _was;
      at = 0;
      if (was != null) {
        double away(Element spot) =>
            (_rectOf(spot)!.center - was.center).distanceSquared;
        for (var i = 1; i < spots.length; i++) {
          if (away(spots[i]) < away(spots[at])) at = i;
        }
      }
      Haptic.tick.play();
      _go(spots[at]);
      return;
    }
    if (key == GameMenuKey.accept) {
      Haptic.click.play();
      (spots[at].widget as GestureDetector).onTap!();
      return;
    }
    final next = spotToward(
      [
        for (final spot in spots)
          if (_rectOf(spot)! case final rect)
            (
              left: rect.left,
              top: rect.top,
              right: rect.right,
              bottom: rect.bottom,
            ),
      ],
      at,
      dx: switch (key) {
        GameMenuKey.left => -1,
        GameMenuKey.right => 1,
        _ => 0,
      },
      dy: switch (key) {
        GameMenuKey.up => -1,
        GameMenuKey.down => 1,
        _ => 0,
      },
    );
    if (next == at) return;
    Haptic.tick.play();
    _go(spots[next]);
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: gameMenuShortcuts(key),
    child: Focus(
      autofocus: true,
      child: GlideBox(
        control: _ring,
        target: (box) => outlineOf(_on, box),
        color: phoneSchemeOf(context).onSurface,
        // The list is drawn by itself as it scrolls: the ring goes along.
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (_) {
            _ring.follow();
            return false;
          },
          child: widget.child,
        ),
      ),
    ),
  );
}
