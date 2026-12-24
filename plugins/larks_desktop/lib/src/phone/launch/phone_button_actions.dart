import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/state.dart'
    show larksBridgeProvider, screenshotSelectionProvider;

import '../state/unlock_then.dart';

/// What the phone does when larksd says its buttons asked for something.
///
/// Power pressed twice opens the camera (GestureLauncherService). On a locked
/// phone it asks to be unlocked first: Larks has no camera over the lock
/// screen. A short Power and Volume Down picks a part of the screen for a
/// screenshot, which the desktop shell answers itself while it is up.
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
          ref
              .read(unlockThenProvider.notifier)
              .run(
                () => bridge.launchApplication(const <String>['larks-camera']),
              );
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
        default:
          break;
      }
    });
  }

  @override
  void dispose() {
    unawaited(_shellActions.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
