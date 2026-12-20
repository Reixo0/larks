import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:larks_flutter_sdk/theme.dart';

/// The phone's material is Android's, not the shell's glass setting.
///
/// SystemUI blurs what lies behind the shade, the bouncer and heads-up
/// notifications with a plain window blur (no glass edge, refraction or
/// tint) and colours each surface itself: the shade with shade_panel_* and
/// notification_scrim_base, a notification card with surface_effect_1
/// ([PhoneSurfaceEffects]). Everything else, dialogs and the keyboard among
/// them, is opaque. So the phone ignores the appearance's transparency
/// mode, opacities and frost; the monitor keeps them.
///
/// Like EvolutionX, the phone has two blur settings ([windowBlurs] and
/// [strength], Display > Allow window-level blurs): off, Android draws its
/// opaque fallbacks ([ShellThemeData.backdropBlurEnabled] is false);
/// on, window blurs use [phoneWindowBlurSigma] and card/dialog backdrop blurs
/// use [phoneBackdropBlurSigma].
ShellThemeData phoneShellTheme(
  ShellThemeData base,
  Brightness brightness, {
  required bool windowBlurs,
  required double strength,
}) => base.copyWith(
  // Android's system UI face (config_bodyFontFamily on EvolutionX), at
  // Android's sizes; a font chosen in the appearance settings still wins.
  fontFamily: base.fontFamily.isEmpty
      ? ShellText.clockFontFamily
      : base.fontFamily,
  colors: brightness == Brightness.light
      ? ShellColorScheme.light
      : ShellColorScheme.dark,
  transparencyMode: windowBlurs
      ? ShellTransparencyMode.blur
      : ShellTransparencyMode.off,
  backdropBlurLevel: _level,
  blurStrength: phoneWindowBlurSigma(strength) / _level.sigma,
  panelOpacity: 1,
  cardOpacity: 1,
);

const ShellBackdropBlurLevel _level = ShellBackdropBlurLevel.best;

/// EvolutionX's shade/bouncer window blur max radius: 175 px at 2.925 px/dp
/// (32 % -> 56 px ≈ 19.15 dp).
const double phoneMaxWindowBlurPx = 175;
const double _phoneDensity = 2.925;

/// Shade/bouncer window blur radius in dp at EvolutionX's Blur Strength
/// [strength] (0 to 1).
double phoneWindowBlurRadiusDp(double strength) =>
    (phoneMaxWindowBlurPx / _phoneDensity) * strength.clamp(0.0, 1.0);

/// Window blur Gaussian sigma (Skia's `0.57735 r + 0.5`).
double phoneWindowBlurSigma(double strength) {
  final radius = phoneWindowBlurRadiusDp(strength);
  return radius > 0 ? 0.57735 * radius + 0.5 : 0;
}

/// Backdrop blur (cards, dialogs) radius in dp (`AxBackdropBlurInteractor`:
/// `min(pct px, 68.06 dp * shortestSideDp / 420)`).
double phoneBackdropBlurRadiusDp(
  double strength, {
  double shortestSideDp = 1216 / _phoneDensity,
}) {
  final pctPx = strength.clamp(0.0, 1.0) * 100;
  final maxDp = 68.06 * shortestSideDp / 420;
  return math.min(pctPx / _phoneDensity, maxDp);
}

/// Backdrop blur Gaussian sigma (Skia's `0.57735 r + 0.5`).
double phoneBackdropBlurSigma(
  double strength, {
  double shortestSideDp = 1216 / _phoneDensity,
}) {
  final radius = phoneBackdropBlurRadiusDp(
    strength,
    shortestSideDp: shortestSideDp,
  );
  return radius > 0 ? 0.57735 * radius + 0.5 : 0;
}

/// Window blur sigma at [strength] (alias of [phoneWindowBlurSigma]).
double phoneBlurSigma(double strength) => phoneWindowBlurSigma(strength);
