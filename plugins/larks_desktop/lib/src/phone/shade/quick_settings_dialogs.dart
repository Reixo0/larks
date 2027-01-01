import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher, lerpDouble;

import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/popups.dart';
import 'package:larks_flutter_sdk/rendering.dart' show AppIconImage;
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';

import '../notifications/notification_media.dart'
    show NotificationIconRequest, notificationIconPathProvider;
import '../../core/motion/android_motion.dart' show AndroidInterpolators;
import '../../core/state/airplane.dart';
import '../theme/phone_scheme.dart';
import 'quick_settings_panel.dart' show PixelShadeViewport;
import 'shade_launch.dart' show LaunchSource;
import 'shade_expansion_motion.dart' show androidAnimatorScale, androidDuration;
import 'bluetooth_device_art.dart';
import 'edge_stretch.dart';
import 'status_glyphs.dart' show SignalBars;
import 'status_icon_art.dart' show networkType5gArt;

/// Icons in the dialogs, in the shade's `415.7 dp` (`PixelShadeViewport`)
/// units. Not yet measured against Android's dialogs.
const double _iconSize = 22;

/// Shows one of Android 17's quick-settings dialogs, grown out of the tile
/// at [origin] (on screen). [builder] gets the dialog's close, which
/// shrinks it back into the tile. [wide] is for a [QsDialogPage], which
/// takes the width there is with the phone on its side.
void showQuickSettingsDialog(
  WidgetRef ref, {
  required String keyName,
  required String debugLabel,
  required Rect origin,
  required Widget Function(QsDialogClose close) builder,
  Color? surfaceColor,
  double? radius,
  bool wide = false,
}) {
  ref
      .read(shellPopupControllerProvider.notifier)
      .show(
        keyName: keyName,
        debugLabel: debugLabel,
        // The dialog runs its own motion and scrim.
        transitionDuration: const Duration(milliseconds: 16),
        barrierColor: const Color(0x00000000),
        builder: (_, handle) => QsDialogFrame(
          origin: origin,
          onClosed: handle.close,
          builder: builder,
          surfaceColor: surfaceColor,
          radius: radius,
          wide: wide,
        ),
      );
}

/// What a panel's owner puts around it.
typedef QsPanelWrap = Widget Function(QsDialogClose close, Widget panel);

/// The Internet dialog, for the Wi-Fi tile or, with the [mobile] switches,
/// the mobile data one. [openPage] opens a page of Phone Settings, which
/// grows out of the dialog: that goes at once.
void showInternetPanel(
  WidgetRef ref, {
  required Rect origin,
  required ValueChanged<String> openPage,
  bool mobile = false,
  QsPanelWrap? wrap,
}) => showQuickSettingsDialog(
  ref,
  keyName: mobile ? 'internet-details' : 'wifi-details',
  debugLabel: mobile ? 'Internet details' : 'Wi-Fi details',
  origin: origin,
  wide: true,
  builder: internetPanel(openPage: openPage, mobile: mobile, wrap: wrap),
);

/// What [showInternetPanel] shows.
Widget Function(QsDialogClose close) internetPanel({
  required ValueChanged<String> openPage,
  bool mobile = false,
  QsPanelWrap? wrap,
}) => (close) {
  void open(String page) {
    openPage(page);
    close.now();
  }

  final panel = QuickSettingsInternetDialog(
    canConfigMobileData: mobile,
    onClose: close.call,
    onOpenSettings: () => open('wifi'),
    onOpenMobileSettings: () => open('mobile'),
    onOpenHotspotSettings: () => open('hotspot'),
  );
  return wrap?.call(close, panel) ?? panel;
};

/// The Bluetooth dialog; as [showInternetPanel].
void showBluetoothPanel(
  WidgetRef ref, {
  required Rect origin,
  required ValueChanged<String> openPage,
  QsPanelWrap? wrap,
}) => showQuickSettingsDialog(
  ref,
  keyName: 'bluetooth-details',
  debugLabel: 'Bluetooth details',
  origin: origin,
  wide: true,
  builder: bluetoothPanel(openPage: openPage, wrap: wrap),
);

/// What [showBluetoothPanel] shows.
Widget Function(QsDialogClose close) bluetoothPanel({
  required ValueChanged<String> openPage,
  QsPanelWrap? wrap,
}) => (close) {
  void open(String page) {
    openPage(page);
    close.now();
  }

  final panel = QuickSettingsBluetoothDialog(
    onClose: close.call,
    onOpenSettings: () => open('bluetooth'),
    onOpenDevice: (path) => open('bluetooth:$path'),
  );
  return wrap?.call(close, panel) ?? panel;
};

/// Closes a Quick Settings dialog: called, it shrinks back into its tile;
/// [now] takes it away at once, for an app launched out of it, as Android
/// hides the dialog when the launch takes it over.
final class QsDialogClose {
  const QsDialogClose(this._animated, this._now);

  final VoidCallback _animated;
  final VoidCallback _now;

  void call() => _animated();

  void now() => _now();
}

/// Android's dialog geometry, in dp.
abstract final class _QsDialog {
  static const double width = 420;
  static const double wideWidth = 760;
  static const double sideMargin = 16;
  static const double verticalMargin = 48;
  static const double radius = 28;
  static const double rowHeight = 72;

  // AOSP DialogTransitionAnimator LAUNCH_SPRING_PARAMS & COLLAPSE_SPRING_PARAMS,
  // scaled by androidAnimatorScale.
  static const double _scaleFactor =
      androidAnimatorScale * androidAnimatorScale;
  static final SpringDescription launchX = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 700 / _scaleFactor,
    ratio: 1.1,
  );
  static final SpringDescription launchY = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 700 / _scaleFactor,
    ratio: 1.1,
  );
  static final SpringDescription launchScale =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 700 / _scaleFactor,
        ratio: 1.3,
      );

  static final SpringDescription collapseX = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 380 / _scaleFactor,
    ratio: 0.9,
  );
  static final SpringDescription collapseY = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 380 / _scaleFactor,
    ratio: 0.87,
  );
  static final SpringDescription collapseScale =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 380 / _scaleFactor,
        ratio: 0.9,
      );

  static const Tolerance tolerance = Tolerance(distance: 0.002, velocity: 0.01);
}

/// A Quick Settings dialog's window: the scrim, and the card that grows
/// out of [origin] and shrinks back into it. [showQuickSettingsDialog]
/// puts it in the shell's popups; a layer above them (the volume panel)
/// can hold one itself. [onClosed] removes it once it has shrunk away.
class QsDialogFrame extends StatefulWidget {
  const QsDialogFrame({
    super.key,
    required this.origin,
    required this.onClosed,
    required this.builder,
    this.surfaceColor,
    this.radius,
    this.wide = false,
  });

  final bool wide;
  final Rect origin;
  final VoidCallback onClosed;
  final Widget Function(QsDialogClose close) builder;

  /// The card's colour; surfaceContainer when null.
  final Color? surfaceColor;

  /// The card's corners; Quick Settings' 28 dp when null.
  final double? radius;

  @override
  State<QsDialogFrame> createState() => _QsDialogFrameState();
}

