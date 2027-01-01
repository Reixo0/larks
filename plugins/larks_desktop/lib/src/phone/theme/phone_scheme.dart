import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show ColorScheme;
import 'package:flutter/widgets.dart';
import 'package:material_color_utilities/hct/hct.dart';
import 'package:material_color_utilities/quantize/quantizer_celebi.dart';
import 'package:material_color_utilities/score/score.dart';

import 'package:larks_flutter_sdk/settings.dart'
    show ShellPaletteStyle, ShellPaletteTuning;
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
    this.tuning = const ShellPaletteTuning(),
    required super.child,
  });

  final ShellPaletteStyle style;
  final double contrast;
  final bool fidelity;
  final ShellPaletteTuning tuning;

  /// Tonal spot, Android's default, when nothing above sets one.
  static (ShellPaletteStyle, double, bool, ShellPaletteTuning) configOf(
    BuildContext context,
  ) {
    final p = context.dependOnInheritedWidgetOfExactType<PhonePalette>();
    return (
      p?.style ?? ShellPaletteStyle.tonalSpot,
      p?.contrast ?? 0.0,
      p?.fidelity ?? false,
      p?.tuning ?? const ShellPaletteTuning(),
    );
  }

  @override
  bool updateShouldNotify(PhonePalette oldWidget) =>
      oldWidget.style != style ||
      oldWidget.contrast != contrast ||
      oldWidget.fidelity != fidelity ||
      oldWidget.tuning != tuning;
}

/// The Monet scheme Android 17's SystemUI builds (monet ColorScheme with
/// ColorSpec.SpecVersion.SPEC_2026 on the phone platform), for the system
/// palettes (Accent1-3, Neutral1-2) Launcher3 and Lawnchair read by tone,
/// and for the Material roles below. Spritz is the neutral style,
/// Monochromatic the monochrome one.
///
/// [fidelity] is EvolutionX's Color Fidelity, the content style, and [tuning]
/// its other options (ThemeOverlayController.createOverlays). Read a tuned
/// scheme's palettes with [phoneTone], its roles with [phoneColorScheme].
DynamicScheme phoneDynamicScheme(
  Color seed,
  ShellPaletteStyle style, {
  required bool dark,
  double contrast = 0.0,
  bool fidelity = false,
  ShellPaletteTuning tuning = const ShellPaletteTuning(),
}) {
  final used = fidelity ? ShellPaletteStyle.content : style;
  Hct hct(Color color) => Hct.fromInt(color.withValues(alpha: 1).toARGB32());
  var source = hct(seed);
  if (tuning.hue != 0) {
    source = Hct.from(
      (source.hue + tuning.hue) % 360,
      source.chroma,
      source.tone,
    );
  }
  var scheme = _plainScheme(source, used, dark, contrast);
  if (tuning == const ShellPaletteTuning()) return scheme;
  if (tuning.secondary) {
    final other = _plainScheme(
      hct(tuning.secondaryColor),
      used,
      dark,
      contrast,
    );
    scheme = DynamicScheme(
      sourceColorHctList: scheme.sourceColorHctList,
      variant: scheme.variant,
      isDark: dark,
      contrastLevel: contrast,
      platform: scheme.platform,
      specVersion: scheme.specVersion,
      primaryPalette: scheme.primaryPalette,
      secondaryPalette: other.secondaryPalette,
      tertiaryPalette: other.tertiaryPalette,
      neutralPalette: scheme.neutralPalette,
      neutralVariantPalette: scheme.neutralVariantPalette,
      errorPalette: scheme.errorPalette,
    );
  }
  final shift = dark ? tuning.lightnessDark : tuning.lightnessLight;
  void tune(TonalPalette palette, double own) =>
      _tunings[palette] = (own != 0 ? own : tuning.chroma, shift);
  tune(scheme.primaryPalette, tuning.primaryChroma);
  tune(scheme.secondaryPalette, tuning.secondaryChroma);
  tune(scheme.tertiaryPalette, tuning.tertiaryChroma);
  tune(scheme.neutralPalette, tuning.neutralChroma);
  tune(scheme.neutralVariantPalette, tuning.neutralVariantChroma);
  tune(scheme.errorPalette, 0);
  return scheme;
}

