import 'package:flutter/material.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../core/shell_plugin_services.dart' show ShellApplicationIcon;
import 'desktop_workspace.dart';
import 'retained_animated_positioned.dart';

/// How the overview of freely placed windows opens and closes.
abstract final class DesktopOverviewMotion {
  static const Duration open = Duration(milliseconds: 300);
  static const Curve curve = Cubic(0.4, 0.15, 0.5, 1);
  static const Duration leave = Duration(milliseconds: 150);

  /// The wallpaper frosts over once the windows are well on their way.
  static const Curve scrim = Interval(0.35, 1);
}

/// The frosted wallpaper behind the windows of the overview, and the button
/// that closes them all.
class DesktopOverviewChrome extends StatefulWidget {
  const DesktopOverviewChrome({
    super.key,
    required this.overview,
    required this.desks,
    required this.onCloseAll,
  });

  /// Null while no overview of freely placed windows is open.
  final DesktopOverviewState? overview;

  /// The desks at the top, over the whole scene.
  final Widget Function(DesktopOverviewState overview) desks;
  final VoidCallback onCloseAll;

  @override
  State<DesktopOverviewChrome> createState() => _DesktopOverviewChromeState();
}

class _DesktopOverviewChromeState extends State<DesktopOverviewChrome> {
  Rect? _monitor;
  DesktopOverviewState? _shown;

  @override
  Widget build(BuildContext context) {
    final overview = widget.overview;
    final monitor = _monitor = overview?.backgroundBounds ?? _monitor;
    if (monitor == null) return const SizedBox.shrink();
    final open = overview != null;
    final shown = _shown = overview ?? _shown!;
    final colors = context.shellColors;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : open
        ? DesktopOverviewMotion.open
        : DesktopOverviewMotion.leave;
    return Stack(
      children: [
        Positioned.fromRect(
          rect: monitor,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: duration,
              curve: open ? DesktopOverviewMotion.scrim : Curves.linear,
              child: ColoredBox(
                color: colors.windowFrameSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !open,
            child: AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: duration,
              child: widget.desks(shown),
            ),
          ),
        ),
        Positioned(
          left: monitor.right - 16 - 200,
          top: monitor.top + 56,
          width: 200,
          height: 48,
          child: IgnorePointer(
            ignoring: !open || overview.frames.isEmpty,
            child: AnimatedOpacity(
              opacity: open && overview.frames.isNotEmpty ? 1 : 0,
              duration: duration,
              child: Align(
                alignment: Alignment.centerRight,
                child: Material(
                  color: Color.alphaBlend(
                    colors.textPrimary.withValues(alpha: 0.16),
                    colors.windowFrameSurface.withValues(alpha: 1),
                  ).withValues(alpha: 0.85),
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.onCloseAll,
                    mouseCursor: ShellMouseCursors.link,
                    child: SizedBox(
                      height: 48,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 17),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            context.l10n.overviewClearAll,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The app's icon on the lower edge of a window in the overview.
class DesktopOverviewBadge extends StatelessWidget {
  const DesktopOverviewBadge({
    super.key,
    required this.appId,
    required this.shown,
  });

  static const double size = 38;

  final String appId;
  final bool shown;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: -size / 2,
    height: size,
    child: IgnorePointer(
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : shown
            ? DesktopOverviewMotion.open
            : const Duration(milliseconds: 100),
        child: Center(
          child: Unstretched(
            child: SizedBox.square(
              dimension: size,
              child: ShellApplicationIcon(appId: appId),
            ),
          ),
        ),
      ),
    ),
  );
}
