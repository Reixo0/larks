import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/effects.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart' show DesktopNotificationUrgency;
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../core/state/notification_groups.dart';
import '../phone/notifications/notification_banner.dart';
import '../phone/notifications/notification_rows.dart';
import '../phone/shade/pixel_media_card.dart';
import '../phone/shade/qs_tile_catalog.dart';
import '../phone/shade/qs_tile_layout.dart';
import '../phone/shade/quick_settings_dialogs.dart';
import '../phone/shade/quick_settings_editor.dart';
import '../phone/shade/quick_settings_panel.dart' show QsBrightness, QsVolume;
import '../phone/shade/quick_settings_tiles.dart';
import '../phone/theme/phone_scheme.dart';
import 'desktop_media_card.dart';
import 'desktop_sound_panel.dart';

/// The desktop's quick settings, kept apart from the phone's.
final desktopQsTileLayoutProvider =
    NotifierProvider<TileLayoutController, List<QsTileSlot>>(
      DesktopQsTileLayout.new,
    );

class DesktopQsTileLayout extends TileLayoutController {
  @override
  String get fileName => 'desktop-qs-tiles.json';

  @override
  List<QsTileSlot> get initial => const <QsTileSlot>[
    QsTileSlot('wifi', wide: true),
    QsTileSlot('bluetooth', wide: true),
    QsTileSlot('mobile_data', wide: true),
    QsTileSlot('airplane'),
    QsTileSlot('silent'),
    QsTileSlot('dark_theme'),
    QsTileSlot('battery'),
    QsTileSlot('power_profile'),
    QsTileSlot('screen_record'),
  ];
}

abstract final class _Metrics {
  static const double width = 376;
  static const double padding = 16;
  static const double radius = 28;
  static const double gap = 24;

  /// How much narrower a card starts, on either side.
  static const double startInset = 28;
  static const double editHeight = 560;

  /// The toolbar, both sliders and the space around them.
  static const double chrome = padding * 2 + 36 + 6 + 52 + 48 + 16;
  static double tiles(int rows) =>
      rows == 0 ? 0 : rows * 56 + (rows - 1) * PixelQs.gap;
}

/// Quick settings over the taskbar's status area and the notifications above
/// them: two cards that grow up out of the bar, their bottom edges in place.
class DesktopQuickSettings extends ConsumerStatefulWidget {
  const DesktopQuickSettings({
    super.key,
    required this.visible,
    required this.onDismiss,
    required this.onOpened,
    this.fromTop = false,
  });

  static const double width = _Metrics.width;

  final bool visible;
  final VoidCallback onDismiss;
  final VoidCallback onOpened;

  /// Under a bar at the top: the cards hang from it, quick settings first.
  final bool fromTop;

  @override
  ConsumerState<DesktopQuickSettings> createState() =>
      _DesktopQuickSettingsState();
}

/// What stands in the tiles' place: a tile's details.
typedef _Detail = ({
  Widget Function(QsDialogClose close) builder,
  String? page,
  String label,
});

