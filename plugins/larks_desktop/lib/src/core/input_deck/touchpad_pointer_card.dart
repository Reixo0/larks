import 'package:flutter/widgets.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart';

import '../../phone/theme/phone_scheme.dart';
import 'input_deck_surface.dart';

/// The pointer's speed and the way two fingers scroll, over the touchpad so
/// that a change can be tried at once.
class TouchpadPointerCard extends StatelessWidget {
  const TouchpadPointerCard({
    required this.settings,
    required this.onChanged,
    super.key,
  });

  final InputDeckSettings settings;
  final ValueChanged<InputDeckSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final style = TextStyle(
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w500,
      color: scheme.onSurface,
      decoration: TextDecoration.none,
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(l10n.inputDeckPointerSpeed, style: style)),
              Text(
                '${settings.pointerSpeed.toStringAsFixed(1)}×',
                style: style,
              ),
            ],
          ),
          const SizedBox(height: 8),
          _SpeedSlider(
            label: l10n.inputDeckPointerSpeed,
            value: settings.pointerSpeed,
            onChanged: (speed) =>
                onChanged(settings.copyWith(pointerSpeed: speed)),
          ),
          const SizedBox(height: 16),
          DeckButton(
            label: l10n.inputDeckNaturalScroll,
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            active: settings.naturalScroll,
            onTap: () => onChanged(
              settings.copyWith(naturalScroll: !settings.naturalScroll),
            ),
            child: Center(child: Text(l10n.inputDeckNaturalScroll)),
          ),
        ],
      ),
    );
  }
}

/// Material 3's slider: a thick track, split around an upright handle.
class _SpeedSlider extends StatefulWidget {
  const _SpeedSlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  static const double min = 0.5;
  static const double max = 3.5;
  static const double step = 0.1;

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_SpeedSlider> createState() => _SpeedSliderState();
}

class _SpeedSliderState extends State<_SpeedSlider> {
  void _set(double value) {
    final stepped = ((value / _SpeedSlider.step).round() * _SpeedSlider.step)
        .clamp(_SpeedSlider.min, _SpeedSlider.max);
    if ((stepped - widget.value).abs() > 0.01) widget.onChanged(stepped);
  }

  void _at(double x, double width) => _set(
    _SpeedSlider.min +
        (x / width).clamp(0.0, 1.0) * (_SpeedSlider.max - _SpeedSlider.min),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Semantics(
      slider: true,
      label: widget.label,
      value: widget.value.toStringAsFixed(1),
      onIncrease: () => _set(widget.value + _SpeedSlider.step),
      onDecrease: () => _set(widget.value - _SpeedSlider.step),
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (tap) => _at(tap.localPosition.dx, box.maxWidth),
          onHorizontalDragUpdate: (drag) =>
              _at(drag.localPosition.dx, box.maxWidth),
          child: CustomPaint(
            size: Size(box.maxWidth, 48),
            painter: _Track(
              share:
                  ((widget.value - _SpeedSlider.min) /
                          (_SpeedSlider.max - _SpeedSlider.min))
                      .clamp(0.0, 1.0),
              color: scheme.primary,
              rest: scheme.secondaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

class _Track extends CustomPainter {
  const _Track({required this.share, required this.color, required this.rest});

  final double share;
  final Color color;
  final Color rest;

  @override
  void paint(Canvas canvas, Size size) {
    const track = 16.0, handle = 4.0, gap = 6.0;
    final x = handle / 2 + share * (size.width - handle);
    final top = (size.height - track) / 2;
    void part(double left, double right, Color color, {required bool start}) {
      if (right - left < 2) return;
      const outer = Radius.circular(track / 2), inner = Radius.circular(2);
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          left,
          top,
          right,
          top + track,
          topLeft: start ? outer : inner,
          bottomLeft: start ? outer : inner,
          topRight: start ? inner : outer,
          bottomRight: start ? inner : outer,
        ),
        Paint()..color = color,
      );
    }

    part(0, x - handle / 2 - gap, color, start: true);
    part(x + handle / 2 + gap, size.width, rest, start: false);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x, size.height / 2),
          width: handle,
          height: 44,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_Track old) =>
      share != old.share || color != old.color || rest != old.rest;
}