class _QsDialogFrameState extends State<QsDialogFrame>
    with TickerProviderStateMixin {
  late final AnimationController _x = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
    value: 0,
  );
  late final AnimationController _y = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
    value: 0,
  );
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
    value: 0,
  );
  late final Listenable _motion = Listenable.merge(<Listenable>[
    _x,
    _y,
    _scale,
  ]);
  bool _started = false;
  bool _closing = false;

  /// Taken away at once for a launch out of it.
  bool _gone = false;

  late final QsDialogClose _closer = QsDialogClose(_close, _closeNow);

  /// It has shrunk into its tile, and nothing of it shows any more.
  static const double _shrunk = 0.03;

  void _finish() {
    if (_gone || !mounted) return;
    _gone = true;
    widget.onClosed();
  }

  void _closeNow() {
    if (_gone) return;
    _closing = true;
    _x.stop();
    _y.stop();
    _scale.stop();
    setState(() => _gone = true);
    widget.onClosed();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _x.value = 1;
      _y.value = 1;
      _scale.value = 1;
      return;
    }
    _x.play(
      SpringSimulation(
        _QsDialog.launchX,
        0,
        1,
        0,
        tolerance: _QsDialog.tolerance,
        snapToEnd: true,
      ),
    );
    _y.play(
      SpringSimulation(
        _QsDialog.launchY,
        0,
        1,
        0,
        tolerance: _QsDialog.tolerance,
        snapToEnd: true,
      ),
    );
    _scale.play(
      SpringSimulation(
        _QsDialog.launchScale,
        0,
        1,
        0,
        tolerance: _QsDialog.tolerance,
        snapToEnd: true,
      ),
    );
  }

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    _scale.dispose();
    super.dispose();
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _x.value = 0;
      _y.value = 0;
      _scale.value = 0;
      _finish();
      return;
    }
    // Not once the springs rest: that is long after.
    _scale.addListener(() {
      if (_scale.value <= _shrunk) _finish();
    });
    Future.wait<void>(<Future<void>>[
      _x
          .play(
            SpringSimulation(
              _QsDialog.collapseX,
              _x.value,
              0,
              _x.velocity,
              tolerance: _QsDialog.tolerance,
              snapToEnd: true,
            ),
          )
          .orCancel
          .catchError((_) {}),
      _y
          .play(
            SpringSimulation(
              _QsDialog.collapseY,
              _y.value,
              0,
              _y.velocity,
              tolerance: _QsDialog.tolerance,
              snapToEnd: true,
            ),
          )
          .orCancel
          .catchError((_) {}),
      _scale
          .play(
            SpringSimulation(
              _QsDialog.collapseScale,
              _scale.value,
              0,
              _scale.velocity,
              tolerance: _QsDialog.tolerance,
              snapToEnd: true,
            ),
          )
          .orCancel
          .catchError((_) {}),
    ]).whenComplete(_finish);
  }

  /// The card goes as it closes in on the tile, which shows through it, as
  /// Android fades the tile in over the shrinking dialog.
  double _cardOpacity() =>
      _closing ? ((_scale.value - _shrunk) / 0.4).clamp(0.0, 1.0) : 1;

  double _contentOpacity() {
    final p = _scale.value.clamp(0.0, 1.0);
    if (_closing) {
      return ((p - 0.6) / 0.4).clamp(0.0, 1.0);
    }
    return const Cubic(
      0,
      0,
      0.2,
      1,
    ).transform(((p - 0.45) / 0.5).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    return PixelShadeViewport(
      child: Builder(
        builder: (context) {
          final scheme = phoneSchemeOf(context);
          final padding = MediaQuery.paddingOf(context);
          final wide = widget.wide && QsDialogPage.wideIn(context);
          final insets = EdgeInsets.fromLTRB(
            _QsDialog.sideMargin + padding.left,
            (wide ? _QsDialog.sideMargin : _QsDialog.verticalMargin) +
                padding.top,
            _QsDialog.sideMargin + padding.right,
            (wide ? _QsDialog.sideMargin : _QsDialog.verticalMargin) +
                padding.bottom,
          );
          final content = DefaultTextStyle.merge(
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 16,
              height: 1.25,
              decoration: TextDecoration.none,
            ),
            child: GestureDetector(
              // Taps on the card stay on it.
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: AnimatedBuilder(
                animation: _scale,
                child: widget.builder(_closer),
                builder: (context, child) =>
                    Opacity(opacity: _contentOpacity(), child: child),
              ),
            ),
          );
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: AnimatedBuilder(
                  animation: _scale,
                  child: const ColoredBox(color: Color(0x73000000)),
                  builder: (context, child) => Opacity(
                    opacity: _scale.value.clamp(0.0, 1.0),
                    child: child,
                  ),
                ),
              ),
              _MorphingDialogBox(
                origin: widget.origin,
                insets: insets,
                maxWidth: wide ? _QsDialog.wideWidth : _QsDialog.width,
                opacity: _cardOpacity,
                x: _x,
                y: _y,
                scale: _scale,
                motion: _motion,
                surfaceColor: widget.surfaceColor ?? scheme.surfaceContainer,
                radius: widget.radius ?? _QsDialog.radius,
                // An app opened from the dialog grows out of it
                // (DialogTransitionAnimator.createActivityTransitionController).
                child: LaunchSource(
                  color: widget.surfaceColor ?? scheme.surfaceContainer,
                  radius: BorderRadius.circular(
                    widget.radius ?? _QsDialog.radius,
                  ),
                  child: content,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Measures the dialog at its resting size, then morphs position, size and
/// corners between [origin] and its centred resting box via [x], [y], [scale].
class _MorphingDialogBox extends SingleChildRenderObjectWidget {
  const _MorphingDialogBox({
    required this.origin,
    required this.insets,
    required this.maxWidth,
    required this.opacity,
    required this.x,
    required this.y,
    required this.scale,
    required this.motion,
    required this.surfaceColor,
    required this.radius,
    required super.child,
  });

  final Rect origin;
  final EdgeInsets insets;
  final double maxWidth;
  final double Function() opacity;
  final Animation<double> x;
  final Animation<double> y;
  final Animation<double> scale;
  final Listenable motion;
  final Color surfaceColor;
  final double radius;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMorphingDialogBox(
          origin: origin,
          insets: insets,
          x: x,
          y: y,
          scale: scale,
          motion: motion,
          surfaceColor: surfaceColor,
          radius: radius,
        )
        ..maxWidth = maxWidth
        ..opacity = opacity;

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMorphingDialogBox renderObject,
  ) {
    renderObject
      ..origin = origin
      ..insets = insets
      ..maxWidth = maxWidth
      ..opacity = opacity
      ..x = x
      ..y = y
      ..scale = scale
      ..motion = motion
      ..surfaceColor = surfaceColor
      ..radius = radius;
  }
}

class _RenderMorphingDialogBox extends RenderProxyBox {
  _RenderMorphingDialogBox({
    required Rect origin,
    required EdgeInsets insets,
    required Animation<double> x,
    required Animation<double> y,
    required Animation<double> scale,
    required Listenable motion,
    required Color surfaceColor,
    required double radius,
  }) : this._raw(origin, insets, x, y, scale, motion, surfaceColor, radius);

  _RenderMorphingDialogBox._raw(
    this._origin,
    this._insets,
    this._x,
    this._y,
    this._scale,
    this._motion,
    this._surfaceColor,
    this._radius,
  );

  Rect _origin;
  set origin(Rect value) {
    if (value == _origin) return;
    _origin = value;
    markNeedsPaint();
  }

  EdgeInsets _insets;
  set insets(EdgeInsets value) {
    if (value == _insets) return;
    _insets = value;
    markNeedsLayout();
  }

  double _maxWidth = _QsDialog.width;
  set maxWidth(double value) {
    if (value == _maxWidth) return;
    _maxWidth = value;
    markNeedsLayout();
  }

  /// The card's; asked for at each step of the motion.
  double Function() _opacity = () => 1;
  set opacity(double Function() value) => _opacity = value;

  Animation<double> _x;
  set x(Animation<double> value) => _x = value;

  Animation<double> _y;
  set y(Animation<double> value) => _y = value;

  Animation<double> _scale;
  set scale(Animation<double> value) => _scale = value;

  Listenable _motion;
  set motion(Listenable value) {
    if (identical(value, _motion)) return;
    if (attached) {
      _motion.removeListener(markNeedsPaint);
      value.addListener(markNeedsPaint);
    }
    _motion = value;
    markNeedsPaint();
  }

  Color _surfaceColor;
  set surfaceColor(Color value) {
    if (value == _surfaceColor) return;
    _surfaceColor = value;
    markNeedsPaint();
  }

  double _radius;
  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  final _clipLayer = LayerHandle<ClipRRectLayer>();
  Rect _endRect = Rect.zero;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _motion.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _motion.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _clipLayer.layer = null;
    super.dispose();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final available = _insets.deflateRect(Offset.zero & size);
    final child = this.child;
    if (child == null) {
      _endRect = Rect.fromCenter(center: available.center, width: 0, height: 0);
      return;
    }
    child.layout(
      BoxConstraints(
        maxWidth: math.min(_maxWidth, math.max(0.0, available.width)),
        maxHeight: math.max(0.0, available.height),
      ),
      parentUsesSize: true,
    );
    _endRect = Rect.fromCenter(
      center: available.center,
      width: child.size.width,
      height: child.size.height,
    );
  }

  @override
  bool hitTestSelf(Offset position) => false;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintOffset(
      offset: _endRect.topLeft,
      position: position,
      hitTest: (result, transformed) =>
          child.hitTest(result, position: transformed),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(_endRect.left, _endRect.top, 0, 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final s = _scale.value.clamp(0.0, 1.15);
    if (s <= 0.001) {
      _clipLayer.layer = null;
      return;
    }
    final from = _origin == Rect.zero
        ? Rect.fromCenter(center: _endRect.center, width: 0, height: 0)
        : Rect.fromPoints(
            globalToLocal(_origin.topLeft),
            globalToLocal(_origin.bottomRight),
          );
    final cx = lerpDouble(from.center.dx, _endRect.center.dx, _x.value)!;
    final cy = lerpDouble(from.center.dy, _endRect.center.dy, _y.value)!;
    final w = math.max(0.0, lerpDouble(from.width, _endRect.width, s)!);
    final h = math.max(0.0, lerpDouble(from.height, _endRect.height, s)!);
    final rect = Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
    if (rect.isEmpty) {
      _clipLayer.layer = null;
      return;
    }
    final corner = math.max(
      0.0,
      lerpDouble(from.height / 2, _radius, _scale.value.clamp(0.0, 1.0))!,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(corner));
    _clipLayer.layer = context.pushClipRRect(
      needsCompositing,
      offset,
      rect,
      rrect,
      (context, offset) {
        context.canvas.drawRect(
          rect.shift(offset),
          Paint()
            ..color = _surfaceColor.withValues(
              alpha: _surfaceColor.a * _opacity(),
            ),
        );
        final childTopLeft = Offset(
          cx - child.size.width / 2,
          cy - child.size.height / 2,
        );
        context.paintChild(child, offset + childTopLeft);
      },
      oldLayer: _clipLayer.layer,
    );
  }
}

// Parts ----------------------------------------------------------------------

/// Android's thin progress line under the title: moving while it scans.
class _ScanBar extends StatefulWidget {
  const _ScanBar({required this.busy});

  final bool busy;

  @override
  State<_ScanBar> createState() => _ScanBarState();
}

class _ScanBarState extends State<_ScanBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: androidDuration(1400),
  );

  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _sweep.stop();
    } else if (widget.busy && !_sweep.isAnimating) {
      unawaited(_sweep.repeat());
    }
  }

  @override
  void didUpdateWidget(covariant _ScanBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy && !_reduceMotion && !_sweep.isAnimating) {
      unawaited(_sweep.repeat());
    } else if ((!widget.busy || _reduceMotion) && _sweep.isAnimating) {
      _sweep.stop();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    const width = 136.0;
    return SizedBox(
      width: width,
      height: 4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: widget.busy
              ? AnimatedBuilder(
                  animation: _sweep,
                  builder: (context, _) {
                    final t = AndroidInterpolators.fastOutSlowIn.transform(
                      _sweep.value,
                    );
                    return Stack(
                      children: <Widget>[
                        Positioned(
                          left: -40 + (width + 40) * t,
                          top: 0,
                          bottom: 0,
                          width: 40,
                          child: ColoredBox(color: scheme.primary),
                        ),
                      ],
                    );
                  },
                )
              : const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// A row with a label and Android's switch.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onChanged();
              }
            : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.38,
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  PhoneSwitch(value: value),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// SettingsLib Material 3 switch: a 52×28 track, thumb 20 dp on and 16 dp off.
class PhoneSwitch extends StatelessWidget {
  const PhoneSwitch({super.key, required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : androidDuration(200);
    final thumb = value ? 20.0 : 16.0;
    return AnimatedContainer(
      duration: duration,
      curve: AndroidInterpolators.standard,
      width: 52,
      height: 28,
      decoration: BoxDecoration(
        color: value ? scheme.primary : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: value ? scheme.primary : scheme.outline,
          width: 2,
        ),
      ),
      child: AnimatedAlign(
        duration: duration,
        curve: AndroidInterpolators.standard,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: value ? 2 : 4),
          child: AnimatedContainer(
            duration: duration,
            curve: AndroidInterpolators.standard,
            width: thumb,
            height: thumb,
            decoration: BoxDecoration(
              color: value ? scheme.onPrimary : scheme.outline,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

/// A network or device: icon, name and state, an optional trailing button.
/// [highlighted] is Android's connected pill.
class _ItemRow extends StatefulWidget {
  const _ItemRow({
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.highlighted = false,
    this.trailing,
    this.dimmed = false,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final bool highlighted;
  final bool dimmed;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  State<_ItemRow> createState() => _ItemRowState();
}

class _ItemRowState extends State<_ItemRow> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final foreground = widget.highlighted
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    final subtitle = widget.subtitle;
    var background = widget.highlighted
        ? scheme.primaryContainer
        : const Color(0x00000000);
    if (_pressed) {
      background = Color.alphaBlend(
        foreground.withValues(alpha: 0.10),
        background,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Semantics(
        button: widget.onTap != null,
        label: widget.title,
        value: subtitle,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null ? null : (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : androidDuration(150),
            constraints: const BoxConstraints(minHeight: _QsDialog.rowHeight),
            padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(_QsDialog.rowHeight / 2),
            ),
            child: Row(
              children: <Widget>[
                IconTheme(
                  data: IconThemeData(
                    color: widget.dimmed
                        ? foreground.withValues(alpha: 0.6)
                        : foreground,
                    size: _iconSize,
                  ),
                  child: widget.leading,
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: foreground, fontSize: 16),
                        ),
                        if (subtitle != null && subtitle.isNotEmpty)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: widget.highlighted
                                  ? foreground
                                  : scheme.onSurfaceVariant,
                              fontSize: 14,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (widget.trailing case final trailing?)
                  IconTheme(
                    data: IconThemeData(color: foreground, size: _iconSize),
                    child: trailing,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round 48 dp button with an icon, such as a row's settings gear.
class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox.square(dimension: 48, child: Icon(icon)),
    ),
  );
}

typedef QsDialogAction = ({String label, VoidCallback onTap});

/// One of a dialog's own buttons: Done, filled, or a bordered one.
class QsDialogButton extends StatelessWidget {
  const QsDialogButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.filled,
  });

  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: filled ? scheme.primary : null,
                border: filled ? null : Border.all(color: scheme.outline),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: filled ? scheme.onPrimary : scheme.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a dialog holds. Upright it is Android's: the title, the rows and
/// Done below each other. On its side there is little height and much
/// width: Done goes beside the title, and [side] beside [rows].
/// Makes a [QsDialogPage] a page of the desktop's panel: a back arrow and a
/// gear in its title row, and no Done.
class QsDetailScope extends InheritedWidget {
  const QsDetailScope({super.key, this.onSettings, required super.child});

  final VoidCallback? onSettings;

  static QsDetailScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QsDetailScope>();

  @override
  bool updateShouldNotify(QsDetailScope oldWidget) =>
      (oldWidget.onSettings == null) != (onSettings == null);
}

class QsDialogPage extends StatelessWidget {
  const QsDialogPage({
    super.key,
    required this.title,
    this.subtitle,
    this.busy,
    required this.onDone,
    this.actions = const [],
    required this.rows,
    this.side = const [],
    this.after = const [],
  });

  final String title;
  final String? subtitle;

  /// Whether the line under the title moves; null for no line.
  final bool? busy;
  final VoidCallback onDone;

  /// Bordered buttons before Done.
  final List<QsDialogAction> actions;
  final List<Widget> rows;
  final List<Widget> side;

  /// Upright under [side], else under [rows].
  final List<Widget> after;

  static bool wideIn(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width > size.height && size.height < 600;
  }

  @override
  Widget build(BuildContext context) {
    final wide = wideIn(context);
    final scheme = phoneSchemeOf(context);
    final subtitle = this.subtitle ?? '';
    final buttons = <Widget>[
      for (final action in actions)
        Flexible(
          child: QsDialogButton(
            label: action.label,
            onTap: action.onTap,
            filled: false,
          ),
        ),
      if (wide) const SizedBox(width: 8) else const Spacer(),
      QsDialogButton(
        label: context.l10n.quickSettingsDone,
        onTap: onDone,
        filled: true,
      ),
    ];
    Widget column(List<Widget> children) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    final body = Flexible(
      child: EdgeStretch(
        child: SingleChildScrollView(
          physics: stretchingScroll,
          child: RedrawnWhole(
            child: !wide
                ? column([...rows, ...side, ...after])
                : side.isEmpty
                ? column([...rows, ...after])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: column([...rows, ...after])),
                      Expanded(child: column(side)),
                    ],
                  ),
          ),
        ),
      ),
    );
    final style = TextStyle(
      color: scheme.onSurface,
      fontSize: wide ? 20 : 24,
      height: 1.3,
    );
    final small = TextStyle(
      color: scheme.onSurfaceVariant,
      fontSize: wide ? 13 : 14,
      height: 1.4,
    );
    if (wide) {
      return column([
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, style: style),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                  ],
                ),
              ),
              if (busy case final busy?)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _ScanBar(busy: busy),
                ),
              ...buttons,
            ],
          ),
        ),
        body,
        const SizedBox(height: 12),
      ]);
    }
    if (QsDetailScope.maybeOf(context) case final scope?) {
      Widget button(IconData icon, String label, VoidCallback onTap) =>
          Semantics(
            button: true,
            label: label,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: SizedBox.square(
                  dimension: 48,
                  child: Icon(icon, size: 22, color: scheme.onSurface),
                ),
              ),
            ),
          );
      return column([
        Row(
          children: [
            button(
              Icons.arrow_back_rounded,
              context.l10n.quickSettingsDone,
              onDone,
            ),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: style.copyWith(fontSize: 16),
              ),
            ),
            if (scope.onSettings case final open?)
              button(Icons.settings_rounded, title, open)
            else
              const SizedBox(width: 48),
          ],
        ),
        if (subtitle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: small.copyWith(fontSize: 12),
            ),
          ),
        body,
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(children: buttons.sublist(0, actions.length)),
          ),
      ]);
    }
    return column([
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
        child: Column(
          children: [
            Text(title, textAlign: TextAlign.center, style: style),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(subtitle, textAlign: TextAlign.center, style: small),
            ],
            if (busy case final busy?) ...[
              const SizedBox(height: 12),
              _ScanBar(busy: busy),
            ],
          ],
        ),
      ),
      body,
      Padding(
        padding: EdgeInsets.fromLTRB(16, busy == null ? 12 : 32, 16, 18),
        child: Row(children: buttons),
      ),
    ]);
  }
}

