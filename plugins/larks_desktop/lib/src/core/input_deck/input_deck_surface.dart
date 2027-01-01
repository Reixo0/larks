import 'package:flutter/widgets.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../phone/theme/phone_scheme.dart';
import '../motion/android_motion.dart';

/// A button of the touchpad: Material 3's, whose corners tighten while it is
/// pressed.
class DeckButton extends StatefulWidget {
  const DeckButton({
    required this.label,
    required this.onTap,
    required this.child,
    this.active = false,
    this.enabled = true,
    this.width,
    this.height = 48,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool active;
  final bool enabled;
  final double? width;
  final double height;
  final EdgeInsets padding;

  @override
  State<DeckButton> createState() => _DeckButtonState();
}

class _DeckButtonState extends State<DeckButton> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final well = widget.active
        ? scheme.primary
        : scheme.surfaceContainerHighest;
    final content = widget.active ? scheme.onPrimary : scheme.onSurface;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      toggled: widget.active,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.enabled ? widget.onTap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.enabled ? (_) => _press(true) : null,
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: widget.enabled
            ? () {
                Haptic.click.play();
                widget.onTap();
              }
            : null,
        child: AnimatedContainer(
          duration: androidDuration(150),
          curve: AndroidInterpolators.emphasizedDecelerate,
          width: widget.width,
          height: widget.height,
          padding: widget.padding,
          alignment: widget.width == null ? null : Alignment.center,
          decoration: BoxDecoration(
            color: _pressed
                ? Color.alphaBlend(content.withValues(alpha: 0.1), well)
                : well,
            borderRadius: BorderRadius.circular(
              _pressed ? 14 : widget.height / 2,
            ),
          ),
          child: IconTheme(
            data: IconThemeData(
              size: 24,
              color: content.withValues(alpha: widget.enabled ? 1 : 0.38),
            ),
            child: DefaultTextStyle(
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w500,
                color: content,
                decoration: TextDecoration.none,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
