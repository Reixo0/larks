import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../core/state/game_pad.dart';
import '../../core/state/game_pad_touches.dart';
import 'game_pad_area.dart';
import 'game_pad_face.dart';
import 'game_pad_link.dart';

/// The on-screen controller over the game. Only its controls take touches;
/// between them the game gets its own.
class GamePadOverlay extends StatelessWidget {
  const GamePadOverlay({super.key, required this.pad, required this.link});

  final GamePad pad;
  final GamePadLink link;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => _Controls(
      pad: pad,
      link: link,
      controls: pad.controls(wide: box.maxWidth > box.maxHeight),
      size: box.biggest,
    ),
  );
}

class _Controls extends StatefulWidget {
  const _Controls({
    required this.pad,
    required this.link,
    required this.controls,
    required this.size,
  });

  final GamePad pad;
  final GamePadLink link;
  final List<PadControl> controls;
  final Size size;

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  late PadTouches _touches;
  late List<ValueNotifier<PadLook>> _looks;

  /// Where the sticks that start anywhere were last, to fade there.
  final _bases = <int, PadPoint>{};
  int _felt = 0;

  @override
  void initState() {
    super.initState();
    _begin();
    gamePadTakes = _takes;
  }

  bool _takes(Offset global) =>
      context.findRenderObject() is RenderBox && _touches.takes(_at(global));

  void _begin() {
    _touches = PadTouches(
      widget.controls,
      widget.size.width,
      widget.size.height,
      areas: widget.link.areas.value,
    );
    _bases.clear();
    _looks = [
      for (var each = 0; each < widget.controls.length; each++)
        ValueNotifier(_touches.look(each)),
    ];
    _felt = 0;
  }

  void _end() {
    for (final look in _looks) {
      look.dispose();
    }
  }

  @override
  void didUpdateWidget(_Controls old) {
    super.didUpdateWidget(old);
    if (!identical(old.link, widget.link)) old.link.send(PadTouches.rest);
    if (old.size == widget.size && old.pad == widget.pad) return;
    widget.link.send(PadTouches.rest);
    _end();
    _begin();
  }

  @override
  void dispose() {
    // Fingers still on it no longer count.
    widget.link.send(PadTouches.rest);
    if (gamePadTakes == _takes) gamePadTakes = null;
    _end();
    super.dispose();
  }

  PadPoint _at(Offset global) {
    final at = (context.findRenderObject()! as RenderBox).globalToLocal(global);
    return (x: at.dx, y: at.dy);
  }

  void _changed() {
    widget.link.send(_touches.line);
    if (_touches.presses != _felt) {
      _felt = _touches.presses;
      if (widget.pad.vibrate) Haptic.tick.play();
    }
    for (var each = 0; each < _looks.length; each++) {
      final look = _touches.look(each);
      if (look.base case final base?) _bases[each] = base;
      _looks[each].value = look;
    }
    if (_touches.areas != widget.link.areas.value) {
      // What takes touches is not the same any more.
      setState(() => widget.link.areas.value = _touches.areas);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (final (at, control) in widget.controls.indexed)
        if (control.kind != PadKind.touch) _placed(at, control),
    ],
  );

  Widget _placed(int at, PadControl control) {
    final middle = _touches.middleOf(at);
    final floats = _touches.floats(at);
    final (:w, :h) = control.reachWith(areas: _touches.areas);
    final face = control.extent;
    // An area may be larger than the screen, and leaves its edges alone.
    final edge = floats ? PadTouches.edge : 0.0;
    final reach =
        Rect.fromCenter(
          center: Offset(middle.x, middle.y),
          width: w,
          height: h,
        ).intersect(
          Rect.fromLTRB(
            0,
            edge,
            widget.size.width,
            math.max(edge, widget.size.height - edge),
          ),
        );
    return Positioned.fromRect(
      rect: reach,
      child: ShellInputRegion(
        debugLabel: 'On-screen controller',
        child: RawGestureDetector(
          // At once, before the strips for Back and home under it.
          gestures: {
            EagerGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                  EagerGestureRecognizer.new,
                  (_) {},
                ),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              _touches.down(
                event.pointer,
                _at(event.position),
                event.timeStamp.inMilliseconds,
              );
              _changed();
            },
            onPointerMove: (event) {
              _touches.move(event.pointer, _at(event.position));
              _changed();
            },
            onPointerUp: (event) {
              _touches.up(event.pointer);
              _changed();
            },
            onPointerCancel: (event) {
              _touches.up(event.pointer);
              _changed();
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: middle.x - face.w / 2 - reach.left,
                  top: middle.y - face.h / 2 - reach.top,
                  child: RepaintBoundary(
                    child: ValueListenableBuilder(
                      valueListenable: _looks[at],
                      builder: (context, look, _) => Transform.translate(
                        offset: switch (look.base ??
                            (floats ? _bases[at] : null)) {
                          final base? => Offset(
                            base.x - middle.x,
                            base.y - middle.y,
                          ),
                          null => Offset.zero,
                        },
                        // One that starts anywhere shows under the finger only.
                        child: AnimatedOpacity(
                          opacity: floats && look.base == null ? 0 : 1,
                          duration: Duration(
                            milliseconds: look.base == null ? 160 : 60,
                          ),
                          child: PadFace(
                            control: control,
                            labels: widget.pad.labels,
                            opacity: widget.pad.opacity,
                            look: look,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
