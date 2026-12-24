import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/phone_scheme.dart';

// The Dynamic Bar's colours as the owner's EvolutionX build (2026-09-11
// design, IslandContentTokens) has them: a fixed colour per event, the
// media's own colour, and a colour picked from the app icon for
// notifications.

const Color dynamicBarRed = Color(0xFFFF3B30);
const Color dynamicBarOrange = Color(0xFFFF9500);
const Color dynamicBarYellow = Color(0xFFFFCC00);
const Color dynamicBarGreen = Color(0xFF34C759);
const Color dynamicBarMediaDefault = Color(0xFFAB47BC);
const Color dynamicBarMint = Color(0xFF63E6BE);
const Color dynamicBarTeal = Color(0xFF5AC8FA);
const Color dynamicBarBlue = Color(0xFF007AFF);
const Color dynamicBarIndigo = Color(0xFF5856D6);
const Color dynamicBarPurple = Color(0xFFAF52DE);
const Color dynamicBarPausedGray = Color(0xFF8E8E93);

/// ChipContentDark.
const Color dynamicBarDarkContent = Color(0xFF1B1B1B);

/// chipContentColorOn: dark text on a light colour, else white.
Color dynamicBarContentOn(Color background) =>
    background.computeLuminance() > 0.4
    ? dynamicBarDarkContent
    : const Color(0xFFFFFFFF);

/// darkenColor: the colour's channels scaled by [keep].
Color dynamicBarDarken(Color color, [double keep = 0.35]) => Color.from(
  alpha: 1,
  red: color.r * keep,
  green: color.g * keep,
  blue: color.b * keep,
);

/// ensureContrast (the chip's): in the dark theme a colour darker than
/// 0.15 luminance is lifted by 0.15 lightness (at most 0.65); in the light
/// theme one lighter than 0.4 is lowered (at least 0.25).
Color dynamicBarEnsureContrast(Color color, {required bool dark}) {
  final lum = color.computeLuminance();
  if (dark && lum >= 0.15) return color;
  if (!dark && lum <= 0.4) return color;
  final hsl = HSLColor.fromColor(color);
  final lightness = dark
      ? math.min(hsl.lightness + 0.15, 0.65)
      : math.max(hsl.lightness - 0.15, 0.25);
  return hsl.withLightness(lightness).toColor();
}

/// The media's colour (MediaDataListener.onMediaColorsChanged), as the
/// shade's media card takes it from the album art: the Android 17 `SPEC_2026`
/// content scheme's `primaryFixed`.
final dynamicBarMediaColorProvider = FutureProvider.family<Color?, String>((
  ref,
  url,
) async {
  final scheme = await phoneMediaArtColorScheme(url);
  return scheme?.primaryFixed;
});

/// The app icon's colour (rememberPaletteColor): the dark vibrant swatch,
/// else vibrant, dark muted, then the dominant one, of the icon drawn at
/// 24 x 24.
final dynamicBarIconColorProvider = FutureProvider.family<Color?, String>((
  ref,
  path,
) async {
  if (path.isEmpty || path.toLowerCase().endsWith('.svg')) return null;
  final pixels = await imagePixels(path, 24);
  if (pixels == null) return null;
  final palette = SmallPalette(pixels);
  return palette.darkVibrant ??
      palette.vibrant ??
      palette.darkMuted ??
      palette.dominant;
});

/// The pixels of the picture at [path] drawn at [side] x [side], as
/// straight RGBA.
Future<List<int>?> imagePixels(String path, int side) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: side,
      targetHeight: side,
    );
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    frame.image.dispose();
    return data?.buffer.asUint8List();
  } on Object {
    return null;
  }
}

/// A small version of androidx Palette: colours quantised to 5 bits a
/// channel, each bucket a swatch of its pixels' mean, scored against the
/// targets' lightness and saturation ranges and by population.
class SmallPalette {
  factory SmallPalette(List<int> rgba) {
    final buckets = <int, List<int>>{};
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] < 128) continue;
      final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
      final key = (r >> 3) << 10 | (g >> 3) << 5 | (b >> 3);
      final sum = buckets.putIfAbsent(key, () => [0, 0, 0, 0]);
      sum[0] += r;
      sum[1] += g;
      sum[2] += b;
      sum[3]++;
    }
    return SmallPalette._([
      for (final sum in buckets.values)
        (
          color: Color.fromARGB(
            255,
            sum[0] ~/ sum[3],
            sum[1] ~/ sum[3],
            sum[2] ~/ sum[3],
          ),
          population: sum[3],
        ),
    ]);
  }

  SmallPalette._(this._swatches);

  final List<({Color color, int population})> _swatches;

  Color? get vibrant => _pick(dark: false, vivid: true);
  Color? get muted => _pick(dark: false, vivid: false);
  Color? get darkVibrant => _pick(dark: true, vivid: true);
  Color? get darkMuted => _pick(dark: true, vivid: false);
  Color? get dominant => _swatches.isEmpty
      ? null
      : _swatches.reduce((a, b) => a.population >= b.population ? a : b).color;

  Color? _pick({required bool dark, required bool vivid}) {
    if (_swatches.isEmpty) return null;
    final (minLight, targetLight, maxLight) = dark
        ? (0.0, 0.26, 0.45)
        : (0.3, 0.5, 0.7);
    final (minSat, targetSat, maxSat) = vivid
        ? (0.35, 1.0, 1.0)
        : (0.0, 0.3, 0.4);
    final maxPopulation = _swatches.map((s) => s.population).reduce(math.max);
    Color? best;
    var bestScore = -1.0;
    for (final s in _swatches) {
      final hsl = HSLColor.fromColor(s.color);
      final l = hsl.lightness, sat = hsl.saturation;
      if (l < minLight || l > maxLight || sat < minSat || sat > maxSat) {
        continue;
      }
      final score =
          (1 - (sat - targetSat).abs()) * 0.24 +
          (1 - (l - targetLight).abs()) * 0.52 +
          s.population / maxPopulation * 0.24;
      if (score > bestScore) {
        bestScore = score;
        best = s.color;
      }
    }
    return best;
  }
}
