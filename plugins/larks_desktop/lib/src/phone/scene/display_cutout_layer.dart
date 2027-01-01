import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/models.dart' show LarksOutputTransform;
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../core/android_text_scaler.dart';
import '../../core/state/reference_shell_metrics.dart';
import 'panel_turn.dart';

/// Gives the phone the status bar of its display cutout setting. The bar's
/// height is a plain number that geometry all over the shell reads, so
/// everything below is built again when it changes, which only happens when
/// the setting does.
class DisplayCutoutHost extends ConsumerWidget {
  const DisplayCutoutHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cutout = ref.watch(
      shellSettingsProvider.select((s) => s.display.cutout),
    );
    if (ReferenceShellMetrics.cutout != cutout) {
      ReferenceShellMetrics.cutout = cutout;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) (context as Element).visitChildren(_rebuild);
      });
    }
    return child;
  }

  static void _rebuild(Element element) {
    element.markNeedsBuild();
    element.visitChildren(_rebuild);
  }
}

/// The cutout itself, painted black over everything on the phone as
/// SystemUI's ScreenDecorations fills it (config_fillMainBuiltInDisplayCutout).
/// It stays at the phone's own top edge when the screen turns.
class DisplayCutoutLayer extends ConsumerWidget {
  const DisplayCutoutLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cutout = ref.watch(
      shellSettingsProvider.select((s) => s.display.cutout),
    );
    if (!DisplayCutoutPainter.paints(cutout)) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: size,
          painter: DisplayCutoutPainter(
            cutout,
            dp: math.max(1, androidDp(size.shortestSide)),
            quarterTurns: phoneQuarterTurns(ref),
          ),
        ),
      ),
    );
  }
}

/// How the phone's screen is turned. The built-in panel is the output whose
/// turn makes the phone's view wide; a monitor beside it is not turned.
int phoneQuarterTurns(WidgetRef ref) => switch (ref.watch(
  displayLayoutProvider.select(
    (layout) =>
        layout?.outputs
            .map((output) => output.transform)
            .firstWhere(
              (turn) => turn != LarksOutputTransform.normal,
              orElse: () => LarksOutputTransform.normal,
            ) ??
        LarksOutputTransform.normal,
  ),
)) {
  LarksOutputTransform.rotate90 => 3,
  LarksOutputTransform.rotate180 => 2,
  LarksOutputTransform.rotate270 => 1,
  _ => 0,
};

/// [turnedPanelSpot] for an area.
Rect turnedPanelRect(Rect spot, int quarterTurns) {
  final (left, top) = turnedPanelSpot(spot.left, spot.top, quarterTurns);
  final (right, bottom) = turnedPanelSpot(
    spot.right,
    spot.bottom,
    quarterTurns,
  );
  return Rect.fromPoints(Offset(left, top), Offset(right, bottom));
}

/// AOSP's DisplayCutoutEmulation overlays (config_mainBuiltInDisplayCutout).
class DisplayCutoutPainter extends CustomPainter {
  const DisplayCutoutPainter(
    this.cutout, {
    required this.dp,
    this.quarterTurns = 0,
  });

  final DisplayCutout cutout;
  final double dp;

  /// How far the picture is turned on the panel; the phone's top is then on
  /// the left for 1 and on the right for 3.
  final int quarterTurns;

  static bool paints(DisplayCutout cutout) => switch (cutout) {
    DisplayCutout.corner ||
    DisplayCutout.double ||
    DisplayCutout.hole ||
    DisplayCutout.tall ||
    DisplayCutout.wide => true,
    _ => false,
  };

  /// The shape in dp on an upright phone [width] by [height] dp.
  static Path shape(DisplayCutout cutout, double width, double height) {
    final middle = Offset(width / 2, 0);
    return switch (cutout) {
      DisplayCutout.wide => _notch(72, 32).shift(middle),
      DisplayCutout.tall => _notch(48, 48).shift(middle),
      DisplayCutout.double =>
        _notch(72, 32).shift(middle)..addPath(
          _notch(72, 32).transform(Matrix4.diagonal3Values(1, -1, 1).storage),
          Offset(width / 2, height),
        ),
      DisplayCutout.corner =>
        Path()
          ..moveTo(width, 0)
          ..lineTo(width - 48, 0)
          ..cubicTo(width - 48, 48, width - 48, 48, width, 48)
          ..close(),
      // 84, 83 px and 44 px across the middle, at 468 dpi.
      DisplayCutout.hole =>
        Path()..addOval(
          Rect.fromCircle(
            center: const Offset(84 / 2.925, 83 / 2.925),
            radius: 44 / 2.925,
          ),
        ),
      _ => Path(),
    };
  }

  /// Half the notch's width and its height; its sides lean in and its lower
  /// corners are round.
  static Path _notch(double half, double height) {
    final edge = half - (height == 48 ? 3.606 : 2.006);
    final bend = height - 11.94;
    return Path()
      ..moveTo(-half, 0)
      ..lineTo(-edge, bend)
      ..cubicTo(
        -edge + 0.836,
        height - 3.582,
        -edge + 4.794,
        height,
        -edge + 13.194,
        height,
      )
      ..lineTo(edge - 13.194, height)
      ..cubicTo(edge - 4.794, height, edge - 0.836, height - 3.582, edge, bend)
      ..lineTo(half, 0)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    switch (quarterTurns) {
      case 1:
        canvas
          ..translate(0, size.height)
          ..rotate(-math.pi / 2);
      case 2:
        canvas
          ..translate(size.width, size.height)
          ..rotate(math.pi);
      case 3:
        canvas
          ..translate(size.width, 0)
          ..rotate(math.pi / 2);
    }
    final upright = quarterTurns.isOdd ? size.flipped : size;
    canvas
      ..scale(dp)
      ..drawPath(
        shape(cutout, upright.width / dp, upright.height / dp),
        Paint()..color = const Color(0xFF000000),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(DisplayCutoutPainter old) =>
      old.cutout != cutout || old.dp != dp || old.quarterTurns != quarterTurns;
}
