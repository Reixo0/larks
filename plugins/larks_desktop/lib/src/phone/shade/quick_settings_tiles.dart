import 'dart:async';

import 'avd_icon.dart';
import 'slider_haptics.dart';

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/physics.dart' show SpringSimulation;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/android_motion.dart' show AndroidInterpolators;
import '../theme/phone_scheme.dart';
import 'qs_tile_bounce.dart';
import 'shade_expansion_motion.dart' show androidAnimatorScale, androidDuration;
import 'shade_launch.dart' show LaunchSource;

/// Android 17 quick-settings geometry, in dp (the shade lays itself out in
/// Android's units; see `PixelShadeViewport`).
abstract final class PixelQs {
  // AOSP: qs_horizontal_margin, qs_tile_margin_horizontal/vertical,
  // common_tile_default_tile_height and _toggle_target_size.
  static const double margin = 16;
  static const double gap = 8;
  static const double tileHeight = 72;
  static const int columns = 4;

  /// A wide tile's icon well.
  static const double well = 56;
}

/// The size of the tiles below it: the shade's, or the desktop's smaller ones.
class QsTileMetrics extends InheritedWidget {
  const QsTileMetrics({
    super.key,
    this.height = PixelQs.tileHeight,
    this.well = PixelQs.well,
    this.wideIcon = 28,
    this.smallIcon = 32,
    this.inset = 8,
    this.labelSize = 14,
    required super.child,
  });

  const QsTileMetrics.desktop({super.key, required super.child})
    : height = 56,
      well = 44,
      wideIcon = 20,
      smallIcon = 24,
      inset = 6,
      labelSize = 13;

  static const _shade = QsTileMetrics(child: SizedBox.shrink());

  final double height;
  final double well;
  final double wideIcon;
  final double smallIcon;
  final double inset;
  final double labelSize;

  static QsTileMetrics of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QsTileMetrics>() ?? _shade;

  @override
  bool updateShouldNotify(QsTileMetrics oldWidget) =>
      oldWidget.height != height || oldWidget.well != well;
}

/// A placed tile with its size from the saved layout, for the grid.
class QsTileSize extends StatelessWidget {
  const QsTileSize({required this.wide, required this.child, super.key});

  final bool wide;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// One quick-settings tile: a pill with an icon, or with [wide] a two-column
/// tile with icon, title and state. An active tile fills with the accent and
/// squares its corners, as Android's do.
class QuickTile extends StatefulWidget {
  const QuickTile({
    super.key,
    required this.icon,
    required this.title,
    required this.active,
    required this.onTap,
    this.onTapWithOrigin,
    this.subtitle,
    this.wide = false,
    this.enabled = true,
    this.busy = false,
    this.onDetails,
    this.onSettings,
    this.onLongDetails,
    this.iconSvg,
    this.avd,
    this.iconTurns = 0,
  });

  final IconData icon;

  /// A vector icon (white on clear, tinted like [icon]) drawn instead of
  /// [icon], for tiles whose AOSP icon has no font glyph.
  final String? iconSvg;

  /// Android's animated icon for the tile's state (a key of qsTileAvds),
  /// drawn instead of [iconSvg]: a change of state plays the new one.
  final String? avd;

  /// The icon's rotation in turns (the compass needle).
  final double iconTurns;
  final String title;
  final String? subtitle;
  final bool active;
  final VoidCallback onTap;

  /// When set, tapping the tile passes its screen rectangle (e.g. Screen
  /// record opening its dialog from the tile).
  final ValueChanged<Rect>? onTapWithOrigin;
  final bool wide;
  final bool enabled;
  final bool busy;

  /// Opens the tile's details from the tile's rectangle on screen: a tap on
  /// a wide tile's text (a long press when the tile has no [onSettings]).
  final ValueChanged<Rect>? onDetails;

  /// Opens the tile's page in Settings: a long press.
  final VoidCallback? onSettings;

  /// A dialog from the tile's rectangle on a long press, while a tap still
  /// toggles (the flashlight's strength dialog); before [onSettings].
  final ValueChanged<Rect>? onLongDetails;

  @override
  State<QuickTile> createState() => _QuickTileState();
}

class _QuickTileState extends State<QuickTile> with TickerProviderStateMixin {
  QsTileMetrics get _metrics => QsTileMetrics.of(context);

  static const double _scale2 = androidAnimatorScale * androidAnimatorScale;

  /// Compose default spring (animateDpAsState / animateColorAsState:
  /// stiffness 1500, dampingRatio 1.0), scaled by the animator scale.
  static final SpringDescription _morphSpring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 1500 / _scale2);
  static const Tolerance _morphTolerance = Tolerance(
    distance: 0.001,
    velocity: 0.01,
  );

