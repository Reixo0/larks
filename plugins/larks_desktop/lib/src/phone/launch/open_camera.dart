import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/state.dart' show larksBridgeProvider;

import '../../core/state/reference_shell_controller.dart';

const _cameraEntry = 'org.larks.Camera';

/// How long a camera that was started has to show its window, before asking
/// again starts another.
const _starting = Duration(seconds: 3);
DateTime? _startedAt;

/// What opens the camera, or brings the open one forward: there is only ever
/// one. It reads what it needs now, so it can run after an unlock, when the
/// lock screen that asked is gone.
VoidCallback cameraOpener(WidgetRef ref) {
  final shell = ref.read(referenceShellProvider.notifier);
  final launcher = ref.read(appLauncherProvider);
  final repository = ref.read(desktopAppsRepositoryProvider);
  final bridge = ref.read(larksBridgeProvider);
  return () => unawaited(() async {
    final app = await repository.loadApplication(_cameraEntry);
    if (app != null) {
      final state = shell.state;
      final here = launcher.findOpenWindow(app, state.openAppWindows);
      if (here != null) {
        shell.focusWindow(here);
        shell.closeQuickSettings();
        return;
      }
      final onDesk = launcher.findOpenWindow(app, state.allOpenAppWindows);
      if (onDesk != null) {
        shell.sendToPhone(onDesk);
        return;
      }
    }
    final now = DateTime.now();
    final last = _startedAt;
    if (last != null && now.difference(last) < _starting) return;
    _startedAt = now;
    final started = app != null
        ? await launcher.launch(app)
        : bridge.launchApplication(const <String>['larks-camera']);
    if (started) {
      shell.closeQuickSettings();
    } else {
      _startedAt = null;
    }
  }());
}
