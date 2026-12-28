import 'dart:ui' show Color;

/// EvolutionX's Color Customization beyond the palette's style, contrast and
/// fidelity (Evolver's monet_settings), in its ranges.
class ShellPaletteTuning {
  const ShellPaletteTuning({
    this.secondary = false,
    this.secondaryColor = const Color(0xffff5500),
    this.chroma = 0,
    this.primaryChroma = 0,
    this.secondaryChroma = 0,
    this.tertiaryChroma = 0,
    this.neutralChroma = 0,
    this.neutralVariantChroma = 0,
    this.hue = 0,
    this.lightnessLight = 0,
    this.lightnessDark = 0,
  });

  factory ShellPaletteTuning.fromJson(Object? json) {
    if (json is! Map) return const ShellPaletteTuning();
    double number(String key, double low, double high) {
      final value = json[key];
      return value is num && value.isFinite
          ? value.toDouble().clamp(low, high)
          : 0;
    }

    final color = json['secondaryColor'];
    return ShellPaletteTuning(
      secondary: json['secondary'] == true,
      secondaryColor: color is int
          ? Color(0xff000000 | color & 0xffffff)
          : const Color(0xffff5500),
      chroma: number('chroma', 0, 100),
      primaryChroma: number('primaryChroma', 0, 100),
      secondaryChroma: number('secondaryChroma', 0, 100),
      tertiaryChroma: number('tertiaryChroma', 0, 100),
      neutralChroma: number('neutralChroma', 0, 100),
      neutralVariantChroma: number('neutralVariantChroma', 0, 100),
      hue: number('hue', -180, 180),
      lightnessLight: number('lightnessLight', -50, 50),
      lightnessDark: number('lightnessDark', -50, 50),
    );
  }

  /// Whether the secondary and tertiary colors come from [secondaryColor].
  final bool secondary;
  final Color secondaryColor;

  /// How much more colorful all colors are, in percent. A part's own, below,
  /// takes its place unless it is 0.
  final double chroma;
  final double primaryChroma;
  final double secondaryChroma;
  final double tertiaryChroma;
  final double neutralChroma;
  final double neutralVariantChroma;

  /// Degrees the seed's hue is turned by.
  final double hue;

  /// Tones every color is moved by, in light and in dark mode.
  final double lightnessLight;
  final double lightnessDark;

  Map<String, Object> toJson() => <String, Object>{
    'secondary': secondary,
    'secondaryColor': secondaryColor.toARGB32(),
    'chroma': chroma,
    'primaryChroma': primaryChroma,
    'secondaryChroma': secondaryChroma,
    'tertiaryChroma': tertiaryChroma,
    'neutralChroma': neutralChroma,
    'neutralVariantChroma': neutralVariantChroma,
    'hue': hue,
    'lightnessLight': lightnessLight,
    'lightnessDark': lightnessDark,
  };

  Object get _all => (
    secondary,
    secondaryColor,
    chroma,
    primaryChroma,
    secondaryChroma,
    tertiaryChroma,
    neutralChroma,
    neutralVariantChroma,
    hue,
    lightnessLight,
    lightnessDark,
  );

  @override
  bool operator ==(Object other) =>
      other is ShellPaletteTuning && other._all == _all;

  @override
  int get hashCode => _all.hashCode;
}
