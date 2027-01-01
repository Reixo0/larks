import 'dart:async';
import 'dart:math' as math;

import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/environment.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/rendering.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/surface_hosting.dart';
import 'package:larks_flutter_sdk/surfaces.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/output/phone_desk.dart';
import '../core/shell_plugin_services.dart';
import 'default_shell/panel_composition.dart';
import '../core/state/clipboard_tray.dart';
import '../core/state/desktop_visibility.dart';
import 'state/desktop_window_switcher.dart';
import 'clipboard/clipboard_tray_layer.dart';
import 'window_effects/desktop_visibility_transition.dart';
import 'window_effects/desktop_window_reveal.dart';
import '../dev/shell_frame_time_overlay.dart';
import 'desktop_background_menu.dart';
import 'desktop_held_layers.dart';
import 'desktop_home_layout.dart';
import 'desktop_minimize_layer_handoff.dart';
import 'home/desk_carried.dart';
import 'home/desktop_home.dart';
import 'desktop_desk_strip.dart';
import 'desktop_overview_chrome.dart';
import 'desktop_panel_overlay.dart';
import 'desktop_pixel_alignment.dart';
import 'desktop_scene_layers.dart';
import 'desktop_window_band.dart';
import 'desktop_window_previews.dart';
import 'desktop_window_snapping.dart';
import 'desktop_window_frame.dart';
import 'desktop_window_layers.dart';
import 'desktop_window_switcher_bounds.dart';
import 'desktop_windows_only_scene.dart';
import 'desktop_shortcut_list.dart';
import '../phone/lock/desk_lock_preview.dart';
import 'desktop_workspace.dart';
import 'color_tuning/color_tuning_panel.dart';
import 'retained_animated_positioned.dart';
import 'system_tray_module.dart';

typedef _DesktopSceneTopology = ({
  Map<int, LarksWindow> windowsById,
  List<LarksWindow> popupSurfaces,
  List<DesktopWindowPlacement> placements,
  int topZ,
});

class _DesktopSceneTopologyCache {
  const _DesktopSceneTopologyCache({
    required this.windows,
    required this.placementMap,
    required this.topology,
  });

  final List<LarksWindow> windows;
  final Map<int, DesktopWindowPlacement> placementMap;
  final _DesktopSceneTopology topology;

  bool matches(
    List<LarksWindow> windows,
    Map<int, DesktopWindowPlacement> placementMap,
  ) {
    return identical(this.windows, windows) &&
        identical(this.placementMap, placementMap);
  }
}

typedef _DesktopHomeSceneLayout = ({Map<int, Rect> windowFrames});

typedef _DesktopHomePlacementSignature = ({
  Rect frame,
  int monitorId,
  int z,
  bool fullscreen,
  bool serverSideDecorated,
});

class _DesktopHomeLayoutCache {
  _DesktopHomeLayoutCache({
    required this.viewSize,
    required this.displayLayout,
    required this.minimizedWindowPlacement,
    required Iterable<DesktopWindowPlacement> placements,
    required List<Rect> occupiedBounds,
    required this.layout,
  }) : minimizedPlacements = <int, _DesktopHomePlacementSignature>{
         for (final placement in placements)
           if (placement.minimized)
             placement.objectId: (
               frame: placement.frame,
               monitorId: placement.monitorId,
               z: placement.z,
               fullscreen: placement.fullscreen,
               serverSideDecorated: placement.serverSideDecorated,
             ),
       },
       occupiedBounds = List.unmodifiable(occupiedBounds);

  final Size viewSize;
  final DisplayLayout? displayLayout;
  final MinimizedWindowPlacement minimizedWindowPlacement;
  final Map<int, _DesktopHomePlacementSignature> minimizedPlacements;
  final List<Rect> occupiedBounds;
  final _DesktopHomeSceneLayout layout;

  bool matches({
    required Size viewSize,
    required DisplayLayout? displayLayout,
    required MinimizedWindowPlacement minimizedWindowPlacement,
    required Iterable<DesktopWindowPlacement> placements,
    required List<Rect> occupiedBounds,
  }) {
    if (this.viewSize != viewSize ||
        !identical(this.displayLayout, displayLayout) ||
        this.minimizedWindowPlacement != minimizedWindowPlacement) {
      return false;
    }

    var minimizedCount = 0;
    for (final placement in placements) {
      if (!placement.minimized) {
        continue;
      }
      minimizedCount += 1;
      final cached = minimizedPlacements[placement.objectId];
      if (cached == null ||
          cached.frame != placement.frame ||
          cached.monitorId != placement.monitorId ||
          cached.z != placement.z ||
          cached.fullscreen != placement.fullscreen ||
          cached.serverSideDecorated != placement.serverSideDecorated) {
        return false;
      }
    }
    if (minimizedCount != minimizedPlacements.length) {
      return false;
    }

    return listEquals(this.occupiedBounds, occupiedBounds);
  }
}

String _desktopHomeWindowKey(int objectId) => 'home-window:$objectId';

