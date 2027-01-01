import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/launcher.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/popups.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:larks_flutter_sdk/services.dart' show FolderApplication;
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../core/output/phone_desk.dart';
import '../core/shell_plugin_services.dart' show ShellApplicationIcon;

/// One row of a [showDesktopMenu].
@immutable
class DesktopMenuItem {
  const DesktopMenuItem({
    required this.icon,
    required this.label,
    required this.onSelected,
  });

  final IconData icon;
  final String label;

  /// Runs as the menu closes.
  final VoidCallback onSelected;
}

abstract final class _Metrics {
  static const double width = 216;
  static const double row = 52;
  static const double radius = 20;
  static const double gap = 2;
  static const double tail = 9;
  static const double tailWidth = 14;

  /// From the menu's side to its tail: over the icons of its rows.
  static const double lead = 26;
  static const double margin = 8;
}

/// Opens a menu above [anchor] (scene coordinates), or below it where the
/// monitor leaves no room, with a small tail that points at it. Every list in
/// [groups] is a card of its own; [header] is a row of icons on the first.
void showDesktopMenu(
  WidgetRef ref, {
  required Rect anchor,
  required List<List<DesktopMenuItem>> groups,
  List<DesktopMenuItem> header = const [],
}) {
  final shown = [
    for (final group in groups)
      if (group.isNotEmpty) group,
  ];
  if (shown.isEmpty) return;
  final outputs = ref.read(deskDisplayLayoutProvider)?.outputs;
  final bounds = outputs
      ?.where((output) => output.logicalRect.contains(anchor.center))
      .firstOrNull
      ?.logicalRect;
  ref
      .read(shellPopupControllerProvider.notifier)
      .show(
        keyName: 'desktop-menu',
        debugLabel: 'Desktop menu',
        barrierColor: Colors.transparent,
        transitionDuration: ArrowMotion.opening,
        closeDuration: ArrowMotion.closing,
        ownMotion: true,
        builder: (context, handle) => _DesktopMenu(
          anchor: anchor,
          bounds: bounds,
          groups: shown,
          header: header,
          onClose: handle.close,
        ),
      );
}

class _DesktopMenu extends StatelessWidget {
  const _DesktopMenu({
    required this.anchor,
    required this.bounds,
    required this.groups,
    required this.header,
    required this.onClose,
  });

