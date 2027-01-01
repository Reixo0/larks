import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_desktop/src/core/state/reference_shell_metrics.dart';
import 'package:larks_desktop/src/core/state/reference_shell_profile.dart';

import 'dart:async'
    show StreamSubscription, Timer, scheduleMicrotask, unawaited;
import 'dart:convert' show jsonDecode;
import 'dart:io'
    show
        Directory,
        File,
        FileSystemEvent,
        FileSystemException,
        Platform,
        Process,
        ProcessException,
        ProcessSignal;
import 'dart:math' as math;
import 'dart:typed_data' show Float32List;
import 'dart:ui' as ui;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/gestures.dart'
    show GestureDisposition, PointerEvent, PointerUpEvent, TapGestureRecognizer;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/applications.dart';

import '../../core/android_text_scaler.dart';
import '../../launcher/home_picture.dart' show writePicture;
import '../../launcher/widgets/home_tiles.dart';

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart'
    show
        Haptic,
        HapticsService,
        MobileNetworkSnapshot,
        hapticsServiceProvider,
        mediaPlaybackProvider,
        mobileNetworkProvider,
        mobileNetworkServiceProvider,
        weatherProvider;
import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/tokens.dart';
import 'package:larks_flutter_sdk/wallpaper.dart'
    show
        WallpaperResourceKind,
        wallpaperControllerProvider,
        wallpaperDepthDirectory,
        wallpaperDepthProvider,
        wallpaperSeedsProvider;

import '../../core/motion/android_motion.dart';
import '../../core/state/flashlight.dart';
import '../../core/state/notification_groups.dart';
import '../../core/weather_look.dart';
import '../../core/pulse_sound.dart';
import '../keyboard/system_keyboard_layer.dart';
import '../notifications/notification_banner.dart';
import '../shade/media_output_dialog.dart' show mediaOutputArtScheme;
import '../notifications/notification_media.dart'
    show NotificationAppIcon, NotificationSmallIcon;
import '../gestures/back_gesture_layer.dart' show MobileBackGestureLayer;
import '../gestures/home_handle.dart' show AndroidHomeHandle;
import '../theme/phone_scheme.dart'
    show PhoneSurfaceEffects, phoneSchemeOf, phoneShadePanel;
import '../shade/pixel_media_card.dart' show PixelMediaCard, mediaCardProvider;
import '../shade/quick_settings_panel.dart' show PixelShadeViewport;
import '../shade/notification_shade_list.dart' show LockShadeHandover;
import '../notifications/notification_pull_expand.dart'
    show RemoteNotificationPull;
import '../shade/dynamic_bar.dart' show dynamicBarProvider;
import '../shade/dynamic_bar_keyguard.dart'
    show KeyguardDynamicBarChip, watchKeyguardChargingLines;
import '../shade/dynamic_bar_panel.dart' show DynamicBarKeyguardCard;
import '../shade/shade_progress.dart'
    show ShadeExpansionHandle, shadeExpansionProvider, shadeProgressProvider;
import '../shade/status_bar.dart' show KeyguardStatusBar;
import '../launch/open_camera.dart';
import '../state/unlock_then.dart';

import 'package:larks_flutter_sdk/rendering.dart';

import 'desk_lock_preview.dart' show deskLockPreviewProvider;
import 'keyguard_pin_view.dart';
import 'sim_pin_lock.dart';
import '../../core/output/phone_desk.dart';
import '../../core/state/reference_shell_controller.dart';
import '../scene/display_cutout_layer.dart'
    show phoneQuarterTurns, turnedPanelRect;

part 'alternate_bouncer.dart';
part 'desk_lock_pane.dart';
part 'keyguard_clock.dart';
part 'lock_authentication_panels.dart';
part 'lock_charging_animation.dart';
part 'lock_edge_light.dart';
part 'lock_picture.dart';
part 'lock_pulse.dart';
part 'lock_pin_stage.dart';
part 'lock_screen_background.dart';
part 'lock_screen_pane.dart';

/// The lock screen's always-on picture on the phone while the session stays
/// unlocked: beside a desk the phone goes dark without locking. It stays
/// built, hidden, while the phone is unlocked beside a desk, so the wallpaper
/// and its subject are ready before the picture fades in.
class UnlockedAmbientDisplay extends ConsumerWidget {
  const UnlockedAmbientDisplay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = ref.watch(
      referenceShellProvider.select((state) => state.locked),
    );
    // A locked session shows the always-on picture on its lock screen, and
    // without a desk the phone always locks before it goes dark.
    if (locked || ShellPart.of(context) != ShellPart.phone) {
      return const SizedBox.shrink();
    }
    return const LockScreenLayer(
      unlockProgress: kAlwaysDismissedAnimation,
      animateDesktopEntrance: false,
      ambientOnly: true,
    );
  }
}

