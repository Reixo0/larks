import 'day_schedule.dart';

import 'dart:ui';

import 'accessibility_settings.dart';
import 'palette_tuning.dart';
import 'weather_settings.dart';
import 'display_settings.dart';
import 'power_menu_settings.dart';
import 'input_deck_settings.dart';
export 'input_deck_settings.dart';
import 'status_bar_settings.dart';
export 'status_bar_settings.dart';
import 'launcher_settings.dart';
import 'notification_settings.dart';
export 'launcher_settings.dart';
import 'quick_settings_settings.dart';
export 'quick_settings_settings.dart';

import 'package:flutter/foundation.dart';

import '../core/utf8_size.dart';
import '../models/display_layout.dart';
import '../models/power_button_action.dart';
import '../models/shell_popup_placement.dart';
import '../models/suspend_mode.dart';
import '../state/desktop_window_close_effect.dart';

import 'package:larks_flutter_sdk/backdrop_blur_level.dart';

import '../theme/cursor_themes.dart';

import 'package:larks_flutter_sdk/glass_configuration.dart';
import 'package:larks_flutter_sdk/tokens.dart';

/// Where the accent comes from: the home screen's wallpaper, the lock
/// screen's (the home screen's when it has none of its own), or the user.
enum ShellAccentSource { wallpaper, lockWallpaper, custom }

/// The phone's Material You palette style, after Android's theme styles
/// (SystemUI ThemeOverlayController: the styles it accepts, Tonal spot by
/// default). The desktop does not read it.
enum ShellPaletteStyle {
  tonalSpot,
  vibrant,
  expressive,
  spritz,
  rainbow,
  fruitSalad,
  content,
  monochromatic,
}

enum DesktopColorSchemePreference {
  preferDark,
  preferLight,
  noPreference;

  Brightness get effectiveBrightness => switch (this) {
    DesktopColorSchemePreference.preferLight => Brightness.light,
    DesktopColorSchemePreference.preferDark => Brightness.dark,
    DesktopColorSchemePreference.noPreference => larksDefaultBrightness,
  };

  int get portalValue => switch (this) {
    DesktopColorSchemePreference.noPreference => 0,
    DesktopColorSchemePreference.preferDark => 1,
    DesktopColorSchemePreference.preferLight => 2,
  };
}

const Brightness larksDefaultBrightness = Brightness.dark;

enum ShellOverlaySurface { launcher, dashboard, notifications, systemHud }

enum ClipboardTrayEdge { left, right, top, bottom }

enum MinimizedWindowPlacement { desktop, offscreen }

/// Compositor geometry policy for ordinary, non-transient desktop windows.
/// Each value maps to a Rust `WindowLayout` implementation.
enum DesktopWindowLayout { stacking, dwindle, scrolling }

enum ScrollingLayoutWheelUpDirection { left, right }

enum WorkspaceSwitchingOrientation { horizontal, vertical }

const int minimumWorkspaceCount = 2;
const int maximumWorkspaceCount = 9;
const int defaultWorkspaceCount = 4;
const double scrollingLayoutWheelSpeedMinimum = 0.25;
const double scrollingLayoutWheelSpeedMaximum = 4;
const double scrollingLayoutWheelSpeedDefault = 1;

const double clipboardTrayMinimumExtent = 100;
const double clipboardTrayMaximumExtent = 300;
const double clipboardTrayDefaultExtent = 160;
const double launcherOverlayMinimumHeight = 200;

enum ShellLocalePreference { system, english, simplifiedChinese }

@immutable
class ShellLocalizationSettings {
  const ShellLocalizationSettings({
    this.locale = ShellLocalePreference.system,
    this.twentyFourHourClock = true,
  });

  final ShellLocalePreference locale;

  /// Clocks show 17:45; otherwise 5:45 PM, as the language writes it.
  final bool twentyFourHourClock;

  Locale? get localeOverride => switch (locale) {
    ShellLocalePreference.system => null,
    ShellLocalePreference.english => const Locale('en'),
    ShellLocalePreference.simplifiedChinese => const Locale('zh'),
  };

  ShellLocalizationSettings copyWith({
    ShellLocalePreference? locale,
    bool? twentyFourHourClock,
  }) {
    return ShellLocalizationSettings(
      locale: locale ?? this.locale,
      twentyFourHourClock: twentyFourHourClock ?? this.twentyFourHourClock,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellLocalizationSettings &&
        other.locale == locale &&
        other.twentyFourHourClock == twentyFourHourClock;
  }

  @override
  int get hashCode => Object.hash(locale, twentyFourHourClock);
}

@immutable
class ShellAppearanceSettings {
  const ShellAppearanceSettings({
    this.colorSchemePreference = DesktopColorSchemePreference.preferDark,
    this.accentSource = ShellAccentSource.wallpaper,
    this.customAccentColor = const Color(0xff6b3f73),
    this.fontFamily = '',
    this.cornerRadiusScale = 0.5,
    this.monitorCornerRadiusScale = 0.5,
    this.panelOpacity = 0.5,
    this.cardOpacity = 0.4421052631578947,
    this.transparencyMode = ShellTransparencyMode.glass,
    this.backdropBlurLevel = ShellBackdropBlurLevel.good,
    this.backdropBlurOpacityThreshold = 0.19,
    this.glass = const ShellGlassConfiguration(),
    this.applicationThemingEnabled = true,
    this.focusedWindowBorderEnabled = true,
    this.focusedWindowOpacity = 1,
    this.unfocusedWindowOpacity = 1,
    this.cursorSize = shellCursorDefaultSize,
    this.cursorThemeId = 'bibata_modern_ice',
    this.allowClientCursorSurfaces = true,
    this.paletteStyle = ShellPaletteStyle.tonalSpot,
    this.paletteContrast = 0.0,
    this.paletteFidelity = false,
    this.paletteTuning = const ShellPaletteTuning(),
    this.iconShape = 'circle',
  });

  final DesktopColorSchemePreference colorSchemePreference;
  final ShellAccentSource accentSource;
  final Color customAccentColor;
  final String fontFamily;
  final double cornerRadiusScale;

  /// The corners on a monitor beside a phone, whose own scale is tuned for
  /// the mobile shell.
  final double monitorCornerRadiusScale;
  final double panelOpacity;
  final double cardOpacity;
  final ShellTransparencyMode transparencyMode;
  final ShellBackdropBlurLevel backdropBlurLevel;
  final double backdropBlurOpacityThreshold;
  final ShellGlassConfiguration glass;
  final bool applicationThemingEnabled;
  final bool focusedWindowBorderEnabled;
  final double focusedWindowOpacity;
  final double unfocusedWindowOpacity;
  final double cursorSize;
  final String cursorThemeId;
  final bool allowClientCursorSurfaces;

  /// The phone's palette style from the accent seed.
  final ShellPaletteStyle paletteStyle;

  /// Monet contrast level (-1.0 to 1.0, 0.0 = standard).
  final double paletteContrast;

  /// EvolutionX Color Fidelity: preserve the original seed color accurately.
  final bool paletteFidelity;

  /// EvolutionX's second seed, chroma, hue and lightness.
  final ShellPaletteTuning paletteTuning;

  /// EvolutionX's Icon shape: what Android's icons are cut to.
  final String iconShape;

  ShellAppearanceSettings copyWith({
    DesktopColorSchemePreference? colorSchemePreference,
    ShellAccentSource? accentSource,
    Color? customAccentColor,
    String? fontFamily,
    double? cornerRadiusScale,
    double? monitorCornerRadiusScale,
    double? panelOpacity,
    double? cardOpacity,
    ShellTransparencyMode? transparencyMode,
    ShellBackdropBlurLevel? backdropBlurLevel,
    double? backdropBlurOpacityThreshold,
    ShellGlassConfiguration? glass,
    bool? applicationThemingEnabled,
    bool? focusedWindowBorderEnabled,
    double? focusedWindowOpacity,
    double? unfocusedWindowOpacity,
    double? cursorSize,
    String? cursorThemeId,
    bool? allowClientCursorSurfaces,
    ShellPaletteStyle? paletteStyle,
    double? paletteContrast,
    bool? paletteFidelity,
    ShellPaletteTuning? paletteTuning,
    String? iconShape,
  }) {
    return ShellAppearanceSettings(
      colorSchemePreference:
          colorSchemePreference ?? this.colorSchemePreference,
      accentSource: accentSource ?? this.accentSource,
      customAccentColor: customAccentColor ?? this.customAccentColor,
      fontFamily: fontFamily ?? this.fontFamily,
      cornerRadiusScale: cornerRadiusScale ?? this.cornerRadiusScale,
      monitorCornerRadiusScale:
          monitorCornerRadiusScale ?? this.monitorCornerRadiusScale,
      panelOpacity: panelOpacity ?? this.panelOpacity,
      cardOpacity: cardOpacity ?? this.cardOpacity,
      transparencyMode: transparencyMode ?? this.transparencyMode,
      backdropBlurLevel: backdropBlurLevel ?? this.backdropBlurLevel,
      backdropBlurOpacityThreshold:
          backdropBlurOpacityThreshold ?? this.backdropBlurOpacityThreshold,
      glass: glass ?? this.glass,
      applicationThemingEnabled:
          applicationThemingEnabled ?? this.applicationThemingEnabled,
      focusedWindowBorderEnabled:
          focusedWindowBorderEnabled ?? this.focusedWindowBorderEnabled,
      focusedWindowOpacity: focusedWindowOpacity ?? this.focusedWindowOpacity,
      unfocusedWindowOpacity:
          unfocusedWindowOpacity ?? this.unfocusedWindowOpacity,
      cursorSize: cursorSize ?? this.cursorSize,
      cursorThemeId: cursorThemeId ?? this.cursorThemeId,
      allowClientCursorSurfaces:
          allowClientCursorSurfaces ?? this.allowClientCursorSurfaces,
      paletteStyle: paletteStyle ?? this.paletteStyle,
      paletteContrast: paletteContrast ?? this.paletteContrast,
      paletteFidelity: paletteFidelity ?? this.paletteFidelity,
      paletteTuning: paletteTuning ?? this.paletteTuning,
      iconShape: iconShape ?? this.iconShape,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellAppearanceSettings &&
        other.colorSchemePreference == colorSchemePreference &&
        other.accentSource == accentSource &&
        other.customAccentColor == customAccentColor &&
        other.fontFamily == fontFamily &&
        other.cornerRadiusScale == cornerRadiusScale &&
        other.monitorCornerRadiusScale == monitorCornerRadiusScale &&
        other.panelOpacity == panelOpacity &&
        other.cardOpacity == cardOpacity &&
        other.transparencyMode == transparencyMode &&
        other.backdropBlurLevel == backdropBlurLevel &&
        other.backdropBlurOpacityThreshold == backdropBlurOpacityThreshold &&
        other.glass == glass &&
        other.applicationThemingEnabled == applicationThemingEnabled &&
        other.focusedWindowBorderEnabled == focusedWindowBorderEnabled &&
        other.focusedWindowOpacity == focusedWindowOpacity &&
        other.unfocusedWindowOpacity == unfocusedWindowOpacity &&
        other.cursorSize == cursorSize &&
        other.cursorThemeId == cursorThemeId &&
        other.allowClientCursorSurfaces == allowClientCursorSurfaces &&
        other.paletteStyle == paletteStyle &&
        other.paletteContrast == paletteContrast &&
        other.paletteFidelity == paletteFidelity &&
        other.paletteTuning == paletteTuning &&
        other.iconShape == iconShape;
  }

  @override
  int get hashCode => Object.hashAll([
    colorSchemePreference,
    accentSource,
    customAccentColor,
    fontFamily,
    cornerRadiusScale,
    monitorCornerRadiusScale,
    panelOpacity,
    cardOpacity,
    transparencyMode,
    backdropBlurLevel,
    backdropBlurOpacityThreshold,
    glass,
    applicationThemingEnabled,
    focusedWindowBorderEnabled,
    focusedWindowOpacity,
    unfocusedWindowOpacity,
    cursorSize,
    cursorThemeId,
    allowClientCursorSurfaces,
    paletteStyle,
    paletteContrast,
    paletteFidelity,
    paletteTuning,
    iconShape,
  ]);
}

/// EvolutionX `screen_off_animation` choices (Evolver > Themes > Visual effects).
enum ScreenOffAnimation {
  defaultStyle('default'),
  crt('crt'),
  scale('scale');

  const ScreenOffAnimation(this.wireValue);
  final String wireValue;

  static ScreenOffAnimation fromWire(Object? raw, ScreenOffAnimation fallback) {
    if (raw is String) {
      for (final value in ScreenOffAnimation.values) {
        if (value.wireValue == raw || value.name == raw) return value;
      }
    }
    return fallback;
  }
}

@immutable
class ShellAnimationSettings {
  const ShellAnimationSettings({
    this.windowCloseEffect = DesktopWindowCloseEffect.implode,
    this.durationScale = 1,
    this.panelTravel = 32,
    this.animateLockScreen = true,
    this.screenOffAnimation = ScreenOffAnimation.defaultStyle,
  });

  final DesktopWindowCloseEffect windowCloseEffect;
  final double durationScale;
  final double panelTravel;
  final bool animateLockScreen;
  final ScreenOffAnimation screenOffAnimation;

  ShellAnimationSettings copyWith({
    DesktopWindowCloseEffect? windowCloseEffect,
    double? durationScale,
    double? panelTravel,
    bool? animateLockScreen,
    ScreenOffAnimation? screenOffAnimation,
  }) {
    return ShellAnimationSettings(
      windowCloseEffect: windowCloseEffect ?? this.windowCloseEffect,
      durationScale: durationScale ?? this.durationScale,
      panelTravel: panelTravel ?? this.panelTravel,
      animateLockScreen: animateLockScreen ?? this.animateLockScreen,
      screenOffAnimation: screenOffAnimation ?? this.screenOffAnimation,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellAnimationSettings &&
        other.windowCloseEffect == windowCloseEffect &&
        other.durationScale == durationScale &&
        other.panelTravel == panelTravel &&
        other.animateLockScreen == animateLockScreen &&
        other.screenOffAnimation == screenOffAnimation;
  }

  @override
  int get hashCode => Object.hash(
    windowCloseEffect,
    durationScale,
    panelTravel,
    animateLockScreen,
    screenOffAnimation,
  );
}

@immutable
class ShellLayoutSettings {
  const ShellLayoutSettings({
    this.windowLayout = DesktopWindowLayout.stacking,
    this.keyboardResizeStep = '2%',
    this.scrollingLayoutPreserveSwapSizes = true,
    this.scrollingLayoutWheelSpeed = scrollingLayoutWheelSpeedDefault,
    this.scrollingLayoutWheelUpDirection = ScrollingLayoutWheelUpDirection.left,
    this.workspacesEnabled = true,
    this.workspaceCount = defaultWorkspaceCount,
    this.workspaceSwitchingOrientation =
        WorkspaceSwitchingOrientation.horizontal,
    this.systemBarSide = SystemBarSide.top,
    this.systemBarOutputNames = const <String>[],
    this.systemBarThickness = 33,
    this.maximizePadding = 8,
    this.minimizedWindowPlacement = MinimizedWindowPlacement.offscreen,
    this.clipboardTrayEdge = ClipboardTrayEdge.bottom,
    this.clipboardTrayExtent = clipboardTrayDefaultExtent,
  });

  final DesktopWindowLayout windowLayout;

  /// Native-validated pixel or percentage amount, preserved across UI saves.
  final String keyboardResizeStep;
  final bool scrollingLayoutPreserveSwapSizes;
  final double scrollingLayoutWheelSpeed;
  final ScrollingLayoutWheelUpDirection scrollingLayoutWheelUpDirection;
  final bool workspacesEnabled;
  final int workspaceCount;
  final WorkspaceSwitchingOrientation workspaceSwitchingOrientation;
  final SystemBarSide? systemBarSide;
  final List<String> systemBarOutputNames;
  final double systemBarThickness;
  final double maximizePadding;
  final MinimizedWindowPlacement minimizedWindowPlacement;
  final ClipboardTrayEdge clipboardTrayEdge;
  final double clipboardTrayExtent;

  ShellLayoutSettings copyWith({
    DesktopWindowLayout? windowLayout,
    String? keyboardResizeStep,
    bool? scrollingLayoutPreserveSwapSizes,
    double? scrollingLayoutWheelSpeed,
    ScrollingLayoutWheelUpDirection? scrollingLayoutWheelUpDirection,
    bool? workspacesEnabled,
    int? workspaceCount,
    WorkspaceSwitchingOrientation? workspaceSwitchingOrientation,
    SystemBarSide? systemBarSide,
    bool clearSystemBarSide = false,
    List<String>? systemBarOutputNames,
    double? systemBarThickness,
    double? maximizePadding,
    MinimizedWindowPlacement? minimizedWindowPlacement,
    ClipboardTrayEdge? clipboardTrayEdge,
    double? clipboardTrayExtent,
  }) {
    return ShellLayoutSettings(
      windowLayout: windowLayout ?? this.windowLayout,
      keyboardResizeStep: keyboardResizeStep ?? this.keyboardResizeStep,
      scrollingLayoutPreserveSwapSizes:
          scrollingLayoutPreserveSwapSizes ??
          this.scrollingLayoutPreserveSwapSizes,
      scrollingLayoutWheelSpeed:
          scrollingLayoutWheelSpeed ?? this.scrollingLayoutWheelSpeed,
      scrollingLayoutWheelUpDirection:
          scrollingLayoutWheelUpDirection ??
          this.scrollingLayoutWheelUpDirection,
      workspacesEnabled: workspacesEnabled ?? this.workspacesEnabled,
      workspaceCount: workspaceCount ?? this.workspaceCount,
      workspaceSwitchingOrientation:
          workspaceSwitchingOrientation ?? this.workspaceSwitchingOrientation,
      systemBarSide: clearSystemBarSide
          ? null
          : systemBarSide ?? this.systemBarSide,
      systemBarOutputNames: List<String>.unmodifiable(
        systemBarOutputNames ?? this.systemBarOutputNames,
      ),
      systemBarThickness: systemBarThickness ?? this.systemBarThickness,
      maximizePadding: maximizePadding ?? this.maximizePadding,
      minimizedWindowPlacement:
          minimizedWindowPlacement ?? this.minimizedWindowPlacement,
      clipboardTrayEdge: clipboardTrayEdge ?? this.clipboardTrayEdge,
      clipboardTrayExtent: clipboardTrayExtent ?? this.clipboardTrayExtent,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellLayoutSettings &&
        other.windowLayout == windowLayout &&
        other.keyboardResizeStep == keyboardResizeStep &&
        other.scrollingLayoutPreserveSwapSizes ==
            scrollingLayoutPreserveSwapSizes &&
        other.scrollingLayoutWheelSpeed == scrollingLayoutWheelSpeed &&
        other.scrollingLayoutWheelUpDirection ==
            scrollingLayoutWheelUpDirection &&
        other.workspacesEnabled == workspacesEnabled &&
        other.workspaceCount == workspaceCount &&
        other.workspaceSwitchingOrientation == workspaceSwitchingOrientation &&
        other.systemBarSide == systemBarSide &&
        listEquals(other.systemBarOutputNames, systemBarOutputNames) &&
        other.systemBarThickness == systemBarThickness &&
        other.maximizePadding == maximizePadding &&
        other.minimizedWindowPlacement == minimizedWindowPlacement &&
        other.clipboardTrayEdge == clipboardTrayEdge &&
        other.clipboardTrayExtent == clipboardTrayExtent;
  }

  @override
  int get hashCode => Object.hash(
    windowLayout,
    keyboardResizeStep,
    scrollingLayoutPreserveSwapSizes,
    scrollingLayoutWheelSpeed,
    scrollingLayoutWheelUpDirection,
    workspacesEnabled,
    workspaceCount,
    workspaceSwitchingOrientation,
    systemBarSide,
    Object.hashAll(systemBarOutputNames),
    systemBarThickness,
    maximizePadding,
    minimizedWindowPlacement,
    clipboardTrayEdge,
    clipboardTrayExtent,
  );
}

@immutable
class ShellOverlaySettings {
  const ShellOverlaySettings({
    this.launcher = const ShellPopupPlacement(
      anchor: ShellPopupAnchor.center,
      width: 730,
      height: 200,
      margin: 8,
    ),
    this.dashboard = const ShellPopupPlacement(
      anchor: ShellPopupAnchor.bottomLeft,
      width: 420,
      height: 740,
      margin: 8,
    ),
    this.notifications = const ShellPopupPlacement(
      anchor: ShellPopupAnchor.bottomRight,
      width: 410,
      height: 640,
      margin: 10,
    ),
    this.systemHud = const ShellPopupPlacement(
      anchor: ShellPopupAnchor.bottomCenter,
      width: 350,
      height: 74,
      margin: 10,
    ),
  });