/// How [phoneDynamicScheme] tuned a palette: its colors' chroma boost in
/// percent, and the tones they are moved by.
final Expando<(double, double)> _tunings = Expando<(double, double)>();

/// EvolutionX hands the boosted color's J on as if it were the tone, which
/// darkens everything a little with the first percent; here the tone stays.
int _tuned(TonalPalette palette, int argb) {
  final tuning = _tunings[palette];
  if (tuning == null || tuning == (0.0, 0.0)) return argb;
  final (boost, shift) = tuning;
  final color = Hct.fromInt(argb);
  return Hct.from(
    color.hue,
    math.min(color.chroma * (1 + boost / 100), 150),
    (color.tone + shift).clamp(0.0, 100.0),
  ).toInt();
}

/// The [tone] of one of a [phoneDynamicScheme]'s palettes, tuned as it is.
int phoneTone(TonalPalette palette, int tone) =>
    _tuned(palette, palette.tone(tone));

DynamicScheme _plainScheme(
  Hct source,
  ShellPaletteStyle style,
  bool dark,
  double contrast,
) {
  const spec = SpecVersion.SPEC_2026;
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

/// Adds [s]'s Material roles to [map] under Android's names, for light or
/// dark by [suffix].
void _addRoles(Map<String, int> map, String suffix, ColorScheme s) {
  map['system_primary_$suffix'] = s.primary.toARGB32();
  map['system_on_primary_$suffix'] = s.onPrimary.toARGB32();
  map['system_primary_container_$suffix'] = s.primaryContainer.toARGB32();
  map['system_on_primary_container_$suffix'] = s.onPrimaryContainer.toARGB32();
  map['system_secondary_$suffix'] = s.secondary.toARGB32();
  map['system_on_secondary_$suffix'] = s.onSecondary.toARGB32();
  map['system_secondary_container_$suffix'] = s.secondaryContainer.toARGB32();
  map['system_on_secondary_container_$suffix'] = s.onSecondaryContainer
      .toARGB32();
  map['system_tertiary_$suffix'] = s.tertiary.toARGB32();
  map['system_on_tertiary_$suffix'] = s.onTertiary.toARGB32();
  map['system_tertiary_container_$suffix'] = s.tertiaryContainer.toARGB32();
  map['system_on_tertiary_container_$suffix'] = s.onTertiaryContainer
      .toARGB32();
  map['system_surface_$suffix'] = s.surface.toARGB32();
  map['system_on_surface_$suffix'] = s.onSurface.toARGB32();
  map['system_surface_dim_$suffix'] = s.surfaceDim.toARGB32();
  map['system_surface_bright_$suffix'] = s.surfaceBright.toARGB32();
  map['system_surface_container_lowest_$suffix'] = s.surfaceContainerLowest
      .toARGB32();
  map['system_surface_container_low_$suffix'] = s.surfaceContainerLow
      .toARGB32();
  map['system_surface_container_$suffix'] = s.surfaceContainer.toARGB32();
  map['system_surface_container_high_$suffix'] = s.surfaceContainerHigh
      .toARGB32();
  map['system_surface_container_highest_$suffix'] = s.surfaceContainerHighest
      .toARGB32();
  map['system_on_surface_variant_$suffix'] = s.onSurfaceVariant.toARGB32();
  map['system_outline_$suffix'] = s.outline.toARGB32();
  map['system_outline_variant_$suffix'] = s.outlineVariant.toARGB32();
}

/// The styles Android's Colours page offers for the wallpaper's main colour.
/// Its other colours come in tonal spot only.
const List<ShellPaletteStyle> _wallpaperStyles = [
  ShellPaletteStyle.tonalSpot,
  ShellPaletteStyle.monochromatic,
  ShellPaletteStyle.spritz,
  ShellPaletteStyle.vibrant,
  ShellPaletteStyle.expressive,
];

/// The Colours page's "Other colours", in Android's order. The first seven
/// are EvolutionX's, by the colours it shows; the page scrolls on past them,
/// and the rest are Larks's own.
const List<(String, int, ShellPaletteStyle)> _otherColors = [
  ('Monochromatic', 0xFF666666, ShellPaletteStyle.monochromatic),
  ('Dune', 0xFFF9B7A3, ShellPaletteStyle.tonalSpot),
  ('Pine', 0xFFC4C8BA, ShellPaletteStyle.spritz),
  ('Obsidian', 0xFFC2C6D6, ShellPaletteStyle.spritz),
  ('Fog', 0xFFBFC8CA, ShellPaletteStyle.spritz),
  ('Moss', 0xFFCEC98C, ShellPaletteStyle.tonalSpot),
  ('Fuchsia', 0xFFFFB2BF, ShellPaletteStyle.rainbow),
  ('Red', 0xFFFFB2B5, ShellPaletteStyle.rainbow),
  ('Orange', 0xFFFFB868, ShellPaletteStyle.rainbow),
  ('Yellow', 0xFFE9C44A, ShellPaletteStyle.rainbow),
  ('Green', 0xFFBAF293, ShellPaletteStyle.rainbow),
  ('Carbon', 0xFF0A8758, ShellPaletteStyle.tonalSpot),
  ('Blue', 0xFF96CBFF, ShellPaletteStyle.rainbow),
  ('Classic', 0xFF1A73E8, ShellPaletteStyle.tonalSpot),
  ('Indigo', 0xFFCBBFFF, ShellPaletteStyle.rainbow),
  ('Paper', 0xFF746BC1, ShellPaletteStyle.tonalSpot),
  ('Violet', 0xFFF5ACFB, ShellPaletteStyle.rainbow),
  ('Yellow & red', 0xFFFFEEB2, ShellPaletteStyle.fruitSalad),
  ('Green & orange', 0xFFCCEE99, ShellPaletteStyle.fruitSalad),
  ('Blue & green', 0xFFB1EBFF, ShellPaletteStyle.fruitSalad),
  ('Purple & blue', 0xFFEBDCFF, ShellPaletteStyle.fruitSalad),
  ('Pink & indigo', 0xFFFFD8EB, ShellPaletteStyle.fruitSalad),
];

/// One choice of the Colours page: its disc, dark and light, and the roles
/// the page previews it with (`system_<role>_<dark|light>`).
Map<String, Object> _colorChoice(
  Color seed,
  ShellPaletteStyle style,
  double contrast, {
  bool plain = false,
}) {
  final roles = <String, int>{};
  // As Android draws them: the primary role over the second accent at tone
  // 35 (85 when light) and the third at 70. A [plain] one is all primary.
  List<int> disc(bool dark) {
    final scheme = phoneDynamicScheme(
      seed,
      style,
      dark: dark,
      contrast: contrast,
    );
    final colors = phoneColorScheme(scheme);
    _addRoles(roles, dark ? 'dark' : 'light', colors);
    final primary = colors.primary.toARGB32();
    if (plain) return [primary, primary, primary];
    return [
      primary,
      phoneTone(scheme.secondaryPalette, dark ? 35 : 85),
      phoneTone(scheme.tertiaryPalette, 70),
    ];
  }

  return {
    'seed': seed.withValues(alpha: 1).toARGB32(),
    'style': style.name,
    'dark': disc(true),
    'light': disc(false),
    'roles': roles,
  };
}

int _colorChoicesRun = 0;

/// Atomically publishes what Phone Settings' Colours page offers, from the
/// home and lock wallpapers' colours and Android's own list, to
/// `$XDG_STATE_HOME/larks/wallpaper-seeds-v1.json`. A later call replaces one
/// still at work.
Future<void> publishWallpaperSeedsState(
  List<Color> home,
  List<Color> lock, {
  double contrast = 0.0,
}) async {
  final run = ++_colorChoicesRun;
  final xdg = Platform.environment['XDG_STATE_HOME'];
  final homeDir = Platform.environment['HOME'];
  final stateDir = (xdg != null && xdg.isNotEmpty)
      ? '$xdg/larks'
      : (homeDir != null && homeDir.isNotEmpty)
      ? '$homeDir/.local/state/larks'
      : null;
  if (stateDir == null) return;

  // Frames go on between the choices.
  Future<Map<String, Object>?> choice(
    Color seed,
    ShellPaletteStyle style, {
    bool plain = false,
  }) => Future.delayed(
    Duration.zero,
    () => run == _colorChoicesRun
        ? _colorChoice(seed, style, contrast, plain: plain)
        : null,
  );
  Future<List<Object?>> wallpaper(List<Color> seeds) async => [
    for (final (index, seed) in seeds.indexed)
      for (final style
          in index == 0 ? _wallpaperStyles : _wallpaperStyles.take(1))
        await choice(seed, style),
  ];
  try {
    final payload = {
      'home': await wallpaper(home),
      'lock': await wallpaper(lock),
      'other': [
        for (final (name, seed, style) in _otherColors)
          {
            'name': name,
            ...?await choice(
              Color(seed),
              style,
              plain:
                  style != ShellPaletteStyle.monochromatic &&
                  style != ShellPaletteStyle.fruitSalad,
            ),
          },
      ],
    };
    if (run != _colorChoicesRun) return;
    await Directory(stateDir).create(recursive: true);
    final target = File('$stateDir/wallpaper-seeds-v1.json');
    final tmp = File('$stateDir/.wallpaper-seeds-v1.json.$run.tmp');
    await tmp.writeAsString(jsonEncode(payload), flush: true);
    await tmp.rename(target.path);
  } on Object {
    // Non-fatal: Settings then offers only the colour in use.
  }
}

/// Atomically publishes the full Android 17 SPEC_2026 Monet palette
/// (`system_accent1..3_*`, `system_neutral1..2_*`, and semantic
/// `system_*_{dark,light,fixed}` roles) to
/// `$XDG_STATE_HOME/larks/monet-palette-v1.json` so LarksDroid's Android apps
/// match Larks's exact Material You theme. [iconMask] is the outline Android
/// cuts its icons to, where that is not its own circle.
Future<void> publishMonetPaletteState(
  Color seed,
  ShellPaletteStyle style, {
  double contrast = 0.0,
  bool fidelity = false,
  ShellPaletteTuning tuning = const ShellPaletteTuning(),
  Brightness brightness = Brightness.dark,
  String? iconMask,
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
    tuning: tuning,
  );
  final lightDyn = phoneDynamicScheme(
    seed,
    style,
    dark: false,
    contrast: contrast,
    fidelity: fidelity,
    tuning: tuning,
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
      map['${prefix}_$suffix'] = phoneTone(p, tone);
    }
  }

  // Android has these for light and for dark mode, by one name.
  final shown = brightness == Brightness.dark ? darkDyn : lightDyn;
  addPalette('system_accent1', shown.primaryPalette);
  addPalette('system_accent2', shown.secondaryPalette);
  addPalette('system_accent3', shown.tertiaryPalette);
  addPalette('system_neutral1', shown.neutralPalette);
  addPalette('system_neutral2', shown.neutralVariantPalette);

  _addRoles(map, 'dark', dark);
  _addRoles(map, 'light', light);

  map['system_primary_fixed'] = dark.primaryFixed.toARGB32();
  map['system_primary_fixed_dim'] = dark.primaryFixedDim.toARGB32();
  map['system_on_primary_fixed'] = dark.onPrimaryFixed.toARGB32();
  map['system_on_primary_fixed_variant'] = dark.onPrimaryFixedVariant
      .toARGB32();
  map['system_secondary_fixed'] = dark.secondaryFixed.toARGB32();
  map['system_secondary_fixed_dim'] = dark.secondaryFixedDim.toARGB32();
  map['system_on_secondary_fixed'] = dark.onSecondaryFixed.toARGB32();
  map['system_on_secondary_fixed_variant'] = dark.onSecondaryFixedVariant
      .toARGB32();
  map['system_tertiary_fixed'] = dark.tertiaryFixed.toARGB32();
  map['system_tertiary_fixed_dim'] = dark.tertiaryFixedDim.toARGB32();
  map['system_on_tertiary_fixed'] = dark.onTertiaryFixed.toARGB32();
  map['system_on_tertiary_fixed_variant'] = dark.onTertiaryFixedVariant
      .toARGB32();

  try {
    await Directory(stateDir).create(recursive: true);
    final target = File('$stateDir/monet-palette-v1.json');
    final tmp = File('$stateDir/.monet-palette-v1.json.tmp');
    await tmp.writeAsString(
      jsonEncode({...map, 'icon_mask': ?iconMask}),
      flush: true,
    );
    await tmp.rename(target.path);
  } on Object {
    // Non-fatal.
  }
}

