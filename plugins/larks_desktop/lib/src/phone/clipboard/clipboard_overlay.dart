import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:larks_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/input.dart'
    show ShellInputRegion, ShellKeyboardPolicy, ShellPointerPolicy;
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';

import '../../core/motion/android_motion.dart';
import '../../core/state/clipboard_tray.dart'
    show ClipboardDataKey, clipboardEntryDataProvider;
import '../../core/state/reference_shell_controller.dart';
import '../../core/state/reference_shell_metrics.dart';
import '../gestures/overlay_back.dart';
import '../shade/quick_settings_panel.dart' show PixelShadeViewport;
import '../theme/phone_scheme.dart';

/// The copied text the clipboard editor shows; null while it is closed.
final clipboardEditorProvider =
    NotifierProvider<ClipboardEditor, ClipboardHistoryEntry?>(
      ClipboardEditor.new,
    );

class ClipboardEditor extends Notifier<ClipboardHistoryEntry?> {
  @override
  ClipboardHistoryEntry? build() => null;

  void open(ClipboardHistoryEntry entry) => state = entry;

  void close() => state = null;
}

/// Android's clipboard overlay (SystemUI ClipboardOverlayController, the same
/// in the owner's EvolutionX build): each new copy shows an 80 dp preview in
/// the bottom-left corner for 6 s. Text previews on the secondary colour;
/// a tap opens the editor. With the keyboard up it shows only a small paste
/// pill above the keys; a tap expands it. A sideways swipe, a touch outside,
/// a screenshot, the shade or going home dismisses it.
///
/// Text copies get the Share chip, which opens Android's own share sheet
/// through LarksDroid (`larksdroidctl share`).
///
/// Not here: Share for images (needs a content URI inside Android), the image
/// editor (Markup), remote copy and the sensitive-content mask (Larks's
/// clipboard carries no EXTRA_IS_SENSITIVE).
class ClipboardOverlay extends ConsumerStatefulWidget {
  const ClipboardOverlay({super.key});

  @override
  ConsumerState<ClipboardOverlay> createState() => _ClipboardOverlayState();
}