  bool _pressed = false;
  late final AnimationController _activeAnim = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
    value: widget.active ? 1.0 : 0.0,
  );
  late final AnimationController _tapAnim = AnimationController(
    vsync: this,
    duration: androidDuration(360),
  );

  @override
  void didUpdateWidget(QuickTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      final target = widget.active ? 1.0 : 0.0;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (reduceMotion) {
        _activeAnim.value = target;
      } else {
        _activeAnim.play(
          SpringSimulation(
            _morphSpring,
            _activeAnim.value,
            target,
            _activeAnim.velocity,
            tolerance: _morphTolerance,
            snapToEnd: true,
          ),
        );
        final anim = _quickSettingsOf(context).tileAnimation;
        if (anim != QsTileAnimation.standard) {
          _tapAnim.duration = androidDuration(_tapAnimationDurationMs(anim));
          _tapAnim.forward(from: 0);
        }
      }
    }
  }

  @override
  void dispose() {
    _activeAnim.dispose();
    _tapAnim.dispose();
    super.dispose();
  }

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  void _toggle() {
    if (!widget.enabled) return;
    final qs = _quickSettingsOf(context);
    // TileHapticsViewModel: SWITCH_ON / SWITCH_OFF; EvolutionX's
    // qs_tile_haptic turns it off.
    if (qs.tileHaptic) Haptic.switchToggle.play();
    final withOrigin = widget.onTapWithOrigin;
    if (withOrigin != null) {
      withOrigin(_onScreen());
    } else {
      widget.onTap();
    }
  }

  /// The tile on screen, for a dialog that grows out of it.
  Rect _onScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return Rect.zero;
    return Rect.fromPoints(
      box.localToGlobal(Offset.zero),
      box.localToGlobal(box.size.bottomRight(Offset.zero)),
    );
  }

  Color _pressedOver(Color color, ColorScheme scheme) => _pressed
      ? Color.alphaBlend(scheme.onSurface.withValues(alpha: 0.10), color)
      : color;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final dim = widget.enabled ? 1.0 : 0.38;
    final bounce = QsBounceScope.maybeOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final bounceContainer =
        widget.enabled && (!widget.wide || widget.onDetails == null);
    final onDetails = widget.onDetails;
    final qs = _quickSettingsOf(context);
    final VoidCallback? details = onDetails == null
        ? null
        : () => onDetails(_onScreen());
    final rawTile = widget.wide && !qs.hideLabel
        ? _wide(scheme, dim, details, bounce, qs)
        : _small(scheme, dim, bounce, qs);
    final tile = qs.tileAnimation == QsTileAnimation.standard
        ? rawTile
        : AnimatedBuilder(
            animation: _tapAnim,
            builder: (context, child) => _applyTapAnimation(
              qs.tileAnimation,
              _tapAnim.value,
              child!,
              accent: scheme.primary,
              tileRadius: _tileRadius(qs.tileShape, widget.active),
            ),
            child: rawTile,
          );
    return Semantics(
      button: true,
      enabled: widget.enabled,
      toggled: widget.active,
      label: widget.title,
      value: widget.subtitle,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
        },
        child: HoldDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) {
            _press(true);
            if (bounceContainer) {
              bounce?.onPressDown(reduceMotion: reduceMotion);
            }
          },
          onTapUp: (_) {
            _press(false);
            if (bounceContainer) bounce?.onPressUp();
          },
          onTapCancel: () {
            _press(false);
            if (bounceContainer) bounce?.onPressUp();
          },
          onTap: widget.wide && details != null
              ? () {
                  bounce?.animateContentBounce(reduceMotion: reduceMotion);
                  details();
                }
              : _toggle,
          onLongPress:
              widget.onLongDetails == null &&
                  widget.onSettings == null &&
                  details == null
              ? null
              : () {
                  // TileHapticsViewModel: the LONG_PRESS token.
                  if (_quickSettingsOf(context).tileHaptic) {
                    Haptic.click.play();
                  }
                  final longDetails = widget.onLongDetails;
                  if (longDetails != null) {
                    longDetails(_onScreen());
                    return;
                  }
                  (widget.onSettings ?? details)!();
                },
          child: LaunchSource(
            color: _pressedOver(
              widget.active && !widget.wide
                  ? scheme.primary
                  : scheme.surfaceEffect1,
              scheme,
            ),
            radius: BorderRadius.circular(
              widget.active ? _metrics.height / 3 : _metrics.height / 2,
            ),
            child: tile,
          ),
        ),
      ),
    );
  }

  double _tileRadius(QsTileShape shape, bool active) => switch (shape) {
    QsTileShape.dynamicShape =>
      active ? _metrics.height / 3 : _metrics.height / 2,
    QsTileShape.smoothRoundedSquare => 22,
    QsTileShape.roundedSquare => 16,
    QsTileShape.square => 6,
    QsTileShape.circle => _metrics.height / 2,
  };

  double _wellRadius(QsTileIconShape shape, bool active) => switch (shape) {
    QsTileIconShape.standard =>
      active ? _metrics.well * 2 / 7 : _metrics.well / 2,
    QsTileIconShape.circle => _metrics.well / 2,
    QsTileIconShape.roundedSquare => 14,
    QsTileIconShape.square => 6,
    QsTileIconShape.squircle => 20,
  };

  /// Android `TileToggleAnimationKt` base duration (ms, scaled by
  /// `androidDuration`).
  static int _tapAnimationDurationMs(QsTileAnimation anim) => switch (anim) {
    QsTileAnimation.standard => 0,
    QsTileAnimation.bounce => 500,
    QsTileAnimation.ripple => 500,
    QsTileAnimation.flip => 550,
    QsTileAnimation.fade => 400,
    QsTileAnimation.pulse => 500,
    QsTileAnimation.shake => 450,
    QsTileAnimation.wobble => 450,
    QsTileAnimation.spin => 600,
    QsTileAnimation.squish => 500,
    QsTileAnimation.tilt => 500,
    QsTileAnimation.heartbeat => 600,
    QsTileAnimation.swing => 600,
  };

  /// Piecewise keyframe evaluation with [AndroidInterpolators.fastOutSlowIn]
  /// on each segment, matching Compose `keyframes { ... }`.
  static double _keyframes(double t, List<(double, double)> stops) {
    if (t <= stops.first.$1) return stops.first.$2;
    for (var i = 0; i < stops.length - 1; i++) {
      final (t0, v0) = stops[i];
      final (t1, v1) = stops[i + 1];
      if (t <= t1) {
        final span = t1 - t0;
        if (span <= 0) return v1;
        final seg = AndroidInterpolators.fastOutSlowIn.transform(
          ((t - t0) / span).clamp(0.0, 1.0),
        );
        return lerpDouble(v0, v1, seg)!;
      }
    }
    return stops.last.$2;
  }

  static Widget _applyTapAnimation(
    QsTileAnimation anim,
    double t,
    Widget child, {
    required Color accent,
    required double tileRadius,
  }) {
    // Keep the wrapper widget type constant across t == 0, 0 < t < 1, and
    // t == 1 so `child` (including `AvdIcon` state) is never unmounted and
    // remounted when the tap animation starts or ends.
    final active = t > 0 && t < 1;
    const deg = math.pi / 180.0;
    const perspective = 0.0008; // ~12 * density cameraDistance
    return switch (anim) {
      QsTileAnimation.standard => child,
      QsTileAnimation.bounce => Transform.scale(
        scale: active
            ? _keyframes(t, const [
                (0.0, 1.0),
                (160 / 500, 1.18),
                (320 / 500, 0.92),
                (1.0, 1.0),
              ])
            : 1.0,
        child: child,
      ),
      QsTileAnimation.ripple => _TileCircleOverlay(
        radius: tileRadius,
        color: accent,
        progress: active ? AndroidInterpolators.fastOutSlowIn.transform(t) : 0,
        isRipple: true,
        child: child,
      ),
      QsTileAnimation.flip => () {
        final angleDeg = active
            ? AndroidInterpolators.fastOutSlowIn.transform(t) * 360
            : 0.0;
        final hidden = active && angleDeg > 80 && angleDeg < 280;
        return Opacity(
          opacity: hidden ? 0.0 : 1.0,
          child: Transform(
            alignment: Alignment.center,
            transform: active
                ? (Matrix4.identity()
                    ..setEntry(3, 2, perspective)
                    ..rotateY(angleDeg * deg))
                : Matrix4.identity(),
            child: child,
          ),
        );
      }(),
      QsTileAnimation.fade => () {
        final alpha = !active
            ? 1.0
            : (t < 0.5
                  ? 1.0 - AndroidInterpolators.fastOutSlowIn.transform(t * 2)
                  : AndroidInterpolators.fastOutSlowIn.transform(
                      (t - 0.5) * 2,
                    ));
        final scale = !active
            ? 1.0
            : SpringSimulation(
                _morphSpring,
                0.93,
                1.0,
                0,
              ).x(t * 0.4 * androidAnimatorScale).clamp(0.9, 1.05);
        return Opacity(
          opacity: alpha.clamp(0.0, 1.0),
          child: Transform.scale(scale: scale, child: child),
        );
      }(),
      QsTileAnimation.pulse => _TileCircleOverlay(
        radius: tileRadius,
        color: accent,
        progress: active ? AndroidInterpolators.fastOutSlowIn.transform(t) : 0,
        isRipple: false,
        child: child,
      ),
      QsTileAnimation.shake => Transform.translate(
        offset: active
            ? Offset(
                _keyframes(t, const [
                  (0.0, 0.0),
                  (75 / 450, 4.0),
                  (150 / 450, -4.0),
                  (225 / 450, 4.0),
                  (300 / 450, -4.0),
                  (375 / 450, 2.0),
                  (1.0, 0.0),
                ]),
                0,
              )
            : Offset.zero,
        child: child,
      ),
      QsTileAnimation.wobble => Transform.rotate(
        angle: active
            ? _keyframes(t, const [
                    (0.0, 0.0),
                    (75 / 450, 8.0),
                    (150 / 450, -8.0),
                    (225 / 450, 6.0),
                    (300 / 450, -6.0),
                    (375 / 450, 3.0),
                    (1.0, 0.0),
                  ]) *
                  deg
            : 0.0,
        child: child,
      ),
      QsTileAnimation.spin => Transform.rotate(
        angle: active
            ? AndroidInterpolators.fastOutSlowIn.transform(t) * 2 * math.pi
            : 0.0,
        child: child,
      ),
      QsTileAnimation.squish => Transform.scale(
        scaleX: active
            ? _keyframes(t, const [
                (0.0, 1.0),
                (150 / 500, 1.18),
                (300 / 500, 0.92),
                (1.0, 1.0),
              ])
            : 1.0,
        scaleY: active
            ? _keyframes(t, const [
                (0.0, 1.0),
                (150 / 500, 0.85),
                (300 / 500, 1.08),
                (1.0, 1.0),
              ])
            : 1.0,
        child: child,
      ),
      QsTileAnimation.tilt => Transform(
        alignment: Alignment.center,
        transform: active
            ? (Matrix4.identity()
                ..setEntry(3, 2, perspective)
                ..rotateX(
                  _keyframes(t, const [
                        (0.0, 0.0),
                        (150 / 500, 25.0),
                        (300 / 500, -10.0),
                        (1.0, 0.0),
                      ]) *
                      deg,
                ))
            : Matrix4.identity(),
        child: child,
      ),
      QsTileAnimation.heartbeat => Transform.scale(
        scale: active
            ? _keyframes(t, const [
                (0.0, 1.0),
                (100 / 600, 1.15),
                (200 / 600, 1.0),
                (320 / 600, 1.12),
                (450 / 600, 1.0),
                (1.0, 1.0),
              ])
            : 1.0,
        child: child,
      ),
      QsTileAnimation.swing => Transform.rotate(
        alignment: Alignment.topCenter,
        angle: active
            ? _keyframes(t, const [
                    (0.0, 0.0),
                    (120 / 600, 15.0),
                    (240 / 600, -12.0),
                    (360 / 600, 8.0),
                    (480 / 600, -5.0),
                    (1.0, 0.0),
                  ]) *
                  deg
            : 0.0,
        child: child,
      ),
    };
  }

  Widget _small(
    ColorScheme scheme,
    double dim,
    QsBounceableController? bounce,
    ShellQuickSettingsSettings qs,
  ) {
    final active = widget.active;
    final classic = qs.panelStyle == QsPanelStyle.classic;
    final icon = _icon(active ? scheme.onPrimary : scheme.onSurface);
    final inactiveColor = classic
        ? scheme.surfaceContainerHigh
        : scheme.surfaceEffect1;
    final activeColor = scheme.primary;
    final inactiveRadius = _tileRadius(qs.tileShape, false);
    final activeRadius = _tileRadius(qs.tileShape, true);
    final content = Opacity(
      opacity: widget.busy ? 0.6 : dim,
      child: bounce == null
          ? icon
          : ScaleTransition(scale: bounce.iconScale, child: icon),
    );
    return AnimatedBuilder(
      animation: _activeAnim,
      child: content,
      builder: (context, child) {
        final t = _activeAnim.value.clamp(0.0, 1.0);
        return Container(
          height: _metrics.height,
          decoration: BoxDecoration(
            // AOSP Tile.kt: active primary, inactive surfaceEffect1; corners
            // 24 dp active, round inactive (common_tile_default_*).
            color: _pressedOver(
              Color.lerp(inactiveColor, activeColor, t)!,
              scheme,
            ),
            borderRadius: BorderRadius.circular(
              lerpDouble(inactiveRadius, activeRadius, t)!,
            ),
          ),
          alignment: Alignment.center,
          child: child,
        );
      },
    );
  }

  /// AOSP common_tile_default_large_tile_icon_size (wide tiles) and
  /// common_tile_default_icon_size (icon-only tiles), as on EvolutionX.
  Widget _icon(Color color) {
    final svg = widget.iconSvg;
    final size = widget.wide ? _metrics.wideIcon : _metrics.smallIcon;
    final avd = widget.avd;
    final Widget icon = avd != null
        ? AvdIcon(name: avd, size: size, color: color)
        : svg == null
        ? Icon(widget.icon, size: size, color: color)
        : SvgPicture.string(
            svg,
            width: size,
            height: size,
            colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          );
    return widget.iconTurns == 0
        ? icon
        : Transform.rotate(angle: widget.iconTurns * 2 * math.pi, child: icon);
  }

  Widget _wide(
    ColorScheme scheme,
    double dim,
    VoidCallback? details,
    QsBounceableController? bounce,
    ShellQuickSettingsSettings qs,
  ) {
    final active = widget.active;
    final classic = qs.panelStyle == QsPanelStyle.classic;
    final subtitle = widget.subtitle;
    final wellRadius = _wellRadius(qs.tileIconShape, active);
    final inactiveWellRadius = _wellRadius(qs.tileIconShape, false);
    final activeWellRadius = _wellRadius(qs.tileIconShape, true);
    final inactiveWellColor = details != null
        ? scheme.surfaceEffect2
        : const Color(0x00000000);
    final activeWellColor = classic ? const Color(0x00000000) : scheme.primary;
    final labelColor = classic && active ? scheme.onPrimary : scheme.onSurface;
    // With details, the well toggles and the text opens them (Android's
    // Internet and Bluetooth tiles).
    final well = AnimatedBuilder(
      animation: _activeAnim,
      child: Opacity(
        opacity: widget.busy ? 0.6 : 1,
        child: _icon(active ? scheme.onPrimary : scheme.onSurface),
      ),
      builder: (context, child) {
        final t = _activeAnim.value.clamp(0.0, 1.0);
        return Container(
          width: _metrics.well,
          height: _metrics.well,
          decoration: BoxDecoration(
            // Dual-target tiles show surfaceEffect2 in an inactive well.
            color: Color.lerp(inactiveWellColor, activeWellColor, t)!,
            borderRadius: BorderRadius.circular(
              lerpDouble(inactiveWellRadius, activeWellRadius, t)!,
            ),
          ),
          alignment: Alignment.center,
          child: child,
        );
      },
    );
    // AOSP squishes the icon well alone (LargeTileContent's verticalSquish):
    // a shorter rounded shape, centred. The tile's own squish is inside its
    // fixed height and draws nothing different.
    final squish = QsTileSquish.of(context);
    final Widget squishedWell = squish == null
        ? well
        : _SquishedWell(radius: wellRadius, squish: squish, child: well);
    final labels = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          // titleSmallEmphasized and labelMedium, both onSurface
          // (AOSP CommonTile.kt).
          style: TextStyle(
            color: labelColor,
            fontSize: _metrics.labelSize,
            height: 1.43,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null && subtitle.isNotEmpty)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: labelColor.withValues(alpha: classic && active ? 0.85 : 1),
              fontSize: 12,
              height: 1.33,
              fontWeight: FontWeight.w400,
            ),
          ),
      ],
    );
    final inactiveTileColor = classic
        ? scheme.surfaceContainerHigh
        : scheme.surfaceEffect1;
    final activeTileColor = classic ? scheme.primary : scheme.surfaceEffect1;
    final inactiveTileRadius = _tileRadius(qs.tileShape, false);
    final activeTileRadius = _tileRadius(qs.tileShape, true);
    final rowContent = Opacity(
      opacity: dim,
      child: Row(
        children: <Widget>[
          if (details != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: squishedWell,
            )
          else
            squishedWell,
          // AOSP TileArrangementPadding.
          const SizedBox(width: 6),
          Expanded(
            child: bounce == null
                ? labels
                : ScaleTransition(
                    scale: bounce.textScale,
                    alignment: Directionality.of(context) == TextDirection.rtl
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: labels,
                  ),
          ),
        ],
      ),
    );
    return AnimatedBuilder(
      animation: _activeAnim,
      child: rowContent,
      builder: (context, child) {
        final t = _activeAnim.value.clamp(0.0, 1.0);
        return Container(
          height: _metrics.height,
          // AOSP largeTilePadding: start 8, end 12 (8 on dual-target tiles).
          padding: EdgeInsetsDirectional.fromSTEB(
            _metrics.inset,
            0,
            details != null ? 8 : 12,
            0,
          ),
          alignment: AlignmentDirectional.centerStart,
          decoration: BoxDecoration(
            color: _pressedOver(
              Color.lerp(inactiveTileColor, activeTileColor, t)!,
              scheme,
            ),
            borderRadius: BorderRadius.circular(
              lerpDouble(inactiveTileRadius, activeTileRadius, t)!,
            ),
          ),
          child: child,
        );
      },
    );
  }
}

