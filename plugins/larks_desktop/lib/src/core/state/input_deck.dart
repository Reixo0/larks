import 'dart:async';

import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../output/phone_desk.dart';
import 'reference_shell_state.dart';

final inputDeckProvider =
    NotifierProvider<InputDeckController, InputDeckSnapshot>(
      InputDeckController.new,
    );

/// The phone is a phone again beside the monitor, until that one goes.
final touchpadPausedProvider = NotifierProvider<TouchpadPaused, bool>(
  TouchpadPaused.new,
);

class TouchpadPaused extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool paused) => state = paused;
}

class InputDeckController extends Notifier<InputDeckSnapshot> {
  String? _requested;
  var _disposed = false;
  var _configured = false;

  @override
  InputDeckSnapshot build() {
    _disposed = false;
    _configured = false;
    final bridge = ref.watch(larksBridgeProvider);
    final timer = bridge.useControlSocket
        ? Timer.periodic(
            const Duration(seconds: 3),
            (_) => bridge.readInputDeck(),
          )
        : null;
    final subscription = bridge.inputDeckStates.listen((snapshot) {
      state = snapshot;
      if (!snapshot.available) {
        ref.read(touchpadPausedProvider.notifier).set(false);
      }
      _reconcile(snapshot);
    });
    ref.listen(touchpadPausedProvider, (_, _) => _reconcile(state));
    ref.listen(
      shellSettingsProvider.select((settings) => settings.inputDeck),
      (_, _) => _reconcile(state),
    );
    // A prompt on the phone, such as the password one, needs the screen as a
    // screen: the touchpad and keyboard step aside until it is answered.
    ref.listen(
      shellControllerProvider.select(_prompted),
      (_, _) => _reconcile(state),
    );
    ref.onDispose(() {
      _disposed = true;
      timer?.cancel();
      unawaited(subscription.cancel());
      bridge.releaseInputDeck();
      bridge.configureInputDeck(null);
    });
    scheduleMicrotask(() {
      if (!_disposed) bridge.readInputDeck();
    });
    return const InputDeckSnapshot();
  }

  bool _prompted(ShellState shell) {
    final split = ref.read(phoneDeskProvider);
    return shell.layerSurfaces.any(
      (surface) =>
          ReferenceShellState.isSystemOverlay(surface) &&
          !(split?.onDesk(surface) ?? false),
    );
  }

  void _reconcile(InputDeckSnapshot snapshot) {
    final preferences = ref.read(shellSettingsProvider).inputDeck;
    final output = preferences.desiredOutput(
      touchOutputs: snapshot.touchOutputs,
      available: snapshot.available && !ref.read(touchpadPausedProvider),
      locked: snapshot.locked || _prompted(ref.read(shellControllerProvider)),
    );
    if (_configured && output == _requested) return;
    _configured = true;
    _requested = output;
    ref.read(larksBridgeProvider).configureInputDeck(output);
  }

  /// Back to a phone. The next monitor makes it a touchpad again.
  void stop() {
    ref.read(larksBridgeProvider).releaseInputDeck();
    ref.read(touchpadPausedProvider.notifier).set(true);
  }

  void start() {
    final settings = ref.read(shellSettingsProvider).inputDeck;
    final output = state.touchOutput;
    if (!settings.enabled ||
        !state.touchOutputs.contains(settings.outputName)) {
      if (output == null) return;
      ref
          .read(shellSettingsProvider.notifier)
          .setInputDeck(settings.copyWith(enabled: true, outputName: output));
    }
    ref.read(touchpadPausedProvider.notifier).set(false);
  }
}