// Internet -------------------------------------------------------------------

/// EvolutionX's hotspot row icons (ic_internet_hotspot and
/// ic_internet_hotspot_disabled, Evolution-X frameworks_base, Apache 2.0).
const String _hotspotOnSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20"><path fill="#fff" d="M 10 8.7 C 8.9 8.7 8 9.6 8 10.7 C 8 11.8 8.9 12.7 10 12.7 C 11.1 12.7 12 11.8 12 10.7 C 12 9.6 11.1 8.7 10 8.7 Z M 16 10.7 C 16 7.39 13.31 4.7 10 4.7 C 6.69 4.7 4 7.39 4 10.7 C 4 12.92 5.21 14.85 7 15.89 L 8 14.15 C 6.81 13.45 6 12.18 6 10.7 C 6 8.49 7.79 6.7 10 6.7 C 12.21 6.7 14 8.49 14 10.7 C 14 12.18 13.19 13.45 12 14.15 L 13 15.89 C 14.79 14.85 16 12.92 16 10.7 Z M 10 0.7 C 4.48 0.7 0 5.18 0 10.7 C 0 14.4 2.01 17.620 4.99 19.35 L 5.99 17.62 C 3.61 16.23 2 13.66 2 10.7 C 2 6.28 5.58 2.7 10 2.7 C 14.42 2.7 18 6.28 18 10.7 C 18 13.66 16.39 16.23 14 17.62 L 15 19.35 C 17.99 17.62 20 14.4 20 10.7 C 20 5.18 15.52 0.7 10 0.7 Z"/></svg>';
const String _hotspotOffSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 21 21"><path fill="#fff" d="M 1.61 0.81 L 0.19 2.22 L 2.88 4.91 C 1.58 6.6 0.8 8.71 0.8 11 C 0.8 13.76 1.92 16.26 3.73 18.07 L 5.15 16.65 C 3.7 15.21 2.8 13.21 2.8 11 C 2.8 9.25 3.37 7.65 4.31 6.34 L 5.74 7.77 C 5.15 8.7 4.8 9.81 4.8 11 C 4.8 12.66 5.48 14.15 6.56 15.24 L 7.98 13.82 C 7.25 13.1 6.8 12.11 6.8 11 C 6.8 10.37 6.95 9.77 7.21 9.24 L 8.82 10.85 C 8.82 10.9 8.8 10.95 8.8 11 C 8.8 11.55 9.03 12.05 9.39 12.41 C 9.75 12.77 10.25 13 10.8 13 C 10.85 13 10.9 12.99 10.96 12.98 L 18.58 20.6 L 19.99 19.19 L 1.61 0.81 Z M 16.5 12.87 C 16.69 12.28 16.8 11.65 16.8 11 C 16.8 7.69 14.11 5 10.8 5 C 10.15 5 9.52 5.1 8.93 5.3 L 10.64 7.01 C 10.69 7 10.75 7 10.8 7 C 13.01 7 14.8 8.79 14.8 11 C 14.8 11.05 14.8 11.11 14.79 11.16 L 16.5 12.87 Z M 10.8 3 C 15.22 3 18.8 6.58 18.8 11 C 18.8 12.22 18.53 13.37 18.03 14.4 L 19.52 15.89 C 20.33 14.45 20.8 12.78 20.8 11 C 20.8 5.48 16.32 1 10.8 1 C 9.02 1 7.36 1.46 5.91 2.28 L 7.39 3.76 C 8.43 3.27 9.58 3 10.8 3 Z"/></svg>';

