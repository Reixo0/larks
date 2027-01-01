import 'package:flutter/material.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:larks_flutter_sdk/settings.dart' show minimumWorkspaceCount;
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../core/shell_plugin_services.dart' show ShellApplicationIcon;
import 'desk_strip_math.dart';
import 'desktop_overview_preview_interaction.dart' show overviewDragPointer;
import 'desktop_workspace.dart';

/// Where the desks sit at the top of the overview of freely placed windows.
abstract final class DeskStripLayout {
  static const double top = 24;

  /// What the windows below leave free for the desks.
  static const double reserved = 48;

  static double shrink(double y, {required Rect area, required Rect window}) =>
      deskStripShrink(
        y - area.top - top - deskStripHeight,
        windowHeight: window.height,
      );

  /// The desks of [monitor] and, last, the button that adds one, when there
  /// can be another. [area] is what the taskbars leave of the monitor.
  static List<Rect> arrange({
    required Rect monitor,
    required Rect area,
    required int count,
  }) => [
    for (final (index, place) in _places(monitor, count).indexed)
      Rect.fromLTWH(
        place.left,
        area.top + top + (index < count ? 0 : deskStripHeight / 4),
        place.width,
        index < count ? deskStripHeight : deskStripHeight / 2,
      ),
  ];

  /// The desk under [point], counted from 1.
  static int? deskAt(
    Offset point, {
    required Rect monitor,
    required Rect area,
    required int count,
  }) {
    final y = point.dy - area.top - top;
    return y < -top || y > deskStripHeight + deskStripGap
        ? null
        : deskStripAt(point.dx, _places(monitor, count).take(count).toList());
  }

  static List<({double left, double width})> _places(Rect monitor, int count) =>
      deskStripPlaces(
        monitorLeft: monitor.left,
        monitorWidth: monitor.width,
        monitorHeight: monitor.height,
        count: count,
      );
}

/// Every desk as a small picture of its windows; a click goes there, and a
/// window dropped on one moves there.
class DesktopDeskStrip extends StatelessWidget {
  const DesktopDeskStrip({
    super.key,
    required this.desktop,
    required this.monitorId,
    required this.monitor,
    required this.area,
    required this.appIds,
    required this.onSelect,
    required this.onAdd,
    required this.onRemove,
  });

  final DesktopWorkspaceState desktop;
  final int monitorId;
  final Rect monitor;
  final Rect area;
  final Map<int, String> appIds;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final count = desktop.workspacesEnabled ? desktop.workspaceCount : 1;
    final rects = DeskStripLayout.arrange(
      monitor: monitor,
      area: area,
      count: count,
    );
    final dragged =
        desktop.placements.values.any((placement) => placement.dragging)
        ? overviewDragPointer
        : null;
    final target = dragged == null
        ? null
        : DeskStripLayout.deskAt(
            dragged,
            monitor: monitor,
            area: area,
            count: count,
          );
    return Stack(
      children: [
        for (var desk = 1; desk <= count; desk++)
          Positioned.fromRect(
            rect: rects[desk - 1],
            child: _Desk(
              key: ValueKey(desk),
              number: desk,
              monitor: monitor,
              active: desktop.activeWorkspaceFor(monitorId) == desk,
              target: target == desk,
              windows: [
                for (final placement in desktop.placements.values)
                  if (!placement.minimized &&
                      placement.monitorId == monitorId &&
                      (placement.workspaceId == desk ||
                          (count == 1 && placement.workspaceId < 1)))
                    (
                      frame: placement.frame,
                      z: placement.z,
                      appId: appIds[placement.objectId] ?? '',
                    ),
              ]..sort((a, b) => a.z.compareTo(b.z)),
              onSelect: () => onSelect(desk),
              onRemove: count > minimumWorkspaceCount
                  ? () => onRemove(desk)
                  : null,
            ),
          ),
        if (rects.length > count)
          Positioned.fromRect(
            rect: rects.last,
            child: Tooltip(
              message: context.l10n.deskAdd,
              waitDuration: const Duration(milliseconds: 600),
              child: Material(
                color: _plate(context),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  mouseCursor: ShellMouseCursors.link,
                  onTap: onAdd,
                  child: Icon(
                    Icons.add_rounded,
                    size: 22,
                    color: context.shellColors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Color _plate(BuildContext context) => Color.alphaBlend(
  context.shellColors.textPrimary.withValues(alpha: 0.16),
  context.shellColors.windowFrameSurface.withValues(alpha: 1),
).withValues(alpha: 0.85);

class _Desk extends StatefulWidget {
  const _Desk({
    super.key,
    required this.number,
    required this.monitor,
    required this.active,
    required this.target,
    required this.windows,
    required this.onSelect,
    required this.onRemove,
  });

  final int number;
  final Rect monitor;
  final bool active;

  /// A dragged window is over it.
  final bool target;
  final List<({Rect frame, int z, String appId})> windows;
  final VoidCallback onSelect;
  final VoidCallback? onRemove;

  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk> {
  bool _hovered = false;

  Rect _miniature(Rect frame, Size size) {
    final monitor = widget.monitor;
    final seen = frame.intersect(monitor);
    if (seen.isEmpty) return Rect.zero;
    final x = size.width / monitor.width, y = size.height / monitor.height;
    return Rect.fromLTRB(
      (seen.left - monitor.left) * x,
      (seen.top - monitor.top) * y,
      (seen.right - monitor.left) * x,
      (seen.bottom - monitor.top) * y,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final accent = context.shellTheme.accent;
    final radius = BorderRadius.circular(12);
    return MouseRegion(
      cursor: ShellMouseCursors.link,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        button: true,
        selected: widget.active,
        label: context.l10n.deskNumber(widget.number),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onSelect,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: BoxDecoration(
                  color: widget.target
                      ? Color.alphaBlend(
                          accent.withValues(alpha: 0.35),
                          _plate(context),
                        )
                      : _plate(context),
                  borderRadius: radius,
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: widget.active || widget.target
                        ? accent
                        : colors.textPrimary.withValues(
                            alpha: _hovered ? 0.4 : 0,
                          ),
                    width: 2,
                  ),
                ),
              ),
              if (widget.windows.isEmpty)
                Center(
                  child: Text(
                    '${widget.number}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
                  ),
                )
              else
                ClipRRect(
                  borderRadius: radius,
                  child: LayoutBuilder(
                    builder: (context, constraints) => Stack(
                      children: [
                        for (final window in widget.windows)
                          Positioned.fromRect(
                            rect: _miniature(window.frame, constraints.biggest),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh.withValues(
                                  alpha: 1,
                                ),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: colors.hairline),
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 24,
                                    maxHeight: 24,
                                  ),
                                  child: ShellApplicationIcon(
                                    appId: window.appId,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (_hovered && widget.onRemove != null)
                Positioned(
                  top: 5,
                  right: 5,
                  width: 22,
                  height: 22,
                  child: Tooltip(
                    message: context.l10n.deskRemove,
                    waitDuration: const Duration(milliseconds: 600),
                    child: Material(
                      color: colors.windowFrameSurface.withValues(alpha: 1),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        mouseCursor: ShellMouseCursors.link,
                        onTap: widget.onRemove,
                        child: Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
