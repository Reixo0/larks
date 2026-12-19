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
/// on, every blur is [phoneBlurSigma] at that strength.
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
  blurStrength: phoneBlurSigma(strength) / _level.sigma,
  panelOpacity: 1,
  cardOpacity: 1,
);

const ShellBackdropBlurLevel _level = ShellBackdropBlurLevel.best;

/// EvolutionX's largest window blur (AxBlurConfig: 120 px on a 1080 px
/// wide, 420 dp screen): about 46.7 dp.
const double phoneMaxBlurRadius = 120 * 420 / 1080;

/// The blur at EvolutionX's Blur Strength [strength] (0 to 1: the radius is
/// that share of [phoneMaxBlurRadius]) as a Gaussian sigma, by Skia's
/// radius-to-sigma rule (0.57735 r + 0.5).
double phoneBlurSigma(double strength) {
  final radius = phoneMaxBlurRadius * strength.clamp(0.0, 1.0);
  return radius > 0 ? 0.57735 * radius + 0.5 : 0;
}
