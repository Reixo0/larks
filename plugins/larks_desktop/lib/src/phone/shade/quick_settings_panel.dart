import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart'
    show appLauncherProvider, homeGridControllerProvider;
import 'package:larks_flutter_sdk/localization.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../core/android_text_scaler.dart';
import '../../core/motion/android_motion.dart' show AndroidInterpolators;
import '../../core/state/adaptive_brightness.dart';
import '../../core/state/adaptive_brightness_curve.dart';
import '../../core/state/airplane.dart';
import '../../core/state/cooling.dart';
import '../../core/state/data_usage.dart';
import '../../core/state/flashlight.dart';
import '../state/unlock_then.dart';
import '../../core/state/quick_settings.dart';
import '../../core/state/reference_shell_presentation.dart';
import '../../core/state/reference_shell_profile.dart';
import 'shade_back.dart';

import 'package:larks_flutter_sdk/rendering.dart'
    show WindowBackdropCache, WindowBackdropSlice;
import 'package:larks_flutter_sdk/shell_theme.dart';

import 'connectivity/bluetooth_detail_surface.dart';
import 'connectivity/mobile_data_tile.dart';
import '../theme/phone_scheme.dart';
import '../../core/session/power_session_surface.dart';

import 'package:larks_flutter_sdk/effects.dart';

import 'screen_record_dialog.dart';
import 'torch_strength_dialog.dart';
import 'quick_settings_dialogs.dart';
import 'quick_settings_editor.dart';
import 'privacy_chip.dart';
import 'quick_settings_tiles.dart';
import 'qs_tile_icons.dart';
import 'qs_tile_layout.dart';

import 'mobile_notification_history.dart';
import 'shade_backdrop_scene.dart';
import 'shade_card_blur.dart';
import 'pixel_media_card.dart';
import 'shade_dismiss_gesture.dart';
import 'shade_expansion.dart';
import 'shade_launch.dart'
    show launchEntryFromShade, openPhoneSettingsFromShade;
import 'shade_expansion_motion.dart';
import 'shade_stack_layout.dart';
import 'status_glyphs.dart';
import '../../core/output/phone_desk.dart';

/// The scene's backdrop frosted once, where one is given in place of the
/// live blur.
WindowBackdropCache? _frostedShadeBackdrop(BuildContext context) =>
    context.shellTheme.backdropBlurEnabled
    ? WindowBackdropCache.maybeOf(context)
    : null;

final _blurFraction = Animatable<double>.fromCallback(
  AospShadeInterpolation.scrimAlpha,
);

EdgeInsets _divideInsets(EdgeInsets insets, double divisor) => EdgeInsets.only(
  left: insets.left / divisor,
  top: insets.top / divisor,
  right: insets.right / divisor,
  bottom: insets.bottom / divisor,
);

/// Android 17's notification shade and quick settings, moved by their
/// [ShadeExpansion]: its panel fraction (0 hidden, 1 open) and its quick
/// settings fraction (the quick tiles over the notifications, or the full
/// quick settings).
class QuickSettingsShade extends ConsumerWidget {
  const QuickSettingsShade({
    super.key,
    required this.expansion,
    this.active = true,
    this.shown = true,
    this.closed = false,
  });

  final ShadeExpansion expansion;
  final bool active;

  /// Only the blur is left for a moment once the shade has closed.
  final bool shown;
  final bool closed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(referenceShellProvider.notifier);
    final progress = expansion.panel;