class _ClipboardOverlayState extends ConsumerState<ClipboardOverlay>
    with TickerProviderStateMixin {
  /// ClipboardOverlayController.CLIPBOARD_DEFAULT_TIMEOUT_MILLIS.
  static const _timeout = Duration(milliseconds: 6000);

  /// getEnterAnimation: root alpha 66 ms, preview scale 0.9 -> 1 over
  /// 333 ms (standardDecelerate), content alpha 283 ms from 66 ms.
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: androidDuration(349),
  );

  /// getExitAnimation: content alpha 166 ms, scale 1 -> 0.9 over 250 ms
  /// (standardAccelerate); the root fades over 100 ms starting at 166 ms.
  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: androidDuration(266),
  );

  /// DraggableConstraintLayout's swipe: dismissal or return.
  late final AnimationController _swipe = AnimationController(vsync: this);

  /// The minimized pill's 66 ms fade when it expands.
  late final AnimationController _unminimize = AnimationController(
    vsync: this,
    duration: androidDuration(66),
  );

  final ValueNotifier<double> _dx = ValueNotifier<double>(0);
  late final Listenable _motion = Listenable.merge([
    _enter,
    _exit,
    _swipe,
    _dx,
  ]);

  final DateTime _started = DateTime.now();
  StreamSubscription<LarksShellActionEvent>? _shellActions;
  Timer? _timer;

  ClipboardHistoryEntry? _entry;
  int? _knownId;
  DateTime? _knownAt;
  bool _shown = false;
  bool _minimized = false;

  /// The keyboard's state at the last build, to see it come up.
  bool _keyboardUp = false;
  bool _exiting = false;

  double _swipeFrom = 0;
  double _swipeTo = 0;
  double _directionX = 0;
  bool _dismissing = false;

  /// Touches that began on the overlay.
  final Set<int> _onOverlay = {};
  double _chipRight = 0;

  @override
  void initState() {
    super.initState();
    _shellActions = ref.read(larksBridgeProvider).shellActions.listen((event) {
      switch (event.action) {
        // FLAG_WATCH_OUTSIDE_TOUCH via ClipboardInputEventReceiver.
        case LarksShellAction.clientPointerPressed:
          _finish();
        // SCREENSHOT_ACTION.
        case LarksShellAction.screenshotCaptured:
          _finish();
        default:
          break;
      }
    });
    GestureBinding.instance.pointerRouter.addGlobalRoute(_globalPointer);
    _swipe.addListener(_swipeTick);
    _swipe.addStatusListener((status) {
      if (status != AnimationStatus.completed) return;
      if (_dismissing) {
        _hideImmediate();
      } else {
        _dx.value = 0;
      }
    });
    _exit.addStatusListener((status) {
      if (status == AnimationStatus.completed && _exiting) _hideImmediate();
    });
    // The enter animation's end: minimized with the keyboard gone, it
    // expands (animateFromMinimized).
    _enter.addStatusListener((status) {
      if (status != AnimationStatus.completed || !_minimized) return;
      if (ref.read(referenceShellProvider).edgePanelDragProgress > 0) return;
      if (!_unminimize.isAnimating) _unminimize.forward(from: 0);
    });
    _unminimize.addStatusListener((status) {
      if (status != AnimationStatus.completed) return;
      setState(() => _minimized = false);
      _unminimize.reset();
    });
  }

  @override
  void dispose() {
    unawaited(_shellActions?.cancel());
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_globalPointer);
    _timer?.cancel();
    _enter.dispose();
    _exit.dispose();
    _swipe.dispose();
    _unminimize.dispose();
    _dx.dispose();
    super.dispose();
  }

  /// ClipboardListener.onPrimaryClipChanged: the newest capture, once.
  void _clipboardChanged(ClipboardHistoryViewState next) {
    ClipboardHistoryEntry? entry;
    for (final candidate in next.entries) {
      if (entry == null || candidate.capturedAt.isAfter(entry.capturedAt)) {
        entry = candidate;
      }
    }
    if (entry == null) return;
    final known = _knownId;
    final knownAt = _knownAt;
    _knownId = entry.id;
    _knownAt = entry.capturedAt;
    if (entry.capturedAt.isBefore(_started) ||
        (entry.id == known && entry.capturedAt == knownAt)) {
      return;
    }
    // The screenshot shelf's own Copy: the shelf already answers it.
    if (entry.sourceTitle == 'Larks screenshot') return;
    final shell = ref.read(referenceShellProvider);
    // The device is locked: no intents before unlock.
    if (shell.locked || shell.lockLayerVisible) return;
    _show(entry);
  }

  void _show(ClipboardHistoryEntry entry) {
    _timer?.cancel();
    _exit.reset();
    _swipe.stop();
    _unminimize.reset();
    final keyboard = ref.read(referenceShellProvider).edgePanelDragProgress;
    _dx.value = 0;
    setState(() {
      _entry = entry;
      _shown = true;
      _exiting = false;
      _dismissing = false;
      // shouldShowMinimized: the keyboard is up.
      _minimized = keyboard > 0;
    });
    _enter.forward(from: 0);
    _resetTimeout();
  }

  void _resetTimeout() {
    _timer?.cancel();
    final accessibility = ref.read(shellSettingsProvider).accessibility;
    _timer = Timer(accessibility.timeout(_timeout), _finish);
  }

  /// animateOut, then hideImmediate.
  void _finish() {
    if (!_shown || _exiting || _dismissing) return;
    _timer?.cancel();
    setState(() => _exiting = true);
    _exit.forward(from: 0);
  }

  void _hideImmediate() {
    _timer?.cancel();
    _onOverlay.clear();
    if (!mounted) return;
    _dx.value = 0;
    setState(() {
      _shown = false;
      _exiting = false;
      _dismissing = false;
      _minimized = false;
    });
    _enter.reset();
    _exit.reset();
    _swipe.reset();
  }

  void _globalPointer(PointerEvent event) {
    if (event is! PointerDownEvent || !_shown) return;
    // The overlay's own Listener saw it first (hit-test order).
    if (_onOverlay.remove(event.pointer)) return;
    _finish();
  }

  void _interaction() {
    _resetTimeout();
  }

  void _previewTapped() {
    final entry = _entry;
    if (entry == null || _exiting || _dismissing) return;
    _finish();
    if (entry.isImage) {
      unawaited(_editImage(entry));
      return;
    }
    if (entry.kind != ClipboardHistoryContentKind.text) return;
    // CLIPBOARD_OVERLAY_EDIT_TAPPED: the editor opens as the overlay leaves.
    ref.read(clipboardEditorProvider.notifier).open(entry);
  }

  Future<String?> _saveImageToSharedDir(ClipboardHistoryEntry entry) async {
    try {
      final data = await ref
          .read(clipboardHistoryServiceProvider)
          .readData(entry.id, entry.primaryMimeType);
      if (data.bytes.isEmpty) return null;
      final home = Platform.environment['HOME'] ?? '/home/alarm';
      final dir = Directory('$home/Pictures/Clipboard');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final ext = switch (data.mimeType.toLowerCase()) {
        'image/jpeg' || 'image/jpg' => 'jpg',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
        _ => 'png',
      };
      final path =
          '${dir.path}/clipboard-${DateTime.now().millisecondsSinceEpoch}.$ext';
      await File(path).writeAsBytes(data.bytes, flush: true);
      return path;
    } on Object catch (error) {
      debugPrint('clipboard image save failed: $error');
      return null;
    }
  }

  Future<void> _editImage(ClipboardHistoryEntry entry) async {
    final path = await _saveImageToSharedDir(entry);
    if (path == null || !mounted) return;
    await ref.read(larksBridgeProvider).launchApplication(<String>[
      'larks-markup',
      path,
    ]);
  }

  /// onShareButtonTapped: finish, then open Android's share sheet.
  void _shareTapped() {
    final entry = _entry;
    if (entry == null || _exiting || _dismissing) return;
    _finish();
    unawaited(_share(entry));
  }

  Future<void> _share(ClipboardHistoryEntry entry) async {
    if (entry.isImage) {
      final path = await _saveImageToSharedDir(entry);
      if (path == null) return;
      try {
        final result = await Process.run(
          'larksdroidctl',
          ['share', '--image', path],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        if (result.exitCode != 0) {
          debugPrint(
            'clipboard image share failed (${result.exitCode}): ${result.stderr}',
          );
        }
      } on Object catch (error) {
        debugPrint('clipboard image share failed: $error');
      }
      return;
    }
    var text = entry.preview;
    try {
      final data = await ref
          .read(clipboardHistoryServiceProvider)
          .readData(entry.id, entry.primaryMimeType);
      text = utf8.decode(data.bytes, allowMalformed: true);
    } on Object {
      // The preview is shared instead.
    }
    if (text.isEmpty) return;
    var bytes = utf8.encode(text);
    // LarksDroid's limit for one share (MAX_SHARE_TEXT_BYTES).
    if (bytes.length > _shareLimit) {
      var end = _shareLimit;
      while (end > 0 && (bytes[end] & 0xC0) == 0x80) {
        end--;
      }
      bytes = bytes.sublist(0, end);
    }
    try {
      final process = await Process.start('larksdroidctl', const [
        'share',
        '-',
      ]);
      process.stdin.add(bytes);
      await process.stdin.close();
      final errors = process.stderr.transform(utf8.decoder).join();
      unawaited(process.stdout.drain<void>());
      final code = await process.exitCode;
      if (code != 0) {
        debugPrint('clipboard share failed ($code): ${await errors}');
      }
    } on Object catch (error) {
      debugPrint('clipboard share failed: $error');
    }
  }

  static const _shareLimit = 12 * 1024;

  // -- Swipe (DraggableConstraintLayout.SwipeDismissHandler) --

  void _dragStart(DragStartDetails details) {
    if (_dismissing || _exiting) return;
    _swipe.stop();
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (_dismissing || _exiting) return;
    final delta = details.delta.dx;
    if (delta != 0) _directionX = delta.sign;
    _dx.value += delta;
  }

  void _dragEnd(DragEndDetails details, double dp) {
    if (_dismissing || _exiting) return;
    final dx = _dx.value;
    final velocity = details.velocity.pixelsPerSecond.dx;
    // onFling in the direction it was moved, or past 20 dp still moving
    // outward (isPastDismissThreshold).
    final flung = dx * velocity > 0 && velocity.abs() > kMinFlingVelocity;
    final past = dx * _directionX > 0 && dx.abs() >= 20 * dp;
    if (flung || past) {
      _dismiss(flung ? velocity : null, dp);
    } else {
      _swipeFrom = dx;
      _swipeTo = 0;
      _swipe
        ..duration = androidDuration(300)
        ..forward(from: 0);
    }
  }

  void _dismiss(double? velocity, double dp) {
    _timer?.cancel();
    final dx = _dx.value;
    final width = MediaQuery.sizeOf(context).width;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final finalX = dx > 0 ? width : -_chipRight;
    final distance = math.min((finalX - dx).abs(), 400 * dp);
    // px per ms, 1..3; 1 dp/ms without a fling.
    final speed = velocity == null
        ? (dp * ratio).clamp(1.0, 3.0)
        : (velocity.abs() * ratio / 1000).clamp(1.0, 3.0);
    _swipeFrom = dx;
    _swipeTo = dx + (finalX - dx).sign * distance;
    setState(() => _dismissing = true);
    _swipe
      ..duration = androidDuration(
        math.max(1, (distance * ratio / speed).round()),
      )
      ..forward(from: 0);
  }

  void _swipeTick() {
    if (!_swipe.isAnimating && !_dismissing) return;
    final t = const AndroidAccelerateDecelerateCurve().transform(_swipe.value);
    _dx.value = _swipeFrom + (_swipeTo - _swipeFrom) * t;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(clipboardHistoryProvider, (_, next) => _clipboardChanged(next));
    // ACTION_CLOSE_SYSTEM_DIALOGS: the shade, home and recents.
    ref.listen(
      referenceShellProvider.select(
        (s) =>
            s.quickSettingsEngaged ||
            s.overviewVisible ||
            s.homeTransitionActive ||
            s.locked,
      ),
      (_, closing) {
        if (closing) _finish();
      },
    );
    final keyboardProgress = ref.watch(
      referenceShellProvider.select((s) => s.edgePanelDragProgress),
    );
    // onInsetsChanged: the keyboard coming up minimizes it. Only the rise
    // does, so a tap on the pill (animateFromMinimized) keeps it expanded
    // above the keyboard.
    final keyboardUp = keyboardProgress > 0;
    final keyboardRose = keyboardUp && !_keyboardUp;
    _keyboardUp = keyboardUp;
    if (_shown && !_minimized && keyboardRose && !_exiting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _shown && !_minimized) {
          setState(() => _minimized = true);
        }
      });
    }

    final entry = _entry;
    if (!_shown || entry == null) return const SizedBox.shrink();

    final size = MediaQuery.sizeOf(context);
    final dp = PixelShadeViewport.scaleFor(size);
    final scheme = phoneSchemeOf(context);
    // computeMargins: max(ime, navigation bar). Gesture navigation's inset
    // is 24 dp.
    final keyboard =
        ReferenceShellMetrics.edgePanelHeight(size) * keyboardProgress;
    final bottomInset = math.max(keyboard, 24 * dp);

    final Widget? content;
    final Widget? actionPreview;
    final Widget? shareChip;
    final double left;
    final double bottom;
    if (_minimized) {
      // minimized_preview: 4 dp start, 2 dp bottom, a 4 dp inset background.
      left = 8 * dp;
      bottom = bottomInset + 6 * dp;
      content = FadeTransition(
        opacity: ReverseAnimation(_unminimize),
        child: _MinimizedPill(dp: dp, scheme: scheme),
      );
      actionPreview = null;
      shareChip = null;
      _chipRight = left + 64 * dp;
    } else if (ref.watch(larksdroidRunningProvider).value ?? false) {
      // showShareChip (Android's share sheet for text & images while LarksDroid
      // runs): actions_container_background shows, 6 dp above the inset from
      // the 12 dp edge guideline; preview_border sits 8 dp above its bottom.
      left = 12 * dp;
      bottom = bottomInset + 6 * dp;
      content = null;
      actionPreview = _Preview(entry: entry, dp: dp, scheme: scheme);
      shareChip = _ShareChip(dp: dp, scheme: scheme, onShare: _shareTapped);
      _chipRight = left + _ActionBar.width * dp;
    } else {
      // preview_border: 12 dp edge guideline + 8 dp, 8 dp above the inset.
      left = 20 * dp;
      bottom = bottomInset + 8 * dp;
      content = _Preview(entry: entry, dp: dp, scheme: scheme);
      actionPreview = null;
      shareChip = null;
      _chipRight = left + 88 * dp;
    }

    return Stack(
      children: [
        Positioned(
          left: left,
          bottom: bottom,
          child: ShellInputRegion(
            debugLabel: 'clipboard overlay',
            active: !_exiting && !_dismissing,
            observeClientPointerPresses: true,
            child: Listener(
              onPointerDown: (event) {
                _onOverlay.add(event.pointer);
                _interaction();
              },
              onPointerMove: (_) => _interaction(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _minimized
                    ? () {
                        if (!_unminimize.isAnimating) {
                          _unminimize.forward(from: 0);
                        }
                      }
                    : _previewTapped,
                onHorizontalDragStart: _dragStart,
                onHorizontalDragUpdate: _dragUpdate,
                onHorizontalDragEnd: (details) => _dragEnd(details, dp),
                child: AnimatedBuilder(
                  animation: _motion,
                  builder: (context, child) {
                    final ms = _enter.value * 349;
                    final enterCurve = AndroidInterpolators.standardDecelerate
                        .transform((ms / 333).clamp(0.0, 1.0));
                    var alpha = ((ms - 66) / 283).clamp(0.0, 1.0);
                    var scale = 0.9 + 0.1 * enterCurve;
                    if (_exiting) {
                      final out = _exit.value * 250;
                      final exitCurve = AndroidInterpolators.standardAccelerate
                          .transform(_exit.value);
                      alpha *= 1 - (out / 166).clamp(0.0, 1.0);
                      scale *= 1 - 0.1 * exitCurve;
                    }
                    // The dismissal fades the whole view with its travel.
                    final travel = _dismissing ? 1 - _swipe.value : 1.0;
                    final dx = _dx.value;
                    if (child == null) {
                      // The actions: x 0.7 -> 1, y 0.9 -> 1 entering;
                      // 1 -> 0.8 and 0.9 leaving. Their background shows
                      // with the root (66 ms in, faded last on the way out).
                      var scaleX = 0.7 + 0.3 * enterCurve;
                      var scaleY = 0.9 + 0.1 * enterCurve;
                      var root = (ms / 66).clamp(0.0, 1.0);
                      if (_exiting) {
                        final out = AndroidInterpolators.standardAccelerate
                            .transform(_exit.value);
                        scaleX *= 1 - 0.2 * out;
                        scaleY *= 1 - 0.1 * out;
                        root *=
                            1 -
                            ((_exit.value * 266 - 166) / 100).clamp(0.0, 1.0);
                      }
                      return Transform.translate(
                        offset: Offset(dx, 0),
                        child: Opacity(
                          opacity: travel,
                          child: _ActionBar(
                            dp: dp,
                            scheme: scheme,
                            previewAlpha: alpha,
                            previewScale: scale,
                            actionsScaleX: scaleX,
                            actionsScaleY: scaleY,
                            backgroundAlpha: root,
                            preview: actionPreview!,
                            shareChip: shareChip!,
                          ),
                        ),
                      );
                    }
                    return Transform.translate(
                      offset: Offset(dx, 0),
                      child: Opacity(
                        opacity: alpha * travel,
                        child: Transform.scale(scale: scale, child: child),
                      ),
                    );
                  },
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ShareChip extends StatelessWidget {
  const _ShareChip({
    required this.dp,
    required this.scheme,
    required this.onShare,
  });

  final double dp;
  final ColorScheme scheme;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final icon = MediaQuery.textScalerOf(context).scale(24) * dp;
    return Semantics(
      button: true,
      label: context.l10n.clipboardShare,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onShare,
        child: Container(
          width: 48 * dp,
          height: 48 * dp,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.secondary,
            shape: BoxShape.circle,
          ),
          child: SvgPicture.string(
            _shareIcon,
            width: icon,
            height: icon,
            colorFilter: ColorFilter.mode(scheme.onSecondary, BlendMode.srcIn),
          ),
        ),
      ),
    );
  }
}

/// The expanded overlay with actions: actions_container_background (a
/// fully rounded surfaceBright bar, elevation 4) from the 12 dp guideline to
/// the end of the actions, 64 dp tall (8 dp padding around 48 dp chips);
/// preview_border 8 dp in from its start and 8 dp above its bottom, over it
/// (elevation 7); the actions start 12 dp after the preview border. Only
/// the Share chip (share_chip): icon only, a 48 dp circle on the secondary
/// colour with ic_screenshot_share at 24 sp in onSecondary.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.dp,
    required this.scheme,
    required this.previewAlpha,
    required this.previewScale,
    required this.actionsScaleX,
    required this.actionsScaleY,
    required this.backgroundAlpha,
    required this.preview,
    required this.shareChip,
  });

  /// From the guideline: 8 dp + 88 dp preview border + 12 dp + 48 dp chip
  /// + 8 dp padding end.
  static const double width = 164;
  static const double height = 64;
  static const double _chipStart = 108;
  static const double _previewCentre = 8 + 44;

  final double dp;
  final ColorScheme scheme;
  final double previewAlpha;
  final double previewScale;
  final double actionsScaleX;
  final double actionsScaleY;
  final double backgroundAlpha;
  final Widget preview;
  final Widget shareChip;

  @override
  Widget build(BuildContext context) {
    // Both scale about the preview's centre, as setPivotX does.
    final pivot = Alignment(_previewCentre / width * 2 - 1, 0);
    final actions = SizedBox(
      width: width * dp,
      height: height * dp,
      child: Transform(
        alignment: pivot,
        transform: Matrix4.diagonal3Values(actionsScaleX, actionsScaleY, 1),
        child: Stack(
          children: [
            // Only the preview opens the editor; the bar itself does nothing.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: Opacity(
                  opacity: backgroundAlpha,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceBright,
                      borderRadius: BorderRadius.circular(height / 2 * dp),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0x26000000),
                          blurRadius: 6 * dp,
                          offset: Offset(0, 2 * dp),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: _chipStart * dp,
              top: 8 * dp,
              child: Opacity(opacity: previewAlpha, child: shareChip),
            ),
          ],
        ),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height * dp),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: AlignmentDirectional.bottomStart,
        children: [
          Positioned(left: 0, bottom: 0, child: actions),
          Padding(
            padding: EdgeInsets.only(
              left: 8 * dp,
              bottom: 8 * dp,
              right: (width - 8 - 88) * dp,
            ),
            child: Opacity(
              opacity: previewAlpha,
              child: Transform.scale(scale: previewScale, child: preview),
            ),
          ),
        ],
      ),
    );
  }
}

