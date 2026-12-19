import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show ColorScheme;
import 'package:flutter/widgets.dart';
import 'package:material_color_utilities/hct/hct.dart';
import 'package:material_color_utilities/quantize/quantizer_celebi.dart';
import 'package:material_color_utilities/score/score.dart';

import 'package:larks_flutter_sdk/settings.dart' show ShellPaletteStyle;
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../../core/color/monet/monet.dart' hide Platform;

/// The phone's palette configuration (`appearance.paletteStyle`, contrast,
/// fidelity), above the phone's widgets. The desktop does not read it.
class PhonePalette extends InheritedWidget {
  const PhonePalette({
    super.key,
    required this.style,
    this.contrast = 0.0,
    this.fidelity = false,
    required super.child,
  });

  final ShellPaletteStyle style;
  final double contrast;
  final bool fidelity;

  /// Tonal spot, Android's default, when nothing above sets one.
  static ShellPaletteStyle styleOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PhonePalette>()?.style ??
      ShellPaletteStyle.tonalSpot;

  static (ShellPaletteStyle, double, bool) configOf(BuildContext context) {
    final p = context.dependOnInheritedWidgetOfExactType<PhonePalette>();
    return (
      p?.style ?? ShellPaletteStyle.tonalSpot,
      p?.contrast ?? 0.0,
      p?.fidelity ?? false,
    );
  }

  @override
  bool updateShouldNotify(PhonePalette oldWidget) =>
      oldWidget.style != style ||
      oldWidget.contrast != contrast ||
      oldWidget.fidelity != fidelity;
}

/// The Monet scheme Android 17's SystemUI builds (monet ColorScheme with
/// ColorSpec.SpecVersion.SPEC_2026 on the phone platform), for the system
/// palettes (Accent1-3, Neutral1-2) Launcher3 and Lawnchair read by tone,
/// and for the Material roles below. Spritz is the neutral style,
/// Monochromatic the monochrome one.
DynamicScheme phoneDynamicScheme(
  Color seed,
  ShellPaletteStyle style, {
  required bool dark,
  double contrast = 0.0,
  bool fidelity = false,
}) {
  final source = Hct.fromInt(seed.withValues(alpha: 1).toARGB32());
  const spec = SpecVersion.SPEC_2026;
  if (fidelity) {
    return SchemeFidelity(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    );
  }
  return switch (style) {
    ShellPaletteStyle.tonalSpot => SchemeTonalSpot(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    ),
    ShellPaletteStyle.vibrant => SchemeVibrant(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    ),
    ShellPaletteStyle.expressive => SchemeExpressive(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    ),
    ShellPaletteStyle.spritz => SchemeNeutral(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    ),
    ShellPaletteStyle.rainbow => SchemeRainbow(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    ),
    ShellPaletteStyle.fruitSalad => SchemeFruitSalad(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    ),
    ShellPaletteStyle.content => SchemeContent(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    ),
    ShellPaletteStyle.monochromatic => SchemeMonochrome(
      sourceColorHct: source,
      isDark: dark,
      contrastLevel: contrast,
      specVersion: spec,
    ),
  };
}