    // Blur what the shade covers, the app included, as Android does, not
    // the wallpaper frosted once: a null backdrop keeps the shade and its
    // cards on the live, shared blur, which grows as the shade opens.
    return WindowBackdropCache(
      backdrop: null,
      motion: const AlwaysStoppedAnimation<double>(0),
      child: IgnorePointer(
        ignoring: !active,
        child: ShadeBackdropScene(
          progress: progress,
          blur: expansion.blur,
          cached: false,
          child: BackdropGroup(
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ShadeDismissGesture(
                    expansion: expansion,
                    child: const SizedBox.expand(),
                  ),
                  _FullScreenShade(
                    progress: progress,
                    blur: expansion.blur,
                    brightnessMirror: expansion.brightnessMirror,
                    child: Visibility.maintain(
                      visible: shown,
                      child: Focus(
                        autofocus: active,
                        canRequestFocus: active,
                        onKeyEvent: (_, event) {
                          if (event is KeyDownEvent &&
                              event.logicalKey == LogicalKeyboardKey.escape) {
                            if (!ref.read(shadeBackProvider)()) {
                              controller.closeQuickSettings();
                            }
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: PixelShadeViewport(
                          child: _PixelShade(
                            expansion: expansion,
                            closed: closed,
                            active: active,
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

class _FullScreenShade extends ConsumerWidget {
  const _FullScreenShade({
    required this.progress,
    required this.blur,
    required this.brightnessMirror,
    required this.child,
  });

  final Animation<double> progress;

  /// How much of the blur shows, and with it of the zoom.
  final Animation<double> blur;
  final Animation<double> brightnessMirror;
  final Widget child;

  /// The shade blurs at the phone theme's blur (phone_material.dart).
  static const double _blurScale = 1;

  /// AOSP NotificationShadeDepthController's PUSHBACK_SCALE_FOR_LAUNCHER and
  /// PUSHBACK_SCALE_FOR_APP: how much what is behind shrinks.
  static const double _pushbackHome = 0.05;
  static const double _pushbackApp = 0.025;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ShellTheme.of(context);
    final home = ref.watch(
      referenceShellProvider.select(
        (state) =>
            state.primaryWindow == null ||
            state.overviewVisible ||
            state.homeTransitionActive,
      ),
    );
    final output = ref.watch(
      displayLayoutProvider.select((layout) => layout?.mainOutput),
    );
    final size = MediaQuery.sizeOf(context);
    // Android's landscape (split) shade does not zoom.
    final pushback = size.width > size.height
        ? 0.0
        : home
        ? _pushbackHome
        : _pushbackApp;
    // Android's shade panel over its scrim (SystemUI ShadeColors), opaque
    // while window blurs are off.
    final scheme = phoneSchemeOf(context);
    final panel = theme.backdropBlurEnabled
        ? phoneShadePanel(scheme)
        : scheme.shadePanelFallback;
    final background = AnimatedBuilder(
      animation: Listenable.merge([progress, brightnessMirror]),
      child: ColoredBox(color: panel),
      builder: (context, background) => Opacity(
        opacity:
            AospShadeInterpolation.scrimAlpha(progress.value) *
            (1 - brightnessMirror.value.clamp(0.0, 1.0)),
        child: background,
      ),
    );
    final cache = _frostedShadeBackdrop(context);
    if (cache != null) {
      final fade = progress.drive(_blurFraction);
      return RepaintBoundary(
        child: ShadeBackdropRegion(
          occludesNotifications: false,
          borderRadius: BorderRadius.zero,
          child: WindowBackdropCache(
            backdrop: cache.backdrop,
            motion: cache.motion,
            overlayColor: ShadeBackdropScene.dim,
            overlayOpacity: fade,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Builder(
                  builder: (context) {
                    final dimmed = WindowBackdropCache.maybeOf(context);
                    return dimmed == null
                        ? const SizedBox.expand()
                        : WindowBackdropSlice(
                            cache: dimmed,
                            glass: theme.windowGlassShading,
                            opacity: fade,
                          );
                  },
                ),
                background,
                WindowBackdropCache(
                  backdrop: cache.backdrop,
                  motion: cache.motion,
                  overlayColor: Color.alphaBlend(panel, ShadeBackdropScene.dim),
                  overlayOpacity: fade,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: ShadeBackdropRegion(
        occludesNotifications: false,
        borderRadius: BorderRadius.zero,
        child: AnimatedBuilder(
          animation: blur,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(child: background),
              child,
            ],
          ),
          builder: (context, composedShade) {
            final fraction = blur.value;
            return ShellBackdropBlur(
              grouped: true,
              blur: theme.backdropBlurEnabled,
              strength: fraction,
              separateChild: true,
              borderRadius: BorderRadius.zero,
              edgeless: true,
              edgelessScale: _blurScale,
              edgelessZoom: 1 - pushback * fraction,
              edgelessZoomOutput: output,
              child: composedShade!,
            );
          },
        ),
      ),
    );
  }
}

/// Lays the shade out in Android's dp: the phone's short side is taken as
/// [width] dp, and the whole shade, text included, is scaled to fill the
/// real screen.
class PixelShadeViewport extends StatelessWidget {
  const PixelShadeViewport({
    super.key,
    this.width = androidWidth,
    required this.child,
  });

  /// Android's width on this phone, in dp: 1216 px at EvolutionX's density
  /// of 468 dpi (`wm density`), 2.925 px per dp.
  static const double androidWidth = 1216 * 160 / 468;

  /// The width the first Pixel-style parts were measured in, from
  /// screenshots, before Android's density was known. Parts not yet checked
  /// against Android's code (the quick settings dialogs) still use it.
  static const double screenshotWidth = 374;

  final double width;
  final Widget child;

  /// The viewport's dp-to-pixel scale for widgets inside it.
  static double scaleOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PixelScale>()?.scale ?? 1;

  static double scaleFor(Size size, {double width = androidWidth}) {
    final side = size.shortestSide;
    if (!side.isFinite || side <= 0) return 1;
    return math.max(1.0, side / width * androidDisplaySize);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final scale = scaleFor(viewport, width: width);
        final size = viewport / scale;
        final media = MediaQuery.of(context);
        return ClipRect(
          child: Align(
            alignment: Alignment.topLeft,
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(
                size: size,
                child: MediaQuery(
                  data: media.copyWith(
                    size: size,
                    // Text keeps its apparent size in either width.
                    textScaler: ScaledTextScaler(switch (media.textScaler) {
                      // The sizes in here are Android's own.
                      final AndroidTextScaler text => text.inUnitsOf(
                        AndroidTextScaler.dp / scale * width / androidWidth,
                      ),
                      final text => text,
                    }, width / androidWidth),
                    devicePixelRatio: media.devicePixelRatio * scale,
                    padding: _divideInsets(media.padding, scale),
                    viewPadding: _divideInsets(media.viewPadding, scale),
                    viewInsets: _divideInsets(media.viewInsets, scale),
                    systemGestureInsets: _divideInsets(
                      media.systemGestureInsets,
                      scale,
                    ),
                  ),
                  child: _PixelScale(scale: scale, child: child),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PixelScale extends InheritedWidget {
  const _PixelScale({required this.scale, required super.child});

  final double scale;

  @override
  bool updateShouldNotify(_PixelScale oldWidget) => scale != oldWidget.scale;
}

class _PixelShade extends ConsumerStatefulWidget {
  const _PixelShade({
    required this.expansion,
    required this.closed,
    required this.active,
  });

  final ShadeExpansion expansion;
  final bool closed;
  final bool active;

  /// The panel's fraction, 0 hidden to 1 open.
  Animation<double> get progress => expansion.panel;

  @override
  ConsumerState<_PixelShade> createState() => _PixelShadeState();
}

class _PixelShadeState extends ConsumerState<_PixelShade>
    with SingleTickerProviderStateMixin {
  /// Into the tile editor and back (EDIT_MODE_TIME_MILLIS, a tween): the
  /// quick settings fade over its first half, the editor over the second
  /// (AOSP's toEditMode), the header on its own clock.
  late final AnimationController _edit = AnimationController(
    vsync: this,
    duration: androidDuration(500),
  );
  late final Animation<double> _editEased = CurvedAnimation(
    parent: _edit,
    curve: Curves.fastOutSlowIn,
    reverseCurve: Curves.fastOutSlowIn.flipped,
  );
  late final Animation<double> _contentFade = _editEased.drive(
    Animatable<double>.fromCallback((t) => 1 - (t / 0.5).clamp(0.0, 1.0)),
  );
  late final Animation<double> _editorFade = _editEased.drive(
    Animatable<double>.fromCallback((t) => ((t - 0.5) / 0.5).clamp(0.0, 1.0)),
  );

  /// ShadeHeaderController.startCustomizingAnimation.
  late final Animation<double> _headerFade = CurvedAnimation(
    parent: ReverseAnimation(_edit),
    curve: const Cubic(0.4, 0, 1, 1),
    reverseCurve: const Cubic(0.2, 0, 1, 1),
  );

  /// The full quick settings' footer actions, a 48 dp row at the bottom of
  /// the screen (AOSP's footer actions), with 8 dp above it.
  static const double _footerHeight = 56;

  /// The quick settings' fraction: 0 the quick tiles, 1 the full QS.
  AnimationController get _expansion => widget.expansion.qs;

  static const double _cardBlurScale =
      _FullScreenShade._blurScale * shadeCardBlurRatio;

  bool _closedBefore = true;

  /// The full quick settings' tile pages; each pull starts on the first.
  final PageController _pages = PageController();

  /// The landscape split-shade left column's vertical scroll (resets on close).
  final ScrollController _leftScroll = ScrollController();

  /// Thresholds of the quick settings' fraction that change what the parts
  /// do (the list takes touches only on the quick tiles, the pages scroll
  /// only in the full quick settings): rebuilt only when crossed.
  final ShadeListScroll _listScroll = ShadeListScroll();
  final ValueNotifier<bool> _qsCollapsed = ValueNotifier<bool>(true);
  final ValueNotifier<bool> _qsFull = ValueNotifier<bool>(false);

  /// The stack's resting height in the first pull, from the layout.
  double _stackHeight = 0;

  /// The first tile page's motion: the wells of its two quick-tile rows are
  /// squashed (AOSP's QS squishiness) while the stack's top uncovers them,
  /// the other rows fade in with the quick settings' content.
  late final QsTileMotion _tileMotion = QsTileMotion(
    sharedRows: 2,
    squish: widget.expansion.panel.drive(
      Animatable<double>.fromCallback(
        (panel) => widget.expansion.pullsBoth.value
            ? 1
            : ShadeReveal.tileSquish(
                panel,
                stackHeight: _stackHeight,
                shelf: _listScroll.overflows,
              ),
      ),
    ),
    contentAlpha: widget.expansion.qs.drive(
      Animatable<double>.fromCallback(
        (e) => ((e - 0.43) / 0.57).clamp(0.0, 1.0),
      ),
    ),
    quickTilesAlpha: widget.expansion.qs.drive(
      Animatable<double>.fromCallback((e) => (1 - e / 0.5).clamp(0.0, 1.0)),
    ),
  );

  /// The media player's place, held while the shade moves: a player that
  /// starts, stops or goes away mid-pull would move the stack under the
  /// finger, so the change waits until the shade is at rest.
  ({bool shown, bool active})? _media;
  ShadeExpansion? _settleSource;

  bool get _shadeMoving =>
      widget.expansion.dragging ||
      widget.expansion.panel.isAnimating ||
      widget.expansion.qs.isAnimating;

  void _settled(AnimationStatus status) {
    if (status.isAnimating || !mounted) return;
    // A held media change shows now that the shade stopped.
    setState(() {});
  }

  void _listenSettle() {
    final source = widget.expansion;
    if (identical(source, _settleSource)) return;
    _settleSource?.panel.removeStatusListener(_settled);
    _settleSource?.qs.removeStatusListener(_settled);
    source.panel.addStatusListener(_settled);
    source.qs.addStatusListener(_settled);
    _settleSource = source;
  }

  void _trackQs() {
    final e = _expansion.value;
    final collapsed = e < 0.01;
    if (collapsed && !_qsCollapsed.value) {
      // Back on the quick tiles: the next expansion starts on the first
      // page (AOSP PaginatedGridLayout scrolls to it when QS listens again);
      // its quick tiles already show the same.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pages.hasClients &&
            _expansion.value < 0.01 &&
            (_pages.page ?? 0) != 0) {
          _pages.jumpToPage(0);
        }
      });
    }
    _qsCollapsed.value = collapsed;
    _qsFull.value = e >= 1;
    // AOSP stops editing as soon as the quick settings start to collapse.
    if (e < 1 && ref.read(qsEditingProvider)) {
      Future.microtask(() {
        if (mounted && _expansion.value < 1) {
          ref.read(qsEditingProvider.notifier).stop();
        }
      });
    }
  }

  @override
  void initState() {
    super.initState();
    widget.progress.addListener(_trackOpen);
    _trackOpen();
    _expansion.addListener(_trackQs);
    _trackQs();
    _listenSettle();
  }

  void _trackOpen() {
    final p = widget.progress.value;
    // Each pull reads the torch again: the slider may have switched it.
    if (_closedBefore && p > 0.001) {
      Future.microtask(() {
        if (mounted) ref.read(flashlightProvider.notifier).refresh();
      });
    }
    if (!_closedBefore && p <= 0.001) {
      if (_leftScroll.hasClients && _leftScroll.offset != 0) {
        _leftScroll.jumpTo(0);
      }
      if (_pages.hasClients && (_pages.page ?? 0) != 0) {
        _pages.jumpToPage(0);
      }
    }
    _closedBefore = p <= 0.001;
  }

  @override
  void didUpdateWidget(covariant _PixelShade oldWidget) {
    super.didUpdateWidget(oldWidget);
    _listenSettle();
    if (oldWidget.expansion.qs != widget.expansion.qs) {
      oldWidget.expansion.qs.removeListener(_trackQs);
      widget.expansion.qs.addListener(_trackQs);
      _trackQs();
    }
    if (oldWidget.progress != widget.progress) {
      oldWidget.progress.removeListener(_trackOpen);
      widget.progress.addListener(_trackOpen);
      _trackOpen();
    }
    if (widget.closed || !widget.active) {
      // Closed: every pull starts on the first tile page, out of editing.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pages.hasClients && (_pages.page ?? 0) != 0) _pages.jumpToPage(0);
        if (_leftScroll.hasClients && _leftScroll.offset != 0) {
          _leftScroll.jumpTo(0);
        }
        if (mounted && ref.read(qsEditingProvider)) {
          ref.read(qsEditingProvider.notifier).stop();
        }
        // Not left half-way for the next pull.
        if (mounted && !widget.active) _edit.value = 0;
      });
    }
  }

  @override
  void dispose() {
    widget.progress.removeListener(_trackOpen);
    _expansion.removeListener(_trackQs);
    _settleSource?.panel.removeStatusListener(_settled);
    _settleSource?.qs.removeStatusListener(_settled);
    _edit.dispose();
    _leftScroll.dispose();
    _listScroll.dispose();
    _qsCollapsed.dispose();
    _qsFull.dispose();
    _pages.dispose();
    super.dispose();
  }

  /// Settings grows out of what was pressed: a tile held, or a dialog's
  /// button (which closes the shade as before).
  void _openSettingsPage(String page) =>
      _unlocked(() => openPhoneSettingsFromShade(ref, page));

  /// Runs [action] now, or on a locked phone once it is unlocked: what the
  /// lock protects (Android's postQSRunnableDismissingKeyguard). Simple
  /// toggles (Bluetooth, flashlight, rotation, Do Not Disturb, the power
  /// profile) work over the lock screen, as on Android.
  /// Runs [action] after unlocking (for opening Settings, apps, editor).
  void _unlocked(VoidCallback action) =>
      ref.read(unlockThenProvider.notifier).run(action);

  /// Runs a secure QS tile action: requires unlock on the lock screen when
  /// EvolutionX's `qstile_requires_unlocking` is enabled.
  void _secureTile(VoidCallback action) {
    if (!ref
        .read(shellSettingsProvider)
        .quickSettings
        .secureTilesRequireUnlock) {
      action();
      return;
    }
    ref.read(unlockThenProvider.notifier).run(action);
  }

  /// VpnTile.showConnectDialogOrDisconnect: disconnects a running VPN;
  /// otherwise connects the only one, or lists them in "Connect to VPN"
  /// as the shade collapses.
  Future<void> _vpnTap() async {
    final network = ref.read(networkConnectivityProvider.notifier);
    if (ref.read(networkConnectivityProvider).snapshot.vpnActive) {
      await network.toggleVpn();
      return;
    }
    final profiles = await network.vpnProfiles();
    if (!mounted || profiles.isEmpty) return;
    if (profiles.length == 1) {
      await network.setVpnProfile(profiles.single.path, true);
      return;
    }
    // The shade collapses first: the dialog's layer would hold the shade's
    // frames back while it shows, and the shade would vanish in place.
    ref.read(referenceShellProvider.notifier).closeQuickSettings();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    showQuickSettingsDialog(
      ref,
      keyName: 'vpn-connect',
      debugLabel: 'Connect to VPN',
      // A plain AlertDialog: it grows from the middle, not the tile.
      origin: Rect.zero,
      builder: (close) => QuickSettingsVpnConnectDialog(
        profiles: profiles,
        onCancel: close.call,
        onPick: (profile) {
          close();
          unawaited(network.setVpnProfile(profile.path, true));
        },
      ),
    );
  }

  /// A dialog over a locked phone asks for the unlock instead.
  bool _askUnlock() {
    if (!ref
        .read(shellSettingsProvider)
        .quickSettings
        .secureTilesRequireUnlock) {
      return false;
    }
    final gate = ref.read(unlockThenProvider.notifier);
    if (!gate.locked) return false;
    gate.run();
    return true;
  }

  /// ic_qs_compass (EvolutionX, from crDroid).
  static const String _compassIcon =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path '
      'fill="#fff" fill-rule="evenodd" d="M25.9,3.3l7.8,19.1c0.4,1,0.4,2.2,0,'
      '3.3l-7.8,19.1c-0.7,1.7-3.1,1.7-3.8,0l-7.8-19.1c-0.4-1-0.4-2.2,0-3.3'
      'l7.8-19.1C22.8,1.6,25.2,1.6,25.9,3.3Z M24,20c-2.2,0-4,1.8-4,4s1.8,4,4,4'
      's4-1.8,4-4S26.2,20,24,20z M26,14v-4c0-1.1-0.9-2-2-2s-2,0.9-2,2v4c0,1.1,'
      '0.9,2,2,2S26,15.1,26,14z"/></svg>';

  /// CompassTile's label: the heading while on, "Compass" off.
  static String _compassLabel(CompassState compass, AppLocalizations l10n) {
    final heading = compass.heading;
    if (!compass.active) return l10n.quickSettingsCompass;
    if (heading == null) return l10n.quickSettingsCompassInit;
    return l10n.quickSettingsCompassValue(
      heading.toStringAsFixed(0),
      _cardinal(heading),
    );
  }

  /// CompassTile.formatValueWithCardinalDirection's eight directions.
  static String _cardinal(double degrees) {
    const directions = <String>['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return directions[(((degrees - 22.5) % 360) / 45).floor() + 1 & 7];
  }

  static const Set<String> _clockPackages = <String>{
    'com.google.android.deskclock',
    'com.android.deskclock',
  };

  /// The Alarm tile opens the clock app, as AOSP's AlarmTile does.
  void _openClock() => _unlocked(() {
    final apps = ref.read(homeGridControllerProvider).value?.known;
    final app = apps
        ?.map((item) => item.app)
        .where((app) => _clockPackages.contains(app?.startupWmClass))
        .firstOrNull;
    if (app == null) return;
    unawaited(
      launchEntryFromShade(
        ref,
        desktopEntry: app.id,
        start: (requestId, running) async =>
            running != null ||
            await ref
                .read(appLauncherProvider)
                .launch(app, launchRequestId: requestId),
      ),
    );
  });

  /// Every tile this phone can show, for the grid and the editor.
  List<QsTileSpec> _catalog(BuildContext context) {
    final ref = this.ref;
    final l10n = context.l10n;
    final profile = ref.watch(
      quickSettingsProvider.select((state) => state.profile),
    );
    final doNotDisturb = ref.watch(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
    );
    final settingsReady =
        ref.watch(shellSettingsSyncStatusProvider).phase ==
        ShellSettingsSyncPhase.ready;
    final rotationLock = ref.watch(rotationLockProvider);
    final recordingAvailable = ref.watch(
      screenRecordingProvider.select((s) => s.available),
    );
    final flashlightAvailable = ref.watch(
      flashlightProvider.select((s) => s.available),
    );
    final presentation = ref.watch(referenceShellPresentationProvider);
    final singleOutput =
        (ref
                .watch(sceneDisplayLayoutProvider(ShellPart.of(context)))
                ?.outputs
                .length ??
            0) <=
        1;
    final nfc = ref.watch(androidNfcProvider).value ?? -1;
    final compassAvailable = ref.watch(
      compassProvider.select((s) => s.available),
    );
    final cooling = ref.watch(coolingProvider);
    final use24h = localizedClockIs24Hour(context);
    return <QsTileSpec>[
      QsTileSpec(
        id: 'wifi',
        iconSvg: QsTileIcons.wifiOff,
        category: QsTileCategory.connectivity,
        icon: Icons.wifi_rounded,
        label: l10n.commonWifi,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final network = ref.watch(networkConnectivityProvider);
            final networkController = ref.read(
              networkConnectivityProvider.notifier,
            );
            final snapshot = network.snapshot;
            return QuickTile(
              icon: Icons.wifi_rounded,
              iconSvg: !snapshot.wirelessEnabled
                  ? QsTileIcons.wifiOff
                  : snapshot.networks.any((n) => n.connected)
                  ? QsTileIcons.wifiConnected
                  : QsTileIcons.wifiOn,
              onSettings: () => _openSettingsPage('wifi'),
              title: l10n.commonWifi,
              subtitle: wifiStatusLabel(network, l10n),
              active: snapshot.wirelessEnabled && snapshot.wifiDeviceAvailable,
              enabled:
                  !network.initializing &&
                  snapshot.serviceAvailable &&
                  snapshot.wifiDeviceAvailable &&
                  snapshot.wirelessHardwareEnabled &&
                  snapshot.radioPermission != NetworkPermission.denied &&
                  !network.radioChanging,
              busy: network.radioChanging,
              wide: wide,
              // Android's Internet tile asks for the unlock.
              onTap: () => _secureTile(networkController.toggleWireless),
              onDetails: (origin) => _askUnlock()
                  ? null
                  : showInternetPanel(
                      ref,
                      origin: origin,
                      openPage: _openSettingsPage,
                    ),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'bluetooth',
        iconSvg: QsTileIcons.bluetoothOff,
        category: QsTileCategory.connectivity,
        icon: Icons.bluetooth_rounded,
        label: l10n.commonBluetooth,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final bluetooth = ref.watch(bluetoothProvider);
            final bluetoothController = ref.read(bluetoothProvider.notifier);
            return QuickTile(
              icon: Icons.bluetooth_rounded,
              iconSvg: bluetooth.powerChanging
                  ? QsTileIcons.bluetoothSearch
                  : !bluetooth.powered
                  ? QsTileIcons.bluetoothOff
                  : bluetooth.devices.any((d) => d.connected)
                  ? QsTileIcons.bluetoothConnected
                  : QsTileIcons.bluetoothOn,
              // BluetoothTile's icons.
              avd: bluetooth.powerChanging
                  ? 'qs_bluetooth_icon_search'
                  : !bluetooth.powered
                  ? 'qs_bluetooth_icon_off'
                  : bluetooth.devices.any((d) => d.connected)
                  ? 'qs_bluetooth_icon_on'
                  : 'qs_bluetooth_icon_disconnected',
              onSettings: () => _openSettingsPage('bluetooth'),
              title: l10n.commonBluetooth,
              subtitle: bluetoothStatusLabel(bluetooth, l10n),
              active: bluetooth.powered && bluetooth.available,
              enabled:
                  !bluetooth.initializing &&
                  bluetooth.serviceAvailable &&
                  bluetooth.available &&
                  !bluetooth.powerChanging,
              busy: bluetooth.powerChanging,
              wide: wide,
              onTap: () => _secureTile(bluetoothController.togglePower),
              onDetails: (origin) => _askUnlock()
                  ? null
                  : showBluetoothPanel(
                      ref,
                      origin: origin,
                      openPage: _openSettingsPage,
                    ),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'airplane',
        iconSvg: QsTileIcons.airplane,
        category: QsTileCategory.connectivity,
        icon: Icons.airplanemode_active_rounded,
        label: l10n.quickSettingsAirplane,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final airplane = ref.watch(airplaneModeProvider);
            return QuickTile(
              icon: Icons.airplanemode_active_rounded,
              iconSvg: QsTileIcons.airplane,
              avd: airplane.on ? 'qs_airplane_icon_on' : 'qs_airplane_icon_off',
              onSettings: () => _openSettingsPage('mobile'),
              title: l10n.quickSettingsAirplane,
              active: airplane.on,
              enabled: airplane.available && !airplane.changing,
              busy: airplane.changing,
              wide: wide,
              onTap: () =>
                  _secureTile(ref.read(airplaneModeProvider.notifier).toggle),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'silent',
        iconSvg: QsTileIcons.dndOff,
        category: QsTileCategory.utilities,
        icon: Icons.do_not_disturb_on_rounded,
        label: l10n.quickSettingsDoNotDisturb,
        build: (wide) => QuickTile(
          icon: Icons.do_not_disturb_on_rounded,
          iconSvg: doNotDisturb ? QsTileIcons.dndOn : QsTileIcons.dndOff,
          avd: doNotDisturb ? 'qs_dnd_icon_on' : 'qs_dnd_icon_off',
          onSettings: () => _openSettingsPage('notifications'),
          title: l10n.quickSettingsDoNotDisturb,
          active: doNotDisturb,
          enabled: settingsReady,
          wide: wide,
          onTap: ref
              .read(desktopNotificationsProvider.notifier)
              .toggleDoNotDisturb,
        ),
      ),
      if (rotationLock.supported)
        QsTileSpec(
          id: 'rotation',
          iconSvg: QsTileIcons.autoRotate,
          category: QsTileCategory.display,
          icon: Icons.screen_rotation_rounded,
          label: l10n.quickSettingsAutoRotate,
          build: (wide) => QuickTile(
            icon: rotationLock.locked
                ? Icons.screen_lock_rotation_rounded
                : Icons.screen_rotation_rounded,
            iconSvg: QsTileIcons.autoRotate,
            avd: rotationLock.locked
                ? 'qs_auto_rotate_icon_off'
                : 'qs_auto_rotate_icon_on',
            title: l10n.quickSettingsAutoRotate,
            onSettings: () => _openSettingsPage('display'),
            active: !rotationLock.locked,
            enabled: !rotationLock.busy,
            busy: rotationLock.busy,
            wide: wide,
            onTap: () => _secureTile(
              () => ref.read(rotationLockProvider.notifier).toggle(),
            ),
          ),
        ),
      QsTileSpec(
        id: 'night_light',
        category: QsTileCategory.display,
        icon: Icons.nightlight_round,
        label: l10n.quickSettingsNightLight,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final on = ref.watch(
              shellSettingsProvider.select((s) => s.display.nightLight),
            );
            final schedule = ref.watch(
              shellSettingsProvider.select((s) => s.display.nightLightSchedule),
            );
            return QuickTile(
              icon: Icons.nightlight_round,
              avd: on ? 'qs_nightlight_icon_on' : 'qs_nightlight_icon_off',
              onSettings: () => _openSettingsPage('display.nightlight'),
              title: l10n.quickSettingsNightLight,
              subtitle: _scheduleLabel(schedule, on, l10n, use24h),
              active: on,
              enabled: settingsReady,
              wide: wide,
              onTap: () =>
                  ref.read(shellSettingsProvider.notifier).setNightLight(!on),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'extra_dim',
        category: QsTileCategory.display,
        icon: Icons.brightness_low_rounded,
        label: l10n.quickSettingsExtraDim,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final on = ref.watch(
              shellSettingsProvider.select((s) => s.display.extraDim),
            );
            return QuickTile(
              icon: Icons.brightness_low_rounded,
              avd: on ? 'qs_extra_dim_icon_on' : 'qs_extra_dim_icon_off',
              onSettings: () => _openSettingsPage('display.dim'),
              title: l10n.quickSettingsExtraDim,
              active: on,
              enabled: settingsReady,
              wide: wide,
              onTap: () =>
                  ref.read(shellSettingsProvider.notifier).setExtraDim(!on),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'dark_theme',
        category: QsTileCategory.display,
        icon: Icons.contrast_rounded,
        label: l10n.quickSettingsDarkTheme,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final on = ref.watch(
              shellSettingsProvider.select(
                (s) =>
                    s.appearance.colorSchemePreference !=
                    DesktopColorSchemePreference.preferLight,
              ),
            );
            final schedule = ref.watch(
              shellSettingsProvider.select((s) => s.display.darkSchedule),
            );
            return QuickTile(
              icon: Icons.contrast_rounded,
              avd: on
                  ? 'qs_light_dark_theme_icon_on'
                  : 'qs_light_dark_theme_icon_off',
              onSettings: () => _openSettingsPage('display.dark'),
              title: l10n.quickSettingsDarkTheme,
              subtitle: _scheduleLabel(schedule, on, l10n, use24h),
              active: on,
              enabled: settingsReady,
              wide: wide,
              onTap: () =>
                  ref.read(shellSettingsProvider.notifier).setDarkTheme(!on),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'power_profile',
        category: QsTileCategory.utilities,
        icon: profileIcon(profile),
        label: profileLabel(profile, l10n),
        build: (wide) => QuickTile(
          icon: profileIcon(profile),
          onSettings: () => _openSettingsPage('battery'),
          title: profileLabel(profile, l10n),
          active: profile != PowerProfile.balanced,
          wide: wide,
          onTap: () => _secureTile(
            ref.read(quickSettingsProvider.notifier).cycleProfile,
          ),
        ),
      ),
      if (flashlightAvailable)
        QsTileSpec(
          id: 'flashlight',
          iconSvg: QsTileIcons.flashlightOff,
          category: QsTileCategory.utilities,
          icon: Icons.flashlight_on_rounded,
          label: l10n.quickSettingsFlashlight,
          build: (wide) => Consumer(
            builder: (context, ref, _) {
              final flashlight = ref.watch(flashlightProvider);
              return QuickTile(
                icon: flashlight.on
                    ? Icons.flashlight_on_rounded
                    : Icons.flashlight_off_rounded,
                iconSvg: flashlight.on
                    ? QsTileIcons.flashlightOn
                    : QsTileIcons.flashlightOff,
                avd: flashlight.on
                    ? 'qs_flashlight_icon_on'
                    : 'qs_flashlight_icon_off',
                title: l10n.quickSettingsFlashlight,
                // FlashlightTile with strength control: the level while on.
                subtitle: flashlight.on
                    ? '${(flashlight.percent * 100).round()}%'
                    : null,
                active: flashlight.on,
                wide: wide,
                onTap: () => ref.read(flashlightProvider.notifier).toggle(),
                // A long press opens the strength dialog (FlashlightDialog-
                // Delegate), grown out of the tile.
                onLongDetails: (origin) => showQuickSettingsDialog(
                  ref,
                  keyName: 'flashlight-strength',
                  debugLabel: 'Flashlight strength',
                  origin: origin,
                  builder: (close) => TorchStrengthDialog(close: close),
                ),
              );
            },
          ),
        ),
      QsTileSpec(
        id: 'battery',
        iconSvg: QsTileIcons.batterySaverOff,
        category: QsTileCategory.utilities,
        icon: Icons.battery_saver_rounded,
        label: l10n.quickSettingsBatterySaver,
        build: (wide) => QuickTile(
          icon: Icons.battery_saver_rounded,
          iconSvg: profile == PowerProfile.powerSave
              ? QsTileIcons.batterySaverOn
              : QsTileIcons.batterySaverOff,
          avd: profile == PowerProfile.powerSave
              ? 'qs_battery_saver_icon_on'
              : 'qs_battery_saver_icon_off',
          onSettings: () => _openSettingsPage('battery'),
          title: l10n.quickSettingsBatterySaver,
          active: profile == PowerProfile.powerSave,
          wide: wide,
          onTap: () => ref
              .read(quickSettingsProvider.notifier)
              .setProfile(
                profile == PowerProfile.powerSave
                    ? PowerProfile.balanced
                    : PowerProfile.powerSave,
              ),
        ),
      ),
      QsTileSpec(
        id: 'alarm',
        iconSvg: QsTileIcons.alarm,
        category: QsTileCategory.utilities,
        icon: Icons.alarm_rounded,
        label: l10n.quickSettingsAlarm,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final nextAlarm = ref.watch(nextAlarmProvider).value;
            return QuickTile(
              icon: Icons.alarm_rounded,
              iconSvg: QsTileIcons.alarm,
              title: l10n.quickSettingsAlarm,
              // AOSP AlarmTile: the next alarm as "EHm" (or "Ehma").
              subtitle: nextAlarm == null
                  ? null
                  : DateFormat(use24h ? 'E HH:mm' : 'E h:mm a')
                        .format(nextAlarm),
              active: nextAlarm != null,
              wide: wide,
              onTap: _openClock,
            );
          },
        ),
      ),
      if (compassAvailable)
        QsTileSpec(
          id: 'compass',
          iconSvg: _compassIcon,
          category: QsTileCategory.utilities,
          icon: Icons.explore_rounded,
          label: l10n.quickSettingsCompass,
          build: (wide) => Consumer(
            builder: (context, ref, _) {
              final compass = ref.watch(compassProvider);
              return QuickTile(
                icon: Icons.explore_rounded,
                iconSvg: _compassIcon,
                // CompassTile turns the needle to north.
                iconTurns: -(compass.heading ?? 0) / 360,
                title: _compassLabel(compass, l10n),
                active: compass.active,
                wide: wide,
                onTap: () =>
                    unawaited(ref.read(compassProvider.notifier).toggle()),
              );
            },
          ),
        ),
      for (final part in CoolingPart.values)
        if (cooling.auto(part) case final auto?)
          QsTileSpec(
            id: part == CoolingPart.fan ? 'fan' : 'cooling',
            iconSvg: part == CoolingPart.fan
                ? QsTileIcons.fan
                : QsTileIcons.liquidCooling,
            category: QsTileCategory.utilities,
            icon: part == CoolingPart.fan
                ? Icons.toys_rounded
                : Icons.water_drop_rounded,
            label: part == CoolingPart.fan
                ? l10n.quickSettingsCoolingFan
                : l10n.quickSettingsLiquidCooling,
            build: (wide) => QuickTile(
              icon: part == CoolingPart.fan
                  ? Icons.toys_rounded
                  : Icons.water_drop_rounded,
              iconSvg: part == CoolingPart.fan
                  ? QsTileIcons.fan
                  : QsTileIcons.liquidCooling,
              title: part == CoolingPart.fan
                  ? l10n.quickSettingsCoolingFan
                  : l10n.quickSettingsLiquidCooling,
              // Game Mode's own fan and pump settings win while it runs.
              subtitle: cooling.gameMode
                  ? l10n.quickSettingsGameMode
                  : auto
                  ? l10n.quickSettingsCoolingAuto
                  : l10n.quickSettingsCoolingOff,
              active: auto && !cooling.gameMode,
              enabled: !cooling.gameMode,
              wide: wide,
              onTap: () =>
                  unawaited(ref.read(coolingProvider.notifier).toggle(part)),
            ),
          ),
      if (recordingAvailable)
        QsTileSpec(
          id: 'screen_record',
          iconSvg: QsTileIcons.screenRecordOff,
          category: QsTileCategory.utilities,
          icon: Icons.radio_button_checked_rounded,
          label: l10n.quickSettingsScreenRecording,
          build: (wide) => Consumer(
            builder: (context, ref, _) {
              final recording = ref.watch(screenRecordingProvider);
              return QuickTile(
                icon: recording.recording || recording.countingDown
                    ? Icons.stop_circle_rounded
                    : Icons.radio_button_checked_rounded,
                iconSvg: recording.recording || recording.countingDown
                    ? QsTileIcons.screenRecordOn
                    : QsTileIcons.screenRecordOff,
                avd: recording.recording || recording.countingDown
                    ? 'qs_screen_record_icon_on'
                    : 'qs_screen_record_icon_off',
                title: recording.countingDown
                    ? 'Starting in ${recording.countdownSeconds}...'
                    : recording.recording
                    ? l10n.quickSettingsRecording
                    : l10n.quickSettingsScreenRecording,
                subtitle: recording.countingDown
                    ? 'Tap to cancel'
                    : recording.recording
                    ? 'Tap to stop'
                    : null,
                active: recording.recording || recording.countingDown,
                enabled: !recording.busy,
                busy: recording.busy,
                wide: wide,
                onTap: () {},
                onTapWithOrigin: (origin) {
                  if (recording.countingDown) {
                    ref
                        .read(screenRecordingProvider.notifier)
                        .cancelCountdown();
                    return;
                  }
                  if (recording.recording) {
                    ref.read(screenRecordingProvider.notifier).stop();
                    return;
                  }
                  if (_askUnlock()) return;
                  showQuickSettingsDialog(
                    ref,
                    keyName: 'screen-record',
                    debugLabel: 'Record your screen',
                    origin: origin,
                    builder: (close) => ScreenRecordDialog(
                      close: close,
                      onStart: (options) {
                        close.now();
                        ref
                            .read(referenceShellProvider.notifier)
                            .closeQuickSettings();
                        ref
                            .read(screenRecordingProvider.notifier)
                            .startWithOptions(options);
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      QsTileSpec(
        id: 'mobile_data',
        iconSvg: QsTileIcons.cellOff,
        category: QsTileCategory.connectivity,
        icon: Icons.swap_vert_rounded,
        label: l10n.mobileData,
        build: (wide) => MobileDataTile(
          wide: wide,
          onSettings: () => _openSettingsPage('mobile'),
          // MobileDataTile: the Internet dialog with the mobile switches.
          onDetails: (origin) => _askUnlock()
              ? null
              : showInternetPanel(
                  ref,
                  origin: origin,
                  openPage: _openSettingsPage,
                  mobile: true,
                ),
        ),
      ),
      QsTileSpec(
        id: 'hotspot',
        iconSvg: QsTileIcons.hotspotOff,
        category: QsTileCategory.connectivity,
        icon: Icons.wifi_tethering_rounded,
        label: l10n.quickSettingsHotspot,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final snapshot = ref.watch(
              networkConnectivityProvider.select((s) => s.snapshot),
            );
            final networkController = ref.read(
              networkConnectivityProvider.notifier,
            );
            return QuickTile(
              icon: Icons.wifi_tethering_rounded,
              iconSvg: snapshot.hotspotActive
                  ? QsTileIcons.hotspotOn
                  : QsTileIcons.hotspotOff,
              avd: snapshot.hotspotActive
                  ? 'qs_hotspot_icon_on'
                  : 'qs_hotspot_icon_off',
              onSettings: () => _openSettingsPage('hotspot'),
              title: l10n.quickSettingsHotspot,
              // AOSP HotspotTile: the connected devices while on.
              subtitle: snapshot.hotspotActive
                  ? l10n.quickSettingsHotspotDevices(
                      snapshot.hotspotClientCount,
                    )
                  : null,
              active: snapshot.hotspotActive,
              enabled:
                  snapshot.serviceAvailable && snapshot.wifiDeviceAvailable,
              wide: wide,
              onTap: () => _secureTile(() async {
                if (!await networkController.toggleHotspot()) {
                  _openSettingsPage('hotspot');
                }
              }),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'vpn',
        iconSvg: QsTileIcons.vpn,
        category: QsTileCategory.connectivity,
        icon: Icons.vpn_key_rounded,
        label: l10n.quickSettingsVpn,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final snapshot = ref.watch(
              networkConnectivityProvider.select((s) => s.snapshot),
            );
            return QuickTile(
              icon: Icons.vpn_key_rounded,
              iconSvg: QsTileIcons.vpn,
              // VpnTile: a long press opens VPN settings.
              onSettings: () => _openSettingsPage('vpn'),
              title: l10n.quickSettingsVpn,
              subtitle: snapshot.activeVpnName,
              active: snapshot.vpnActive,
              // Unavailable without a VPN to connect.
              enabled:
                  snapshot.serviceAvailable &&
                  (ref.watch(_vpnProfilesProvider).value?.isNotEmpty ?? true),
              wide: wide,
              onTap: () => _secureTile(_vpnTap),
            );
          },
        ),
      ),
      if (nfc >= 0)
        QsTileSpec(
          id: 'nfc',
          iconSvg: QsTileIcons.nfc,
          category: QsTileCategory.connectivity,
          icon: Icons.nfc_rounded,
          label: l10n.quickSettingsNfc,
          build: (wide) => QuickTile(
            icon: Icons.nfc_rounded,
            iconSvg: QsTileIcons.nfc,
            title: l10n.quickSettingsNfc,
            active: nfc == 1,
            wide: wide,
            // NfcTile asks for the unlock.
            onTap: () => _unlocked(
              () => unawaited(
                ref.read(androidNfcServiceProvider).setEnabled(nfc != 1),
              ),
            ),
          ),
        ),
      if (singleOutput)
        QsTileSpec(
          id: 'desktop',
          iconSvg: QsTileIcons.desktop,
          category: QsTileCategory.display,
          icon: Icons.desktop_windows_rounded,
          label: l10n.shellPresentationDesktop,
          build: (wide) => QuickTile(
            icon: Icons.desktop_windows_rounded,
            iconSvg: QsTileIcons.desktop,
            onSettings: () => _openSettingsPage('monitor'),
            title: l10n.shellPresentationDesktop,
            active: presentation == ReferenceShellProfile.desktop,
            wide: wide,
            onTap: () => _unlocked(() {
              ref.read(referenceShellProvider.notifier).closeQuickSettings();
              ref.read(referenceShellPresentationProvider.notifier).toggle();
            }),
          ),
        ),
    ];
  }

  /// The placed tiles, in the saved order.
  List<Widget> _tiles(List<QsTileSpec> catalog, {required bool hideLabel}) {
    final byId = <String, QsTileSpec>{
      for (final spec in catalog) spec.id: spec,
    };
    return <Widget>[
      for (final slot in ref.watch(qsTileLayoutProvider))
        if (byId[slot.id] case final spec?)
          QsTileSize(
            key: ValueKey<String>(slot.id),
            wide: !hideLabel && slot.wide,
            child: spec.build(!hideLabel && slot.wide),
          ),
    ];
  }

  /// The gear: Settings grows out of it (FooterActionsViewModel's
  /// startActivity with the button's expandable).
  void _openSettings() => _unlocked(() => openPhoneSettingsFromShade(ref));

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final qs = ref.watch(shellSettingsProvider.select((s) => s.quickSettings));
    final columns = landscape ? qs.columnsLandscape : qs.columnsPortrait;
    final rowsPerPage = landscape ? qs.rowsLandscape : qs.rowsPortrait;
    final quickRows = landscape
        ? math.min(2, rowsPerPage)
        : math.min(qs.quickRowsPortrait, rowsPerPage);
    final catalog = _catalog(context);
    final tiles = _tiles(catalog, hideLabel: qs.hideLabel);
    final pages = PixelPagedTileGrid.pagesOf(
      tiles,
      columns: columns,
      maxRows: rowsPerPage,
    );
    final rows = PixelPagedTileGrid.rowsOf(
      pages.isEmpty ? tiles : pages.first,
      columns: columns,
    );
    final gridHeight = PixelPagedTileGrid.heightOf(
      tiles,
      columns: columns,
      maxRows: rowsPerPage,
    );
    // The first pull shows the configured quick QS rows.
    final twoRows = PixelPagedTileGrid.gridHeight(math.min(quickRows, rows));
    // The media player under the tiles: in the quick tiles only while
    // active (AOSP showsOnlyActiveMedia), in the full quick settings always.
    final media = (
      shown: ref.watch(mediaCardProvider.select((card) => card != null)),
      active: ref.watch(
        mediaCardProvider.select((card) => card?.active ?? false),
      ),
    );
    if (_media == null || !_shadeMoving) _media = media;
    final mediaShown = _media!.shown;
    final mediaActive = _media!.active;
    final sliderShown = qs.brightnessSlider;
    final sliderAtBottom = qs.sliderPosition == QsSliderPosition.bottom;
    final editing = ref.watch(qsEditingProvider);
    final home = ref.watch(
      referenceShellProvider.select(
        (state) =>
            state.primaryWindow == null ||
            state.overviewVisible ||
            state.homeTransitionActive,
      ),
    );
    final pushback = landscape
        ? 0.0
        : home
        ? _FullScreenShade._pushbackHome
        : _FullScreenShade._pushbackApp;
    final theme = ShellTheme.of(context);
    final scheme = phoneSchemeOf(context);
    final scale = PixelShadeViewport.scaleOf(context);
    final output = ref.watch(
      displayLayoutProvider.select((layout) => layout?.mainOutput),
    );
    // The cards blur what is behind the shade as the shade does
    // (_FullScreenShade), only less, from the same backdrop group.
    final cardBlur = output != null && theme.backdropBlurEnabled
        ? ShadeCardBlur(
            theme: theme,
            output: output,
            scale: _cardBlurScale,
            backdropKey: BackdropGroup.of(context)?.backdropKey,
          )
        : null;
    // Every part is built once; the fractions only move, clip and fade
    // them (ShadeStackLayout).
    final shade = ShadeDismissGesture(
      expansion: widget.expansion,
      child: Padding(
        // The parts are placed from the top of the screen, as on
        // EvolutionX.
        padding: EdgeInsets.fromLTRB(
          PixelQs.margin + padding.left,
          0,
          PixelQs.margin + padding.right,
          0,
        ),
        child: ShadeStackLayout(
          panel: widget.progress,
          qs: _expansion,
          splitShade: landscape,
          overshoot: widget.expansion.overshoot,
          overscroll: widget.expansion.overscroll,
          brightnessMirror: widget.expansion.brightnessMirror,
          blur: widget.expansion.blur,
          cardBlur: cardBlur,
          shadeColor: theme.backdropBlurEnabled
              ? phoneShadePanel(scheme)
              : scheme.shadePanelFallback,
          pushback: pushback,
          cardBlurEnabled: !editing,
          pullsBoth: widget.expansion.pullsBoth,
          listScroll: _listScroll,
          panelColor: phoneNotificationPanel(scheme),
          sideMargin: PixelQs.margin,
          quickTilesHeight: twoRows,
          mediaActive: mediaActive,
          sliderAlways: sliderShown == QsBrightnessSliderShown.always,
          sliderAtBottom: sliderAtBottom,
          headerFade: _headerFade,
          contentFade: _contentFade,
          onTravel: (travel) {
            _stackHeight = ShadeReveal.stackHeight(travel);
            // The finger moves the notification stack 1:1 (AOSP's quick
            // settings expansion height).
            if (travel > 120) {
              widget.expansion
                ..qsTravel = travel * scale
                ..quickTilesTravel =
                    widget.expansion.screenTravel +
                    ShadeReveal.tilesPastBottom(travel) * scale;
            }
          },
          children: <Widget>[
            for (final part in _HeaderPart.values)
              ShadeStackSlot(
                part: part.slot,
                child: RepaintBoundary(child: _PixelHeader(part: part)),
              ),
            if (landscape)
              ShadeStackSlot(
                part: ShadePart.grid,
                // The column still cuts what scrolls past it, but leaves room
                // for the brightness slider's mirror backdrop, which reaches
                // 10 dp past the slider's sides and 6 dp above and below.
                child: ClipRect(
                  clipper: const _InflatedClip(
                    EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  child: SingleChildScrollView(
                    controller: _leftScroll,
                    physics: const ClampingScrollPhysics(),
                    clipBehavior: Clip.none,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (!sliderAtBottom &&
                            sliderShown != QsBrightnessSliderShown.never)
                          Padding(
                            // Android: 14 dp from the slider to the tiles.
                            padding: const EdgeInsets.only(bottom: 14),
                            child: QsSliders(
                              onDraggingChanged:
                                  widget.expansion.setBrightnessMirror,
                            ),
                          ),
                        AnimatedBuilder(
                          animation: widget.expansion.brightnessMirror,
                          builder: (context, child) {
                            final alpha =
                                1 -
                                widget.expansion.brightnessMirror.value.clamp(
                                  0.0,
                                  1.0,
                                );
                            return IgnorePointer(
                              ignoring: alpha < 0.5,
                              child: Opacity(opacity: alpha, child: child),
                            );
                          },
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              RepaintBoundary(
                                child: SizedBox(
                                  height: gridHeight,
                                  child: PixelPagedTileGrid(
                                    tiles: tiles,
                                    controller: _pages,
                                    scrollable: true,
                                    columns: columns,
                                    maxRows: rowsPerPage,
                                  ),
                                ),
                              ),
                              RepaintBoundary(
                                child: SizedBox(
                                  height: PixelPagedTileGrid.footerHeight,
                                  child: Row(
                                    children: <Widget>[
                                      const Expanded(child: _DataUsageLine()),
                                      PixelPagerDots(
                                        controller: _pages,
                                        count: pages.length,
                                      ),
                                      Expanded(
                                        child: Align(
                                          alignment:
                                              AlignmentDirectional.centerEnd,
                                          child:
                                              ref.watch(
                                                shellSettingsProvider.select(
                                                  (s) =>
                                                      s.quickSettings.showEdit,
                                                ),
                                              )
                                              ? _EditButton(
                                                  onTap: () => _unlocked(
                                                    ref
                                                        .read(
                                                          qsEditingProvider
                                                              .notifier,
                                                        )
                                                        .start,
                                                  ),
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (mediaShown)
                                const Padding(
                                  padding: EdgeInsets.only(
                                    top: PixelMediaCard.gap,
                                  ),
                                  child: RepaintBoundary(
                                    child: PixelMediaCard(),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (sliderAtBottom &&
                            sliderShown != QsBrightnessSliderShown.never)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: QsSliders(
                              onDraggingChanged:
                                  widget.expansion.setBrightnessMirror,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              )
            else ...<Widget>[
              ShadeStackSlot(
                part: ShadePart.slider,
                child: sliderShown == QsBrightnessSliderShown.never
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: QsSliders(
                          onDraggingChanged:
                              widget.expansion.setBrightnessMirror,
                        ),
                      ),
              ),
              ShadeStackSlot(
                part: ShadePart.grid,
                child: RepaintBoundary(
                  child: SizedBox(
                    height: gridHeight,
                    // The pages scroll only in the full quick settings.
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _qsFull,
                      builder: (context, full, _) => PixelPagedTileGrid(
                        tiles: tiles,
                        controller: _pages,
                        scrollable: full,
                        columns: columns,
                        maxRows: rowsPerPage,
                        motion: quickRows == _tileMotion.sharedRows
                            ? _tileMotion
                            : QsTileMotion(
                                sharedRows: quickRows,
                                squish: _tileMotion.squish,
                                contentAlpha: _tileMotion.contentAlpha,
                                quickTilesAlpha: _tileMotion.quickTilesAlpha,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              ShadeStackSlot(
                part: ShadePart.gridFooter,
                child: RepaintBoundary(
                  child: SizedBox(
                    height: PixelPagedTileGrid.footerHeight,
                    // AOSP FooterBar: the build number (EvolutionX: data
                    // usage) at the start, the page dots centred, the edit
                    // button at the end.
                    child: Row(
                      children: <Widget>[
                        const Expanded(child: _DataUsageLine()),
                        PixelPagerDots(controller: _pages, count: pages.length),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            // EvolutionX's qs_footer_show_edit.
                            child:
                                ref.watch(
                                  shellSettingsProvider.select(
                                    (s) => s.quickSettings.showEdit,
                                  ),
                                )
                                ? _EditButton(
                                    onTap: () => _unlocked(
                                      ref
                                          .read(qsEditingProvider.notifier)
                                          .start,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (mediaShown)
                const ShadeStackSlot(
                  part: ShadePart.media,
                  child: Padding(
                    padding: EdgeInsets.only(top: PixelMediaCard.gap),
                    child: RepaintBoundary(child: PixelMediaCard()),
                  ),
                ),
            ],
            // AOSP: the footer actions (settings, power) belong to the full
            // quick settings, under the tiles; they grow in with it.
            ShadeStackSlot(
              part: ShadePart.footer,
              child: RepaintBoundary(
                child: SizedBox(
                  height: _footerHeight,
                  child: Align(
                    alignment: AlignmentDirectional.bottomEnd,
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: Consumer(
                          builder: (context, ref, _) => ShadeActions(
                            showSettings: ref.watch(
                              shellSettingsProvider.select(
                                (s) => s.quickSettings.showSettings,
                              ),
                            ),
                            showPower: ref.watch(
                              shellSettingsProvider.select(
                                (s) => s.quickSettings.showPowerMenu,
                              ),
                            ),
                            onOpenPower: () => showPowerSessionSurface(ref),
                            onOpenSettings: _openSettings,
                            activeApps: ref.watch(
                              activeAppsProvider.select(
                                (apps) => apps.value?.length ?? 0,
                              ),
                            ),
                            onActiveApps: (origin) => _askUnlock()
                                ? null
                                : showQuickSettingsDialog(
                                    ref,
                                    keyName: 'active-apps',
                                    debugLabel: 'Active apps',
                                    origin: origin,
                                    wide: true,
                                    builder: (close) =>
                                        QuickSettingsActiveAppsDialog(
                                          onClose: close.call,
                                        ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Notifications below the first pull's tiles; the full quick
            // settings push them away. On the first pull they come down
            // from the top squashed and fade in (AndroidStackExpansion).
            ShadeStackSlot(
              part: ShadePart.list,
              child: RepaintBoundary(
                child: ValueListenableBuilder<bool>(
                  valueListenable: _qsCollapsed,
                  builder: (context, collapsed, _) => _Notifications(
                    progress: widget.progress,
                    closed: widget.closed,
                    active: widget.active && (landscape || collapsed),
                    expansion: widget.expansion,
                    scroll: _listScroll,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    // AOSP's edit mode takes the shade's place, over the same background.
    ref.listen(qsEditingProvider, (_, editing) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _edit.value = editing ? 1 : 0;
      } else if (editing) {
        _edit.forward();
      } else {
        _edit.reverse();
      }
    });
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _QsHeaderImage(
          enabled: qs.headerImage && qs.headerImagePath.isNotEmpty,
          path: qs.headerImagePath,
          height: qs.headerImageHeight.toDouble(),
          shadow: qs.headerImageShadow / 255.0,
          panel: widget.progress,
          brightnessMirror: widget.expansion.brightnessMirror,
        ),
        IgnorePointer(
          key: const ValueKey<String>('shade-body'),
          ignoring: editing,
          child: shade,
        ),
        // Only build the tile editor while editing or fading out.
        AnimatedBuilder(
          animation: _edit,
          builder: (context, _) => editing || !_edit.isDismissed
              ? FadeTransition(
                  opacity: _editorFade,
                  child: IgnorePointer(
                    ignoring: !editing,
                    child: QsTileEditor(catalog: catalog),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// The shade's header: the status row (time, date, status icons) on the
/// first pull; on the full quick settings a large clock with the date and
/// the network's name.
/// The shade header's parts, which ShadeStackLayout moves on their own.
enum _HeaderPart {
  clock(ShadePart.clock),
  date(ShadePart.date),
  icons(ShadePart.icons),
  carrier(ShadePart.carrier);

  const _HeaderPart(this.slot);
  final ShadePart slot;
}

/// One part of the shade header (time, date, status icons, operator), at
/// the first pull's size; the full quick settings' clock is this one
/// scaled (AOSP qqs_expand_clock_scale).
class _PixelHeader extends ConsumerWidget {
  const _PixelHeader({required this.part});

  final _HeaderPart part;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = phoneSchemeOf(context);
    // Android TextAppearance.QS.Status: status_bar_shade_header_text_size_sp
    // 14 sp, variable-body-medium-emphasized (500, opsz 14), letter spacing
    // 0.01 em (0.14 dp), shade_header_text_color.
    final text = TextStyle(
      color: scheme.onSurface,
      fontSize: 14,
      fontWeight: FontWeight.w500,
      fontVariations: const <FontVariation>[
        FontVariation('wght', 500),
        FontVariation('opsz', 14),
      ],
      letterSpacing: 0.14,
      height: 1.2,
    );
    // Android TextAppearance.QS.Status.Clock: variable-display-small-emphasized
    // (14 sp scaled by qqs_expand_clock_scale, Google Sans Flex with ROND 100).
    final clockText = text.copyWith(
      fontVariations: const <FontVariation>[
        FontVariation('wght', 500),
        FontVariation('opsz', 14),
        FontVariation('ROND', 100),
      ],
    );
    final clockStyle = ref.watch(
      shellSettingsProvider.select((s) => s.quickSettings.headerClockStyle),
    );
    final Widget child = switch (part) {
      _HeaderPart.clock => _HeaderClock(
        now: ref.watch(clockProvider).value ?? DateTime.now(),
        style: clockStyle,
        baseText: clockText,
        scheme: scheme,
      ),
      // Android's short date ("Sat, 21 Nov"), which always fits.
      _HeaderPart.date => Text(
        localizedShortDate(
          context,
          ref.watch(clockProvider).value ?? DateTime.now(),
        ),
        maxLines: 1,
        style: text,
      ),
      // The cluster is drawn in Larks's units; in dp it would come out
      // larger than Android's.
      // Android's shade header: the privacy chip takes the status icons'
      // place while a sensor is in use.
      _HeaderPart.icons =>
        ref.watch(privacyKindsProvider).isNotEmpty
            ? const HeaderPrivacyChip(scale: phoneStatusIconScale)
            : StatusCluster(
                battery: ref.watch(batteryProvider),
                color: scheme.onSurface,
                scale: phoneStatusIconScale,
              ),
      _HeaderPart.carrier => Text(
        (ref.watch(mobileNetworkProvider).value?.operatorName ?? '')
            .toUpperCase(),
        style: text,
      ),
    };
    // The privacy chip opens its dialog; the rest of the header ignores
    // touches, which go to the shade.
    if (child is HeaderPrivacyChip) return child;
    return IgnorePointer(child: child);
  }
}

class _HeaderClock extends StatelessWidget {
  const _HeaderClock({
    required this.now,
    required this.style,
    required this.baseText,
    required this.scheme,
  });

  final DateTime now;
  final QsHeaderClockStyle style;
  final TextStyle baseText;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final formatted = localizedTime(context, now);
    return switch (style) {
      QsHeaderClockStyle.standard => Text(formatted, style: baseText),
      QsHeaderClockStyle.simple => Text(
        formatted,
        style: baseText.copyWith(
          fontWeight: FontWeight.w300,
          fontVariations: const <FontVariation>[
            FontVariation('wght', 300),
            FontVariation('opsz', 14),
            FontVariation('ROND', 100),
          ],
        ),
      ),
      QsHeaderClockStyle.chip => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          formatted,
          style: baseText.copyWith(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w600,
            fontVariations: const <FontVariation>[
              FontVariation('wght', 600),
              FontVariation('opsz', 14),
              FontVariation('ROND', 100),
            ],
          ),
        ),
      ),
      QsHeaderClockStyle.oxygen => RichText(
        text: TextSpan(
          style: baseText.copyWith(
            fontWeight: FontWeight.w600,
            fontVariations: const <FontVariation>[
              FontVariation('wght', 600),
              FontVariation('opsz', 14),
              FontVariation('ROND', 100),
            ],
          ),
          children: <InlineSpan>[
            for (var i = 0; i < formatted.length; i++)
              TextSpan(
                text: formatted[i],
                style: formatted[i] == '1' && i < 2
                    ? const TextStyle(color: Color(0xFFE53935))
                    : null,
              ),
          ],
        ),
      ),
      QsHeaderClockStyle.analog => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 22,
            height: 22,
            child: CustomPaint(
              painter: _AnalogClockPainter(now: now, color: scheme.onSurface),
            ),
          ),
          const SizedBox(width: 6),
          Text(formatted, style: baseText),
        ],
      ),
    };
  }
}

class _AnalogClockPainter extends CustomPainter {
  const _AnalogClockPainter({required this.now, required this.color});

  final DateTime now;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 1;
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    final minAngle = (now.minute / 60) * 2 * math.pi - math.pi / 2;
    final hourAngle =
        (((now.hour % 12) + now.minute / 60) / 12) * 2 * math.pi - math.pi / 2;
    final hand = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    canvas.drawLine(
      center,
      center + Offset(math.cos(hourAngle), math.sin(hourAngle)) * (r * 0.52),
      hand,
    );
    canvas.drawLine(
      center,
      center + Offset(math.cos(minAngle), math.sin(minAngle)) * (r * 0.78),
      hand..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_AnalogClockPainter old) =>
      old.now.minute != now.minute ||
      old.now.hour != now.hour ||
      old.color != color;
}

class _QsHeaderImage extends StatelessWidget {
  const _QsHeaderImage({
    required this.enabled,
    required this.path,
    required this.height,
    required this.shadow,
    required this.panel,
    required this.brightnessMirror,
  });

  final bool enabled;
  final String path;
  final double height;
  final double shadow;
  final Animation<double> panel;
  final Animation<double> brightnessMirror;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: enabled ? height : 0,
      child: !enabled
          ? const SizedBox.shrink()
          : RepaintBoundary(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: Listenable.merge(<Listenable>[
                    panel,
                    brightnessMirror,
                  ]),
                  builder: (context, _) {
                    final opacity =
                        (panel.value.clamp(0.0, 1.0) *
                                (1 - brightnessMirror.value.clamp(0.0, 1.0)))
                            .clamp(0.0, 1.0);
                    if (opacity <= 0.001) return const SizedBox.shrink();
                    // Modulate alpha directly on the Image instead of wrapping in
                    // Opacity/ShaderMask saveLayers, which disturb BackdropGroup.
                    return Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        Image.file(
                          File(path),
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          color: Color.fromRGBO(255, 255, 255, opacity),
                          colorBlendMode: BlendMode.modulate,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                        if (shadow > 0.001)
                          ColoredBox(
                            color: Color.fromRGBO(
                              0,
                              0,
                              0,
                              (shadow * opacity).clamp(0.0, 0.85),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
    );
  }
}

/// NightDisplayTile's and UiModeNightTile's second line: when the schedule
/// turns it next.
String? _scheduleLabel(
  DaySchedule schedule,
  bool on,
  AppLocalizations l10n,
  bool use24h,
) {
  String clock(int minutes) =>
      DateFormat(use24h ? 'HH:mm' : 'h:mm a')
          .format(DateTime(2000, 1, 1, 0, minutes));
  return switch (schedule.mode) {
    DayScheduleMode.none => null,
    DayScheduleMode.custom =>
      on
          ? l10n.quickSettingsUntil(clock(schedule.end))
          : l10n.quickSettingsOnAt(clock(schedule.start)),
    DayScheduleMode.sun || DayScheduleMode.sunset || DayScheduleMode.sunrise =>
      on ? l10n.quickSettingsUntilSunrise : l10n.quickSettingsOnAtSunset,
  };
}

/// Quick settings' sliders, as the owner set them up.
class QsSliders extends ConsumerWidget {
  const QsSliders({super.key, required this.onDraggingChanged});

  final ValueChanged<bool> onDraggingChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(
      shellSettingsProvider.select((s) => s.quickSettings.sliderMode),
    );
    return switch (mode) {
      QsSliderMode.brightnessOnly => QsBrightness(
        onDraggingChanged: onDraggingChanged,
      ),
      QsSliderMode.volumeOnly => const QsVolume(),
      QsSliderMode.sideBySide => Row(
        children: [
          Expanded(
            child: QsBrightness(
              onDraggingChanged: onDraggingChanged,
              alone: true,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: QsVolume(alone: true)),
        ],
      ),
      QsSliderMode.volumeBelow => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          QsBrightness(onDraggingChanged: onDraggingChanged),
          const SizedBox(height: 8),
          const QsVolume(),
        ],
      ),
    };
  }
}

/// A slider in other hands than a finger's: its place now, and what to tell
/// it. [end] follows every [begin].
typedef QsSlide = ({
  double value,
  VoidCallback begin,
  ValueChanged<double> change,
  ValueChanged<double> end,
});

/// The brightness of the screen [context] is on; null without one.
QsSlide? qsBrightnessSlide(BuildContext context, WidgetRef ref) {
  final output = ref
      .read(sceneDisplayLayoutProvider(ShellPart.of(context)))
      ?.mainOutput;
  if (output == null) return null;
  final controller = ref.read(displayBrightnessProvider.notifier);
  final adaptive = ref.read(adaptiveBrightnessProvider.notifier);
  final maxLevel = ref.read(adaptiveBrightnessProvider).maxLevel;
  double level(double value) =>
      AdaptiveBrightnessCurve.sliderToLevel(value, maxLevel: maxLevel);
  return (
    value: AdaptiveBrightnessCurve.levelToSlider(
      ref.read(displayBrightnessProvider).levels[output.monitorId] ?? 0.72,
      maxLevel: maxLevel,
    ),
    begin: () => adaptive.setDragging(true),
    change: (value) => controller.setLevel(output, level(value)),
    end: (value) {
      controller.commitLevel(output, level(value));
      adaptive
        ..userSet(level(value))
        ..setDragging(false);
    },
  );
}

QsSlide qsVolumeSlide(WidgetRef ref) {
  final audio = ref.read(quickSettingsProvider.notifier);
  return (
    value: ref.read(quickSettingsProvider).volume.clamp(0.0, 1.0),
    begin: audio.beginVolumeInteraction,
    change: audio.setDashboardVolume,
    end: audio.commitDashboardVolume,
  );
}

/// What the button beside the volume does.
void nextRingerMode(WidgetRef ref) => ref
    .read(shellSettingsProvider.notifier)
    .setRingerMode(switch (ref.read(shellSettingsProvider).sound.ringerMode) {
      PhoneRingerMode.normal => PhoneRingerMode.vibrate,
      PhoneRingerMode.vibrate => PhoneRingerMode.silent,
      PhoneRingerMode.silent => PhoneRingerMode.normal,
    });

class QsBrightness extends ConsumerWidget {
  const QsBrightness({
    super.key,
    this.onDraggingChanged,
    this.alone = false,
    this.dense = false,
  });

  final ValueChanged<bool>? onDraggingChanged;

  /// Without the button for adaptive brightness.
  final bool alone;

  /// The game menu's slimmer one.
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final output = ref.watch(
      sceneDisplayLayoutProvider(ShellPart.of(context))
          .select((layout) => layout?.mainOutput),
    );
    final brightness = ref.watch(
      displayBrightnessProvider.select(
        (state) => state.levels[output?.monitorId] ?? 0.72,
      ),
    );
    final (shape, button) = ref.watch(
      shellSettingsProvider.select(
        (s) => (
          s.quickSettings.brightnessSliderShape,
          s.quickSettings.autoBrightnessButton,
        ),
      ),
    );
    final controller = ref.read(displayBrightnessProvider.notifier);
    final adaptive = ref.watch(adaptiveBrightnessProvider);
    final adaptiveController = ref.read(adaptiveBrightnessProvider.notifier);
    final maxLevel = adaptive.maxLevel;
    double level(double value) =>
        AdaptiveBrightnessCurve.sliderToLevel(value, maxLevel: maxLevel);
    final slider = PixelBrightnessSlider(
      value: AdaptiveBrightnessCurve.levelToSlider(
        brightness,
        maxLevel: maxLevel,
      ),
      shape: shape,
      dense: dense,
      onDraggingChanged: (dragging) {
        adaptiveController.setDragging(dragging);
        onDraggingChanged?.call(dragging);
      },
      onChanged: (value) {
        if (output != null) controller.setLevel(output, level(value));
      },
      onChangeEnd: (value) {
        if (output != null) controller.commitLevel(output, level(value));
        adaptiveController.userSet(level(value));
      },
    );
    if (alone || !adaptive.available || !button) return slider;
    return Row(
      children: [
        Expanded(child: slider),
        const SizedBox(width: 10),
        _AutoBrightnessButton(
          on: adaptive.enabled,
          onTap: adaptiveController.toggle,
          dense: dense,
        ),
      ],
    );
  }
}

class QsVolume extends ConsumerWidget {
  const QsVolume({super.key, this.alone = false, this.dense = false});

  /// Without the button for the ringer.
  final bool alone;
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final volume = ref.watch(
      quickSettingsProvider.select((s) => s.volume.clamp(0.0, 1.0)),
    );
    final (shape, button, ringer) = ref.watch(
      shellSettingsProvider.select(
        (s) => (
          s.quickSettings.brightnessSliderShape,
          s.quickSettings.showRingerMode,
          s.sound.ringerMode,
        ),
      ),
    );
    final audio = ref.read(quickSettingsProvider.notifier);
    final slider = PixelBrightnessSlider(
      value: volume,
      shape: shape,
      dense: dense,
      iconOverride: volume <= 0.001
          ? Icons.volume_off_rounded
          : volume < 0.5
          ? Icons.volume_down_rounded
          : Icons.volume_up_rounded,
      semanticLabel: 'Volume',
      onDraggingChanged: (dragging) {
        if (dragging) audio.beginVolumeInteraction();
      },
      onChanged: audio.setDashboardVolume,
      onChangeEnd: audio.commitDashboardVolume,
    );
    if (alone || !button) return slider;
    return Row(
      children: [
        Expanded(child: slider),
        const SizedBox(width: 10),
        _RingerModeButton(
          dense: dense,
          mode: ringer,
          onTap: () => nextRingerMode(ref),
        ),
      ],
    );
  }
}

class _RingerModeButton extends StatelessWidget {
  const _RingerModeButton({
    required this.mode,
    required this.onTap,
    required this.dense,
  });

  final PhoneRingerMode mode;
  final VoidCallback onTap;
  final bool dense;

  double get _size => dense ? 36 : 52;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final active = mode != PhoneRingerMode.silent;
    final icon = switch (mode) {
      PhoneRingerMode.normal => Icons.notifications_active_rounded,
      PhoneRingerMode.vibrate => Icons.vibration_rounded,
      PhoneRingerMode.silent => Icons.notifications_off_rounded,
    };
    return Semantics(
      button: true,
      label: 'Ringer mode',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptic.switchToggle.play();
          onTap();
        },
        child: AnimatedContainer(
          duration: androidDuration(250),
          curve: AndroidInterpolators.standard,
          width: _size,
          height: _size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? scheme.primary : scheme.surfaceEffect1,
            borderRadius: BorderRadius.circular(
              active && !dense ? 12 : _size / 2,
            ),
          ),
          child: Icon(
            icon,
            size: dense ? 20 : 24,
            color: active ? scheme.onPrimary : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// BrightnessSlider's drawAutoBrightnessButton: a thumb-tall button, a
/// circle in surfaceEffect1 with "M" while off, a 12 dp rounded square in
/// primary with "A" while on.
class _AutoBrightnessButton extends StatelessWidget {
  const _AutoBrightnessButton({
    required this.on,
    required this.onTap,
    required this.dense,
  });

  final bool on;
  final VoidCallback onTap;
  final bool dense;

  double get _size => dense ? 36 : 52;
  double get _icon => dense ? 20 : 24;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final duration = androidDuration(250);
    return Semantics(
      button: true,
      toggled: on,
      label: context.l10n.quickSettingsAdaptiveBrightness,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptic.switchToggle.play();
          onTap();
        },
        child: AnimatedContainer(
          duration: duration,
          curve: AndroidInterpolators.standard,
          width: _size,
          height: _size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? scheme.primary : scheme.surfaceEffect1,
            borderRadius: BorderRadius.circular(on && !dense ? 12 : _size / 2),
          ),
          child: SvgPicture.string(
            on ? QsTileIcons.brightnessAuto : QsTileIcons.brightnessManual,
            width: _icon,
            height: _icon,
            colorFilter: ColorFilter.mode(
              on ? scheme.onPrimary : scheme.onSurface,
              BlendMode.srcIn,
            ),
          ),
        ),
      ),
    );
  }
}

class _Notifications extends ConsumerWidget {
  const _Notifications({
    required this.progress,
    required this.closed,
    required this.active,
    required this.expansion,
    required this.scroll,
  });

  final Animation<double> progress;
  final bool closed;
  final bool active;
  final ShadeExpansion expansion;
  final ShadeListScroll scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final empty = ref.watch(
      desktopNotificationsProvider.select((state) => state.history.isEmpty),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // ShadeStackLayout: the list's place below the screen's top.
        final top = constraints.maxHeight - constraints.minHeight;
        if (empty) {
          expansion.contentBottom =
              (top + _EmptyNotifications.height) *
              PixelShadeViewport.scaleOf(context);
        }
        return SizedBox(
          height: constraints.maxHeight,
          child: empty
              ? Padding(
                  padding: EdgeInsets.only(top: top),
                  child: const _EmptyNotifications(),
                )
              : MobileNotificationHistory(
                  progress: progress,
                  closed: closed,
                  active: active,
                  expansion: expansion,
                  topPadding: top,
                  scroll: scroll,
                ),
        );
      },
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications();

  /// Android's empty shade view and the footer under it, for the pull.
  static const double height = 180;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return IgnorePointer(
      child: Align(
        alignment: const Alignment(0, -0.6),
        child: Text(
          context.l10n.notificationsNone,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// EvolutionX's footer data usage (BuildNumber with qs_show_data_usage):
/// bodySmall in onSurface, clipped at the page dots. A long press opens the
/// mobile network settings (Android: data usage).
class _DataUsageLine extends ConsumerWidget {
  const _DataUsageLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(dataUsageProvider);
    final bytes = usage.bytes;
    if (!usage.show || bytes == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final network = dataUsageNetworkLabel(
      usage,
      wifiDefault: l10n.commonWifi,
      dataDefault: l10n.quickSettingsDataDefault,
    );
    final amount = formatDataSize(bytes);
    final text = usage.weekly
        ? l10n.quickSettingsDataUsedThisWeek(amount, network)
        : l10n.quickSettingsDataUsedToday(amount, network);
    final scheme = phoneSchemeOf(context);
    return HoldDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () {
        Haptic.heavyClick.play();
        ref
            .read(unlockThenProvider.notifier)
            .run(() => openPhoneSettingsFromShade(ref, 'mobile'));
      },
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 12,
            height: 16 / 12,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

/// AOSP's EditModeButton: an icon button (40 dp, the pencil, 24 dp).
class _EditButton extends StatelessWidget {
  const _EditButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Semantics(
      button: true,
      label: context.l10n.qsEditTiles,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(Icons.edit_rounded, size: 24, color: scheme.onSurface),
        ),
      ),
    );
  }
}

/// The Wi-Fi tile's subtitle.
String wifiStatusLabel(NetworkConnectivityState state, AppLocalizations l10n) {
  final snapshot = state.snapshot;
  if (state.initializing) {
    return l10n.wifiLoadingService;
  }
  if (!snapshot.serviceAvailable) {
    return l10n.wifiServiceUnavailableShort;
  }
  if (!snapshot.wifiDeviceAvailable) {
    return l10n.wifiNoAdapter;
  }
  if (!snapshot.wirelessHardwareEnabled) {
    return l10n.wifiHardwareDisabled;
  }
  if (!snapshot.wirelessEnabled) {
    return l10n.commonOff;
  }
  final connected = snapshot.connectedNetwork?.ssid;
  return switch (snapshot.status) {
    NetworkConnectivityStatus.connecting => l10n.commonConnecting,
    NetworkConnectivityStatus.online => connected ?? l10n.commonOnline,
    NetworkConnectivityStatus.captivePortal =>
      connected == null
          ? l10n.wifiSignInRequired
          : l10n.wifiNamedStatus(connected, l10n.wifiSignInRequired),
    NetworkConnectivityStatus.limited =>
      connected == null
          ? l10n.wifiLimitedConnection
          : l10n.wifiNamedStatus(connected, l10n.commonLimited),
    NetworkConnectivityStatus.local =>
      connected == null
          ? l10n.wifiLocalConnection
          : l10n.wifiNamedStatus(connected, l10n.wifiLocalOnly),
    NetworkConnectivityStatus.disconnected => l10n.commonNotConnected,
    NetworkConnectivityStatus.disabled => l10n.commonOff,
    NetworkConnectivityStatus.unavailable => l10n.commonUnavailable,
  };
}

/// The saved VPNs, for the VPN tile's availability; read again when a VPN
/// starts or stops.
final _vpnProfilesProvider = FutureProvider.autoDispose<List<VpnProfile>>((
  ref,
) {
  ref.watch(
    networkConnectivityProvider.select(
      (state) => (state.snapshot.vpnActive, state.snapshot.serviceAvailable),
    ),
  );
  return ref.read(networkConnectivityProvider.notifier).vpnProfiles();
});

/// Clips to the box grown by [insets].
class _InflatedClip extends CustomClipper<Rect> {
  const _InflatedClip(this.insets);

  final EdgeInsets insets;

  @override
  Rect getClip(Size size) => insets.inflateRect(Offset.zero & size);

  @override
  bool shouldReclip(_InflatedClip oldClipper) => oldClipper.insets != insets;
}
