import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind, lerpDouble;

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:larks_flutter_sdk/effects.dart' show ShellBackdropBlur;
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../../phone/theme/phone_scheme.dart';
import 'desk_items.dart';

typedef DeskAppIcon = Widget Function(BuildContext context, String appId);

/// A closed folder: its first applications, small, on a round plate. An
/// application that joins it shrinks into its place.
class DeskFolderIcon extends StatelessWidget {
  const DeskFolderIcon({
    super.key,
    required this.apps,
    required this.buildIcon,
    required this.inviting,
    this.joining = const {},
  });

  static const double size = 44;

  /// Those that were put in just now.
  final Set<String> joining;

  final List<String> apps;
  final DeskAppIcon buildIcon;

  /// A dragged application is over it and would go in.
  final bool inviting;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: DeskFolderPlate(inviting: inviting, made: joining.isNotEmpty),
        ),
        for (final (index, appId) in apps.take(4).indexed)
          TweenAnimationBuilder<Rect?>(
            key: ValueKey(appId),
            tween: RectTween(
              begin: joining.contains(appId)
                  ? Offset.zero & const Size.square(size)
                  : null,
              end: _preview(index, apps.length, size),
            ),
            duration: still ? Duration.zero : const Duration(milliseconds: 230),
            curve: Curves.easeOut,
            builder: (context, rect, child) => Positioned.fromRect(
              rect: rect!,
              child: FittedBox(child: child),
            ),
            child: SizedBox.square(
              dimension: size,
              child: buildIcon(context, appId),
            ),
          ),
      ],
    );
  }
}

/// The plate of a folder, or behind an application that is about to become
/// one.
class DeskFolderPlate extends StatelessWidget {
  const DeskFolderPlate({
    super.key,
    required this.inviting,
    this.folder = true,
    this.made = false,
  });

  final bool inviting;
  final bool folder;

  /// The folder was made just now.
  final bool made;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    // A folder just made was inviting a moment ago, so it shrinks from there.
    tween: Tween(
      begin: made ? 1.18 : null,
      end: inviting
          ? 1.18
          : folder
          ? 1
          : 0.8,
    ),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 100),
    builder: (context, scale, child) =>
        Transform.scale(scale: scale, child: child),
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: phoneSchemeOf(context).secondaryFixedDim
            .withValues(alpha: folder || inviting ? 1 : 0),
      ),
    ),
  );
}

Rect _preview(int index, int count, double size) {
  final place = folderPreview(index, count, size);
  return Rect.fromLTWH(place.left, place.top, place.size, place.size);
}

/// An open folder, which grows out of its icon at [from] as [growth] goes
/// from 0 to 1.
class DeskFolderPanel extends StatelessWidget {
  const DeskFolderPanel({
    super.key,
    required this.from,
    required this.output,
    required this.growth,
    required this.apps,
    required this.name,
    required this.naming,
    required this.taken,
    required this.locked,
    required this.buildIcon,
    required this.onOpen,
    required this.onMenu,
    required this.onNamed,
    required this.onTake,
    required this.onCarry,
    required this.onDrop,
    required this.onKeep,
  });

  final Rect from;
  final Rect output;
  final Animation<double> growth;
  final List<({String appId, String name})> apps;
  final TextEditingController name;

  /// Its name is typed at once.
  final bool naming;

  /// The application being dragged out, drawn by the desktop meanwhile.
  final String? taken;
  final bool locked;
  final DeskAppIcon buildIcon;
  final ValueChanged<String> onOpen;
  final void Function(String appId, Rect anchor) onMenu;
  final VoidCallback onNamed;

  /// An application is dragged out: from where, on, dropped, or not after all.
  final void Function(String appId, Offset position) onTake;
  final ValueChanged<Offset> onCarry;
  final VoidCallback onDrop;
  final VoidCallback onKeep;

  static const double _cell = 105;
  static const double _row = 112;
  static const double _top = 12;
  static const double _footer = 56;
  static const double _icon = 44;