/// Atomically publishes the extracted home and lock wallpaper seed lists (and
/// their SPEC_2026 3-tone circle previews) to
/// `$XDG_STATE_HOME/larks/wallpaper-seeds-v1.json` next to `accent-color-v1`
/// so Phone Settings' Colors picker shows Android 17's exact wallpaper palettes.
Future<void> publishWallpaperSeedsState(
  List<Color> home,
  List<Color> lock,
) async {
  const styles = [
    ShellPaletteStyle.tonalSpot,
    ShellPaletteStyle.monochromatic,
    ShellPaletteStyle.spritz,
    ShellPaletteStyle.vibrant,
    ShellPaletteStyle.expressive,
  ];
  Map<String, Object> encodeSeed(Color seed) {
    final darkMap = <String, List<int>>{};
    final lightMap = <String, List<int>>{};
    for (final style in styles) {
      final d = phoneColorScheme(phoneDynamicScheme(seed, style, dark: true));
      final l = phoneColorScheme(phoneDynamicScheme(seed, style, dark: false));
      darkMap[style.name] = [
        d.primary.toARGB32(),
        d.secondary.toARGB32(),
        d.tertiary.toARGB32(),
      ];
      lightMap[style.name] = [
        l.primary.toARGB32(),
        l.secondary.toARGB32(),
        l.tertiary.toARGB32(),
      ];
    }
    return {
      'seed': seed.withValues(alpha: 1).toARGB32(),
      'dark': darkMap,
      'light': lightMap,
    };
  }

  final xdg = Platform.environment['XDG_STATE_HOME'];
  final homeDir = Platform.environment['HOME'];
  final stateDir = (xdg != null && xdg.isNotEmpty)
      ? '$xdg/larks'
      : (homeDir != null && homeDir.isNotEmpty)
      ? '$homeDir/.local/state/larks'
      : null;
  if (stateDir == null) return;
  try {
    await Directory(stateDir).create(recursive: true);
    final payload = jsonEncode({
      'home': [for (final c in home) encodeSeed(c)],
      'lock': [for (final c in lock) encodeSeed(c)],
    });
    final target = File('$stateDir/wallpaper-seeds-v1.json');
    final tmp = File('$stateDir/.wallpaper-seeds-v1.json.tmp');
    await tmp.writeAsString(payload, flush: true);
    await tmp.rename(target.path);
  } on Object {
    // Non-fatal: Settings falls back to its default seed if state dir is absent.
  }
}