  final ShellPopupPlacement launcher;
  final ShellPopupPlacement dashboard;
  final ShellPopupPlacement notifications;
  final ShellPopupPlacement systemHud;

  ShellPopupPlacement placementFor(ShellOverlaySurface surface) {
    return switch (surface) {
      ShellOverlaySurface.launcher => launcher,
      ShellOverlaySurface.dashboard => dashboard,
      ShellOverlaySurface.notifications => notifications,
      ShellOverlaySurface.systemHud => systemHud,
    };
  }

  ShellOverlaySettings withPlacement(
    ShellOverlaySurface surface,
    ShellPopupPlacement placement,
  ) {
    return ShellOverlaySettings(
      launcher: surface == ShellOverlaySurface.launcher ? placement : launcher,
      dashboard: surface == ShellOverlaySurface.dashboard
          ? placement
          : dashboard,
      notifications: surface == ShellOverlaySurface.notifications
          ? placement
          : notifications,
      systemHud: surface == ShellOverlaySurface.systemHud
          ? placement
          : systemHud,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellOverlaySettings &&
        other.launcher == launcher &&
        other.dashboard == dashboard &&
        other.notifications == notifications &&
        other.systemHud == systemHud;
  }

  @override
  int get hashCode =>
      Object.hash(launcher, dashboard, notifications, systemHud);
}

/// The phone's home: Lawnchair's Home screen and Dock settings, defaulting
/// to the owner's Lawnchair setup (5 x 6 grid, dock of 5, labels on home but
/// not in the dock, the time in At a Glance).
@immutable
class ShellHomeSettings {
  const ShellHomeSettings({
    this.windowBlurs = true,
    this.blurStrength = 1,
    this.columns = 5,
    this.rows = 6,
    this.dockIcons = 5,
    this.showLabels = true,
    this.showDock = true,
    this.glanceShowsTime = true,
    this.glanceBattery = true,
    this.glanceTorch = true,
    this.glanceNowPlaying = true,
    this.glanceWeather = false,
    this.locked = false,
    this.optionWallpapers = true,
    this.optionLock = false,
    this.optionSystemSettings = false,
    this.optionStyle = true,
    this.optionWidgets = true,
    this.optionApps = true,
    this.optionOrder = const <String>[],
    this.wrapIcons = false,
    this.iconShape = 'system',
    this.iconPack = '',
    this.iconSizeFactor = 1,
    this.labelSizeFactor = 1,
    this.drawer = const ShellDrawerSettings(),
    this.folder = const ShellFolderSettings(),
    this.layout = const ShellHomeLayoutSettings(),
  });

  /// EvolutionX's "Allow window-level blurs" (Settings.Global
  /// disable_window_blurs, inverted).
  final bool windowBlurs;

  /// EvolutionX's "Blur Strength" (Settings.Secure system_blur_radius_pct)
  /// as 0 to 1: the share of the largest blur radius the phone uses.
  final double blurStrength;

  /// Lawnchair's `pref_workspaceColumns`, 3 to 7.
  final int columns;

  /// Lawnchair's `pref_workspaceRows`, 3 to 9.
  final int rows;

  /// Lawnchair's `pref_hotseatColumns`, 3 to 7.
  final int dockIcons;

  /// Lawnchair's `show_icon_labels_on_home_screen`.
  final bool showLabels;

  /// Lawnchair's `pref_show_hotseat`.
  final bool showDock;

  /// Lawnchair's `smartspace_show_time`.
  final bool glanceShowsTime;

  /// Lawnchair's `enable_smartspace_battery_status`.
  final bool glanceBattery;

  /// Lawnchair's `enable_smartspace_torch`.
  final bool glanceTorch;

  /// Lawnchair's `enable_smartspace_now_playing`.
  final bool glanceNowPlaying;

  /// Lawnchair's `enable_smartspace_weather`: the weather under the date.
  final bool glanceWeather;

  /// Lawnchair's `lock_home_screen`: nothing on home moves, comes or goes.
  final bool locked;

  /// The home options' rows (Lawnchair's `launcher_popup_order`): the
  /// wallpapers above them.
  final bool optionWallpapers;

  /// Lock home screen, among the home options.
  final bool optionLock;

  /// System settings, among the home options.
  final bool optionSystemSettings;

  /// Wallpaper and style, Widgets and the apps list, among the home options.
  final bool optionStyle;
  final bool optionWidgets;
  final bool optionApps;

  /// The home options' rows from the top; see [HomeOption.ordered].
  final List<String> optionOrder;

  /// Lawnchair's "Auto-adapt icons" (prefs_wrapAdaptive): icons without an
  /// adaptive version on a white circle. Off: drawn as they are.
  final bool wrapIcons;

  /// Lawnchair's Icon shape: `system`, or home's own.
  final String iconShape;

  /// The icon pack: an Android one's package, `theme:` and the name of a
  /// Linux icon theme, or empty for the apps' own icons.
  final String iconPack;

  /// Lawnchair's `home_icon_size_factor`, 0.5 to 1.5.
  final double iconSizeFactor;

  /// Lawnchair's `home_icon_label_size_factor`, 0.5 to 1.5.
  final double labelSizeFactor;

  /// Lawnchair's App drawer and Folders pages, and the rest of its Home
  /// screen and Dock ones.
  final ShellDrawerSettings drawer;
  final ShellFolderSettings folder;
  final ShellHomeLayoutSettings layout;

  ShellHomeSettings copyWith({
    bool? windowBlurs,
    double? blurStrength,
    int? columns,
    int? rows,
    int? dockIcons,
    bool? showLabels,
    bool? showDock,
    bool? glanceShowsTime,
    bool? glanceBattery,
    bool? glanceTorch,
    bool? glanceNowPlaying,
    bool? glanceWeather,
    bool? locked,
    bool? optionWallpapers,
    bool? optionLock,
    bool? optionSystemSettings,
    bool? optionStyle,
    bool? optionWidgets,
    bool? optionApps,
    List<String>? optionOrder,
    bool? wrapIcons,
    String? iconShape,
    String? iconPack,
    double? iconSizeFactor,
    double? labelSizeFactor,
    ShellDrawerSettings? drawer,
    ShellFolderSettings? folder,
    ShellHomeLayoutSettings? layout,
  }) => ShellHomeSettings(
    windowBlurs: windowBlurs ?? this.windowBlurs,
    blurStrength: blurStrength ?? this.blurStrength,
    columns: columns ?? this.columns,
    rows: rows ?? this.rows,
    dockIcons: dockIcons ?? this.dockIcons,
    showLabels: showLabels ?? this.showLabels,
    showDock: showDock ?? this.showDock,
    glanceShowsTime: glanceShowsTime ?? this.glanceShowsTime,
    glanceBattery: glanceBattery ?? this.glanceBattery,
    glanceTorch: glanceTorch ?? this.glanceTorch,
    glanceNowPlaying: glanceNowPlaying ?? this.glanceNowPlaying,
    glanceWeather: glanceWeather ?? this.glanceWeather,
    locked: locked ?? this.locked,
    optionWallpapers: optionWallpapers ?? this.optionWallpapers,
    optionLock: optionLock ?? this.optionLock,
    optionSystemSettings: optionSystemSettings ?? this.optionSystemSettings,
    optionStyle: optionStyle ?? this.optionStyle,
    optionWidgets: optionWidgets ?? this.optionWidgets,
    optionApps: optionApps ?? this.optionApps,
    optionOrder: optionOrder ?? this.optionOrder,
    wrapIcons: wrapIcons ?? this.wrapIcons,
    iconShape: iconShape ?? this.iconShape,
    iconPack: iconPack ?? this.iconPack,
    iconSizeFactor: iconSizeFactor ?? this.iconSizeFactor,
    labelSizeFactor: labelSizeFactor ?? this.labelSizeFactor,
    drawer: drawer ?? this.drawer,
    folder: folder ?? this.folder,
    layout: layout ?? this.layout,
  );

  Map<String, Object> toJson() => <String, Object>{
    'windowBlurs': windowBlurs,
    'blurStrength': blurStrength,
    'columns': columns,
    'rows': rows,
    'dockIcons': dockIcons,
    'showLabels': showLabels,
    'showDock': showDock,
    'glanceShowsTime': glanceShowsTime,
    'glanceBattery': glanceBattery,
    'glanceTorch': glanceTorch,
    'glanceNowPlaying': glanceNowPlaying,
    'glanceWeather': glanceWeather,
    'locked': locked,
    'optionWallpapers': optionWallpapers,
    'optionLock': optionLock,
    'optionSystemSettings': optionSystemSettings,
    'optionStyle': optionStyle,
    'optionWidgets': optionWidgets,
    'optionApps': optionApps,
    'optionOrder': optionOrder,
    'wrapIcons': wrapIcons,
    'iconShape': iconShape,
    'iconPack': iconPack,
    'iconSizeFactor': iconSizeFactor,
    'labelSizeFactor': labelSizeFactor,
    'drawer': drawer.toJson(),
    'folder': folder.toJson(),
    'layout': layout.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is ShellHomeSettings &&
      other.windowBlurs == windowBlurs &&
      other.blurStrength == blurStrength &&
      other.columns == columns &&
      other.rows == rows &&
      other.dockIcons == dockIcons &&
      other.showLabels == showLabels &&
      other.showDock == showDock &&
      other.glanceShowsTime == glanceShowsTime &&
      other.glanceBattery == glanceBattery &&
      other.glanceTorch == glanceTorch &&
      other.glanceNowPlaying == glanceNowPlaying &&
      other.glanceWeather == glanceWeather &&
      other.locked == locked &&
      other.optionWallpapers == optionWallpapers &&
      other.optionLock == optionLock &&
      other.optionSystemSettings == optionSystemSettings &&
      other.optionStyle == optionStyle &&
      other.optionWidgets == optionWidgets &&
      other.optionApps == optionApps &&
      listEquals(other.optionOrder, optionOrder) &&
      other.wrapIcons == wrapIcons &&
      other.iconShape == iconShape &&
      other.iconPack == iconPack &&
      other.iconSizeFactor == iconSizeFactor &&
      other.labelSizeFactor == labelSizeFactor &&
      other.drawer == drawer &&
      other.folder == folder &&
      other.layout == layout;

  @override
  int get hashCode => Object.hashAll([
    windowBlurs,
    blurStrength,
    columns,
    rows,
    dockIcons,
    showLabels,
    showDock,
    glanceShowsTime,
    glanceBattery,
    glanceTorch,
    glanceNowPlaying,
    glanceWeather,
    locked,
    optionWallpapers,
    optionLock,
    optionSystemSettings,
    optionStyle,
    optionWidgets,
    optionApps,
    Object.hashAll(optionOrder),
    wrapIcons,
    iconShape,
    iconPack,
    iconSizeFactor,
    labelSizeFactor,
    drawer,
    folder,
    layout,
  ]);
}

@immutable
class ShellLockScreenSettings {
  const ShellLockScreenSettings({
    this.useSystemWallpaper = true,
    this.dimAmount = 0.24,
    this.blurRadius = 8,
    this.clockScale = 1,
    this.showSystemStatus = true,
    this.fingerprintUnlock = true,
    this.fingerprintRipple = true,
    this.fingerprintSuccessVibrate = true,
    this.fingerprintErrorVibrate = true,
    this.screenOffFingerprintUnlock = true,
    this.udfpsIcon = 'default',
    this.udfpsAnimation = 'none',
    this.autoPinConfirm = false,
    this.enhancedPinPrivacy = false,
    this.scramblePinLayout = false,
    this.callsApp = defaultCallsApp,
    this.chargingStats = true,
    this.powerMenuOnLockScreen = true,
    this.alwaysOnDisplay = false,
    this.alwaysOnSchedule = const DaySchedule(),
    this.musicTicker = false,
    this.text = '',
    this.dynamicClock = true,
    this.ambientWallpaper = false,
    this.depthWallpaper = false,
    this.mediaArt = false,
    this.mediaArtAod = false,
    this.mediaArtAodDim = 35,
    this.mediaArtFilter = 1,
    this.mediaArtFade = 40,
    this.mediaArtBlur = 90,
    this.nowPlaying = false,
    this.nowPlayingAod = true,
    this.smartspace = true,
    this.weather = false,
    this.weatherLocation = false,
    this.weatherText = true,
    this.weatherWind = false,
    this.weatherHumidity = false,
    this.pulse = false,
    this.pulseHaptics = 0,
    this.pulseStyle = 'solid',
    this.pulseCapture = 0,
    this.pulseRounded = false,
    this.pulseColor = 'lavalamp',
    this.pulseCustomColor = 0xffffffff,
    this.pulseBars = 32,
    this.pulseHeight = 100,
    this.leftShortcut = 'flashlight',
    this.rightShortcut = 'camera',
    this.chargingAnimation = false,
    this.chargingAnimationStyle = 3,
    this.chargingRippleOpacity = 60,
    this.chargingGlowIntensity = 80,
    this.chargingArcCount = 3,
    this.chargingColorMode = 0,
    this.chargingShowOnLockscreen = true,
    this.chargingShowOnAod = true,
    this.edgeLight = false,
    this.edgeLightPulseCount = 3,
    this.edgeLightStrokeWidth = 8,
    this.edgeLightSpread = 0,
    this.edgeLightIntensity = 0,
    this.edgeLightColorMode = 'accent',
    this.edgeLightStyle = 'default',
    this.edgeLightAnimation = 'none',
    this.edgeLightCustomColor = '#FFFFFF',
  });

  static const defaultCallsApp = 'org.larks.Calls';

  final bool useSystemWallpaper;
  final double dimAmount;
  final double blurRadius;
  final double clockScale;
  final bool showSystemStatus;

  /// The lock screen offers the fingerprint reader; Larks reads this
  /// itself and keeps the reader unarmed when it is off.
  final bool fingerprintUnlock;

  /// EvolutionX enable_ripple_effect: expanding radial ripple wave on
  /// fingerprint unlock.
  final bool fingerprintRipple;

  /// EvolutionX fp_success_vibrate: haptic feedback on fingerprint match.
  final bool fingerprintSuccessVibrate;

  /// EvolutionX fp_error_vibrate: haptic feedback on fingerprint rejection.
  final bool fingerprintErrorVibrate;

  /// Android / EvolutionX screen_off_unlock_udfps: allow unlocking with the
  /// under-display fingerprint sensor while the screen is off.
  final bool screenOffFingerprintUnlock;

  /// EvolutionX udfps_icon style: 'default', 'outline', 'minimal', 'ring'.
  final String udfpsIcon;

  /// EvolutionX udfps_animation style: 'none', 'pulse', 'ripple', 'orbit', 'glow'.
  final String udfpsAnimation;

  /// Android / EvolutionX auto_pin_confirm: automatically submit the PIN once
  /// the configured number of digits is entered, hiding the Enter button.
  final bool autoPinConfirm;

  /// Android enhancedPinPrivacy: disable key press animations on the PIN pad.
  final bool enhancedPinPrivacy;

  /// EvolutionX lockscreen_scramble_pin_layout: randomize digit positions on
  /// the PIN keypad each time the bouncer opens or after a wrong attempt.
  final bool scramblePinLayout;

  /// The desktop entry of the calls app. While its call notification stands,
  /// this app's window shows over the lock screen and takes touch there.
  final String callsApp;

  /// EvolutionX's Charging stats (lockscreen_battery_info): the charging
  /// line adds the battery's current, power, voltage and temperature.
  final bool chargingStats;

  /// EvolutionX's lockscreen_enable_power_menu: allow opening the power menu
  /// while the device is locked.
  final bool powerMenuOnLockScreen;

  /// Always-on display enabled (read by larksd ambient_display.rs).
  final bool alwaysOnDisplay;

  /// doze_always_on_auto_mode: when [alwaysOnDisplay] turns itself on and
  /// off.
  final DaySchedule alwaysOnSchedule;

  /// pulse_on_new_tracks: a new song lights the always-on picture.
  final bool musicTicker;

  /// The owner's line at the bottom of the lock screen; empty shows none.
  final String text;

  /// lockscreen_use_double_line_clock: the large clock, while nothing needs
  /// its room. Off keeps the small one.
  final bool dynamicClock;

  /// EvolutionX's doze_always_on_wallpaper_enabled: show dimmed lock wallpaper
  /// on AOD instead of pure black.
  final bool ambientWallpaper;

  /// Lock screen depth effect (wallpaper subject over the clock).
  final bool depthWallpaper;