class _DesktopQuickSettingsState extends ConsumerState<DesktopQuickSettings>
    with SingleTickerProviderStateMixin, QsTileCatalog<DesktopQuickSettings> {
  final FocusNode _focus = FocusNode(debugLabel: 'Desktop quick settings');
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.visible ? 1 : 0,
    duration: const Duration(milliseconds: 292),
    reverseDuration: const Duration(milliseconds: 320),
  );
  late final CurvedAnimation _growth = CurvedAnimation(
    parent: _controller,
    // Fitted to CapivaOS's panel: slow to leave the bar, then quick.
    curve: const Cubic(0.64, 0.11, 0.27, 1),
    // Flipped, so that closing also starts briskly and ends gently.
    reverseCurve: Curves.fastOutSlowIn.flipped,
  );
  late bool _built = widget.visible;
  _Detail? _detail;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (!mounted || !status.isDismissed || widget.visible) return;
      // Every opening starts on the tiles.
      setState(() {
        _detail = null;
        _editing = false;
      });
    });
  }

  @override
  void didUpdateWidget(DesktopQuickSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible == widget.visible) return;
    final still = MediaQuery.disableAnimationsOf(context);
    if (widget.visible) {
      _built = true;
      // Focus is kept out of a closed panel until the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.visible) _focus.requestFocus();
      });
      if (still) {
        _controller.value = 1;
      } else {
        _controller.forward();
      }
      unawaited(
        Future<void>.microtask(() {
          if (!mounted) return;
          ref.read(desktopNotificationsProvider.notifier).markAllRead();
          widget.onOpened();
        }),
      );
    } else if (still) {
      _controller.value = 0;
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _growth.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void openSettingsPage(String page) => _openSettings(page);

  @override
  void closeTiles() => widget.onDismiss();

  @override
  void launchTileApp(DesktopApp app) {
    widget.onDismiss();
    unawaited(ref.read(appLauncherProvider).launch(app));
  }

  @override
  void showTileDialog({
    required String keyName,
    required String debugLabel,
    required Rect origin,
    required Widget Function(QsDialogClose close) builder,
    String? page,
    bool wide = false,
  }) => setState(
    () => _detail = (builder: builder, page: page, label: debugLabel),
  );

  void _openSettings([String? page]) {
    widget.onDismiss();
    ref.read(larksBridgeProvider).launchApplication([
      'larks-phone-settings',
      ?page,
    ]);
  }

  void _closeDetail() {
    if (mounted) setState(() => _detail = null);
  }

  void _askPower(SessionPowerAction action, String label) => showTileDialog(
    keyName: 'desktop-power',
    debugLabel: label,
    origin: Rect.zero,
    builder: (close) => QsDialogPage(
      title: label,
      subtitle: context.l10n.powerSessionDescription,
      onDone: close.call,
      actions: [
        (
          label: label,
          onTap: () {
            widget.onDismiss();
            unawaited(
              ref.read(sessionPowerProvider.notifier).performConfirmed(action),
            );
          },
        ),
      ],
      rows: const [],
    ),
  );

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      if (_detail != null || _editing) {
        setState(() {
          _detail = null;
          _editing = false;
        });
      } else {
        widget.onDismiss();
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    if (!_built) return const SizedBox.shrink();
    final catalog = qsCatalog(context);
    final byId = {for (final spec in catalog) spec.id: spec};
    final slots = [
      for (final slot in ref.watch(desktopQsTileLayoutProvider))
        if (byId.containsKey(slot.id)) slot,
    ];
    final rows = _rowsOf(slots);
    final Widget content;
    if (_editing) {
      content = SizedBox(
        height: _Metrics.editHeight,
        child: QsTileEditor(
          catalog: catalog,
          layout: desktopQsTileLayoutProvider,
          tileHeight: 56,
          onStop: () => setState(() => _editing = false),
        ),
      );
    } else if (_detail case final detail?) {
      content = Padding(
        padding: const EdgeInsets.all(8),
        child: QsDetailScope(
          onSettings: detail.page == null
              ? null
              : () => openSettingsPage(detail.page!),
          child: detail.builder(QsDialogClose(_closeDetail, _closeDetail)),
        ),
      );
    } else {
      content = _tiles(context, byId, slots);
    }
    return ExcludeFocus(
      excluding: !widget.visible,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => TickerMode(
          enabled: !_controller.isDismissed,
          child: Offstage(offstage: _controller.isDismissed, child: child),
        ),
        child: ShellInputRegion(
          debugLabel: 'Desktop quick settings',
          active: widget.visible,
          keyboardPolicy: widget.visible
              ? ShellKeyboardPolicy.capture
              : ShellKeyboardPolicy.none,
          child: IgnorePointer(
            ignoring: !widget.visible,
            child: Focus(
              focusNode: _focus,
              onKeyEvent: _onKey,
              child: QsTileMetrics.desktop(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final sound = _detail?.page == 'sound';
                    final room =
                        constraints.maxHeight -
                        (sound
                            ? DesktopSoundPanel.height
                            : _Metrics.chrome + _Metrics.tiles(rows)) -
                        _Metrics.gap;
                    final cards = [
                      if ((_detail == null || sound) &&
                          !_editing &&
                          room > 140) ...[
                        _GrowingCard(
                          growth: _growth,
                          maxHeight: room,
                          child: _Notifications(
                            visible: widget.visible,
                            onDismiss: widget.onDismiss,
                            onOpenSettings: openSettingsPage,
                          ),
                        ),
                        const SizedBox(height: _Metrics.gap),
                      ],
                      _GrowingCard(
                        key: const ValueKey('quick-settings'),
                        growth: _growth,
                        maxHeight: constraints.maxHeight,
                        child: _Pages(
                          // Closed, it goes back to the tiles unseen.
                          still:
                              !widget.visible ||
                              MediaQuery.disableAnimationsOf(context),
                          maxHeight: constraints.maxHeight,
                          child: KeyedSubtree(
                            key: ValueKey(
                              _editing ? 'edit' : _detail?.label ?? 'tiles',
                            ),
                            child: content,
                          ),
                        ),
                      ),
                    ];
                    return Column(
                      mainAxisAlignment: widget.fromTop
                          ? MainAxisAlignment.start
                          : MainAxisAlignment.end,
                      children: widget.fromTop
                          ? cards.reversed.toList(growable: false)
                          : cards,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static int _rowsOf(List<QsTileSlot> slots) {
    var rows = 0, used = PixelQs.columns;
    for (final slot in slots) {
      final span = slot.wide ? 2 : 1;
      if (used + span > PixelQs.columns) {
        rows++;
        used = 0;
      }
      used += span;
    }
    return rows;
  }

  Widget _tiles(
    BuildContext context,
    Map<String, QsTileSpec> byId,
    List<QsTileSlot> slots,
  ) => Padding(
    padding: const EdgeInsets.all(_Metrics.padding),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 36,
          child: Row(
            children: [
              _ToolButton(
                icon: Icons.edit_rounded,
                label: context.l10n.desktopQuickSettingsEdit,
                onTap: () => setState(() => _editing = true),
              ),
              const SizedBox(width: 6),
              _ToolButton(
                icon: Icons.settings_rounded,
                label: context.l10n.desktopMenuSettings,
                onTap: _openSettings,
              ),
              const Spacer(),
              _PowerButton(
                visible: widget.visible,
                onAsk: _askPower,
                onDismiss: widget.onDismiss,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Padding(
          padding: EdgeInsets.only(left: 2),
          child: SizedBox(height: 52, child: QsBrightness(desk: true)),
        ),
        SizedBox(
          height: 48,
          child: Row(
            children: [
              const SizedBox(width: 2),
              const Expanded(
                child: QsVolume(
                  alone: true,
                  desk: true,
                  icon: Icons.music_note_rounded,
                ),
              ),
              const SizedBox(width: 10),
              _ToolButton(
                icon: Icons.more_vert_rounded,
                label: context.l10n.desktopSoundSettings,
                size: 32,
                filled: true,
                onTap: () => showTileDialog(
                  keyName: 'desktop-sound',
                  debugLabel: context.l10n.desktopSoundSettings,
                  origin: Rect.zero,
                  page: 'sound',
                  builder: (close) => DesktopSoundPanel(
                    onDone: close.call,
                    onConnect: () => _openSettings('bluetooth'),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PixelTileGrid(
          tiles: [
            for (final slot in slots)
              QsTileSize(
                key: ValueKey<String>(slot.id),
                wide: slot.wide,
                child: byId[slot.id]!.build(slot.wide),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Turns the panel into another page: the old one fades where it is while
/// the new one fades in over it, and the height follows.
class _Pages extends StatelessWidget {
  const _Pages({
    required this.still,
    required this.maxHeight,
    required this.child,
  });

  final bool still;
  final double maxHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = still ? Duration.zero : const Duration(milliseconds: 375);
    return AnimatedSize(
      duration: duration,
      curve: Curves.fastOutSlowIn,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.passthrough,
          alignment: Alignment.topCenter,
          children: [
            // The new page gives the panel its height. The same widgets for
            // both, so that a page that goes keeps its state.
            for (final page in [...previous, ?current])
              Positioned(
                key: page.key,
                left: page == current ? null : 0,
                top: page == current ? null : 0,
                right: page == current ? null : 0,
                child: IgnorePointer(
                  ignoring: page != current,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxHeight),
                    child: page,
                  ),
                ),
              ),
          ],
        ),
        child: child,
      ),
    );
  }
}

/// A frosted card that grows from its bottom edge; its contents hang from
/// the top one.
class _GrowingCard extends StatelessWidget {
  const _GrowingCard({
    super.key,
    required this.growth,
    required this.maxHeight,
    required this.child,
  });

  final Animation<double> growth;
  final double maxHeight;
  final Widget child;

  static final Animatable<double> _cardFade = CurveTween(
    curve: const Interval(0, 0.08),
  );
  static final Animatable<double> _contentFade = CurveTween(
    curve: const Interval(0.05, 0.45),
  );

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final radius = BorderRadius.circular(_Metrics.radius);
    return RepaintBoundary(
      child: FadeTransition(
        opacity: growth.drive(_cardFade),
        child: ShellBackdropBlur(
          blur: theme.effectivePanelOpacity < 1,
          borderRadius: radius,
          blendMode: BlendMode.srcOver,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.panelColor(context.shellColors.surfaceContainer),
              borderRadius: radius,
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: _Growth(
                growth: growth,
                maxHeight: maxHeight,
                child: FadeTransition(
                  opacity: growth.drive(_contentFade),
                  child: RepaintBoundary(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Growth extends SingleChildRenderObjectWidget {
  const _Growth({
    required this.growth,
    required this.maxHeight,
    required super.child,
  });

  final Animation<double> growth;
  final double maxHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGrowth(growth, maxHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderGrowth renderObject) =>
      renderObject
        ..growth = growth
        ..maxHeight = maxHeight;
}

/// Lays its child out at its full size, whatever is shown of it, so that the
/// growth never lays the contents out again.
class _RenderGrowth extends RenderShiftedBox {
  _RenderGrowth(this._growth, this._maxHeight) : super(null);

  Animation<double> _growth;
  set growth(Animation<double> value) {
    if (value == _growth) return;
    if (attached) {
      _growth.removeListener(markNeedsLayout);
      value.addListener(markNeedsLayout);
    }
    _growth = value;
    markNeedsLayout();
  }

  double _maxHeight;
  set maxHeight(double value) {
    if (value == _maxHeight) return;
    _maxHeight = value;
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _growth.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _growth.removeListener(markNeedsLayout);
    super.detach();
  }

  @override
  void performLayout() {
    final child = this.child!;
    child.layout(
      BoxConstraints(
        minWidth: _Metrics.width,
        maxWidth: _Metrics.width,
        maxHeight: math.max(0, _maxHeight),
      ),
      parentUsesSize: true,
    );
    final value = _growth.value.clamp(0.0, 1.0);
    final inset = _Metrics.startInset * (1 - math.min(1, value / 0.3));
    size = constraints.constrain(
      Size(_Metrics.width - inset * 2, math.max(4, child.size.height * value)),
    );
    (child.parentData! as BoxParentData).offset = Offset(-inset, 0);
  }
}

class _ToolButton extends StatefulWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 36,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final bool filled;

  @override
  State<_ToolButton> createState() => _ToolButtonState();
}

class _ToolButtonState extends State<_ToolButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final color = widget.filled ? scheme.onPrimary : scheme.onSurface;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color.alphaBlend(
                color.withValues(alpha: _hovered ? 0.08 : 0),
                widget.filled ? scheme.primary : const Color(0x00000000),
              ),
            ),
            child: Icon(widget.icon, size: 20, color: color),
          ),
        ),
      ),
    );
  }
}

/// The power button and the menu that unfolds under it.
class _PowerButton extends ConsumerStatefulWidget {
  const _PowerButton({
    required this.visible,
    required this.onAsk,
    required this.onDismiss,
  });

  /// The panel is open; its menu closes with it.
  final bool visible;

  final void Function(SessionPowerAction action, String label) onAsk;
  final VoidCallback onDismiss;

  @override
  ConsumerState<_PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends ConsumerState<_PowerButton> {
  final OverlayPortalController _menu = OverlayPortalController();
  final LayerLink _link = LayerLink();

  void _toggle() => setState(_menu.toggle);

  @override
  void didUpdateWidget(_PowerButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible || !_menu.isShowing) return;
    // Not while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.visible && _menu.isShowing) _toggle();
    });
  }

  void _select(SessionPowerAction action, String label) {
    _toggle();
    if (action == SessionPowerAction.lock) {
      widget.onDismiss();
      unawaited(ref.read(sessionPowerProvider.notifier).request(action));
    } else {
      widget.onAsk(action, label);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final open = _menu.isShowing;
    final color = open ? scheme.onPrimary : scheme.onSurface;
    final items = [
      (SessionPowerAction.lock, Icons.lock_rounded, l10n.powerActionLock),
      (
        SessionPowerAction.reboot,
        Icons.restart_alt_rounded,
        l10n.powerActionRestart,
      ),
      (
        SessionPowerAction.powerOff,
        Icons.power_settings_new_rounded,
        l10n.powerActionPowerOff,
      ),
    ];
    return OverlayPortal(
      controller: _menu,
      overlayChildBuilder: (context) => TapRegion(
        groupId: _link,
        onTapOutside: (_) => _toggle(),
        child: CompositedTransformFollower(
          link: _link,
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.topRight,
          offset: const Offset(0, 8),
          child: Align(
            alignment: Alignment.topRight,
            child: Container(
              width: 172,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (action, icon, label) in items)
                    Semantics(
                      button: true,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _select(action, label),
                          child: SizedBox(
                            height: 44,
                            child: Row(
                              children: [
                                const SizedBox(width: 14),
                                Icon(icon, size: 22, color: scheme.onSurface),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: scheme.onSurface,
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
              ),
            ),
          ),
        ),
      ),
      child: TapRegion(
        groupId: _link,
        child: CompositedTransformTarget(
          link: _link,
          child: Semantics(
            button: true,
            label: l10n.powerSessionTitle,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggle,
                child: Container(
                  width: 66,
                  height: 32,
                  decoration: BoxDecoration(
                    color: open ? scheme.primary : null,
                    borderRadius: BorderRadius.vertical(
                      top: const Radius.circular(16),
                      bottom: Radius.circular(open ? 6 : 16),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.power_settings_new_rounded,
                        size: 22,
                        color: color,
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                        color: color,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Notifications extends ConsumerWidget {
  const _Notifications({
    required this.visible,
    required this.onDismiss,
    required this.onOpenSettings,
  });

  final bool visible;

  final VoidCallback onDismiss;
  final ValueChanged<String> onOpenSettings;

  static bool _silent(DesktopNotificationGroup group) => group.members.every(
    (record) => record.notification.urgency == DesktopNotificationUrgency.low,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final state = ref.watch(desktopNotificationsProvider);
    final expanded = ref.watch(expandedNotificationGroupsProvider);
    final controller = ref.read(desktopNotificationsProvider.notifier);
    final groups = ref.read(expandedNotificationGroupsProvider.notifier);
    final media = ref.watch(mediaCardProvider.select((card) => card?.live));
    // An open group stays one row, drawn as one card.
    List<NotificationHistoryRow> rowsOf(bool silent) =>
        notificationHistoryRows([
          for (final group in state.groups)
            if (_silent(group) == silent) group,
        ], const <String>{});

    Widget single(
      DesktopNotificationRecord record, {
      bool top = true,
      bool bottom = true,
      bool embedded = false,
    }) => PixelNotificationCard(
      notification: record.notification,
      embedded: embedded,
      roundTop: top,
      roundBottom: bottom,
      onOpen: () {
        if (openNotification(ref, record.notification.id)) onDismiss();
      },
      onAction: (key) => controller.invokeAction(record.notification.id, key),
      onDismiss: record.notification.clearable
          ? () => controller.dismissFromHistory(record.notification.id)
          : null,
      onControl: (value) {
        controller.invokeControl(record.notification.id, value);
        // The app's settings open over the apps.
        if (value == 'x-larks-settings') onDismiss();
      },
    );

    List<Widget> section(List<NotificationHistoryRow> rows) => [
      for (final (index, row) in rows.indexed)
        Padding(
          key: ValueKey<Object>(row.key),
          padding: const EdgeInsets.only(bottom: 2),
          child: switch (row) {
            NotificationGroupRow(:final group) ||
            NotificationGroupHeaderRow(
              :final group,
            ) => DesktopNotificationSwipeDismiss(
              enabled: group.clearable,
              onDismiss: () => controller.dismissGroupFromHistory(group.key),
              child: PixelNotificationGroupCard(
                group: group,
                row: (record) => single(record, embedded: true),
                open: expanded.contains(group.key),
                onOpen: (open) => open
                    ? groups.expand(group.key)
                    : groups.collapse(group.key),
                roundTop: index == 0,
                roundBottom: index == rows.length - 1,
              ),
            ),
            NotificationRow(:final record) => DesktopNotificationSwipeDismiss(
              enabled: record.notification.clearable,
              onDismiss: () =>
                  controller.dismissFromHistory(record.notification.id),
              child: single(
                record,
                top: index == 0,
                bottom: index == rows.length - 1,
              ),
            ),
          },
        ),
    ];

    final alerting = rowsOf(false), silent = rowsOf(true);
    return Padding(
      padding: const EdgeInsets.all(_Metrics.padding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (media != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              // A player that ended but can go on has the phone's card.
              child: media
                  ? SizedBox(
                      height: DesktopMediaCard.height,
                      child: DesktopMediaCard(
                        visible: visible,
                        onDismiss: onDismiss,
                        margin: 0,
                      ),
                    )
                  : const PixelMediaCard(),
            ),
          if (alerting.isEmpty && silent.isEmpty)
            SizedBox(
              height: 56,
              child: Center(
                child: Text(
                  l10n.notificationsNone,
                  style: TextStyle(fontSize: 14, color: scheme.onSurface),
                ),
              ),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...section(alerting),
                    if (silent.isNotEmpty)
                      SizedBox(
                        height: 48,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(start: 4),
                            child: Text(
                              l10n.notificationSectionSilent,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ...section(silent),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: Row(
              children: [
                Expanded(
                  child: state.active.values.any((entry) => entry.clearable)
                      ? _Pill(
                          label: l10n.notificationsClearAll,
                          onTap: controller.clearAll,
                          child: Text(
                            l10n.notificationsClearAllButton,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 8),
                _Pill(
                  width: 60,
                  label: l10n.notificationSettingsButton,
                  onTap: () => onOpenSettings('notifications'),
                  child: Icon(
                    Icons.edit_notifications_rounded,
                    size: 20,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.onTap,
    required this.child,
    this.width,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final double? width;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: width,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: phoneSchemeOf(context).surfaceEffect1,
            borderRadius: BorderRadius.circular(20),
          ),
          child: child,
        ),
      ),
    ),
  );
}