/// Atomically publishes the full Android 17 SPEC_2026 Monet palette
/// (`system_accent1..3_*`, `system_neutral1..2_*`, and semantic
/// `system_*_{dark,light,fixed}` roles) to
/// `$XDG_STATE_HOME/larks/monet-palette-v1.json` so LarksDroid's Android apps
/// match Larks's exact Material You theme.
Future<void> publishMonetPaletteState(
  Color seed,
  ShellPaletteStyle style, {
  double contrast = 0.0,
  bool fidelity = false,
}) async {
  final xdg = Platform.environment['XDG_STATE_HOME'];
  final homeDir = Platform.environment['HOME'];
  final stateDir = (xdg != null && xdg.isNotEmpty)
      ? '$xdg/larks'
      : (homeDir != null && homeDir.isNotEmpty)
      ? '$homeDir/.local/state/larks'
      : null;
  if (stateDir == null) return;

  final darkDyn = phoneDynamicScheme(
    seed,
    style,
    dark: true,
    contrast: contrast,
    fidelity: fidelity,
  );
  final lightDyn = phoneDynamicScheme(
    seed,
    style,
    dark: false,
    contrast: contrast,
    fidelity: fidelity,
  );
  final dark = phoneColorScheme(darkDyn);
  final light = phoneColorScheme(lightDyn);

  final map = <String, int>{};
  const tones = <(int, int)>[
    (0, 100),
    (10, 99),
    (50, 95),
    (100, 90),
    (200, 80),
    (300, 70),
    (400, 60),
    (500, 50),
    (600, 40),
    (700, 30),
    (800, 20),
    (900, 10),
    (1000, 0),
  ];
  void addPalette(String prefix, TonalPalette p) {
    for (final (suffix, tone) in tones) {
      map['${prefix}_$suffix'] = p.tone(tone);
    }
  }

  addPalette('system_accent1', darkDyn.primaryPalette);
  addPalette('system_accent2', darkDyn.secondaryPalette);
  addPalette('system_accent3', darkDyn.tertiaryPalette);
  addPalette('system_neutral1', darkDyn.neutralPalette);
  addPalette('system_neutral2', darkDyn.neutralVariantPalette);

  void addScheme(String suffix, ColorScheme s) {
    map['system_primary_$suffix'] = s.primary.toARGB32();
    map['system_on_primary_$suffix'] = s.onPrimary.toARGB32();
    map['system_primary_container_$suffix'] = s.primaryContainer.toARGB32();
    map['system_on_primary_container_$suffix'] =
        s.onPrimaryContainer.toARGB32();
    map['system_secondary_$suffix'] = s.secondary.toARGB32();
    map['system_on_secondary_$suffix'] = s.onSecondary.toARGB32();
    map['system_secondary_container_$suffix'] = s.secondaryContainer.toARGB32();
    map['system_on_secondary_container_$suffix'] =
        s.onSecondaryContainer.toARGB32();
    map['system_tertiary_$suffix'] = s.tertiary.toARGB32();
    map['system_on_tertiary_$suffix'] = s.onTertiary.toARGB32();
    map['system_tertiary_container_$suffix'] = s.tertiaryContainer.toARGB32();
    map['system_on_tertiary_container_$suffix'] =
        s.onTertiaryContainer.toARGB32();
    map['system_surface_$suffix'] = s.surface.toARGB32();
    map['system_on_surface_$suffix'] = s.onSurface.toARGB32();
    map['system_surface_dim_$suffix'] = s.surfaceDim.toARGB32();
    map['system_surface_bright_$suffix'] = s.surfaceBright.toARGB32();
    map['system_surface_container_lowest_$suffix'] =
        s.surfaceContainerLowest.toARGB32();
    map['system_surface_container_low_$suffix'] =
        s.surfaceContainerLow.toARGB32();
    map['system_surface_container_$suffix'] = s.surfaceContainer.toARGB32();
    map['system_surface_container_high_$suffix'] =
        s.surfaceContainerHigh.toARGB32();
    map['system_surface_container_highest_$suffix'] =
        s.surfaceContainerHighest.toARGB32();
    map['system_on_surface_variant_$suffix'] = s.onSurfaceVariant.toARGB32();
    map['system_outline_$suffix'] = s.outline.toARGB32();
    map['system_outline_variant_$suffix'] = s.outlineVariant.toARGB32();
  }

  addScheme('dark', dark);
  addScheme('light', light);

  map['system_primary_fixed'] = dark.primaryFixed.toARGB32();
  map['system_primary_fixed_dim'] = dark.primaryFixedDim.toARGB32();
  map['system_on_primary_fixed'] = dark.onPrimaryFixed.toARGB32();
  map['system_on_primary_fixed_variant'] =
      dark.onPrimaryFixedVariant.toARGB32();
  map['system_secondary_fixed'] = dark.secondaryFixed.toARGB32();
  map['system_secondary_fixed_dim'] = dark.secondaryFixedDim.toARGB32();
  map['system_on_secondary_fixed'] = dark.onSecondaryFixed.toARGB32();
  map['system_on_secondary_fixed_variant'] =
      dark.onSecondaryFixedVariant.toARGB32();
  map['system_tertiary_fixed'] = dark.tertiaryFixed.toARGB32();
  map['system_tertiary_fixed_dim'] = dark.tertiaryFixedDim.toARGB32();
  map['system_on_tertiary_fixed'] = dark.onTertiaryFixed.toARGB32();
  map['system_on_tertiary_fixed_variant'] =
      dark.onTertiaryFixedVariant.toARGB32();

  try {
    await Directory(stateDir).create(recursive: true);
    final target = File('$stateDir/monet-palette-v1.json');
    final tmp = File('$stateDir/.monet-palette-v1.json.tmp');
    await tmp.writeAsString(jsonEncode(map), flush: true);
    await tmp.rename(target.path);
  } on Object {
    // Non-fatal.
  }
}

final MaterialDynamicColors _roles = MaterialDynamicColors();

