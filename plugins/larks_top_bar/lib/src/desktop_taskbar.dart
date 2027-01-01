import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:larks_flutter_sdk/controls.dart';
import 'package:larks_flutter_sdk/effects.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/services.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/taskbar.dart';
import 'package:larks_flutter_sdk/theme.dart';
import 'package:larks_sdk/system.dart';

import 'taskbar_model.dart';

/// The bars' sizes at the medium one; [_BarScope] scales them.
abstract final class TaskbarMetrics {
  static const double height = 56;
  static const double gap = ShellTaskbarSettings.gap;
  static const double sideGap = 10;
  static const double radius = 16;
  static const double button = 46;
  static const double icon = 30;
}

/// What every part of a bar needs to know about it.
class _BarScope extends InheritedWidget {
  const _BarScope({
    required this.settings,
    required this.monitorId,
    required super.child,
    this.thin = false,
    this.onHide,
  });

  final ShellTaskbarSettings settings;
  final int monitorId;

  /// The bar at the top.
  final bool thin;
  final VoidCallback? onHide;

  double get scale => settings.size.height / TaskbarMetrics.height;
  double get button => thin ? 30 : TaskbarMetrics.button * scale;
  double get icon => TaskbarMetrics.icon * scale;
  double get pill => thin ? 28 : 40 * scale;

  static _BarScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BarScope>()!;

  @override
  bool updateShouldNotify(_BarScope oldWidget) =>
      settings != oldWidget.settings ||
      monitorId != oldWidget.monitorId ||
      thin != oldWidget.thin;
}

/// A window on [monitorId] fills the work area.
ProviderListenable<bool> _anyMaximized(ShellServices services, int monitorId) =>
    services
        .windows(monitorId)
        .select(
          (windows) =>
              windows.any((window) => window.maximized && !window.minimized),
        );