_DesktopHomeSceneLayout _layoutDesktopHome({
  required Size viewSize,
  required DisplayLayout? displayLayout,
  required MinimizedWindowPlacement minimizedWindowPlacement,
  required Iterable<DesktopWindowPlacement> placements,
  required List<Rect> occupiedBounds,
}) {
  final canvas = Offset.zero & viewSize;
  if (canvas.isEmpty) {
    return (windowFrames: const <int, Rect>{});
  }

  final minimized =
      placements
          .where((placement) => placement.minimized)
          .toList(growable: false)
        ..sort((left, right) {
          final zOrder = left.z.compareTo(right.z);
          return zOrder != 0 ? zOrder : left.objectId.compareTo(right.objectId);
        });
  final nativeOutputs = displayLayout?.outputs ?? const <DisplayOutput>[];
  final outputAreas = <({int monitorId, Rect bounds})>[
    for (final output in nativeOutputs)
      if ((displayLayout?.workAreaOf(output) ?? output.logicalRect).intersect(
            canvas,
          )
          case final bounds when !bounds.isEmpty)
        (monitorId: output.monitorId, bounds: bounds),
  ];
  if (outputAreas.isEmpty) {
    outputAreas.add((
      monitorId: minimized.isEmpty ? 0 : minimized.first.monitorId,
      bounds: canvas,
    ));
  }
  final mainMonitorId =
      displayLayout?.mainOutput?.monitorId ?? outputAreas.first.monitorId;
  final fallbackArea = outputAreas.firstWhere(
    (area) => area.monitorId == mainMonitorId,
    orElse: () => outputAreas.first,
  );
  final placementsByMonitor = <int, List<DesktopWindowPlacement>>{};
  for (final placement in minimized) {
    ({int monitorId, Rect bounds})? area;
    for (final candidate in outputAreas) {
      if (candidate.monitorId == placement.monitorId) {
        area = candidate;
        break;
      }
    }
    if (area == null) {
      for (final candidate in outputAreas) {
        if (candidate.bounds.contains(placement.frame.center)) {
          area = candidate;
          break;
        }
      }
    }
    area ??= fallbackArea;
    placementsByMonitor
        .putIfAbsent(area.monitorId, () => <DesktopWindowPlacement>[])
        .add(placement);
  }

  final windowFrames = <int, Rect>{};
  final showMinimizedWindowsOnDesktop =
      minimizedWindowPlacement == MinimizedWindowPlacement.desktop;
  for (final area in outputAreas) {
    final outputWindows = showMinimizedWindowsOnDesktop
        ? placementsByMonitor[area.monitorId] ??
              const <DesktopWindowPlacement>[]
        : const <DesktopWindowPlacement>[];
    final denseWindowMode = DesktopHomeLayout.usesDenseWindowMode(
      outputWindows.length,
    );
    final frames = DesktopHomeLayout.arrange(
      bounds: _unoccupiedDesktopArea(area.bounds, occupiedBounds),
      dense: denseWindowMode,
      items: <DesktopHomeLayoutItem>[
        for (final placement in outputWindows)
          DesktopHomeLayoutItem(
            id: _desktopHomeWindowKey(placement.objectId),
            contentAspectRatio:
                placement.contentRect.width / placement.contentRect.height,
            frameInset: placement.serverSideDecorated
                ? DesktopMetrics.frameBorder
                : 0.0,
          ),
      ],
    );
    for (final placement in outputWindows) {
      final frame = frames[_desktopHomeWindowKey(placement.objectId)];
      if (frame != null) {
        windowFrames[placement.objectId] = frame;
      }
    }
  }
  if (!showMinimizedWindowsOnDesktop) {
    for (final placement in minimized) {
      // Faded out where it stands, ready to come back there.
      windowFrames[placement.objectId] = placement.frame;
    }
  }
  return (windowFrames: Map<int, Rect>.unmodifiable(windowFrames));
}

class DesktopScene extends ConsumerStatefulWidget {
  const DesktopScene({
    super.key,
    required this.viewSize,
    required this.windows,
    required this.layerSurfaces,
    required this.desktop,
    required this.closeEffect,
    required this.minimizedWindowPlacement,
    required this.panelTravel,
    required this.panelDurationScale,
    required this.windowSwitcher,
    required this.displayLayout,
    required this.showFrameTimingOverlay,
    required this.shellOutputRect,
    required this.mainOutputRect,
    required this.applicationSearchFocusNode,
    required this.onOpenLauncher,
    required this.onDismissPanel,
    required this.onOpenDashboard,
    required this.onToggleDashboard,
    required this.onCommand,
    required this.onOpenSettings,
    required this.onOpenPowerSettings,
    required this.onToggleLauncher,
    required this.onCancelPanelClose,
    required this.onSchedulePanelClose,
    required this.onPanelOpened,
    required this.onLaunchApp,
    required this.onOpenShortcutSettings,
    required this.onLaunchLocalApp,
    required this.onActivateWindow,
    required this.onCloseWindow,
    required this.onOverviewBarrierTap,
    required this.onSelectOverviewWorkspace,
    required this.onAddDesk,
    required this.onRemoveDesk,
    required this.onBeginOverviewDrag,
    required this.onUpdateOverviewDrag,
    required this.onEndOverviewDrag,
    required this.onCancelOverviewDrag,
    required this.onCloseLeaseComplete,
  });