/// Flutter's Material roles from a [phoneDynamicScheme].
ColorScheme phoneColorScheme(DynamicScheme s) {
  Color c(DynamicColor? role) => Color(role!.getArgb(s));
  final scheme = ColorScheme(
    brightness: s.isDark ? Brightness.dark : Brightness.light,
    primary: c(_roles.primary()),
    onPrimary: c(_roles.onPrimary()),
    primaryContainer: c(_roles.primaryContainer()),
    onPrimaryContainer: c(_roles.onPrimaryContainer()),
    primaryFixed: c(_roles.primaryFixed()),
    primaryFixedDim: c(_roles.primaryFixedDim()),
    onPrimaryFixed: c(_roles.onPrimaryFixed()),
    onPrimaryFixedVariant: c(_roles.onPrimaryFixedVariant()),
    secondary: c(_roles.secondary()),
    onSecondary: c(_roles.onSecondary()),
    secondaryContainer: c(_roles.secondaryContainer()),
    onSecondaryContainer: c(_roles.onSecondaryContainer()),
    secondaryFixed: c(_roles.secondaryFixed()),
    secondaryFixedDim: c(_roles.secondaryFixedDim()),
    onSecondaryFixed: c(_roles.onSecondaryFixed()),
    onSecondaryFixedVariant: c(_roles.onSecondaryFixedVariant()),
    tertiary: c(_roles.tertiary()),
    onTertiary: c(_roles.onTertiary()),
    tertiaryContainer: c(_roles.tertiaryContainer()),
    onTertiaryContainer: c(_roles.onTertiaryContainer()),
    tertiaryFixed: c(_roles.tertiaryFixed()),
    tertiaryFixedDim: c(_roles.tertiaryFixedDim()),
    onTertiaryFixed: c(_roles.onTertiaryFixed()),
    onTertiaryFixedVariant: c(_roles.onTertiaryFixedVariant()),
    error: c(_roles.error()),
    onError: c(_roles.onError()),
    errorContainer: c(_roles.errorContainer()),
    onErrorContainer: c(_roles.onErrorContainer()),
    surface: c(_roles.surface()),
    onSurface: c(_roles.onSurface()),
    surfaceDim: c(_roles.surfaceDim()),
    surfaceBright: c(_roles.surfaceBright()),
    surfaceContainerLowest: c(_roles.surfaceContainerLowest()),
    surfaceContainerLow: c(_roles.surfaceContainerLow()),
    surfaceContainer: c(_roles.surfaceContainer()),
    surfaceContainerHigh: c(_roles.surfaceContainerHigh()),
    surfaceContainerHighest: c(_roles.surfaceContainerHighest()),
    onSurfaceVariant: c(_roles.onSurfaceVariant()),
    outline: c(_roles.outline()),
    outlineVariant: c(_roles.outlineVariant()),
    shadow: c(_roles.shadow()),
    scrim: c(_roles.scrim()),
    inverseSurface: c(_roles.inverseSurface()),
    onInverseSurface: c(_roles.inverseOnSurface()),
    inversePrimary: c(_roles.inversePrimary()),
    surfaceTint: c(_roles.surfaceTint()),
  );
  _dynamicOf[scheme] = s;
  return scheme;
}

/// Material 3 roles as Android's system UI derives its own: from the shell
/// accent seed (the home or lock wallpaper's colour, or the user's, per
/// Settings' accent source) in the phone's palette style, light or dark.
ColorScheme phoneSchemeOf(BuildContext context) {
  final theme = ShellTheme.of(context);
  final brightness = context.shellColors.brightness;
  final (style, contrast, fidelity) = PhonePalette.configOf(context);
  final key = (theme.accentSeed, brightness, style, contrast, fidelity);
  final cached = _schemeCache;
  if (cached != null && cached.$1 == key) return cached.$2;
  final scheme = phoneColorScheme(
    phoneDynamicScheme(
      theme.accentSeed,
      style,
      dark: brightness == Brightness.dark,
      contrast: contrast,
      fidelity: fidelity,
    ),
  );
  _schemeCache = (key, scheme);
  return scheme;
}

((Color, Brightness, ShellPaletteStyle, double, bool), ColorScheme)?
_schemeCache;

