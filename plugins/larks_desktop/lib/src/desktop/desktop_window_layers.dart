import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:flutter/material.dart';

import 'window_effects/desktop_window_reveal.dart';
import 'desktop_minimize_layer_handoff.dart';
import 'desktop_pixel_alignment.dart';
import 'desktop_popup_surface_layers.dart';
import 'desktop_resize_edges.dart';
import 'desktop_title_bar.dart';
import 'desktop_overview_chrome.dart';
import 'desktop_window_frame.dart';
import 'desktop_workspace.dart';

/// [heldLayers] are the pets each window holds, keyed by the window's object
/// id (see `desktopHeldLayersByWindow`). Each window's frame draws its own,
/// inside the transforms that move it.
List<Widget> buildDesktopWindowLayers({
  bool desktopVisible = false,
  required List<DesktopWindowPlacement> placements,
  required Map<int, LarksWindow> windowsById,
  required DesktopWorkspaceState desktop,
  required bool desktopPlane,
  required DesktopMinimizeLayerHandoffController minimizeLayerHandoff,
  required DesktopMinimizedPlacementTransitionController
  minimizedPlacementTransition,
  required Map<int, Rect> minimizedPlacementExitFrames,
  required Rect minimizeOffscreenBounds,
  required MinimizedWindowPlacement minimizedWindowPlacement,
  required Map<int, Rect> desktopWidgetFrames,
  required int topZ,
  required bool reduceMotion,
  required DisplayLayout? displayLayout,
  required double devicePixelRatio,
  required DesktopWindowRevealMountRegistry windowRevealRegistry,
  required Map<int, GlobalKey> windowFrameKeys,
  required ValueChanged<LarksWindow> onActivateWindow,
  required ValueChanged<LarksWindow> onCloseWindow,
  required ValueChanged<LarksWindow> onBeginOverviewDrag,
  required void Function(LarksWindow window, Offset delta) onUpdateOverviewDrag,
  required ValueChanged<LarksWindow> onEndOverviewDrag,
  required ValueChanged<LarksWindow> onCancelOverviewDrag,
  Map<int, List<LarksWindow>> heldLayers = const <int, List<LarksWindow>>{},
}) {
  final layers = <Widget>[];
  for (final placement in placements) {
    final overview = desktop.isInOverview(placement.objectId);
    if (!placement.minimized && !desktop.isPlacementPresented(placement)) {
      continue;
    }
    final window = windowsById[placement.objectId]!;
    final minimizedIdle = placement.minimized && !overview;
    final minimizingForeground =
        minimizedIdle &&
        minimizeLayerHandoff.keepsOnForeground(placement.objectId);
    final usesDesktopPlane = minimizedIdle && !minimizingForeground;
    final configuredDesktopPlacement =
        minimizedWindowPlacement == MinimizedWindowPlacement.desktop;
    final usesDesktopPlacement = minimizedPlacementTransition
        .usesDesktopPlacement(
          placement.objectId,
          configuredDesktop: configuredDesktopPlacement,
        );
    final desktopWidget =
        minimizedIdle && usesDesktopPlane && usesDesktopPlacement;
    final offscreenMinimized =
        minimizedIdle && usesDesktopPlane && !usesDesktopPlacement;
    final placementEntering = minimizedPlacementTransition.entersDesktop(
      placement.objectId,
    );
    final desktopWidgetEntering =
        desktopWidget &&
        (minimizeLayerHandoff.slidesIntoDesktop(placement.objectId) ||
            placementEntering);
    final desktopWidgetExiting =
        desktopWidget &&
        minimizedPlacementTransition.exitsDesktop(placement.objectId);
    final desktopWidgetTransitionDuration =
        placementEntering || desktopWidgetExiting
        ? Motion.desktopWindowPlacementTransition
        : Motion.desktopWindowWidgetEnter;
    final suppressPositionAnimation =
        desktopWidgetEntering ||
        (minimizedIdle &&
            minimizedPlacementTransition.commitsOffscreen(placement.objectId));
    if (usesDesktopPlane != desktopPlane) {
      continue;
    }
    final arrangedFrame = minimizingForeground
        // It fades where it is.
        ? placement.frame
        : desktopWidgetExiting
        ? minimizedPlacementExitFrames[placement.objectId]
        : minimizedIdle
        ? desktopWidgetFrames[placement.objectId]
        : desktop.visualFrame(placement);
    if (arrangedFrame == null || arrangedFrame.isEmpty) {
      continue;
    }
    final outputPixelGrid = desktopOutputPixelGridForMonitor(
      displayLayout,
      placement.monitorId,
    );
    final frame = desktopPixelAlignedWindowFrame(
      frame: arrangedFrame,
      contentInset: placement.frameBorder,
      devicePixelRatio: outputPixelGrid?.scale ?? devicePixelRatio,
      pixelGridOrigin: outputPixelGrid?.logicalRect.topLeft ?? Offset.zero,
      enabled: !overview && !minimizedIdle,
      alignSize: true,
    );
    final visible =
        desktopWidget ||
        overview ||
        // It fades at once, not when the hand-over to the desktop ends.
        (!offscreenMinimized && !minimizingForeground);
    final motionDuration = reduceMotion
        ? Duration.zero
        : minimizedIdle
        ? Motion.desktopWindowWidget
        : overview
        ? DesktopOverviewMotion.open
        : Motion.overviewClose;
    final active = overview
        ? desktop.overview?.selectedObjectId == placement.objectId
        : !placement.minimized && placement.z == topZ;
    final selected =
        overview && desktop.overview?.selectedObjectId == placement.objectId;
    // Held pets, like popups, are absent from a desktop widget.
    final held = desktopWidget
        ? const <LarksWindow>[]
        : heldLayers[placement.objectId] ?? const <LarksWindow>[];
    layers.add(
      DesktopWindowFrame(
        key: windowFrameKeys.putIfAbsent(placement.objectId, () => GlobalKey()),
        window: window,
        placement: placement,
        frame: frame,
        minimized: !visible,
        desktopWidget: desktopWidget,
        offscreenMinimized: minimizingForeground || offscreenMinimized,
        desktopWidgetEntering: desktopWidgetEntering,
        desktopWidgetExiting: desktopWidgetExiting,
        desktopWidgetTransitionDuration: desktopWidgetTransitionDuration,
        suppressPositionAnimation: suppressPositionAnimation,
        overviewActive: desktop.overviewActive,
        overview: overview,
        motionDuration: motionDuration,
        active: active && !desktopVisible,
        selected: selected,
        windowRevealRegistry: windowRevealRegistry,
        onOverviewTap: () => onActivateWindow(window),
        onOverviewClose: () => onCloseWindow(window),
        onOverviewDragStart: () => onBeginOverviewDrag(window),
        onOverviewDragUpdate: (delta) => onUpdateOverviewDrag(window, delta),
        onOverviewDragEnd: () => onEndOverviewDrag(window),
        onOverviewDragCancel: () => onCancelOverviewDrag(window),
        heldPets: held,
      ),
    );
    if (visible && !overview && !minimizedIdle && !desktop.overviewActive) {
      if (placement.titleBarRect != null) {
        layers.add(
          DesktopTitleBarInput(
            key: ValueKey<String>('desktop-title-bar-${placement.objectId}'),
            window: window,
            onClose: () => onCloseWindow(window),
          ),
        );
      }
      layers.add(
        DesktopResizeEdges(
          key: ValueKey<String>('desktop-edges-${placement.objectId}'),
          window: window,
        ),
      );
    }
    if (!desktopWidget) {
      layers.add(
        DesktopPopupSurfaceLayers(
          key: ValueKey<String>('desktop-popup-layers-${placement.objectId}'),
          window: window,
          placement: placement,
          frame: frame,
          minimized: !visible,
          offscreenMinimized: minimizingForeground || offscreenMinimized,
          overviewActive: desktop.overviewActive,
          overview: overview,
          motionDuration: motionDuration,
        ),
      );
    }
  }
  return layers;
}