final MaterialDynamicColors _roles = MaterialDynamicColors();

/// Flutter's Material roles from a [phoneDynamicScheme].
ColorScheme phoneColorScheme(DynamicScheme s) {
  // Which chroma boost a role takes, as resolveChromaBoost has it.
  Color of(TonalPalette palette, DynamicColor? role) =>
      Color(_tuned(palette, role!.getArgb(s)));
  final (a1, a2, a3) = (
    s.primaryPalette,
    s.secondaryPalette,
    s.tertiaryPalette,
  );
  final (n1, n2) = (s.neutralPalette, s.neutralVariantPalette);
  final rest = s.errorPalette;
  final scheme = ColorScheme(
    brightness: s.isDark ? Brightness.dark : Brightness.light,
    primary: of(a1, _roles.primary()),
    onPrimary: of(a1, _roles.onPrimary()),
    primaryContainer: of(a1, _roles.primaryContainer()),
    onPrimaryContainer: of(a1, _roles.onPrimaryContainer()),
    primaryFixed: of(a1, _roles.primaryFixed()),
    primaryFixedDim: of(a1, _roles.primaryFixedDim()),
    onPrimaryFixed: of(a1, _roles.onPrimaryFixed()),
    onPrimaryFixedVariant: of(a1, _roles.onPrimaryFixedVariant()),
    secondary: of(a2, _roles.secondary()),
    onSecondary: of(a2, _roles.onSecondary()),
    secondaryContainer: of(a2, _roles.secondaryContainer()),
    onSecondaryContainer: of(a2, _roles.onSecondaryContainer()),
    secondaryFixed: of(a2, _roles.secondaryFixed()),
    secondaryFixedDim: of(a2, _roles.secondaryFixedDim()),
    onSecondaryFixed: of(a2, _roles.onSecondaryFixed()),
    onSecondaryFixedVariant: of(a2, _roles.onSecondaryFixedVariant()),
    tertiary: of(a3, _roles.tertiary()),
    onTertiary: of(a3, _roles.onTertiary()),
    tertiaryContainer: of(a3, _roles.tertiaryContainer()),
    onTertiaryContainer: of(a3, _roles.onTertiaryContainer()),
    tertiaryFixed: of(a3, _roles.tertiaryFixed()),
    tertiaryFixedDim: of(a3, _roles.tertiaryFixedDim()),
    onTertiaryFixed: of(a3, _roles.onTertiaryFixed()),
    onTertiaryFixedVariant: of(a3, _roles.onTertiaryFixedVariant()),
    error: of(rest, _roles.error()),
    onError: of(rest, _roles.onError()),
    errorContainer: of(rest, _roles.errorContainer()),
    onErrorContainer: of(rest, _roles.onErrorContainer()),
    surface: of(n1, _roles.surface()),
    onSurface: of(n1, _roles.onSurface()),
    surfaceDim: of(n1, _roles.surfaceDim()),
    surfaceBright: of(n1, _roles.surfaceBright()),
    surfaceContainerLowest: of(n1, _roles.surfaceContainerLowest()),
    surfaceContainerLow: of(n1, _roles.surfaceContainerLow()),
    surfaceContainer: of(n1, _roles.surfaceContainer()),
    surfaceContainerHigh: of(n1, _roles.surfaceContainerHigh()),
    surfaceContainerHighest: of(n1, _roles.surfaceContainerHighest()),
    onSurfaceVariant: of(n2, _roles.onSurfaceVariant()),
    outline: of(n1, _roles.outline()),
    outlineVariant: of(n1, _roles.outlineVariant()),
    shadow: of(rest, _roles.shadow()),
    scrim: of(n1, _roles.scrim()),
    inverseSurface: of(n1, _roles.inverseSurface()),
    onInverseSurface: of(n1, _roles.inverseOnSurface()),
    inversePrimary: of(a1, _roles.inversePrimary()),
    surfaceTint: of(rest, _roles.surfaceTint()),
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
  final config = PhonePalette.configOf(context);
  final (style, contrast, fidelity, tuning) = config;
  final key = (theme.accentSeed, brightness, config);
  for (final (known, scheme) in _schemeCache) {
    if (known == key) return scheme;
  }
  final scheme = phoneColorScheme(
    phoneDynamicScheme(
      theme.accentSeed,
      style,
      dark: brightness == Brightness.dark,
      contrast: contrast,
      fidelity: fidelity,
      tuning: tuning,
    ),
  );
  if (_schemeCache.length > 1) _schemeCache.removeAt(0);
  _schemeCache.add((key, scheme));
  return scheme;
}

/// The phone's and the monitor's.
final List<(Object, ColorScheme)> _schemeCache = [];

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
      Color(phoneTone(palette, tone)).withValues(alpha: alpha);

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

  /// A toast's pill (colorBackgroundFloating): neutral1_900 dark, neutral1_50
  /// light.
  Color get toast => _tone(_dynamic.neutralPalette, _dark ? 10 : 95);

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
  return pictureScheme(path, 'content', phoneContentColorScheme, square: true);
}

