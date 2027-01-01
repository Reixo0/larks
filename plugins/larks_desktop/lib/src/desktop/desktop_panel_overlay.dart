import 'dart:math' as math;

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'default_shell/panel_composition.dart';
import 'desktop_application_launcher.dart';
import 'desktop_calendar.dart';
import 'desktop_dashboard.dart';
import 'desktop_media_card.dart';
import 'desktop_panel_edges.dart';
import 'desktop_panel_transition.dart';
import 'desktop_quick_settings.dart';
import 'desktop_workspace.dart';

import 'package:larks_flutter_sdk/shell_theme.dart';

import '../core/output/phone_desk.dart';

/// Hovering the edge must not open them there: the bar is under the pointer.
({ShellPopupPlacement launcher, ShellPopupPlacement dashboard})
panelsAboveTaskbar(Size output, double strip) {
  final room = output.height - strip * 2;
  return (
    launcher: ShellPopupPlacement(
      anchor: ShellPopupAnchor.bottomCenter,
      width: 720,
      // CapivaOS's share of what is above the bar.
      height: math.max(0, math.min(room, (output.height - strip) * 0.69)),
      margin: strip,
      hoverTriggerEnabled: false,
    ),
    dashboard: ShellPopupPlacement(
      anchor: ShellPopupAnchor.bottomRight,
      width: DesktopQuickSettings.width,
      height: room < 0 ? 0 : room,
      margin: strip,
      hoverTriggerEnabled: false,
    ),
  );
}

/// The place of a panel of [size] over what was pressed on the bar, kept
/// inside the monitor; [under] the top bar's height for one of its own.
Rect panelOver(
  Rect anchor,
  Rect output,
  double strip,
  Size size, {
  double? under,
}) {
  const edge = 10.0;
  final height = (output.height - strip * 2).clamp(0.0, size.height);
  final last = output.right - edge - size.width;
  final left = (anchor.center.dx - size.width / 2).clamp(
    output.left + edge,
    last < output.left + edge ? output.left + edge : last,
  );
  return Rect.fromLTWH(
    left,
    under == null ? output.bottom - strip - height : output.top + under,
    size.width,
    height,
  );
}

/// Panels opened by a click on the bar stay when the pointer leaves them.
void _stay() {}

class DesktopPanelOverlay extends ConsumerStatefulWidget {
  const DesktopPanelOverlay({
    super.key,
    required this.viewSize,
    required this.shellOutputRect,
    required this.panelTravel,
    required this.panelDurationScale,
    required this.applicationSearchFocusNode,
    required this.onOpenLauncher,
    required this.onDismissPanel,
    required this.onOpenDashboard,
    required this.onOpenSettings,
    required this.onCancelPanelClose,
    required this.onSchedulePanelClose,
    required this.onPanelOpened,
    required this.onLaunchApp,
    required this.onLaunchLocalApp,
  });

  final Size viewSize;
  final Rect? shellOutputRect;
  final double panelTravel;
  final double panelDurationScale;
  final FocusNode applicationSearchFocusNode;
  final VoidCallback onOpenLauncher;
  final VoidCallback onDismissPanel;
  final VoidCallback onOpenDashboard;
  final VoidCallback onOpenSettings;
  final VoidCallback onCancelPanelClose;
  final VoidCallback onSchedulePanelClose;
  final VoidCallback onPanelOpened;
  final ValueChanged<DesktopApp> onLaunchApp;
  final ValueChanged<LocalFlutterApplication> onLaunchLocalApp;

  @override
  ConsumerState<DesktopPanelOverlay> createState() =>
      _DesktopPanelOverlayState();
}

class _DesktopPanelOverlayState extends ConsumerState<DesktopPanelOverlay> {
  DesktopApplicationLauncher? _applicationLauncher;
  DesktopDashboard? _dashboard;