/// The bar at the bottom: applications, and in all but the two-bar layout the
/// status area too. The whole strip, gaps included, is kept free of windows.
class DesktopTaskbar extends StatelessWidget {
  const DesktopTaskbar({
    required this.monitorId,
    required this.services,
    this.settings = const ShellTaskbarSettings(),
    this.autoHide = false,
    this.overFullscreen = false,
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final ShellTaskbarSettings settings;
  final bool autoHide;

  /// Shown over a full-screen window, only while a panel is open.
  final bool overFullscreen;

  @override
  Widget build(BuildContext context) => ShellServicesScope(
    services: services,
    child: Consumer(
      builder: (context, ref, child) {
        final maximized = ref.watch(_anyMaximized(services, monitorId));
        // It sits against a maximized window, and floats otherwise.
        final attached =
            !settings.floats || (settings.attachMaximized && maximized);
        final docked = settings.docked;
        return _AutoHide(
          enabled:
              overFullscreen ||
              (autoHide && (!settings.hideOnlyMaximized || maximized)),
          enter: overFullscreen,
          builder: (context, dock) => AnimatedPadding(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
              horizontal: attached && !docked ? 0 : TaskbarMetrics.sideGap,
              vertical: attached || !settings.floats ? 0 : TaskbarMetrics.gap,
            ),
            child: docked ? Center(child: dock) : dock,
          ),
          child: (hide) => _BarScope(
            settings: settings,
            monitorId: monitorId,
            onHide: hide,
            child: _BarSurface(
              square: attached,
              solid:
                  !settings.translucent ||
                  (settings.solidMaximized && maximized),
              child: child!,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: _BarContents(settings: settings),
      ),
    ),
  );
}

class _BarContents extends StatelessWidget {
  const _BarContents({required this.settings});
  final ShellTaskbarSettings settings;

  @override
  Widget build(BuildContext context) {
    final items = [...settings.shown];
    if (settings.hasTopBar) {
      items.retainWhere(_belongsBelow);
    }
    if (settings.docked) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Flexible(child: _Apps()),
          const SizedBox(width: 6),
          _Items(items: items),
        ],
      );
    }
    if (settings.layout == TaskbarLayout.classic) {
      return Row(
        children: [
          const Expanded(
            child: Align(alignment: Alignment.centerLeft, child: _Apps()),
          ),
          const SizedBox(width: 6),
          _Items(items: items),
        ],
      );
    }
    // Along the whole edge the applications stay in its middle; beside them
    // navigation starts the single bar and ends the lower of two.
    final leading = settings.hasTopBar
        ? const <TaskbarItem>[]
        : [...items.where((item) => item == TaskbarItem.navigation)];
    items.removeWhere(leading.contains);
    return NavigationToolbar(
      middleSpacing: 6,
      leading: leading.isEmpty ? null : _Items(items: leading, divided: false),
      middle: const _Apps(),
      trailing: items.isEmpty ? null : _Items(items: items, divided: false),
    );
  }
}

/// What stays with the applications when there is a bar at the top.
bool _belongsBelow(TaskbarItem item) =>
    item == TaskbarItem.navigation || item == TaskbarItem.hide;

/// The thin bar of the two-bar layout: the clock and the bell at its start,
/// the rest at its end.
class DesktopTopStrip extends StatelessWidget {
  const DesktopTopStrip({
    required this.monitorId,
    required this.services,
    required this.settings,
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final ShellTaskbarSettings settings;

  @override
  Widget build(BuildContext context) {
    final items = [...settings.shown.where((item) => !_belongsBelow(item))];
    bool first(TaskbarItem item) =>
        item == TaskbarItem.clock || item == TaskbarItem.notifications;
    bool middle(TaskbarItem item) =>
        settings.mediaCentred && item == TaskbarItem.media;
    return ShellServicesScope(
      services: services,
      child: _BarScope(
        settings: settings,
        monitorId: monitorId,
        thin: true,
        child: Consumer(
          builder: (context, ref, child) {
            final solid =
                !settings.translucent ||
                (settings.solidMaximized &&
                    ref.watch(_anyMaximized(services, monitorId)));
            return ShellInputRegion(
              debugLabel: 'Top bar',
              child: ShellBackdropBlur(
                blur: !solid && settings.topBarOpacity > 0,
                borderRadius: BorderRadius.zero,
                child: ColoredBox(
                  color: context.shellColors.surfaceContainer.withValues(
                    alpha: solid ? 1 : settings.topBarOpacity,
                  ),
                  child: child,
                ),
              ),
            );
          },
          child: _BarMenuArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: NavigationToolbar(
                leading: _Items(items: [...items.where(first)], divided: false),
                middle: _Items(items: [...items.where(middle)], divided: false),
                trailing: _Items(
                  items: [
                    ...items.where((item) => !first(item) && !middle(item)),
                  ],
                  divided: false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What is left free of a bar: a click puts the open panel away, a right
/// click or a long press opens the bar's menu.
class _BarMenuArea extends StatelessWidget {
  const _BarMenuArea({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    void open(Offset at) =>
        ShellServicesScope.of(context)
            .showTaskbarMenu(Rect.fromCircle(center: at, radius: 6));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => ShellServicesScope.of(context).closePanels(),
      onSecondaryTapUp: (details) => open(details.globalPosition),
      onLongPressStart: (details) => open(details.globalPosition),
      child: child,
    );
  }
}

/// Slides the bar off the bottom edge until the pointer touches that edge, and
/// back out once it has left and nothing the bar opened is on screen.
class _AutoHide extends ConsumerStatefulWidget {
  const _AutoHide({
    required this.enabled,
    required this.enter,
    required this.builder,
    required this.child,
  });
  final bool enabled;

  /// Slides in when it first appears.
  final bool enter;

  /// Puts the bar, ready for the pointer, in its place on the strip.
  final Widget Function(BuildContext context, Widget dock) builder;

  /// The bar; what it is given hides it until the pointer calls it back.
  final Widget Function(VoidCallback hide) child;

  @override
  ConsumerState<_AutoHide> createState() => _AutoHideState();
}

class _AutoHideState extends ConsumerState<_AutoHide> {
  /// The pointer is on the edge or on the bar.
  bool _near = false;

  // Kept apart: against a maximized window the two overlap, and leaving the
  // edge for the bar must not count as leaving both.
  bool _onEdge = false;
  bool _onBar = false;
  Timer? _change;

  /// Its own button hid it: it stays away until the edge is touched.
  bool _sentAway = false;
  late bool _entering = widget.enter;

  @override
  void initState() {
    super.initState();
    if (_entering) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _entering = false);
      });
    }
  }

  void _pointer({bool? edge, bool? bar}) {
    _onEdge = edge ?? _onEdge;
    _onBar = bar ?? _onBar;
    final near = _onEdge || (_onBar && !_sentAway);
    _change?.cancel();
    if (near == _near) return;
    // A pointer that only brushes the edge, or slips off the bar for a moment,
    // changes nothing.
    _change = Timer(
      near
          ? const Duration(milliseconds: 80)
          : const Duration(milliseconds: 300),
      () => setState(() {
        _near = near;
        if (near) _sentAway = false;
      }),
    );
  }

  void _sendAway() {
    _change?.cancel();
    // The pointer is still on the bar, which now goes from under it.
    setState(() {
      _sentAway = true;
      _near = _onBar = false;
    });
  }

  @override
  void dispose() {
    _change?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final held = ref.watch(ShellServicesScope.of(context).taskbarHeld);
    final shown =
        !_entering && !_sentAway && (!widget.enabled || _near || held);
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSlide(
          offset: Offset(0, shown ? 0 : 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 170),
          curve: shown ? Curves.easeOutCubic : Curves.easeInOutCubic,
          // Only the bar itself takes the pointer from a window beside it.
          child: widget.builder(
            context,
            ShellInputRegion(
              debugLabel: 'Taskbar',
              active: shown,
              child: MouseRegion(
                onEnter: (_) => _pointer(bar: true),
                onExit: (_) => _pointer(bar: false),
                // Nothing moves, or costs anything, while it is away.
                child: TickerMode(
                  enabled: shown,
                  child: widget.child(_sendAway),
                ),
              ),
            ),
          ),
        ),
        if (widget.enabled || _sentAway)
          Align(
            alignment: Alignment.bottomCenter,
            child: ShellInputRegion(
              debugLabel: 'Taskbar edge',
              child: MouseRegion(
                opaque: false,
                onEnter: (_) => _pointer(edge: true),
                onExit: (_) => _pointer(edge: false),
                child: const SizedBox(width: double.infinity, height: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class _BarSurface extends StatelessWidget {
  const _BarSurface({
    required this.square,
    required this.solid,
    required this.child,
  });
  final bool square;
  final bool solid;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final theme = context.shellTheme;
    final radius = BorderRadius.circular(square ? 0 : TaskbarMetrics.radius);
    return ShellBackdropBlur(
      blur: !solid && theme.effectivePanelOpacity < 1,
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: solid
              ? colors.surfaceContainer
              : theme.panelColor(colors.surfaceContainer),
          borderRadius: radius,
          border: Border.all(color: colors.hairlineSoft),
        ),
        child: SizedBox(
          height: double.infinity,
          child: _BarMenuArea(child: child),
        ),
      ),
    );
  }
}

/// A rounded state layer under the pointer, and a small dip when pressed.
class _BarButton extends StatefulWidget {
  const _BarButton({
    required this.label,
    required this.onPressed,
    required this.child,
    this.onAlternate,
    this.onNewWindow,
    this.selected = false,
    this.square = true,
    this.height,
    this.radius = 12,
    this.dips = true,
    this.hops = false,
  });

  final String label;
  final VoidCallback onPressed;

  /// Whether it gets smaller while pressed.
  final bool dips;

  /// Whether a click makes it hop, as a launching app does on CapivaOS.
  final bool hops;

  /// Right click, or a long press on a touch screen.
  final VoidCallback? onAlternate;

  /// Middle click.
  final VoidCallback? onNewWindow;
  final bool selected;

  /// As wide as the bar's buttons, else as its content.
  final bool square;

  /// The bar's own button height unless given.
  final double? height;
  final double radius;
  final Widget child;

  @override
  State<_BarButton> createState() => _BarButtonState();
}

class _BarButtonState extends State<_BarButton>
    with SingleTickerProviderStateMixin {
  /// Up in a tenth of a second, down a little too far, and settled.
  static final _height = TweenSequence<double>([
    for (final (from, to, ms, curve) in [
      (0.0, -4.0, 100.0, Curves.easeOut),
      (-4.0, 0.0, 110.0, Curves.easeInOut),
      (0.0, 1.3, 100.0, Curves.easeOut),
      (1.3, 0.0, 120.0, Curves.easeInOut),
    ])
      TweenSequenceItem(
        tween: Tween(begin: from, end: to).chain(CurveTween(curve: curve)),
        weight: ms,
      ),
  ]);
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 430),
  );

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  void _press() {
    if (widget.hops && !MediaQuery.disableAnimationsOf(context)) {
      unawaited(_hop.forward(from: 0));
    }
    widget.onPressed();
  }

  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final foreground = context.shellColors.textPrimary;
    final alpha = _pressed
        ? 0.16
        : _hovered
        ? 0.10
        : widget.selected
        ? 0.12
        : 0.0;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      onLongPress: widget.onAlternate,
      child: MouseRegion(
        cursor: ShellServicesScope.of(context).linkCursor,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: _press,
          onSecondaryTap: widget.onAlternate,
          onLongPress: widget.onAlternate,
          onTertiaryTapUp: widget.onNewWindow == null
              ? null
              : (details) {
                  if (details.kind == PointerDeviceKind.mouse) {
                    widget.onNewWindow!();
                  }
                },
          child: AnimatedScale(
            scale: _pressed && widget.dips ? 0.92 : 1,
            duration: still ? Duration.zero : const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: AnimatedBuilder(
              animation: _hop,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, _height.evaluate(_hop)),
                child: child,
              ),
              child: AnimatedContainer(
                duration: still
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                width: widget.square ? _BarScope.of(context).button : null,
                height: widget.height ?? _BarScope.of(context).button,
                decoration: BoxDecoration(
                  color: foreground.withValues(alpha: alpha),
                  borderRadius: BorderRadius.circular(widget.radius),
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Apps extends ConsumerStatefulWidget {
  const _Apps();

  @override
  ConsumerState<_Apps> createState() => _AppsState();
}

class _AppsState extends ConsumerState<_Apps> {
  /// The pin under the pointer and how far it went from its place.
  String? _dragged;
  double _moved = 0;

  void _drop(List<TaskbarEntry> pinned, ({int to, int? onto}) drop) {
    final pin = _dragged;
    setState(() => _dragged = null);
    final from = pinned.indexWhere((entry) => entry.pin == pin);
    if (pin == null || from < 0) return;
    final pins = ref.read(taskbarPinsProvider);
    final notifier = ref.read(taskbarPinsProvider.notifier);
    if (drop.onto case final onto?) {
      notifier.set(pinsJoined(pins, pin, pinned[onto].pin!));
    } else if (drop.to != from) {
      final before = drop.to > from ? drop.to + 1 : drop.to;
      notifier.set(
        pinsMoved(
          pins,
          pin,
          before < pinned.length ? pinned[before].pin : null,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = ShellServicesScope.of(context);
    final scope = _BarScope.of(context);
    final monitorId = scope.monitorId;
    final pins = ref.watch(taskbarPinsProvider);
    final entries = taskbarEntries(
      pins: pins,
      applications: [
        for (final app in ref.watch(services.applications))
          (
            id: app.id,
            appId: app.appId,
            name: app.name,
            windowAppIds: app.windowAppIds,
          ),
      ],
      windows: [
        for (final window in ref.watch(services.windows(monitorId)))
          (
            id: window.id,
            appId: window.appId,
            title: window.title,
            active: window.active,
            minimized: window.minimized,
          ),
      ],
    );
    final pinned = [...entries.where((entry) => entry.pin != null)];
    final from = pinned.indexWhere((entry) => entry.pin == _dragged);
    final place = scope.button + 2;
    final drop = from < 0
        ? null
        : pinDrop(
            from,
            from + _moved / place,
            pinned.length,
            folders: scope.settings.folders,
          );
    double shift(int index) {
      if (drop == null) return 0;
      if (index == from) return _moved;
      if (index > from && index <= drop.to) return -place;
      if (index < from && index >= drop.to) return place;
      return 0;
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _StartButton(),
          const _Divider(margin: 5),
          for (final (index, entry) in entries.indexed)
            _DragPlace(
              key: ValueKey(entry.key),
              shift: index < pinned.length ? shift(index) : 0,
              held: drop != null && index == from,
              child: GestureDetector(
                // A finger scrolls the row, or opens the menu.
                supportedDevices: const {PointerDeviceKind.mouse},
                onHorizontalDragStart: entry.pin == null
                    ? null
                    : (_) {
                        services.hideApplicationWindows();
                        setState(() {
                          _dragged = entry.pin;
                          _moved = 0;
                        });
                      },
                onHorizontalDragUpdate: (details) =>
                    setState(() => _moved += details.delta.dx),
                onHorizontalDragEnd: (_) {
                  if (drop != null) _drop(pinned, drop);
                },
                onHorizontalDragCancel: () => setState(() => _dragged = null),
                child: _AppButton(
                  entry: entry,
                  monitorId: monitorId,
                  taking: drop?.onto == index,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A place on the bar whose button is on its way elsewhere while a pin is
/// dragged.
class _DragPlace extends StatelessWidget {
  const _DragPlace({
    required this.shift,
    required this.held,
    required this.child,
    super.key,
  });
  final double shift;

  /// Under the pointer: follows it at once.
  final bool held;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 1),
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: shift),
      duration: held || MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      builder: (context, dx, child) => Transform.translate(
        offset: Offset(dx, 0),
        child: Opacity(opacity: held ? 0.8 : 1, child: child),
      ),
      child: child,
    ),
  );
}

class _StartButton extends StatelessWidget {
  const _StartButton();

  @override
  Widget build(BuildContext context) {
    final accent = context.shellTheme.accentPalette;
    return _BarButton(
      label: 'Apps',
      onPressed: ShellServicesScope.of(context).toggleLauncher,
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: accent.container,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SizedBox.square(
            dimension: 38 * _BarScope.of(context).scale,
            child: Icon(
              Icons.apps_rounded,
              size: 22 * _BarScope.of(context).scale,
              color: accent.onContainer,
            ),
          ),
        ),
      ),
    );
  }
}

class _AppButton extends ConsumerWidget {
  const _AppButton({
    required this.entry,
    required this.monitorId,
    this.taking = false,
  });
  final TaskbarEntry entry;
  final int monitorId;

  /// A pin held over it would join it.
  final bool taking;

  void _launch(ShellServices services, [TaskbarEntry? app]) {
    if ((app ?? entry).launchId case final id?) {
      unawaited(services.launchApplication(id, monitorId: monitorId));
    }
  }

  void _open(ShellServices services, TaskbarEntry app) {
    switch (taskbarClick(app)) {
      case LaunchEntry():
        _launch(services, app);
      case ActivateEntryWindow(:final windowId):
        services.activateWindow(windowId);
      case MinimizeEntryWindow(:final windowId):
        services.minimizeWindow(windowId);
      case null:
        break;
    }
  }

  void _menu(ShellServices services, TaskbarEntry app, Rect anchor) =>
      services.showApplicationMenu(
        app.launchId,
        appId: app.iconAppId,
        anchor: anchor,
        monitorId: monitorId,
        windowIds: [for (final window in app.windows) window.id],
      );

  void _openFolder(ShellServices services, Rect anchor) =>
      services.showApplicationFolder(anchor, [
        for (final app in entry.apps)
          FolderApplication(
            appId: app.iconAppId,
            name: app.name,
            running: app.running,
            onOpen: () => _open(services, app),
            onMenu: (anchor) => _menu(services, app, anchor),
          ),
      ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ShellServicesScope.of(context);
    final colors = context.shellColors;
    final still = MediaQuery.disableAnimationsOf(context);
    final windowIds = [for (final window in entry.windows) window.id];
    return MouseRegion(
      onEnter: (_) =>
          services.hoverApplication(_globalRect(context), windowIds: windowIds),
      onExit: (_) => services.hoverApplication(null),
      child: _BarButton(
        label: entry.name,
        selected: entry.active || taking,
        dips: false,
        hops: entry.apps.isEmpty && !entry.running,
        onPressed: () {
          services.hideApplicationWindows();
          if (entry.apps.isNotEmpty) {
            _openFolder(services, _globalRect(context));
          } else {
            _open(services, entry);
          }
        },
        onNewWindow: entry.launchId == null ? null : () => _launch(services),
        onAlternate: () {
          services.hideApplicationWindows();
          if (entry.apps.isNotEmpty) {
            _openFolder(services, _globalRect(context));
          } else {
            _menu(services, entry, _globalRect(context));
          }
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedScale(
              scale: taking ? 0.8 : 1,
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              child: SizedBox.square(
                dimension: _BarScope.of(context).icon,
                child: entry.apps.isEmpty
                    ? services.buildApplicationIcon(context, entry.iconAppId)
                    : _FolderIcon(apps: entry.apps),
              ),
            ),
            Positioned(
              bottom: 2,
              child: AnimatedContainer(
                duration: still
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: !entry.running
                    ? 0
                    : entry.active
                    ? 16
                    : 6,
                height: 3,
                decoration: BoxDecoration(
                  color: entry.active
                      ? context.shellTheme.accentPalette.primary
                      : colors.textTertiary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Up to four of a folder's applications on a tile.
class _FolderIcon extends StatelessWidget {
  const _FolderIcon({required this.apps});
  final List<TaskbarEntry> apps;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.shellColors.textPrimary.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Wrap(
        spacing: 2,
        runSpacing: 2,
        children: [
          for (final app in apps.take(4))
            SizedBox.square(
              dimension: (_BarScope.of(context).icon - 8.2) / 2,
              child: ShellServicesScope.of(context)
                  .buildApplicationIcon(context, app.iconAppId),
            ),
        ],
      ),
    ),
  );
}

Rect _globalRect(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// The parts of a bar beside its applications, in the order they are kept.
class _Items extends StatelessWidget {
  const _Items({required this.items, this.divided = true});
  final List<TaskbarItem> items;

  /// Set apart from the applications before them.
  final bool divided;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      // The tray belongs to applications, so it stays on their side.
      if (divided && items.isNotEmpty && items.first != TaskbarItem.tray)
        const _Divider(),
      for (final (index, item) in items.indexed) ...[
        if (item == TaskbarItem.navigation && index > 0) const _Divider(),
        switch (item) {
          TaskbarItem.tray => _Tray(divided: divided),
          TaskbarItem.media => const _MediaChip(),
          TaskbarItem.clipboard => const _ClipboardButton(),
          TaskbarItem.clock => const _Clock(),
          TaskbarItem.status => const _StatusPill(),
          TaskbarItem.power => const _PowerButton(),
          TaskbarItem.notifications => const _Bell(),
          TaskbarItem.navigation => const _Navigation(),
          TaskbarItem.hide => const _HideButton(),
        },
      ],
    ],
  );
}

class _Tray extends ConsumerWidget {
  const _Tray({required this.divided});
  final bool divided;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ShellServicesScope.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ref.watch(services.trayVisible))
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: services.buildSystemTray(
              context,
              horizontal: true,
              foregroundColor: context.shellColors.textPrimary,
            ),
          ),
        if (divided) const _Divider(),
      ],
    );
  }
}

class _ClipboardButton extends StatelessWidget {
  const _ClipboardButton();

  @override
  Widget build(BuildContext context) {
    final services = ShellServicesScope.of(context);
    final monitorId = _BarScope.of(context).monitorId;
    return _GlyphButton(
      icon: Icons.assignment_rounded,
      label: services.strings(context).openClipboard,
      onPressed: () =>
          services.toggleClipboard(monitorId, anchor: _globalRect(context)),
    );
  }
}

class _Clock extends ConsumerWidget {
  const _Clock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ShellServicesScope.of(context);
    final now = ref.watch(services.clock).value;
    if (now == null) return const SizedBox.shrink();
    final strings = services.strings(context);
    final colors = context.shellColors;
    final thin = _BarScope.of(context).thin;
    final time = Text(
      strings.time(now),
      maxLines: 1,
      style: context.shellTheme.text.base.copyWith(
        fontSize: thin ? 13 : 14,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: colors.textPrimary,
      ),
    );
    final date = Text(
      strings.shortDate(now),
      maxLines: 1,
      style: context.shellTheme.text.base.copyWith(
        fontSize: thin ? 13 : 11,
        height: thin ? 1.2 : 1.25,
        fontWeight: thin ? FontWeight.w600 : null,
        color: thin ? colors.textPrimary : colors.textSecondary,
      ),
    );
    return _BarButton(
      label: strings.openCalendar,
      square: false,
      onPressed: () => services.toggleCalendar(_globalRect(context)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: thin
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [time, const SizedBox(width: 12), date],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [time, date],
              ),
      ),
    );
  }
}

/// Battery and network; opens Quick Settings, which stands over it whatever
/// asked for it.
class _StatusPill extends ConsumerStatefulWidget {
  const _StatusPill();

  @override
  ConsumerState<_StatusPill> createState() => _StatusPillState();
}

class _StatusPillState extends ConsumerState<_StatusPill> {
  ShellServices? _services;

  Rect _anchor() => mounted ? _globalRect(context) : Rect.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _services = ShellServicesScope.of(context)
      ..placeDashboardOver(this, _anchor);
  }

  @override
  void dispose() {
    _services?.placeDashboardOver(this, null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = ShellServicesScope.of(context);
    final battery = ref.watch(services.battery);
    final wifi = ref.watch(services.connectedWifi);
    final height = _BarScope.of(context).pill;
    return Padding(
      padding: const EdgeInsets.only(left: 6, right: 4),
      child: _BarPill(
        child: _BarButton(
          label: services.strings(context).openDashboard,
          square: false,
          height: height,
          radius: height / 2,
          onPressed: services.toggleDashboard,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (battery.capacity case final capacity?) ...[
                  _BatteryGlyph(battery: battery),
                  const SizedBox(width: 3),
                  Text(
                    '$capacity%',
                    style: context.shellTheme.text.base.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: context.shellColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                WifiStatusIcon(
                  active: wifi != null,
                  strength: wifi?.strength ?? 0,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PowerButton extends StatelessWidget {
  const _PowerButton();

  @override
  Widget build(BuildContext context) {
    final services = ShellServicesScope.of(context);
    return _GlyphButton(
      icon: Icons.power_settings_new_rounded,
      label: services.strings(context).powerMenu,
      onPressed: () => services.showPowerMenu(_globalRect(context)),
    );
  }
}

class _Bell extends ConsumerWidget {
  const _Bell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ShellServicesScope.of(context);
    return _GlyphButton(
      icon: Icons.notifications_rounded,
      label: services.strings(context).openNotifications,
      dot: ref.watch(services.notificationsUnread),
      onPressed: services.toggleDashboard,
    );
  }
}

class _Navigation extends StatelessWidget {
  const _Navigation();

  @override
  Widget build(BuildContext context) {
    final services = ShellServicesScope.of(context);
    final strings = services.strings(context);
    final scope = _BarScope.of(context);
    return _BarPill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (icon, label, onPressed) in [
            (
              Icons.arrow_back_ios_new_rounded,
              strings.navigateBack,
              services.navigateBack,
            ),
            (
              Icons.circle_outlined,
              strings.showDesktop,
              services.toggleDesktop,
            ),
            (
              Icons.crop_square_rounded,
              strings.showOverview,
              () => services.toggleOverview(scope.monitorId),
            ),
          ])
            _GlyphButton(
              icon: icon,
              label: label,
              size: 18,
              height: scope.pill,
              onPressed: onPressed,
            ),
        ],
      ),
    );
  }
}

class _HideButton extends StatelessWidget {
  const _HideButton();

  @override
  Widget build(BuildContext context) => _GlyphButton(
    icon: Icons.keyboard_arrow_down_rounded,
    label: ShellServicesScope.of(context).strings(context).hideTaskbar,
    onPressed: _BarScope.of(context).onHide ?? () {},
  );
}

/// What is playing: its title, and its buttons while the pointer is over it.
class _MediaChip extends ConsumerStatefulWidget {
  const _MediaChip();

  @override
  ConsumerState<_MediaChip> createState() => _MediaChipState();
}

class _MediaChipState extends ConsumerState<_MediaChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final services = ShellServicesScope.of(context);
    final media = ref.watch(
      services.media.select((media) {
        final playback = media.value;
        return (
          available: playback?.available ?? false,
          playing: playback?.playing ?? false,
          title: playback == null || playback.title.isEmpty
              ? playback?.identity ?? ''
              : playback.title,
          previous: playback?.canGoPrevious ?? false,
          next: playback?.canGoNext ?? false,
        );
      }),
    );
    if (!media.available) return const SizedBox.shrink();
    final strings = services.strings(context);
    final colors = context.shellColors;
    final commands = ref.watch(services.mediaCommands);
    final still = MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.textPrimary.withValues(alpha: _hovered ? 0.16 : 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: AnimatedSize(
          duration: still ? Duration.zero : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The card opens over the name, wherever the buttons end.
              Builder(
                builder: (context) => _BarButton(
                  label: strings.mediaControls,
                  square: false,
                  height: 28,
                  radius: 10,
                  onPressed: () =>
                      services.toggleMediaControls(_globalRect(context)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Equalizer(running: media.playing && !still),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: Text(
                            media.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.shellTheme.text.base.copyWith(
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_hovered) ...[
                if (media.previous)
                  _GlyphButton(
                    icon: Icons.skip_previous_rounded,
                    label: strings.mediaPrevious,
                    size: 20,
                    height: 28,
                    onPressed: () => unawaited(commands.previous()),
                  ),
                _GlyphButton(
                  icon: media.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  label: media.playing ? strings.mediaPause : strings.mediaPlay,
                  size: 20,
                  height: 28,
                  onPressed: () => unawaited(commands.playPause()),
                ),
                if (media.next)
                  _GlyphButton(
                    icon: Icons.skip_next_rounded,
                    label: strings.mediaNext,
                    size: 20,
                    height: 28,
                    onPressed: () => unawaited(commands.next()),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Four bars that swing while something plays, a second for each swing and
/// each at its own moment, as CapivaOS's do; they stay as they are when it
/// pauses.
class _Equalizer extends StatefulWidget {
  const _Equalizer({required this.running});
  final bool running;

  @override
  State<_Equalizer> createState() => _EqualizerState();
}

class _EqualizerState extends State<_Equalizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _swing = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    if (widget.running) _swing.repeat();
  }

  @override
  void didUpdateWidget(_Equalizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.running == widget.running) return;
    widget.running ? _swing.repeat() : _swing.stop();
  }

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(18, 14),
      painter: _EqualizerPainter(_swing, context.shellColors.textSecondary),
    ),
  );
}

class _EqualizerPainter extends CustomPainter {
  _EqualizerPainter(this.swing, this.color) : super(repaint: swing);

  final Animation<double> swing;
  final Color color;

  /// When in the second each bar is at its highest.
  static const _peaks = [0.0, 0.2, 0.46, 0.09];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final (index, peak) in _peaks.indexed) {
      final wave = math.cos((swing.value - peak) * 2 * math.pi);
      final height = size.height * (0.66 + 0.34 * wave);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(index * 5, size.height - height, 3, height),
          const Radius.circular(1.5),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_EqualizerPainter old) => old.color != color;
}

/// The darker shape behind the buttons that belong together.
class _BarPill extends StatelessWidget {
  const _BarPill({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.shellColors.textPrimary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(_BarScope.of(context).pill / 2),
    ),
    child: child,
  );
}

class _Divider extends StatelessWidget {
  const _Divider({this.margin = 10});

  final double margin;

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 24,
    margin: EdgeInsets.symmetric(horizontal: margin),
    color: context.shellColors.textPrimary.withValues(alpha: 0.18),
  );
}

class _GlyphButton extends StatelessWidget {
  const _GlyphButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.size = 20,
    this.height,
    this.dot = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final double size;
  final double? height;

  /// Something new waits behind it.
  final bool dot;

  @override
  Widget build(BuildContext context) => _BarButton(
    label: label,
    onPressed: onPressed,
    height: height,
    radius: (height ?? _BarScope.of(context).button) / 2,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Icon(icon, size: size, color: context.shellColors.textPrimary),
        if (dot)
          Positioned(
            top: _BarScope.of(context).thin ? 5 : 11,
            right: _BarScope.of(context).thin ? 5 : 12,
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.shellTheme.accentPalette.primary,
              ),
            ),
          ),
      ],
    ),
  );
}

class _BatteryGlyph extends StatelessWidget {
  const _BatteryGlyph({required this.battery});
  final BatteryStatus battery;

  @override
  Widget build(BuildContext context) {
    final capacity = battery.capacity ?? 0;
    return Icon(
      battery.charging || battery.full
          ? Icons.battery_charging_full_rounded
          : capacity >= 95
          ? Icons.battery_full_rounded
          : capacity >= 70
          ? Icons.battery_5_bar_rounded
          : capacity >= 40
          ? Icons.battery_3_bar_rounded
          : capacity >= 15
          ? Icons.battery_1_bar_rounded
          : Icons.battery_alert_rounded,
      size: 18,
      color: context.shellColors.textPrimary,
    );
  }
}