  /// EvolutionX's ls_media_art_enabled: show album cover art behind the lock
  /// screen while media is playing.
  final bool mediaArt;
  final bool mediaArtAod;
  final int mediaArtAodDim;

  /// 0 = None, 1 = Blur, 2 = Grayscale, 3 = Grayscale + blur, 4 = Tint.
  final int mediaArtFilter;
  final int mediaArtFade;
  final int mediaArtBlur;

  /// EvolutionX's nowplaying_enabled: show track title and artist near the
  /// bottom of the lock screen and AOD.
  final bool nowPlaying;
  final bool nowPlayingAod;

  /// EvolutionX's lockscreen_smartspace_enabled and lockscreen_weather_*:
  /// the smartspace has the date and the weather in short; without it the
  /// weather's own line can show.
  final bool smartspace;
  final bool weather;
  final bool weatherLocation;
  final bool weatherText;
  final bool weatherWind;
  final bool weatherHumidity;

  /// EvolutionX's Pulse visualizer (lockscreen_pulse_enabled, pulse_*): its
  /// style and color by EvolutionX's words, 8 to 64 bars and their
  /// height in percent. Haptics: 1 ticks with the bass while it shows.
  /// Capture: 0 the spectrum, 1 how far the sound swings.
  final bool pulse;
  final int pulseHaptics;
  final String pulseStyle;
  final int pulseCapture;
  final bool pulseRounded;
  final String pulseColor;
  final int pulseCustomColor;
  final int pulseBars;
  final int pulseHeight;

  /// Bottom corner quick affordances: none, flashlight, camera, dnd, mute.
  final String leftShortcut;
  final String rightShortcut;

  /// EvolutionX's charging_animation_enabled and options.
  final bool chargingAnimation;
  final int chargingAnimationStyle;
  final int chargingRippleOpacity;
  final int chargingGlowIntensity;
  final int chargingArcCount;
  final int chargingColorMode;
  final bool chargingShowOnLockscreen;
  final bool chargingShowOnAod;

  /// EvolutionX's edge_light_enabled and options.
  final bool edgeLight;
  final int edgeLightPulseCount;
  final int edgeLightStrokeWidth;
  final int edgeLightSpread;
  final int edgeLightIntensity;
  final String edgeLightColorMode;
  final String edgeLightStyle;
  final String edgeLightAnimation;
  final String edgeLightCustomColor;

  ShellLockScreenSettings copyWith({
    bool? useSystemWallpaper,
    double? dimAmount,
    double? blurRadius,
    double? clockScale,
    bool? showSystemStatus,
    bool? fingerprintUnlock,
    bool? fingerprintRipple,
    bool? fingerprintSuccessVibrate,
    bool? fingerprintErrorVibrate,
    bool? screenOffFingerprintUnlock,
    String? udfpsIcon,
    String? udfpsAnimation,
    bool? autoPinConfirm,
    bool? enhancedPinPrivacy,
    bool? scramblePinLayout,
    String? callsApp,
    bool? chargingStats,
    bool? powerMenuOnLockScreen,
    bool? alwaysOnDisplay,
    DaySchedule? alwaysOnSchedule,
    bool? musicTicker,
    String? text,
    bool? dynamicClock,
    bool? ambientWallpaper,
    bool? depthWallpaper,
    bool? mediaArt,
    bool? mediaArtAod,
    int? mediaArtAodDim,
    int? mediaArtFilter,
    int? mediaArtFade,
    int? mediaArtBlur,
    bool? nowPlaying,
    bool? nowPlayingAod,
    bool? smartspace,
    bool? weather,
    bool? weatherLocation,
    bool? weatherText,
    bool? weatherWind,
    bool? weatherHumidity,
    bool? pulse,
    int? pulseHaptics,
    String? pulseStyle,
    int? pulseCapture,
    bool? pulseRounded,
    String? pulseColor,
    int? pulseCustomColor,
    int? pulseBars,
    int? pulseHeight,
    String? leftShortcut,
    String? rightShortcut,
    bool? chargingAnimation,
    int? chargingAnimationStyle,
    int? chargingRippleOpacity,
    int? chargingGlowIntensity,
    int? chargingArcCount,
    int? chargingColorMode,
    bool? chargingShowOnLockscreen,
    bool? chargingShowOnAod,
    bool? edgeLight,
    int? edgeLightPulseCount,
    int? edgeLightStrokeWidth,
    int? edgeLightSpread,
    int? edgeLightIntensity,
    String? edgeLightColorMode,
    String? edgeLightStyle,
    String? edgeLightAnimation,
    String? edgeLightCustomColor,
  }) {
    return ShellLockScreenSettings(
      useSystemWallpaper: useSystemWallpaper ?? this.useSystemWallpaper,
      dimAmount: dimAmount ?? this.dimAmount,
      blurRadius: blurRadius ?? this.blurRadius,
      clockScale: clockScale ?? this.clockScale,
      showSystemStatus: showSystemStatus ?? this.showSystemStatus,
      fingerprintUnlock: fingerprintUnlock ?? this.fingerprintUnlock,
      fingerprintRipple: fingerprintRipple ?? this.fingerprintRipple,
      fingerprintSuccessVibrate:
          fingerprintSuccessVibrate ?? this.fingerprintSuccessVibrate,
      fingerprintErrorVibrate:
          fingerprintErrorVibrate ?? this.fingerprintErrorVibrate,
      screenOffFingerprintUnlock:
          screenOffFingerprintUnlock ?? this.screenOffFingerprintUnlock,
      udfpsIcon: udfpsIcon ?? this.udfpsIcon,
      udfpsAnimation: udfpsAnimation ?? this.udfpsAnimation,
      autoPinConfirm: autoPinConfirm ?? this.autoPinConfirm,
      enhancedPinPrivacy: enhancedPinPrivacy ?? this.enhancedPinPrivacy,
      scramblePinLayout: scramblePinLayout ?? this.scramblePinLayout,
      callsApp: callsApp ?? this.callsApp,
      chargingStats: chargingStats ?? this.chargingStats,
      powerMenuOnLockScreen:
          powerMenuOnLockScreen ?? this.powerMenuOnLockScreen,
      alwaysOnDisplay: alwaysOnDisplay ?? this.alwaysOnDisplay,
      alwaysOnSchedule: alwaysOnSchedule ?? this.alwaysOnSchedule,
      musicTicker: musicTicker ?? this.musicTicker,
      text: text ?? this.text,
      dynamicClock: dynamicClock ?? this.dynamicClock,
      ambientWallpaper: ambientWallpaper ?? this.ambientWallpaper,
      depthWallpaper: depthWallpaper ?? this.depthWallpaper,
      mediaArt: mediaArt ?? this.mediaArt,
      mediaArtAod: mediaArtAod ?? this.mediaArtAod,
      mediaArtAodDim: mediaArtAodDim ?? this.mediaArtAodDim,
      mediaArtFilter: mediaArtFilter ?? this.mediaArtFilter,
      mediaArtFade: mediaArtFade ?? this.mediaArtFade,
      mediaArtBlur: mediaArtBlur ?? this.mediaArtBlur,
      nowPlaying: nowPlaying ?? this.nowPlaying,
      nowPlayingAod: nowPlayingAod ?? this.nowPlayingAod,
      smartspace: smartspace ?? this.smartspace,
      weather: weather ?? this.weather,
      weatherLocation: weatherLocation ?? this.weatherLocation,
      weatherText: weatherText ?? this.weatherText,
      weatherWind: weatherWind ?? this.weatherWind,
      weatherHumidity: weatherHumidity ?? this.weatherHumidity,
      pulse: pulse ?? this.pulse,
      pulseHaptics: pulseHaptics ?? this.pulseHaptics,
      pulseStyle: pulseStyle ?? this.pulseStyle,
      pulseCapture: pulseCapture ?? this.pulseCapture,
      pulseRounded: pulseRounded ?? this.pulseRounded,
      pulseColor: pulseColor ?? this.pulseColor,
      pulseCustomColor: pulseCustomColor ?? this.pulseCustomColor,
      pulseBars: pulseBars ?? this.pulseBars,
      pulseHeight: pulseHeight ?? this.pulseHeight,
      leftShortcut: leftShortcut ?? this.leftShortcut,
      rightShortcut: rightShortcut ?? this.rightShortcut,
      chargingAnimation: chargingAnimation ?? this.chargingAnimation,
      chargingAnimationStyle:
          chargingAnimationStyle ?? this.chargingAnimationStyle,
      chargingRippleOpacity:
          chargingRippleOpacity ?? this.chargingRippleOpacity,
      chargingGlowIntensity:
          chargingGlowIntensity ?? this.chargingGlowIntensity,
      chargingArcCount: chargingArcCount ?? this.chargingArcCount,
      chargingColorMode: chargingColorMode ?? this.chargingColorMode,
      chargingShowOnLockscreen:
          chargingShowOnLockscreen ?? this.chargingShowOnLockscreen,
      chargingShowOnAod: chargingShowOnAod ?? this.chargingShowOnAod,
      edgeLight: edgeLight ?? this.edgeLight,
      edgeLightPulseCount: edgeLightPulseCount ?? this.edgeLightPulseCount,
      edgeLightStrokeWidth: edgeLightStrokeWidth ?? this.edgeLightStrokeWidth,
      edgeLightSpread: edgeLightSpread ?? this.edgeLightSpread,
      edgeLightIntensity: edgeLightIntensity ?? this.edgeLightIntensity,
      edgeLightColorMode: edgeLightColorMode ?? this.edgeLightColorMode,
      edgeLightStyle: edgeLightStyle ?? this.edgeLightStyle,
      edgeLightAnimation: edgeLightAnimation ?? this.edgeLightAnimation,
      edgeLightCustomColor: edgeLightCustomColor ?? this.edgeLightCustomColor,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellLockScreenSettings &&
        other.useSystemWallpaper == useSystemWallpaper &&
        other.dimAmount == dimAmount &&
        other.blurRadius == blurRadius &&
        other.clockScale == clockScale &&
        other.showSystemStatus == showSystemStatus &&
        other.fingerprintUnlock == fingerprintUnlock &&
        other.fingerprintRipple == fingerprintRipple &&
        other.fingerprintSuccessVibrate == fingerprintSuccessVibrate &&
        other.fingerprintErrorVibrate == fingerprintErrorVibrate &&
        other.screenOffFingerprintUnlock == screenOffFingerprintUnlock &&
        other.udfpsIcon == udfpsIcon &&
        other.udfpsAnimation == udfpsAnimation &&
        other.autoPinConfirm == autoPinConfirm &&
        other.enhancedPinPrivacy == enhancedPinPrivacy &&
        other.scramblePinLayout == scramblePinLayout &&
        other.callsApp == callsApp &&
        other.chargingStats == chargingStats &&
        other.powerMenuOnLockScreen == powerMenuOnLockScreen &&
        other.alwaysOnDisplay == alwaysOnDisplay &&
        other.alwaysOnSchedule == alwaysOnSchedule &&
        other.musicTicker == musicTicker &&
        other.text == text &&
        other.dynamicClock == dynamicClock &&
        other.ambientWallpaper == ambientWallpaper &&
        other.depthWallpaper == depthWallpaper &&
        other.mediaArt == mediaArt &&
        other.mediaArtAod == mediaArtAod &&
        other.mediaArtAodDim == mediaArtAodDim &&
        other.mediaArtFilter == mediaArtFilter &&
        other.mediaArtFade == mediaArtFade &&
        other.mediaArtBlur == mediaArtBlur &&
        other.nowPlaying == nowPlaying &&
        other.nowPlayingAod == nowPlayingAod &&
        other.smartspace == smartspace &&
        other.weather == weather &&
        other.weatherLocation == weatherLocation &&
        other.weatherText == weatherText &&
        other.weatherWind == weatherWind &&
        other.weatherHumidity == weatherHumidity &&
        other.pulse == pulse &&
        other.pulseHaptics == pulseHaptics &&
        other.pulseStyle == pulseStyle &&
        other.pulseCapture == pulseCapture &&
        other.pulseRounded == pulseRounded &&
        other.pulseColor == pulseColor &&
        other.pulseCustomColor == pulseCustomColor &&
        other.pulseBars == pulseBars &&
        other.pulseHeight == pulseHeight &&
        other.leftShortcut == leftShortcut &&
        other.rightShortcut == rightShortcut &&
        other.chargingAnimation == chargingAnimation &&
        other.chargingAnimationStyle == chargingAnimationStyle &&
        other.chargingRippleOpacity == chargingRippleOpacity &&
        other.chargingGlowIntensity == chargingGlowIntensity &&
        other.chargingArcCount == chargingArcCount &&
        other.chargingColorMode == chargingColorMode &&
        other.chargingShowOnLockscreen == chargingShowOnLockscreen &&
        other.chargingShowOnAod == chargingShowOnAod &&
        other.edgeLight == edgeLight &&
        other.edgeLightPulseCount == edgeLightPulseCount &&
        other.edgeLightStrokeWidth == edgeLightStrokeWidth &&
        other.edgeLightSpread == edgeLightSpread &&
        other.edgeLightIntensity == edgeLightIntensity &&
        other.edgeLightColorMode == edgeLightColorMode &&
        other.edgeLightStyle == edgeLightStyle &&
        other.edgeLightAnimation == edgeLightAnimation &&
        other.edgeLightCustomColor == edgeLightCustomColor;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
    useSystemWallpaper,
    dimAmount,
    blurRadius,
    clockScale,
    showSystemStatus,
    fingerprintUnlock,
    fingerprintRipple,
    fingerprintSuccessVibrate,
    fingerprintErrorVibrate,
    screenOffFingerprintUnlock,
    udfpsIcon,
    udfpsAnimation,
    autoPinConfirm,
    enhancedPinPrivacy,
    scramblePinLayout,
    callsApp,
    chargingStats,
    powerMenuOnLockScreen,
    alwaysOnDisplay,
    alwaysOnSchedule,
    musicTicker,
    text,
    dynamicClock,
    ambientWallpaper,
    depthWallpaper,
    mediaArt,
    mediaArtAod,
    mediaArtAodDim,
    mediaArtFilter,
    mediaArtFade,
    mediaArtBlur,
    nowPlaying,
    nowPlayingAod,
    smartspace,
    weather,
    weatherLocation,
    weatherText,
    weatherWind,
    weatherHumidity,
    pulse,
    pulseHaptics,
    pulseStyle,
    pulseCapture,
    pulseRounded,
    pulseColor,
    pulseCustomColor,
    pulseBars,
    pulseHeight,
    leftShortcut,
    rightShortcut,
    chargingAnimation,
    chargingAnimationStyle,
    chargingRippleOpacity,
    chargingGlowIntensity,
    chargingArcCount,
    chargingColorMode,
    chargingShowOnLockscreen,
    chargingShowOnAod,
    edgeLight,
    edgeLightPulseCount,
    edgeLightStrokeWidth,
    edgeLightSpread,
    edgeLightIntensity,
    edgeLightColorMode,
    edgeLightStyle,
    edgeLightAnimation,
    edgeLightCustomColor,
  ]);
}

@immutable
class ShellGesturesSettings {
  const ShellGesturesSettings({
    this.navigationBarHint = true,
    this.predictiveBack = true,
    this.backGestureArrow = true,
    this.backGestureHaptic = true,
    this.backGestureHeight = 0,
    this.backSensitivityLeft = 1,
    this.backSensitivityRight = 1,
    this.screenshotFlash = true,
  });

  /// EvolutionX navigation_bar_hint: show the gesture pill at the bottom.
  final bool navigationBarHint;

  /// Android 14/16 predictive back: shrink active app and peek home on swipe.
  final bool predictiveBack;

  /// EvolutionX back_gesture_arrow: show animated arrow on edge back swipe.
  final bool backGestureArrow;

  /// EvolutionX back_gesture_haptic: vibrate on back threshold activation.
  final bool backGestureHaptic;

  /// EvolutionX back_gesture_height: 0 = Full (100%), 1 = Three quarters (75%),
  /// 2 = Half (50%), 3 = Bottom (25%).
  final int backGestureHeight;

  /// EvolutionX back_gesture_inset_scale_left/right: 0 = Low (18 dp),
  /// 1 = Default (30 dp), 2 = High (40 dp).
  final int backSensitivityLeft;
  final int backSensitivityRight;

  /// EvolutionX screenshot_flash_enabled: briefly flash the screen on capture.
  final bool screenshotFlash;

