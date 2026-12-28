import 'package:flutter/widgets.dart';

import '../core/color/monet/monet.dart';

import 'package:larks_flutter_sdk/shell_theme.dart';

import '../phone/theme/phone_scheme.dart';

/// Launcher3's colours from Android's system palette, as Lawnchair 16
/// resolves them (ColorTokens.kt). The palettes are Monet's from the accent
/// seed (the wallpaper's colour, or the user's) in the phone's palette
/// style: Accent1-3 are the primary, secondary and tertiary palettes,
/// Neutral1-2 the neutral and neutral variant ones, shade N00 tone 100 - N.
/// On Larks's dark default every tone below reproduces the colour sampled
/// from Lawnchair 16 on the emulator.
@immutable
class LauncherTones {
  LauncherTones._(DynamicScheme scheme, {required bool dark})
    // Notification dot: system_accent3_100 dark, 200 light
    // (notification_dot_color_dark/light).
    : dot = _tone(scheme.tertiaryPalette, dark ? 90 : 80),
      // Closed folder circle: Neutral1_900 at L* 12 dark, Accent2_200 light
      // (FolderPreviewColor), opaque
      // (config_default_folder_preview_background_opacity 1.0).
      folderPreview = _tone(
        dark ? scheme.neutralPalette : scheme.secondaryPalette,
        dark ? 12 : 80,
      ),
      // Open folder card: Neutral2_900 at L* 12 dark, Neutral1_50 at L* 94
      // light (FolderBackgroundColor).
      folderBackground = _tone(
        dark ? scheme.neutralVariantPalette : scheme.neutralPalette,
        dark ? 12 : 94,
      ),
      // Drag panels, outlines and the Remove pill: Accent1_100 over a dark
      // wallpaper (WorkspaceAccentColor).
      workspaceAccent = _tone(scheme.primaryPalette, 90),
      // Text on the hovered Remove pill: Accent1_900 over a dark wallpaper
      // (DropTargetHoverTextColor; not red).
      dropTargetHoverText = _tone(scheme.primaryPalette, 10),
      // The drag scrim over the wallpaper: Neutral1_900
      // (WallpaperPopupScrim).
      dragScrim = _tone(scheme.neutralPalette, 10),
      // App and options popups: Neutral2_800 dark, Accent2_50 light
      // (PopupColorPrimary, which ArrowPopup uses instead of stock
      // Launcher3's surfaceContainer). Sampled #2E3038.
      popup = dark
          ? _tone(scheme.neutralVariantPalette, 20)
          : _tone(scheme.secondaryPalette, 95),
      // The popup's arrow: the popup colour at L* 20 dark, 98 light
      // (PopupArrow = PopupShadeFirst).
      popupArrow = dark
          ? _tone(scheme.neutralVariantPalette, 20)
          : _tone(scheme.secondaryPalette, 98),
      // Popup text and icons: onSurface. Sampled #E3E2E9.
      popupForeground = _tone(scheme.neutralPalette, dark ? 90 : 10),
      // The all apps sheet: the Accent2 family Lawnchair's sheet falls back
      // to (BottomSheetBackgroundColorBlurFallback, Accent2_800 dark,
      // Accent2_200 light). Dark at tone 17, as sampled over the blur
      // (#242936); light (needs Lawnchair 16 check) at Accent2_50.
      drawerSheet = _tone(scheme.secondaryPalette, dark ? 17 : 95),
      // The sheet's handle: sampled #E4E5F0, Neutral2 at tone 90; light
      // (needs Lawnchair 16 check) outlineVariant.
      drawerHandle = _tone(scheme.neutralVariantPalette, dark ? 90 : 80),
      // Drawer labels and the "All apps" divider: onSurfaceVariant. Sampled
      // #C4C6D0.
      drawerSecondary = _tone(scheme.neutralVariantPalette, dark ? 80 : 30),
      // The search pill: Neutral1_800 dark, Neutral2 at L* 98 light
      // (SearchboxHighlight). Sampled #2F3035.
      searchPill = dark
          ? _tone(scheme.neutralPalette, 20)
          : _tone(scheme.neutralVariantPalette, 98),
      // The pill's search icon: Neutral1 at tone 80 dark (sampled #C7C7CF),
      // onSurfaceVariant light.
      searchIcon = dark
          ? _tone(scheme.neutralPalette, 80)
          : _tone(scheme.neutralVariantPalette, 30),
      // Typed text: onSurface.
      searchText = _tone(scheme.neutralPalette, dark ? 90 : 10),
      // Fast scroller thumb and the search cursor: the theme's colorAccent,
      // Accent1_100 dark, Accent1_600 light (RecyclerViewFastScroller).
      // Sampled #D9E2FF.
      accent = _tone(scheme.primaryPalette, dark ? 90 : 40),
      // The dock's background in the accent: Lawnchair takes its light
      // theme's (ColorOption.SystemAccent) in both.
      dockAccent = _tone(scheme.primaryPalette, 40),
      // The widget picker: its sheet surfaceContainer, its rows and search
      // box Lawnchair's Surface (Neutral1 at L* 6 dark, 98 light).
      pickerSheet = _tone(scheme.neutralPalette, dark ? 12 : 94),
      pickerRow = _tone(scheme.neutralPalette, dark ? 6 : 98),
      // Its Add button: PrimaryButton, Accent1_200 dark, 600 light.
      pickerButton = _tone(scheme.primaryPalette, dark ? 80 : 40),
      pickerButtonText = _tone(scheme.primaryPalette, dark ? 20 : 100),
      // Folder name: folder_text_color_dark/light, system_neutral1_100
      // (tone 90) dark, system_neutral1_900 (tone 10) light.
      folderTitle = _tone(scheme.neutralPalette, dark ? 90 : 10),
      // Lawnchair 16 FolderSpringAnimatorSet.addScrimAnimators: black at
      // 0.32 in dark theme, 0.20 in light theme.
      folderScrim = Color.fromRGBO(0, 0, 0, dark ? 0.32 : 0.20);

  final Color dot;
  final Color folderPreview;
  final Color folderBackground;
  final Color workspaceAccent;
  final Color dropTargetHoverText;
  final Color dragScrim;
  final Color popup;
  final Color popupArrow;
  final Color popupForeground;
  final Color drawerSheet;
  final Color drawerHandle;
  final Color drawerSecondary;
  final Color searchPill;
  final Color searchIcon;
  final Color searchText;
  final Color accent;
  final Color dockAccent;
  final Color pickerSheet;
  final Color pickerRow;
  final Color pickerButton;
  final Color pickerButtonText;
  final Color folderTitle;
  final Color folderScrim;

  static Color _tone(TonalPalette palette, int tone) =>
      Color(phoneTone(palette, tone));

  static (Object, LauncherTones)? _cache;

  static LauncherTones of(BuildContext context) {
    final theme = ShellTheme.of(context);
    final dark = theme.colors.brightness == Brightness.dark;
    final seed = theme.accentSeed.withValues(alpha: 1);
    final config = PhonePalette.configOf(context);
    final key = (seed, dark, config);
    final cached = _cache;
    if (cached != null && cached.$1 == key) return cached.$2;
    final (style, contrast, fidelity, tuning) = config;
    final tones = LauncherTones._(
      phoneDynamicScheme(
        seed,
        style,
        dark: dark,
        contrast: contrast,
        fidelity: fidelity,
        tuning: tuning,
      ),
      dark: dark,
    );
    _cache = (key, tones);
    return tones;
  }
}
