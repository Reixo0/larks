import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';

import '../core/output/phone_desk.dart';
import '../core/state/desktop_visibility.dart';
import '../phone/shade/shade_launch.dart' show openPhoneSettingsFromShade;
import 'desktop_menu.dart';
import 'home/desk_items.dart';
import 'home/desk_items_controller.dart';
import 'home/desk_widget_picker.dart';

/// Opens the desktop's own menu for a right click, or a long press, on the
/// wallpaper of a monitor. Lies under every window.
class DesktopBackgroundMenu extends ConsumerWidget {
  const DesktopBackgroundMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open(Offset position) {
      final desks = ref.read(phoneDeskProvider)?.desks;
      if (desks != null &&
          !desks.any((desk) => desk.logicalRect.contains(position))) {
        return;
      }
      final l10n = context.l10n;
      final locked = ref.read(deskItemsProvider).locked;
      final desk = ref.read(deskItemsProvider.notifier);
      final anchor = Rect.fromCircle(center: position, radius: 25);
      showDesktopMenu(
        ref,
        anchor: anchor,
        groups: [
          [
            if (!locked) ...[
              DesktopMenuItem(
                icon: Icons.create_new_folder_outlined,
                label: l10n.deskMenuNewFolder,
                onSelected: () {
                  final id = newFolderId(ref.read(deskItemsProvider).items);
                  desk.add(
                    DeskItem(id: id, kind: DeskItemKind.folder),
                    at: position,
                  );
                  ref
                      .read(deskFolderRequestProvider.notifier)
                      .open(id, naming: true);
                },
              ),
              DesktopMenuItem(
                icon: Icons.sort_rounded,
                label: l10n.deskMenuArrange,
                onSelected: desk.arrange,
              ),
              DesktopMenuItem(
                icon: Icons.widgets_outlined,
                label: l10n.deskMenuWidgets,
                onSelected: () => showDeskWidgetPicker(ref),
              ),
            ],
            DesktopMenuItem(
              icon: locked
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded,
              label: locked ? l10n.deskMenuUnlock : l10n.deskMenuLock,
              onSelected: () => desk.lock(!locked),
            ),
            DesktopMenuItem(
              icon: Icons.palette_outlined,
              label: l10n.desktopMenuWallpaper,
              onSelected: () =>
                  unawaited(openPhoneSettingsFromShade(ref, 'monitor.look')),
            ),
            DesktopMenuItem(
              icon: Icons.desktop_windows_outlined,
              label: l10n.desktopMenuShowDesktop,
              onSelected: ref.read(desktopVisibleProvider.notifier).toggle,
            ),
            DesktopMenuItem(
              icon: Icons.settings_outlined,
              label: l10n.desktopMenuSettings,
              onSelected: () => unawaited(openPhoneSettingsFromShade(ref)),
            ),
          ],
        ],
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) => open(details.globalPosition),
      onLongPressStart: (details) => open(details.globalPosition),
    );
  }
}
