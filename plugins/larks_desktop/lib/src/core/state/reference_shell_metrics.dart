import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/settings.dart' show DisplayCutout;

import '../android_text_scaler.dart';

class ReferenceShellMetrics {
  const ReferenceShellMetrics._();

  static const double gestureHitWidth = 176.0;
  static const double gestureHitHeight = 60.0;
  static const double gestureBottomInset = -8.0;

  /// Upward drag over which the home pill rises to its full lift.
  static const double gesturePillLiftTravel = 280.0;

  /// The keyboard corner's width, about 66 dp on the phone.
  static const double edgePanelGestureWidth = 96.0;

  /// The keyboard's toolbar and suggestion strip, on top of the keys (~41 dp).
  static const double oskSuggestionStripHeight = 60.0;

  /// Gboard's portrait key block, in dp (owner's phone, 468 dpi): 12 dp
  /// under the toolbar, four 46.8 dp rows 12 dp apart and 35.9 dp under
  /// the space bar. The keys fill it with no gap.
  static const double oskKeysTopDp = 12.0;
  static const double oskKeyHeightDp = 46.8;
  static const double oskRowGapDp = 12.0;
  static const double oskKeysBottomDp = 35.6;
  static const double oskPortraitKeysDp =
      oskKeysTopDp + 4 * oskKeyHeightDp + 3 * oskRowGapDp + oskKeysBottomDp;
  static const double edgePanelKeysMaxHeight = 400.0;
  static const double edgePanelMaxHeight =
      edgePanelKeysMaxHeight + oskSuggestionStripHeight;
  static const double edgePanelOpenDistance = 86.0;
  static const double edgePanelDragDistance = edgePanelMaxHeight;
  static const double edgePanelScrollStripWidth = 18.0;
  static const double edgePanelScrollMultiplier = 1.15;

  /// Visual gutter between the outgoing and incoming windows during a
  /// horizontal app switch. The switch animation must travel `width + this`
  /// so the incoming window lands exactly centred.
  static const double appSwitchGap = 18.0;

  /// The phone's display cutout, which decides how tall the status bar is.
  /// DisplayCutoutHost sets it and rebuilds what is under it.
  static DisplayCutout cutout = DisplayCutout.standard;

  /// The status bar's height in dp, as Android draws it.
  static double statusBarDp(Size viewSize) =>
      cutout.height(landscape: viewSize.width > viewSize.height).toDouble();

  /// The strip a finger pulls the shade down from.
  static double statusBarHeight(Size viewSize) =>
      48.0 +
      math.max(0, statusBarDp(viewSize) - DisplayCutout.plain) *
          _androidDp(viewSize);

  /// As on an Android phone, the status bar shows in both orientations;
  /// apps that hide it (immersive mode) get the full height instead.
  static bool statusBarShown(Size viewSize) => true;

  /// The top of the view an app leaves to the status bar, as
  /// larksd gives Wayland apps and LarksDroid gives Android apps.
  static double appStatusInset(Size viewSize) => statusBarShown(viewSize)
      ? (statusBarDp(viewSize) * _androidDp(viewSize)).roundToDouble()
      : 0.0;

  /// The bottom of the view an app leaves to the gesture navigation bar:
  /// Android's navigation_bar_height, 24 dp.
  static double appNavigationInset(Size viewSize) =>
      (24 * _androidDp(viewSize)).roundToDouble();

  /// What an app leaves to the system bars.
  static EdgeInsets appInsets(Size viewSize) => EdgeInsets.only(
    top: appStatusInset(viewSize),
    bottom: appNavigationInset(viewSize),
  );

  /// Logical pixels per Android dp: the short side is 1216 px at 468 dpi.
  static double _androidDp(Size viewSize) {
    final side = viewSize.shortestSide;
    if (!side.isFinite || side <= 0) return 1;
    final dp = androidDp(side);
    return dp < 1 ? 1 : dp;
  }

  static const double quickSettingsPanelHeight = 488.0;
  static const double quickSettingsDragDistance = quickSettingsPanelHeight;

  /// ColorOS-style split shades occupy the complete output while their
  /// internal controls and notification list keep their own safe-area insets.
  static double quickSettingsPanelExtent(Size viewSize) =>
      viewSize.height.clamp(1.0, double.infinity).toDouble();

  static double quickSettingsDragScale(Size viewSize) =>
      quickSettingsDragDistance / quickSettingsPanelExtent(viewSize);

  /// Android's bottom gesture zone (navigation_bar_gesture_height, 32 dp)
  /// across the screen; Larks keeps its bottom-right corner for pulling the
  /// keyboard up.
  static double bottomGestureHeight(Size viewSize) => 32 * _androidDp(viewSize);

  /// Where a swipe works the navigation bar: the bottom edge but its
  /// keyboard corner.
  static Rect gestureRect(Size viewSize) {
    final height = bottomGestureHeight(viewSize).clamp(0.0, viewSize.height);
    final corner = edgePanelGestureWidth.clamp(0.0, viewSize.width);
    return Rect.fromLTWH(
      0,
      viewSize.height - height,
      viewSize.width - corner,
      height,
    );
  }

  /// The bottom-right corner that pulls the keyboard up.
  static Rect edgePanelGestureRect(Size viewSize) {
    final width = edgePanelGestureWidth.clamp(0.0, viewSize.width);
    final height = bottomGestureHeight(viewSize).clamp(0.0, viewSize.height);
    return Rect.fromLTWH(
      viewSize.width - width,
      viewSize.height - height,
      width,
      height,
    );
  }

