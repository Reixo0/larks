import 'dart:async';

import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_flutter_sdk/actions.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/environment.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/shell.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/shell_plugin_services.dart';
import 'desktop_calendar.dart' show desktopDashboardAnchorProvider;
import 'default_shell/panel_composition.dart';
import '../core/state/clipboard_tray.dart';
import '../core/state/desktop_visibility.dart';
import 'state/desktop_window_switcher.dart';
import '../core/state/quick_settings.dart';
import '../dev/shell_frame_time_overlay.dart';
import 'desktop_overview_keyboard.dart';
import 'desktop_overview_layout.dart';
import 'desk_strip_math.dart' show deskAfterRemoval;
import 'desktop_desk_strip.dart';
import 'open_elsewhere.dart';
import 'desktop_overview_preview_interaction.dart' show overviewDragPointer;
import 'desktop_overview_target.dart';
import 'desktop_shortcut_list.dart';
import '../phone/lock/desk_lock_preview.dart';
import 'desktop_panel_hover_controller.dart';
import 'color_tuning/color_tuning_action.dart';
import 'color_tuning/color_tuning_controller.dart';
import 'desktop_scene.dart';
import 'desktop_scene_selection.dart';
import 'desktop_window_coordinator.dart';
import 'desktop_workspace.dart';
import 'system_tray_module.dart';
import '../core/output/phone_desk.dart';

class DesktopShell extends ConsumerStatefulWidget {
  const DesktopShell({super.key});