/// ic_screenshot_share.
const _shareIcon =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path d="'
    'M36,32.17c-1.52,0 -2.89,0.59 -3.93,1.54L17.82,25.4c0.11,-0.45 0.18,-0.92 '
    '0.18,-1.4s-0.07,-0.95 -0.18,-1.4l14.1,-8.23c1.07,1 2.5,1.62 4.08,1.62 '
    '3.31,0 6,-2.69 6,-6s-2.69,-6 -6,-6 -6,2.69 -6,6c0,0.48 0.07,0.95 '
    '0.18,1.4l-14.1,8.23c-1.07,-1 -2.5,-1.62 -4.08,-1.62 -3.31,0 -6,2.69 '
    '-6,6s2.69,6 6,6c1.58,0 3.01,-0.62 4.08,-1.62l14.25,8.31c-0.1,0.42 '
    '-0.16,0.86 -0.16,1.31 0,3.22 2.61,5.83 5.83,5.83s5.83,-2.61 '
    '5.83,-5.83 -2.61,-5.83 -5.83,-5.83z"/></svg>';

/// clipboard_preview inside preview_border: a 4 dp surfaceBright frame,
/// 16 dp outside and 12 dp inside corners, elevation 7.
class _Preview extends ConsumerWidget {
  const _Preview({required this.entry, required this.dp, required this.scheme});

