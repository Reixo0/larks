import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/models.dart';

import '../core/state/reference_shell_controller.dart';
import 'desktop_workspace.dart';

/// A window the desktop should switch desks for: the compositor gives no
/// focus to one on a hidden desk.
final deskWindowRequestProvider =
    NotifierProvider<DeskWindowRequest, LarksWindow?>(DeskWindowRequest.new);

class DeskWindowRequest extends Notifier<LarksWindow?> {
  @override
  LarksWindow? build() => null;

  void ask(LarksWindow window) => state = window;
  void done() => state = null;
}

/// Goes to [app]'s window when it is open on other desks only. Starting it
/// again would mostly raise that window where nobody sees it.
bool goToOtherDesk(WidgetRef ref, DesktopApp app) {
  final desktop = ref.read(desktopWorkspaceProvider);
  final launcher = ref.read(appLauncherProvider);
  final windows = ref.read(referenceShellProvider).desk.openAppWindows;
  bool here(int id) => switch (desktop.placements[id]) {
    final placement? =>
      placement.minimized || desktop.isPlacementOnActiveWorkspace(placement),
    null => true,
  };
  if (launcher.findOpenWindow(app, [
        for (final window in windows)
          if (here(window.objectId)) window,
      ]) !=
      null) {
    return false;
  }
  final there = launcher.findOpenWindow(app, [
    for (final window in windows)
      if (!here(window.objectId)) window,
  ]);
  if (there == null) return false;
  ref.read(deskWindowRequestProvider.notifier).ask(there);
  return true;
}
