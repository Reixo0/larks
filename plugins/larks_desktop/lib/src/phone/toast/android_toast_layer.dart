import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/theme.dart';

import '../../core/android_text_scaler.dart';
import '../../core/motion/android_motion.dart';
import '../../core/state/reference_shell_controller.dart';
import '../../core/state/reference_shell_metrics.dart';
import '../theme/phone_scheme.dart';

/// The toasts of Android's apps, over the apps and home and under the lock
/// screen and the shade: SystemUI's text_toast with ToastDefaultAnimation,
/// in EvolutionX's colours, which follow the theme (Google's are light on
/// either). The Larks apps draw theirs alike (larks-look-gpui's toast.rs).
class AndroidToastLayer extends ConsumerStatefulWidget {
  const AndroidToastLayer({super.key});

  @override
  ConsumerState<AndroidToastLayer> createState() => _AndroidToastLayerState();
}

class _AndroidToastLayerState extends ConsumerState<AndroidToastLayer>
    with TickerProviderStateMixin {
  static const double _in = 333;
  static const double _out = 250;
  static const double _small = 0.9;

  late final AnimationController _arriving = AnimationController(
    vsync: this,
    duration: androidDuration(_in),
  );
  late final AnimationController _leaving = AnimationController(
    vsync: this,
    duration: androidDuration(_out),
  );
  late final Listenable _motion = Listenable.merge([_arriving, _leaving]);

  static final Curve _grow = AndroidPathCurve.cubic(0, 0, 0, 1);
  static final Curve _shrink = AndroidPathCurve.cubic(0.3, 0, 1, 1);

  StreamSubscription<AndroidToast?>? _toasts;
  AndroidToast? _toast;
  ui.Image? _icon;

  /// Counts the toasts shown, so only the last one's leaving ends it, and the
  /// changes asked for, so an icon decoded late shows nothing outdated.
  int _shown = 0;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    final service = ref.read(androidToastServiceProvider);
    _toasts = service.changes.listen(_changed);
    service.start();
  }

  @override
  void dispose() {
    unawaited(_toasts?.cancel());
    _arriving.dispose();
    _leaving.dispose();
    _icon?.dispose();
    super.dispose();
  }

  void _changed(AndroidToast? toast) {
    final asked = ++_asked;
    if (toast == null) {
      if (_toast == null || _leaving.isAnimating) return;
      final leaving = _shown;
      _leaving.duration = androidDuration(_out);
      _leaving.forward(from: 0).whenComplete(() {
        if (mounted && leaving == _shown) _put(null, null);
      });
      return;
    }
    if (toast.iconSide == 0) {
      _show(toast, null);
      return;
    }
    ui.decodeImageFromPixels(
      toast.icon,
      toast.iconSide,
      toast.iconSide,
      ui.PixelFormat.rgba8888,
      (icon) {
        if (mounted && asked == _asked) {
          _show(toast, icon);
        } else {
          icon.dispose();
        }
      },
    );
  }

  void _show(AndroidToast toast, ui.Image? icon) {
    _shown++;
    _leaving
      ..stop()
      ..value = 0;
    _put(toast, icon);
    _arriving.duration = androidDuration(_in);
    _arriving.forward(from: 0);
  }

  void _put(AndroidToast? toast, ui.Image? icon) {
    final old = _icon;
    setState(() {
      _toast = toast;
      _icon = icon;
    });
    old?.dispose();
  }

  /// How far along [milliseconds] of an animation is from [delay] on, for
  /// [length].
  static double _along(double milliseconds, double delay, double length) =>
      ((milliseconds - delay) / length).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final toast = _toast;
    if (toast == null) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final dp = androidDp(size.shortestSide);
    final keyboard =
        ReferenceShellMetrics.edgePanelHeight(size) *
        ref
            .watch(
              referenceShellProvider.select((s) => s.edgePanelDragProgress),
            )
            .clamp(0.0, 1.0);
    // toast_y_offset, half of it in landscape.
    final offset = (size.width > size.height ? 24 : 48) * dp;
    final scheme = phoneSchemeOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    final icon = _icon;
    return IgnorePointer(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16 * dp,
          0,
          16 * dp,
          math.max(offset, keyboard > 0 ? keyboard + 16 * dp : 0),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: AnimatedBuilder(
            animation: _motion,
            builder: (context, _) {
              final double scale, pill, content;
              if (_leaving.value > 0) {
                final at = _leaving.value * _out;
                scale = 1 - (1 - _small) * _shrink.transform(_leaving.value);
                pill = 1 - _along(at, 150, 100);
                content = 1 - _along(at, 0, 166);
              } else {
                final at = _arriving.value * _in;
                scale =
                    _small + (1 - _small) * _grow.transform(_arriving.value);
                pill = _along(at, 0, 66);
                content = _along(at, 50, 283);
              }
              final color = scheme.onSurface.withValues(alpha: content);
              // Colours fade rather than layers: nothing here overlaps.
              return Transform.scale(
                scale: scale,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.toast.withValues(alpha: pill),
                    borderRadius: BorderRadius.circular(28 * dp),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF000000)
                            .withValues(alpha: 0.2 * pill),
                        blurRadius: 4 * dp,
                        offset: Offset(0, 1.5 * dp),
                      ),
                    ],
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 320 * dp),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16 * dp),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null)
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                0,
                                10 * dp,
                                10 * dp,
                                10 * dp,
                              ),
                              child: RawImage(
                                image: icon,
                                width: 24 * dp,
                                height: 24 * dp,
                                filterQuality: FilterQuality.medium,
                                opacity: AlwaysStoppedAnimation(content),
                              ),
                            ),
                          Flexible(
                            child: Padding(
                              // Two lines come to Android's 59.5 dp with
                              // this over and under them.
                              padding: EdgeInsets.symmetric(
                                vertical: 13.4 * dp,
                              ),
                              child: Text(
                                toast.text,
                                maxLines: toast.lines == 0 ? null : toast.lines,
                                overflow: toast.lines == 0
                                    ? TextOverflow.clip
                                    : TextOverflow.ellipsis,
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  inherit: false,
                                  color: color,
                                  fontFamily: ShellText.clockFontFamily,
                                  fontSize: scaler.scale(14) * dp,
                                  height: 1.17,
                                  leadingDistribution:
                                      TextLeadingDistribution.even,
                                  // variable-body-medium.
                                  fontVariations: const [
                                    FontVariation('wght', 400),
                                    FontVariation('opsz', 14),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