  final ClipboardHistoryEntry entry;
  final double dp;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final side = 80 * dp;
    final Widget inner;
    if (entry.kind == ClipboardHistoryContentKind.image) {
      // loadThumbnail(uri, Size(80 dp, 320 dp)), fitted to the 80 dp width.
      final aspect = entry.width > 0 && entry.height > 0
          ? entry.height / entry.width
          : 1.0;
      final height = (side * aspect).clamp(8 * dp, 320 * dp);
      final data = ref.watch(
        clipboardEntryDataProvider(
          ClipboardDataKey(entry.id, entry.primaryMimeType),
        ),
      );
      inner = SizedBox(
        width: side,
        height: height,
        child: data.maybeWhen(
          data: (payload) => Image.memory(
            payload.bytes,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          ),
          orElse: () => ColoredBox(color: scheme.surfaceContainerHighest),
        ),
      );
    } else {
      inner = _TextPreview(text: entry.preview, dp: dp, scheme: scheme);
    }
    return Container(
      padding: EdgeInsets.all(4 * dp),
      decoration: BoxDecoration(
        color: scheme.surfaceBright,
        borderRadius: BorderRadius.circular(16 * dp),
        boxShadow: [
          BoxShadow(
            color: const Color(0x33000000),
            blurRadius: 10 * dp,
            offset: Offset(0, 3 * dp),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12 * dp),
        child: inner,
      ),
    );
  }
}