  ShellGesturesSettings copyWith({
    bool? navigationBarHint,
    bool? predictiveBack,
    bool? backGestureArrow,
    bool? backGestureHaptic,
    int? backGestureHeight,
    int? backSensitivityLeft,
    int? backSensitivityRight,
    bool? screenshotFlash,
  }) {
    return ShellGesturesSettings(
      navigationBarHint: navigationBarHint ?? this.navigationBarHint,
      predictiveBack: predictiveBack ?? this.predictiveBack,
      backGestureArrow: backGestureArrow ?? this.backGestureArrow,
      backGestureHaptic: backGestureHaptic ?? this.backGestureHaptic,
      backGestureHeight: backGestureHeight ?? this.backGestureHeight,
      backSensitivityLeft: backSensitivityLeft ?? this.backSensitivityLeft,
      backSensitivityRight: backSensitivityRight ?? this.backSensitivityRight,
      screenshotFlash: screenshotFlash ?? this.screenshotFlash,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'navigationBarHint': navigationBarHint,
    'predictiveBack': predictiveBack,
    'backGestureArrow': backGestureArrow,
    'backGestureHaptic': backGestureHaptic,
    'backGestureHeight': backGestureHeight,
    'backSensitivityLeft': backSensitivityLeft,
    'backSensitivityRight': backSensitivityRight,
    'screenshotFlash': screenshotFlash,
  };

  factory ShellGesturesSettings.fromJson(Object? raw) {
    const defaults = ShellGesturesSettings();
    final json = _map(raw);
    return ShellGesturesSettings(
      navigationBarHint: json['navigationBarHint'] is bool
          ? json['navigationBarHint'] as bool
          : defaults.navigationBarHint,
      predictiveBack: json['predictiveBack'] is bool
          ? json['predictiveBack'] as bool
          : defaults.predictiveBack,
      backGestureArrow: json['backGestureArrow'] is bool
          ? json['backGestureArrow'] as bool
          : defaults.backGestureArrow,
      backGestureHaptic: json['backGestureHaptic'] is bool
          ? json['backGestureHaptic'] as bool
          : defaults.backGestureHaptic,
      backGestureHeight: _integer(
        json['backGestureHeight'],
        defaults.backGestureHeight,
        0,
        3,
      ),
      backSensitivityLeft: _integer(
        json['backSensitivityLeft'],
        defaults.backSensitivityLeft,
        0,
        2,
      ),
      backSensitivityRight: _integer(
        json['backSensitivityRight'],
        defaults.backSensitivityRight,
        0,
        2,
      ),
      screenshotFlash: json['screenshotFlash'] is bool
          ? json['screenshotFlash'] as bool
          : defaults.screenshotFlash,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellGesturesSettings &&
        other.navigationBarHint == navigationBarHint &&
        other.predictiveBack == predictiveBack &&
        other.backGestureArrow == backGestureArrow &&
        other.backGestureHaptic == backGestureHaptic &&
        other.backGestureHeight == backGestureHeight &&
        other.backSensitivityLeft == backSensitivityLeft &&
        other.backSensitivityRight == backSensitivityRight &&
        other.screenshotFlash == screenshotFlash;
  }

  @override
  int get hashCode => Object.hash(
    navigationBarHint,
    predictiveBack,
    backGestureArrow,
    backGestureHaptic,
    backGestureHeight,
    backSensitivityLeft,
    backSensitivityRight,
    screenshotFlash,
  );
}

@immutable
class ShellPowerSettings {
  const ShellPowerSettings({
    this.powerButtonAction = PowerButtonAction.powerOff,
    this.idleLockEnabled = true,
    this.idleLockTimeoutSeconds = 16 * 60,
    this.idleDpmsEnabled = true,
    this.idleDpmsTimeoutSeconds = 15 * 60,
    this.idleSuspendEnabled = false,
    this.idleSuspendTimeoutSeconds = 30 * 60,
    this.suspendMode = SuspendMode.deep,
    this.screenOffLockDelaySeconds = 0,
    this.advancedRestart = true,
    this.advancedRestartSecured = true,
  });

  /// Idle timeouts are whole seconds, from half a minute to two hours.
  static const int minimumIdleTimeoutSeconds = 15;
  static const int maximumIdleTimeoutSeconds = 2 * 60 * 60;

  /// The longest a dark screen may stay unlocked.
  static const int maximumScreenOffLockDelaySeconds = 60 * 60;

  final PowerButtonAction powerButtonAction;
  final bool idleLockEnabled;
  final int idleLockTimeoutSeconds;
  final bool idleDpmsEnabled;
  final int idleDpmsTimeoutSeconds;
  final bool idleSuspendEnabled;
  final int idleSuspendTimeoutSeconds;
  final SuspendMode suspendMode;

  /// On a phone, seconds a dark screen stays unlocked, by the power button
  /// or the idle timeout; 0 locks with the screen. `idleLockEnabled` turns
  /// locking on or off there, and the idle lock timeout has no say.
  final int screenOffLockDelaySeconds;

  /// EvolutionX's advanced_reboot: show restart targets (bootloader,
  /// recovery, Android, Linux, shell) in the power menu.
  final bool advancedRestart;

  /// EvolutionX's advanced_reboot_secured: show advanced restart targets
  /// while the device is locked.
  final bool advancedRestartSecured;

  ShellPowerSettings copyWith({
    PowerButtonAction? powerButtonAction,
    bool? idleLockEnabled,
    int? idleLockTimeoutSeconds,
    bool? idleDpmsEnabled,
    int? idleDpmsTimeoutSeconds,
    bool? idleSuspendEnabled,
    int? idleSuspendTimeoutSeconds,
    SuspendMode? suspendMode,
    int? screenOffLockDelaySeconds,
    bool? advancedRestart,
    bool? advancedRestartSecured,
  }) {
    return ShellPowerSettings(
      powerButtonAction: powerButtonAction ?? this.powerButtonAction,
      idleLockEnabled: idleLockEnabled ?? this.idleLockEnabled,
      idleLockTimeoutSeconds:
          idleLockTimeoutSeconds ?? this.idleLockTimeoutSeconds,
      idleDpmsEnabled: idleDpmsEnabled ?? this.idleDpmsEnabled,
      idleDpmsTimeoutSeconds:
          idleDpmsTimeoutSeconds ?? this.idleDpmsTimeoutSeconds,
      idleSuspendEnabled: idleSuspendEnabled ?? this.idleSuspendEnabled,
      idleSuspendTimeoutSeconds:
          idleSuspendTimeoutSeconds ?? this.idleSuspendTimeoutSeconds,
      suspendMode: suspendMode ?? this.suspendMode,
      screenOffLockDelaySeconds:
          screenOffLockDelaySeconds ?? this.screenOffLockDelaySeconds,
      advancedRestart: advancedRestart ?? this.advancedRestart,
      advancedRestartSecured:
          advancedRestartSecured ?? this.advancedRestartSecured,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellPowerSettings &&
        other.powerButtonAction == powerButtonAction &&
        other.idleLockEnabled == idleLockEnabled &&
        other.idleLockTimeoutSeconds == idleLockTimeoutSeconds &&
        other.idleDpmsEnabled == idleDpmsEnabled &&
        other.idleDpmsTimeoutSeconds == idleDpmsTimeoutSeconds &&
        other.idleSuspendEnabled == idleSuspendEnabled &&
        other.idleSuspendTimeoutSeconds == idleSuspendTimeoutSeconds &&
        other.suspendMode == suspendMode &&
        other.screenOffLockDelaySeconds == screenOffLockDelaySeconds &&
        other.advancedRestart == advancedRestart &&
        other.advancedRestartSecured == advancedRestartSecured;
  }

  @override
  int get hashCode => Object.hash(
    powerButtonAction,
    idleLockEnabled,
    idleLockTimeoutSeconds,
    idleDpmsEnabled,
    idleDpmsTimeoutSeconds,
    idleSuspendEnabled,
    idleSuspendTimeoutSeconds,
    suspendMode,
    screenOffLockDelaySeconds,
    advancedRestart,
    advancedRestartSecured,
  );
}

const int applicationEnvironmentMaximumNameBytes = 256;
const int applicationEnvironmentMaximumValueBytes = 16 * 1024;
const int applicationEnvironmentMaximumDesktopFileIdBytes = 4096;

bool isValidApplicationEnvironmentVariableName(String name) {
  if (name.isEmpty || name.length > applicationEnvironmentMaximumNameBytes) {
    return false;
  }
  final first = name.codeUnitAt(0);
  if (first != 0x5f &&
      !(first >= 0x41 && first <= 0x5a) &&
      !(first >= 0x61 && first <= 0x7a)) {
    return false;
  }
  for (var index = 1; index < name.length; index += 1) {
    final codeUnit = name.codeUnitAt(index);
    if (codeUnit != 0x5f &&
        !(codeUnit >= 0x30 && codeUnit <= 0x39) &&
        !(codeUnit >= 0x41 && codeUnit <= 0x5a) &&
        !(codeUnit >= 0x61 && codeUnit <= 0x7a)) {
      return false;
    }
  }
  return true;
}

bool isValidApplicationEnvironmentDesktopFileId(String desktopFileId) {
  return desktopFileId.isNotEmpty &&
      desktopFileId.endsWith('.desktop') &&
      !desktopFileId.contains('/') &&
      !desktopFileId.contains('\u0000') &&
      fitsUtf8ByteLimit(
        desktopFileId,
        applicationEnvironmentMaximumDesktopFileIdBytes,
      );
}

/// Android's ringer mode: whether the ringtone and notifications make a
/// sound, only vibrate, or neither.
enum PhoneRingerMode {
  normal,
  vibrate,
  silent;

  static PhoneRingerMode fromName(Object? name) => PhoneRingerMode.values
      .firstWhere((mode) => mode.name == name, orElse: () => normal);
}

@immutable
class ShellSoundSettings {
  const ShellSoundSettings({
    this.keyboardVibration = true,
    this.ringerMode = PhoneRingerMode.normal,
    this.appVolume = false,
    this.volumePanelLeft = false,
  });

  /// The on-screen keyboard's keys pulse the vibration motor.
  final bool keyboardVibration;

  /// Read by larksd (notification sounds and vibration) and calls-ringer.
  final PhoneRingerMode ringerMode;

  /// EvolutionX's show_app_volume: show per-app volume control in the volume
  /// dialog when apps are playing audio.
  final bool appVolume;

  /// EvolutionX's volume_panel_on_left, stored as its list's place: 0 left,
  /// 1 right.
  final bool volumePanelLeft;

  ShellSoundSettings copyWith({
    bool? keyboardVibration,
    PhoneRingerMode? ringerMode,
    bool? appVolume,
    bool? volumePanelLeft,
  }) {
    return ShellSoundSettings(
      keyboardVibration: keyboardVibration ?? this.keyboardVibration,
      ringerMode: ringerMode ?? this.ringerMode,
      appVolume: appVolume ?? this.appVolume,
      volumePanelLeft: volumePanelLeft ?? this.volumePanelLeft,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'keyboardVibration': keyboardVibration,
    'ringerMode': ringerMode.name,
    'appVolume': appVolume,
    'volumePanelPosition': volumePanelLeft ? 0 : 1,
  };

  factory ShellSoundSettings.fromJson(Object? value) {
    final json = _map(value);
    const defaults = ShellSoundSettings();
    return ShellSoundSettings(
      keyboardVibration: json['keyboardVibration'] is bool
          ? json['keyboardVibration'] as bool
          : defaults.keyboardVibration,
      ringerMode: PhoneRingerMode.fromName(json['ringerMode']),
      appVolume: json['appVolume'] is bool
          ? json['appVolume'] as bool
          : defaults.appVolume,
      volumePanelLeft: json['volumePanelPosition'] == 0,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellSoundSettings &&
        other.keyboardVibration == keyboardVibration &&
        other.ringerMode == ringerMode &&
        other.appVolume == appVolume &&
        other.volumePanelLeft == volumePanelLeft;
  }

  @override
  int get hashCode =>
      Object.hash(keyboardVibration, ringerMode, appVolume, volumePanelLeft);
}

/// The software keyboard. Its own section: larksd owns `keyboard`, the
/// XKB layouts, and replaces it on every shell update.
@immutable
class ShellOskSettings {
  const ShellOskSettings({
    this.layout = 'en',
    this.languages,
    this.multilingual,
    this.pcKeys = false,
    this.autocorrect = true,
    this.toolbarTools = defaultToolbarTools,
    this.menuTools = defaultMenuTools,
  });

  /// The keyboard language typed now, which gives the letters: 'en' (US
  /// QWERTY), 'es' (QWERTY with Ñ and Spanish accents) or an installed
  /// language pack's id ('de').
  final String layout;

  /// The keyboard languages that are on, in the order the language key
  /// steps through them; [layout] is one of them. Null until the user picks
  /// any (Settings' Languages page): then [layout] and every installed word
  /// list are on, as before language packs.
  final List<String>? languages;

  /// Per language, which of the other languages on its word suggestions
  /// also come from while it is typed (Gboard's multilingual typing): an
  /// empty list for none. A language it does not name suggests from every
  /// other language on.
  final Map<String, List<String>>? multilingual;

  /// A row of PC keys (Esc, Tab, Ctrl, Alt, Home, End, Page Up and Down,
  /// arrows) above the keys.
  final bool pcKeys;

  /// Whether a space or a mark after a misspelt word replaces it with the
  /// first suggestion. Suggestions show either way.
  final bool autocorrect;

  /// The tools on the keyboard's toolbar, between the menu button and the
  /// hide arrow, in order; as on Gboard, at most [maxToolbarTools].
  final List<String> toolbarTools;

  /// The other tools, in the order the menu shows them.
  final List<String> menuTools;

  /// The languages built into the keyboard.
  static const layouts = ['en', 'es'];

  /// A language id, as packs and larksd have them.
  static final _languageId = RegExp(r'^[a-z0-9_-]{2,16}$');

  static bool validLanguage(Object? id) =>
      id is String && _languageId.hasMatch(id);

  /// The languages on, the one typed first; empty while [languages] is
  /// null (English and every installed word list).
  List<String> get activeLanguages {
    final on = languages;
    if (on == null) return const [];
    return [layout, ...on.where((id) => id != layout)];
  }

  /// The languages words are suggested from while [layout] is typed: it,
  /// then the others on that [multilingual] picks for it, in their order.
  List<String> get suggestionLanguages {
    final on = activeLanguages;
    final picked = multilingual?[layout];
    if (on.isEmpty || picked == null) return on;
    return [layout, ...on.skip(1).where(picked.contains)];
  }

  /// Every keyboard tool, by id.
  static const tools = [
    'clipboard',
    'emoji',
    'textEditing',
    'pcKeys',
    'oneHanded',
  ];
  static const maxToolbarTools = 5;
  static const defaultToolbarTools = ['clipboard', 'emoji', 'textEditing'];
  static const defaultMenuTools = ['pcKeys', 'oneHanded'];

  ShellOskSettings copyWith({
    String? layout,
    List<String>? languages,
    Map<String, List<String>>? multilingual,
    bool? pcKeys,
    bool? autocorrect,
    List<String>? toolbarTools,
    List<String>? menuTools,
  }) {
    return ShellOskSettings(
      layout: layout ?? this.layout,
      languages: languages ?? this.languages,
      multilingual: multilingual ?? this.multilingual,
      pcKeys: pcKeys ?? this.pcKeys,
      autocorrect: autocorrect ?? this.autocorrect,
      toolbarTools: toolbarTools ?? this.toolbarTools,
      menuTools: menuTools ?? this.menuTools,
    );
  }

  Map<String, Object?> toJson() => {
    'layout': layout,
    if (languages != null) 'languages': languages,
    if (multilingual != null) 'multilingual': multilingual,
    'pcKeys': pcKeys,
    'autocorrect': autocorrect,
    'toolbarTools': toolbarTools,
    'menuTools': menuTools,
  };

  factory ShellOskSettings.fromJson(Object? value) {
    final json = _map(value);
    const defaults = ShellOskSettings();
    final layout = json['layout'];
    final (toolbar, menu) = arrangeTools(
      _toolList(json['toolbarTools']) ?? defaults.toolbarTools,
      _toolList(json['menuTools']) ?? defaults.menuTools,
    );
    final languages = json['languages'] is List
        ? List<String>.unmodifiable(<String>{
            for (final id in json['languages'] as List)
              if (validLanguage(id)) id as String,
          })
        : null;
    final multilingual = json['multilingual'] is Map
        ? Map<String, List<String>>.unmodifiable({
            for (final MapEntry(:key, :value)
                in (json['multilingual'] as Map).entries)
              if (validLanguage(key) && value is List)
                key as String: List<String>.unmodifiable([
                  for (final id in value)
                    if (validLanguage(id)) id as String,
                ]),
          })
        : null;
    return ShellOskSettings(
      layout: validLanguage(layout) ? layout as String : defaults.layout,
      languages: languages,
      multilingual: multilingual,
      pcKeys: json['pcKeys'] is bool ? json['pcKeys'] as bool : defaults.pcKeys,
      autocorrect: json['autocorrect'] is bool
          ? json['autocorrect'] as bool
          : defaults.autocorrect,
      toolbarTools: toolbar,
      menuTools: menu,
    );
  }

  static List<String>? _toolList(Object? value) => value is List
      ? [
          for (final id in value)
            if (id is String) id,
        ]
      : null;

  /// Known tools only, each once, the toolbar no longer than allowed; a tool
  /// in neither list (a new one) joins the end of the menu.
  static (List<String>, List<String>) arrangeTools(
    List<String> toolbar,
    List<String> menu,
  ) {
    final seen = <String>{};
    final bar = [
      for (final id in toolbar)
        if (tools.contains(id) && seen.add(id)) id,
    ];
    final overflow = bar.length > maxToolbarTools
        ? bar.sublist(maxToolbarTools)
        : const <String>[];
    if (overflow.isNotEmpty) bar.removeRange(maxToolbarTools, bar.length);
    final rest = [
      ...overflow,
      for (final id in menu)
        if (tools.contains(id) && seen.add(id)) id,
      for (final id in tools)
        if (seen.add(id)) id,
    ];
    return (List.unmodifiable(bar), List.unmodifiable(rest));
  }

  @override
  bool operator ==(Object other) {
    return other is ShellOskSettings &&
        other.layout == layout &&
        _sameList(other.languages ?? const ['-'], languages ?? const ['-']) &&
        _sameMultilingual(other.multilingual, multilingual) &&
        other.pcKeys == pcKeys &&
        other.autocorrect == autocorrect &&
        _sameList(other.toolbarTools, toolbarTools) &&
        _sameList(other.menuTools, menuTools);
  }

  static bool _sameMultilingual(
    Map<String, List<String>>? a,
    Map<String, List<String>>? b,
  ) {
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (final MapEntry(:key, :value) in a.entries) {
      final other = b[key];
      if (other == null || !_sameList(value, other)) return false;
    }
    return true;
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    layout,
    languages == null ? null : Object.hashAll(languages!),
    multilingual == null
        ? null
        : Object.hashAllUnordered(
            multilingual!.entries.map(
              (entry) => Object.hash(entry.key, Object.hashAll(entry.value)),
            ),
          ),
    pcKeys,
    autocorrect,
    Object.hashAll(toolbarTools),
    Object.hashAll(menuTools),
  );
}

@immutable
class ShellApplicationEnvironmentSettings {
  const ShellApplicationEnvironmentSettings({
    this.variables = const <String, String?>{},
    this.applications = const <String, Map<String, String?>>{},
  });

  /// Overrides applied to every application launched directly by Larks.
  final Map<String, String?> variables;
  final Map<String, Map<String, String?>> applications;

  Map<String, String?> variablesFor(String? desktopFileId) {
    if (desktopFileId == null) {
      return variables;
    }
    return applications[desktopFileId] ?? const <String, String?>{};
  }

  ShellApplicationEnvironmentSettings withOverride(
    String name,
    String? value, {
    String? desktopFileId,
  }) {
    if (!isValidApplicationEnvironmentVariableName(name)) {
      throw ArgumentError.value(name, 'name', 'invalid environment variable');
    }
    if (value != null &&
        !fitsUtf8ByteLimit(value, applicationEnvironmentMaximumValueBytes)) {
      throw ArgumentError.value(
        value,
        'value',
        'environment value is too long',
      );
    }
    if (desktopFileId != null &&
        !isValidApplicationEnvironmentDesktopFileId(desktopFileId)) {
      throw ArgumentError.value(
        desktopFileId,
        'desktopFileId',
        'invalid desktop-file ID',
      );
    }
    if (desktopFileId != null) {
      final scoped = <String, String?>{
        ...variablesFor(desktopFileId),
        name: value,
      };
      return ShellApplicationEnvironmentSettings(
        variables: variables,
        applications: _immutableApplicationEnvironmentMaps(
          <String, Map<String, String?>>{
            ...applications,
            desktopFileId: scoped,
          },
        ),
      );
    }
    return ShellApplicationEnvironmentSettings(
      variables: Map<String, String?>.unmodifiable(<String, String?>{
        ...variables,
        name: value,
      }),
      applications: applications,
    );
  }

  ShellApplicationEnvironmentSettings withoutOverride(
    String name, {
    String? desktopFileId,
  }) {
    final scoped = variablesFor(desktopFileId);
    if (!scoped.containsKey(name)) {
      return this;
    }
    final next = Map<String, String?>.of(scoped)..remove(name);
    if (desktopFileId != null) {
      final applicationMaps = <String, Map<String, String?>>{...applications};
      if (next.isEmpty) {
        applicationMaps.remove(desktopFileId);
      } else {
        applicationMaps[desktopFileId] = next;
      }
      return ShellApplicationEnvironmentSettings(
        variables: variables,
        applications: _immutableApplicationEnvironmentMaps(applicationMaps),
      );
    }
    return ShellApplicationEnvironmentSettings(
      variables: Map<String, String?>.unmodifiable(next),
      applications: applications,
    );
  }

  ShellApplicationEnvironmentSettings withoutApplication(String desktopFileId) {
    if (!applications.containsKey(desktopFileId)) {
      return this;
    }
    return ShellApplicationEnvironmentSettings(
      variables: variables,
      applications: _immutableApplicationEnvironmentMaps(
        <String, Map<String, String?>>{...applications}..remove(desktopFileId),
      ),
    );
  }

  factory ShellApplicationEnvironmentSettings.fromJson(Object? value) {
    final json = _map(value);
    if (json.values.every((value) => value == null || value is String)) {
      return ShellApplicationEnvironmentSettings(
        variables: _parseApplicationEnvironmentVariables(json),
      );
    }
    final variables = _parseApplicationEnvironmentVariables(json['default']);
    final applications = <String, Map<String, String?>>{};
    for (final entry in _map(json['applications']).entries) {
      if (!isValidApplicationEnvironmentDesktopFileId(entry.key)) {
        continue;
      }
      applications[entry.key] = _parseApplicationEnvironmentVariables(
        entry.value,
      );
    }
    return ShellApplicationEnvironmentSettings(
      variables: variables,
      applications: _immutableApplicationEnvironmentMaps(applications),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'default': <String, Object?>{
      for (final entry in variables.entries) entry.key: entry.value,
    },
    'applications': <String, Object?>{
      for (final application in applications.entries)
        application.key: <String, Object?>{
          for (final entry in application.value.entries) entry.key: entry.value,
        },
    },
  };

  @override
  bool operator ==(Object other) {
    return other is ShellApplicationEnvironmentSettings &&
        mapEquals(other.variables, variables) &&
        _applicationEnvironmentMapsEqual(other.applications, applications);
  }

  @override
  int get hashCode {
    final defaultEntries = variables.entries.toList(growable: false)
      ..sort((first, second) => first.key.compareTo(second.key));
    final applicationEntries = applications.entries.toList(growable: false)
      ..sort((first, second) => first.key.compareTo(second.key));
    return Object.hash(
      Object.hashAll(
        defaultEntries.map((entry) => Object.hash(entry.key, entry.value)),
      ),
      Object.hashAll(
        applicationEntries.map((application) {
          final entries = application.value.entries.toList(growable: false)
            ..sort((first, second) => first.key.compareTo(second.key));
          return Object.hash(
            application.key,
            Object.hashAll(
              entries.map((entry) => Object.hash(entry.key, entry.value)),
            ),
          );
        }),
      ),
    );
  }
}

Map<String, String?> _parseApplicationEnvironmentVariables(Object? value) {
  final variables = <String, String?>{};
  for (final entry in _map(value).entries) {
    if (isValidApplicationEnvironmentVariableName(entry.key) &&
        (entry.value == null || entry.value is String)) {
      final stringValue = entry.value as String?;
      if (stringValue == null ||
          fitsUtf8ByteLimit(
            stringValue,
            applicationEnvironmentMaximumValueBytes,
          )) {
        variables[entry.key] = stringValue;
      }
    }
  }
  return Map<String, String?>.unmodifiable(variables);
}

Map<String, Map<String, String?>> _immutableApplicationEnvironmentMaps(
  Map<String, Map<String, String?>> applications,
) {
  return Map<String, Map<String, String?>>.unmodifiable(
    <String, Map<String, String?>>{
      for (final entry in applications.entries)
        entry.key: Map<String, String?>.unmodifiable(entry.value),
    },
  );
}

bool _applicationEnvironmentMapsEqual(
  Map<String, Map<String, String?>> first,
  Map<String, Map<String, String?>> second,
) {
  if (first.length != second.length) {
    return false;
  }
  for (final entry in first.entries) {
    if (!mapEquals(entry.value, second[entry.key])) {
      return false;
    }
  }
  return true;
}

@immutable
class ShellSettings {
  const ShellSettings({
    this.inputDeck = const InputDeckSettings(),
    this.localization = const ShellLocalizationSettings(),
    this.appearance = const ShellAppearanceSettings(),
    this.layout = const ShellLayoutSettings(),
    this.overlays = const ShellOverlaySettings(),
    this.animations = const ShellAnimationSettings(),
    this.home = const ShellHomeSettings(),
    this.lockScreen = const ShellLockScreenSettings(),
    this.statusBar = const ShellStatusBarSettings(),
    this.quickSettings = const ShellQuickSettingsSettings(),
    this.power = const ShellPowerSettings(),
    this.gestures = const ShellGesturesSettings(),
    this.accessibility = const ShellAccessibilitySettings(),
    this.weather = const ShellWeatherSettings(),
    this.powerMenu = const PowerMenuSettings(),
    this.notifications = const ShellNotificationSettings(),
    this.sound = const ShellSoundSettings(),
    this.display = const ShellDisplaySettings(),
    this.osk = const ShellOskSettings(),
    this.applicationEnvironment = const ShellApplicationEnvironmentSettings(),
  });

  // Blur levels are additive in schema 9. Keep emitting the derived legacy
  // sigma so older shells can read settings written by this version.
  static const int schemaVersion = 30;

  final InputDeckSettings inputDeck;
  final ShellLocalizationSettings localization;
  final ShellAppearanceSettings appearance;
  final ShellLayoutSettings layout;
  final ShellOverlaySettings overlays;
  final ShellAnimationSettings animations;
  final ShellHomeSettings home;
  final ShellLockScreenSettings lockScreen;
  final ShellStatusBarSettings statusBar;
  final ShellQuickSettingsSettings quickSettings;
  final ShellPowerSettings power;
  final ShellGesturesSettings gestures;
  final ShellAccessibilitySettings accessibility;
  final ShellWeatherSettings weather;
  final PowerMenuSettings powerMenu;
  final ShellNotificationSettings notifications;
  final ShellSoundSettings sound;
  final ShellDisplaySettings display;
  final ShellOskSettings osk;
  final ShellApplicationEnvironmentSettings applicationEnvironment;

  ShellSettings copyWith({
    InputDeckSettings? inputDeck,
    ShellLocalizationSettings? localization,
    ShellAppearanceSettings? appearance,
    ShellLayoutSettings? layout,
    ShellOverlaySettings? overlays,
    ShellAnimationSettings? animations,
    ShellHomeSettings? home,
    ShellLockScreenSettings? lockScreen,
    ShellStatusBarSettings? statusBar,
    ShellQuickSettingsSettings? quickSettings,
    ShellPowerSettings? power,
    ShellGesturesSettings? gestures,
    ShellAccessibilitySettings? accessibility,
    ShellWeatherSettings? weather,
    PowerMenuSettings? powerMenu,
    ShellNotificationSettings? notifications,
    ShellSoundSettings? sound,
    ShellDisplaySettings? display,
    ShellOskSettings? osk,
    ShellApplicationEnvironmentSettings? applicationEnvironment,
  }) {
    return ShellSettings(
      inputDeck: inputDeck ?? this.inputDeck,
      localization: localization ?? this.localization,
      appearance: appearance ?? this.appearance,
      layout: layout ?? this.layout,
      overlays: overlays ?? this.overlays,
      animations: animations ?? this.animations,
      home: home ?? this.home,
      lockScreen: lockScreen ?? this.lockScreen,
      statusBar: statusBar ?? this.statusBar,
      quickSettings: quickSettings ?? this.quickSettings,
      power: power ?? this.power,
      gestures: gestures ?? this.gestures,
      accessibility: accessibility ?? this.accessibility,
      weather: weather ?? this.weather,
      powerMenu: powerMenu ?? this.powerMenu,
      notifications: notifications ?? this.notifications,
      sound: sound ?? this.sound,
      display: display ?? this.display,
      osk: osk ?? this.osk,
      applicationEnvironment:
          applicationEnvironment ?? this.applicationEnvironment,
    );
  }

  /// Returns only the typed fields changed since [previous].
  ///
  /// The settings controller uses this patch while a debounced native write
  /// is pending, so a concurrent authoritative update can be merged without
  /// serializing and recursively comparing two complete documents per input
  /// event.
  Map<String, Object?> differenceFrom(ShellSettings previous) {
    final patch = <String, Object?>{};
    if (inputDeck != previous.inputDeck) {
      patch['inputDeck'] = inputDeck.toJson();
    }

    if (localization != previous.localization) {
      final section = <String, Object?>{};
      if (localization.locale != previous.localization.locale) {
        section['locale'] = localization.locale.name;
      }
      if (localization.twentyFourHourClock !=
          previous.localization.twentyFourHourClock) {
        section['twentyFourHourClock'] = localization.twentyFourHourClock;
      }
      patch['localization'] = section;
    }

    if (appearance != previous.appearance) {
      final before = previous.appearance;
      final section = <String, Object?>{};
      if (appearance.colorSchemePreference != before.colorSchemePreference) {
        section['colorSchemePreference'] =
            appearance.colorSchemePreference.name;
      }
      if (appearance.accentSource != before.accentSource) {
        section['accentSource'] = appearance.accentSource.name;
      }
      if (appearance.customAccentColor != before.customAccentColor) {
        section['customAccentColor'] = appearance.customAccentColor.toARGB32();
      }
      if (appearance.fontFamily != before.fontFamily) {
        section['fontFamily'] = appearance.fontFamily;
      }
      if (appearance.cornerRadiusScale != before.cornerRadiusScale) {
        section['cornerRadiusScale'] = appearance.cornerRadiusScale;
      }
      if (appearance.monitorCornerRadiusScale !=
          before.monitorCornerRadiusScale) {
        section['monitorCornerRadiusScale'] =
            appearance.monitorCornerRadiusScale;
      }
      if (appearance.panelOpacity != before.panelOpacity) {
        section['panelOpacity'] = appearance.panelOpacity;
      }
      if (appearance.cardOpacity != before.cardOpacity) {
        section['cardOpacity'] = appearance.cardOpacity;
      }
      if (appearance.transparencyMode != before.transparencyMode) {
        section['transparencyMode'] = appearance.transparencyMode.name;
      }
      if (appearance.backdropBlurLevel != before.backdropBlurLevel) {
        section['backdropBlurLevel'] = appearance.backdropBlurLevel.name;
        section['backdropBlurSigma'] = appearance.backdropBlurLevel.sigma;
      }
      if (appearance.backdropBlurOpacityThreshold !=
          before.backdropBlurOpacityThreshold) {
        section['backdropBlurPixelOpacityThreshold'] =
            appearance.backdropBlurOpacityThreshold;
      }
      if (appearance.applicationThemingEnabled !=
          before.applicationThemingEnabled) {
        section['applicationThemingEnabled'] =
            appearance.applicationThemingEnabled;
      }
      if (appearance.glass != before.glass) {
        section['glass'] = appearance.glass.toJson();
      }
      if (appearance.focusedWindowBorderEnabled !=
          before.focusedWindowBorderEnabled) {
        section['focusedWindowBorderEnabled'] =
            appearance.focusedWindowBorderEnabled;
      }
      if (appearance.focusedWindowOpacity != before.focusedWindowOpacity) {
        section['focusedWindowOpacity'] = appearance.focusedWindowOpacity;
      }
      if (appearance.unfocusedWindowOpacity != before.unfocusedWindowOpacity) {
        section['unfocusedWindowOpacity'] = appearance.unfocusedWindowOpacity;
      }
      if (appearance.cursorSize != before.cursorSize) {
        section['cursorSize'] = appearance.cursorSize;
      }
      if (appearance.cursorThemeId != before.cursorThemeId) {
        section['cursorThemeId'] = appearance.cursorThemeId;
      }
      if (appearance.allowClientCursorSurfaces !=
          before.allowClientCursorSurfaces) {
        section['allowClientCursorSurfaces'] =
            appearance.allowClientCursorSurfaces;
      }
      if (appearance.paletteStyle != before.paletteStyle) {
        section['paletteStyle'] = appearance.paletteStyle.name;
      }
      if (appearance.paletteContrast != before.paletteContrast) {
        section['paletteContrast'] = appearance.paletteContrast;
      }
      if (appearance.paletteFidelity != before.paletteFidelity) {
        section['paletteFidelity'] = appearance.paletteFidelity;
      }
      if (appearance.paletteTuning != before.paletteTuning) {
        section['paletteTuning'] = appearance.paletteTuning.toJson();
      }
      if (appearance.iconShape != before.iconShape) {
        section['iconShape'] = appearance.iconShape;
      }
      patch['appearance'] = section;
    }

    if (layout != previous.layout) {
      final before = previous.layout;
      final section = <String, Object?>{};
      if (layout.keyboardResizeStep != before.keyboardResizeStep) {
        section['keyboardResizeStep'] = layout.keyboardResizeStep;
      }
      if (layout.windowLayout != before.windowLayout) {
        section['windowLayout'] = layout.windowLayout.name;
      }
      if (layout.scrollingLayoutPreserveSwapSizes !=
          before.scrollingLayoutPreserveSwapSizes) {
        section['scrollingLayoutPreserveSwapSizes'] =
            layout.scrollingLayoutPreserveSwapSizes;
      }
      if (layout.scrollingLayoutWheelSpeed !=
          before.scrollingLayoutWheelSpeed) {
        section['scrollingLayoutWheelSpeed'] = layout.scrollingLayoutWheelSpeed;
      }
      if (layout.scrollingLayoutWheelUpDirection !=
          before.scrollingLayoutWheelUpDirection) {
        section['scrollingLayoutWheelUpDirection'] =
            layout.scrollingLayoutWheelUpDirection.name;
      }
      if (layout.workspacesEnabled != before.workspacesEnabled) {
        section['workspacesEnabled'] = layout.workspacesEnabled;
      }
      if (layout.workspaceCount != before.workspaceCount) {
        section['workspaceCount'] = layout.workspaceCount;
      }
      if (layout.workspaceSwitchingOrientation !=
          before.workspaceSwitchingOrientation) {
        section['workspaceSwitchingOrientation'] =
            layout.workspaceSwitchingOrientation.name;
      }
      if (layout.systemBarSide != before.systemBarSide) {
        section['systemBarSide'] = layout.systemBarSide?.name;
      }
      if (!listEquals(
        layout.systemBarOutputNames,
        before.systemBarOutputNames,
      )) {
        section['systemBarOutputs'] = layout.systemBarOutputNames;
      }
      if (layout.systemBarThickness != before.systemBarThickness) {
        section['systemBarThickness'] = layout.systemBarThickness;
      }
      if (layout.maximizePadding != before.maximizePadding) {
        section['maximizePadding'] = layout.maximizePadding;
      }
      if (layout.minimizedWindowPlacement != before.minimizedWindowPlacement) {
        section['minimizedWindowPlacement'] =
            layout.minimizedWindowPlacement.name;
      }
      if (layout.clipboardTrayEdge != before.clipboardTrayEdge) {
        section['clipboardTrayEdge'] = layout.clipboardTrayEdge.name;
      }
      if (layout.clipboardTrayExtent != before.clipboardTrayExtent) {
        section['clipboardTrayExtent'] = layout.clipboardTrayExtent;
      }
      patch['layout'] = section;
    }

    if (overlays != previous.overlays) {
      final before = previous.overlays;
      final section = <String, Object?>{};
      if (overlays.launcher != before.launcher) {
        section['launcher'] = _placementToJson(overlays.launcher);
      }
      if (overlays.dashboard != before.dashboard) {
        section['dashboard'] = _placementToJson(overlays.dashboard);
      }
      if (overlays.notifications != before.notifications) {
        section['notifications'] = _placementToJson(overlays.notifications);
      }
      if (overlays.systemHud != before.systemHud) {
        section['systemHud'] = _placementToJson(overlays.systemHud);
      }
      patch['overlays'] = section;
    }

    if (animations != previous.animations) {
      final before = previous.animations;
      final section = <String, Object?>{};
      if (animations.windowCloseEffect != before.windowCloseEffect) {
        section['windowCloseEffect'] = animations.windowCloseEffect.name;
      }
      if (animations.durationScale != before.durationScale) {
        section['durationScale'] = animations.durationScale;
      }
      if (animations.panelTravel != before.panelTravel) {
        section['panelTravel'] = animations.panelTravel;
      }
      if (animations.animateLockScreen != before.animateLockScreen) {
        section['animateLockScreen'] = animations.animateLockScreen;
      }
      if (animations.screenOffAnimation != before.screenOffAnimation) {
        section['screenOffAnimation'] = animations.screenOffAnimation.wireValue;
      }
      patch['animations'] = section;
    }

    if (statusBar != previous.statusBar) {
      patch['statusBar'] = statusBar.toJson();
    }
    if (quickSettings != previous.quickSettings) {
      patch['quickSettings'] = quickSettings.toJson();
    }
    if (home != previous.home) {
      patch['home'] = home.toJson();
    }

    if (lockScreen != previous.lockScreen) {
      final before = previous.lockScreen;
      final section = <String, Object?>{};
      if (lockScreen.useSystemWallpaper != before.useSystemWallpaper) {
        section['useSystemWallpaper'] = lockScreen.useSystemWallpaper;
      }
      if (lockScreen.dimAmount != before.dimAmount) {
        section['dimAmount'] = lockScreen.dimAmount;
      }
      if (lockScreen.blurRadius != before.blurRadius) {
        section['blurRadius'] = lockScreen.blurRadius;
      }
      if (lockScreen.clockScale != before.clockScale) {
        section['clockScale'] = lockScreen.clockScale;
      }
      if (lockScreen.showSystemStatus != before.showSystemStatus) {
        section['showSystemStatus'] = lockScreen.showSystemStatus;
      }
      if (lockScreen.fingerprintUnlock != before.fingerprintUnlock) {
        section['fingerprintUnlock'] = lockScreen.fingerprintUnlock;
      }
      if (lockScreen.fingerprintRipple != before.fingerprintRipple) {
        section['fingerprintRipple'] = lockScreen.fingerprintRipple;
      }
      if (lockScreen.fingerprintSuccessVibrate !=
          before.fingerprintSuccessVibrate) {
        section['fingerprintSuccessVibrate'] =
            lockScreen.fingerprintSuccessVibrate;
      }
      if (lockScreen.fingerprintErrorVibrate !=
          before.fingerprintErrorVibrate) {
        section['fingerprintErrorVibrate'] = lockScreen.fingerprintErrorVibrate;
      }
      if (lockScreen.screenOffFingerprintUnlock !=
          before.screenOffFingerprintUnlock) {
        section['screenOffFingerprintUnlock'] =
            lockScreen.screenOffFingerprintUnlock;
      }
      if (lockScreen.udfpsIcon != before.udfpsIcon) {
        section['udfpsIcon'] = lockScreen.udfpsIcon;
      }
      if (lockScreen.udfpsAnimation != before.udfpsAnimation) {
        section['udfpsAnimation'] = lockScreen.udfpsAnimation;
      }
      if (lockScreen.autoPinConfirm != before.autoPinConfirm) {
        section['autoPinConfirm'] = lockScreen.autoPinConfirm;
      }
      if (lockScreen.enhancedPinPrivacy != before.enhancedPinPrivacy) {
        section['enhancedPinPrivacy'] = lockScreen.enhancedPinPrivacy;
      }
      if (lockScreen.scramblePinLayout != before.scramblePinLayout) {
        section['scramblePinLayout'] = lockScreen.scramblePinLayout;
      }
      if (lockScreen.callsApp != before.callsApp) {
        section['callsApp'] = lockScreen.callsApp;
      }
      if (lockScreen.chargingStats != before.chargingStats) {
        section['chargingStats'] = lockScreen.chargingStats;
      }
      if (lockScreen.powerMenuOnLockScreen != before.powerMenuOnLockScreen) {
        section['powerMenuOnLockScreen'] = lockScreen.powerMenuOnLockScreen;
      }
      if (lockScreen.alwaysOnDisplay != before.alwaysOnDisplay) {
        section['alwaysOnDisplay'] = lockScreen.alwaysOnDisplay;
      }
      if (lockScreen.alwaysOnSchedule != before.alwaysOnSchedule) {
        section.addAll(lockScreen.alwaysOnSchedule.toJson('alwaysOn'));
      }
      if (lockScreen.musicTicker != before.musicTicker) {
        section['musicTicker'] = lockScreen.musicTicker;
      }
      if (lockScreen.text != before.text) {
        section['text'] = lockScreen.text;
      }
      if (lockScreen.dynamicClock != before.dynamicClock) {
        section['dynamicClock'] = lockScreen.dynamicClock;
      }
      if (lockScreen.ambientWallpaper != before.ambientWallpaper) {
        section['ambientWallpaper'] = lockScreen.ambientWallpaper;
      }
      if (lockScreen.depthWallpaper != before.depthWallpaper) {
        section['depthWallpaper'] = lockScreen.depthWallpaper;
      }
      if (lockScreen.mediaArt != before.mediaArt) {
        section['mediaArt'] = lockScreen.mediaArt;
      }
      if (lockScreen.mediaArtAod != before.mediaArtAod) {
        section['mediaArtAod'] = lockScreen.mediaArtAod;
      }
      if (lockScreen.mediaArtAodDim != before.mediaArtAodDim) {
        section['mediaArtAodDim'] = lockScreen.mediaArtAodDim;
      }
      if (lockScreen.mediaArtFilter != before.mediaArtFilter) {
        section['mediaArtFilter'] = lockScreen.mediaArtFilter;
      }
      if (lockScreen.mediaArtFade != before.mediaArtFade) {
        section['mediaArtFade'] = lockScreen.mediaArtFade;
      }
      if (lockScreen.mediaArtBlur != before.mediaArtBlur) {
        section['mediaArtBlur'] = lockScreen.mediaArtBlur;
      }
      if (lockScreen.nowPlaying != before.nowPlaying) {
        section['nowPlaying'] = lockScreen.nowPlaying;
      }
      if (lockScreen.nowPlayingAod != before.nowPlayingAod) {
        section['nowPlayingAod'] = lockScreen.nowPlayingAod;
      }
      if (lockScreen.smartspace != before.smartspace) {
        section['smartspace'] = lockScreen.smartspace;
      }
      if (lockScreen.weather != before.weather) {
        section['weather'] = lockScreen.weather;
      }
      if (lockScreen.weatherLocation != before.weatherLocation) {
        section['weatherLocation'] = lockScreen.weatherLocation;
      }
      if (lockScreen.weatherText != before.weatherText) {
        section['weatherText'] = lockScreen.weatherText;
      }
      if (lockScreen.weatherWind != before.weatherWind) {
        section['weatherWind'] = lockScreen.weatherWind;
      }
      if (lockScreen.weatherHumidity != before.weatherHumidity) {
        section['weatherHumidity'] = lockScreen.weatherHumidity;
      }
      if (lockScreen.pulse != before.pulse) {
        section['pulse'] = lockScreen.pulse;
      }
      if (lockScreen.pulseHaptics != before.pulseHaptics) {
        section['pulseHaptics'] = lockScreen.pulseHaptics;
      }
      if (lockScreen.pulseStyle != before.pulseStyle) {
        section['pulseStyle'] = lockScreen.pulseStyle;
      }
      if (lockScreen.pulseCapture != before.pulseCapture) {
        section['pulseCapture'] = lockScreen.pulseCapture;
      }
      if (lockScreen.pulseRounded != before.pulseRounded) {
        section['pulseRounded'] = lockScreen.pulseRounded;
      }
      if (lockScreen.pulseColor != before.pulseColor) {
        section['pulseColor'] = lockScreen.pulseColor;
      }
      if (lockScreen.pulseCustomColor != before.pulseCustomColor) {
        section['pulseCustomColor'] = lockScreen.pulseCustomColor;
      }
      if (lockScreen.pulseBars != before.pulseBars) {
        section['pulseBars'] = lockScreen.pulseBars;
      }
      if (lockScreen.pulseHeight != before.pulseHeight) {
        section['pulseHeight'] = lockScreen.pulseHeight;
      }
      if (lockScreen.leftShortcut != before.leftShortcut) {
        section['leftShortcut'] = lockScreen.leftShortcut;
      }
      if (lockScreen.rightShortcut != before.rightShortcut) {
        section['rightShortcut'] = lockScreen.rightShortcut;
      }
      if (lockScreen.chargingAnimation != before.chargingAnimation) {
        section['chargingAnimation'] = lockScreen.chargingAnimation;
      }
      if (lockScreen.chargingAnimationStyle != before.chargingAnimationStyle) {
        section['chargingAnimationStyle'] = lockScreen.chargingAnimationStyle;
      }
      if (lockScreen.chargingRippleOpacity != before.chargingRippleOpacity) {
        section['chargingRippleOpacity'] = lockScreen.chargingRippleOpacity;
      }
      if (lockScreen.chargingGlowIntensity != before.chargingGlowIntensity) {
        section['chargingGlowIntensity'] = lockScreen.chargingGlowIntensity;
      }
      if (lockScreen.chargingArcCount != before.chargingArcCount) {
        section['chargingArcCount'] = lockScreen.chargingArcCount;
      }
      if (lockScreen.chargingColorMode != before.chargingColorMode) {
        section['chargingColorMode'] = lockScreen.chargingColorMode;
      }
      if (lockScreen.chargingShowOnLockscreen !=
          before.chargingShowOnLockscreen) {
        section['chargingShowOnLockscreen'] =
            lockScreen.chargingShowOnLockscreen;
      }
      if (lockScreen.chargingShowOnAod != before.chargingShowOnAod) {
        section['chargingShowOnAod'] = lockScreen.chargingShowOnAod;
      }
      if (lockScreen.edgeLight != before.edgeLight) {
        section['edgeLight'] = lockScreen.edgeLight;
      }
      if (lockScreen.edgeLightPulseCount != before.edgeLightPulseCount) {
        section['edgeLightPulseCount'] = lockScreen.edgeLightPulseCount;
      }
      if (lockScreen.edgeLightStrokeWidth != before.edgeLightStrokeWidth) {
        section['edgeLightStrokeWidth'] = lockScreen.edgeLightStrokeWidth;
      }
      if (lockScreen.edgeLightSpread != before.edgeLightSpread) {
        section['edgeLightSpread'] = lockScreen.edgeLightSpread;
      }
      if (lockScreen.edgeLightIntensity != before.edgeLightIntensity) {
        section['edgeLightIntensity'] = lockScreen.edgeLightIntensity;
      }
      if (lockScreen.edgeLightColorMode != before.edgeLightColorMode) {
        section['edgeLightColorMode'] = lockScreen.edgeLightColorMode;
      }
      if (lockScreen.edgeLightStyle != before.edgeLightStyle) {
        section['edgeLightStyle'] = lockScreen.edgeLightStyle;
      }
      if (lockScreen.edgeLightAnimation != before.edgeLightAnimation) {
        section['edgeLightAnimation'] = lockScreen.edgeLightAnimation;
      }
      if (lockScreen.edgeLightCustomColor != before.edgeLightCustomColor) {
        section['edgeLightCustomColor'] = lockScreen.edgeLightCustomColor;
      }
      patch['lockScreen'] = section;
    }

    if (gestures != previous.gestures) {
      patch['gestures'] = gestures.toJson();
    }
    if (accessibility != previous.accessibility) {
      patch['accessibility'] = accessibility.toJson();
    }
    if (weather != previous.weather) {
      patch['weather'] = weather.toJson();
    }
    if (powerMenu != previous.powerMenu) {
      patch['powerMenu'] = powerMenu.toJson();
    }

    if (power != previous.power) {
      final before = previous.power;
      final section = <String, Object?>{};
      if (power.powerButtonAction != before.powerButtonAction) {
        section['powerButtonAction'] = power.powerButtonAction.name;
      }
      if (power.idleLockEnabled != before.idleLockEnabled) {
        section['idleLockEnabled'] = power.idleLockEnabled;
      }
      if (power.idleLockTimeoutSeconds != before.idleLockTimeoutSeconds) {
        section['idleLockTimeoutSeconds'] = power.idleLockTimeoutSeconds;
      }
      if (power.idleDpmsEnabled != before.idleDpmsEnabled) {
        section['idleDpmsEnabled'] = power.idleDpmsEnabled;
      }
      if (power.idleDpmsTimeoutSeconds != before.idleDpmsTimeoutSeconds) {
        section['idleDpmsTimeoutSeconds'] = power.idleDpmsTimeoutSeconds;
      }
      if (power.idleSuspendEnabled != before.idleSuspendEnabled) {
        section['idleSuspendEnabled'] = power.idleSuspendEnabled;
      }
      if (power.idleSuspendTimeoutSeconds != before.idleSuspendTimeoutSeconds) {
        section['idleSuspendTimeoutSeconds'] = power.idleSuspendTimeoutSeconds;
      }
      if (power.suspendMode != before.suspendMode) {
        section['suspendMode'] = power.suspendMode.name;
      }
      if (power.screenOffLockDelaySeconds != before.screenOffLockDelaySeconds) {
        section['screenOffLockDelaySeconds'] = power.screenOffLockDelaySeconds;
      }
      if (power.advancedRestart != before.advancedRestart) {
        section['advancedRestart'] = power.advancedRestart;
      }
      if (power.advancedRestartSecured != before.advancedRestartSecured) {
        section['advancedRestartSecured'] = power.advancedRestartSecured;
      }
      patch['power'] = section;
    }

    if (notifications != previous.notifications) {
      patch['notifications'] = notifications.toJson();
    }

    if (sound != previous.sound) {
      patch['sound'] = sound.toJson();
    }

    if (display != previous.display) {
      patch['display'] = display.toJson();
    }

    if (osk != previous.osk) {
      patch['osk'] = osk.toJson();
    }

    if (applicationEnvironment != previous.applicationEnvironment) {
      // This section is a complete desired map: absence means delete the
      // override, so it must never be recursively merged with an older map.
      patch['applicationEnvironment'] = applicationEnvironment.toJson();
    }

    return patch;
  }

  Map<String, Object> toJson() {
    return <String, Object>{
      'version': schemaVersion,
      'localization': <String, Object>{
        'locale': localization.locale.name,
        'twentyFourHourClock': localization.twentyFourHourClock,
      },
      'appearance': <String, Object>{
        'colorSchemePreference': appearance.colorSchemePreference.name,
        'accentSource': appearance.accentSource.name,
        'customAccentColor': appearance.customAccentColor.toARGB32(),
        'fontFamily': appearance.fontFamily,
        'cornerRadiusScale': appearance.cornerRadiusScale,
        'monitorCornerRadiusScale': appearance.monitorCornerRadiusScale,
        'panelOpacity': appearance.panelOpacity,
        'cardOpacity': appearance.cardOpacity,
        'transparencyMode': appearance.transparencyMode.name,
        'backdropBlurLevel': appearance.backdropBlurLevel.name,
        'backdropBlurSigma': appearance.backdropBlurLevel.sigma,
        'backdropBlurPixelOpacityThreshold':
            appearance.backdropBlurOpacityThreshold,
        'glass': appearance.glass.toJson(),
        'applicationThemingEnabled': appearance.applicationThemingEnabled,
        'focusedWindowBorderEnabled': appearance.focusedWindowBorderEnabled,
        'focusedWindowOpacity': appearance.focusedWindowOpacity,
        'unfocusedWindowOpacity': appearance.unfocusedWindowOpacity,
        'cursorSize': appearance.cursorSize,
        'cursorThemeId': appearance.cursorThemeId,
        'allowClientCursorSurfaces': appearance.allowClientCursorSurfaces,
        'paletteStyle': appearance.paletteStyle.name,
        'paletteContrast': appearance.paletteContrast,
        'paletteFidelity': appearance.paletteFidelity,
        'paletteTuning': appearance.paletteTuning.toJson(),
        'iconShape': appearance.iconShape,
      },
      'layout': <String, Object?>{
        'windowLayout': layout.windowLayout.name,
        'keyboardResizeStep': layout.keyboardResizeStep,
        'scrollingLayoutPreserveSwapSizes':
            layout.scrollingLayoutPreserveSwapSizes,
        'scrollingLayoutWheelSpeed': layout.scrollingLayoutWheelSpeed,
        'scrollingLayoutWheelUpDirection':
            layout.scrollingLayoutWheelUpDirection.name,
        'workspacesEnabled': layout.workspacesEnabled,
        'workspaceCount': layout.workspaceCount,
        'workspaceSwitchingOrientation':
            layout.workspaceSwitchingOrientation.name,
        'systemBarSide': layout.systemBarSide?.name,
        'systemBarOutputs': layout.systemBarOutputNames,
        'systemBarThickness': layout.systemBarThickness,
        'maximizePadding': layout.maximizePadding,
        'minimizedWindowPlacement': layout.minimizedWindowPlacement.name,
        'clipboardTrayEdge': layout.clipboardTrayEdge.name,
        'clipboardTrayExtent': layout.clipboardTrayExtent,
      },
      'overlays': <String, Object>{
        'launcher': _placementToJson(overlays.launcher),
        'dashboard': _placementToJson(overlays.dashboard),
        'notifications': _placementToJson(overlays.notifications),
        'systemHud': _placementToJson(overlays.systemHud),
      },
      'animations': <String, Object>{
        'windowCloseEffect': animations.windowCloseEffect.name,
        'durationScale': animations.durationScale,
        'panelTravel': animations.panelTravel,
        'animateLockScreen': animations.animateLockScreen,
        'screenOffAnimation': animations.screenOffAnimation.wireValue,
      },
      'home': home.toJson(),
      'statusBar': statusBar.toJson(),
      'quickSettings': quickSettings.toJson(),
      'lockScreen': <String, Object>{
        'useSystemWallpaper': lockScreen.useSystemWallpaper,
        'dimAmount': lockScreen.dimAmount,
        'blurRadius': lockScreen.blurRadius,
        'clockScale': lockScreen.clockScale,
        'showSystemStatus': lockScreen.showSystemStatus,
        'fingerprintUnlock': lockScreen.fingerprintUnlock,
        'fingerprintRipple': lockScreen.fingerprintRipple,
        'fingerprintSuccessVibrate': lockScreen.fingerprintSuccessVibrate,
        'fingerprintErrorVibrate': lockScreen.fingerprintErrorVibrate,
        'screenOffFingerprintUnlock': lockScreen.screenOffFingerprintUnlock,
        'udfpsIcon': lockScreen.udfpsIcon,
        'udfpsAnimation': lockScreen.udfpsAnimation,
        'autoPinConfirm': lockScreen.autoPinConfirm,
        'enhancedPinPrivacy': lockScreen.enhancedPinPrivacy,
        'scramblePinLayout': lockScreen.scramblePinLayout,
        'callsApp': lockScreen.callsApp,
        'chargingStats': lockScreen.chargingStats,
        'powerMenuOnLockScreen': lockScreen.powerMenuOnLockScreen,
        'alwaysOnDisplay': lockScreen.alwaysOnDisplay,
        ...lockScreen.alwaysOnSchedule.toJson('alwaysOn'),
        'musicTicker': lockScreen.musicTicker,
        'text': lockScreen.text,
        'dynamicClock': lockScreen.dynamicClock,
        'ambientWallpaper': lockScreen.ambientWallpaper,
        'depthWallpaper': lockScreen.depthWallpaper,
        'mediaArt': lockScreen.mediaArt,
        'mediaArtAod': lockScreen.mediaArtAod,
        'mediaArtAodDim': lockScreen.mediaArtAodDim,
        'mediaArtFilter': lockScreen.mediaArtFilter,
        'mediaArtFade': lockScreen.mediaArtFade,
        'mediaArtBlur': lockScreen.mediaArtBlur,
        'nowPlaying': lockScreen.nowPlaying,
        'nowPlayingAod': lockScreen.nowPlayingAod,
        'smartspace': lockScreen.smartspace,
        'weather': lockScreen.weather,
        'weatherLocation': lockScreen.weatherLocation,
        'weatherText': lockScreen.weatherText,
        'weatherWind': lockScreen.weatherWind,
        'weatherHumidity': lockScreen.weatherHumidity,
        'pulse': lockScreen.pulse,
        'pulseHaptics': lockScreen.pulseHaptics,
        'pulseStyle': lockScreen.pulseStyle,
        'pulseCapture': lockScreen.pulseCapture,
        'pulseRounded': lockScreen.pulseRounded,
        'pulseColor': lockScreen.pulseColor,
        'pulseCustomColor': lockScreen.pulseCustomColor,
        'pulseBars': lockScreen.pulseBars,
        'pulseHeight': lockScreen.pulseHeight,
        'leftShortcut': lockScreen.leftShortcut,
        'rightShortcut': lockScreen.rightShortcut,
        'chargingAnimation': lockScreen.chargingAnimation,
        'chargingAnimationStyle': lockScreen.chargingAnimationStyle,
        'chargingRippleOpacity': lockScreen.chargingRippleOpacity,
        'chargingGlowIntensity': lockScreen.chargingGlowIntensity,
        'chargingArcCount': lockScreen.chargingArcCount,
        'chargingColorMode': lockScreen.chargingColorMode,
        'chargingShowOnLockscreen': lockScreen.chargingShowOnLockscreen,
        'chargingShowOnAod': lockScreen.chargingShowOnAod,
        'edgeLight': lockScreen.edgeLight,
        'edgeLightPulseCount': lockScreen.edgeLightPulseCount,
        'edgeLightStrokeWidth': lockScreen.edgeLightStrokeWidth,
        'edgeLightSpread': lockScreen.edgeLightSpread,
        'edgeLightIntensity': lockScreen.edgeLightIntensity,
        'edgeLightColorMode': lockScreen.edgeLightColorMode,
        'edgeLightStyle': lockScreen.edgeLightStyle,
        'edgeLightAnimation': lockScreen.edgeLightAnimation,
        'edgeLightCustomColor': lockScreen.edgeLightCustomColor,
      },
      'power': <String, Object>{
        'powerButtonAction': power.powerButtonAction.name,
        'idleLockEnabled': power.idleLockEnabled,
        'idleLockTimeoutSeconds': power.idleLockTimeoutSeconds,
        'idleDpmsEnabled': power.idleDpmsEnabled,
        'idleDpmsTimeoutSeconds': power.idleDpmsTimeoutSeconds,
        'idleSuspendEnabled': power.idleSuspendEnabled,
        'idleSuspendTimeoutSeconds': power.idleSuspendTimeoutSeconds,
        'suspendMode': power.suspendMode.name,
        'screenOffLockDelaySeconds': power.screenOffLockDelaySeconds,
        'advancedRestart': power.advancedRestart,
        'advancedRestartSecured': power.advancedRestartSecured,
      },
      'notifications': notifications.toJson(),
      'sound': sound.toJson(),
      'display': display.toJson(),
      'osk': osk.toJson(),
      'gestures': gestures.toJson(),
      'accessibility': accessibility.toJson(),
      'weather': weather.toJson(),
      'powerMenu': powerMenu.toJson(),
      'inputDeck': inputDeck.toJson(),
      'applicationEnvironment': applicationEnvironment.toJson(),
    };
  }

  factory ShellSettings.fromJson(Map<String, dynamic> json) {
    final defaults = const ShellSettings();
    final localizationJson = _map(json['localization']);
    final appearanceJson = _map(json['appearance']);
    final layoutJson = _map(json['layout']);
    final overlaysJson = _map(json['overlays']);
    final animationsJson = _map(json['animations']);
    final homeJson = _map(json['home']);
    final lockJson = _map(json['lockScreen']);
    final powerJson = _map(json['power']);
    final legacyHoverTriggersEnabled = overlaysJson['hoverTriggersEnabled'];
    final launcherFallback = legacyHoverTriggersEnabled is bool
        ? defaults.overlays.launcher.copyWith(
            hoverTriggerEnabled: legacyHoverTriggersEnabled,
          )
        : defaults.overlays.launcher;
    final dashboardFallback = legacyHoverTriggersEnabled is bool
        ? defaults.overlays.dashboard.copyWith(
            hoverTriggerEnabled: legacyHoverTriggersEnabled,
          )
        : defaults.overlays.dashboard;
    var legacyCornerRadiusScale = defaults.appearance.cornerRadiusScale;
    if (appearanceJson.containsKey('panelRadius')) {
      legacyCornerRadiusScale =
          _number(
            appearanceJson['panelRadius'],
            ShellRadii.panel,
            0,
            ShellRadii.panel * ShellRoundness.maximum,
          ) /
          ShellRadii.panel;
    } else if (appearanceJson.containsKey('windowRadius')) {
      legacyCornerRadiusScale =
          _number(
            appearanceJson['windowRadius'],
            ShellRadii.window,
            0,
            ShellRadii.window * ShellRoundness.maximum,
          ) /
          ShellRadii.window;
    }
    final outputNames = <String>[];
    for (final value in _list(layoutJson['systemBarOutputs'])) {
      if (value is! String) {
        continue;
      }
      final outputName = value.trim();
      if (outputName.isNotEmpty) {
        outputNames.add(outputName);
      }
    }
    final idleDpmsTimeoutSeconds = _integer(
      powerJson['idleDpmsTimeoutSeconds'],
      defaults.power.idleDpmsTimeoutSeconds,
      ShellPowerSettings.minimumIdleTimeoutSeconds,
      ShellPowerSettings.maximumIdleTimeoutSeconds,
    );
    final idleSuspendTimeoutSeconds =
        _integer(
              powerJson['idleSuspendTimeoutSeconds'],
              defaults.power.idleSuspendTimeoutSeconds,
              ShellPowerSettings.minimumIdleTimeoutSeconds,
              ShellPowerSettings.maximumIdleTimeoutSeconds,
            )
            .clamp(
              idleDpmsTimeoutSeconds,
              ShellPowerSettings.maximumIdleTimeoutSeconds,
            )
            .toInt();
    final idleLockTimeoutSeconds =
        _integer(
              powerJson['idleLockTimeoutSeconds'],
              defaults.power.idleLockTimeoutSeconds,
              ShellPowerSettings.minimumIdleTimeoutSeconds,
              ShellPowerSettings.maximumIdleTimeoutSeconds,
            )
            .clamp(
              ShellPowerSettings.minimumIdleTimeoutSeconds,
              idleSuspendTimeoutSeconds,
            )
            .toInt();
    final legacyTransparencyMode = appearanceJson['backdropBlurEnabled'] is bool
        ? (appearanceJson['backdropBlurEnabled'] as bool
              ? ShellTransparencyMode.blur
              : ShellTransparencyMode.off)
        : defaults.appearance.transparencyMode;
    return ShellSettings(
      localization: ShellLocalizationSettings(
        locale: _enumValue(
          ShellLocalePreference.values,
          localizationJson['locale'],
          defaults.localization.locale,
        ),
        twentyFourHourClock: localizationJson['twentyFourHourClock'] is bool
            ? localizationJson['twentyFourHourClock'] as bool
            : defaults.localization.twentyFourHourClock,
      ),
      appearance: ShellAppearanceSettings(
        colorSchemePreference: _enumValue(
          DesktopColorSchemePreference.values,
          appearanceJson['colorSchemePreference'],
          defaults.appearance.colorSchemePreference,
        ),
        accentSource: _enumValue(
          ShellAccentSource.values,
          appearanceJson['accentSource'],
          defaults.appearance.accentSource,
        ),
        customAccentColor: _color(
          appearanceJson['customAccentColor'],
          defaults.appearance.customAccentColor,
        ),
        fontFamily: _fontFamily(
          appearanceJson['fontFamily'],
          defaults.appearance.fontFamily,
        ),
        cornerRadiusScale: _number(
          appearanceJson['cornerRadiusScale'],
          legacyCornerRadiusScale,
          ShellRoundness.minimum,
          ShellRoundness.maximum,
        ),
        monitorCornerRadiusScale: _number(
          appearanceJson['monitorCornerRadiusScale'],
          defaults.appearance.monitorCornerRadiusScale,
          ShellRoundness.minimum,
          ShellRoundness.maximum,
        ),
        panelOpacity: _number(
          appearanceJson['panelOpacity'],
          defaults.appearance.panelOpacity,
          ShellOpacity.minimumPanel,
          1,
        ),
        cardOpacity: _number(
          appearanceJson['cardOpacity'],
          defaults.appearance.cardOpacity,
          ShellOpacity.minimumCard,
          1,
        ),
        transparencyMode: _enumValue(
          ShellTransparencyMode.values,
          appearanceJson['transparencyMode'],
          legacyTransparencyMode,
        ),
        backdropBlurLevel: _enumValue(
          ShellBackdropBlurLevel.values,
          appearanceJson['backdropBlurLevel'],
          defaults.appearance.backdropBlurLevel,
        ),
        backdropBlurOpacityThreshold: _number(
          appearanceJson['backdropBlurPixelOpacityThreshold'],
          defaults.appearance.backdropBlurOpacityThreshold,
          0,
          1,
        ),
        glass: ShellGlassConfiguration.fromJson(
          appearanceJson['glass'],
          defaults.appearance.glass,
        ),
        applicationThemingEnabled:
            appearanceJson['applicationThemingEnabled'] is bool
            ? appearanceJson['applicationThemingEnabled'] as bool
            : defaults.appearance.applicationThemingEnabled,
        focusedWindowBorderEnabled:
            appearanceJson['focusedWindowBorderEnabled'] is bool
            ? appearanceJson['focusedWindowBorderEnabled'] as bool
            : defaults.appearance.focusedWindowBorderEnabled,
        focusedWindowOpacity: _number(
          appearanceJson['focusedWindowOpacity'],
          defaults.appearance.focusedWindowOpacity,
          0.35,
          1,
        ),
        unfocusedWindowOpacity: _number(
          appearanceJson['unfocusedWindowOpacity'],
          defaults.appearance.unfocusedWindowOpacity,
          0.2,
          1,
        ),
        cursorSize: _number(
          appearanceJson['cursorSize'],
          defaults.appearance.cursorSize,
          shellCursorMinimumSize,
          shellCursorMaximumSize,
        ),
        cursorThemeId: _cursorThemeId(
          appearanceJson['cursorThemeId'],
          defaults.appearance.cursorThemeId,
        ),
        allowClientCursorSurfaces:
            appearanceJson['allowClientCursorSurfaces'] is bool
            ? appearanceJson['allowClientCursorSurfaces'] as bool
            : defaults.appearance.allowClientCursorSurfaces,
        paletteStyle: _enumValue(
          ShellPaletteStyle.values,
          appearanceJson['paletteStyle'],
          defaults.appearance.paletteStyle,
        ),
        paletteContrast: _number(
          appearanceJson['paletteContrast'],
          defaults.appearance.paletteContrast,
          -1.0,
          1.0,
        ),
        paletteFidelity: appearanceJson['paletteFidelity'] is bool
            ? appearanceJson['paletteFidelity'] as bool
            : defaults.appearance.paletteFidelity,
        paletteTuning: ShellPaletteTuning.fromJson(
          appearanceJson['paletteTuning'],
        ),
        iconShape: appearanceJson['iconShape'] is String
            ? appearanceJson['iconShape'] as String
            : defaults.appearance.iconShape,
      ),
      layout: ShellLayoutSettings(
        keyboardResizeStep: layoutJson['keyboardResizeStep'] is String
            ? layoutJson['keyboardResizeStep'] as String
            : defaults.layout.keyboardResizeStep,
        windowLayout: _enumValue(
          DesktopWindowLayout.values,
          layoutJson['windowLayout'],
          defaults.layout.windowLayout,
        ),
        scrollingLayoutWheelSpeed: _number(
          layoutJson['scrollingLayoutWheelSpeed'],
          defaults.layout.scrollingLayoutWheelSpeed,
          scrollingLayoutWheelSpeedMinimum,
          scrollingLayoutWheelSpeedMaximum,
        ),
        scrollingLayoutWheelUpDirection: _enumValue(
          ScrollingLayoutWheelUpDirection.values,
          layoutJson['scrollingLayoutWheelUpDirection'],
          defaults.layout.scrollingLayoutWheelUpDirection,
        ),
        scrollingLayoutPreserveSwapSizes:
            layoutJson['scrollingLayoutPreserveSwapSizes'] is bool
            ? layoutJson['scrollingLayoutPreserveSwapSizes'] as bool
            : defaults.layout.scrollingLayoutPreserveSwapSizes,
        workspacesEnabled: layoutJson['workspacesEnabled'] is bool
            ? layoutJson['workspacesEnabled'] as bool
            : defaults.layout.workspacesEnabled,
        workspaceCount: _integer(
          layoutJson['workspaceCount'],
          defaults.layout.workspaceCount,
          minimumWorkspaceCount,
          maximumWorkspaceCount,
        ),
        workspaceSwitchingOrientation: _enumValue(
          WorkspaceSwitchingOrientation.values,
          layoutJson['workspaceSwitchingOrientation'],
          defaults.layout.workspaceSwitchingOrientation,
        ),
        systemBarSide: layoutJson.isNotEmpty
            ? _nullableEnumValue(
                SystemBarSide.values,
                layoutJson['systemBarSide'],
              )
            : defaults.layout.systemBarSide,
        systemBarOutputNames: List<String>.unmodifiable(outputNames),
        systemBarThickness: _number(
          layoutJson['systemBarThickness'],
          defaults.layout.systemBarThickness,
          24,
          112,
        ),
        maximizePadding: _number(
          layoutJson['maximizePadding'],
          defaults.layout.maximizePadding,
          0,
          64,
        ),
        minimizedWindowPlacement: _enumValue(
          MinimizedWindowPlacement.values,
          layoutJson['minimizedWindowPlacement'],
          defaults.layout.minimizedWindowPlacement,
        ),
        clipboardTrayEdge: _enumValue(
          ClipboardTrayEdge.values,
          layoutJson['clipboardTrayEdge'],
          defaults.layout.clipboardTrayEdge,
        ),
        clipboardTrayExtent: _number(
          layoutJson['clipboardTrayExtent'],
          defaults.layout.clipboardTrayExtent,
          clipboardTrayMinimumExtent,
          clipboardTrayMaximumExtent,
        ),
      ),
      overlays: ShellOverlaySettings(
        launcher: _placement(
          overlaysJson['launcher'],
          launcherFallback,
          minWidth: 420,
          minHeight: launcherOverlayMinimumHeight,
        ),
        dashboard: _placement(
          overlaysJson['dashboard'],
          dashboardFallback,
          minWidth: 320,
          minHeight: 360,
        ),
        notifications: _placement(
          overlaysJson['notifications'],
          defaults.overlays.notifications,
          minWidth: 280,
          minHeight: 200,
        ),
        systemHud: _placement(
          overlaysJson['systemHud'],
          defaults.overlays.systemHud,
          minWidth: 220,
          minHeight: 64,
        ),
      ),
      animations: ShellAnimationSettings(
        windowCloseEffect: _enumValue(
          DesktopWindowCloseEffect.values,
          animationsJson['windowCloseEffect'],
          defaults.animations.windowCloseEffect,
        ),
        durationScale: _number(
          animationsJson['durationScale'],
          defaults.animations.durationScale,
          0.5,
          2,
        ),
        panelTravel: _number(
          animationsJson['panelTravel'],
          defaults.animations.panelTravel,
          0,
          96,
        ),
        animateLockScreen: animationsJson['animateLockScreen'] is bool
            ? animationsJson['animateLockScreen'] as bool
            : defaults.animations.animateLockScreen,
        screenOffAnimation: ScreenOffAnimation.fromWire(
          animationsJson['screenOffAnimation'],
          defaults.animations.screenOffAnimation,
        ),
      ),
      home: ShellHomeSettings(
        windowBlurs: homeJson['windowBlurs'] is bool
            ? homeJson['windowBlurs'] as bool
            : defaults.home.windowBlurs,
        blurStrength: _number(
          homeJson['blurStrength'],
          defaults.home.blurStrength,
          0,
          1,
        ),
        columns: _number(
          homeJson['columns'],
          defaults.home.columns.toDouble(),
          3,
          7,
        ).round(),
        rows: _number(
          homeJson['rows'],
          defaults.home.rows.toDouble(),
          3,
          9,
        ).round(),
        dockIcons: _number(
          homeJson['dockIcons'],
          defaults.home.dockIcons.toDouble(),
          3,
          7,
        ).round(),
        showLabels: homeJson['showLabels'] is bool
            ? homeJson['showLabels'] as bool
            : defaults.home.showLabels,
        showDock: homeJson['showDock'] is bool
            ? homeJson['showDock'] as bool
            : defaults.home.showDock,
        glanceShowsTime: homeJson['glanceShowsTime'] is bool
            ? homeJson['glanceShowsTime'] as bool
            : defaults.home.glanceShowsTime,
        glanceBattery: homeJson['glanceBattery'] is bool
            ? homeJson['glanceBattery'] as bool
            : defaults.home.glanceBattery,
        glanceTorch: homeJson['glanceTorch'] is bool
            ? homeJson['glanceTorch'] as bool
            : defaults.home.glanceTorch,
        glanceNowPlaying: homeJson['glanceNowPlaying'] is bool
            ? homeJson['glanceNowPlaying'] as bool
            : defaults.home.glanceNowPlaying,
        glanceWeather: homeJson['glanceWeather'] is bool
            ? homeJson['glanceWeather'] as bool
            : defaults.home.glanceWeather,
        locked: homeJson['locked'] is bool
            ? homeJson['locked'] as bool
            : defaults.home.locked,
        optionWallpapers: homeJson['optionWallpapers'] is bool
            ? homeJson['optionWallpapers'] as bool
            : defaults.home.optionWallpapers,
        optionLock: homeJson['optionLock'] is bool
            ? homeJson['optionLock'] as bool
            : defaults.home.optionLock,
        optionSystemSettings: homeJson['optionSystemSettings'] is bool
            ? homeJson['optionSystemSettings'] as bool
            : defaults.home.optionSystemSettings,
        optionStyle: homeJson['optionStyle'] is bool
            ? homeJson['optionStyle'] as bool
            : defaults.home.optionStyle,
        optionWidgets: homeJson['optionWidgets'] is bool
            ? homeJson['optionWidgets'] as bool
            : defaults.home.optionWidgets,
        optionApps: homeJson['optionApps'] is bool
            ? homeJson['optionApps'] as bool
            : defaults.home.optionApps,
        optionOrder: homeJson['optionOrder'] is List
            ? List<String>.unmodifiable(
                (homeJson['optionOrder'] as List).whereType<String>(),
              )
            : defaults.home.optionOrder,
        wrapIcons: homeJson['wrapIcons'] is bool
            ? homeJson['wrapIcons'] as bool
            : defaults.home.wrapIcons,
        iconShape: homeJson['iconShape'] is String
            ? homeJson['iconShape'] as String
            : defaults.home.iconShape,
        iconPack: homeJson['iconPack'] is String
            ? homeJson['iconPack'] as String
            : defaults.home.iconPack,
        iconSizeFactor: _number(
          homeJson['iconSizeFactor'],
          defaults.home.iconSizeFactor,
          0.5,
          1.5,
        ),
        labelSizeFactor: _number(
          homeJson['labelSizeFactor'],
          defaults.home.labelSizeFactor,
          0.5,
          1.5,
        ),
        drawer: ShellDrawerSettings.fromJson(homeJson['drawer']),
        folder: ShellFolderSettings.fromJson(homeJson['folder']),
        layout: ShellHomeLayoutSettings.fromJson(homeJson['layout']),
      ),
      lockScreen: ShellLockScreenSettings(
        useSystemWallpaper: lockJson['useSystemWallpaper'] is bool
            ? lockJson['useSystemWallpaper'] as bool
            : defaults.lockScreen.useSystemWallpaper,
        dimAmount: _number(
          lockJson['dimAmount'],
          defaults.lockScreen.dimAmount,
          0,
          0.85,
        ),
        blurRadius: _number(
          lockJson['blurRadius'],
          defaults.lockScreen.blurRadius,
          0,
          32,
        ),
        clockScale: _number(
          lockJson['clockScale'],
          defaults.lockScreen.clockScale,
          0.65,
          1.4,
        ),
        showSystemStatus: lockJson['showSystemStatus'] is bool
            ? lockJson['showSystemStatus'] as bool
            : defaults.lockScreen.showSystemStatus,
        fingerprintUnlock: lockJson['fingerprintUnlock'] is bool
            ? lockJson['fingerprintUnlock'] as bool
            : defaults.lockScreen.fingerprintUnlock,
        fingerprintRipple: lockJson['fingerprintRipple'] is bool
            ? lockJson['fingerprintRipple'] as bool
            : defaults.lockScreen.fingerprintRipple,
        fingerprintSuccessVibrate: lockJson['fingerprintSuccessVibrate'] is bool
            ? lockJson['fingerprintSuccessVibrate'] as bool
            : defaults.lockScreen.fingerprintSuccessVibrate,
        fingerprintErrorVibrate: lockJson['fingerprintErrorVibrate'] is bool
            ? lockJson['fingerprintErrorVibrate'] as bool
            : defaults.lockScreen.fingerprintErrorVibrate,
        screenOffFingerprintUnlock:
            lockJson['screenOffFingerprintUnlock'] is bool
            ? lockJson['screenOffFingerprintUnlock'] as bool
            : defaults.lockScreen.screenOffFingerprintUnlock,
        udfpsIcon:
            lockJson['udfpsIcon'] is String &&
                (lockJson['udfpsIcon'] as String).isNotEmpty
            ? lockJson['udfpsIcon'] as String
            : defaults.lockScreen.udfpsIcon,
        udfpsAnimation:
            lockJson['udfpsAnimation'] is String &&
                (lockJson['udfpsAnimation'] as String).isNotEmpty
            ? lockJson['udfpsAnimation'] as String
            : defaults.lockScreen.udfpsAnimation,
        autoPinConfirm: lockJson['autoPinConfirm'] is bool
            ? lockJson['autoPinConfirm'] as bool
            : defaults.lockScreen.autoPinConfirm,
        enhancedPinPrivacy: lockJson['enhancedPinPrivacy'] is bool
            ? lockJson['enhancedPinPrivacy'] as bool
            : defaults.lockScreen.enhancedPinPrivacy,
        scramblePinLayout: lockJson['scramblePinLayout'] is bool
            ? lockJson['scramblePinLayout'] as bool
            : defaults.lockScreen.scramblePinLayout,
        callsApp:
            lockJson['callsApp'] is String &&
                (lockJson['callsApp'] as String).isNotEmpty
            ? lockJson['callsApp'] as String
            : defaults.lockScreen.callsApp,
        chargingStats: lockJson['chargingStats'] is bool
            ? lockJson['chargingStats'] as bool
            : defaults.lockScreen.chargingStats,
        powerMenuOnLockScreen: lockJson['powerMenuOnLockScreen'] is bool
            ? lockJson['powerMenuOnLockScreen'] as bool
            : defaults.lockScreen.powerMenuOnLockScreen,
        alwaysOnDisplay: lockJson['alwaysOnDisplay'] is bool
            ? lockJson['alwaysOnDisplay'] as bool
            : defaults.lockScreen.alwaysOnDisplay,
        alwaysOnSchedule: DaySchedule.fromJson(lockJson, 'alwaysOn'),
        musicTicker: lockJson['musicTicker'] is bool
            ? lockJson['musicTicker'] as bool
            : defaults.lockScreen.musicTicker,
        text: lockJson['text'] is String
            ? lockJson['text'] as String
            : defaults.lockScreen.text,
        dynamicClock: lockJson['dynamicClock'] is bool
            ? lockJson['dynamicClock'] as bool
            : defaults.lockScreen.dynamicClock,
        ambientWallpaper: lockJson['ambientWallpaper'] is bool
            ? lockJson['ambientWallpaper'] as bool
            : defaults.lockScreen.ambientWallpaper,
        depthWallpaper: lockJson['depthWallpaper'] is bool
            ? lockJson['depthWallpaper'] as bool
            : defaults.lockScreen.depthWallpaper,
        mediaArt: lockJson['mediaArt'] is bool
            ? lockJson['mediaArt'] as bool
            : defaults.lockScreen.mediaArt,
        mediaArtAod: lockJson['mediaArtAod'] is bool
            ? lockJson['mediaArtAod'] as bool
            : defaults.lockScreen.mediaArtAod,
        mediaArtAodDim: _integer(
          lockJson['mediaArtAodDim'],
          defaults.lockScreen.mediaArtAodDim,
          0,
          100,
        ),
        mediaArtFilter: _integer(
          lockJson['mediaArtFilter'],
          defaults.lockScreen.mediaArtFilter,
          0,
          6,
        ),
        mediaArtFade: _integer(
          lockJson['mediaArtFade'],
          defaults.lockScreen.mediaArtFade,
          0,
          100,
        ),
        mediaArtBlur: _integer(
          lockJson['mediaArtBlur'],
          defaults.lockScreen.mediaArtBlur,
          0,
          200,
        ),
        nowPlaying: lockJson['nowPlaying'] is bool
            ? lockJson['nowPlaying'] as bool
            : defaults.lockScreen.nowPlaying,
        nowPlayingAod: lockJson['nowPlayingAod'] is bool
            ? lockJson['nowPlayingAod'] as bool
            : defaults.lockScreen.nowPlayingAod,
        smartspace: lockJson['smartspace'] is bool
            ? lockJson['smartspace'] as bool
            : defaults.lockScreen.smartspace,
        weather: lockJson['weather'] is bool
            ? lockJson['weather'] as bool
            : defaults.lockScreen.weather,
        weatherLocation: lockJson['weatherLocation'] is bool
            ? lockJson['weatherLocation'] as bool
            : defaults.lockScreen.weatherLocation,
        weatherText: lockJson['weatherText'] is bool
            ? lockJson['weatherText'] as bool
            : defaults.lockScreen.weatherText,
        weatherWind: lockJson['weatherWind'] is bool
            ? lockJson['weatherWind'] as bool
            : defaults.lockScreen.weatherWind,
        weatherHumidity: lockJson['weatherHumidity'] is bool
            ? lockJson['weatherHumidity'] as bool
            : defaults.lockScreen.weatherHumidity,
        pulse: lockJson['pulse'] is bool
            ? lockJson['pulse'] as bool
            : defaults.lockScreen.pulse,
        pulseHaptics: lockJson['pulseHaptics'] is int
            ? lockJson['pulseHaptics'] as int
            : defaults.lockScreen.pulseHaptics,
        pulseStyle: lockJson['pulseStyle'] is String
            ? lockJson['pulseStyle'] as String
            : defaults.lockScreen.pulseStyle,
        pulseCapture: lockJson['pulseCapture'] is int
            ? lockJson['pulseCapture'] as int
            : defaults.lockScreen.pulseCapture,
        pulseRounded: lockJson['pulseRounded'] is bool
            ? lockJson['pulseRounded'] as bool
            : defaults.lockScreen.pulseRounded,
        pulseColor: lockJson['pulseColor'] is String
            ? lockJson['pulseColor'] as String
            : defaults.lockScreen.pulseColor,
        pulseCustomColor: lockJson['pulseCustomColor'] is int
            ? lockJson['pulseCustomColor'] as int
            : defaults.lockScreen.pulseCustomColor,
        pulseBars: lockJson['pulseBars'] is num
            ? (lockJson['pulseBars'] as num).round().clamp(8, 64)
            : defaults.lockScreen.pulseBars,
        pulseHeight: lockJson['pulseHeight'] is num
            ? (lockJson['pulseHeight'] as num).round().clamp(25, 200)
            : defaults.lockScreen.pulseHeight,
        leftShortcut: lockJson['leftShortcut'] is String
            ? lockJson['leftShortcut'] as String
            : defaults.lockScreen.leftShortcut,
        rightShortcut: lockJson['rightShortcut'] is String
            ? lockJson['rightShortcut'] as String
            : defaults.lockScreen.rightShortcut,
        chargingAnimation: lockJson['chargingAnimation'] is bool
            ? lockJson['chargingAnimation'] as bool
            : defaults.lockScreen.chargingAnimation,
        chargingAnimationStyle: _integer(
          lockJson['chargingAnimationStyle'],
          defaults.lockScreen.chargingAnimationStyle,
          0,
          7,
        ),
        chargingRippleOpacity: _integer(
          lockJson['chargingRippleOpacity'],
          defaults.lockScreen.chargingRippleOpacity,
          0,
          100,
        ),
        chargingGlowIntensity: _integer(
          lockJson['chargingGlowIntensity'],
          defaults.lockScreen.chargingGlowIntensity,
          0,
          100,
        ),
        chargingArcCount: _integer(
          lockJson['chargingArcCount'],
          defaults.lockScreen.chargingArcCount,
          1,
          6,
        ),
        chargingColorMode: _integer(
          lockJson['chargingColorMode'],
          defaults.lockScreen.chargingColorMode,
          0,
          2,
        ),
        chargingShowOnLockscreen: lockJson['chargingShowOnLockscreen'] is bool
            ? lockJson['chargingShowOnLockscreen'] as bool
            : defaults.lockScreen.chargingShowOnLockscreen,
        chargingShowOnAod: lockJson['chargingShowOnAod'] is bool
            ? lockJson['chargingShowOnAod'] as bool
            : defaults.lockScreen.chargingShowOnAod,
        edgeLight: lockJson['edgeLight'] is bool
            ? lockJson['edgeLight'] as bool
            : defaults.lockScreen.edgeLight,
        edgeLightPulseCount: _integer(
          lockJson['edgeLightPulseCount'],
          defaults.lockScreen.edgeLightPulseCount,
          1,
          5,
        ),
        edgeLightStrokeWidth: _integer(
          lockJson['edgeLightStrokeWidth'],
          defaults.lockScreen.edgeLightStrokeWidth,
          2,
          32,
        ),
        edgeLightSpread: _integer(
          lockJson['edgeLightSpread'],
          defaults.lockScreen.edgeLightSpread,
          0,
          60,
        ),
        edgeLightIntensity: _integer(
          lockJson['edgeLightIntensity'],
          defaults.lockScreen.edgeLightIntensity,
          0,
          100,
        ),
        edgeLightColorMode: lockJson['edgeLightColorMode'] is String
            ? lockJson['edgeLightColorMode'] as String
            : defaults.lockScreen.edgeLightColorMode,
        edgeLightStyle: lockJson['edgeLightStyle'] is String
            ? lockJson['edgeLightStyle'] as String
            : defaults.lockScreen.edgeLightStyle,
        edgeLightAnimation: lockJson['edgeLightAnimation'] is String
            ? lockJson['edgeLightAnimation'] as String
            : defaults.lockScreen.edgeLightAnimation,
        edgeLightCustomColor: lockJson['edgeLightCustomColor'] is String
            ? lockJson['edgeLightCustomColor'] as String
            : defaults.lockScreen.edgeLightCustomColor,
      ),
      power: ShellPowerSettings(
        powerButtonAction: _enumValue(
          PowerButtonAction.values,
          powerJson['powerButtonAction'],
          defaults.power.powerButtonAction,
        ),
        idleLockEnabled: powerJson['idleLockEnabled'] is bool
            ? powerJson['idleLockEnabled'] as bool
            : defaults.power.idleLockEnabled,
        idleLockTimeoutSeconds: idleLockTimeoutSeconds,
        idleDpmsEnabled: powerJson['idleDpmsEnabled'] is bool
            ? powerJson['idleDpmsEnabled'] as bool
            : defaults.power.idleDpmsEnabled,
        idleDpmsTimeoutSeconds: idleDpmsTimeoutSeconds,
        idleSuspendEnabled: powerJson['idleSuspendEnabled'] is bool
            ? powerJson['idleSuspendEnabled'] as bool
            : defaults.power.idleSuspendEnabled,
        idleSuspendTimeoutSeconds: idleSuspendTimeoutSeconds,
        suspendMode: _enumValue(
          SuspendMode.values,
          powerJson['suspendMode'],
          defaults.power.suspendMode,
        ),
        screenOffLockDelaySeconds: _integer(
          powerJson['screenOffLockDelaySeconds'],
          defaults.power.screenOffLockDelaySeconds,
          0,
          ShellPowerSettings.maximumScreenOffLockDelaySeconds,
        ),
        advancedRestart: powerJson['advancedRestart'] is bool
            ? powerJson['advancedRestart'] as bool
            : defaults.power.advancedRestart,
        advancedRestartSecured: powerJson['advancedRestartSecured'] is bool
            ? powerJson['advancedRestartSecured'] as bool
            : defaults.power.advancedRestartSecured,
      ),
      statusBar: ShellStatusBarSettings.fromJson(json['statusBar']),
      quickSettings: ShellQuickSettingsSettings.fromJson(json['quickSettings']),
      gestures: ShellGesturesSettings.fromJson(json['gestures']),
      accessibility: ShellAccessibilitySettings.fromJson(json['accessibility']),
      weather: ShellWeatherSettings.fromJson(json['weather']),
      powerMenu: PowerMenuSettings.fromJson(json['powerMenu']),
      notifications: ShellNotificationSettings.fromJson(json['notifications']),
      sound: ShellSoundSettings.fromJson(json['sound']),
      display: ShellDisplaySettings.fromJson(json['display']),
      osk: ShellOskSettings.fromJson(json['osk']),
      inputDeck: InputDeckSettings.fromJson(json['inputDeck']),
      applicationEnvironment: ShellApplicationEnvironmentSettings.fromJson(
        json['applicationEnvironment'],
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShellSettings &&
        other.inputDeck == inputDeck &&
        other.localization == localization &&
        other.appearance == appearance &&
        other.layout == layout &&
        other.overlays == overlays &&
        other.animations == animations &&
        other.home == home &&
        other.lockScreen == lockScreen &&
        other.statusBar == statusBar &&
        other.quickSettings == quickSettings &&
        other.power == power &&
        other.gestures == gestures &&
        other.accessibility == accessibility &&
        other.weather == weather &&
        other.powerMenu == powerMenu &&
        other.notifications == notifications &&
        other.sound == sound &&
        other.display == display &&
        other.osk == osk &&
        other.applicationEnvironment == applicationEnvironment;
  }

  @override
  int get hashCode => Object.hash(
    inputDeck,
    localization,
    appearance,
    layout,
    overlays,
    animations,
    home,
    lockScreen,
    statusBar,
    quickSettings,
    power,
    gestures,
    accessibility,
    weather,
    powerMenu,
    notifications,
    sound,
    display,
    osk,
    applicationEnvironment,
  );
}

String _fontFamily(Object? value, String fallback) {
  if (value is! String) {
    return fallback;
  }
  final family = value.trim();
  if (family.length > maximumShellFontFamilyLength ||
      family.runes.any((rune) => rune < 0x20 || rune == 0x7f)) {
    return fallback;
  }
  return family;
}

Map<String, Object> _placementToJson(ShellPopupPlacement placement) {
  return <String, Object>{
    'anchor': placement.anchor.name,
    'width': placement.width,
    'height': placement.height,
    'margin': placement.margin,
    'hoverTriggerEnabled': placement.hoverTriggerEnabled,
  };
}

ShellPopupPlacement _placement(
  Object? value,
  ShellPopupPlacement fallback, {
  required double minWidth,
  required double minHeight,
}) {
  final json = _map(value);
  return ShellPopupPlacement(
    anchor: _enumValue(
      ShellPopupAnchor.values,
      json['anchor'],
      fallback.anchor,
    ),
    width: _number(json['width'], fallback.width, minWidth, 1400),
    height: _number(json['height'], fallback.height, minHeight, 1200),
    margin: _number(json['margin'], fallback.margin, 0, 96),
    hoverTriggerEnabled: json['hoverTriggerEnabled'] is bool
        ? json['hoverTriggerEnabled'] as bool
        : fallback.hoverTriggerEnabled,
  );
}

Map<String, dynamic> _map(Object? value) {
  return value is Map<String, dynamic> ? value : const <String, dynamic>{};
}

List<Object?> _list(Object? value) {
  return value is List ? value.cast<Object?>() : const <Object?>[];
}

T _enumValue<T extends Enum>(List<T> values, Object? value, T fallback) {
  return _nullableEnumValue(values, value) ?? fallback;
}

T? _nullableEnumValue<T extends Enum>(List<T> values, Object? value) {
  if (value is! String) {
    return null;
  }
  for (final candidate in values) {
    if (candidate.name == value) {
      return candidate;
    }
  }
  return null;
}

Color _color(Object? value, Color fallback) {
  if (value is! num) {
    return fallback;
  }
  final argb = value.toInt();
  if (argb < 0 || argb > 0xffffffff) {
    return fallback;
  }
  return Color(argb).withAlpha(0xff);
}

double _number(Object? value, double fallback, double minimum, double maximum) {
  if (value is! num) {
    return fallback;
  }
  final result = value.toDouble();
  if (!result.isFinite) {
    return fallback;
  }
  return result.clamp(minimum, maximum).toDouble();
}

int _integer(Object? value, int fallback, int minimum, int maximum) {
  if (value is! num || !value.isFinite) {
    return fallback;
  }
  return value.round().clamp(minimum, maximum).toInt();
}

String _cursorThemeId(Object? value, String fallback) {
  if (value is! String) {
    return fallback;
  }
  final id = value.trim();
  if (id.isEmpty || id.length > 128 || id.contains('\u0000')) {
    return fallback;
  }
  return id;
}