class LockScreenLayer extends ConsumerStatefulWidget {
  const LockScreenLayer({
    super.key,
    required this.unlockProgress,
    this.animateDesktopEntrance = true,
    this.ambientOnly = false,
    this.preview = false,
  });

  /// Transition progress is intentionally a listenable rather than a scalar.
  /// Gesture handlers need its current value, but the lock-screen subtree does
  /// not need to rebuild for each transition tick.
  final Animation<double> unlockProgress;
  final bool animateDesktopEntrance;

  /// Only the always-on picture, over an unlocked phone: hidden until the
  /// phone goes dark, then it fades in whole, already dark, and has no
  /// authentication, gestures or keyboard.
  final bool ambientOnly;

  /// Only a look at the monitor's lock screen, over an unlocked session.
  final bool preview;

  @override
  ConsumerState<LockScreenLayer> createState() => _LockScreenLayerState();
}

class _LockScreenLayerState extends ConsumerState<LockScreenLayer>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;

  /// 1 while the panel keeps only the always-on picture lit: the wallpaper
  /// darkens under the face, and the face keeps the time, the date, the
  /// wallpaper's subject and the fingerprint mark.
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..addStatusListener(_ambientStatusChanged);

  /// The clock's share of the always-on look. It thins and grows back on its
  /// own time and curve, as FlexClockViewGroup's (AOD_TRANSITION_DURATION).
  late final AnimationController _clockDoze = AnimationController(
    vsync: this,
    duration: androidDuration(800),
  );

  /// The [LockScreenLayer.ambientOnly] picture's fade over the phone.
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..addStatusListener(_revealStatusChanged);

  /// Whether the [LockScreenLayer.ambientOnly] picture shows at all.
  bool _revealed = false;

  /// Whether any of the always-on look shows, for the parts drawn only then.
  bool _ambientShown = false;

  /// The always-on picture is a notification's pulse: it shows the
  /// notifications too.
  bool _pulse = false;
  StreamSubscription<bool>? _ambientChanges;

  /// The lock backdrop frosted once: the PIN keys draw their glass from it,
  /// so the glass fades in with the keys instead of appearing at the end.
  final _glass = FrostedBackdropCapture(
    frame: GlobalKey(debugLabel: 'lock scene'),
  );

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    if (widget.animateDesktopEntrance) {
      _entrance.forward();
    }
    // The ambient-only picture is always dark, with its subject's halo.
    if (widget.ambientOnly) {
      _ambientShown = true;
      _ambient.value = 1.0;
      _clockDoze.value = 1.0;
    }
    final bridge = ref.read(larksBridgeProvider);
    _ambientChanges = bridge.ambientDisplay.listen(_ambientChanged);
    // larksd locks before it asks: the request can come before this layer.
    if (bridge.ambientDisplayActive) {
      // Shown before the controller says so: no setState in initState.
      _ambientShown = true;
      _revealed = widget.ambientOnly;
      _ambientChanged(true);
    }
  }

  void _ambientStatusChanged(AnimationStatus status) {
    final shown = status != AnimationStatus.dismissed;
    if (shown != _ambientShown) {
      setState(() => _ambientShown = shown);
    }
  }

  void _revealStatusChanged(AnimationStatus status) {
    final revealed = status != AnimationStatus.dismissed;
    if (revealed != _revealed) {
      setState(() => _revealed = revealed);
    }
  }

  /// larksd turns the output off once the picture is on screen, and lights
  /// it again before it asks for the rest back.
  void _ambientChanged(bool active) {
    final pulse = active && ref.read(larksBridgeProvider).ambientDisplayPulse;
    final live = active
        ? ref.read(larksBridgeProvider).ambientDisplayLiveSince
        : null;
    // The charging animation starts over with each always-on picture.
    if ((pulse != _pulse || live != null) && mounted) {
      setState(() => _pulse = pulse);
    }
    final fade = widget.ambientOnly ? _reveal : _ambient;
    if (!active) {
      fade.animateBack(0.0, curve: AndroidInterpolators.standardDecelerate);
      if (!widget.ambientOnly) {
        _clockDoze.animateBack(0.0, curve: AndroidInterpolators.emphasized);
      }
      return;
    }
    final thinned = _clockDoze.animateTo(
      1.0,
      curve: AndroidInterpolators.emphasized,
    );
    fade.animateTo(1.0, curve: AndroidInterpolators.fastOutSlowIn).then((
      _,
    ) async {
      await thinned;
      // The panel keeps only a still picture: the charging animation first.
      final left = ambientChargingLeft(live, DateTime.now());
      if (left > Duration.zero) {
        await Future<void>.delayed(left + const Duration(milliseconds: 50));
        if (!mounted) return;
        if (ref.read(larksBridgeProvider).ambientDisplayLiveSince != live) {
          return;
        }
      }
      // The last fade frame is drawn at the end of this one and handed to
      // the display by the next.
      await SchedulerBinding.instance.endOfFrame;
      await SchedulerBinding.instance.endOfFrame;
      final bridge = ref.read(larksBridgeProvider);
      if (mounted &&
          fade.value == 1.0 &&
          _clockDoze.value == 1.0 &&
          bridge.ambientDisplayActive) {
        bridge.ambientDisplayReady();
      }
    });
  }

  @override
  void didUpdateWidget(covariant LockScreenLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.animateDesktopEntrance && widget.animateDesktopEntrance) {
      _entrance.forward(from: 0.0);
    } else if (oldWidget.animateDesktopEntrance &&
        !widget.animateDesktopEntrance) {
      _entrance.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _glass.configure(
      theme: context.shellTheme,
      pixelRatio: math.min(MediaQuery.devicePixelRatioOf(context), 1),
    );
  }

  @override
  void dispose() {
    _ambientChanges?.cancel();
    _ambient.dispose();
    _clockDoze.dispose();
    _reveal.dispose();
    _entrance.dispose();
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = ref.watch(sceneDisplayLayoutProvider(ShellPart.of(context)));
    final shellProfile = ref.watch(referenceShellProfileProvider);
    final animateEntrance = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.animations.animateLockScreen,
      ),
    );
    final ambientOnly = widget.ambientOnly;
    return ShellInputRegion(
      debugLabel: ambientOnly
          ? 'unlocked always-on display'
          : 'secure lock screen',
      pointerPolicy: ambientOnly && !_revealed
          ? ShellPointerPolicy.none
          : ShellPointerPolicy.fullScene,
      keyboardPolicy: ambientOnly
          ? ShellKeyboardPolicy.none
          : ShellKeyboardPolicy.capture,
      // Only the phone goes dark: the desk keeps its windows.
      compositorPolicy: ambientOnly
          ? ShellCompositorPolicy.normal
          : ShellCompositorPolicy.exclusive,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canvas = Offset.zero & constraints.biggest;
          final outputs = (layout?.outputs ?? [])
              .map(
                (output) => (
                  output: output,
                  rect: output.logicalRect.intersect(canvas),
                ),
              )
              .where((entry) => !entry.rect.isEmpty)
              .toList(growable: false);
          final desktop =
              shellProfile == ReferenceShellProfile.desktop ||
              // A phone on its side is as wide as a small monitor.
              atDefaultDisplaySize(canvas.shortestSide) >= 700 ||
              outputs.length > 1;
          // The SIM's PIN keeps the page it has.
          final desk = desktop && !ref.watch(simPinPendingProvider);
          // A monitor beside the phone has its own part of the scene both
          // screens share.
          final placed =
              desk &&
              !ambientOnly &&
              outputs.length == 1 &&
              outputs.single.rect != canvas;
          late final Widget scene;
          final lockScreenSettings = ref.watch(
            shellSettingsProvider.select((s) => s.lockScreen),
          );
          if (outputs.length <= 1 && !placed) {
            scene = ValueListenableBuilder<FrostedBackdrop?>(
              valueListenable: _glass,
              builder: (context, backdrop, scene) => WindowBackdropCache(
                backdrop: backdrop,
                motion: const AlwaysStoppedAnimation<double>(0),
                child: scene!,
              ),
              child: Stack(
                key: _glass.frame,
                fit: StackFit.expand,
                children: [
                  _LockBackdrop(
                    onPainted: desktop ? null : _glass.painted,
                    ambient: desktop ? kAlwaysDismissedAnimation : _ambient,
                  ),
                  if (!desktop)
                    CustomPaint(
                      painter: _AmbientVeilPainter(
                        _ambient,
                        ambientWallpaper: lockScreenSettings.ambientWallpaper,
                      ),
                    ),
                  // The scene comes back through the veil near the subject's
                  // outline, so the cut meets light rather than black.
                  if (!desktop &&
                      lockScreenSettings.depthWallpaper &&
                      lockScreenSettings.ambientWallpaper)
                    Offstage(
                      offstage: !_ambientShown,
                      child: const _LockDepthForeground(
                        spread: _ambientHaloSpread,
                      ),
                    ),
                  if (desk && !ambientOnly)
                    _DeskLockPane(
                      unlockProgress: widget.unlockProgress,
                      preview: widget.preview,
                    )
                  else
                    _LockScreenPane(
                      unlockProgress: widget.unlockProgress,
                      authenticationEnabled: !ambientOnly,
                      ambientOnly: ambientOnly,
                      desktop: desktop,
                      ambient: desktop ? kAlwaysDismissedAnimation : _ambient,
                      clockDoze: desktop
                          ? kAlwaysDismissedAnimation
                          : _clockDoze,
                      ambientCharging: _ambientShown || ambientOnly,
                      pulse: _pulse && !desktop,
                    ),
                  if (!desktop)
                    _LockEdgeLight(
                      ambient: _ambientShown || ambientOnly,
                      pulse: _pulse,
                    ),
                ],
              ),
            );
          } else {
            final authenticationMonitorId = layout?.mainOutput?.monitorId;
            final hasAtlasGaps = layout?.hasAtlasGaps ?? false;
            scene = Stack(
              fit: StackFit.expand,
              children: [
                if (!hasAtlasGaps)
                  CustomPaint(
                    painter: _LockFillPainter(
                      color: context.shellColors.background,
                    ),
                  ),
                for (final entry in outputs)
                  Positioned.fromRect(
                    rect: entry.rect,
                    child: ClipRect(
                      key: ValueKey<String>(
                        'lock-output-clip-${entry.output.monitorId}',
                      ),
                      child: MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          size: entry.rect.size,
                          padding: EdgeInsets.zero,
                          viewPadding: EdgeInsets.zero,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _LockBackdrop(output: entry.output),
                            if (desk)
                              _DeskLockPane(
                                key: ValueKey<int>(entry.output.monitorId),
                                unlockProgress: widget.unlockProgress,
                                authenticationEnabled:
                                    placed ||
                                    entry.output.monitorId ==
                                        authenticationMonitorId,
                                output: entry.output,
                                preview: widget.preview,
                              )
                            else
                              _LockScreenPane(
                                key: ValueKey<int>(entry.output.monitorId),
                                unlockProgress: widget.unlockProgress,
                                authenticationEnabled:
                                    entry.output.monitorId ==
                                    authenticationMonitorId,
                                desktop: true,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }
          if (ambientOnly) {
            // Hidden, it is laid out and keeps its images, but neither
            // paints, animates nor takes touches.
            return IgnorePointer(
              ignoring: !_revealed,
              child: TickerMode(
                enabled: _revealed,
                child: FadeSnapshot(opacity: _reveal, child: scene),
              ),
            );
          }
          if (!widget.animateDesktopEntrance ||
              !desktop ||
              !animateEntrance ||
              MediaQuery.disableAnimationsOf(context)) {
            return scene;
          }
          return _DesktopLockEntrance(animation: _entrance, child: scene);
        },
      ),
    );
  }
}

/// How far the scene stays lit around the subject in the always-on picture.
const double _ambientHaloSpread = 56.0;

/// Black over the lock wallpaper while the panel goes to the always-on
/// picture: pure black when `ambientWallpaper` is off, dimmed wallpaper
/// (72% veil) when `ambientWallpaper` is on.
class _AmbientVeilPainter extends CustomPainter {
  _AmbientVeilPainter(this.ambient, {required this.ambientWallpaper})
    : super(repaint: ambient);

  final Animation<double> ambient;
  final bool ambientWallpaper;

  static const double _wallpaperDepth = 0.72;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = ambient.value * (ambientWallpaper ? _wallpaperDepth : 1.0);
    if (alpha <= 0.0) {
      return;
    }
    // Round-rect geometry, as in _LockFillPainter.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(0.01)),
      Paint()..color = const Color(0xFF000000).withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(covariant _AmbientVeilPainter oldDelegate) =>
      oldDelegate.ambient != ambient ||
      oldDelegate.ambientWallpaper != ambientWallpaper;
}

/// Darkness rising from the bottom over the always-on picture: the subject
/// and the scene behind it, lit beside the clock, melt into the black below
/// instead of ending at the screen's edge.
class _AmbientFalloffPainter extends CustomPainter {
  _AmbientFalloffPainter({required this.ambient, required this.clockScale})
    : super(repaint: ambient);

  final Animation<double> ambient;
  final double clockScale;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = ambient.value;
    if (alpha <= 0.0) {
      return;
    }
    // The clock's lower edge, as _LockClockBlock lays it out.
    final clockTop = math.max(48.0, size.height * 0.25 - 96.0);
    final clockHeight = math.min(250.0, size.height * 0.34);
    final clockBottom = clockTop + clockHeight * (1.0 + clockScale) / 2;
    final start = (clockBottom / size.height).clamp(0.0, 1.0);
    final end = math.max(start, 0.85);
    const black = Color(0xFF000000);
    // Round-rect geometry, as in _LockFillPainter.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(0.01)),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [
            for (final shade in const [0.0, 0.0, 0.2, 0.55, 0.85, 1.0, 1.0])
              black.withValues(alpha: shade * alpha),
          ],
          [
            0.0,
            start,
            start + (end - start) * 0.25,
            start + (end - start) * 0.5,
            start + (end - start) * 0.75,
            end,
            1.0,
          ],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _AmbientFalloffPainter oldDelegate) =>
      oldDelegate.ambient != ambient || oldDelegate.clockScale != clockScale;
}