  final Rect anchor;
  final Rect? bounds;
  final List<List<DesktopMenuItem>> groups;
  final List<DesktopMenuItem> header;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final within = (bounds ?? Offset.zero & constraints.biggest).deflate(
        _Metrics.margin,
      );
      final height =
          groups.fold(0.0, (sum, group) => sum + group.length * _Metrics.row) +
          (groups.length - 1) * _Metrics.gap +
          (header.isEmpty ? 0 : _Metrics.row + 1);
      final above = anchor.top - _Metrics.tail - height >= within.top;
      // Its tail points at the middle of the anchor from near one side.
      final x = anchor.center.dx;
      final left =
          (x - _Metrics.lead + _Metrics.width <= within.right
                  ? x - _Metrics.lead
                  : x + _Metrics.lead - _Metrics.width)
              .clamp(within.left, within.right - _Metrics.width);
      final top = above
          ? anchor.top - _Metrics.tail - height
          : (anchor.bottom + _Metrics.tail).clamp(
              within.top,
              (within.bottom - height).clamp(within.top, double.infinity),
            );
      final color = context.shellColors.surfaceContainerHighest;
      final tail = (x - left).clamp(
        _Metrics.lead,
        _Metrics.width - _Metrics.lead,
      );
      final motion = ShellPopupMotion.of(context);
      return Stack(
        children: [
          Positioned(
            left: left + tail - _Metrics.tailWidth / 2,
            top: above ? top + height - 1 : top - _Metrics.tail + 1,
            child: ArrowMotion(
              animation: motion,
              child: CustomPaint(
                size: const Size(_Metrics.tailWidth, _Metrics.tail),
                painter: DesktopMenuTail(color: color, down: above),
              ),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: _Metrics.width,
            child: ArrowMotion(
              animation: motion,
              from: Offset(tail, above ? height : 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (index, group) in groups.indexed) ...[
                    if (index > 0) const SizedBox(height: _Metrics.gap),
                    _MenuCard(
                      color: color,
                      items: group,
                      header: index == 0 ? header : const [],
                      onClose: onClose,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Opens a folder of the taskbar over [anchor].
void showDesktopFolder(
  WidgetRef ref, {
  required Rect anchor,
  required List<FolderApplication> apps,
  String? title,
}) {
  final bounds = ref
      .read(deskDisplayLayoutProvider)
      ?.outputs
      .where((output) => output.logicalRect.contains(anchor.center))
      .firstOrNull
      ?.logicalRect;
  ref
      .read(shellPopupControllerProvider.notifier)
      .show(
        // The bar stays while it is open, as for a menu.
        keyName: 'desktop-menu',
        debugLabel: 'Desktop folder',
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 150),
        builder: (context, handle) => _FolderCard(
          anchor: anchor,
          bounds: bounds,
          apps: apps,
          title: title,
          onClose: handle.close,
        ),
      );
}

class _FolderCard extends StatelessWidget {
  const _FolderCard({
    required this.anchor,
    required this.bounds,
    required this.apps,
    required this.title,
    required this.onClose,
  });

  static const double _header = 36;
  static const double _cell = 92;
  static const double _padding = 12;

  final Rect anchor;
  final Rect? bounds;
  final List<FolderApplication> apps;

  /// A folder of the desktop has one, and may be empty.
  final String? title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final within = (bounds ?? Offset.zero & constraints.biggest).deflate(
        _Metrics.margin,
      );
      final title = this.title;
      final columns = apps.length.clamp(title == null ? 1 : 3, 4);
      final width = columns * _cell + _padding * 2;
      final height =
          math.max(1, (apps.length / columns).ceil()) * _cell +
          _padding * 2 +
          (title == null ? 0 : _header);
      final above = anchor.top - _Metrics.tail - height >= within.top;
      return Stack(
        children: [
          Positioned(
            left: (anchor.center.dx - width / 2).clamp(
              within.left,
              (within.right - width).clamp(within.left, double.infinity),
            ),
            top: above
                ? anchor.top - _Metrics.tail - height
                : anchor.bottom + _Metrics.tail,
            width: width,
            height: height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.shellColors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(_Metrics.radius),
                boxShadow: [
                  BoxShadow(
                    color: context.shellColors.shadowSoft,
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(_padding),
                child: Column(
                  children: [
                    if (title != null)
                      SizedBox(
                        height: _header,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.shellTheme.text.base.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: context.shellColors.textPrimary,
                          ),
                        ),
                      ),
                    if (apps.isEmpty)
                      Expanded(
                        child: Center(
                          child: Text(
                            context.l10n.deskFolderEmpty,
                            textAlign: TextAlign.center,
                            style: context.shellTheme.text.base.copyWith(
                              fontSize: 13,
                              color: context.shellColors.textSecondary,
                            ),
                          ),
                        ),
                      )
                    else
                      Wrap(
                        children: [
                          for (final app in apps)
                            _FolderApp(app: app, size: _cell, onClose: onClose),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _FolderApp extends StatefulWidget {
  const _FolderApp({
    required this.app,
    required this.size,
    required this.onClose,
  });
  final FolderApplication app;
  final double size;
  final VoidCallback onClose;

  @override
  State<_FolderApp> createState() => _FolderAppState();
}

class _FolderAppState extends State<_FolderApp> {
  bool _hovered = false;

  void _menu() {
    final box = context.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    widget.onClose();
    widget.app.onMenu(anchor);
  }

  @override
  Widget build(BuildContext context) {
    final color = context.shellColors.textPrimary;
    return Semantics(
      button: true,
      label: widget.app.name,
      child: MouseRegion(
        cursor: ShellMouseCursors.link,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            widget.onClose();
            widget.app.onOpen();
          },
          onSecondaryTap: _menu,
          onLongPress: _menu,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: color.withValues(alpha: _hovered ? 0.08 : 0),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox.square(
                  dimension: 44,
                  child: ShellApplicationIcon(appId: widget.app.appId),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    widget.app.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.shellTheme.text.base.copyWith(
                      fontSize: 12,
                      fontWeight: widget.app.running
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.color,
    required this.items,
    required this.header,
    required this.onClose,
  });

  final Color color;
  final List<DesktopMenuItem> items;
  final List<DesktopMenuItem> header;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(_Metrics.radius),
      boxShadow: [
        BoxShadow(
          color: context.shellColors.shadowSoft,
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(_Metrics.radius),
      child: Column(
        children: [
          if (header.isNotEmpty) ...[
            SizedBox(
              height: _Metrics.row,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final item in header)
                      IconButton(
                        icon: Icon(item.icon, size: 24),
                        color: context.shellColors.textPrimary,
                        tooltip: null,
                        mouseCursor: ShellMouseCursors.link,
                        onPressed: () {
                          onClose();
                          item.onSelected();
                        },
                      ),
                  ],
                ),
              ),
            ),
            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(horizontal: 18),
              color: context.shellColors.textPrimary.withValues(alpha: 0.24),
            ),
          ],
          for (final item in items) _MenuRow(item: item, onClose: onClose),
        ],
      ),
    ),
  );
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({required this.item, required this.onClose});
  final DesktopMenuItem item;
  final VoidCallback onClose;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _hovered = false;

  void _select() {
    widget.onClose();
    widget.item.onSelected();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.shellColors.textPrimary;
    return Semantics(
      button: true,
      child: FocusableActionDetector(
        mouseCursor: ShellMouseCursors.link,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _hovered = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _select(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _select,
          child: Container(
            height: _Metrics.row,
            color: color.withValues(alpha: _hovered ? 0.08 : 0),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(widget.item.icon, size: 24, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.shellTheme.text.base.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Android's movement of a menu with an arrow (Launcher3 `ArrowPopup`): it
/// grows from the arrow's tip, a little too far, and settles; closing it
/// shrinks back and fades at the end. The arrow itself only fades.
class ArrowMotion extends StatelessWidget {
  const ArrowMotion({
    super.key,
    required this.animation,
    required this.child,
    this.from,
  });

  static const Duration opening = Duration(milliseconds: 400);
  static const Duration closing = Duration(milliseconds: 233);

  final Animation<double> animation;

  /// Where it grows from; it only fades without.
  final Offset? from;
  final Widget child;

  static double _part(double ms, double start, double length) =>
      ((ms - start) / length).clamp(0.0, 1.0);

  static ({double scale, double opacity}) at(
    double value, {
    required bool closes,
  }) {
    if (closes) {
      final ms = (1 - value) * closing.inMilliseconds;
      return (
        scale:
            1 -
            0.5 * const Cubic(0.3, 0, 0.8, 0.15).transform(_part(ms, 0, 233)),
        opacity: 1 - _part(ms, 150, 83),
      );
    }
    final ms = value * opening.inMilliseconds;
    return (
      scale: ms < 200
          ? 0.5 +
                0.52 *
                    const Cubic(0.05, 0.7, 0.1, 1).transform(_part(ms, 0, 200))
          : 1.02 -
                0.02 *
                    const Cubic(0.3, 0, 0.33, 1).transform(_part(ms, 200, 200)),
      opacity: _part(ms, 0, 83),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final now = at(
        animation.value,
        closes: animation.status == AnimationStatus.reverse,
      );
      final from = this.from;
      final faded = Opacity(opacity: now.opacity, child: child);
      return from == null
          ? faded
          : Transform.scale(
              scale: now.scale,
              origin: from,
              alignment: Alignment.topLeft,
              child: faded,
            );
    },
    child: child,
  );
}

class DesktopMenuTail extends CustomPainter {
  const DesktopMenuTail({required this.color, required this.down});
  final Color color;
  final bool down;

  @override
  void paint(Canvas canvas, Size size) {
    final base = down ? 0.0 : size.height;
    final tip = down ? size.height : 0.0;
    canvas.drawPath(
      Path()
        ..moveTo(0, base)
        ..lineTo(size.width / 2 - 2, tip + (down ? -2 : 2))
        ..quadraticBezierTo(
          size.width / 2,
          tip,
          size.width / 2 + 2,
          tip + (down ? -2 : 2),
        )
        ..lineTo(size.width, base)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(DesktopMenuTail oldDelegate) =>
      oldDelegate.color != color || oldDelegate.down != down;
}

/// How the desktop's launcher lists the applications, and its folders; kept in
/// `~/.config/larks/launcher.json`.
final desktopLauncherViewProvider =
    NotifierProvider<DesktopLauncherView, DesktopLauncherPrefs>(
      DesktopLauncherView.new,
    );

typedef DesktopLauncherPrefs = ({
  LauncherView view,
  List<LauncherFolder> folders,
});

class DesktopLauncherView extends Notifier<DesktopLauncherPrefs> {
  File? _file() {
    final home = Platform.environment['HOME'];
    return home == null ? null : File('$home/.config/larks/launcher.json');
  }

  @override
  DesktopLauncherPrefs build() {
    try {
      final data = jsonDecode(_file()!.readAsStringSync()) as Map;
      return (
        view: LauncherView.values.asNameMap()[data['view']] ?? LauncherView.all,
        folders: [
          if (data['folders'] case final List folders)
            for (final folder in folders)
              if (folder case {
                'name': final String name,
                'apps': final List apps,
              })
                (name: name, apps: apps.whereType<String>().toList()),
        ],
      );
    } on Object {
      return (view: LauncherView.all, folders: const []);
    }
  }

  void set(LauncherView view) {
    if (view == state.view) return;
    state = (view: view, folders: state.folders);
    unawaited(_save(state));
  }

  void setFolders(List<LauncherFolder> folders) {
    state = (view: state.view, folders: folders);
    unawaited(_save(state));
  }

  Future<void> _save(DesktopLauncherPrefs prefs) async {
    try {
      final file = _file()!;
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'view': prefs.view.name,
          if (prefs.folders.isNotEmpty)
            'folders': [
              for (final folder in prefs.folders)
                {'name': folder.name, 'apps': folder.apps},
            ],
        }),
      );
    } on Object {
      // Not saved: the choice still holds for this session.
    }
  }
}
