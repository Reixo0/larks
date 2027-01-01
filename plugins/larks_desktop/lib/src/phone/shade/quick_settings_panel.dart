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

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../core/android_text_scaler.dart';
import '../../core/motion/android_motion.dart' show AndroidInterpolators;
import '../../core/state/adaptive_brightness.dart';
import '../../core/state/adaptive_brightness_curve.dart';
import '../../core/state/data_usage.dart';
import '../../core/state/flashlight.dart';
import '../state/unlock_then.dart';
import '../../core/state/quick_settings.dart';
import 'shade_back.dart';

import 'package:larks_flutter_sdk/rendering.dart'
    show WindowBackdropCache, WindowBackdropSlice;
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../theme/phone_scheme.dart';
import '../../core/session/power_session_surface.dart';

import 'package:larks_flutter_sdk/effects.dart';

import 'quick_settings_dialogs.dart';
import 'quick_settings_editor.dart';
import 'privacy_chip.dart';
import 'quick_settings_tiles.dart';
import 'qs_tile_icons.dart';
import 'qs_tile_catalog.dart';
import 'qs_tile_layout.dart';

import 'mobile_notification_history.dart';
import 'shade_backdrop_scene.dart';
import 'shade_card_blur.dart';
import 'pixel_media_card.dart';
import 'shade_dismiss_gesture.dart';
import 'shade_expansion.dart';
import 'shade_launch.dart' show openPhoneSettingsFromShade;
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
    this.scale,
    required this.child,
  });

  /// The dp-to-pixel scale, for a part of the screen whose own short side
  /// says nothing about it.
  final double? scale;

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
        final scale = this.scale ?? scaleFor(viewport, width: width);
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
    with SingleTickerProviderStateMixin, QsTileCatalog<_PixelShade> {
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

  /// The placed tiles, in the saved order.
  List<Widget> _tiles(List<QsTileSpec> catalog, {required bool hideLabel}) {
    final byId = <String, QsTileSpec>{
      for (final spec in catalog) spec.id: spec,
    };
    return <Widget>[
      // Beside a monitor the way back to the touchpad is there, placed or not.
      for (final slot in [
        if (!ref.watch(qsTileLayoutProvider).any((s) => s.id == 'touchpad'))
          const QsTileSlot('touchpad', wide: true),
        ...ref.watch(qsTileLayoutProvider),
      ])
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
  void _openSettings() => unlocked(() => openPhoneSettingsFromShade(ref));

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
    final catalog = qsCatalog(context);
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
                                                  onTap: () => unlocked(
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
                                    onTap: () => unlocked(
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
                            onActiveApps: (origin) => askUnlock()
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
    this.desk = false,
  });

  final ValueChanged<bool>? onDraggingChanged;

  /// Without the button for adaptive brightness.
  final bool alone;

  /// The game menu's slimmer one.
  final bool dense;

  /// The desktop panel's.
  final bool desk;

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
      desk: desk,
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
        SizedBox(width: desk ? 12 : 10),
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
  const QsVolume({
    super.key,
    this.alone = false,
    this.dense = false,
    this.desk = false,
    this.icon,
  });

  /// Without the button for the ringer.
  final bool alone;
  final bool dense;
  final bool desk;

  /// Instead of the speaker, unless it is silent.
  final IconData? icon;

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
      desk: desk,
      iconOverride: volume <= 0.001
          ? Icons.volume_off_rounded
          : icon != null
          ? icon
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

/// Clips to the box grown by [insets].
class _InflatedClip extends CustomClipper<Rect> {
  const _InflatedClip(this.insets);

  final EdgeInsets insets;

  @override
  Rect getClip(Size size) => insets.inflateRect(Offset.zero & size);

  @override
  bool shouldReclip(_InflatedClip oldClipper) => oldClipper.insets != insets;
}
