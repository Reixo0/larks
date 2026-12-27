import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/tokens.dart';

import '../../core/motion/android_motion.dart';
import '../../core/state/reference_shell_metrics.dart';
import '../gestures/back_gesture_layer.dart';
import '../shade/quick_settings_panel.dart' show PixelShadeViewport;
import '../theme/phone_scheme.dart';
import 'crop_frame.dart';
import 'mobile_screenshot_flash.dart' show screenshotEditIcon, screenshotShareIcon;

final cropHandoverProvider = Provider<CropHandover>((_) => CropHandover());

/// The phone's partial screenshot. EvolutionX has no screen of its own for
/// it: it opens the taken picture in SystemUI's LongScreenshotActivity, where
/// a frame with a handle on every edge crops it (long_screenshot.xml,
/// CropView), without the magnifier.
class ScreenshotCropPage extends ConsumerStatefulWidget {
  const ScreenshotCropPage({required this.session, super.key});

  final ScreenshotSelectionSession session;

  @override
  ConsumerState<ScreenshotCropPage> createState() => _ScreenshotCropPageState();
}

class _ScreenshotCropPageState extends ConsumerState<ScreenshotCropPage>
    with TickerProviderStateMixin {
  final _focus = FocusNode(debugLabel: 'screenshot-crop');

  /// The page over what was there.
  late final _page = AnimationController(
    vsync: this,
    duration: androidDuration(200),
  );
  late final _picture = AnimationController(
    vsync: this,
    duration: androidDuration(300),
  );
  late final _handles = AnimationController(
    vsync: this,
    duration: androidDuration(750),
  );

  CropFrame _frame = CropFrame.full;
  int? _pointer;
  CropGrip? _grip;
  Offset _from = Offset.zero;
  CropFrame _start = CropFrame.full;
  bool _leaving = false;

  /// The size the picture was frozen at, which its region counts in.
  Size? _screen;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  Future<void> _open() async {
    try {
      await _page.forward().orCancel;
      unawaited(_picture.forward());
      unawaited(_handles.forward());
    } on TickerCanceled {
      // The page went away first.
    }
  }

  @override
  void dispose() {
    _page.dispose();
    _picture.dispose();
    _handles.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _leave(void Function(int requestId) then) async {
    if (_leaving) return;
    setState(() => _leaving = true);
    _grip = null;
    _focus.unfocus();
    try {
      await _page.reverse().orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;
    // The texture's layer goes before larksd unregisters the texture.
    final requestId = widget.session.requestId;
    ref.read(screenshotSelectionProvider.notifier).finishLocally(requestId);
    then(requestId);
  }

  void _cancel() {
    final bridge = ref.read(larksBridgeProvider);
    unawaited(_leave(bridge.cancelScreenshot));
  }

  void _finish(CropPurpose purpose, Rect picture) {
    final screen = _screen;
    if (screen == null || _leaving) return;
    Haptic.click.play();
    final frame = _frame;
    final bridge = ref.read(larksBridgeProvider);
    final handover = ref.read(cropHandoverProvider);
    final place = _within(frame, picture);
    unawaited(
      _leave((requestId) {
        handover.leave(
          purpose,
          DateTime.now(),
          place: (place.left, place.top, place.width, place.height),
        );
        if (!bridge.finishScreenshotRegion(
          requestId,
          _within(frame, Offset.zero & screen),
        )) {
          handover.take(DateTime.now());
          bridge.cancelScreenshot(requestId);
        }
      }),
    );
  }

  static Rect _within(CropFrame frame, Rect picture) => Rect.fromLTRB(
    picture.left + frame.left * picture.width,
    picture.top + frame.top * picture.height,
    picture.left + frame.right * picture.width,
    picture.top + frame.bottom * picture.height,
  );

  void _down(PointerDownEvent event, Rect picture, double dp) {
    if (_leaving || _pointer != null) return;
    final at = (event.localPosition - picture.topLeft) / dp;
    final grip = _frame.gripAt(
      at.dx,
      at.dy,
      picture.width / dp,
      picture.height / dp,
    );
    if (grip == null) return;
    _pointer = event.pointer;
    _grip = grip;
    _from = event.localPosition;
    _start = _frame;
  }

  void _move(PointerMoveEvent event, Rect picture, double dp) {
    final grip = _grip;
    if (grip == null || event.pointer != _pointer) return;
    final by = (event.localPosition - _from) / dp;
    final frame = _start.moved(
      grip,
      by.dx,
      by.dy,
      picture.width / dp,
      picture.height / dp,
    );
    if (frame != _frame) setState(() => _frame = frame);
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _grip = null;
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape &&
        event.logicalKey != LogicalKeyboardKey.goBack) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _cancel();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final sharing = ref.watch(larksdroidRunningProvider).value ?? false;
    return ShellInputRegion(
      debugLabel: 'screenshot crop',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      compositorPolicy: ShellCompositorPolicy.exclusive,
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _key,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final screen = _screen ??= size;
            final dp = PixelShadeViewport.scaleFor(size);
            final insets = ReferenceShellMetrics.appInsets(size);
            // The buttons' row, then the picture: 48 dp free at its sides,
            // 8 above and 42 below.
            final row = insets.top + 4 * dp;
            final room = Rect.fromLTRB(
              48 * dp,
              row + 56 * dp,
              size.width - 48 * dp,
              size.height - insets.bottom - 42 * dp,
            );
            final fit = math.min(
              room.width / screen.width,
              room.height / screen.height,
            );
            final picture = Rect.fromCenter(
              center: room.center,
              width: math.max(1, screen.width * fit),
              height: math.max(1, screen.height * fit),
            );
            return FadeTransition(
              opacity: _page,
              child: ColoredBox(
                color: scheme.surfaceContainer,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (event) => _down(event, picture, dp),
                      onPointerMove: (event) => _move(event, picture, dp),
                      onPointerUp: _up,
                      onPointerCancel: _up,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fromRect(
                            rect: picture,
                            child: FadeTransition(
                              opacity: _picture,
                              child: ExcludeSemantics(
                                child: Texture(
                                  textureId: widget.session.textureId!,
                                  freeze: true,
                                  filterQuality: FilterQuality.medium,
                                ),
                              ),
                            ),
                          ),
                          RepaintBoundary(
                            child: CustomPaint(
                              painter: _FramePainter(
                                picture: picture,
                                frame: _within(_frame, picture),
                                shade: scheme.surfaceContainer.withAlpha(128),
                                handle: scheme.secondary,
                                dp: dp,
                                entrance: _handles,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 8 * dp,
                      top: row,
                      child: Row(
                        children: [
                          _TextButton(
                            label: context.l10n.gamePadSave,
                            fill: scheme.primary,
                            ink: scheme.onPrimary,
                            dp: dp,
                            onTap: () => _finish(CropPurpose.save, picture),
                          ),
                          SizedBox(width: 6 * dp),
                          _TextButton(
                            label: context.l10n.commonCancel,
                            outline: scheme.primary,
                            ink: scheme.onSurface,
                            dp: dp,
                            onTap: _cancel,
                          ),
                        ],
                      ),
                    ),
                    if (sharing)
                      Positioned(
                        right: 8 * dp,
                        top: row,
                        child: _IconButton(
                          icon: screenshotShareIcon,
                          label: context.l10n.clipboardShare,
                          size: 48,
                          padding: 12,
                          ink: scheme.onSurface,
                          dp: dp,
                          onTap: () => _finish(CropPurpose.share, picture),
                        ),
                      ),
                    Positioned(
                      right: 16 * dp,
                      bottom: insets.bottom + 16 * dp,
                      child: _IconButton(
                        icon: screenshotEditIcon,
                        label: context.l10n.powerMenuEdit,
                        size: 56,
                        padding: 16,
                        radius: 16,
                        fill: scheme.secondaryFixedDim,
                        ink: scheme.onSecondaryFixed,
                        dp: dp,
                        onTap: () => _finish(CropPurpose.edit, picture),
                      ),
                    ),
                    // Going home leaves the page, as it would any app.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: insets.bottom,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragEnd: (drag) {
                          if ((drag.primaryVelocity ?? 0) < 0) _cancel();
                        },
                      ),
                    ),
                    MobileBackGestureLayer(onBack: _cancel),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// CropView's shades and handles.
class _FramePainter extends CustomPainter {
  _FramePainter({
    required this.picture,
    required this.frame,
    required this.shade,
    required this.handle,
    required this.dp,
    required this.entrance,
  }) : super(repaint: entrance);

  final Rect picture;
  final Rect frame;
  final Color shade;
  final Color handle;
  final double dp;
  final Animation<double> entrance;

  @override
  void paint(Canvas canvas, Size size) {
    final shades = Paint()..color = shade;
    for (final rect in [
      Rect.fromLTRB(picture.left, picture.top, picture.right, frame.top),
      Rect.fromLTRB(picture.left, frame.bottom, picture.right, picture.bottom),
      Rect.fromLTRB(picture.left, frame.top, frame.left, frame.bottom),
      Rect.fromLTRB(frame.right, frame.top, picture.right, frame.bottom),
    ]) {
      if (!rect.isEmpty) canvas.drawRect(rect, shades);
    }
    final shown = AndroidInterpolators.fastOutSlowIn.transform(entrance.value);
    if (shown <= 0) return;
    final ink = Paint()
      ..color = handle.withValues(alpha: handle.a * shown)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3 * dp;
    final lines = Path()..addRect(frame);
    canvas.drawPath(
      lines,
      Paint()
        ..color = ink.color
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3 * dp,
    );
    // Half a disc on each edge, outward.
    for (final (at, turn) in [
      (frame.topCenter, math.pi),
      (frame.bottomCenter, 0.0),
      (frame.centerLeft, math.pi / 2),
      (frame.centerRight, -math.pi / 2),
    ]) {
      canvas.drawArc(
        Rect.fromCircle(center: at, radius: 8 * dp),
        turn,
        math.pi,
        true,
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.picture != picture ||
      old.frame != frame ||
      old.shade != shade ||
      old.handle != handle ||
      old.dp != dp;
}

/// Darkens while a finger is on it.
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.label,
    required this.onTap,
    required this.builder,
  });

  final String label;
  final VoidCallback onTap;
  final Widget Function(bool pressed) builder;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _pressed = false;

  void _set(bool pressed) => setState(() => _pressed = pressed);

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    excludeSemantics: true,
    onTap: widget.onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: widget.builder(_pressed),
    ),
  );
}

/// overlay_button_background and overlay_button_outline: 40 dp high in a
/// 48 dp row.
class _TextButton extends StatelessWidget {
  const _TextButton({
    required this.label,
    required this.ink,
    required this.dp,
    required this.onTap,
    this.fill,
    this.outline,
  });

  final String label;
  final Color? fill;
  final Color? outline;
  final Color ink;
  final double dp;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Pressable(
    label: label,
    onTap: onTap,
    builder: (pressed) => Container(
      margin: EdgeInsets.symmetric(vertical: 4 * dp),
      constraints: BoxConstraints(minWidth: 88 * dp),
      height: 40 * dp,
      padding: EdgeInsets.symmetric(horizontal: 16 * dp),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(20 * dp),
        border: switch (outline) {
          final color? => Border.all(color: color, width: dp),
          null => null,
        },
      ),
      foregroundDecoration: BoxDecoration(
        color: ink.withValues(alpha: pressed ? 0.12 : 0),
        borderRadius: BorderRadius.circular(20 * dp),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: ShellText.base.copyWith(
          fontSize: 14 * dp,
          fontWeight: FontWeight.w500,
          color: ink,
        ),
      ),
    ),
  );
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.padding,
    required this.ink,
    required this.dp,
    required this.onTap,
    this.fill,
    this.radius,
  });

  final String icon;
  final String label;
  final double size;
  final double padding;
  final double? radius;
  final Color? fill;
  final Color ink;
  final double dp;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular((radius ?? size / 2) * dp);
    return _Pressable(
      label: label,
      onTap: onTap,
      builder: (pressed) => Container(
        width: size * dp,
        height: size * dp,
        padding: EdgeInsets.all(padding * dp),
        decoration: BoxDecoration(color: fill, borderRadius: corners),
        foregroundDecoration: BoxDecoration(
          color: ink.withValues(alpha: pressed ? 0.12 : 0),
          borderRadius: corners,
        ),
        child: SvgPicture.string(
          icon,
          colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
        ),
      ),
    );
  }
}
