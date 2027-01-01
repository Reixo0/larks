import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/theme.dart';
import 'package:larks_flutter_sdk/wallpaper.dart';

import 'phone_desk.dart';

/// The colours of the monitor's own wallpaper; the last ones while another is
/// being read.
final _deskWallpaperAccentProvider = FutureProvider<WallpaperAccent>((
  ref,
) async {
  final name = ref.watch(
    phoneDeskProvider.select((split) => split?.desks.first.name),
  );
  final resource = ref.watch(
    wallpaperControllerProvider.select(
      (state) => name == null
          ? state.assignment.all
          : state.assignment.forOutput(name),
    ),
  );
  final color = await ref.watch(wallpaperAccentExtractorProvider)(resource);
  return color == null
      ? WallpaperAccent.resolvedFallback
      : WallpaperAccent(color);
});

final _deskAccentProvider = Provider<Color>((ref) {
  final phone = ref.watch(shellAccentProvider.select((accent) => accent.color));
  final (source, color) = ref.watch(
    shellSettingsProvider.select(
      (settings) => (
        settings.appearance.monitorAccent,
        settings.appearance.monitorAccentColor,
      ),
    ),
  );
  return switch (source) {
    MonitorAccent.phone => phone,
    MonitorAccent.wallpaper =>
      ref.watch(_deskWallpaperAccentProvider).value?.color ?? phone,
    MonitorAccent.custom => color,
  };
});

/// [theme] as a monitor beside the phone shows it: its own corners, colours
/// and light or dark.
ShellThemeData deskShellTheme(WidgetRef ref, ShellThemeData theme) {
  final appearance = ref.watch(
    shellSettingsProvider.select((settings) => settings.appearance),
  );
  final light = switch (appearance.monitorTheme) {
    MonitorTheme.light => true,
    MonitorTheme.dark => false,
    MonitorTheme.phone =>
      appearance.colorSchemePreference.effectiveBrightness == Brightness.light,
  };
  return theme.copyWith(
    colors: light ? ShellColorScheme.light : ShellColorScheme.dark,
    accent: ref.watch(_deskAccentProvider),
    cornerRadiusScale: appearance.monitorCornerRadiusScale,
    // The glass has a side of its own; on a monitor it goes with the theme.
    glass: theme.glass.copyWith(
      appearance: light
          ? ShellGlassAppearance.light
          : ShellGlassAppearance.dark,
    ),
  );
}