  /// Over its icon, as far as the monitor's edges allow (as CapivaOS).
  static Rect placed(Rect from, Rect output, int count) {
    final area = Rect.fromLTRB(
      output.left + 53,
      output.top + 130,
      output.right - 53,
      output.bottom - 112,
    );
    final columns = folderColumns(count);
    final rows = math.max(1, (count / columns).ceil());
    final width = columns * _cell;
    final height = math.min(
      _top + rows * _row + _footer,
      math.max(_top + _row + _footer, area.height),
    );
    double kept(double start, double low, double high) =>
        start.clamp(low, math.max(low, high));
    final left = kept(
      from.center.dx - width / 2,
      area.left,
      area.right - width,
    );
    final top = kept(
      from.center.dy + 11 - height / 2,
      area.top,
      area.bottom - height,
    );
    return Rect.fromLTWH(left, top, width, height);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final full = placed(from, output, apps.length);
    final columns = folderColumns(apps.length);
    final rows = math.max(1, (apps.length / columns).ceil());
    final text = context.shellTheme.text.base.copyWith(
      color: scheme.onSecondaryFixed,
    );
    return AnimatedBuilder(
      animation: growth,
      builder: (context, _) {
        final t = growth.value;
        // The folder's name comes early and the applications' names last; on
        // closing they go together, first of all.
        final closing = growth.status == AnimationStatus.reverse;
        double part(double from, double to) =>
            ((t - from) / (to - from)).clamp(0.0, 1.0);
        final late = closing ? part(0.65, 1) : part(0.37, 0.64);
        final names = closing ? late : part(0.81, 1);
        final rect = Rect.lerp(from, full, t)!;
        return Stack(
          children: [
            Positioned.fromRect(
              rect: rect,
              child: GestureDetector(
                // Not a click beside it, which closes it.
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                onSecondaryTap: () {},
                child: ShellBackdropBlur(
                  edgeless: true,
                  separateChild: true,
                  strength: t.clamp(0.0, 1.0),
                  edgelessScale: _softness(context),
                  borderRadius: BorderRadius.circular(
                    lerpDouble(from.width / 2, 28, t)!,
                  ),
                  child: ColoredBox(
                    color: scheme.secondaryFixedDim.withValues(
                      alpha: lerpDouble(1, 0.55, t),
                    ),
                    child: Stack(
                      children: [
                        if (apps.isEmpty)
                          Positioned.fill(
                            bottom: _footer * t,
                            child: Opacity(
                              opacity: late,
                              child: Center(
                                child: Text(
                                  context.l10n.deskFolderEmpty,
                                  textAlign: TextAlign.center,
                                  style: text.copyWith(fontSize: 13),
                                ),
                              ),
                            ),
                          ),
                        Positioned.fill(
                          bottom: _footer * t,
                          child: SingleChildScrollView(
                            physics: const ClampingScrollPhysics(),
                            child: SizedBox(
                              height: math.max(
                                from.height,
                                (_top + rows * _row) * t,
                              ),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  for (final (index, app) in apps.indexed)
                                    _app(
                                      context,
                                      index,
                                      app,
                                      columns,
                                      t,
                                      late,
                                      names,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (late > 0)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 0,
                            height: _footer,
                            child: Opacity(
                              opacity: late,
                              child: Center(
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: TextField(
                                    controller: name,
                                    enabled: !locked,
                                    autofocus: naming,
                                    maxLength: 40,
                                    textAlign: TextAlign.center,
                                    style: text.copyWith(fontSize: 16),
                                    cursorColor: scheme.onSecondaryFixedVariant,
                                    decoration: InputDecoration.collapsed(
                                      hintText: context.l10n.deskFolderName,
                                      hintStyle: text.copyWith(
                                        fontSize: 16,
                                        color: scheme.onSecondaryFixed
                                            .withValues(alpha: 0.6),
                                      ),
                                    ).copyWith(counterText: ''),
                                    onSubmitted: (_) => onNamed(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _app(
    BuildContext context,
    int index,
    ({String appId, String name}) app,
    int columns,
    double t,
    double late,
    double names,
  ) {
    final cell = Offset(
      index % columns * _cell,
      _top + index ~/ columns * _row,
    );
    final open = Rect.fromLTWH(
      cell.dx + (_cell - _icon) / 2,
      cell.dy + 27,
      _icon,
      _icon,
    );
    final icon = Rect.lerp(_preview(index, apps.length, from.width), open, t)!;
    final scale = icon.width / _icon;
    return Positioned(
      key: ValueKey(app.appId),
      left: icon.center.dx - _cell / 2,
      top: icon.top,
      width: _cell,
      height: _icon * scale + 24,
      child: Opacity(
        opacity: app.appId == taken
            ? 0
            : index < 4
            ? 1
            : late,
        child: _FolderApp(
          app: app,
          iconSize: icon.width,
          labelOpacity: names,
          movable: !locked,
          buildIcon: buildIcon,
          onOpen: () => onOpen(app.appId),
          onMenu: (anchor) => onMenu(app.appId, anchor),
          onTake: (position) => onTake(app.appId, position),
          onCarry: onCarry,
          onDrop: onDrop,
          onKeep: onKeep,
        ),
      ),
    );
  }
}

/// Holding with a finger opens a menu. The mouse has its right button for that:
/// held still it does nothing, not even open what it is on, and it may drag
/// after any wait.
class DeskHold extends StatelessWidget {
  const DeskHold({super.key, required this.onHold, required this.child});

  final VoidCallback onHold;
  final Widget child;

  static final _since = Stopwatch();
  static void pressed() => _since
    ..reset()
    ..start();
  static bool get held => _since.elapsed >= kLongPressTimeout;

  @override
  Widget build(BuildContext context) => GestureDetector(
    supportedDevices: const {
      PointerDeviceKind.touch,
      PointerDeviceKind.stylus,
      PointerDeviceKind.invertedStylus,
    },
    onLongPress: onHold,
    child: child,
  );
}

class _FolderApp extends StatefulWidget {
  const _FolderApp({
    required this.app,
    required this.iconSize,
    required this.labelOpacity,
    required this.movable,
    required this.buildIcon,
    required this.onOpen,
    required this.onMenu,
    required this.onTake,
    required this.onCarry,
    required this.onDrop,
    required this.onKeep,
  });

  final ({String appId, String name}) app;
  final double iconSize;
  final double labelOpacity;
  final bool movable;
  final DeskAppIcon buildIcon;
  final VoidCallback onOpen;
  final ValueChanged<Rect> onMenu;
  final ValueChanged<Offset> onTake;
  final ValueChanged<Offset> onCarry;
  final VoidCallback onDrop;
  final VoidCallback onKeep;

  @override
  State<_FolderApp> createState() => _FolderAppState();
}

class _FolderAppState extends State<_FolderApp> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    void menu() {
      final box = context.findRenderObject()! as RenderBox;
      widget.onMenu(box.localToGlobal(Offset.zero) & box.size);
    }

    return Semantics(
      button: true,
      label: widget.app.name,
      child: MouseRegion(
        cursor: ShellMouseCursors.link,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: DeskHold(
            onHold: menu,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => DeskHold.pressed(),
              onTap: () {
                if (!DeskHold.held) widget.onOpen();
              },
              onSecondaryTap: menu,
              onPanStart: widget.movable
                  ? (d) => widget.onTake(d.globalPosition)
                  : null,
              onPanUpdate: widget.movable
                  ? (d) => widget.onCarry(d.globalPosition)
                  : null,
              onPanEnd: widget.movable ? (_) => widget.onDrop() : null,
              onPanCancel: widget.movable ? widget.onKeep : null,
              child: Column(
                children: [
                  AnimatedScale(
                    // As on the desktop itself.
                    scale: _hovered && !_pressed ? 1.1 : 1,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                    curve: const Cubic(0.05, 0.7, 0.1, 1),
                    child: SizedBox.square(
                      dimension: widget.iconSize,
                      child: FittedBox(
                        child: SizedBox.square(
                          dimension: DeskFolderIcon.size,
                          child: widget.buildIcon(context, widget.app.appId),
                        ),
                      ),
                    ),
                  ),
                  if (widget.labelOpacity > 0)
                    Expanded(
                      child: Opacity(
                        opacity: widget.labelOpacity,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Text(
                            widget.app.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.shellTheme.text.base.copyWith(
                              fontSize: 13,
                              height: 16 / 13,
                              fontWeight: FontWeight.w500,
                              color: phoneSchemeOf(context).onSecondaryFixed,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one application a folder left behind, from its small place on the
/// folder's plate to its full size.
class DeskLeftAlone extends StatelessWidget {
  const DeskLeftAlone({super.key, required this.fresh, required this.child});

  final bool fresh;
  final Widget child;

  static Duration time(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: fresh ? 0 : 1, end: 1),
    duration: time(context),
    curve: Curves.easeOut,
    builder: (context, t, child) {
      if (t == 1) return child!;
      const full = Rect.fromLTWH(
        0,
        0,
        DeskFolderIcon.size,
        DeskFolderIcon.size,
      );
      return Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(child: DeskFolderPlate(inviting: false)),
          Positioned.fromRect(
            rect: Rect.lerp(_preview(0, 1, DeskFolderIcon.size), full, t)!,
            child: FittedBox(
              child: SizedBox.square(
                dimension: DeskFolderIcon.size,
                child: child,
              ),
            ),
          ),
        ],
      );
    },
    child: child,
  );
}

/// Whatever the panels' blur is set to, a folder's is as soft as CapivaOS's.
double _softness(BuildContext context) {
  final sigma = context.shellTheme.edgelessBlurSigmaAt(1);
  return sigma > 0 ? 11 / sigma : 1;
}
