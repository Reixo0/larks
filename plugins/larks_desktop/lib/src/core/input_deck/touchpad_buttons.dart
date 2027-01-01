import 'package:flutter/material.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../phone/theme/phone_scheme.dart';
import '../motion/android_motion.dart';

/// The mouse's left, middle and right buttons under the touchpad. Each is down
/// for as long as a finger holds it, so that another finger on the touchpad
/// drags.
class TouchpadButtons extends StatelessWidget {
  const TouchpadButtons({required this.bridge, super.key});

  static const double height = 52;

  final LarksBridge bridge;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const round = Radius.circular(height / 2);
    const tight = Radius.circular(8);
    // Linux's button codes; the touchpad itself holds the left one as source 0.
    return Row(
      children: [
        for (final (index, (code, label, flex)) in [
          (0x110, l10n.touchpadLeft, 5),
          (0x112, l10n.touchpadMiddle, 3),
          (0x111, l10n.touchpadRight, 5),
        ].indexed) ...[
          if (index > 0) const SizedBox(width: 4),
          Expanded(
            flex: flex,
            child: _MouseButton(
              label: label,
              corners: BorderRadius.horizontal(
                left: index == 0 ? round : tight,
                right: index == 2 ? round : tight,
              ),
              onPressed: (pressed) =>
                  bridge.inputDeckButton(code, pressed, source: 1),
            ),
          ),
        ],
      ],
    );
  }
}

class _MouseButton extends StatefulWidget {
  const _MouseButton({
    required this.label,
    required this.corners,
    required this.onPressed,
  });

  final String label;
  final BorderRadius corners;
  final ValueChanged<bool> onPressed;

  @override
  State<_MouseButton> createState() => _MouseButtonState();
}

class _MouseButtonState extends State<_MouseButton> {
  final _fingers = <int>{};

  void _down(int pointer) {
    final first = _fingers.isEmpty;
    _fingers.add(pointer);
    if (!first) return;
    Haptic.click.play();
    widget.onPressed(true);
    setState(() {});
  }

  void _up(int pointer) {
    if (!_fingers.remove(pointer) || _fingers.isNotEmpty) return;
    widget.onPressed(false);
    setState(() {});
  }

  @override
  void dispose() {
    if (_fingers.isNotEmpty) widget.onPressed(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final held = _fingers.isNotEmpty;
    return Semantics(
      button: true,
      label: widget.label,
      onTap: () {
        widget.onPressed(true);
        widget.onPressed(false);
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => _down(event.pointer),
        onPointerUp: (event) => _up(event.pointer),
        onPointerCancel: (event) => _up(event.pointer),
        child: AnimatedContainer(
          duration: androidDuration(held ? 60 : 200),
          height: TouchpadButtons.height,
          decoration: BoxDecoration(
            color: held ? scheme.primaryContainer : scheme.surfaceContainerHigh,
            borderRadius: held ? BorderRadius.circular(14) : widget.corners,
          ),
        ),
      ),
    );
  }
}