  static double edgePanelHeight(Size viewSize) {
    if (viewSize.height <= 0.0) {
      return 0.0;
    }
    // Portrait: Gboard's key block. Landscape: 44% of the view. The
    // toolbar/suggestion strip adds to that.
    final double keys;
    if (viewSize.width > viewSize.height) {
      keys = (viewSize.height * 0.44).clamp(0.0, edgePanelKeysMaxHeight);
    } else {
      final dp = androidDp(viewSize.shortestSide);
      keys = (oskPortraitKeysDp * (dp < 1 ? 1 : dp)).clamp(
        0.0,
        edgePanelKeysMaxHeight,
      );
    }
    return (keys + oskSuggestionStripHeight)
        .clamp(0.0, viewSize.height)
        .toDouble();
  }

  static Rect edgePanelRect(Size viewSize, double progress) {
    final height = edgePanelHeight(viewSize) * progress.clamp(0.0, 1.0);
    return Rect.fromLTWH(0, viewSize.height - height, viewSize.width, height);
  }

  static Rect edgePanelScrollStripRect(Size viewSize) {
    final width = edgePanelScrollStripWidth.clamp(0.0, viewSize.width);
    final panelHeight = edgePanelHeight(viewSize);
    return Rect.fromLTWH(
      viewSize.width - width,
      0,
      width,
      (viewSize.height - panelHeight).clamp(0.0, viewSize.height).toDouble(),
    );
  }

  static List<Rect> softwareKeyboardRegions(
    Size viewSize, {
    required double progress,
    required bool scrollStripVisible,
  }) {
    final panel = edgePanelRect(viewSize, progress);
    return <Rect>[
      // The opening swipe belongs to the keyboard too: keep the current
      // editor focused before any part of the keyboard is on screen.
      if (!scrollStripVisible)
        edgePanelGestureRect(viewSize).intersect(Offset.zero & viewSize),
      if (panel.height > 0.0) panel,
      if (scrollStripVisible) edgePanelScrollStripRect(viewSize),
    ];
  }

  /// Width of the strip inside each side edge where the Back swipe starts.
  static const double backGestureEdgeWidth = 32.0;

  /// The Back strips stop above the bottom gesture area, as on Android.
  static const double backGestureBottomExclusion =
      gestureHitHeight + gestureBottomInset;

  /// The left and right Back strips, between the status bar and [bottom]:
  /// the bottom gesture area, or the keyboard's top edge while it is open.
  /// Maps Android's back sensitivity level (0..2) to an edge strip width in
  /// logical pixels (`config_backGestureInset` 30 dp × 0.6 / 1 / 1.33).
  static double backEdgeWidthForSensitivity(int level, double dp) =>
      switch (level) {
        0 => 18.0 * dp,
        2 => 40.0 * dp,
        _ => 30.0 * dp,
      };

  /// Maps Android's `back_gesture_height` level (0..3) to the fraction of
  /// usable edge height (from the bottom up) that accepts edge back swipes
  /// (`EdgeBackGestureHandler.updateEdgeHeightValue`: 0 full, 1 three-quarters,
  /// 2 half, 3 quarter).
  static double backHeightFractionForLevel(int level) => switch (level) {
    0 => 1.0,
    1 => 0.75,
    2 => 0.50,
    _ => 0.25,
  };

  static ({Rect left, Rect right}) backGestureRects(
    Size viewSize, {
    double? bottom,
    double? leftWidth,
    double? rightWidth,
    double heightFraction = 1.0,
  }) {
    final minTop = statusBarHeight(viewSize)
        .clamp(0.0, viewSize.height)
        .toDouble();
    final limit = viewSize.height - backGestureBottomExclusion;
    final bottomEdge = (bottom == null || bottom > limit ? limit : bottom)
        .clamp(minTop, viewSize.height)
        .toDouble();
    final usable = (bottomEdge - minTop).clamp(0.0, viewSize.height).toDouble();
    final fraction = heightFraction.clamp(0.25, 1.0);
    final top = (bottomEdge - usable * fraction)
        .clamp(minTop, bottomEdge)
        .toDouble();
    final lw = (leftWidth ?? backGestureEdgeWidth)
        .clamp(0.0, viewSize.width / 2)
        .toDouble();
    final rw = (rightWidth ?? backGestureEdgeWidth)
        .clamp(0.0, viewSize.width / 2)
        .toDouble();
    return (
      left: Rect.fromLTRB(0, top, lw, bottomEdge),
      right: Rect.fromLTRB(
        viewSize.width - rw,
        top,
        viewSize.width,
        bottomEdge,
      ),
    );
  }

  /// Where a system overlay of `surface`'s size sits on a phone: centred
  /// across, and down the space between the status bar and the keyboard as
  /// far as it is open.
  static Rect systemOverlayRect(
    Size viewSize,
    Size surface,
    double keyboardProgress,
  ) {
    final bottom = edgePanelRect(viewSize, keyboardProgress).top;
    final top = statusBarHeight(viewSize).clamp(0.0, bottom).toDouble();
    return Rect.fromLTWH(
      (viewSize.width - surface.width) / 2.0,
      (top + (bottom - top - surface.height) / 2.0)
          .clamp(0.0, double.infinity)
          .toDouble(),
      surface.width,
      surface.height,
    );
  }

  static Rect statusRect(Size viewSize) {
    return Rect.fromLTWH(
      0,
      0,
      viewSize.width,
      statusBarHeight(viewSize).clamp(0.0, viewSize.height),
    );
  }
}