  DesktopApplicationLauncher _cachedApplicationLauncher(VoidCallback onExit) {
    final cached = _applicationLauncher;
    if (cached != null &&
        identical(cached.searchFocusNode, widget.applicationSearchFocusNode) &&
        cached.onEnter == widget.onCancelPanelClose &&
        cached.onExit == onExit &&
        cached.onDismiss == widget.onDismissPanel &&
        cached.onLaunch == widget.onLaunchApp &&
        cached.onLaunchLocal == widget.onLaunchLocalApp) {
      return cached;
    }
    return _applicationLauncher = DesktopApplicationLauncher(
      searchFocusNode: widget.applicationSearchFocusNode,
      onEnter: widget.onCancelPanelClose,
      onExit: onExit,
      onDismiss: widget.onDismissPanel,
      onLaunch: widget.onLaunchApp,
      onLaunchLocal: widget.onLaunchLocalApp,
    );
  }

  DesktopDashboard _cachedDashboard(VoidCallback onExit) {
    final cached = _dashboard;
    if (cached != null &&
        cached.onEnter == widget.onCancelPanelClose &&
        cached.onExit == onExit &&
        cached.onOpenSettings == widget.onOpenSettings) {
      return cached;
    }
    return _dashboard = DesktopDashboard(
      onEnter: widget.onCancelPanelClose,
      onExit: onExit,
      onOpenSettings: widget.onOpenSettings,
    );
  }

