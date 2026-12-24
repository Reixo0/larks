import 'package:flutter/material.dart';

import 'package:larks_flutter_sdk/tokens.dart';

/// The scrim behind the home content. It fades with that content, so home
/// coming back under recents or the shade does not darken them at once.
class HomeBackdropPainter extends CustomPainter {
  const HomeBackdropPainter({this.opacity}) : super(repaint: opacity);

  final Animation<double>? opacity;

  @override
  void paint(Canvas canvas, Size size) {
    const color = ShellMediaColors.wallpaperScrim;
    final alpha = color.a * (opacity?.value ?? 1);
    if (alpha <= 0) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = color.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(covariant HomeBackdropPainter oldDelegate) {
    return opacity != oldDelegate.opacity;
  }
}

/// Launcher3 SysUiScrim's top mask, 70 dp under the status bar's icons
/// (Lawnchair's `show_top_shadow`). With gestures there is none below.
class HomeTopShadowPainter extends CustomPainter {
  const HomeTopShadowPainter({required this.height, this.opacity})
    : super(repaint: opacity);

  final double height;
  final Animation<double>? opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = opacity?.value ?? 1;
    if (shown <= 0) return;
    Color shade(int alpha) =>
        const Color(0xff222222).withValues(alpha: alpha / 255 * shown);
    final band = Rect.fromLTWH(0, 0, size.width, height);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [shade(0x3d), shade(0x0a), shade(0)],
          stops: const [0, 0.7, 1],
        ).createShader(band),
    );
  }

  @override
  bool shouldRepaint(covariant HomeTopShadowPainter oldDelegate) =>
      height != oldDelegate.height || opacity != oldDelegate.opacity;
}