/// SystemUI's QS_HAS_TURNED_OFF_MOBILE_DATA: once mobile data was turned
/// off from the dialog, it is not asked again. In
/// `$XDG_STATE_HOME/larks/internet-dialog.json`.
abstract final class _MobileDataPrefs {
  static File? _file() {
    final env = Platform.environment;
    final home = env['HOME'];
    final base =
        env['XDG_STATE_HOME'] ?? (home == null ? null : '$home/.local/state');
    return base == null ? null : File('$base/larks/internet-dialog.json');
  }

  static bool hasTurnedOff() {
    try {
      final data = jsonDecode(_file()!.readAsStringSync());
      return data is Map && data['hasTurnedOffMobileData'] == true;
    } on Object {
      return false;
    }
  }

  static void setTurnedOff() {
    final file = _file();
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode({'hasTurnedOffMobileData': true}));
    } on FileSystemException {
      // Asked again next time.
    }
  }
}

/// Turns mobile data on or off; false when the modem refused.
Future<bool> _setMobileData(WidgetRef ref, bool on) async {
  try {
    await ref.read(mobileNetworkServiceProvider).setEnabled(on);
    return true;
  } on Object {
    return false;
  }
}

/// Android's AlertDialog for a quick-settings confirmation: title, message,
/// Cancel and the action, grown out of [origin].
void showQuickSettingsAlert(
  WidgetRef ref, {
  required String keyName,
  required Rect origin,
  required String title,
  required String message,
  required String action,
  required VoidCallback onAction,
}) {
  showQuickSettingsDialog(
    ref,
    keyName: keyName,
    debugLabel: title,
    origin: origin,
    builder: (close) => _AlertContent(
      title: title,
      message: message,
      action: action,
      onCancel: close.call,
      onAction: () {
        close();
        onAction();
      },
    ),
  );
}

