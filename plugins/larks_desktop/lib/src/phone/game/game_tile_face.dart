import 'package:flutter/material.dart' show ColorScheme;
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../theme/phone_scheme.dart';

/// A tile of the game menu, the size of EvolutionX's Game Space ones: a
/// round icon with its name under it, and its state where it has one.
class GameTileFace extends StatefulWidget {
  const GameTileFace({
    super.key,
    required this.icon,
    required this.title,
    this.svg,
    this.state,
    this.active = false,
    this.enabled = true,
    this.selected = false,
    this.onTap,
    this.onHold,
  });

  static const double height = 84;
  static const double circle = 48;

  final IconData icon;
  final String title;
  final String? svg;
  final String? state;
  final bool active;
  final bool enabled;

  /// What a controller is on.
  final bool selected;

  /// Without one it only shows, for the editor.
  final VoidCallback? onTap;

  /// The other thing it does, where a tap opens a panel.
  final VoidCallback? onHold;

  @override
  State<GameTileFace> createState() => _GameTileFaceState();
}

class _GameTileFaceState extends State<GameTileFace> {
  static const double _ring = 4;

  bool _pressed = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  Widget _icon(Color color) {
    final svg = widget.svg;
    return svg == null
        ? Icon(widget.icon, size: 24, color: color)
        : SvgPicture.string(
            svg,
            width: 24,
            height: 24,
            colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          );
  }

  Widget _face(ColorScheme scheme) {
    final dim = widget.enabled ? 1.0 : 0.38;
    final well = widget.active ? scheme.primary : scheme.surfaceEffect1;
    final state = widget.state;
    final label = TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      color: scheme.onSurface.withValues(alpha: dim),
    );
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: GameTileFace.circle,
          height: GameTileFace.circle,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _pressed
                ? Color.alphaBlend(
                    scheme.onSurface.withValues(alpha: 0.1),
                    well,
                  )
                : well,
          ),
          child: _icon(
            (widget.active ? scheme.onPrimary : scheme.onSurface).withValues(
              alpha: dim,
            ),
          ),
        ),
        if (widget.selected)
          Positioned(
            top: -_ring,
            child: Container(
              width: GameTileFace.circle + 2 * _ring,
              height: GameTileFace.circle + 2 * _ring,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(width: 2, color: scheme.onSurface),
              ),
            ),
          ),
        // Into the gaps, so that a long word stays whole.
        Positioned(
          top: GameTileFace.circle + 4,
          left: -4,
          right: -4,
          child: Column(
            children: [
              Text(
                widget.title,
                maxLines: state == null ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: label,
              ),
              if (state != null)
                Text(
                  state,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: label.copyWith(
                    fontWeight: FontWeight.w400,
                    color: scheme.onSurfaceVariant.withValues(alpha: dim),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final face = _face(phoneSchemeOf(context));
    final tap = widget.onTap;
    if (tap == null) return face;
    final enabled = widget.enabled;
    return Semantics(
      button: true,
      enabled: enabled,
      toggled: widget.active,
      label: widget.title,
      value: widget.state,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _press(true) : null,
        onTapUp: enabled ? (_) => _press(false) : null,
        onTapCancel: enabled ? () => _press(false) : null,
        onTap: enabled
            ? () {
                Haptic.switchToggle.play();
                tap();
              }
            : null,
        onLongPress: enabled && widget.onHold != null
            ? () {
                _press(false);
                Haptic.heavyClick.play();
                widget.onHold!();
              }
            : null,
        child: face,
      ),
    );
  }
}
