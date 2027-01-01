import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/taskbar.dart';

import '../core/state/reference_shell_controller.dart';
import 'desktop_menu.dart';
import 'home/desk_items.dart';
import 'home/desk_items_controller.dart';

/// The menu of an application in the launcher or on the taskbar.
///
/// [id] is its recent id, null when the catalog does not know the window;
/// [onLaunched] runs before anything opens, so that a panel can close.
void showDesktopApplicationMenu(
  WidgetRef ref, {
  required BuildContext context,
  required String? id,
  required String appId,
  required Rect anchor,
  required VoidCallback onLaunch,
  List<int> windowIds = const [],
  VoidCallback? onLaunched,
}) {
  final l10n = context.l10n;
  final app = _desktopApp(ref, id);
  final pins = ref.read(taskbarPinsProvider.notifier);
  final controller = ref.read(referenceShellProvider.notifier);
  final launcher = ref.read(appLauncherProvider);
  final bridge = ref.read(larksBridgeProvider);
  final desk = ref.read(deskItemsProvider);
  final windows = [
    for (final window in ref.read(referenceShellProvider).desk.openAppWindows)
      if (windowIds.contains(window.objectId)) window,
  ];
  showDesktopMenu(
    ref,
    anchor: anchor,
    header: [
      if (windows.isNotEmpty) ...[
        if (windows.any((window) => !window.minimized))
          DesktopMenuItem(
            icon: Icons.minimize_rounded,
            label: l10n.settingsShortcutActionMinimizeWindow,
            onSelected: () => windows
                .where((window) => !window.minimized)
                .forEach(bridge.minimizeWindow),
          )
        else
          DesktopMenuItem(
            icon: Icons.crop_square_rounded,
            label: l10n.desktopMenuOpen,
            onSelected: onLaunch,
          ),
        DesktopMenuItem(
          icon: Icons.close_rounded,
          label: windows.length == 1
              ? l10n.desktopMenuCloseWindow
              : l10n.desktopMenuCloseAll,
          onSelected: () => windows.forEach(controller.closeWindow),
        ),
      ],
    ],
    groups: [
      if (app != null)
        [
          for (final action in app.actions.take(4))
            DesktopMenuItem(
              icon: Icons.subdirectory_arrow_right_rounded,
              label: action.name,
              onSelected: () {
                onLaunched?.call();
                unawaited(launcher.launchAction(app, action));
              },
            ),
        ],
      [
        if (windows.isEmpty)
          DesktopMenuItem(
            icon: Icons.open_in_new_rounded,
            label: l10n.desktopMenuOpen,
            onSelected: onLaunch,
          )
        // Android keeps one window for each of its applications.
        else if (app != null && app.androidPackage == null)
          DesktopMenuItem(
            icon: Icons.add_box_outlined,
            label: l10n.desktopMenuNewWindow,
            onSelected: () {
              onLaunched?.call();
              unawaited(launcher.launchNewWindow(app));
            },
          ),
        if (id != null)
          pins.contains(appId)
              ? DesktopMenuItem(
                  icon: Icons.push_pin_rounded,
                  label: l10n.desktopMenuUnpin,
                  onSelected: () => pins.toggle(appId),
                )
              : DesktopMenuItem(
                  icon: Icons.push_pin_outlined,
                  label: l10n.desktopMenuPin,
                  onSelected: () => pins.toggle(appId),
                ),
        if (id != null && !desk.locked)
          deskHolds(desk.items, appId)
              ? DesktopMenuItem(
                  icon: Icons.close_rounded,
                  label: l10n.deskMenuRemove,
                  onSelected: () => ref
                      .read(deskItemsProvider.notifier)
                      .change((items) => deskWithout(items, appId)),
                )
              : DesktopMenuItem(
                  icon: Icons.add_to_queue_rounded,
                  label: l10n.deskMenuAdd,
                  onSelected: () => ref
                      .read(deskItemsProvider.notifier)
                      .add(DeskItem.app(appId)),
                ),
        if (app != null)
          DesktopMenuItem(
            icon: Icons.info_rounded,
            label: l10n.homeMenuAppInfo,
            onSelected: () {
              onLaunched?.call();
              final package = app.androidPackage;
              bridge.launchApplication([
                'larks-phone-settings',
                package == null ? 'apps' : 'android-app:$package',
              ]);
            },
          ),
      ],
    ],
  );
}

DesktopApp? _desktopApp(WidgetRef ref, String? id) {
  if (id == null) return null;
  for (final item
      in ref.read(homeGridControllerProvider).value?.known ??
          const <HomeGridItem>[]) {
    final app = item.app;
    if (app != null && desktopApplicationRecentId(app.id) == id) return app;
  }
  return null;
}
