import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../home_grid_geometry.dart';
import '../launcher_profile.dart';
import '../launcher_tones.dart';

/// How many notifications each app has in its dot: Launcher3's
/// NotificationListener keeps one for every notification in the shade that is
/// not a group summary and has a title or text, by the app that posted it
/// (here its desktop entry). None with the dots off.
final homeNotificationDotsProvider = Provider<Map<String, int>>((ref) {
  final shown = ref.watch(
    shellSettingsProvider.select(
      (settings) => settings.home.layout.notificationDots,
    ),
  );
  if (!shown) return const {};
  final history = ref.watch(
    desktopNotificationsProvider.select((state) => state.history),
  );
  final counts = <String, int>{};
  for (final record in history) {
    final notification = record.notification;
    if (notification.groupSummary ||
        notification.desktopEntry.isEmpty ||
        (notification.summary.isEmpty && notification.body.isEmpty)) {
      continue;
    }
    final id = notification.desktopEntry.endsWith('.desktop')
        ? notification.desktopEntry
        : '${notification.desktopEntry}.desktop';
    counts[id] = (counts[id] ?? 0) + 1;
  }
  return counts;
});

/// The notifications [item]'s dot counts: an app's, or a folder's apps'
/// together. 0 shows no dot.
int homeItemNotifications(HomeGridItem item, Map<String, int> counts) {
  if (item.isFolder) {
    return item.folderApps.fold(
      0,
      (sum, app) => sum + homeItemNotifications(app, counts),
    );
  }
  return counts[item.app?.id] ?? 0;
}

/// Launcher3's notification dot (DotRenderer) over an icon: 0.228 of the
/// icon's 65 dp box across, centred where the diagonal from the middle to
/// the top right corner meets the circle shape (0.854, 0.146 of the box),
/// with a soft shadow. With Lawnchair's count in it, 0.348 across.
class HomeNotificationDot extends ConsumerWidget {
  const HomeNotificationDot({
    super.key,
    required this.item,
    required this.stack,
    this.icon,
  });

  final HomeGridItem item;

  /// The side of the square Stack this sits in, centred on the icon.
  final double stack;

  /// The side of the icon as drawn, when not home's.
  final double? icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(
      homeNotificationDotsProvider.select(
        (counts) => homeItemNotifications(item, counts),
      ),
    );
    if (count == 0) return const SizedBox.shrink();
    final counted = LauncherProfile.current.layout.notificationCount;
    // The icon's whole box (Lawnchair's 65 dp), whose shape fills 0.92.
    final box = icon == null ? HomeTileMetrics.iconBox : icon! / 0.92;
    // Launcher3's notificationDotColor.
    final color = LauncherTones.of(context).dot;
    final size = box * (counted ? 0.348 : 0.228);
    final offset = box * (0.854 - 0.5);
    return Positioned(
      left: stack / 2 + offset - size / 2,
      top: stack / 2 - offset - size / 2,
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0x33000000),
              blurRadius: math.max(1, size * 0.08),
              offset: Offset(0, size * 0.04),
            ),
          ],
        ),
        child: counted
            ? Center(
                child: Text(
                  // DotRenderer.MAX_COUNT.
                  '${math.min(count, 99)}',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: color.computeLuminance() > 0.4
                        ? const Color(0xde000000)
                        : const Color(0xffffffff),
                    fontSize: size * 0.65,
                    height: 1,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}