/// Android 17's custom "surface effect" colours, from the same palettes as
/// [ColorScheme] (looked up on EvolutionX: `cmd overlay lookup android
/// android:color/system_surface_effect_N_dark`). They are see-through: the
/// shade's blur shows behind them.
/// The Monet palettes behind each [ColorScheme] that [phoneColorScheme]
/// made, for colours Android defines by palette tone rather than by role.
final Expando<DynamicScheme> _dynamicOf = Expando<DynamicScheme>();

extension PhoneSurfaceEffects on ColorScheme {
  /// A scheme from elsewhere gets palettes from its own primary colour.
  DynamicScheme get _dynamic => _dynamicOf[this] ??= phoneDynamicScheme(
    primary,
    ShellPaletteStyle.tonalSpot,
    dark: brightness == Brightness.dark,
  );
  bool get _dark => _dynamic.isDark;

  /// A palette's tone as a colour (Android's system_accentN_M and
  /// system_neutralN_M are these tones).
  Color _tone(TonalPalette palette, int tone, [double alpha = 1]) =>
      Color(palette.tone(tone)).withValues(alpha: alpha);

  /// Android's system_accent[palette]_[shade] (1 primary, 2 secondary,
  /// 3 tertiary): shade 0, 10 and 50 are tones 100, 99 and 95, then each
  /// 100 of shade is 10 tones down (300 is tone 70).
  Color systemAccent(int palette, int shade) {
    final tone = switch (shade) {
      0 => 100,
      10 => 99,
      50 => 95,
      _ => 100 - shade ~/ 10,
    };
    final source = switch (palette) {
      1 => _dynamic.primaryPalette,
      2 => _dynamic.secondaryPalette,
      _ => _dynamic.tertiaryPalette,
    };
    return _tone(source, tone);
  }

  /// The Dynamic Bar's glass tint (ax_blur_surface_light_expressive_tint):
  /// ax_blur_surface_bright_expressive (neutral1_900 dark, neutral1_50
  /// light) at config_axBlurSurfaceAlphaBright 0.4.
  Color get axBlurSurfaceTint =>
      _tone(_dynamic.neutralPalette, _dark ? 10 : 95, 0.4);

  /// SystemUI CustomDynamicColors surface_effect_0: primary tone 20 dark,
  /// 90 light, at 0.5.
  Color get surfaceEffect0 =>
      _tone(_dynamic.primaryPalette, _dark ? 20 : 90, 0.5);

  /// Tiles, notification cards, the slider's empty track: surface_effect_1,
  /// neutral tone 6 dark, 98 light, at 0.54.
  Color get surfaceEffect1 =>
      _tone(_dynamic.neutralPalette, _dark ? 6 : 98, 0.54);

  /// The shade's opaque panel while window blurs are off (ShadeColors:
  /// shade_panel_fallback, system_accent2_800 dark, accent2_200 light).
  Color get shadePanelFallback =>
      _tone(_dynamic.secondaryPalette, _dark ? 20 : 80);

  /// A wide tile's inactive icon well: surface_effect_2, primary tone 90 at
  /// 0.15 dark, tone 100 at 0.32 light.
  Color get surfaceEffect2 => _dark
      ? _tone(_dynamic.primaryPalette, 90, 0.15)
      : _tone(_dynamic.primaryPalette, 100, 0.32);

  /// The PIN bouncer's enter key: surface_effect_3, primary tone 90 at 0.1
  /// dark, tone 40 at 0.15 light.
  Color get surfaceEffect3 => _dark
      ? _tone(_dynamic.primaryPalette, 90, 0.1)
      : _tone(_dynamic.primaryPalette, 40, 0.15);