class _AlertContent extends StatelessWidget {
  const _AlertContent({
    required this.title,
    required this.message,
    required this.action,
    required this.onCancel,
    required this.onAction,
  });

  final String title;
  final String message;
  final String action;
  final VoidCallback onCancel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    Widget button(String label, VoidCallback onTap) => Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: scheme.primary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 24,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 14,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              button(context.l10n.commonCancel, onCancel),
              const SizedBox(width: 8),
              button(action, onAction),
            ],
          ),
        ],
      ),
    );
  }
}

/// The mobile data tile's switch (MobileDataTileUserActionInteractor):
/// off at once, on after "Turn on mobile data?".
Future<void> toggleMobileDataFromTile(WidgetRef ref, Rect origin) async {
  final mobile = ref.read(mobileNetworkProvider).value;
  if (mobile == null || !mobile.canToggle) return;
  if (mobile.enabled) {
    await _setMobileData(ref, false);
    return;
  }
  final l10n = lookupAppLocalizations(PlatformDispatcher.instance.locale);
  showQuickSettingsAlert(
    ref,
    keyName: 'mobile-data-on',
    origin: origin,
    title: l10n.quickSettingsMobileDataOnTitle,
    message: l10n.quickSettingsMobileDataOnMessage,
    action: l10n.quickSettingsTurnOn,
    onAction: () => unawaited(_setMobileData(ref, true)),
  );
}

/// Android's Internet dialog (InternetDialogDelegateLegacy, with
/// EvolutionX's 5G and hotspot rows): mobile data, hotspot, the Wi-Fi
/// switch, nearby networks with the connected one first, and the way to
/// Phone Settings. The Wi-Fi tile opens it without the mobile row
/// ([canConfigMobileData] false: hotspot and Wi-Fi only, as on the owner's
/// phone), the mobile data tile with it (data switch and 5G).
class QuickSettingsInternetDialog extends ConsumerStatefulWidget {
  const QuickSettingsInternetDialog({
    super.key,
    required this.onClose,
    required this.onOpenSettings,
    required this.onOpenMobileSettings,
    required this.onOpenHotspotSettings,
    this.canConfigMobileData = false,
  });

  static const int _shown = 4;

  final VoidCallback onClose;

  /// Closes the shade and opens the Wi-Fi page in Phone Settings.
  final VoidCallback onOpenSettings;

  /// The mobile network page (a long press on the mobile row).
  final VoidCallback onOpenMobileSettings;

  /// The hotspot page (a tap on the hotspot row).
  final VoidCallback onOpenHotspotSettings;
  final bool canConfigMobileData;

  @override
  ConsumerState<QuickSettingsInternetDialog> createState() =>
      _QuickSettingsInternetDialogState();
}

