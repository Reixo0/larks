import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/tokens.dart';

import '../../core/motion/android_motion.dart';
import '../home_grid_geometry.dart';
import '../launcher_profile.dart';
import 'home_item_icon.dart';
import 'home_notification_dots.dart';

/// An app or folder as home shows it: its icon over its name.
class HomeAppTile extends StatelessWidget {
  const HomeAppTile({
    super.key,
    required this.item,
    this.merging = false,
    this.iconHidden = false,
    this.hiddenFolderAppId,
  });

  final HomeGridItem item;

  /// A dragged app rests on this one: a folder plate grows behind it.
  final bool merging;

  /// A window transition draws the icon in its place; the name stays.
  final bool iconHidden;

  /// An app currently dragged out of this folder, omitted from its 2×2 preview.
  final String? hiddenFolderAppId;

  static String nameOf(BuildContext context, HomeGridItem item) =>
      item.folderName ??
      item.localApp?.titleFor(context) ??
      item.app?.name ??
      '';

  /// Launcher3's workspace text shadows (DoubleShadowBubbleTextView: an
  /// ambient #40000000 and a key #89000000 shadow).
  static const List<Shadow> labelShadows = [
    Shadow(color: Color(0x40000000), blurRadius: 4),
    Shadow(color: Color(0x89000000), blurRadius: 1.5, offset: Offset(0, 0.7)),
  ];

  /// Lawnchair's home label: 13 sp (iconTextSize) at 1.4625 logical px per
  /// dp, regular weight, one line.
  static TextStyle get labelStyle => TextStyle(
    color: LauncherProfile.current.textColor,
    fontSize: 19 * LauncherProfile.current.labelSizeFactor,
    height: 1.06,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    shadows: LauncherProfile.current.shadows(labelShadows),
  );

  @override
  Widget build(BuildContext context) {
    final name = nameOf(context, item);
    return Semantics(
      button: true,
      label: item.isFolder
          ? context.l10n.homeFolderApps(name, item.folderApps.length)
          : name,
      excludeSemantics: true,
      // A larger name does not fit under its icon in a cell.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: LayoutBuilder(
          builder: (context, constraints) => Padding(
            padding: EdgeInsets.only(
              top: constraints.hasBoundedHeight
                  ? HomeTileMetrics.contentTop(constraints.maxHeight)
                  : 0,
            ),
            child: _content(name, _gapIn(context, constraints.maxHeight)),
          ),
        ),
      ),
    );
  }

  /// The space over the label, less where the cell is too short for all of
  /// it, as Launcher3 takes from the drawable padding first.
  static double _gapIn(BuildContext context, double cellHeight) {
    if (!cellHeight.isFinite) return HomeTileMetrics.labelGap;
    final style = labelStyle;
    final label =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    return (cellHeight -
            HomeTileMetrics.contentTop(cellHeight) -
            HomeTileMetrics.iconBox -
            label.ceilToDouble())
        .clamp(0.0, HomeTileMetrics.labelGap);
  }

  Widget _content(String name, double gap) {
    return Column(
      children: [
        SizedBox.square(
          dimension: HomeTileMetrics.iconBox,
          child: Stack(
            alignment: Alignment.center,
            // A counted dot reaches over the box.
            clipBehavior: Clip.none,
            children: [
              if (item.isApp) _MergePlate(visible: merging),
              if (!iconHidden)
                SizedBox.square(
                  dimension: HomeTileMetrics.icon,
                  child: AnimatedScale(
                    // PreviewBackground.animateToAccept: 100 ms, no overshoot.
                    scale: merging && item.isFolder ? 1.1 : 1,
                    duration: androidDuration(100),
                    curve: AndroidInterpolators.decelerate,
                    child: HomeItemIcon(
                      item: item,
                      hiddenFolderAppId: hiddenFolderAppId,
                    ),
                  ),
                ),
              if (!iconHidden)
                HomeNotificationDot(item: item, stack: HomeTileMetrics.iconBox),
            ],
          ),
        ),
        SizedBox(height: gap),
        Builder(
          builder: (context) {
            // Only an open folder fades its labels in.
            final fadeListenable = HomeLabelFade.of(context);
            final profile = LauncherProfile.current;
            final folder = fadeListenable != null;
            if (!(folder ? profile.folder.showLabels : profile.showLabels)) {
              return const SizedBox.shrink();
            }
            if (fadeListenable == null) {
              return Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: labelStyle,
              );
            }
            return ValueListenableBuilder<double>(
              valueListenable: fadeListenable,
              builder: (context, fade, _) {
                final alpha = fade.clamp(0.0, 1.0);
                final base = labelStyle.copyWith(
                  // On the folder's own card, whatever home writes in.
                  color: ShellMediaColors.lightForeground,
                  shadows: labelShadows,
                  fontSize: 19 * profile.folder.labelSizeFactor,
                );
                final style = alpha >= 1
                    ? base
                    : base.copyWith(
                        color: base.color?.withValues(
                          alpha: (base.color?.a ?? 1.0) * alpha,
                        ),
                        shadows: [
                          for (final s in labelShadows)
                            Shadow(
                              color: s.color.withValues(
                                alpha: s.color.a * alpha,
                              ),
                              blurRadius: s.blurRadius,
                              offset: s.offset,
                            ),
                        ],
                      );
                return Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: style,
                );
              },
            );
          },
        ),
      ],
    );
  }
}

/// The folder plate that grows behind an app a dragged app rests on.
class _MergePlate extends StatelessWidget {
  const _MergePlate({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: androidDuration(100),
      curve: AndroidInterpolators.decelerate,
      child: AnimatedScale(
        scale: visible ? 1 : 0.86,
        // PreviewBackground.animateToAccept: ACCEPT_SCALE_FACTOR 1.20 over
        // 100 ms (CONSUMPTION_ANIMATION_DURATION), no overshoot.
        duration: androidDuration(100),
        curve: AndroidInterpolators.decelerate,
        child: SizedBox.square(
          dimension: HomeTileMetrics.icon * 1.20,
          child: const HomeFolderPlate(),
        ),
      ),
    );
  }
}

/// The opacity of the labels of the tiles under it, as an opening folder
/// fades its apps' names in (BubbleTextView.createTextAlphaAnimator). Driven
/// via [ValueListenable] so tiles don't rebuild or allocate `saveLayer`s.
class HomeLabelFade extends InheritedWidget {
  const HomeLabelFade({super.key, required this.opacity, required super.child});

  final ValueListenable<double> opacity;

  static ValueListenable<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeLabelFade>()?.opacity;

  @override
  bool updateShouldNotify(HomeLabelFade oldWidget) =>
      oldWidget.opacity != opacity;
}