/// Tiles in Android's four-column grid: a wide tile takes two columns, the
/// rest one, in order, row by row.
/// How the first page's tiles move between the quick tiles and the full
/// quick settings (AOSP Compose QS): the rows shared with the quick tiles
/// stay as they are, but for the wells of their wide tiles, which squish with
/// the shade's first pull ([squish], up to 1: `verticalSquish`); the other
/// rows fade with the quick settings' content ([contentAlpha]). Paint only:
/// neither lays the grid out again.
@immutable
class QsTileMotion {
  const QsTileMotion({
    required this.sharedRows,
    required this.squish,
    required this.contentAlpha,
    this.quickTilesAlpha = kAlwaysCompleteAnimation,
  });

  final int sharedRows;
  final Animation<double> squish;
  final Animation<double> contentAlpha;

  /// From another page the tiles can't morph (AOSP animateTilesExpansion is
  /// off): the quick tiles fade in by themselves over the first half
  /// (QqsTileMatcher, fractionRange(end = 0.5f)), above the fading page.
  final Animation<double> quickTilesAlpha;
}

class PixelTileGrid extends StatelessWidget {
  const PixelTileGrid({
    super.key,
    required this.tiles,
    this.columns = PixelQs.columns,
    this.motion,
  });

  final List<Widget> tiles;
  final int columns;
  final QsTileMotion? motion;