class _QuickSettingsInternetDialogState
    extends ConsumerState<QuickSettingsInternetDialog> {
  final GlobalKey _mobileKey = GlobalKey();
  bool _mobileBusy = false;
  bool _fivegBusy = false;

  @override
  void initState() {
    super.initState();
    // Fresh results, as Android scans while the dialog is open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(networkConnectivityProvider);
      if (state.snapshot.wirelessEnabled && !state.scanning) {
        unawaited(ref.read(networkConnectivityProvider.notifier).scan());
      }
    });
  }

  void _activate(WifiNetwork network, NetworkConnectivityState state) {
    final controller = ref.read(networkConnectivityProvider.notifier);
    if (network.connected) {
      widget.onOpenSettings();
    } else if (!network.saved && network.security.requiresPassword) {
      // The password is asked for on the Wi-Fi page.
      widget.onOpenSettings();
    } else if (network.connectable) {
      unawaited(controller.connect(network));
    }
  }

  Rect _mobileRect() {
    final box = _mobileKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Rect.zero;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _switchMobile(MobileNetworkSnapshot mobile) async {
    if (_mobileBusy) return;
    final l10n = context.l10n;
    if (mobile.enabled && !_MobileDataPrefs.hasTurnedOff()) {
      // showTurnOffMobileDialog: the carrier's name while in service.
      final carrier = mobile.registered && mobile.operatorName.isNotEmpty
          ? mobile.operatorName
          : l10n.quickSettingsYourCarrier;
      showQuickSettingsAlert(
        ref,
        keyName: 'mobile-data-off',
        origin: _mobileRect(),
        title: l10n.quickSettingsMobileDataOffTitle,
        message: l10n.quickSettingsMobileDataOffMessage(carrier),
        action: l10n.quickSettingsTurnOff,
        onAction: () async {
          _MobileDataPrefs.setTurnedOff();
          await _runMobile(false);
        },
      );
      return;
    }
    await _runMobile(!mobile.enabled);
  }

  Future<void> _runMobile(bool on) async {
    if (mounted) setState(() => _mobileBusy = true);
    await _setMobileData(ref, on);
    if (mounted) setState(() => _mobileBusy = false);
  }

  Future<void> _switchFiveg(bool on) async {
    if (_fivegBusy) return;
    setState(() => _fivegBusy = true);
    try {
      await ref.read(mobileNetworkServiceProvider).setFiveg(on);
    } on Object {
      // The switch shows what dmail reports.
    } finally {
      if (mounted) setState(() => _fivegBusy = false);
    }
  }

  /// getSubtitleText.
  String? _subtitle(
    AppLocalizations l10n,
    NetworkConnectivityState state,
    MobileNetworkSnapshot? mobile,
    bool hasNetworks,
  ) {
    final snapshot = state.snapshot;
    if (!snapshot.wirelessEnabled) return l10n.quickSettingsWifiIsOff;
    if (hasNetworks) return l10n.quickSettingsWifiHint;
    if (state.scanning) return l10n.quickSettingsSearchingNetworks;
    final carrier =
        mobile != null &&
        mobile.simPresence == MobileSimPresence.present &&
        mobile.enabled &&
        mobile.registered &&
        !mobile.airplane;
    return carrier
        ? l10n.quickSettingsNoOtherNetworks
        : l10n.quickSettingsNoNetworks;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(networkConnectivityProvider);
    final mobile = ref.watch(mobileNetworkProvider).value;
    final airplane = ref.watch(airplaneModeProvider);
    final snapshot = state.snapshot;
    final controller = ref.read(networkConnectivityProvider.notifier);
    final radioEnabled =
        !state.initializing &&
        snapshot.serviceAvailable &&
        snapshot.wifiDeviceAvailable &&
        snapshot.wirelessHardwareEnabled &&
        snapshot.radioPermission != NetworkPermission.denied &&
        !state.radioChanging;
    final networks = snapshot.wirelessEnabled
        ? ([...snapshot.networks]..sort((a, b) {
                // Connected first, then saved, then by strength.
                int rank(WifiNetwork n) => n.connected
                    ? 0
                    : n.saved
                    ? 1
                    : 2;
                final byRank = rank(a).compareTo(rank(b));
                return byRank != 0 ? byRank : b.strength.compareTo(a.strength);
              }))
              .take(QuickSettingsInternetDialog._shown)
              .toList()
        : const <WifiNetwork>[];
    final hotspotShown =
        snapshot.serviceAvailable && snapshot.wifiDeviceAvailable;
    return QsDialogPage(
      title: l10n.quickSettingsInternet,
      subtitle: _subtitle(l10n, state, mobile, networks.isNotEmpty) ?? '',
      busy: state.scanning || state.radioChanging,
      onDone: widget.onClose,
      actions: <QsDialogAction>[
        if (airplane.on && airplane.available)
          (
            label: l10n.quickSettingsTurnOffAirplane,
            onTap: () =>
                unawaited(ref.read(airplaneModeProvider.notifier).setOn(false)),
          ),
      ],
      rows: <Widget>[
        if (widget.canConfigMobileData &&
            mobile != null &&
            mobile.simPresence == MobileSimPresence.present)
          KeyedSubtree(
            key: _mobileKey,
            child: _mobilePill(context, mobile, snapshot),
          ),
        if (hotspotShown) _hotspotPill(context, snapshot, controller),
        _SwitchRow(
          label: l10n.commonWifi,
          value: snapshot.wirelessEnabled,
          enabled: radioEnabled,
          onChanged: controller.toggleWireless,
        ),
      ],
      side: <Widget>[
        for (final network in networks) _wifiRow(context, network, state),
        if (snapshot.wirelessEnabled)
          _ItemRow(
            leading: const Icon(Icons.chevron_right_rounded),
            title: l10n.quickSettingsSeeAll,
            onTap: widget.onOpenSettings,
          ),
      ],
    );
  }

  Widget _mobilePill(
    BuildContext context,
    MobileNetworkSnapshot mobile,
    NetworkSnapshot wifi,
  ) {
    final l10n = context.l10n;
    // activeNetworkIsCellular: carrying data while no Wi-Fi network is.
    final active =
        mobile.connected &&
        !mobile.airplane &&
        !wifi.networks.any((n) => n.connected);
    final type = mobile.technology;
    final summary = !mobile.enabled
        ? l10n.quickSettingsMobileDataOff
        : active
        ? (type.isEmpty
              ? l10n.mobileConnected
              : l10n.quickSettingsMobileSummary(l10n.mobileConnected, type))
        : !mobile.registered
        ? l10n.quickSettingsMobileNoConnection
        : type;
    final bars = mobile.registered && !mobile.airplane
        ? (mobile.strength.clamp(0, 100) / 25).ceil()
        : 0;
    return _NetworkPill(
      highlighted: active,
      onLongPress: widget.onOpenMobileSettings,
      lines: <_PillLine>[
        _PillLine(
          leading: (color) => SignalBars(bars: bars, color: color, scale: 1.6),
          title: mobile.operatorName.isEmpty
              ? l10n.mobileData
              : mobile.operatorName,
          summaries: <String>[
            if (summary.isNotEmpty) summary,
            if (mobile.airplane) l10n.quickSettingsAirplane,
          ],
          minHeight: 72,
          switchValue: widget.canConfigMobileData ? mobile.enabled : null,
          switchEnabled: mobile.canToggle && !_mobileBusy,
          onSwitch: () => unawaited(_switchMobile(mobile)),
        ),
        if (mobile.fivegSupported)
          _PillLine(
            leading: (color) => SvgPicture.string(
              networkType5gArt.svg,
              height: 12,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            ),
            title: l10n.quickSettingsEnable5g,
            summaries: const <String>[],
            minHeight: 48,
            switchValue: widget.canConfigMobileData ? mobile.fiveg : null,
            switchEnabled: !_fivegBusy && !mobile.airplane,
            onSwitch: () => unawaited(_switchFiveg(!mobile.fiveg)),
          ),
      ],
    );
  }

  Widget _hotspotPill(
    BuildContext context,
    NetworkSnapshot snapshot,
    NetworkConnectivityController controller,
  ) {
    final l10n = context.l10n;
    final on = snapshot.hotspotActive;
    final summary = !on
        ? l10n.commonOff
        : snapshot.hotspotClientCount > 0
        ? l10n.quickSettingsHotspotConnected(snapshot.hotspotClientCount)
        : l10n.commonOn;
    return _NetworkPill(
      highlighted: false,
      onTap: widget.onOpenHotspotSettings,
      lines: <_PillLine>[
        _PillLine(
          leading: (color) => SvgPicture.string(
            on ? _hotspotOnSvg : _hotspotOffSvg,
            width: 20,
            height: 20,
            colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          ),
          title: l10n.quickSettingsHotspot,
          summaries: <String>[summary],
          minHeight: 72,
          switchValue: on,
          switchEnabled: true,
          onSwitch: () => unawaited(() async {
            if (!await controller.toggleHotspot()) {
              widget.onOpenHotspotSettings();
            }
          }()),
        ),
      ],
    );
  }

  Widget _wifiRow(
    BuildContext context,
    WifiNetwork network,
    NetworkConnectivityState state,
  ) {
    final l10n = context.l10n;
    final busy = state.busyNetworks.contains(network.identity);
    final status = busy
        ? l10n.commonConnecting
        : network.connected
        ? l10n.settingsConnected
        : network.saved
        ? l10n.quickSettingsSaved
        : null;
    return _ItemRow(
      leading: Icon(_wifiIcon(network.strength)),
      title: network.ssid,
      subtitle: status,
      highlighted: network.connected,
      dimmed: !network.connected,
      onTap: busy ? null : () => _activate(network, state),
      trailing: network.connected
          ? _IconAction(
              icon: Icons.settings_outlined,
              label: l10n.quickSettingsItemSettings(network.ssid),
              onTap: widget.onOpenSettings,
            )
          : network.security.requiresPassword
          ? const SizedBox.square(
              dimension: 48,
              child: Icon(Icons.lock_outline_rounded),
            )
          : null,
    );
  }

  static IconData _wifiIcon(int strength) => strength >= 75
      ? Icons.wifi_rounded
      : strength >= 50
      ? Icons.network_wifi_3_bar_rounded
      : strength >= 25
      ? Icons.network_wifi_2_bar_rounded
      : Icons.network_wifi_1_bar_rounded;
}

/// One line of an Internet dialog pill: icon, title, summaries and, when
/// [switchValue] is set, the divider and switch (internet_connectivity_dialog
/// mobile_network_sublayout / fiveg_layout / hotspot_layout).
class _PillLine {
  const _PillLine({
    required this.leading,
    required this.title,
    required this.summaries,
    required this.minHeight,
    required this.switchValue,
    required this.switchEnabled,
    required this.onSwitch,
  });

  final Widget Function(Color color) leading;
  final String title;
  final List<String> summaries;
  final double minHeight;
  final bool? switchValue;
  final bool switchEnabled;
  final VoidCallback onSwitch;
}