  @override
  Widget build(BuildContext context) {
    final panelState = ref.watch(
      desktopWorkspaceProvider.select(
        (state) => (panel: state.panel, overviewActive: state.overviewActive),
      ),
    );
    final savedOverlays = ref.watch(
      shellSettingsProvider.select((settings) => settings.overlays),
    );
    // With the taskbar at the bottom, both panels open above it: the launcher
    // over its middle, the dashboard over the status area.
    final layout = ref.watch(deskDisplayLayoutProvider);
    final output = widget.shellOutputRect;
    final aboveBar =
        output != null &&
        layout != null &&
        layout.systemBarActive &&
        layout.systemBarSide == SystemBarSide.bottom;
    // A bar that hides takes no room, and still sits under its panels.
    final taskbar = ref.watch(
      shellSettingsProvider.select((settings) => settings.taskbar),
    );
    final strip = math.max(
      layout?.systemBarThickness ?? 0.0,
      ref.watch(
            shellSettingsProvider.select(
              (settings) => settings.layout.systemBarAutoHide,
            ),
          )
          ? taskbar.strip
          : 0.0,
    );
    final topBar = aboveBar && taskbar.hasTopBar
        ? ShellTaskbarSettings.topBarHeight
        : 0.0;
    // What the top bar opens hangs from it.
    double? under(Rect anchor) =>
        topBar > 0 && anchor.center.dy < output!.center.dy ? topBar + 6 : null;
    final onExit = aboveBar ? _stay : widget.onSchedulePanelClose;
    final overlaySettings = aboveBar
        ? panelsAboveTaskbar(output.size, strip)
        : (
            launcher: savedOverlays.launcher,
            dashboard: savedOverlays.dashboard,
          );
    final launcherRect = DesktopMetrics.launcherRect(
      widget.viewSize,
      outputRect: widget.shellOutputRect,
      placement: overlaySettings.launcher,
    );
    var dashboardRect = DesktopMetrics.dashboardRect(
      widget.viewSize,
      outputRect: widget.shellOutputRect,
      placement: overlaySettings.dashboard,
    );
    final dashboardAnchor = ref.watch(desktopDashboardAnchorProvider);
    if (aboveBar && !dashboardAnchor.isEmpty && !dashboardRect.isEmpty) {
      final half = dashboardRect.width / 2;
      dashboardRect = dashboardRect.translate(
        dashboardAnchor.center.dx
                .clamp(output.left + half + 10, output.right - half - 10)
                .toDouble() -
            dashboardRect.center.dx,
        0,
      );
    }
    final dashboardUnder = dashboardAnchor.isEmpty
        ? null
        : under(dashboardAnchor);
    if (dashboardUnder != null && !dashboardRect.isEmpty) {
      dashboardRect = Rect.fromLTRB(
        dashboardRect.left,
        output!.top + dashboardUnder,
        dashboardRect.right,
        output.bottom - strip,
      );
    }
    final launcherTriggerRect = DesktopMetrics.launcherTriggerRect(
      widget.viewSize,
      outputRect: widget.shellOutputRect,
      placement: overlaySettings.launcher,
    );
    final dashboardTriggerRect = DesktopMetrics.dashboardTriggerRect(
      widget.viewSize,
      outputRect: widget.shellOutputRect,
      placement: overlaySettings.dashboard,
    );
    final hasLauncher = ref.watch(desktopLauncherProvider) != null;
    final launcherOpen =
        hasLauncher && panelState.panel == DesktopPanel.launcher;
    final dashboardOpen = panelState.panel == DesktopPanel.dashboard;
    final calendarOpen = panelState.panel == DesktopPanel.calendar;
    final mediaOpen = panelState.panel == DesktopPanel.media;
    final panelOpen =
        launcherOpen || dashboardOpen || calendarOpen || mediaOpen;
    final calendarAnchor = ref.watch(desktopCalendarAnchorProvider);
    final calendarUnder = under(calendarAnchor);
    final calendarRect = aboveBar
        ? panelOver(
            calendarAnchor,
            output,
            strip,
            const Size(DesktopCalendar.width, DesktopCalendar.height),
            under: calendarUnder,
          )
        : Rect.zero;
    final mediaRect = aboveBar
        ? panelOver(
            calendarAnchor,
            output,
            strip,
            DesktopMediaCard.size,
            under: calendarUnder,
          )
        : Rect.zero;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned.fill(
          key: const ValueKey<String>('desktop-panel-dismiss-barrier'),
          child: ShellInputRegion(
            debugLabel: 'Desktop panel dismiss barrier',
            active: panelOpen,
            pointerPolicy: ShellPointerPolicy.fullScene,
            keyboardPolicy: ShellKeyboardPolicy.none,
            child: IgnorePointer(
              ignoring: !panelOpen,
              child: _HitHole(
                holes: [
                  if (aboveBar) ...[
                    Rect.fromLTRB(
                      output.left,
                      output.bottom - strip,
                      output.right,
                      output.bottom,
                    ),
                    if (topBar > 0) output.topLeft & Size(output.width, topBar),
                  ],
                ],
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onDismissPanel,
                ),
              ),
            ),
          ),
        ),
        if (hasLauncher && !launcherRect.isEmpty)
          Positioned.fromRect(
            key: const ValueKey<String>('desktop-launcher-position'),
            rect: launcherRect,
            child: DesktopPanelTransition(
              key: const ValueKey<String>('desktop-launcher-panel'),
              inputDebugLabel: 'Desktop application launcher',
              keyboardPolicy: ShellKeyboardPolicy.capture,
              maintainState: true,
              visible: launcherOpen,
              // From the edge it would slide across the bar.
              entryRise: aboveBar ? 48 : 0,
              entryDirection: aboveBar
                  ? Offset.zero
                  : desktopPanelEntryDirection(
                      overlaySettings.launcher.anchor.horizontal,
                      overlaySettings.launcher.anchor.vertical,
                    ),
              entryDistance: widget.panelTravel,
              durationScale: widget.panelDurationScale,
              onOpened: widget.onPanelOpened,
              child: _cachedApplicationLauncher(onExit),
            ),
          ),
        if (aboveBar && !dashboardRect.isEmpty)
          Positioned.fromRect(
            key: const ValueKey<String>('desktop-quick-settings-position'),
            rect: dashboardRect,
            child: DesktopQuickSettings(
              fromTop: dashboardUnder != null,
              visible: dashboardOpen,
              onDismiss: widget.onDismissPanel,
              onOpened: widget.onPanelOpened,
            ),
          )
        else if (!dashboardRect.isEmpty)
          Positioned.fromRect(
            key: const ValueKey<String>('desktop-dashboard-position'),
            rect: dashboardRect,
            child: DesktopPanelTransition(
              key: const ValueKey<String>('desktop-dashboard-panel'),
              inputDebugLabel: 'Desktop dashboard',
              keyboardPolicy: ShellKeyboardPolicy.capture,
              maintainState: true,
              visible: dashboardOpen,
              entryDirection: desktopPanelEntryDirection(
                overlaySettings.dashboard.anchor.horizontal,
                overlaySettings.dashboard.anchor.vertical,
              ),
              entryDistance: widget.panelTravel,
              durationScale: widget.panelDurationScale,
              onOpened: widget.onPanelOpened,
              child: _cachedDashboard(onExit),
            ),
          ),
        if (!calendarRect.isEmpty)
          Positioned.fromRect(
            key: const ValueKey<String>('desktop-calendar-position'),
            rect: calendarRect,
            child: DesktopPanelTransition(
              inputDebugLabel: 'Desktop calendar',
              keyboardPolicy: ShellKeyboardPolicy.capture,
              visible: calendarOpen,
              entryDirection: Offset.zero,
              entryRise: 48,
              fromTop: calendarUnder != null,
              durationScale: widget.panelDurationScale,
              child: DesktopCalendar(
                visible: calendarOpen,
                onDismiss: widget.onDismissPanel,
              ),
            ),
          ),
        if (!mediaRect.isEmpty)
          Positioned.fromRect(
            key: const ValueKey<String>('desktop-media-position'),
            rect: mediaRect,
            child: DesktopPanelTransition(
              inputDebugLabel: 'Desktop media controls',
              visible: mediaOpen,
              entryDirection: Offset.zero,
              entryRise: 48,
              fromTop: calendarUnder != null,
              durationScale: widget.panelDurationScale,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.shellTheme.panelColor(
                    context.shellColors.surfaceContainer,
                  ),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: DesktopMediaCard(
                  visible: mediaOpen,
                  onDismiss: widget.onDismissPanel,
                  onGone: widget.onDismissPanel,
                ),
              ),
            ),
          ),
        if (hasLauncher &&
            !panelState.overviewActive &&
            !launcherTriggerRect.isEmpty)
          Positioned.fromRect(
            rect: launcherTriggerRect,
            child: ShellInputRegion(
              debugLabel: 'Desktop launcher edge trigger',
              child: DesktopPanelEdgeTrigger(
                onEnter: widget.onOpenLauncher,
                onExit: widget.onSchedulePanelClose,
              ),
            ),
          ),
        if (!panelState.overviewActive && !dashboardTriggerRect.isEmpty)
          Positioned.fromRect(
            rect: dashboardTriggerRect,
            child: ShellInputRegion(
              debugLabel: 'Desktop dashboard edge trigger',
              child: DesktopPanelEdgeTrigger(
                onEnter: widget.onOpenDashboard,
                onExit: widget.onSchedulePanelClose,
              ),
            ),
          ),
      ],
    );
  }
}

/// Lets the pointer through to the bar, so that one click goes from one of
/// its panels to another.
class _HitHole extends SingleChildRenderObjectWidget {
  const _HitHole({required this.holes, required super.child});

  final List<Rect> holes;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHitHole(holes);

  @override
  void updateRenderObject(BuildContext context, _RenderHitHole renderObject) =>
      renderObject.holes = holes;
}

class _RenderHitHole extends RenderProxyBox {
  _RenderHitHole(this.holes);

  List<Rect> holes;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      !holes.any((hole) => hole.contains(position)) &&
      super.hitTest(result, position: position);
}
