import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../motion/android_motion.dart';
import '../output/phone_desk.dart';
import '../state/input_deck.dart';

/// The touchpad's screen is dark, with the session still open. Ends with the
/// touchpad itself: a lock, a prompt or the monitor going brings the phone
/// back lit.
final touchpadScreenOffProvider = NotifierProvider<TouchpadScreenOff, bool>(
  TouchpadScreenOff.new,
);

class TouchpadScreenOff extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(inputDeckProvider.select((deck) => deck.activeOutput));
    // Holding the power button asks for a menu to look at.
    final actions = ref.watch(larksBridgeProvider).shellActions.listen((event) {
      if (event.action == LarksShellAction.powerMenu) set(false);
    });
    ref.onDispose(() => unawaited(actions.cancel()));
    return false;
  }

  void set(bool off) {
    if (off && ref.read(inputDeckProvider).activeOutput == null) return;
    state = off;
    // Pop-ups, such as a call's, go to the monitor.
    if (off) ref.read(activeShellPartProvider.notifier).note(ShellPart.desk);
  }
}

/// Black over all of the phone. Its panel lights nothing for black, while a
/// panel really switched off would take the touch with it and let the phone
/// go to sleep under the monitor.
class TouchpadScreenOffLayer extends ConsumerWidget {
  const TouchpadScreenOffLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final off = ref.watch(touchpadScreenOffProvider);
    return AnimatedSwitcher(
      duration: androidDuration(250),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: off
          ? _Dark(
              key: const ValueKey('dark'),
              bridge: ref.read(larksBridgeProvider),
              onWake: () =>
                  ref.read(touchpadScreenOffProvider.notifier).set(false),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _Dark extends StatefulWidget {
  const _Dark({required this.bridge, required this.onWake, super.key});

  final LarksBridge bridge;
  final VoidCallback onWake;

  @override
  State<_Dark> createState() => _DarkState();
}

class _DarkState extends State<_Dark> {
  static const _hintTime = Duration(seconds: 5);

  late final Timer _timer;
  bool _hint = true;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_hintTime, () => setState(() => _hint = false));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerCancel: (event) {
        if (event.kind == PointerDeviceKind.touch) {
          widget.bridge.acknowledgeInputDeckContactCancelled(event.device);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: widget.onWake,
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: Center(
            child: AnimatedOpacity(
              opacity: _hint ? 1 : 0,
              duration: androidDuration(500),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  context.l10n.touchpadScreenOffHint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.5,
                    color: Color(0xFF6B6B6B),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