/// InternetDialog.Network: a pill, highlighted while it carries the
/// connection, holding one or more [_PillLine]s.
class _NetworkPill extends StatefulWidget {
  const _NetworkPill({
    required this.highlighted,
    required this.lines,
    this.onTap,
    this.onLongPress,
  });

  final bool highlighted;
  final List<_PillLine> lines;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<_NetworkPill> createState() => _NetworkPillState();
}

class _NetworkPillState extends State<_NetworkPill> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final foreground = widget.highlighted
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    var background = widget.highlighted
        ? scheme.primaryContainer
        : const Color(0x00000000);
    if (_pressed) {
      background = Color.alphaBlend(
        foreground.withValues(alpha: 0.10),
        background,
      );
    }
    final pressable = widget.onTap != null || widget.onLongPress != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: HoldDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: pressable ? (_) => _press(true) : null,
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : androidDuration(150),
          padding: const EdgeInsetsDirectional.only(start: 20, end: 16),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(_QsDialog.rowHeight / 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final line in widget.lines) _line(line, scheme, foreground),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(_PillLine line, ColorScheme scheme, Color foreground) {
    final value = line.switchValue;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: line.minHeight),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: _iconSize,
            height: 24,
            child: Center(child: line.leading(foreground)),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    line.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: foreground, fontSize: 16),
                  ),
                  for (final summary in line.summaries)
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.highlighted
                            ? foreground
                            : scheme.onSurfaceVariant,
                        fontSize: 14,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (value != null) ...<Widget>[
            Container(
              width: 1,
              height: 28,
              margin: const EdgeInsetsDirectional.only(start: 7, end: 16),
              color: foreground.withValues(alpha: 0.6),
            ),
            Semantics(
              toggled: value,
              enabled: line.switchEnabled,
              label: line.title,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: line.switchEnabled
                    ? () {
                        HapticFeedback.selectionClick();
                        line.onSwitch();
                      }
                    : null,
                child: Opacity(
                  opacity: line.switchEnabled ? 1 : 0.38,
                  child: SizedBox(
                    height: 48,
                    child: Center(child: PhoneSwitch(value: value)),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// Bluetooth ------------------------------------------------------------------

/// What a device is in Android's Bluetooth dialog (DeviceItemType), in its
/// display order.
enum _BtKind {
  /// Plays the phone's audio: highlighted; a tap disconnects it.
  activeMedia,

  /// Connected audio that is not playing: a tap makes it the output.
  availableMedia,

  /// Connected, not audio: a tap disconnects it.
  connected,

  /// Paired, not connected: a tap connects it.
  saved,
}

/// Android's Bluetooth dialog (BluetoothTileDialogDelegate,
/// bluetooth_tile_dialog.xml, with EvolutionX's centred subtitle): the
/// switch, the first three paired devices by DeviceItemInteractor's order,
/// "See all" past three, and "Pair new device" while Bluetooth is on.
class QuickSettingsBluetoothDialog extends ConsumerWidget {
  const QuickSettingsBluetoothDialog({
    super.key,
    required this.onClose,
    required this.onOpenSettings,
    required this.onOpenDevice,
  });

  /// DeviceItemInteractor.MAX_DEVICE_ITEM_ENTRY.
  static const int _shown = 3;

  final VoidCallback onClose;

  /// Closes the shade and opens the Bluetooth page in Phone Settings.
  final VoidCallback onOpenSettings;

  /// Opens the device's own page in Phone Settings (the gear), by its BlueZ
  /// object path.
  final ValueChanged<String> onOpenDevice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(bluetoothProvider);
    final audio = ref.watch(audioDevicesProvider);
    final controller = ref.read(bluetoothProvider.notifier);
    final usable =
        !state.initializing &&
        state.serviceAvailable &&
        state.available &&
        !state.powerChanging;
    final items = state.powered
        ? <(BluetoothDeviceInfo, _BtKind, AudioOutputDevice?)>[
            for (final device in state.devices)
              if (device.paired) _classify(device, audio),
          ]
        : const <(BluetoothDeviceInfo, _BtKind, AudioOutputDevice?)>[];
    // By kind; the order BlueZ lists them in stands in for Android's most
    // recently connected.
    final sorted = [
      for (final kind in _BtKind.values) ...items.where((i) => i.$2 == kind),
    ];
    return QsDialogPage(
      title: l10n.commonBluetooth,
      subtitle: l10n.quickSettingsBluetoothHint,
      busy: state.scanning || state.powerChanging,
      onDone: onClose,
      rows: <Widget>[
        _SwitchRow(
          label: l10n.quickSettingsUseBluetooth,
          value: state.powered,
          enabled: usable,
          onChanged: controller.togglePower,
        ),
      ],
      side: <Widget>[
        for (final (device, kind, sink) in sorted.take(_shown))
          _BluetoothDeviceRow(
            device: device,
            active: kind == _BtKind.activeMedia,
            busy: state.busyDevices.contains(device.objectPath),
            summary: _summary(
              l10n,
              device,
              kind,
              state.busyDevices.contains(device.objectPath),
            ),
            onTap: () {
              if (kind == _BtKind.availableMedia && sink != null) {
                ref.read(audioDevicesProvider.notifier).select(sink.name);
              } else {
                unawaited(controller.toggleConnection(device));
              }
            },
            onSettings: () => onOpenDevice(device.objectPath),
          ),
        if (sorted.length > _shown)
          _BluetoothActionRow(
            icon: Icons.arrow_forward_rounded,
            label: l10n.quickSettingsSeeAll,
            onTap: onOpenSettings,
          ),
      ],
      after: <Widget>[
        if (state.powered)
          _BluetoothActionRow(
            icon: Icons.add_rounded,
            label: l10n.quickSettingsPairNewDevice,
            onTap: onOpenSettings,
          ),
      ],
    );
  }

  /// PipeWire names a Bluetooth output `bluez_output.<address with _>.N`.
  static (BluetoothDeviceInfo, _BtKind, AudioOutputDevice?) _classify(
    BluetoothDeviceInfo device,
    AudioDevicesState audio,
  ) {
    if (!device.connected) return (device, _BtKind.saved, null);
    final prefix = 'bluez_output.${device.address.replaceAll(':', '_')}.';
    AudioOutputDevice? sink;
    for (final output in audio.devices) {
      if (output.name.startsWith(prefix) && output.available) sink = output;
    }
    if (sink == null) return (device, _BtKind.connected, null);
    return (
      device,
      sink.active ? _BtKind.activeMedia : _BtKind.availableMedia,
      sink,
    );
  }

  /// CachedBluetoothDevice.getConnectionSummary, then the dialog's
  /// "Connected" and "Saved" when it has none.
  static String _summary(
    AppLocalizations l10n,
    BluetoothDeviceInfo device,
    _BtKind kind,
    bool busy,
  ) {
    if (busy) {
      return device.connected
          ? l10n.quickSettingsBluetoothDisconnecting
          : l10n.commonConnecting;
    }
    final battery = device.battery;
    final level = battery == null ? null : '$battery%';
    return switch (kind) {
      _BtKind.activeMedia =>
        level == null
            ? l10n.quickSettingsBluetoothActive
            : l10n.quickSettingsBluetoothActiveBattery(level),
      _BtKind.availableMedia || _BtKind.connected =>
        level == null
            ? l10n.settingsConnected
            : l10n.quickSettingsBluetoothBattery(level),
      _BtKind.saved => l10n.quickSettingsSaved,
    };
  }
}

/// bluetooth_device_item.xml in the dialog: 72 dp, 16 dp from the sides,
/// the device's icon in its pastel circle, name and summary (14 sp, one
/// colour), and past 80% of the width a divider and the gear. The active
/// device sits on the "on" pill; a busy one on a faint one.
class _BluetoothDeviceRow extends StatefulWidget {
  const _BluetoothDeviceRow({
    required this.device,
    required this.active,
    required this.busy,
    required this.summary,
    required this.onTap,
    required this.onSettings,
  });

  final BluetoothDeviceInfo device;
  final bool active;
  final bool busy;
  final String summary;
  final VoidCallback onTap;
  final VoidCallback onSettings;

  @override
  State<_BluetoothDeviceRow> createState() => _BluetoothDeviceRowState();
}

class _BluetoothDeviceRowState extends State<_BluetoothDeviceRow> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final device = widget.device;
    final name = device.name.isEmpty ? device.address : device.name;
    final foreground = widget.active
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    var background = widget.active
        ? scheme.primaryContainer
        : widget.busy
        ? scheme.onSurface.withValues(alpha: 0.12)
        : const Color(0x00000000);
    if (_pressed) {
      background = Color.alphaBlend(
        foreground.withValues(alpha: 0.10),
        background,
      );
    }
    final color = btIconColorIndex(device.address);
    final text = TextStyle(color: foreground, fontSize: 14, height: 20 / 14);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Semantics(
        button: true,
        enabled: !widget.busy,
        label: name,
        value: widget.summary,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.busy ? null : (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: widget.busy ? null : widget.onTap,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : androidDuration(150),
            height: 72,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(36),
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                // The guideline at 80% of the row.
                final guide = box.maxWidth * 0.8;
                return Row(
                  children: <Widget>[
                    SizedBox(
                      width: guide,
                      child: Row(
                        children: <Widget>[
                          const SizedBox(width: 20),
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: btIconBackgrounds[color],
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: SvgPicture.string(
                              btIconFor(device.icon),
                              width: 24,
                              height: 24,
                              colorFilter: ColorFilter.mode(
                                btIconForegrounds[color],
                                BlendMode.srcIn,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 20,
                                end: 10,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text,
                                  ),
                                  Text(
                                    widget.summary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(width: 1, height: 38, color: foreground),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: l10n.quickSettingsItemSettings(name),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onSettings,
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(
                                end: 24,
                              ),
                              child: Icon(
                                Icons.settings_outlined,
                                size: 24,
                                color: foreground,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The dialog's "See all" and "Pair new device" buttons: 64 dp, the icon
/// 26 dp in and 26 dp before the label (14 sp).
class _BluetoothActionRow extends StatefulWidget {
  const _BluetoothActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_BluetoothActionRow> createState() => _BluetoothActionRowState();
}

class _BluetoothActionRowState extends State<_BluetoothActionRow> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Semantics(
        button: true,
        label: widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: widget.onTap,
          child: Container(
            height: 64,
            padding: const EdgeInsetsDirectional.only(start: 26),
            decoration: BoxDecoration(
              color: _pressed
                  ? scheme.onSurface.withValues(alpha: 0.10)
                  : const Color(0x00000000),
              borderRadius: BorderRadius.circular(32),
            ),
            child: Row(
              children: <Widget>[
                Icon(widget.icon, size: 24, color: scheme.onSurface),
                const SizedBox(width: 26),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onSurface, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// VPN ------------------------------------------------------------------------

/// EvolutionX's VpnTile with several VPNs: an AlertDialog "Connect to
/// VPN" listing them (select_dialog_item_material rows: 48 dp, 24 dp in,
/// 16 sp) and Cancel; a pick connects that VPN.
class QuickSettingsVpnConnectDialog extends StatelessWidget {
  const QuickSettingsVpnConnectDialog({
    super.key,
    required this.profiles,
    required this.onPick,
    required this.onCancel,
  });

  final List<VpnProfile> profiles;
  final ValueChanged<VpnProfile> onPick;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              l10n.quickSettingsVpnConnectTitle,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 24,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final profile in profiles)
                    _VpnItem(
                      label: profile.name,
                      scheme: scheme,
                      onTap: () => onPick(profile),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onCancel,
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    child: Text(
                      l10n.commonCancel,
                      style: TextStyle(
                        color: scheme.primary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VpnItem extends StatefulWidget {
  const _VpnItem({
    required this.label,
    required this.scheme,
    required this.onTap,
  });

  final String label;
  final ColorScheme scheme;
  final VoidCallback onTap;

  @override
  State<_VpnItem> createState() => _VpnItemState();
}

class _VpnItemState extends State<_VpnItem> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _press(true),
      onTapUp: (_) => _press(false),
      onTapCancel: () => _press(false),
      onTap: widget.onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        alignment: AlignmentDirectional.centerStart,
        color: _pressed
            ? widget.scheme.onSurface.withValues(alpha: 0.10)
            : null,
        child: Text(
          widget.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: widget.scheme.onSurface, fontSize: 16),
        ),
      ),
    ),
  );
}

// Active apps ----------------------------------------------------------------

/// Android's task manager dialog: the apps that are active, how long, and a
/// Stop button for those the user may stop. A stopped app stays, marked so,
/// until the dialog closes.
class QuickSettingsActiveAppsDialog extends ConsumerStatefulWidget {
  const QuickSettingsActiveAppsDialog({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<QuickSettingsActiveAppsDialog> createState() =>
      _QuickSettingsActiveAppsDialogState();
}

class _QuickSettingsActiveAppsDialogState
    extends ConsumerState<QuickSettingsActiveAppsDialog> {
  final Map<String, ActiveApp> _stopped = <String, ActiveApp>{};

  String _since(BuildContext context, DateTime since) {
    final l10n = context.l10n;
    final time = DateTime.now().difference(since);
    if (time.inMinutes < 1) return l10n.notificationTimeNow;
    if (time.inHours < 1) return l10n.notificationTimeMinutes(time.inMinutes);
    if (time.inDays < 1) return l10n.notificationTimeHours(time.inHours);
    return l10n.notificationTimeDays(time.inDays);
  }

  void _stop(ActiveApp app) {
    setState(() => _stopped[app.package] = app);
    unawaited(ref.read(activeAppsServiceProvider).stop(app.package));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final active = ref.watch(activeAppsProvider).value ?? const <ActiveApp>[];
    final listed = <String, ActiveApp>{
      ..._stopped,
      for (final app in active) app.package: app,
    };
    final apps = listed.values.toList()
      ..sort((a, b) => b.since.compareTo(a.since));
    final rows = <Widget>[
      for (final app in apps)
        _ItemRow(
          leading: SizedBox.square(
            dimension: 28,
            child: _ActiveAppIcon(app: app),
          ),
          title: app.label,
          subtitle: _since(context, app.since),
          onTap: null,
          trailing: !app.stoppable
              ? null
              : _TextAction(
                  label: _stopped.containsKey(app.package)
                      ? l10n.activeAppsStopped
                      : l10n.activeAppsStop,
                  color: scheme.primary,
                  onTap: _stopped.containsKey(app.package)
                      ? null
                      : () => _stop(app),
                ),
        ),
    ];
    final half = (rows.length + 1) ~/ 2;
    return QsDialogPage(
      title: l10n.activeAppsTitle,
      subtitle: l10n.activeAppsMessage,
      busy: false,
      onDone: widget.onClose,
      rows: rows.sublist(0, half),
      side: rows.sublist(half),
    );
  }
}

class _ActiveAppIcon extends ConsumerWidget {
  const _ActiveAppIcon({required this.app});

  final ActiveApp app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = ref.watch(
      notificationIconPathProvider(
        NotificationIconRequest(
          appIcon: '',
          desktopEntry: app.desktopEntry,
          appName: app.label,
        ),
      ),
    );
    return AppIconImage(iconPath: path.value);
  }
}

/// A row's text button.
class _TextAction extends StatelessWidget {
  const _TextAction({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 64, minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                color: onTap == null ? color.withValues(alpha: 0.38) : color,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