  static bool _wide(Widget tile) => switch (tile) {
    QsTileSize(:final wide) => wide,
    QuickTile(:final wide) => wide,
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    final motion = this.motion;
    final cols = columns.clamp(2, 6);
    final rows = <({List<({Widget child, int span})> tiles, int used})>[];
    var current = <({Widget child, int span})>[];
    var used = 0;
    for (final tile in tiles) {
      final span = _wide(tile) ? math.min(2, cols) : 1;
      if (used + span > cols) {
        rows.add((tiles: current, used: used));
        current = <({Widget child, int span})>[];
        used = 0;
      }
      current.add((child: tile, span: span));
      used += span;
    }
    if (current.isNotEmpty) {
      rows.add((tiles: current, used: used));
    }

    Widget buildRow(int index) {
      final row = rows[index];
      final bounced = QsBounceRow(
        tiles: row.tiles,
        bounceEnd: row.used < cols,
        columns: cols,
        gap: PixelQs.gap,
        tileHeight: QsTileMetrics.of(context).height,
      );
      if (motion != null && index < motion.sharedRows) {
        return QsTileSquish(squish: motion.squish, child: bounced);
      }
      return bounced;
    }

    final shared = <Widget>[];
    final rest = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      final rowWidget = buildRow(i);
      if (motion != null && i >= motion.sharedRows) {
        if (rest.isNotEmpty) rest.add(const SizedBox(height: PixelQs.gap));
        rest.add(rowWidget);
      } else {
        if (shared.isNotEmpty) shared.add(const SizedBox(height: PixelQs.gap));
        shared.add(rowWidget);
      }
    }

    final sharedColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: shared,
    );
    if (motion == null || rest.isEmpty) return sharedColumn;
    // The rows only the full quick settings show fade in as one layer.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        sharedColumn,
        const SizedBox(height: PixelQs.gap),
        FadeTransition(
          opacity: motion.contentAlpha,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: rest,
          ),
        ),
      ],
    );
  }
}