/// The schemes of the last few pictures: a new media card, made at every
/// lock, must not search the same cover's colours again.
final Map<(String, String, DateTime, int), Future<ColorScheme?>>
_pictureSchemes = {};

/// The scheme [build] makes from the best seed of the picture at [path],
/// scaled to 112 wide as WallpaperColors does ([square]: and high). [kind]
/// names what [build] makes. Null for a picture that cannot be read.
Future<ColorScheme?> pictureScheme(
  String path,
  String kind,
  ColorScheme Function(int seed) build, {
  bool square = false,
}) async {
  final file = await File(path).stat();
  if (file.type != FileSystemEntityType.file) return null;
  final key = (path, kind, file.modified, file.size);
  final known = _pictureSchemes.remove(key);
  if (known != null) return _pictureSchemes[key] = known;
  if (_pictureSchemes.length >= 8) {
    _pictureSchemes.remove(_pictureSchemes.keys.first);
  }
  return _pictureSchemes[key] = _readPictureScheme(path, build, square);
}

Future<ColorScheme?> _readPictureScheme(
  String path,
  ColorScheme Function(int seed) build,
  bool square,
) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 112,
      targetHeight: square ? 112 : null,
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    final data = await frame.image.toByteData();
    frame.image.dispose();
    if (data == null) return null;
    final seed = await _seedOf(data.buffer.asUint8List());
    return seed == null ? null : build(seed);
  } on Object {
    return null;
  }
}

/// Away from the thread that draws: on the phone the search takes as long as
/// ten frames.
Future<int?> _seedOf(Uint8List rgba) => Isolate.run(() async {
  final pixels = <int>[
    for (var i = 0; i + 3 < rgba.length; i += 4)
      if (rgba[i + 3] == 255)
        0xff000000 | rgba[i] << 16 | rgba[i + 1] << 8 | rgba[i + 2],
  ];
  if (pixels.isEmpty) return null;
  final quantized = await QuantizerCelebi().quantize(pixels, 128);
  return Score.score(quantized.colorToCount).firstOrNull;
});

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
