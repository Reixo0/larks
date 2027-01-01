import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_sdk/input.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../phone/theme/phone_scheme.dart';

/// The touchpad: one finger moves, a tap clicks, two fingers scroll or click
/// the other button, a tap and a held touch carries things.
class InputDeckTouchpad extends StatefulWidget {
  const InputDeckTouchpad({
    required this.bridge,
    required this.settings,
    super.key,
  });
  final LarksBridge bridge;
  final InputDeckSettings settings;

  @override
  State<InputDeckTouchpad> createState() => _InputDeckTouchpadState();
}

class _InputDeckTouchpadState extends State<InputDeckTouchpad>
    with SingleTickerProviderStateMixin {
  late final _contacts = _ContactGlow(this);
  late final _gestures = TouchpadGesture(
    motion: (dx, dy) => widget.bridge.moveInputDeckPointer(
      dx * widget.settings.pointerSpeed,
      dy * widget.settings.pointerSpeed,
    ),
    scroll: (dx, dy, stop) {
      final direction = widget.settings.naturalScroll ? -1.0 : 1.0;
      widget.bridge.scrollInputDeck(dx * direction, dy * direction, stop: stop);
    },
    button: (button, pressed) {
      if (pressed) Haptic.click.play();
      widget.bridge.inputDeckButton(button, pressed);
    },
  );

  @override
  void dispose() {
    _gestures.cancel();
    _contacts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.inputDeckTouchpadHint,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.kind != PointerDeviceKind.touch) return;
        _contacts.down(event.pointer, event.localPosition);
        _gestures.down(
          event.pointer,
          event.localPosition.dx,
          event.localPosition.dy,
          event.timeStamp,
        );
      },
      onPointerMove: (event) {
        _contacts.move(event.pointer, event.localPosition);
        _gestures.move(
          event.pointer,
          event.localPosition.dx,
          event.localPosition.dy,
          event.timeStamp,
        );
      },
      onPointerUp: (event) {
        _contacts.up(event.pointer);
        _gestures.up(event.pointer, event.timeStamp);
      },
      onPointerCancel: (event) {
        _contacts.up(event.pointer);
        _gestures.up(event.pointer, event.timeStamp, cancelled: true);
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: RepaintBoundary(
          child: CustomPaint(
            foregroundPainter: _ContactPainter(
              _contacts,
              phoneSchemeOf(context).primary,
            ),
            child: ColoredBox(
              color: phoneSchemeOf(context).surfaceContainer,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Soft light under each finger on the surface, fading after it lifts.
/// Contacts repaint only the painter; nothing rebuilds per pointer move.
class _ContactGlow extends ChangeNotifier {
  _ContactGlow(TickerProvider vsync) {
    _ticker = vsync.createTicker((_) => _advance());
  }

  static const _fade = Duration(milliseconds: 220);
  final _clock = Stopwatch()..start();
  final _contacts = <int, _Contact>{};
  late final Ticker _ticker;

  void down(int pointer, Offset position) {
    _contacts[pointer] = _Contact(position);
    notifyListeners();
  }

  void move(int pointer, Offset position) {
    final contact = _contacts[pointer];
    if (contact == null || contact.releasedAt != null) return;
    contact.position = position;
    notifyListeners();
  }

  void up(int pointer) {
    final contact = _contacts[pointer];
    if (contact == null || contact.releasedAt != null) return;
    contact.releasedAt = _clock.elapsed;
    if (!_ticker.isActive) _ticker.start();
  }

  void _advance() {
    final now = _clock.elapsed;
    _contacts.removeWhere(
      (_, contact) =>
          contact.releasedAt != null && now - contact.releasedAt! >= _fade,
    );
    if (!_contacts.values.any((contact) => contact.releasedAt != null)) {
      _ticker.stop();
    }
    notifyListeners();
  }

  void paint(Canvas canvas, Color color) {
    final now = _clock.elapsed;
    for (final contact in _contacts.values) {
      final released = contact.releasedAt;
      final strength = released == null
          ? 1.0
          : 1 - (now - released).inMicroseconds / _fade.inMicroseconds;
      if (strength <= 0) continue;
      final bounds = Rect.fromCircle(center: contact.position, radius: 56);
      canvas.drawCircle(
        contact.position,
        56,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: 0.30 * strength),
              color.withValues(alpha: 0.10 * strength),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(bounds),
      );
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

class _Contact {
  _Contact(this.position);
  Offset position;
  Duration? releasedAt;
}

class _ContactPainter extends CustomPainter {
  _ContactPainter(this.contacts, this.color) : super(repaint: contacts);
  final _ContactGlow contacts;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => contacts.paint(canvas, color);

  @override
  bool shouldRepaint(_ContactPainter oldDelegate) =>
      contacts != oldDelegate.contacts || color != oldDelegate.color;
}