/// Android 17's brightness slider: a thick track split by a thin handle,
/// the filled part in the accent, with AOSP mirror container & icon fade.
class PixelBrightnessSlider extends StatefulWidget {
  const PixelBrightnessSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.onDraggingChanged,
    this.shape = QsBrightnessSliderShape.standard,
    this.iconOverride,
    this.semanticLabel,
    this.dense = false,
    this.desk = false,
  });

  /// The game menu's: a slim pill, whatever shape quick settings has.
  final bool dense;

  /// The desktop panel's, a little lower than the phone's.
  final bool desk;

  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final ValueChanged<bool>? onDraggingChanged;
  final QsBrightnessSliderShape shape;
  final IconData? iconOverride;
  final String? semanticLabel;

  @override
  State<PixelBrightnessSlider> createState() => _PixelBrightnessSliderState();
}

class _PixelBrightnessSliderState extends State<PixelBrightnessSlider>
    with TickerProviderStateMixin {
  /// BrightnessSlider: continuous, a drag texture and the ends.
  final SliderHaptics _haptics = SliderHaptics();

  // AOSP BrightnessSliderDimensions.Default: 40 dp track with 12 dp outer
  // and 2 dp inner corners, a 4×52 dp thumb 6 dp clear of the track.
  double get _height => widget.dense
      ? 36
      : widget.desk
      ? 40
      : 52;
  double get _track => widget.dense
      ? 24
      : widget.desk
      ? 32
      : 40;
  static const double _handle = 4;
  double get _handleGap => widget.dense ? 4 : 6;
  double get _iconSize => widget.dense ? 16 : 24;
  static const double _outer = 12;
  static const double _inner = 2;

  late final AnimationController _inactiveIcon = AnimationController(
    vsync: this,
    value: 1,
  );
  late final AnimationController _activeIcon = AnimationController(
    vsync: this,
    value: 0,
  );
  Timer? _appearDelay;
  double? _dragValue;
  bool _dragging = false;

  /// BrightnessSlider.kt draws animateFloatAsState(value): Compose's
  /// default spring (no bounce, StiffnessMedium) chases the finger, so the
  /// handle trails a drag and glides to a tap. The brightness itself is set
  /// from the finger at once.
  /// Like animateFloatAsState, a moved target keeps the spring's speed:
  /// one ticker runs while it settles and each frame steps the spring
  /// toward the latest target (restarting a simulation per touch event
  /// would hold the handle still until the finger stops).
  static const double _omega = 38.729833462; // sqrt(1500 / 1)
  late final Ticker _springTicker = createTicker(_stepSpring);
  late double _shownValue = widget.value.clamp(0.0, 1.0);
  double _shownVelocity = 0;
  double? _shownTarget;
  Duration _lastTick = Duration.zero;

  void _chase(double target, {required bool reduceMotion}) {
    if (_shownTarget == target) return;
    _shownTarget = target;
    if (reduceMotion) {
      _springTicker.stop();
      setState(() {
        _shownValue = target;
        _shownVelocity = 0;
      });
      return;
    }
    if (!_springTicker.isActive) {
      _lastTick = Duration.zero;
      _springTicker.start();
    }
  }

  void _stepSpring(Duration elapsed) {
    final target = _shownTarget;
    if (target == null) return;
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (dt <= 0) return;
    // Critically damped: x(t) = (x0 + (v0 + w x0) t) e^-wt.
    final x0 = _shownValue - target;
    final v0 = _shownVelocity;
    final c = v0 + _omega * x0;
    final decay = math.exp(-_omega * dt);
    final x = (x0 + c * dt) * decay;
    final v = (v0 - _omega * c * dt) * decay;
    setState(() {
      if (x.abs() < 1e-4 && v.abs() < 1e-3) {
        _shownValue = target;
        _shownVelocity = 0;
        _springTicker.stop();
      } else {
        _shownValue = target + x;
        _shownVelocity = v;
      }
    });
  }

  bool? _iconOnFill;
  bool _targetIconOnFill = false;
  bool _syncScheduled = false;

  @override
  void dispose() {
    _appearDelay?.cancel();
    if (_dragging) widget.onDraggingChanged?.call(false);
    _inactiveIcon.dispose();
    _activeIcon.dispose();
    _springTicker.dispose();
    super.dispose();
  }

  bool _isIconOnFill(double value, double width) {
    final handleX = _handle / 2 + value * (width - _handle);
    final filledEnd = math.max(0.0, handleX - _handle / 2 - _handleGap);
    final emptyStart = math.min(width, handleX + _handle / 2 + _handleGap);
    return width - emptyStart <= 40 && filledEnd > 40;
  }

  static IconData _brightnessIcon(double value) => value <= 0.20
      ? Icons.brightness_low_rounded
      : value >= 0.80
      ? Icons.brightness_high_rounded
      : Icons.brightness_medium_rounded;

  void _setDragging(bool value) {
    if (_dragging == value) return;
    setState(() => _dragging = value);
    widget.onDraggingChanged?.call(value);
  }

  void _applyIconSide(
    bool iconOnFill, {
    required bool reduceMotion,
    bool snap = false,
  }) {
    _targetIconOnFill = iconOnFill;
    if (_iconOnFill == iconOnFill && !snap) return;
    final first = _iconOnFill == null;
    _iconOnFill = iconOnFill;
    _appearDelay?.cancel();
    _appearDelay = null;
    if (snap || first || reduceMotion) {
      _inactiveIcon.value = iconOnFill ? 0.0 : 1.0;
      _activeIcon.value = iconOnFill ? 1.0 : 0.0;
      if (first && mounted) setState(() {});
      return;
    }
    final outgoing = iconOnFill ? _inactiveIcon : _activeIcon;
    final incoming = iconOnFill ? _activeIcon : _inactiveIcon;
    outgoing.animateTo(0, duration: androidDuration(50));
    _appearDelay = Timer(androidDuration(33), () {
      _appearDelay = null;
      if (!mounted) return;
      incoming.animateTo(1, duration: androidDuration(100));
    });
  }

  double _valueAt(double x, double width) =>
      ((x - _handle / 2) / math.max(1, width - _handle)).clamp(0.0, 1.0);

  void _update(double x, double width, {required bool reduceMotion}) {
    final value = _valueAt(x, width);
    if (_quickSettingsOf(context).brightnessSliderHaptic) {
      _haptics.update(value);
    }
    setState(() => _dragValue = value);
    _setDragging(true);
    // The icon's side follows the drawn handle (build), not the finger.
    _chase(value, reduceMotion: reduceMotion);
    widget.onChanged(value);
  }

  void _end() {
    _haptics.end();
    final value = _dragValue;
    setState(() => _dragValue = null);
    _setDragging(false);
    if (value != null) widget.onChangeEnd?.call(value);
  }

  double get _outerRadius => widget.dense
      ? _track / 2
      : switch (widget.shape) {
          QsBrightnessSliderShape.standard => _outer,
          QsBrightnessSliderShape.circle => _track / 2,
          QsBrightnessSliderShape.roundedSquare => 8,
          QsBrightnessSliderShape.square => 2,
        };

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final outer = _outerRadius;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final target = (_dragValue ?? widget.value).clamp(0.0, 1.0);
    if (target != _shownTarget) {
      // Started after this frame: a controller can't notify during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _chase(
          (_dragValue ?? widget.value).clamp(0.0, 1.0),
          reduceMotion: MediaQuery.disableAnimationsOf(context),
        );
      });
    }
    final value = _shownValue.clamp(0.0, 1.0);
    return Semantics(
      slider: true,
      label: widget.semanticLabel ?? context.l10n.settingsBrightness,
      value: '${(target * 100).round()}%',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final handleX = _handle / 2 + value * (width - _handle);
          final filledEnd = math.max(0.0, handleX - _handle / 2 - _handleGap);
          final emptyStart = math.min(
            width,
            handleX + _handle / 2 + _handleGap,
          );
          final top = (_height - _track) / 2;
          final iconOnFill = _isIconOnFill(value, width);
          _targetIconOnFill = iconOnFill;
          if (_iconOnFill != iconOnFill && !_syncScheduled) {
            final first = _iconOnFill == null;
            _syncScheduled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _syncScheduled = false;
              if (!mounted) return;
              _applyIconSide(
                _targetIconOnFill,
                reduceMotion: MediaQuery.disableAnimationsOf(context),
                snap: first,
              );
            });
          }
          final icon = widget.iconOverride ?? _brightnessIcon(target);
          final Animation<double> activeOpacity = _iconOnFill == null
              ? AlwaysStoppedAnimation<double>(iconOnFill ? 1.0 : 0.0)
              : _activeIcon;
          final Animation<double> inactiveOpacity = _iconOnFill == null
              ? AlwaysStoppedAnimation<double>(iconOnFill ? 0.0 : 1.0)
              : _inactiveIcon;
          Widget trackIcon({
            required Animation<double> opacity,
            required Color color,
            required BorderRadius radius,
          }) => ClipRRect(
            borderRadius: radius,
            child: OverflowBox(
              alignment: Alignment.centerRight,
              minWidth: 32,
              maxWidth: 32,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FadeTransition(
                  opacity: opacity,
                  child: Icon(icon, size: _iconSize, color: color),
                ),
              ),
            ),
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) =>
                _update(d.localPosition.dx, width, reduceMotion: reduceMotion),
            onHorizontalDragUpdate: (d) =>
                _update(d.localPosition.dx, width, reduceMotion: reduceMotion),
            onHorizontalDragEnd: (_) => _end(),
            onHorizontalDragCancel: _end,
            onTapDown: (d) =>
                _update(d.localPosition.dx, width, reduceMotion: reduceMotion),
            onTapUp: (_) => _end(),
            onTapCancel: _end,
            child: SizedBox(
              height: _height,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  // AOSP BrightnessSlider.kt: mirror backdrop pill while dragging.
                  Positioned(
                    left: -10,
                    right: -10,
                    top: -6,
                    bottom: -6,
                    child: AnimatedContainer(
                      duration: reduceMotion
                          ? Duration.zero
                          : androidDuration(200),
                      curve: AndroidInterpolators.standardDecelerate,
                      decoration: BoxDecoration(
                        color: _dragging
                            ? scheme.surfaceContainer
                            : const Color(0x00000000),
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                  ),
                  if (filledEnd > 0)
                    Positioned(
                      left: 0,
                      top: top,
                      width: filledEnd,
                      height: _track,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.horizontal(
                            left: Radius.circular(outer),
                            right: const Radius.circular(_inner),
                          ),
                        ),
                      ),
                    ),
                  if (emptyStart < width)
                    Positioned(
                      left: emptyStart,
                      right: 0,
                      top: top,
                      height: _track,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surfaceEffect1,
                          borderRadius: BorderRadius.horizontal(
                            left: const Radius.circular(_inner),
                            right: Radius.circular(outer),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: handleX - _handle / 2,
                    top: 0,
                    width: _handle,
                    height: _height,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(_handle / 2),
                      ),
                    ),
                  ),
                  if (emptyStart < width)
                    Positioned(
                      left: emptyStart,
                      right: 0,
                      top: top,
                      height: _track,
                      child: trackIcon(
                        opacity: inactiveOpacity,
                        color: scheme.onSurface,
                        radius: BorderRadius.horizontal(
                          left: const Radius.circular(_inner),
                          right: Radius.circular(outer),
                        ),
                      ),
                    ),
                  if (filledEnd > 0)
                    Positioned(
                      left: 0,
                      top: top,
                      width: filledEnd,
                      height: _track,
                      child: trackIcon(
                        opacity: activeOpacity,
                        color: scheme.onPrimary,
                        radius: BorderRadius.horizontal(
                          left: Radius.circular(outer),
                          right: const Radius.circular(_inner),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The open shade's footer: settings and the power menu, Android's round
/// buttons at the end of the row.
class ShadeActions extends StatelessWidget {
  const ShadeActions({
    super.key,
    required this.onOpenPower,
    this.onOpenSettings,
    this.showSettings = true,
    this.showPower = true,
    this.activeApps = 0,
    this.onActiveApps,
  });

  final VoidCallback onOpenPower;
  final VoidCallback? onOpenSettings;

  /// EvolutionX's qs_footer_show_settings and qs_footer_show_power_menu.
  final bool showSettings;
  final bool showPower;

  /// How many apps Android calls active, and what a tap on that does, given
  /// where the chip is on the screen.
  final int activeApps;
  final ValueChanged<Rect>? onActiveApps;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    return Row(
      children: <Widget>[
        Expanded(
          child: activeApps > 0
              ? _ActiveAppsChip(count: activeApps, onTap: onActiveApps)
              : const SizedBox.shrink(),
        ),
        if (showSettings) ...[
          const SizedBox(width: 8),
          _RoundButton(
            label: l10n.settingsApplicationTitle,
            icon: Icons.settings_rounded,
            color: scheme.surfaceEffect1,
            iconColor: scheme.onSurface,
            onPressed: onOpenSettings,
          ),
        ],
        if (showPower) ...[
          const SizedBox(width: 8),
          _RoundButton(
            label: l10n.desktopOpenPowerControls,
            icon: Icons.power_settings_new_rounded,
            color: scheme.primary,
            iconColor: scheme.onPrimary,
            onPressed: onOpenPower,
          ),
        ],
      ],
    );
  }
}

/// AOSP's foreground services button (FooterActions' TextButton): 40 dp tall,
/// 20 dp inside, the icon and the chevron 20 dp.
class _ActiveAppsChip extends StatefulWidget {
  const _ActiveAppsChip({required this.count, this.onTap});

  final int count;
  final ValueChanged<Rect>? onTap;

  @override
  State<_ActiveAppsChip> createState() => _ActiveAppsChipState();
}

class _ActiveAppsChipState extends State<_ActiveAppsChip> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  void _tap() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    widget.onTap?.call(
      Rect.fromPoints(
        box.localToGlobal(Offset.zero),
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final label = context.l10n.quickSettingsActiveApps(widget.count);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: _tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: _tap,
        child: Container(
          height: _RoundButtonState._size,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: _pressed
                ? Color.alphaBlend(
                    scheme.onSurface.withValues(alpha: 0.12),
                    scheme.surfaceEffect1,
                  )
                : scheme.surfaceEffect1,
            borderRadius: BorderRadius.circular(_RoundButtonState._size / 2),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.info_rounded, size: 20, color: scheme.onSurface),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: scheme.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatefulWidget {
  const _RoundButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.iconColor,
    this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color iconColor;
  final VoidCallback? onPressed;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  static const double _size = 40;
  bool _pressed = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final color = _pressed
        ? Color.alphaBlend(
            widget.iconColor.withValues(alpha: 0.12),
            widget.color,
          )
        : widget.color;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _press(true) : null,
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: widget.onPressed,
        child: LaunchSource(
          color: color,
          radius: BorderRadius.circular(_size / 2),
          child: Container(
            width: _size,
            height: _size,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Opacity(
              opacity: enabled ? 1 : 0.38,
              child: Icon(
                widget.icon,
                // FooterActions.kt: 20 dp in a 40 dp circle.
                size: 20,
                color: widget.iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

IconData profileIcon(String profile) => switch (profile) {
  PowerProfile.powerSave => Icons.battery_saver_rounded,
  PowerProfile.performance => Icons.speed_rounded,
  _ => Icons.balance_rounded,
};

String profileLabel(String profile, AppLocalizations l10n) => switch (profile) {
  PowerProfile.powerSave => l10n.quickSettingsBatterySaver,
  PowerProfile.performance => l10n.quickSettingsHighPerformance,
  _ => l10n.quickSettingsBalanced,
};

/// Android's paginated tile grid (AOSP PaginatedGridLayout): four rows a
/// page (`quick_settings_paginated_grid_num_rows`), pages side by side
/// 16 dp apart, swiped sideways.
class PixelPagedTileGrid extends StatelessWidget {
  const PixelPagedTileGrid({
    super.key,
    required this.tiles,
    required this.controller,
    required this.scrollable,
    this.columns = PixelQs.columns,
    this.maxRows = rowsPerPage,
    this.motion,
  });

  static const int rowsPerPage = 4;

  final int columns;
  final int maxRows;

  /// How the first page moves with the quick settings ([QsTileMotion]).
  final QsTileMotion? motion;

  /// The bar under the grid with the page dots (AOSP FooterHeight).
  static const double footerHeight = 48;
  static const double pageSpacing = 16;

  final List<Widget> tiles;
  final PageController controller;

  /// Only the full quick settings page; the first pull shows page one.
  final bool scrollable;

  static int _span(Widget tile, int columns) =>
      PixelTileGrid._wide(tile) ? math.min(2, columns) : 1;

  /// [tiles] split into pages of at most [maxRows] rows.
  static List<List<Widget>> pagesOf(
    List<Widget> tiles, {
    int columns = PixelQs.columns,
    int maxRows = rowsPerPage,
  }) {
    final cols = columns.clamp(2, 6);
    final limit = maxRows.clamp(1, 5);
    final pages = <List<Widget>>[];
    var page = <Widget>[];
    var rows = 0;
    var used = cols;
    for (final tile in tiles) {
      final span = _span(tile, cols);
      if (used + span > cols) {
        rows++;
        used = 0;
        if (rows > limit) {
          pages.add(page);
          page = <Widget>[];
          rows = 1;
        }
      }
      page.add(tile);
      used += span;
    }
    if (page.isNotEmpty) pages.add(page);
    return pages;
  }

  /// Rows [tiles] take in one grid.
  static int rowsOf(List<Widget> tiles, {int columns = PixelQs.columns}) {
    final cols = columns.clamp(2, 6);
    var rows = 0;
    var used = cols;
    for (final tile in tiles) {
      final span = _span(tile, cols);
      if (used + span > cols) {
        rows++;
        used = 0;
      }
      used += span;
    }
    return rows;
  }

  static double gridHeight(int rows) =>
      rows <= 0 ? 0 : rows * PixelQs.tileHeight + (rows - 1) * PixelQs.gap;

  /// The tallest page's height.
  static double heightOf(
    List<Widget> tiles, {
    int columns = PixelQs.columns,
    int maxRows = rowsPerPage,
  }) => gridHeight(
    pagesOf(
      tiles,
      columns: columns,
      maxRows: maxRows,
    ).fold(0, (rows, page) => math.max(rows, rowsOf(page, columns: columns))),
  );

  @override
  Widget build(BuildContext context) {
    final motion = this.motion;
    final pages = pagesOf(tiles, columns: columns, maxRows: maxRows);
    if (pages.length <= 1) {
      return PixelTileGrid(tiles: tiles, columns: columns, motion: motion);
    }
    final pager = LayoutBuilder(
      builder: (context, constraints) => OverflowBox(
        minWidth: constraints.maxWidth + pageSpacing * 2,
        maxWidth: constraints.maxWidth + pageSpacing * 2,
        child: PageView(
          controller: controller,
          physics: scrollable
              ? const PageScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          children: <Widget>[
            for (final (index, page) in pages.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pageSpacing),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: index == 0
                      ? PixelTileGrid(
                          tiles: page,
                          columns: columns,
                          motion: motion,
                        )
                      // The other pages fade with the quick settings'
                      // content (QuickSettingsContent, from 0.43).
                      : motion == null
                      ? PixelTileGrid(tiles: page, columns: columns)
                      : FadeTransition(
                          opacity: motion.contentAlpha,
                          child: PixelTileGrid(tiles: page, columns: columns),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
    if (motion == null) return pager;
    return Stack(
      children: <Widget>[
        pager,
        // Off the first page, the first page's quick tiles over it.
        Positioned.fill(
          child: IgnorePointer(
            child: _OffFirstPage(
              controller: controller,
              child: Align(
                alignment: Alignment.topCenter,
                child: FadeTransition(
                  opacity: motion.quickTilesAlpha,
                  child: PixelTileGrid(
                    tiles: pages.first,
                    columns: columns,
                    motion: QsTileMotion(
                      sharedRows: motion.sharedRows,
                      squish: motion.squish,
                      contentAlpha: kAlwaysDismissedAnimation,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Shows [child] only while the pager rests away from the first page
/// (AOSP inFirstPage: currentPage == 0), rebuilt only when that changes.
class _OffFirstPage extends StatefulWidget {
  const _OffFirstPage({required this.controller, required this.child});

  final PageController controller;
  final Widget child;

  @override
  State<_OffFirstPage> createState() => _OffFirstPageState();
}

class _OffFirstPageState extends State<_OffFirstPage> {
  bool _off = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didUpdateWidget(covariant _OffFirstPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_check);
      widget.controller.addListener(_check);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (!mounted) return;
    final controller = widget.controller;
    final off =
        controller.hasClients &&
        controller.positions.length == 1 &&
        (controller.page ?? 0).round() != 0;
    if (off != _off) setState(() => _off = off);
  }

  @override
  Widget build(BuildContext context) =>
      _off ? widget.child : const SizedBox.shrink();
}

/// Android's pager dots (AOSP PagerDots): 6 dp dots 4 dp apart, the current
/// page's twice as wide, stretching toward the next as the pages move; in
/// onSurfaceVariant, the others at half alpha. A tap goes to the next page.
class PixelPagerDots extends StatelessWidget {
  const PixelPagerDots({
    super.key,
    required this.controller,
    required this.count,
  });

  static const double _dot = 6;
  static const double _space = 4;

  final PageController controller;
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count < 2) return const SizedBox.shrink();
    final scheme = phoneSchemeOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (!controller.hasClients) return;
        final page = (controller.page ?? 0).round();
        controller.animateToPage(
          (page + 1) % count,
          duration: androidDuration(300),
          curve: AndroidInterpolators.fastOutSlowIn,
        );
      },
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: SizedBox(
          width: _dot * 2 + (_dot + _space) * (count - 1),
          height: _dot,
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              final position =
                  controller.hasClients &&
                      controller.position.hasContentDimensions
                  ? controller.page ?? 0
                  : 0.0;
              return CustomPaint(
                painter: _PagerDotsPainter(
                  position: position.clamp(0.0, count - 1.0),
                  count: count,
                  active: scheme.onSurfaceVariant,
                  inactive: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PagerDotsPainter extends CustomPainter {
  _PagerDotsPainter({
    required this.position,
    required this.count,
    required this.active,
    required this.inactive,
  });

  final double position;
  final int count;
  final Color active;
  final Color inactive;

  @override
  void paint(Canvas canvas, Size size) {
    const dot = PixelPagerDots._dot;
    final current = position.floor();
    final fraction = position - current;
    // AOSP: the current dot gives width to the neighbour the pages move
    // toward; colours switch at the page change.
    final shown = position.round();
    var x = 0.0;
    for (var page = 0; page < count; page++) {
      final width = page == current
          ? dot * 2 - dot * fraction
          : page == current + 1
          ? dot + dot * fraction
          : dot;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 0, width, size.height),
          Radius.circular(size.height / 2),
        ),
        Paint()..color = page == shown ? active : inactive,
      );
      x += width + PixelPagerDots._space;
    }
  }

  @override
  bool shouldRepaint(_PagerDotsPainter old) =>
      old.position != position ||
      old.count != count ||
      old.active != active ||
      old.inactive != inactive;
}

/// The first pull's squish, for the icon wells of the quick tiles. It never
/// rebuilds its dependents: the animation repaints them.
class QsTileSquish extends InheritedWidget {
  const QsTileSquish({required this.squish, required super.child, super.key});

  final Animation<double> squish;

  static Animation<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QsTileSquish>()?.squish;

  @override
  bool updateShouldNotify(QsTileSquish oldWidget) =>
      !identical(squish, oldWidget.squish);
}

/// AOSP's `verticalSquish` on an icon well, painted: it shows a band [squish]
/// of its height around its centre, with its shape's corners. 1 draws it as
/// laid out.
class _SquishedWell extends SingleChildRenderObjectWidget {
  const _SquishedWell({
    required this.radius,
    required this.squish,
    required super.child,
  });

  final double radius;
  final Animation<double> squish;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSquishedWell(radius, squish);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSquishedWell renderObject,
  ) {
    renderObject
      ..radius = radius
      ..squish = squish;
  }
}

class _RenderSquishedWell extends RenderProxyBox {
  _RenderSquishedWell(this._radius, this._squish);

  double _radius;
  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  Animation<double> _squish;
  set squish(Animation<double> value) {
    if (identical(value, _squish)) return;
    if (attached) _squish.removeListener(markNeedsPaint);
    _squish = value;
    if (attached) _squish.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  final _clip = LayerHandle<ClipRRectLayer>();

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _squish.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _squish.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final s = _squish.value.clamp(0.0, 1.0);
    if (s >= 1) {
      _clip.layer = null;
      context.paintChild(child, offset);
      return;
    }
    final h = size.height;
    final shown = h * s;
    _clip.layer = context.pushClipRRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      RRect.fromLTRBR(
        0,
        (h - shown) / 2,
        size.width,
        (h + shown) / 2,
        Radius.circular(math.min(_radius, shown / 2)),
      ),
      (context, offset) => context.paintChild(child, offset),
      oldLayer: _clip.layer,
    );
  }
}

/// The Evolver quick settings options, read when a tile or the slider
/// plays a haptic.
ShellQuickSettingsSettings _quickSettingsOf(BuildContext context) =>
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(shellSettingsProvider).quickSettings;

/// Accent-colour circle overlay for Android's `TileToggleAnimationKt` ripple
/// (mode 2) and pulse (mode 5) animations.
class _TileCircleOverlay extends StatelessWidget {
  const _TileCircleOverlay({
    required this.radius,
    required this.color,
    required this.progress,
    required this.isRipple,
    required this.child,
  });

  final double radius;
  final Color color;
  final double progress;
  final bool isRipple;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: CustomPaint(
                painter: _TileCirclePainter(
                  color: color,
                  progress: progress,
                  isRipple: isRipple,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TileCirclePainter extends CustomPainter {
  const _TileCirclePainter({
    required this.color,
    required this.progress,
    required this.isRipple,
  });

  final Color color;
  final double progress;
  final bool isRipple;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final v = progress.clamp(0.0, 1.0);
    final double alpha;
    final double circleRadius;
    final maxSide = math.max(size.width, size.height);
    if (isRipple) {
      // Ripple: alpha ramps 0 -> 0.45 over 0..0.4, 0.45 -> 0 over 0.4..1.0;
      // radius (0.8 + 0.4 * v) * maxSide.
      alpha = v < 0.4 ? (v / 0.4) * 0.45 : ((1.0 - v) / 0.6) * 0.45;
      circleRadius = (0.8 + 0.4 * v) * maxSide;
    } else {
      // Pulse: alpha min(0.5, 1 - v); radius v * maxSide.
      alpha = math.min(0.5, 1.0 - v);
      circleRadius = v * maxSide;
    }
    if (alpha <= 0.001 || circleRadius <= 0) return;
    canvas.drawCircle(
      size.center(Offset.zero),
      circleRadius,
      Paint()..color = color.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(_TileCirclePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.isRipple != isRipple;
}