  final Size viewSize;
  final List<LarksWindow> windows;
  final List<LarksWindow> layerSurfaces;
  final DesktopWorkspaceState desktop;
  final DesktopWindowCloseEffect closeEffect;
  final MinimizedWindowPlacement minimizedWindowPlacement;
  final double panelTravel;
  final double panelDurationScale;
  final DesktopWindowSwitcherState? windowSwitcher;
  final DisplayLayout? displayLayout;
  final bool showFrameTimingOverlay;
  final Rect? shellOutputRect;
  final Rect? mainOutputRect;
  final FocusNode applicationSearchFocusNode;
  final VoidCallback onOpenLauncher;
  final VoidCallback onDismissPanel;
  final VoidCallback onOpenDashboard;
  final VoidCallback onToggleDashboard;
  final void Function(DesktopCommand command, int? monitorId) onCommand;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenPowerSettings;
  final VoidCallback onToggleLauncher;
  final VoidCallback onCancelPanelClose;
  final VoidCallback onSchedulePanelClose;
  final VoidCallback onPanelOpened;
  final ValueChanged<DesktopApp> onLaunchApp;
  final VoidCallback onOpenShortcutSettings;
  final ValueChanged<LocalFlutterApplication> onLaunchLocalApp;
  final ValueChanged<LarksWindow> onActivateWindow;
  final ValueChanged<LarksWindow> onCloseWindow;
  final ValueChanged<Offset> onOverviewBarrierTap;
  final void Function(int monitorId, int workspaceId) onSelectOverviewWorkspace;
  final VoidCallback onAddDesk;
  final ValueChanged<int> onRemoveDesk;
  final ValueChanged<LarksWindow> onBeginOverviewDrag;
  final void Function(LarksWindow window, Offset delta) onUpdateOverviewDrag;
  final ValueChanged<LarksWindow> onEndOverviewDrag;
  final ValueChanged<LarksWindow> onCancelOverviewDrag;
  final ValueChanged<int> onCloseLeaseComplete;

  @override
  ConsumerState<DesktopScene> createState() => _DesktopSceneState();
}

class _DesktopSceneState extends ConsumerState<DesktopScene> {
  final Map<int, ClosingDesktopWindow> _closingWindows =
      <int, ClosingDesktopWindow>{};
  final Map<int, Rect> _minimizedPlacementExitFrames = <int, Rect>{};
  // Overview and restore move minimized windows between sibling scene planes.
  // Retain the whole frame subtree so its position and opacity tweens survive.
  final Map<int, GlobalKey> _windowFrameKeys = <int, GlobalKey>{};
  final DesktopWindowRevealMountRegistry _windowRevealRegistry =
      DesktopWindowRevealMountRegistry();
  late final DesktopMinimizeLayerHandoffController _minimizeLayerHandoff;
  late final DesktopMinimizedPlacementTransitionController
  _minimizedPlacementTransition;
  int _nextCloseId = 1;
  _DesktopHomeLayoutCache? _homeLayoutCache;
  _DesktopSceneTopologyCache? _topologyCache;
  DesktopShellServices? _surfaceServices;
  late final DeskServices _deskServices = ref.read(deskServicesProvider);

  /// The bar stays over a full-screen window until it has slid away.
  Timer? _barDepartureTimer;
  static const _barDeparture = Duration(milliseconds: 220);
  List<LarksWindow>? _heldLayersSource;
  Map<int, List<LarksWindow>> _heldLayers = const <int, List<LarksWindow>>{};

  @override
  void initState() {
    super.initState();
    _minimizeLayerHandoff = DesktopMinimizeLayerHandoffController(
      handoffDelay: Motion.desktopWindowLayerHandoff,
      desktopEntryDuration: Motion.desktopWindowWidgetEnter,
      onChanged: () {
        if (mounted) {
          setState(() {});
        }
      },
    );
    _minimizedPlacementTransition =
        DesktopMinimizedPlacementTransitionController(
          duration: Motion.desktopWindowPlacementTransition,
          onChanged: () {
            if (!mounted) {
              return;
            }
            _minimizedPlacementExitFrames.removeWhere(
              (objectId, _) =>
                  !_minimizedPlacementTransition.exitsDesktop(objectId),
            );
            setState(() {});
          },
        );
  }

  /// Layer surfaces held by windows, which are drawn in their window's slot
  /// instead of in their layer plane.
  Map<int, List<LarksWindow>> _cachedHeldLayers(
    List<LarksWindow> layerSurfaces,
  ) {
    if (!identical(_heldLayersSource, layerSurfaces)) {
      _heldLayersSource = layerSurfaces;
      _heldLayers = desktopHeldLayersByWindow(layerSurfaces);
    }
    return _heldLayers;
  }