  @override
  ConsumerState<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends ConsumerState<DesktopShell> {
  late final DesktopPanelHoverController _panelHoverController;
  Timer? _windowSwitcherHoldTimer;
  Timer? _windowSwitcherCleanupTimer;
  final Map<int, Timer> _workspaceTransitionTimers = <int, Timer>{};
  // Rust only focuses windows on a visible workspace. Activating one on
  // another workspace first switches there, then completes once the
  // compositor reports the new active workspace.
  ({int monitorId, int workspaceId, int? objectId})? _pendingWorkspaceRequest;
  Timer? _pendingWorkspaceRequestTimer;
  // The native drop preview requested for the current workspace-overview
  // drag. Rust keeps planning it until a commit or an explicit end.
  final FocusNode _applicationSearchFocusNode = FocusNode(
    debugLabel: 'desktop-application-search',
  );
  late final StreamSubscription<LarksShellActionEvent> _shellActionSubscription;

  @override
  void initState() {
    super.initState();
    _panelHoverController = DesktopPanelHoverController(onClose: _closePanels);
    ref.read(hapticsServiceProvider).prewarm();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      // Hardware-backed dashboard state should settle while the desktop is
      // idle, not during the first panel entrance animation. Deferring it
      // until after the first frame keeps startup's critical frame lean.
      ref.read(quickSettingsProvider);
      ref.read(desktopPowerModesProvider);
    });
    _shellActionSubscription = ref
        .read(larksBridgeProvider)
        .shellActions
        .listen(_handleShellAction);
  }

  @override
  void dispose() {
    _panelHoverController.dispose();
    _windowSwitcherHoldTimer?.cancel();
    _windowSwitcherCleanupTimer?.cancel();
    for (final timer in _workspaceTransitionTimers.values) {
      timer.cancel();
    }
    _workspaceTransitionTimers.clear();
    _pendingWorkspaceRequestTimer?.cancel();
    unawaited(_shellActionSubscription.cancel());
    _applicationSearchFocusNode.dispose();
    super.dispose();
  }

  void _handleShellAction(LarksShellActionEvent event) {
    switch (event.action) {
      case LarksShellAction.applications:
      // Legacy wire events cannot bypass plugin action availability.
      case LarksShellAction.dashboard:
        _toggleDashboard();
      case LarksShellAction.overview:
        _cancelWindowSwitcher();
        _toggleOverview(event.monitorId);
      case LarksShellAction.focusLeft:
        _moveOverviewSelection(DesktopOverviewDirection.left);
      case LarksShellAction.focusRight:
        _moveOverviewSelection(DesktopOverviewDirection.right);
      case LarksShellAction.focusUp:
        _moveOverviewSelection(DesktopOverviewDirection.up);
      case LarksShellAction.focusDown:
        _moveOverviewSelection(DesktopOverviewDirection.down);
      case LarksShellAction.windowSwitcherNext:
        _cycleWindowSwitcher(
          event.monitorId,
          direction: DesktopWindowSwitcherDirection.next,
        );
      case LarksShellAction.windowSwitcherPrevious:
        _cycleWindowSwitcher(
          event.monitorId,
          direction: DesktopWindowSwitcherDirection.previous,
        );
      case LarksShellAction.windowSwitcherEnd:
        _finishWindowSwitcher();
      case LarksShellAction.clipboard:
        _toggleClipboardTray(event.monitorId);
      case LarksShellAction.screenshotPrepare:
        final controller = ref.read(screenshotSelectionProvider.notifier);
        if (controller.prepare(event.requestId)) {
          ref.read(larksBridgeProvider).screenshotPrepared(event.requestId);
        }
      case LarksShellAction.screenshotTextureReady:
        final textureId = event.textureId;
        if (textureId != null) {
          ref
              .read(screenshotSelectionProvider.notifier)
              .textureReady(event.requestId, textureId);
        }
      case LarksShellAction.screenshotDone:
        ref.read(screenshotSelectionProvider.notifier).done(event.requestId);
      case LarksShellAction.screenshotCaptured:
      case LarksShellAction.powerMenu:
      case LarksShellAction.openCamera:
      case LarksShellAction.gameMenu:
      case LarksShellAction.gameGuide:
      case LarksShellAction.rotationStarted:
      case LarksShellAction.runAction:
        // The mobile shell's flash, menus, rotation and gestures; the desktop
        // shows nothing.
        break;
      case LarksShellAction.filesDragged:
      case LarksShellAction.filesDropped:
      case LarksShellAction.filesDragEnded:
        // DeskCarrying's.
        break;
      case LarksShellAction.clientPointerPressed:
        dismissOpenSystemTrayMenu(ref);
      case LarksShellAction.wallpaper:
        _openSettingsPage('monitor.look');
      case LarksShellAction.openSettings:
        _openSettings();
      case LarksShellAction.workspaceChanged:
        final monitorId = event.monitorId;
        final workspaceId = event.workspaceId;
        if (monitorId != null && workspaceId != null) {
          _workspaceChanged(monitorId, workspaceId);
        }
    }
  }

  void _workspaceChanged(int monitorId, int workspaceId) {
    final controller = ref.read(desktopWorkspaceProvider.notifier);
    final previousTransition = ref
        .read(desktopWorkspaceProvider)
        .workspaceTransitions[monitorId];
    controller.applyWorkspaceChanged(monitorId, workspaceId);
    final transition = ref
        .read(desktopWorkspaceProvider)
        .workspaceTransitions[monitorId];
    if (identical(previousTransition, transition)) return;
    _workspaceTransitionTimers.remove(monitorId)?.cancel();
    if (transition == null) {
      return;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    _workspaceTransitionTimers[monitorId] = Timer(
      reduceMotion ? Duration.zero : Motion.workspaceSwitch,
      () {
        _workspaceTransitionTimers.remove(monitorId);
        if (mounted) {
          controller.finishWorkspaceTransition(monitorId, transition.serial);
        }
      },
    );
  }

  void _toggleClipboardTray(int? monitorId) {
    _cancelWindowSwitcher();
    _closePanels();
    final workspace = ref.read(desktopWorkspaceProvider);
    if (workspace.overviewActive) {
      ref.read(desktopWorkspaceProvider.notifier).closeOverview();
    }
    ref.read(clipboardTrayProvider.notifier).toggle(monitorId: monitorId);
  }

  void _cycleWindowSwitcher(
    int? preferredMonitorId, {
    required DesktopWindowSwitcherDirection direction,
  }) {
    _windowSwitcherCleanupTimer?.cancel();
    _windowSwitcherCleanupTimer = null;
    _panelHoverController.reset();
    _applicationSearchFocusNode.unfocus();

    final shell = ref.read(referenceShellProvider);
    final workspace = ref.read(desktopWorkspaceProvider);
    final windowsById = <int, LarksWindow>{
      for (final window in shell.desk.openAppWindows) window.objectId: window,
    };
    final controller = ref.read(desktopWindowSwitcherProvider.notifier);
    final previous = ref.read(desktopWindowSwitcherProvider);
    if (previous != null && previous.isSelecting) {
      final activeSessionPlacements = previous.objectIds
          .map((objectId) => workspace.placements[objectId])
          .whereType<DesktopWindowPlacement>()
          .where((placement) {
            final objectId = placement.objectId;
            return windowsById.containsKey(objectId) &&
                DesktopOverviewLayout.isUsefulPreview(placement.frame);
          })
          .toList(growable: false);
      final activeSessionIds = activeSessionPlacements
          .map((placement) => placement.objectId)
          .toList(growable: false);
      final visibleSessionIds = activeSessionPlacements
          .where((placement) => !placement.minimized)
          .map((placement) => placement.objectId)
          .toList(growable: false);
      final previousSource = previous.sourceObjectId;
      final int? sourceObjectId;
      if (previousSource != null &&
          visibleSessionIds.contains(previousSource)) {
        sourceObjectId = previousSource;
      } else if (visibleSessionIds.isNotEmpty) {
        sourceObjectId = visibleSessionIds.first;
      } else {
        sourceObjectId = null;
      }
      if (activeSessionIds.isEmpty ||
          (sourceObjectId != null && activeSessionIds.length < 2)) {
        _cancelWindowSwitcher();
        return;
      }
      final next = controller.beginOrAdvance(
        objectIds: activeSessionIds,
        sourceObjectId: sourceObjectId,
        usesDesktopMotion:
            previous.usesDesktopMotion ||
            activeSessionPlacements.any((placement) => placement.minimized),
        direction: direction,
      );
      if (next == null) {
        _cancelWindowSwitcher();
        return;
      }
      ref.read(hapticsServiceProvider).pulse();
      return;
    }

    final viewSize = workspace.viewSize.isEmpty
        ? MediaQuery.sizeOf(context)
        : workspace.viewSize;
    final displayLayout = ref.read(deskDisplayLayoutProvider);
    final monitorTarget = DesktopOverviewTarget.resolve(
      viewSize: viewSize,
      displayLayout: displayLayout,
      windows: shell.desk.openAppWindows,
      workspace: workspace,
      foregroundObjectId: shell.deskForegroundObjectId,
      preferredMonitorId: preferredMonitorId,
    );
    if (monitorTarget == null) {
      return;
    }
    final placements =
        workspace.placements.values
            .where(
              (placement) =>
                  monitorTarget.objectIds.contains(placement.objectId) &&
                  windowsById.containsKey(placement.objectId),
            )
            .toList(growable: false)
          ..sort((left, right) => right.z.compareTo(left.z));
    if (placements.isEmpty) {
      return;
    }

    final placementIds = placements
        .map((placement) => placement.objectId)
        .toList(growable: true);
    final foregroundId = shell.deskForegroundObjectId;
    final visiblePlacementIds = placements
        .where((placement) => !placement.minimized)
        .map((placement) => placement.objectId)
        .toList(growable: false);
    final int? sourceObjectId;
    if (foregroundId != null && visiblePlacementIds.contains(foregroundId)) {
      sourceObjectId = foregroundId;
    } else if (visiblePlacementIds.isNotEmpty) {
      sourceObjectId = visiblePlacementIds.first;
    } else {
      sourceObjectId = null;
    }
    if (sourceObjectId != null && placementIds.length < 2) {
      return;
    }

    if (workspace.overviewActive) {
      ref.read(desktopWorkspaceProvider.notifier).closeOverview();
    }
    ref.read(desktopWorkspaceProvider.notifier).closePanels();

    final next = controller.beginOrAdvance(
      objectIds: placementIds,
      sourceObjectId: sourceObjectId,
      usesDesktopMotion: placements.any((placement) => placement.minimized),
      direction: direction,
    );
    if (next == null) {
      return;
    }
    ref.read(hapticsServiceProvider).pulse();

    if (previous?.sessionId == next.sessionId) {
      return;
    }
    _windowSwitcherHoldTimer?.cancel();
    _windowSwitcherHoldTimer = Timer(Motion.windowSwitcherHoldDelay, () {
      if (mounted) {
        controller.expand(next.sessionId);
      }
    });
  }

  void _finishWindowSwitcher() {
    _windowSwitcherHoldTimer?.cancel();
    _windowSwitcherHoldTimer = null;
    final switcher = ref.read(desktopWindowSwitcherProvider);
    if (switcher == null || !switcher.isSelecting) {
      return;
    }

    LarksWindow? target;
    for (final window in ref.read(referenceShellProvider).desk.openAppWindows) {
      if (window.objectId == switcher.selectedObjectId) {
        target = window;
        break;
      }
    }
    if (target == null) {
      _cancelWindowSwitcher();
      return;
    }

    final controller = ref.read(desktopWindowSwitcherProvider.notifier);
    final expanded = switcher.usesExpandedTransition;
    if (expanded) {
      controller.beginExpandedExit(switcher.sessionId);
    } else {
      controller.beginQuickExit(switcher.sessionId);
    }
    _activateWindow(target);

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final cleanupDelay = reduceMotion
        ? Duration.zero
        : expanded
        ? Motion.windowSwitcherCollapse
        : Motion.windowSwitcherQuick;
    if (cleanupDelay == Duration.zero) {
      controller.clear(switcher.sessionId);
      return;
    }
    _windowSwitcherCleanupTimer?.cancel();
    _windowSwitcherCleanupTimer = Timer(cleanupDelay, () {
      if (mounted) {
        controller.clear(switcher.sessionId);
      }
    });
  }

  void _cancelWindowSwitcher() {
    _windowSwitcherHoldTimer?.cancel();
    _windowSwitcherHoldTimer = null;
    _windowSwitcherCleanupTimer?.cancel();
    _windowSwitcherCleanupTimer = null;
    ref.read(desktopWindowSwitcherProvider.notifier).cancel();
  }

  void _toggleOverview(int? preferredMonitorId) {
    ref.read(clipboardTrayProvider.notifier).close();
    _panelHoverController.reset();
    _applicationSearchFocusNode.unfocus();

    final workspaceState = ref.read(desktopWorkspaceProvider);
    final workspace = ref.read(desktopWorkspaceProvider.notifier);
    if (workspaceState.overviewActive) {
      _activateOverviewSelection();
      return;
    }

    final viewSize = workspaceState.viewSize.isEmpty
        ? MediaQuery.sizeOf(context)
        : workspaceState.viewSize;
    final displayLayout = ref.read(deskDisplayLayoutProvider);
    final shellState = ref.read(referenceShellProvider);
    final target = DesktopOverviewTarget.resolve(
      viewSize: viewSize,
      displayLayout: displayLayout,
      windows: shellState.desk.openAppWindows,
      workspace: workspaceState,
      foregroundObjectId: shellState.deskForegroundObjectId,
      preferredMonitorId: preferredMonitorId,
      allowEmpty: true,
    );
    if (target == null) {
      return;
    }

    workspace.closePanels();
    workspace.toggleOverview(
      monitorId: target.monitorId,
      bounds: Rect.fromLTRB(
        target.bounds.left,
        target.bounds.top + DeskStripLayout.reserved,
        target.bounds.right,
        target.bounds.bottom,
      ),
      backgroundBounds: target.backgroundBounds,
      objectIds: target.objectIds,
      selectedObjectId: shellState.deskForegroundObjectId,
    );
  }

  void _moveOverviewSelection(DesktopOverviewDirection direction) {
    final moved = ref
        .read(desktopWorkspaceProvider.notifier)
        .moveOverviewSelection(direction);
    if (moved) {
      ref.read(hapticsServiceProvider).pulse();
    }
  }

  void _activateOverviewSelection() {
    final overview = ref.read(desktopWorkspaceProvider).overview;
    if (overview == null) {
      return;
    }
    final selectedObjectId = overview.selectedObjectId;
    if (selectedObjectId == null) {
      _dismissOverview();
      return;
    }
    for (final window in ref.read(referenceShellProvider).desk.openAppWindows) {
      if (window.objectId == selectedObjectId) {
        _activateWindow(window);
        return;
      }
    }
    ref.read(desktopWorkspaceProvider.notifier).closeOverview();
  }

  void _dismissOverview() {
    _cancelPendingWorkspaceRequest();
    ref.read(desktopWorkspaceProvider.notifier).closeOverview();
  }

  /// Selects a workspace card. The overview closes by zooming into it once
  /// the compositor has made it active.
  void _selectOverviewWorkspace(int monitorId, int workspaceId) {
    final workspace = ref.read(desktopWorkspaceProvider);
    if (workspace.overview == null) {
      return;
    }
    if (workspace.activeWorkspaceFor(monitorId) == workspaceId) {
      _dismissOverview();
      return;
    }
    _requestWorkspace(monitorId, workspaceId);
  }

  void _addDesk() {
    final settings = ref.read(shellSettingsProvider.notifier);
    final layout = ref.read(shellSettingsProvider).layout;
    if (!layout.workspacesEnabled) {
      settings.setWorkspaceCount(2);
      settings.setWorkspacesEnabled(true);
    } else {
      settings.setWorkspaceCount(layout.workspaceCount + 1);
    }
  }

  /// Its windows move to the desk before it, on every monitor.
  void _removeDesk(int desk) {
    final bridge = ref.read(larksBridgeProvider);
    final workspace = ref.read(desktopWorkspaceProvider);
    for (final window in ref.read(referenceShellProvider).desk.openAppWindows) {
      final at = workspace.placements[window.objectId]?.workspaceId ?? -1;
      final next = deskAfterRemoval(at, removed: desk);
      if (at < 1 || next == at) continue;
      bridge.moveWindowToWorkspace(window, workspaceId: next, follow: false);
    }
    for (final MapEntry(key: monitor, value: at)
        in workspace.activeWorkspaces.entries) {
      final next = deskAfterRemoval(at, removed: desk);
      if (next != at) {
        bridge.switchWorkspace(monitorId: monitor, workspaceId: next);
      }
    }
    ref
        .read(shellSettingsProvider.notifier)
        .setWorkspaceCount(workspace.workspaceCount - 1);
  }

  void _requestWorkspace(int monitorId, int workspaceId, {int? objectId}) {
    _pendingWorkspaceRequest = (
      monitorId: monitorId,
      workspaceId: workspaceId,
      objectId: objectId,
    );
    // A request the compositor rejects must not complete much later, after
    // the user has moved on.
    _pendingWorkspaceRequestTimer?.cancel();
    _pendingWorkspaceRequestTimer = Timer(
      const Duration(seconds: 1),
      () => _pendingWorkspaceRequest = null,
    );
    ref
        .read(larksBridgeProvider)
        .switchWorkspace(monitorId: monitorId, workspaceId: workspaceId);
  }

  void _cancelPendingWorkspaceRequest() {
    _pendingWorkspaceRequestTimer?.cancel();
    _pendingWorkspaceRequestTimer = null;
    _pendingWorkspaceRequest = null;
  }

  void _completePendingWorkspaceRequest() {
    final request = _pendingWorkspaceRequest;
    if (request == null || !mounted) {
      return;
    }
    final workspace = ref.read(desktopWorkspaceProvider);
    if (workspace.activeWorkspaceFor(request.monitorId) !=
        request.workspaceId) {
      return;
    }
    _cancelPendingWorkspaceRequest();
    final objectId = request.objectId;
    if (objectId != null) {
      for (final window
          in ref.read(referenceShellProvider).desk.openAppWindows) {
        if (window.objectId == objectId) {
          _activateWindow(window);
          return;
        }
      }
    }
    ref.read(desktopWorkspaceProvider.notifier).closeOverview();
  }

  void _openLauncher() {
    if (ref.read(desktopLauncherProvider) == null) return;
    ref.read(clipboardTrayProvider.notifier).close();
    final workspace = ref.read(desktopWorkspaceProvider);
    if (!workspace.overviewActive && !workspace.launcherOpen) {
      _panelHoverController.beginOpening();
    } else {
      _panelHoverController.cancelClose();
    }
    ref
        .read(desktopWorkspaceProvider.notifier)
        .showPanel(DesktopPanel.launcher);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _applicationSearchFocusNode.requestFocus();
      }
    });
  }

  void _toggleLauncher() {
    if (ref.read(desktopWorkspaceProvider).launcherOpen) {
      _closePanels();
      return;
    }
    _openLauncher();
  }

  void _closePanels() {
    _panelHoverController.reset();
    ref.read(desktopWorkspaceProvider.notifier).closePanels();
    _applicationSearchFocusNode.unfocus();
  }

  void _openDashboard() {
    ref.read(clipboardTrayProvider.notifier).close();
    final workspace = ref.read(desktopWorkspaceProvider);
    if (!workspace.overviewActive && !workspace.dashboardOpen) {
      _panelHoverController.beginOpening();
    } else {
      _panelHoverController.cancelClose();
    }
    _applicationSearchFocusNode.unfocus();
    ref
        .read(desktopDashboardAnchorProvider.notifier)
        .set(ref.read(deskServicesProvider).dashboardAnchor);
    ref
        .read(desktopWorkspaceProvider.notifier)
        .showPanel(DesktopPanel.dashboard);
    // BlueZ is signal-driven and already initialized at the shell root. Power
    // modes have no equivalent subscription, so only refresh a stale cache.
    unawaited(ref.read(desktopPowerModesProvider.notifier).refreshIfStale());
  }

  void _toggleDashboard() {
    if (ref.read(desktopWorkspaceProvider).dashboardOpen) {
      _closePanels();
      return;
    }
    _openDashboard();
  }

  void _onCommand(DesktopCommand command, int? monitorId) {
    switch (command) {
      case DesktopCommand.calendar || DesktopCommand.media:
        final panel = command == DesktopCommand.media
            ? DesktopPanel.media
            : DesktopPanel.calendar;
        final open = ref.read(desktopWorkspaceProvider).panel == panel;
        _closePanels();
        if (open) return;
        ref.read(clipboardTrayProvider.notifier).close();
        ref.read(desktopWorkspaceProvider.notifier).showPanel(panel);
      case DesktopCommand.clipboard:
        _toggleClipboardTray(monitorId);
      case DesktopCommand.overview:
        _closePanels();
        _toggleOverview(monitorId);
    }
  }

  void _openSettings() => _openSettingsPage(null);

  void _openPowerSettings() => _openSettingsPage('battery');

  void _openSettingsPage(String? page) {
    _closePanels();
    ref.read(larksBridgeProvider).launchApplication(<String>[
      'larks-phone-settings',
      ?page,
    ]);
  }

  void _cancelPanelClose() {
    _panelHoverController.cancelClose();
  }

  void _schedulePanelClose() {
    _panelHoverController.scheduleClose();
  }

  Future<void> _launchApp(DesktopApp app) async {
    _closePanels();
    ref
        .read(applicationRecentsProvider.notifier)
        .record(desktopApplicationRecentId(app.id));
    final launcher = ref.read(appLauncherProvider);
    // Opened from a desk, an app running on the phone comes to the desk.
    if (ref.read(phoneDeskProvider) != null) {
      final shell = ref.read(referenceShellProvider);
      final onPhone = launcher.findOpenWindow(app, shell.openAppWindows);
      if (onPhone != null) {
        ref.read(referenceShellProvider.notifier).moveToDesk(onPhone);
        return;
      }
    }
    if (goToOtherDesk(ref, app)) return;
    await launcher.launch(app);
  }

  void _launchLocalApp(LocalFlutterApplication app) {
    _closePanels();
    ref
        .read(applicationRecentsProvider.notifier)
        .record(localApplicationRecentId(app.id));
    final displayLayout = ref.read(deskDisplayLayoutProvider);
    final mainOutput = displayLayout?.mainOutput;
    final workspace = ref.read(desktopWorkspaceProvider);
    final viewSize = workspace.viewSize.isEmpty
        ? MediaQuery.sizeOf(context)
        : workspace.viewSize;
    final availableBounds = mainOutput == null
        ? Offset.zero & viewSize
        : displayLayout!.workAreaOf(mainOutput);
    ref
        .read(localFlutterApplicationLauncherProvider)
        .launch(
          app.id,
          availableBounds: availableBounds,
          title: app.titleFor(context),
        );
  }

  void _activateWindow(LarksWindow window) {
    final workspace = ref.read(desktopWorkspaceProvider);
    final placement = workspace.placements[window.objectId];
    if (placement != null &&
        !placement.minimized &&
        placement.monitorId >= 0 &&
        !workspace.isPlacementOnActiveWorkspace(placement)) {
      _requestWorkspace(
        placement.monitorId,
        placement.workspaceId,
        objectId: window.objectId,
      );
      return;
    }
    _cancelPendingWorkspaceRequest();
    ref.read(desktopVisibleProvider.notifier).restore();
    ref.read(desktopWorkspaceProvider.notifier).activate(window.objectId);
    ref.read(referenceShellProvider.notifier).focusWindow(window);
  }

  void _handleOverviewBarrierTap(Offset position) {
    final workspace = ref.read(desktopWorkspaceProvider);
    final overview = workspace.overview;
    if (overview == null) return;
    if (overview.backgroundBounds.contains(position)) {
      // Beside the freely placed windows, a click goes back to them.
      ref.read(desktopWorkspaceProvider.notifier).closeOverview();
      return;
    }
    final windowsById = <int, LarksWindow>{
      for (final window in ref.read(referenceShellProvider).desk.openAppWindows)
        window.objectId: window,
    };
    final target = desktopWindowAtPosition(
      position: position,
      workspace: workspace,
      windowsById: windowsById,
    );
    _cancelPendingWorkspaceRequest();
    ref.read(desktopWorkspaceProvider.notifier).closeOverview();
    if (target != null) {
      _activateWindow(target);
    }
  }

  void _beginOverviewDrag(LarksWindow window) {
    ref
        .read(desktopWorkspaceProvider.notifier)
        .beginOverviewDrag(window.objectId);
  }

  void _updateOverviewDrag(LarksWindow window, Offset delta) {
    final overview = ref.read(desktopWorkspaceProvider).overview;
    if (overviewDragPointer case final pointer? when overview != null) {
      ref
          .read(desktopWorkspaceProvider.notifier)
          .carryOverview(
            window.objectId,
            pointer,
            delta,
            shrink: (whole) => DeskStripLayout.shrink(
              pointer.dy,
              area: overview.bounds.shift(
                const Offset(0, -DeskStripLayout.reserved),
              ),
              window: whole,
            ),
          );
      return;
    }
    ref
        .read(desktopWorkspaceProvider.notifier)
        .moveOverviewBy(window.objectId, delta);
  }

  void _endOverviewDrag(LarksWindow window) {
    if (_dropOnDesk(window)) {
      return;
    }
    final layout = ref.read(deskDisplayLayoutProvider);
    final outputBounds = <int, Rect>{
      for (final output in layout?.outputs ?? const <DisplayOutput>[])
        output.monitorId: output.logicalRect,
    };
    final transferred = ref
        .read(desktopWorkspaceProvider.notifier)
        .endOverviewDrag(
          window.objectId,
          outputBounds: outputBounds,
          workAreas: layout?.workAreasByMonitor() ?? const <int, Rect>{},
        );
    if (transferred) {
      final placement = ref
          .read(desktopWorkspaceProvider)
          .placements[window.objectId];
      ref.read(referenceShellProvider.notifier).focusWindow(window);
      if (placement != null) {
        ref
            .read(larksBridgeProvider)
            .configureWindow(window, placement.contentRect);
      }
    }
  }

  /// A window dropped on one of the desks at the top of the overview.
  bool _dropOnDesk(LarksWindow window) {
    final workspace = ref.read(desktopWorkspaceProvider);
    final overview = workspace.overview;
    final pointer = overviewDragPointer;
    if (overview == null || pointer == null || !workspace.workspacesEnabled) {
      return false;
    }
    final desk = DeskStripLayout.deskAt(
      pointer,
      monitor: overview.backgroundBounds,
      area: overview.bounds.shift(const Offset(0, -DeskStripLayout.reserved)),
      count: workspace.workspaceCount,
    );
    if (desk == null) return false;
    final controller = ref.read(desktopWorkspaceProvider.notifier);
    controller.cancelOverviewDrag(window.objectId);
    if (desk != workspace.placements[window.objectId]?.workspaceId) {
      controller.leaveOverview(window.objectId);
      ref
          .read(larksBridgeProvider)
          .moveWindowToWorkspace(
            window,
            monitorId: overview.monitorId,
            workspaceId: desk,
            follow: false,
          );
    }
    return true;
  }

  void _cancelOverviewDrag(LarksWindow window) {
    ref
        .read(desktopWorkspaceProvider.notifier)
        .cancelOverviewDrag(window.objectId);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(desktopWindowCoordinatorProvider);
    ref.listen<Map<int, int>>(
      desktopWorkspaceProvider.select((state) => state.activeWorkspaces),
      (_, _) => scheduleMicrotask(_completePendingWorkspaceRequest),
    );
    ref.listen<LarksWindow?>(deskWindowRequestProvider, (_, window) {
      if (window == null) return;
      scheduleMicrotask(() {
        if (!mounted) return;
        ref.read(deskWindowRequestProvider.notifier).done();
        _activateWindow(window);
      });
    });
    ref.listen<(int?, int)>(
      referenceShellProvider.select(
        // An app that is asked for again is in front already, for the
        // compositor, and comes up over the others all the same.
        (state) =>
            (state.deskForegroundObjectId, state.desk.activationRevision),
      ),
      (_, foreground) {
        final (next, _) = foreground;
        final desktop = ref.read(desktopWorkspaceProvider);
        final nextPlacement = next == null ? null : desktop.placements[next];
        if (next != null &&
            !desktop.overviewActive &&
            nextPlacement?.minimized != true) {
          ref.read(desktopWorkspaceProvider.notifier).activate(next);
        }
      },
    );
    final desktop = ref
        .watch(desktopWorkspaceProvider.select(DesktopSceneWorkspace.new))
        .state;
    final livePlacementObjectIds = <int>{
      for (final placement in desktop.placements.values)
        if (placement.dragging) placement.objectId,
    };
    final windows = ref
        .watch(
          referenceShellProvider.select(
            (state) =>
                DesktopSceneWindows(state.desk.windows, livePlacementObjectIds),
          ),
        )
        .windows;
    final layerSurfaces = ref
        .watch(
          referenceShellProvider.select(
            (state) => DesktopSceneLayerSurfaces(state.desk.layerSurfaces),
          ),
        )
        .layerSurfaces;
    final animations = ref.watch(
      shellSettingsProvider.select((settings) => settings.animations),
    );
    final minimizedWindowPlacement = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.layout.minimizedWindowPlacement,
      ),
    );
    final windowSwitcher = ref.watch(desktopWindowSwitcherProvider);
    final nativeDisplayLayout = ref.watch(deskDisplayLayoutProvider);
    // LARKS_SHELL_DEV_LAYOUT lets the shell run as an ordinary Wayland client
    // (no native bridge) while still rendering layout-dependent chrome such
    // as the system bar, for styling work without restarting larksd.
    final displayLayout =
        nativeDisplayLayout ??
        (ref.watch(startupEnvironmentProvider).flag('LARKS_SHELL_DEV_LAYOUT')
            ? DisplayLayout.fallback(
                MediaQuery.sizeOf(context),
                MediaQuery.devicePixelRatioOf(context),
              )
            : null);
    final shellOutput = displayLayout?.systemBarOutput;
    final mainOutput = displayLayout?.mainOutput;

    final scene = DefaultTextStyle(
      style: context.shellTheme.text.base,
      child: ColoredBox(
        color: context.shellColors.background,
        child: LayoutBuilder(
          builder: (context, constraints) => DesktopOverviewKeyboard(
            active: desktop.overviewActive,
            onNavigate: _moveOverviewSelection,
            onActivate: _activateOverviewSelection,
            onDismiss: _dismissOverview,
            child: DesktopScene(
              viewSize: constraints.biggest,
              windows: windows,
              layerSurfaces: layerSurfaces,
              desktop: desktop,
              closeEffect:
                  animations.windowCloseEffect == DesktopWindowCloseEffect.none
                  ? DesktopWindowCloseEffect.none
                  : DesktopWindowCloseEffect.fade,
              minimizedWindowPlacement: minimizedWindowPlacement,
              panelTravel: animations.panelTravel,
              panelDurationScale: animations.durationScale,
              windowSwitcher: windowSwitcher,
              displayLayout: displayLayout,
              showFrameTimingOverlay: ref.watch(
                shellFrameTimingOverlayProvider,
              ),
              shellOutputRect: shellOutput?.logicalRect,
              mainOutputRect: mainOutput?.logicalRect,
              applicationSearchFocusNode: _applicationSearchFocusNode,
              onOpenLauncher: _openLauncher,
              onDismissPanel: _closePanels,
              onOpenDashboard: _openDashboard,
              onToggleDashboard: _toggleDashboard,
              onCommand: _onCommand,
              onOpenSettings: _openSettings,
              onOpenPowerSettings: _openPowerSettings,
              onToggleLauncher: _toggleLauncher,
              onCancelPanelClose: _cancelPanelClose,
              onSchedulePanelClose: _schedulePanelClose,
              onPanelOpened: _panelHoverController.openingCompleted,
              onLaunchApp: _launchApp,
              onOpenShortcutSettings: () =>
                  _openSettingsPage('system.hardkeys.shortcuts'),
              onLaunchLocalApp: _launchLocalApp,
              onActivateWindow: _activateWindow,
              onCloseWindow: ref
                  .read(referenceShellProvider.notifier)
                  .closeWindow,
              onOverviewBarrierTap: _handleOverviewBarrierTap,
              onSelectOverviewWorkspace: _selectOverviewWorkspace,
              onAddDesk: _addDesk,
              onRemoveDesk: _removeDesk,
              onBeginOverviewDrag: _beginOverviewDrag,
              onUpdateOverviewDrag: _updateOverviewDrag,
              onEndOverviewDrag: _endOverviewDrag,
              onCancelOverviewDrag: _cancelOverviewDrag,
              onCloseLeaseComplete: ref
                  .read(larksBridgeProvider)
                  .completeWindowClose,
            ),
          ),
        ),
      ),
    );
    return ShellActionsBinding(
      actions: <ShellAction>[
        ...ref.watch(desktopActionsProvider),
        ColorTuningAction(ref.read(colorTuningProvider.notifier).toggle),
        ShortcutListAction(
          ref.read(desktopShortcutListProvider.notifier).toggle,
        ),
        LockPreviewAction(ref.read(deskLockPreviewProvider.notifier).toggle),
      ],
      services: DesktopShellServices(
        ref: ref,
        onOpenPowerSettings: _openPowerSettings,
        onToggleLauncher: _toggleLauncher,
        onOpenDashboard: _openDashboard,
        onToggleDashboard: _toggleDashboard,
        onCommand: _onCommand,
      ),
      child: scene,
    );
  }
}
