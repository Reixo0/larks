import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart' show larksBridgeProvider;

/// Android's screen flash (FlashNotificationsController): a colour over the
/// whole screen, twice for a notification that alerts, and for as long as an
/// alarm rings. The camera's light flashes from larksd.
class ScreenFlashLayer extends ConsumerStatefulWidget {
  const ScreenFlashLayer({super.key});

  @override
  ConsumerState<ScreenFlashLayer> createState() => _ScreenFlashLayerState();
}

class _ScreenFlashLayerState extends ConsumerState<ScreenFlashLayer> {
  static const Duration _fade = Duration(milliseconds: 200);

  /// SCREEN_DEFAULT_DELAY_MS: after the camera's light.
  static const Duration _delay = Duration(milliseconds: 300);
  static const Duration _on = Duration(milliseconds: 350);
  static const Duration _off = Duration(milliseconds: 250);
  static const Duration _alarm = Duration(milliseconds: 700);

  /// No alarm flashes for longer.
  static const Duration _longest = Duration(minutes: 5);

  late final StreamSubscription<DesktopNotificationEvent> _events;
  final Set<int> _alarms = <int>{};
  Timer? _next;
  bool _lit = false;

  /// Kept until the last fade is over; the layer is gone otherwise.
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _events = ref.read(larksBridgeProvider).notificationEvents.listen(_handle);
  }

  @override
  void dispose() {
    unawaited(_events.cancel());
    _next?.cancel();
    super.dispose();
  }

  void _handle(DesktopNotificationEvent event) {
    final posted = event.notification;
    if (event.kind == DesktopNotificationEventKind.closed || posted == null) {
      _alarms.remove(event.notificationId);
      return;
    }
    if (posted.ringingAlarm) {
      if (_alarms.add(posted.id)) _flash(alarm: true);
      return;
    }
    _alarms.remove(posted.id);
    final quiet = ref.read(shellSettingsProvider).notifications.doNotDisturb;
    final alerts = switch (posted.urgency) {
      DesktopNotificationUrgency.low => false,
      DesktopNotificationUrgency.normal => !quiet,
      DesktopNotificationUrgency.critical => true,
    };
    if (posted.alert && alerts) _flash(alarm: false);
  }

  void _flash({required bool alarm}) {
    if (!ref.read(shellSettingsProvider).notifications.screenFlash) return;
    // A dark screen stays dark, and one round is enough.
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    if (ref.read(larksBridgeProvider).ambientDisplayActive) return;
    if (_shown && !alarm) return;
    _next?.cancel();
    final until = DateTime.now().add(_longest);
    var left = 2;
    void turn() {
      final more = alarm
          ? _alarms.isNotEmpty && DateTime.now().isBefore(until)
          : left > 0;
      if (!more) {
        _next = Timer(_fade, () => setState(() => _shown = false));
        return;
      }
      left -= 1;
      setState(() => _lit = true);
      _next = Timer(alarm ? _alarm : _on, () {
        setState(() => _lit = false);
        _next = Timer(alarm ? _alarm : _off, turn);
      });
    }

    setState(() {
      _shown = true;
      _lit = false;
    });
    _next = Timer(_delay, turn);
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    final color = Color(
      ref.watch(
        shellSettingsProvider.select(
          (s) => s.notifications.screenFlashColor.argb,
        ),
      ),
    );
    return Positioned.fill(
      child: IgnorePointer(
        // The colour's own alpha fades: no layer of its own is needed.
        child: AnimatedContainer(
          duration: _fade,
          color: _lit ? color : color.withValues(alpha: 0),
        ),
      ),
    );
  }
}