  _DesktopSceneTopology _cachedTopology({
    required List<LarksWindow> windows,
    required Map<int, DesktopWindowPlacement> placementMap,
  }) {
    final cached = _topologyCache;
    if (cached != null && cached.matches(windows, placementMap)) {
      return cached.topology;
    }
    final windowsById = <int, LarksWindow>{
      for (final window in windows) window.objectId: window,
    };
    final popupSurfaces = windows
        .where((window) => window.isPopupSurface)
        .toList(growable: false);
    final placements =
        placementMap.values
            .where((placement) => windowsById.containsKey(placement.objectId))
            .toList(growable: false)
          ..sort((a, b) => compareDesktopWindowStack(a, b, windowsById));
    final topology = (
      windowsById: windowsById,
      popupSurfaces: popupSurfaces,
      placements: placements,
      topZ: placements
          .where((placement) => !placement.minimized)
          .fold<int>(0, (value, placement) => math.max(value, placement.z)),
    );
    _topologyCache = _DesktopSceneTopologyCache(
      windows: windows,
      placementMap: placementMap,
      topology: topology,
    );
    return topology;
  }

  /// The scene's own copy of the workspace does not follow the panels, which
  /// would lay out every window again.
  void _panelChanged(bool? before, bool open) {
    _barDepartureTimer?.cancel();
    _barDepartureTimer = null;
    if (open || before != true || MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    _barDepartureTimer = Timer(_barDeparture, () {
      if (mounted) setState(() => _barDepartureTimer = null);
    });
  }

  @override
  void didUpdateWidget(covariant DesktopScene oldWidget) {
    super.didUpdateWidget(oldWidget);

    final activeObjectIds = <int>{
      for (final window in widget.windows) window.objectId,
    };
    _windowRevealRegistry.retainOnly(activeObjectIds);
    _windowFrameKeys.removeWhere(
      (objectId, _) => !activeObjectIds.contains(objectId),
    );
    _minimizeLayerHandoff.retainOnly(activeObjectIds);
    final animateMinimize = !MediaQuery.disableAnimationsOf(context);
    for (final placement in widget.desktop.placements.values) {
      final previous = oldWidget.desktop.placements[placement.objectId];
      if (!placement.minimized) {
        _minimizeLayerHandoff.cancel(placement.objectId);
      } else if (previous?.minimized == false) {
        _minimizeLayerHandoff.begin(
          placement.objectId,
          animate: animateMinimize,
        );
      }
    }
    final minimizedObjectIds = <int>{
      for (final placement in widget.desktop.placements.values)
        if (placement.minimized && activeObjectIds.contains(placement.objectId))
          placement.objectId,
    };
    _minimizedPlacementTransition.retainOnly(minimizedObjectIds);
    _minimizedPlacementExitFrames.removeWhere(
      (objectId, _) => !minimizedObjectIds.contains(objectId),
    );
    if (oldWidget.minimizedWindowPlacement != widget.minimizedWindowPlacement) {
      final settledObjectIds = minimizedObjectIds
          .where(
            (objectId) => !_minimizeLayerHandoff.keepsOnForeground(objectId),
          )
          .toSet();
      final toDesktop =
          widget.minimizedWindowPlacement == MinimizedWindowPlacement.desktop;
      if (toDesktop) {
        _minimizedPlacementExitFrames.clear();
        _minimizedPlacementTransition.begin(
          settledObjectIds,
          toDesktop: true,
          animate: animateMinimize,
        );
      } else if (animateMinimize) {
        final previousFrames =
            _homeLayoutCache?.layout.windowFrames ?? const <int, Rect>{};
        _minimizedPlacementExitFrames
          ..clear()
          ..addEntries(
            settledObjectIds
                .where(previousFrames.containsKey)
                .map(
                  (objectId) => MapEntry(objectId, previousFrames[objectId]!),
                ),
          );
        _minimizedPlacementTransition.begin(
          _minimizedPlacementExitFrames.keys,
          toDesktop: false,
          animate: true,
        );
      } else {
        _minimizedPlacementExitFrames.clear();
        _minimizedPlacementTransition.begin(
          const <int>[],
          toDesktop: false,
          animate: false,
        );
      }
    }
    for (final window in oldWidget.windows.where(
      (window) => window.isUserApp,
    )) {
      if (activeObjectIds.contains(window.objectId)) {
        continue;
      }
      final placement = oldWidget.desktop.placements[window.objectId];
      if (widget.closeEffect == DesktopWindowCloseEffect.none ||
          !window.isUserApp ||
          window.suppressAnimations ||
          placement == null ||
          placement.minimized) {
        widget.onCloseLeaseComplete(window.windowId);
        continue;
      }
      final frame = oldWidget.desktop.visualFrame(placement);
      if (frame.isEmpty) {
        widget.onCloseLeaseComplete(window.windowId);
        continue;
      }
      final closeId = _nextCloseId++;
      final outputClip = desktopOutputClip(
        activelyDragging: placement.dragging,
        outputRect: desktopOutputPixelGridForMonitor(
          oldWidget.displayLayout,
          placement.monitorId,
        )?.logicalRect,
      );
      _closingWindows[closeId] = ClosingDesktopWindow(
        id: closeId,
        window: window,
        frame: frame,
        fullscreen:
            placement.fullscreen &&
            !oldWidget.desktop.isInOverview(window.objectId),
        effect: widget.closeEffect,
        outputClip: outputClip,
      );
    }
  }

  void _completeCloseAnimation(int closeId) {
    if (!mounted) {
      return;
    }
    final closing = _closingWindows[closeId];
    if (closing == null) {
      return;
    }
    setState(() => _closingWindows.remove(closeId));
    widget.onCloseLeaseComplete(closing.window.windowId);
  }

  _DesktopHomeSceneLayout _cachedDesktopHomeLayout({
    required Size viewSize,
    required DisplayLayout? displayLayout,
    required MinimizedWindowPlacement minimizedWindowPlacement,
    required Iterable<DesktopWindowPlacement> placements,
    required List<Rect> occupiedBounds,
  }) {
    final cached = _homeLayoutCache;
    if (cached != null &&
        cached.matches(
          viewSize: viewSize,
          displayLayout: displayLayout,
          minimizedWindowPlacement: minimizedWindowPlacement,
          placements: placements,
          occupiedBounds: occupiedBounds,
        )) {
      return cached.layout;
    }
    final layout = _layoutDesktopHome(
      viewSize: viewSize,
      displayLayout: displayLayout,
      minimizedWindowPlacement: minimizedWindowPlacement,
      placements: placements,
      occupiedBounds: occupiedBounds,
    );
    _homeLayoutCache = _DesktopHomeLayoutCache(
      viewSize: viewSize,
      displayLayout: displayLayout,
      minimizedWindowPlacement: minimizedWindowPlacement,
      placements: placements,
      occupiedBounds: occupiedBounds,
      layout: layout,
    );
    return layout;
  }

  @override
  void dispose() {
    if (identical(_deskServices.current, _surfaceServices)) {
      _deskServices.current = null;
    }
    _barDepartureTimer?.cancel();
    _minimizeLayerHandoff.dispose();
    _minimizedPlacementTransition.dispose();
    _minimizedPlacementExitFrames.clear();
    for (final closing in _closingWindows.values) {
      widget.onCloseLeaseComplete(closing.window.windowId);
    }
    _closingWindows.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewSize = widget.viewSize;
    final windows = widget.windows;
    final layerSurfaces = widget.layerSurfaces;
    final heldLayers = _cachedHeldLayers(layerSurfaces);
    final desktop = widget.desktop;
    final displayLayout = widget.displayLayout;
    final minimizedWindowPlacement = widget.minimizedWindowPlacement;
    final showFrameTimingOverlay = widget.showFrameTimingOverlay;
    final shellOutputRect = widget.shellOutputRect;
    final mainOutputRect = widget.mainOutputRect;
    final applicationSearchFocusNode = widget.applicationSearchFocusNode;
    final onOpenLauncher = widget.onOpenLauncher;
    final onDismissPanel = widget.onDismissPanel;
    final onOpenDashboard = widget.onOpenDashboard;
    final onOpenSettings = widget.onOpenSettings;
    final onOpenPowerSettings = widget.onOpenPowerSettings;
    final onCancelPanelClose = widget.onCancelPanelClose;
    final onSchedulePanelClose = widget.onSchedulePanelClose;
    final onCloseWindow = widget.onCloseWindow;
    final onLaunchApp = widget.onLaunchApp;
    final onLaunchLocalApp = widget.onLaunchLocalApp;
    final onActivateWindow = widget.onActivateWindow;
    final onOverviewBarrierTap = widget.onOverviewBarrierTap;
    final onBeginOverviewDrag = widget.onBeginOverviewDrag;
    final onUpdateOverviewDrag = widget.onUpdateOverviewDrag;
    final onEndOverviewDrag = widget.onEndOverviewDrag;
    final onCancelOverviewDrag = widget.onCancelOverviewDrag;
    final topology = _cachedTopology(
      windows: windows,
      placementMap: desktop.placements,
    );
    final windowsById = topology.windowsById;
    final desktopVisible = ref.watch(desktopVisibleProvider);
    final popupSurfaces = topology.popupSurfaces;
    final placements = topology.placements
        .where(
          (placement) =>
              placement.minimized || desktop.isPlacementPresented(placement),
        )
        .toList(growable: false);
    final topZ = placements
        .where(
          (placement) =>
              !placement.minimized &&
              desktop.isPlacementOnActiveWorkspace(placement),
        )
        .fold<int>(0, (value, placement) => math.max(value, placement.z));
    if (desktopWindowsOnly) {
      return buildDesktopWindowsOnlyScene(
        context: context,
        viewSize: viewSize,
        displayLayout: displayLayout,
        layerSurfaces: layerSurfaces,
        heldLayers: heldLayers,
        desktop: desktop,
        desktopVisible: desktopVisible,
        minimizedWindowPlacement: minimizedWindowPlacement,
        minimizeLayerHandoff: _minimizeLayerHandoff,
        minimizedPlacementTransition: _minimizedPlacementTransition,
        minimizedPlacementExitFrames: _minimizedPlacementExitFrames,
        windowRevealRegistry: _windowRevealRegistry,
        windowFrameKeys: _windowFrameKeys,
        onActivateWindow: onActivateWindow,
        onCloseWindow: onCloseWindow,
        onBeginOverviewDrag: onBeginOverviewDrag,
        onUpdateOverviewDrag: onUpdateOverviewDrag,
        onEndOverviewDrag: onEndOverviewDrag,
        onCancelOverviewDrag: onCancelOverviewDrag,
        placements: placements,
        windowsById: windowsById,
        popupSurfaces: popupSurfaces,
        topZ: topZ,
      );
    }
    final surfaceLayout =
        displayLayout ??
        DisplayLayout.fallback(
          viewSize,
          MediaQuery.devicePixelRatioOf(context),
        );
    final surfaceSettings = ref.watch(shellSettingsProvider);
    final panelIsOpen = desktopWorkspaceProvider.select(
      (state) => state.panel != DesktopPanel.none,
    );
    ref.listen(panelIsOpen, _panelChanged);
    final panelOpen = ref.watch(panelIsOpen);
    final fullscreenMonitorIds = <int>{
      for (final placement in placements)
        if (placement.fullscreen &&
            !placement.minimized &&
            desktop.isPlacementOnActiveWorkspace(placement))
          placement.monitorId,
    };
    final surfaceEntries = resolveShellSurfaces(
      ref.watch(desktopSurfacesProvider),
      [
        for (final output in surfaceLayout.outputs)
          ShellSurfaceEnvironment(
            output: output,
            inputOnlyOutputNames: [
              for (final entry in surfaceLayout.outputs)
                if (entry.inputOnly) entry.name,
              // The phone's panel is no place for a desk's bar.
              ?ref.watch(phoneDeskProvider.select((desk) => desk?.phone.name)),
            ],
            workArea: surfaceLayout.workAreaOf(output),
            isMainOutput:
                output.monitorId == surfaceLayout.mainOutput?.monitorId,
            defaultOutputSelected: surfaceLayout.hostsDefaultShellSurface(
              output,
            ),
            workspaceId: desktop.activeWorkspaceFor(output.monitorId),
            fullscreen: fullscreenMonitorIds.contains(output.monitorId),
            barOverFullscreen:
                fullscreenMonitorIds.contains(output.monitorId) &&
                (panelOpen || _barDepartureTimer != null),
            overview: desktop.overviewActive,
            desktopVisible: desktopVisible,
            locked: ref.watch(
              referenceShellProvider.select((state) => state.lockLayerVisible),
            ),
            settings: surfaceSettings,
          ),
      ],
    );
    final nextSurfaceServices = DesktopShellServices(
      ref: ref,
      onOpenPowerSettings: onOpenPowerSettings,
      onToggleLauncher: widget.onToggleLauncher,
      onOpenDashboard: onOpenDashboard,
      onToggleDashboard: widget.onToggleDashboard,
      onCommand: widget.onCommand,
    );
    // Overview toggles and other scene changes rebuild every surface. Keeping
    // an equal adapter's identity stops ShellServicesScope from notifying and
    // lets a surface hand back its unchanged widget, so Flutter skips it.
    final surfaceServices = _surfaceServices == nextSurfaceServices
        ? _surfaceServices!
        : _surfaceServices = nextSurfaceServices;
    _deskServices.current = surfaceServices;
    Widget surfacePlane(ShellSurfaceLayer layer) => ShellSurfacePlane(
      key: ValueKey(layer),
      entries: surfaceEntries,
      layer: layer,
      services: surfaceServices,
    );
    final homeLayout = _cachedDesktopHomeLayout(
      viewSize: viewSize,
      displayLayout: displayLayout,
      minimizedWindowPlacement: minimizedWindowPlacement,
      placements: placements,
      occupiedBounds: [
        for (final entry in surfaceEntries)
          if (entry.placement.occupiesDesktop && entry.placement.visible)
            entry.placement.bounds,
      ],
    );
    final canvas = Offset.zero & viewSize;
    final requestedDisplayRect = mainOutputRect?.intersect(canvas);
    final mainDisplayRect =
        requestedDisplayRect == null || requestedDisplayRect.isEmpty
        ? canvas
        : requestedDisplayRect;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        const ShellWallpaper(),
        // A held layer is drawn in its window's slot instead.
        for (final surface in layerSurfaces)
          if (!surface.isHeld &&
              (surface.contentKind ==
                      LarksWindowContentKind.layerShellBackground ||
                  surface.contentKind ==
                      LarksWindowContentKind.layerShellBottom))
            DesktopLayerShellSurface(
              key: ValueKey<String>('layer-shell-${surface.surfaceId}'),
              surface: surface,
              displayLayout: displayLayout,
            ),
        const Positioned.fill(child: DesktopBackgroundMenu()),
        if (surfaceLayout.mainOutput case final output?)
          DesktopHome(
            output: output,
            workArea: surfaceLayout.workAreaOf(output),
            hidden:
                desktop.overviewActive ||
                ref.watch(
                  referenceShellProvider.select(
                    (state) => state.lockLayerVisible,
                  ),
                ),
            services: surfaceServices,
          ),
        Positioned.fill(
          child: Stack(
            fit: StackFit.expand,
            children: [
              surfacePlane(ShellSurfaceLayer.desktop),
              Positioned.fill(
                child: Stack(
                  fit: StackFit.expand,
                  children: buildDesktopWindowLayers(
                    desktopVisible: desktopVisible,
                    placements: placements,
                    windowsById: windowsById,
                    desktop: desktop,
                    desktopPlane: true,
                    minimizeLayerHandoff: _minimizeLayerHandoff,
                    minimizedPlacementTransition: _minimizedPlacementTransition,
                    minimizedPlacementExitFrames: _minimizedPlacementExitFrames,
                    minimizeOffscreenBounds: canvas,
                    minimizedWindowPlacement: minimizedWindowPlacement,
                    desktopWidgetFrames: homeLayout.windowFrames,
                    topZ: topZ,
                    reduceMotion: reduceMotion,
                    displayLayout: displayLayout,
                    devicePixelRatio: devicePixelRatio,
                    windowRevealRegistry: _windowRevealRegistry,
                    windowFrameKeys: _windowFrameKeys,
                    onActivateWindow: onActivateWindow,
                    onCloseWindow: onCloseWindow,
                    onBeginOverviewDrag: onBeginOverviewDrag,
                    onUpdateOverviewDrag: onUpdateOverviewDrag,
                    onEndOverviewDrag: onEndOverviewDrag,
                    onCancelOverviewDrag: onCancelOverviewDrag,
                    heldLayers: heldLayers,
                  ),
                ),
              ),
              DesktopOverviewInputLayer(
                // Minimized windows move between the sibling scene planes.
                // Preserve the bar's state when that changes this index.
                key: const ValueKey<String>('desktop-overview-input-layer'),
                active: desktop.overviewActive,
                onBarrierTap: onOverviewBarrierTap,
                decoration: Stack(
                  fit: StackFit.expand,
                  children: [
                    DesktopOverviewChrome(
                      overview: desktop.overview,
                      desks: (overview) => DesktopDeskStrip(
                        desktop: desktop,
                        monitorId: overview.monitorId,
                        monitor: overview.backgroundBounds,
                        area: overview.bounds.shift(
                          const Offset(0, -DeskStripLayout.reserved),
                        ),
                        appIds: {
                          for (final MapEntry(:key, :value)
                              in windowsById.entries)
                            key: value.appId,
                        },
                        onSelect: (desk) => widget.onSelectOverviewWorkspace(
                          overview.monitorId,
                          desk,
                        ),
                        onAdd: widget.onAddDesk,
                        onRemove: widget.onRemoveDesk,
                      ),
                      onCloseAll: () {
                        final ids = desktop.overview?.frames.keys.toList();
                        ref
                            .read(desktopWorkspaceProvider.notifier)
                            .closeOverview();
                        for (final id in ids ?? const <int>[]) {
                          if (windowsById[id] case final window?) {
                            onCloseWindow(window);
                          }
                        }
                      },
                    ),
                  ],
                ),
                foregroundControls: <Widget>[
                  surfacePlane(ShellSurfaceLayer.desktopControls),
                ],
              ),
              Positioned.fill(
                child: Stack(
                  fit: StackFit.expand,
                  children: buildDesktopWindowLayers(
                    desktopVisible: desktopVisible,
                    placements: placements,
                    windowsById: windowsById,
                    desktop: desktop,
                    desktopPlane: false,
                    minimizeLayerHandoff: _minimizeLayerHandoff,
                    minimizedPlacementTransition: _minimizedPlacementTransition,
                    minimizedPlacementExitFrames: _minimizedPlacementExitFrames,
                    minimizeOffscreenBounds: canvas,
                    minimizedWindowPlacement: minimizedWindowPlacement,
                    desktopWidgetFrames: homeLayout.windowFrames,
                    topZ: topZ,
                    reduceMotion: reduceMotion,
                    displayLayout: displayLayout,
                    devicePixelRatio: devicePixelRatio,
                    windowRevealRegistry: _windowRevealRegistry,
                    windowFrameKeys: _windowFrameKeys,
                    onActivateWindow: onActivateWindow,
                    onCloseWindow: onCloseWindow,
                    onBeginOverviewDrag: onBeginOverviewDrag,
                    onUpdateOverviewDrag: onUpdateOverviewDrag,
                    onEndOverviewDrag: onEndOverviewDrag,
                    onCancelOverviewDrag: onCancelOverviewDrag,
                    heldLayers: heldLayers,
                  ),
                ),
              ),
              for (final closing in _closingWindows.values)
                Positioned.fromRect(
                  key: ValueKey<String>('desktop-closing-window-${closing.id}'),
                  rect: closing.frame,
                  child: DesktopVisibilityTransition(
                    child: DesktopClosingWindowFrame(
                      closing: closing,
                      onCompleted: () => _completeCloseAnimation(closing.id),
                    ),
                  ),
                ),
              if (widget.windowSwitcher case final switcher?)
                DesktopWindowBand(
                  key: ValueKey('desktop-window-band-${switcher.sessionId}'),
                  switcher: switcher,
                  windowsById: windowsById,
                  bounds: desktopWindowSwitcherStageBounds(
                    viewSize: viewSize,
                    displayLayout: displayLayout,
                    desktop: desktop,
                    switcher: switcher,
                  ),
                  buildPreview: (context, id) =>
                      DesktopWindowPreview(windowId: id),
                ),
              const Positioned.fill(child: DesktopSnapPreview()),
              Positioned.fill(
                child: DesktopWindowPreviewsLayer(
                  buildPreview: (context, id) =>
                      DesktopWindowPreview(windowId: id),
                ),
              ),
              const Positioned.fill(child: SystemTrayMenuDismissLayer()),
              DesktopPanelOverlay(
                viewSize: viewSize,
                shellOutputRect: shellOutputRect,
                panelTravel: widget.panelTravel,
                panelDurationScale: widget.panelDurationScale,
                applicationSearchFocusNode: applicationSearchFocusNode,
                onOpenLauncher: onOpenLauncher,
                onDismissPanel: onDismissPanel,
                onOpenDashboard: onOpenDashboard,
                onOpenSettings: onOpenSettings,
                onCancelPanelClose: onCancelPanelClose,
                onSchedulePanelClose: onSchedulePanelClose,
                onPanelOpened: widget.onPanelOpened,
                onLaunchApp: onLaunchApp,
                onLaunchLocalApp: onLaunchLocalApp,
              ),
              for (final popup in popupSurfaces)
                if (popup.geometry case final geometry?)
                  RetainedAnimatedPositioned(
                    key: ValueKey<String>(
                      'desktop-popup-surface-${popup.objectId}',
                    ),
                    duration: reduceMotion
                        ? Duration.zero
                        : Motion.inputMethodPopup,
                    curve: Motion.standard,
                    rect: geometry,
                    child: DesktopVisibilityTransition(
                      child: IgnorePointer(
                        child: WindowSurfaceTree(
                          window: popup,
                          includePopups: true,
                          presentationScale: desktopOutputPixelGridForMonitor(
                            displayLayout,
                            popup.monitorId,
                          )?.scale,
                          pixelGridOrigin:
                              desktopOutputPixelGridForMonitor(
                                displayLayout,
                                popup.monitorId,
                              )?.logicalRect.topLeft ??
                              Offset.zero,
                        ),
                      ),
                    ),
                  ),
              if (showFrameTimingOverlay)
                const Positioned(
                  top: 12,
                  right: 12,
                  child: ShellFrameTimeOverlay(),
                ),
            ],
          ),
        ),
        surfacePlane(ShellSurfaceLayer.aboveWindows),
        for (final surface in layerSurfaces)
          if (!surface.isHeld &&
              (surface.contentKind == LarksWindowContentKind.layerShellTop ||
                  surface.contentKind ==
                      LarksWindowContentKind.layerShellOverlay))
            DesktopLayerShellSurface(
              key: ValueKey<String>('layer-shell-${surface.surfaceId}'),
              surface: surface,
              displayLayout: displayLayout,
            ),
        const ClipboardTrayLayer(),
        Positioned.fill(
          child: DeskCarriedLayer(
            buildIcon: surfaceServices.buildApplicationIcon,
          ),
        ),
        Positioned.fill(child: ColorTuningLayer(displayRect: mainDisplayRect)),
        Positioned.fill(
          child: DesktopShortcutListLayer(
            displayRect: mainDisplayRect,
            onCustomize: widget.onOpenShortcutSettings,
          ),
        ),
        const Positioned.fill(child: DeskLockPreviewLayer()),
      ],
    );
  }
}

Rect _unoccupiedDesktopArea(Rect bounds, List<Rect> occupied) {
  var free = <Rect>[bounds];
  for (final obstruction in occupied) {
    final next = <Rect>[];
    for (final area in free) {
      final overlap = area.intersect(obstruction.inflate(14));
      if (overlap.isEmpty) {
        next.add(area);
        continue;
      }
      next.addAll(
        [
          Rect.fromLTRB(area.left, area.top, area.right, overlap.top),
          Rect.fromLTRB(area.left, overlap.bottom, area.right, area.bottom),
          Rect.fromLTRB(area.left, area.top, overlap.left, area.bottom),
          Rect.fromLTRB(overlap.right, area.top, area.right, area.bottom),
        ].where((rect) => !rect.isEmpty),
      );
    }
    free = next;
  }
  if (free.isEmpty) return Rect.zero;
  return free.reduce(
    (a, b) => a.width * a.height >= b.width * b.height ? a : b,
  );
}
