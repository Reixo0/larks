import 'dart:async' show StreamSubscription;

import 'privacy_chip.dart';

import 'package:larks_desktop/src/phone/shade/qs_tile_layout.dart';
import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_desktop/src/core/state/reference_shell_metrics.dart';
import 'package:larks_desktop/src/phone/shade/shade_back.dart';

import 'package:larks_flutter_sdk/state.dart' show larksBridgeProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/settings.dart';

import 'quick_settings_panel.dart';
import 'shade_expansion.dart';
import 'shade_launch.dart';
import 'shade_progress.dart';
import 'status_bar.dart';

/// Top-level coordinator for the status bar and the shade.
///
/// It owns the shade's [ShadeExpansion]: the panel and quick settings
/// fractions, which every drag on the status bar or the shade moves. The
/// shell keeps only whether the shade is open; when that changes (a drag let
/// go, or anything that opens or closes the shade) the panel settles with
/// Android's fling.
class SystemShadeLayer extends ConsumerStatefulWidget {
  const SystemShadeLayer({super.key, this.ignoring = false});

  final bool ignoring;

  @override
  ConsumerState<SystemShadeLayer> createState() => _SystemShadeLayerState();
}

class _SystemShadeLayerState extends ConsumerState<SystemShadeLayer>
    with TickerProviderStateMixin {
  late final ShadeExpansion _expansion;
  late final ProxyAnimation _sharedProgress;
  bool _mountedPanel = false;
  bool _offstage = true;
  bool _active = false;

  AnimationController get _panel => _expansion.panel;

  @override
  void initState() {
    super.initState();
    final shell = ref.read(referenceShellProvider.notifier);
    _expansion = ShadeExpansion(
      vsync: this,
      onDragStart: shell.beginShadeDrag,
      onDragMove: shell.shadeDragMoved,
      onDragEnd: (open, velocity) =>
          shell.endShadeDrag(open: open, velocity: velocity),
    );
    _panel
      ..value = ref.read(referenceShellProvider).quickSettingsVisible ? 1 : 0
      ..addListener(_updateVisibility);
    _expansion.depth.addListener(_updateVisibility);
    _expansion.touched.addListener(_updateVisibility);
    _mountedPanel = _panel.value > 0;
    _offstage = !_mountedPanel;
    _active = _mountedPanel;
    _sharedProgress = ref.read(shadeProgressProvider)..parent = _panel;
    _expansionHandle = ref.read(shadeExpansionProvider)..current = _expansion;
    _back = ref.read(shadeBackProvider)..handler = _onBack;
    // Collapse the shade when the screen turns off (Android
    // NotificationPanelViewController.onFinishedGoingToSleep).
    _lifecycle = AppLifecycleListener(onHide: _collapseOnScreenOff);
    _ambient = ref.read(larksBridgeProvider).ambientDisplay.listen((dark) {
      if (dark) _collapseOnScreenOff();
    });
  }

  late final ShadeExpansionHandle _expansionHandle;
  late final ShadeBack _back;
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<bool>? _ambient;

  void _collapseOnScreenOff() {
    if (!mounted) return;
    ref.read(qsEditingProvider.notifier).stop();
    ref.read(referenceShellProvider.notifier).closeQuickSettings();
    _expansion.collapseNow();
  }

  /// A launch out of the shade keeps it on screen until the app covers it.
  late final ShadeLaunch _launch = ref.read(shadeLaunchProvider)
    ..addListener(_launchChanged);

  bool get _held =>
      _launch.holding ||
      (ref.read(referenceShellProvider).launchRequest?.fromShade ?? false);

  void _launchChanged() {
    if (!mounted) return;
    setState(() {});
    if (_launch.holding) return;
    final state = ref.read(referenceShellProvider);
    final closed =
        !state.quickSettingsVisible && !state.quickSettingsDragActive;
    if (_launch.takeCovered() && closed) {
      _expansion.collapseNow();
    } else {
      _onShadeChanged((
        state.quickSettingsVisible,
        state.quickSettingsDragActive,
      ));
    }
  }

  /// Closes what is open over the quick tiles; false when nothing is.
  bool _onBack() {
    if (_panel.value <= 0) return false;
    if (ref.read(qsEditingProvider)) {
      ref.read(qsEditingProvider.notifier).stop();
      return true;
    }
    return _expansion.collapseQs();
  }

  void _updateVisibility() {
    // The blur goes away after the shade has.
    final active = _panel.value > 0;
    final offstage =
        !active && _expansion.blur.value <= 0 && !_expansion.touched.value;
    if (offstage == _offstage && active == _active) return;
    setState(() {
      _offstage = offstage;
      _active = active;
      _mountedPanel = true;
    });
  }

  @override
  void dispose() {
    if (identical(_sharedProgress.parent, _panel)) {
      _sharedProgress.parent = const AlwaysStoppedAnimation(0.0);
    }
    if (_back.handler == _onBack) _back.handler = null;
    _lifecycle.dispose();
    _ambient?.cancel();
    _launch.removeListener(_launchChanged);
    if (identical(_expansionHandle.current, _expansion)) {
      _expansionHandle.current = null;
    }
    _expansion.dispose();
    super.dispose();
  }

  void _onShadeChanged((bool, bool) signal) {
    final (visible, dragActive) = signal;
    // Held under a launch out of it.
    if (!visible && !dragActive && _held) return;
    final shell = ref.read(referenceShellProvider.notifier);
    if (visible) {
      // Opened for its notifications, the quick tiles; or for the full QS.
      if (shell.takeShadePageRequest() case final page?) {
        if (_panel.value <= 0) {
          if (page > 0 && !dragActive && !_expansion.dragging) {
            _expansion.openFullQs();
            return;
          }
          _expansion.qs.value = 0;
        } else {
          _expansion.flingQs(page);
        }
      }
    }
    // A drag moves the panel itself; the shell only follows.
    if (dragActive || _expansion.dragging) return;
    _expansion.settlePanel(
      visible,
      velocity: shell.quickSettingsReleaseVelocity,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;
    _expansion
      ..splitShade = isLandscape
      ..screenTravel = ReferenceShellMetrics.quickSettingsPanelExtent(size)
      ..dp = PixelShadeViewport.scaleFor(size)
      ..reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (isLandscape && _expansion.qs.value > 0 && !_expansion.dragging) {
      _expansion.qs.value = 0;
    }
    final closed =
        ref.watch(
          referenceShellProvider.select(
            (state) =>
                !state.quickSettingsVisible &&
                !state.quickSettingsDragActive &&
                !(state.launchRequest?.fromShade ?? false),
          ),
        ) &&
        !_launch.holding;
    ref.listen<(bool, bool)>(
      referenceShellProvider.select(
        (state) => (state.quickSettingsVisible, state.quickSettingsDragActive),
      ),
      (_, next) => _onShadeChanged(next),
    );

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: widget.ignoring,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_mountedPanel)
              Offstage(
                offstage: _offstage,
                child: TickerMode(
                  enabled: !_offstage,
                  child: RepaintBoundary(
                    child: QuickSettingsShade(
                      expansion: _expansion,
                      active: _active,
                      shown: _active,
                      closed: closed,
                    ),
                  ),
                ),
              ),
            ShadeStatusBar(expansion: _expansion),
            Builder(
              builder: (context) {
                final dp = PixelShadeViewport.scaleFor(
                  MediaQuery.sizeOf(context),
                );
                final statusBar = ref.watch(
                  shellSettingsProvider.select((s) => s.statusBar),
                );
                return PrivacyDot(
                  dp: dp,
                  // The status row's centre (status_bar.dart's geometry).
                  centreY:
                      MediaQuery.paddingOf(context).top +
                      (statusBar.paddingTop +
                              ReferenceShellMetrics.statusBarDp(
                                    MediaQuery.sizeOf(context),
                                  ) /
                                  2) *
                          dp,
                  expansion: _expansion,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
