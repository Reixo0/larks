@Plugin()
library;

import 'package:larks_sdk/composition.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/surfaces.dart';
import 'package:flutter/widgets.dart';

import 'src/desktop_system_bar.dart';
import 'src/desktop_taskbar.dart';

export 'src/desktop_system_bar.dart'
    show
        DesktopSystemBar,
        DesktopSystemBarIndicatorSlot,
        systemBarBatteryButtonKey;
export 'src/desktop_taskbar.dart'
    show DesktopTaskbar, DesktopTopStrip, TaskbarMetrics;

/// The bottom edge holds the taskbar, which brings its own height. Any other
/// edge keeps the thin strip of cards.
double _thickness(ShellSettings settings) =>
    settings.layout.systemBarSide == PanelEdge.bottom
    ? settings.taskbar.strip
    : settings.layout.systemBarThickness;

bool _hasTopStrip(ShellSettings settings) =>
    settings.layout.systemBarSide == PanelEdge.bottom &&
    settings.taskbar.hasTopBar;

bool _visible(ShellSurfaceEnvironment environment) =>
    !environment.locked &&
    (!environment.fullscreen ||
        environment.barOverFullscreen ||
        environment.overview ||
        environment.desktopVisible);

@Provides(ShellSurface)
final class TopBarPlugin implements ShellSurface {
  const TopBarPlugin();
  @override
  String get id => 'larks_top_bar.panel';
  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.aboveWindows;
  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment environment) {
    final layout = environment.settings.layout;
    if (layout.systemBarSide == PanelEdge.hidden ||
        !environment.outputSelected(layout.systemBarOutputNames)) {
      return null;
    }
    return ShellSurfacePlacement(
      bounds: ShellSurfacePlacement.edgeBounds(
        environment.output.logicalRect,
        layout.systemBarSide ?? PanelEdge.top,
        _thickness(environment.settings),
      ),
      visible: _visible(environment),
    );
  }

  @override
  Widget build(BuildContext context, {required ShellSurfaceContext surface}) {
    final environment = surface.environment;
    final side = environment.settings.layout.systemBarSide ?? PanelEdge.top;
    return side == PanelEdge.bottom
        ? DesktopTaskbar(
            monitorId: environment.output.monitorId,
            services: surface.services,
            settings: environment.settings.taskbar,
            autoHide: environment.settings.layout.systemBarAutoHide,
            overFullscreen: environment.barOverFullscreen,
          )
        : DesktopSystemBar(
            monitorId: environment.output.monitorId,
            side: side,
            services: surface.services,
          );
  }
}

/// The thin bar at the top of the two-bar layout.
@Provides(ShellSurface)
final class TopStripPlugin implements ShellSurface {
  const TopStripPlugin();
  @override
  String get id => 'larks_top_bar.strip';
  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.aboveWindows;
  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment environment) {
    if (!_hasTopStrip(environment.settings) ||
        !environment.outputSelected(
          environment.settings.layout.systemBarOutputNames,
        )) {
      return null;
    }
    return ShellSurfacePlacement(
      bounds: ShellSurfacePlacement.edgeBounds(
        environment.output.logicalRect,
        PanelEdge.top,
        ShellTaskbarSettings.topBarHeight,
      ),
      visible: _visible(environment),
    );
  }

  @override
  Widget build(BuildContext context, {required ShellSurfaceContext surface}) =>
      DesktopTopStrip(
        monitorId: surface.environment.output.monitorId,
        services: surface.services,
        settings: surface.environment.settings.taskbar,
      );
}

@Provides(ShellWorkArea)
final class TopBarWorkArea implements ShellWorkArea {
  const TopBarWorkArea();
  @override
  ShellWorkAreaReservation? reserve(ShellSettings settings) {
    final layout = settings.layout;
    return layout.systemBarSide == PanelEdge.hidden
        ? null
        : ShellWorkAreaReservation(
            edge: layout.systemBarSide ?? PanelEdge.top,
            // A bar that hides leaves the windows everything but a hairline.
            thickness:
                layout.systemBarAutoHide &&
                    layout.systemBarSide == PanelEdge.bottom
                ? 1
                : _thickness(settings),
            oppositeThickness: _hasTopStrip(settings)
                ? ShellTaskbarSettings.topBarHeight
                : 0,
            outputNames: layout.systemBarOutputNames,
          );
  }
}
