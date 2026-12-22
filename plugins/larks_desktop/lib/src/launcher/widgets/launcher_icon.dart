import 'package:flutter/material.dart';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/rendering.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../launcher_profile.dart';
import 'launcher_icon_shape.dart';

/// An application's home icon at the size its parent gives it: the desktop
/// icon file, or a local application's glyph in the accent color.
///
/// Every place that draws an app as an icon uses this, so a transition that
/// starts or ends on a home icon draws exactly the same pixels.
class LauncherIcon extends StatelessWidget {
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

  /// Icons that already are a circle filling their image: LarksDroid's
  /// Android icons, masked by AdaptiveIconDrawable, and Larks's own apps'.
  bool get _adaptive {
    final path = iconPath;
    if (path == null) return false;
    final name = path.split('/').last;
    return name.startsWith('larksdroid-') || name.startsWith('org.larks.');
  }

  @override
  Widget build(BuildContext context) {
    final glyph = icon;
    if (glyph == null) {
      // Lawnchair's system shape on a Pixel is a circle.
      final path = iconPath;
      if (_adaptive) return ClipOval(child: AppIconImage(iconPath: path));
      // Lawnchair's "Auto-adapt icons" (prefs_wrapAdaptive).
      if (LauncherProfile.current.wrapIcons || path == null) {
        return _LegacyWrap(child: AppIconImage(iconPath: path));
      }
      return LauncherUnwrappedIcon(iconPath: path);
    }
    final symbol = ExcludeSemantics(
      child: _LegacyWrap(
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
  const _LegacyWrap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xffffffff),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: LauncherIcon.legacyFraction,
          heightFactor: LauncherIcon.legacyFraction,
          child: child,
        ),
      ),
    );
  }
}
