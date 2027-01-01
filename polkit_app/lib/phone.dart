import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:flutter/material.dart';

import 'controls.dart';
import 'glass.dart';

/// Whether the prompt is a phone's dialog, drawn as Phone Settings draws its
/// own, or the desktop's card.
final bool onPhone = Platform.environment['LARKS_SHELL_PROFILE'] == 'mobile';

/// Logical pixels in [value] dp on the phone.
double dp(double value) => value * 234 / 160;

/// The room Android leaves on both sides of a dialog, and its corners.
const double _dialogMargin = 26;
const double dialogCorner = 28;

/// A dialog's width on the phone's screen: the overlay is only as large as
/// the dialog, so its own size does not tell the screen's.
double dialogWidth(BuildContext context, double most) => math.min(
  most,
  1216 / MediaQuery.devicePixelRatioOf(context) - 2 * dp(_dialogMargin),
);

/// The wallpaper's Android colors, which the shell writes for every app that
/// follows them. Empty when there are none yet.
final Map<String, Object?> _roles = () {
  final environment = Platform.environment;
  final state =
      environment['XDG_STATE_HOME'] ??
      '${environment['HOME'] ?? ''}/.local/state';
  try {
    return jsonDecode(
      File('$state/larks/monet-palette-v1.json').readAsStringSync(),
    ) as Map<String, Object?>;
  } on Object {
    return const <String, Object?>{};
  }
}();

/// Android's color for [role], or [own] without a palette.
Color phoneColor(String role, Brightness brightness, Color own) {
  final argb = _roles['system_${role}_${brightness.name}'];
  return argb is int ? Color(argb).withValues(alpha: 1) : own;
}

/// A dialog's answer: a pill filled with the accent for what the dialog is
/// for, an outlined one for the others.
class PhoneDialogButton extends StatelessWidget {
  const PhoneDialogButton({
    required this.label,
    required this.state,
    required this.primary,
    required this.shown,
    super.key,
  });

  final String label;
  final PressState state;
  final bool primary;

  /// Drawn as available, whether or not it takes presses.
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final palette = PromptPalette.of(ShellTheme.of(context));
    return Opacity(
      opacity: !shown
          ? .38
          : state.pressed
          ? .8
          : 1,
      child: Container(
        height: dp(40),
        padding: EdgeInsets.symmetric(horizontal: dp(16)),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: primary ? palette.accent : null,
          shape: StadiumBorder(
            side: BorderSide(
              width: state.focused ? dp(2) : dp(1),
              color: primary || state.focused ? palette.accent : palette.rimTop,
            ),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: dp(14),
            fontWeight: FontWeight.w500,
            color: primary ? palette.onAccent : palette.accent,
          ),
        ),
      ),
    );
  }
}