/// text_preview: 80 dp square on materialColorSecondary, 8 dp padding,
/// weight 500 in onSecondary, at most 500 characters. updateTextSize: one
/// word that fits at 10 sp takes the biggest size that keeps it on one line,
/// centred; anything else autosizes 10-50 sp, start-aligned.
class _TextPreview extends StatefulWidget {
  const _TextPreview({
    required this.text,
    required this.dp,
    required this.scheme,
  });

  final String text;
  final double dp;
  final ColorScheme scheme;

  @override
  State<_TextPreview> createState() => _TextPreviewState();
}

class _TextPreviewState extends State<_TextPreview> {
  static final _whitespace = RegExp(r'\s');

  String _cachedText = '';
  double _cachedDp = -1;
  double _cachedDpr = -1;
  TextScaler _cachedScaler = TextScaler.noScaling;
  String _shown = '';
  double _fontSize = 10;
  bool _centred = false;

  void _ensureMeasured(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (_cachedText == widget.text &&
        _cachedDp == widget.dp &&
        _cachedDpr == dpr &&
        _cachedScaler == textScaler) {
      return;
    }
    _cachedText = widget.text;
    _cachedDp = widget.dp;
    _cachedDpr = dpr;
    _cachedScaler = textScaler;

    final shown = widget.text.length > 500
        ? widget.text.substring(0, 500)
        : widget.text;
    final dp = widget.dp;
    final inner = 64 * dp;
    const baseStyle = TextStyle(fontWeight: FontWeight.w500);
    final oneWord = !_whitespace.hasMatch(shown);
    final step = 4 / dpr;
    double sizeFor(double sp) => textScaler.scale(sp) * dp;

    double width(double fontSize) {
      final painter = TextPainter(
        text: TextSpan(
          text: shown,
          style: baseStyle.copyWith(fontSize: fontSize),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final result = painter.width;
      painter.dispose();
      return result;
    }

    bool fitsBox(double fontSize) {
      final painter = TextPainter(
        text: TextSpan(
          text: shown,
          style: baseStyle.copyWith(fontSize: fontSize),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: inner);
      final fits = painter.height <= inner;
      painter.dispose();
      return fits;
    }

    final min = sizeFor(10);
    final max = sizeFor(50);
    var lo = min;
    var hi = max;
    final bool centred;
    if (oneWord && width(min) < inner) {
      centred = true;
      while (hi - lo > step) {
        final mid = (lo + hi) * 0.5;
        if (width(mid) < inner) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
    } else {
      centred = false;
      while (hi - lo > step) {
        final mid = (lo + hi) * 0.5;
        if (fitsBox(mid)) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
    }
    _shown = shown;
    _fontSize = lo;
    _centred = centred;
  }

  @override
  Widget build(BuildContext context) {
    _ensureMeasured(context);
    final dp = widget.dp;
    final inner = 64 * dp;
    return Container(
      width: 80 * dp,
      height: 80 * dp,
      color: widget.scheme.secondary,
      padding: EdgeInsets.all(8 * dp),
      alignment: _centred ? Alignment.center : AlignmentDirectional.centerStart,
      child: Text(
        _shown,
        textAlign: _centred ? TextAlign.center : TextAlign.start,
        overflow: TextOverflow.ellipsis,
        maxLines: _centred
            ? 1
            : math.max(1, (inner / (_fontSize * 1.2)).floor()),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: widget.scheme.onSecondary,
          fontWeight: FontWeight.w500,
          fontSize: _fontSize,
        ),
      ),
    );
  }
}

/// minimized_preview: paste icon and chevron, 24 dp each, on the secondary
/// colour with 10 dp corners, 8 dp padding inside the visible pill.
class _MinimizedPill extends StatelessWidget {
  const _MinimizedPill({required this.dp, required this.scheme});

  final double dp;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(8 * dp),
      decoration: BoxDecoration(
        color: scheme.secondary,
        borderRadius: BorderRadius.circular(10 * dp),
        boxShadow: [
          BoxShadow(
            color: const Color(0x33000000),
            blurRadius: 10 * dp,
            offset: Offset(0, 3 * dp),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.content_paste, size: 24 * dp, color: scheme.onSecondary),
          Transform.translate(
            offset: Offset(2 * dp, 0),
            child: Icon(
              Icons.chevron_right,
              size: 24 * dp,
              color: scheme.onSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// SystemUI's EditTextActivity: a full-screen page over the app with Done
/// (saves the edited text as a new copy), "From `app`" and the text at
/// 24 sp. Back closes it without saving; a new copy closes it too.
class ClipboardEditorLayer extends ConsumerStatefulWidget {
  const ClipboardEditorLayer({super.key});

  @override
  ConsumerState<ClipboardEditorLayer> createState() =>
      _ClipboardEditorLayerState();
}

class _ClipboardEditorLayerState extends ConsumerState<ClipboardEditorLayer> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'clipboard editor');
  int? _loadedId;
  String _source = '';

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load(ClipboardHistoryEntry entry) async {
    _loadedId = entry.id;
    _text.text = entry.preview;
    _source = '';
    // At once, inside larksd's touch window after the tap that opened it,
    // so the keyboard comes up for it; the full text follows.
    _text.selection = const TextSelection.collapsed(offset: 0);
    _focus.requestFocus();
    // It always types with the keyboard, opened from the keyboard or not.
    ref.read(referenceShellProvider.notifier).holdKeyboardForShellEditor(true);
    try {
      final data = await ref
          .read(clipboardHistoryServiceProvider)
          .readData(entry.id, entry.primaryMimeType);
      if (!mounted || _loadedId != entry.id) return;
      _text.text = utf8.decode(data.bytes, allowMalformed: true);
    } on Object {
      // The preview stays.
    }
    if (!mounted || _loadedId != entry.id) return;
    _text.selection = const TextSelection.collapsed(offset: 0);
    try {
      final id = entry.sourceAppId.toLowerCase();
      if (id.isEmpty) return;
      final cached = ref.read(homeGridControllerProvider).asData?.value.known;
      final Iterable<DesktopApp> apps = cached != null && cached.isNotEmpty
          ? cached.map((item) => item.app).whereType<DesktopApp>()
          : await ref.read(desktopAppsRepositoryProvider).loadApplications();
      for (final app in apps) {
        if (app.id.toLowerCase().replaceFirst(RegExp(r'\.desktop$'), '') ==
                id ||
            app.startupWmClass?.toLowerCase() == id) {
          if (mounted && _loadedId == entry.id) {
            setState(() => _source = app.name);
          }
          return;
        }
      }
    } on Object {
      // No attribution.
    }
  }

  /// Back: the keyboard first, then the page, without saving.
  void _back() {
    final shell = ref.read(referenceShellProvider);
    if (shell.edgePanelVisible || shell.quickSettingsEngaged) {
      // The keyboard (dismissed as a user dismissal) or the shade. The
      // field lets go of the keyboard too, or its client shows it again.
      ref.read(referenceShellProvider.notifier).navigateBack();
      if (shell.edgePanelVisible) _focus.unfocus();
      return;
    }
    _close();
  }

  void _close() {
    _focus.unfocus();
    ref.read(referenceShellProvider.notifier).holdKeyboardForShellEditor(false);
    ref.read(clipboardEditorProvider.notifier).close();
  }

  Future<void> _save() async {
    final text = _text.text;
    _close();
    await Clipboard.setData(ClipboardData(text: text));
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(clipboardEditorProvider);
    ref.listen(clipboardEditorProvider, (previous, next) {
      if (next != null && next.id != _loadedId) unawaited(_load(next));
      if (next == null) {
        _loadedId = null;
        ref.read(overlayBackProvider.notifier).clear(_back);
      } else {
        ref.read(overlayBackProvider.notifier).set(_back);
      }
    });
    // onPrimaryClipChanged: a newer copy closes it.
    ref.listen(clipboardHistoryProvider, (previous, next) {
      final open = ref.read(clipboardEditorProvider);
      if (open == null) return;
      for (final candidate in next.entries) {
        if (candidate.capturedAt.isAfter(open.capturedAt)) {
          _close();
          return;
        }
      }
    });
    // Home, recents and the lock screen take the page away.
    ref.listen(
      referenceShellProvider.select(
        (s) => s.overviewVisible || s.homeTransitionActive || s.locked,
      ),
      (_, leaving) {
        if (leaving && ref.read(clipboardEditorProvider) != null) _close();
      },
    );
    if (entry == null) return const SizedBox.shrink();

    final size = MediaQuery.sizeOf(context);
    final dp = PixelShadeViewport.scaleFor(size);
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final top =
        MediaQuery.paddingOf(context).top +
        ReferenceShellMetrics.statusBarHeight(size);
    final keyboard =
        ReferenceShellMetrics.edgePanelHeight(size) *
        ref.watch(
          referenceShellProvider.select((s) => s.edgePanelDragProgress),
        );
    final bottom = math.max(keyboard, 24 * dp);

    return ShellInputRegion(
      debugLabel: 'clipboard editor',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      // Opaque: the app under the page stays untouched.
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: ColoredBox(
          color: scheme.surface,
          child: Padding(
            padding: EdgeInsets.only(top: top, bottom: bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // done_button: 48 dp tall with a 40 dp pill, 8 dp from the
                // top, 12 dp from the start, 16 dp sides.
                Padding(
                  padding: EdgeInsets.only(left: 12 * dp, top: 8 * dp),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => unawaited(_save()),
                    child: SizedBox(
                      height: 48 * dp,
                      child: Center(
                        widthFactor: 1,
                        child: Container(
                          height: 40 * dp,
                          padding: EdgeInsets.symmetric(horizontal: 16 * dp),
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(20 * dp),
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              l10n.clipboardEditDone,
                              style: TextStyle(
                                color: scheme.onPrimary,
                                fontSize: 14 * dp,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // attribution: 40 dp under the button, 4 dp in from it.
                Padding(
                  padding: EdgeInsets.only(left: 16 * dp, top: 40 * dp),
                  child: Text(
                    _source.isEmpty ? '' : l10n.clipboardEditSource(_source),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 14 * dp,
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: 16 * dp,
                      right: 16 * dp,
                      top: 8 * dp,
                    ),
                    child: EditableText(
                      controller: _text,
                      focusNode: _focus,
                      // A touch elsewhere on the page keeps the keyboard, as
                      // on Android.
                      onTapOutside: (_) {},
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 24 * dp,
                      ),
                      cursorColor: scheme.primary,
                      backgroundCursorColor: scheme.onSurfaceVariant,
                      selectionColor: scheme.primary.withValues(alpha: 0.35),
                    ),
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
