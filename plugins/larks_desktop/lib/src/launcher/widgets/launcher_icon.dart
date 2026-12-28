import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/rendering.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../icon_look.dart';
import '../icon_shape.dart';
import '../launcher_profile.dart';
import 'launcher_icon_shape.dart';

/// An application's home icon at the size its parent gives it: the desktop
/// icon file, or a local application's glyph in the accent color.
///
/// Every place that draws an app as an icon uses this, so a transition that
/// starts or ends on a home icon draws exactly the same pixels.
class LauncherIcon extends ConsumerWidget {
  const LauncherIcon({
    super.key,
    this.iconPath,
    this.icon,
    this.rasterize = false,
  });

  LauncherIcon.of(HomeGridItem item, {Key? key, bool rasterize = false})
    : this(
        key: key,
        iconPath: item.app?.iconPath,
        icon: item.localApp?.icon,
        rasterize: rasterize,
      );

  final String? iconPath;
  final IconData? icon;

  /// Draws a glyph icon from an image while it scales: a font glyph drawn at
  /// every animated size would be rasterized again for each.
  final bool rasterize;

  /// A glyph fills this share of the icon box, as in the 85 px home icon.
  /// An icon with no adaptive version (a Linux app's, a shell app's glyph),
  /// as Lawnchair wraps it (BaseIconFactory.wrapToAdaptiveIcon with
  /// prefs_wrapAdaptive on): a white circle (wrapper background at the
  /// default lightness 1), the icon scaled by LEGACY_ICON_SCALE (0.7 of the
  /// icon) and IconNormalizer's fit for a full square (~0.85), over the 0.92
  /// the circle takes of the icon.
  static const double legacyFraction = 0.7 * 0.85 / 0.92;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(iconLookProvider);
    final glyph = icon;
    if (glyph == null) {
      final path = iconPath;
      if (path == null) {
        return _LegacyWrap(
          shape: look.shape,
          child: const AppIconImage(iconPath: null),
        );
      }
      final art = look.of(path);
      final image = AppIconImage(
        key: art.version == null ? null : ValueKey(art.version),
        iconPath: art.path,
      );
      return switch (art.kind) {
        IconKind.whole => ShapedIcon(shape: look.shape, child: image),
        // The white disc of Larks's own icons runs on to the shape's edge.
        IconKind.disc when !look.shape.isCircle => ShapedIcon(
          shape: look.shape,
          child: ColoredBox(color: const Color(0xffffffff), child: image),
        ),
        IconKind.disc => ShapedIcon(shape: look.shape, child: image),
        IconKind.cut => image,
        // Lawnchair's "Auto-adapt icons" (prefs_wrapAdaptive).
        IconKind.own when LauncherProfile.current.wrapIcons => _LegacyWrap(
          shape: look.shape,
          child: image,
        ),
        IconKind.own ||
        IconKind.packed => LauncherUnwrappedIcon(iconPath: art.path),
      };
    }
    final symbol = ExcludeSemantics(
      child: _LegacyWrap(
        shape: look.shape,
        child: LayoutBuilder(
          builder: (context, constraints) => Icon(
            glyph,
            size: constraints.biggest.shortestSide,
            color: ShellTheme.of(context).accentPalette.primary,
          ),
        ),
      ),
    );
    if (!rasterize) return symbol;
    return SnapshotWidget(
      controller: _alwaysSnapshot,
      mode: SnapshotMode.permissive,
      child: symbol,
    );
  }
}

final _alwaysSnapshot = SnapshotController(allowSnapshotting: true);

class _LegacyWrap extends StatelessWidget {
  const _LegacyWrap({required this.shape, required this.child});

  final IconShape shape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShapedIcon(
      shape: shape,
      child: ColoredBox(
        color: const Color(0xffffffff),
        child: Center(
          child: FractionallySizedBox(
            widthFactor: LauncherIcon.legacyFraction,
            heightFactor: LauncherIcon.legacyFraction,
            child: child,
          ),
        ),
      ),
    );
  }
}