  /// The shade panel (SystemUI ShadeColors.shadePanelStandard): shade_panel_fg
  /// (accent1_800 dark, accent1_100 light, at 0.32) over shade_panel_bg
  /// (neutral1 at L* 4 dark, 98 light, at 0.32), from framework-res
  /// color[-night]/shade_panel_{fg,bg}_color.xml.
  Color get shadePanel => Color.alphaBlend(
    _tone(_dynamic.primaryPalette, _dark ? 20 : 90, 0.32),
    _tone(_dynamic.neutralPalette, _dark ? 4 : 98, 0.32),
  );

  /// The panel behind the notifications (SystemUI's notification scrim:
  /// notification_scrim_base, accent1_800 dark or accent1_100 light, at 0.5).
  /// Dark is as measured on EvolutionX's recording: the base at half its
  /// brightness, at 0.5.
  Color get notificationPanel => _dark
      ? Color.lerp(
          const Color(0xFF000000),
          _tone(_dynamic.primaryPalette, 20),
          0.5,
        )!.withValues(alpha: 0.5)
      : _tone(_dynamic.primaryPalette, 90, 0.5);

  /// Media card fallback colours (SystemUI ColorSchemeTransition defaults:
  /// system_on_surface_light, system_primary_dark, system_on_primary_dark).
  Color get mediaBackgroundDefault => _tone(_dynamic.neutralPalette, 10);
  Color get mediaPrimaryDefault => _tone(_dynamic.primaryPalette, 80);
  Color get mediaOnPrimaryDefault => _tone(_dynamic.primaryPalette, 20);
}

/// Android 17's Monet CONTENT scheme (`ColorSpec.SpecVersion.SPEC_2026`, phone
/// platform) for a media album-art seed colour.
ColorScheme phoneContentColorScheme(int seedArgb, {bool dark = false}) {
  final scheme = SchemeContent(
    sourceColorHct: Hct.fromInt(seedArgb),
    isDark: dark,
    contrastLevel: 0,
    specVersion: SpecVersion.SPEC_2026,
  );
  return phoneColorScheme(scheme);
}

/// Extracts a Monet `SPEC_2026` light CONTENT scheme from a local album art
/// file URL (`file://` or absolute path), matching Android's `MediaColorSchemes`
/// (`ColorScheme(art, light, CONTENT)`).
Future<ColorScheme?> phoneMediaArtColorScheme(String url) async {
  if (url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final String path;
  if (uri.scheme == 'file') {
    path = uri.toFilePath();
  } else if (uri.scheme.isEmpty && url.startsWith('/')) {
    path = url;
  } else {
    return null;
  }
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 112,
      targetHeight: 112,
    );
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    frame.image.dispose();
    if (data == null) return null;
    final rgba = data.buffer.asUint8List();
    final pixels = <int>[];
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a < 255) continue;
      final r = rgba[i];
      final g = rgba[i + 1];
      final b = rgba[i + 2];
      pixels.add((a << 24) | (r << 16) | (g << 8) | b);
    }
    if (pixels.isEmpty) return null;
    final quantized = await QuantizerCelebi().quantize(pixels, 128);
    final scored = Score.score(quantized.colorToCount);
    if (scored.isEmpty) return null;
    return phoneContentColorScheme(scored.first, dark: false);
  } on Object {
    return null;
  }
}

/// The scrim Android's classic shade lays over the blurred scene
/// (shade_panel_scrim: #404040 at 0.4). It is a fixed colour in Android
/// too, not a Monet role (Lawnchair's AllAppsScrimColor is the same
/// 0x404040 at 0.4), so it neither follows the seed nor the light theme.
/// The PIN bouncer, the QS panel and `ShadeBackdropScene.dim` all take it
/// from here. Its alpha waits for an EvolutionX capture.
const Color phoneShadeScrim = Color(0x66404040);

/// The shade panel over the scrim: see [PhoneSurfaceEffects.shadePanel].
Color phoneShadePanel(ColorScheme scheme) => scheme.shadePanel;

/// The tint behind the notifications: see
/// [PhoneSurfaceEffects.notificationPanel].
Color phoneNotificationPanel(ColorScheme scheme) => scheme.notificationPanel;
