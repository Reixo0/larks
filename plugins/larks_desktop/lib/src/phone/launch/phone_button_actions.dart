import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/state.dart'
    show larksBridgeProvider, screenshotSelectionProvider;
import 'package:larks_flutter_sdk/system_services.dart'
    show mediaPlayerServiceProvider;

import '../../core/output/phone_desk.dart';
import '../../core/state/reference_shell_controller.dart';
import '../../core/state/system_level_hud.dart';
import '../state/unlock_then.dart';
import 'open_camera.dart';

/// What the phone does when larksd says its buttons asked for something.
///
/// Power pressed twice opens the camera (GestureLauncherService). On a locked
/// phone it asks to be unlocked first: Larks has no camera over the lock
/// screen. A short Power and Volume Down picks a part of the screen for a
/// screenshot, which the desktop shell answers itself while it is up. A swipe
/// with three fingers and a shake do what the user picked for them.
class PhoneButtonActions extends ConsumerStatefulWidget {
  const PhoneButtonActions({super.key});

  @override
  ConsumerState<PhoneButtonActions> createState() => _PhoneButtonActionsState();
}

class _PhoneButtonActionsState extends ConsumerState<PhoneButtonActions> {
  late final StreamSubscription<LarksShellActionEvent> _shellActions;

  @override
  void initState() {
    super.initState();
    final bridge = ref.read(larksBridgeProvider);
    _shellActions = bridge.shellActions.listen((event) {
      final selection = ref.read(screenshotSelectionProvider.notifier);
      switch (event.action) {
        case LarksShellAction.openCamera:
          ref.read(unlockThenProvider.notifier).run(cameraOpener(ref));
        case LarksShellAction.screenshotPrepare:
          if (selection.prepare(event.requestId)) {
            bridge.screenshotPrepared(event.requestId);
          }
        case LarksShellAction.screenshotTextureReady:
          final textureId = event.textureId;
          if (textureId != null) {
            selection.textureReady(event.requestId, textureId);
          }
        case LarksShellAction.screenshotDone:
          selection.done(event.requestId);
        case LarksShellAction.wallpaper:
          // A monitor's desktop answers this one itself.
          if (ref.read(phoneDeskProvider) == null &&
              !ref.read(referenceShellProvider).lockLayerVisible) {
            bridge.launchApplication(const ['larks-phone-settings', 'style']);
          }
        case LarksShellAction.runAction:
          _run(event.run);
        default:
          break;
      }
    });
  }

  /// PhoneWindowManager's performKeyAction, for what is the shell's of it, by
  /// the numbers of hardware_keys_action_values.
  void _run(int action) {
    final shell = ref.read(referenceShellProvider.notifier);
    final state = ref.read(referenceShellProvider);
    if (state.lockLayerVisible) return;
    switch (action) {
      case 2:
        state.overviewVisible ? shell.closeOverview() : shell.openOverview();
      case 8:
        shell.switchToLastApp();
      case 10:
        shell.closeForegroundApp();
      case 11:
        unawaited(ref.read(mediaPlayerServiceProvider).playPause());
      case 16:
        ref.read(systemLevelHudProvider.notifier).toggleVolume();
    }
  }

  @override
  void dispose() {
    unawaited(_shellActions.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
