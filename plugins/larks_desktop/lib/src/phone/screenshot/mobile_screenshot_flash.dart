import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart' show ColorScheme;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:larks_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';

import '../../core/motion/android_motion.dart';
import '../../core/state/reference_shell_controller.dart'
    show referenceShellProvider;
import '../shade/quick_settings_panel.dart' show PixelShadeViewport;
import '../theme/phone_scheme.dart';
import 'crop_frame.dart';
import 'screenshot_crop_page.dart' show cropHandoverProvider;

/// Android 15/16 `ScreenshotShelfView` + EvolutionX optional shutter flash.
///
/// When `larksd` emits [LarksShellAction.screenshotCaptured]:
/// - Plays `Haptic.click` and (when EvolutionX `screenshotFlash` is enabled)
///   a brief white shutter flash.
/// - Polls the screenshots directory for the newly written PNG, then animates
///   the bottom-left preview card (`80 dp` wide, `4 dp` `surfaceBright` border,
///   `16 dp`/`12 dp` radii) sitting on the action shelf: a `surfaceBright`
///   stadium with Android's icon-only Share and Edit chips (48 dp circles on
///   `secondary`, 12 dp apart, 8 dp in from the ends). Share opens Android's
///   share sheet through LarksDroid; Edit, like a tap on the picture, opens
///   Markup.
/// - Auto-dismisses after 6 seconds or on swipe-left / action tap.
class MobileScreenshotFlash extends ConsumerStatefulWidget {
  const MobileScreenshotFlash({super.key});

  @override
  ConsumerState<MobileScreenshotFlash> createState() =>
      _MobileScreenshotFlashState();
}

class _MobileScreenshotFlashState extends ConsumerState<MobileScreenshotFlash>
    with TickerProviderStateMixin {
  static const _flashDuration = Duration(milliseconds: 260);
  static const _autoDismissDelay = Duration(seconds: 6);

  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: _flashDuration,
  );

  late final Animation<double> _flashAlpha = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: 1.0,
      ).chain(CurveTween(curve: AndroidInterpolators.linear)),
      weight: 15,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 0.0,
      ).chain(CurveTween(curve: AndroidInterpolators.standardDecelerate)),
      weight: 85,
    ),
  ]).animate(_flash);

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: androidDuration(500),
  );

  late final AnimationController _dismissal = AnimationController(
    vsync: this,
    duration: androidDuration(240),
  );

  late final StreamSubscription<LarksShellActionEvent> _shellActions;

  int _captureSerial = 0;
  bool _shelfVisible = false;
  bool _dismissing = false;
  String? _filePath;
  Uint8List? _imageBytes;
  double _aspectRatio = 1216 / 2688;
  double _dragOffsetX = 0.0;
  double _dismissStartX = 0.0;
  Timer? _autoDismissTimer;

  /// The preview's picture, whose place Markup's picture grows from.
  final GlobalKey _previewKey = GlobalKey();

  /// Markup is starting: the preview stays until its window is up, so the
  /// picture does not blink out in between.
  bool _handingOver = false;
  Timer? _handOverTimer;
  ProviderSubscription<bool>? _markupShown;

  @override
  void initState() {
    super.initState();
    _shellActions = ref.read(larksBridgeProvider).shellActions.listen((event) {
      if (event.action != LarksShellAction.screenshotCaptured) return;
      _onScreenshotCaptured();
    });
    _flash.addStatusListener((_) {
      if (mounted) setState(() {});
    });
    _dismissal.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _shelfVisible = false;
          _dismissing = false;
          _dragOffsetX = 0.0;
          _imageBytes = null;
          _filePath = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _handOverTimer?.cancel();
    _markupShown?.close();
    _autoDismissTimer?.cancel();
    unawaited(_shellActions.cancel());
    _flash.dispose();
    _entrance.dispose();
    _dismissal.dispose();
    super.dispose();
  }

  /// A partial screenshot is done with on its crop page: no flash or shelf
  /// follows, at most Markup or the share sheet.
  Future<void> _onCropCaptured(CropPurpose purpose) async {
    if (purpose == CropPurpose.save) return;
    final place = ref.read(cropHandoverProvider).place;
    final serial = ++_captureSerial;
    final captureTime = DateTime.now();
    final previousPath = _filePath;
    _autoDismissTimer?.cancel();
    _handedOver();
    setState(() {
      _shelfVisible = false;
      _dismissing = false;
      _imageBytes = null;
      _filePath = null;
    });
    await _loadCapturedPng(serial, captureTime, previousPath);
    if (!mounted || serial != _captureSerial || _filePath == null) return;
    if (purpose == CropPurpose.share) {
      _shareScreenshot();
    } else {
      _openScreenshot(
        from: switch (place) {
          (final x, final y, final w, final h) => Rect.fromLTWH(x, y, w, h),
          null => null,
        },
      );
    }
  }

  void _onScreenshotCaptured() {
    final purpose = ref.read(cropHandoverProvider).take(DateTime.now());
    if (purpose != null) {
      unawaited(_onCropCaptured(purpose));
      return;
    }
    final serial = ++_captureSerial;
    final captureTime = DateTime.now();
    final previousPath = _filePath;
    Haptic.click.play();
    final showFlash = ref.read(shellSettingsProvider).gestures.screenshotFlash;
    if (showFlash) {
      _flash.forward(from: 0);
    }
    _autoDismissTimer?.cancel();
    _handOverTimer?.cancel();
    _markupShown?.close();
    _markupShown = null;
    _dismissal.reset();
    setState(() {
      _handingOver = false;
      _shelfVisible = true;
      _dismissing = false;
      _dragOffsetX = 0.0;
      _imageBytes = null;
      _filePath = null;
    });
    _entrance
      ..duration = androidDuration(500)
      ..forward(from: 0);
    _scheduleAutoDismiss();
    unawaited(_loadCapturedPng(serial, captureTime, previousPath));
  }

  void _scheduleAutoDismiss() {
    _autoDismissTimer?.cancel();
    final accessibility = ref.read(shellSettingsProvider).accessibility;
    _autoDismissTimer = Timer(
      accessibility.timeout(_autoDismissDelay),
      _startDismiss,
    );
  }

  void _startDismiss() {
    if (!_shelfVisible || _dismissing) return;
    _autoDismissTimer?.cancel();
    _dismissStartX = _dragOffsetX;
    setState(() => _dismissing = true);
    _dismissal
      ..duration = androidDuration(240)
      ..forward(from: 0);
  }

  Future<void> _loadCapturedPng(
    int serial,
    DateTime captureTime,
    String? previousPath,
  ) async {
    final directories = [
      for (final path in [_screenshotDirectory(), _clipboardDirectory()])
        if (path != null) Directory(path),
    ];
    // Only match screenshots created at or after this capture (250 ms slack
    // for IPC latency between larksd capture and Flutter receipt).
    final minEpochMs = captureTime.millisecondsSinceEpoch - 250;
    // High-detail wallpaper PNGs (4.5 MB at 1216x2688) take ~1.1 s to encode
    // on the phone, so allow up to 3.5 s for the writer thread to finish.
    for (var attempt = 0; attempt < 70; attempt++) {
      if (!mounted || serial != _captureSerial) return;
      try {
        File? newest;
        int? newestMs;
        for (final dir in directories) {
          if (!await dir.exists()) continue;
          await for (final entity in dir.list(followLinks: false)) {
            if (entity is! File) continue;
            final name = entity.uri.pathSegments.last;
            final tsMs = _parseScreenshotEpochMs(name);
            if (tsMs == null || tsMs < minEpochMs) continue;
            if (entity.path == previousPath) continue;
            if (newestMs == null || tsMs > newestMs) {
              newest = entity;
              newestMs = tsMs;
            }
          }
        }
        if (newest != null) {
          final path = newest.path;
          final bytes = await newest.readAsBytes();
          if (_isCompletePng(bytes)) {
            final ratio = _pngAspectRatio(bytes);
            if (!mounted || serial != _captureSerial) return;
            setState(() {
              _filePath = path;
              _imageBytes = bytes;
              if (ratio != null && ratio > 0.2 && ratio < 5.0) {
                _aspectRatio = ratio;
              }
            });
            return;
          }
        }
      } catch (_) {
        // Retry on transient filesystem error while writer flushes.
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  /// Parses `Screenshot-<secs>-<millis>[-n].png` into epoch milliseconds.
  static int? _parseScreenshotEpochMs(String name) {
    if (!name.startsWith('Screenshot-') || !name.endsWith('.png')) return null;
    final body = name.substring('Screenshot-'.length, name.length - 4);
    final parts = body.split('-');
    if (parts.length < 2) return null;
    final secs = int.tryParse(parts[0]);
    final millis = int.tryParse(parts[1]);
    if (secs == null || millis == null) return null;
    return secs * 1000 + millis;
  }

  String? _screenshotDirectory() {
    final envDir = Platform.environment['LARKS_SCREENSHOT_DIR'];
    if (envDir != null && envDir.isNotEmpty) return envDir;
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return null;
    return '$home/Pictures/Screenshots';
  }

  /// Where larksd keeps the last screenshot that was only copied
  /// ("Copy to clipboard only").
  String? _clipboardDirectory() {
    final cache = Platform.environment['XDG_CACHE_HOME'];
    if (cache != null && cache.startsWith('/')) {
      return '$cache/larks/screenshots';
    }
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return null;
    return '$home/.cache/larks/screenshots';
  }

  static bool _isCompletePng(Uint8List bytes) {
    if (bytes.length < 33) return false;
    // PNG magic header + IEND chunk trailer (IEND + CRC32).
    if (bytes[0] != 0x89 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x4E ||
        bytes[3] != 0x47) {
      return false;
    }
    final n = bytes.length;
    return bytes[n - 8] == 0x49 &&
        bytes[n - 7] == 0x45 &&
        bytes[n - 6] == 0x4E &&
        bytes[n - 5] == 0x44 &&
        bytes[n - 4] == 0xAE &&
        bytes[n - 3] == 0x42 &&
        bytes[n - 2] == 0x60 &&
        bytes[n - 1] == 0x82;
  }

  static double? _pngAspectRatio(Uint8List bytes) {
    if (bytes.length < 24) return null;
    final data = ByteData.sublistView(bytes, 16, 24);
    final w = data.getUint32(0);
    final h = data.getUint32(4);
    if (w == 0 || h == 0) return null;
    return w / h;
  }

  /// The phone theme's roles Markup wears, as `role=rrggbb` pairs.
  static String _markupColors(ColorScheme scheme) {
    String hex(Color c) =>
        (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return <String, Color>{
      'surface': scheme.surface,
      'surfaceContainer': scheme.surfaceContainer,
      'onSurface': scheme.onSurface,
      'primary': scheme.primary,
      'onPrimary': scheme.onPrimary,
      'secondaryFixed': scheme.secondaryFixed,
      'onSecondaryFixed': scheme.onSecondaryFixed,
      'outline': scheme.outline,
      'secondary': scheme.secondary,
    }.entries.map((e) => '${e.key}=${hex(e.value)}').join(',');
  }

  /// Opens the screenshot in Markup (larks-markup, its own window, as
  /// Android opens Google Markup); the preview goes away.
  void _openScreenshot({Rect? from}) {
    final bytes = _imageBytes;
    final path = _filePath;
    if (bytes == null || path == null) return;
    Haptic.click.play();
    _autoDismissTimer?.cancel();
    final box = _previewKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      from = box.localToGlobal(Offset.zero) & box.size;
    }
    ref.read(larksBridgeProvider).launchApplication(<String>[
      'larks-markup',
      '--colors',
      _markupColors(phoneSchemeOf(context)),
      if (from != null) ...[
        '--from',
        [
          from.left,
          from.top,
          from.width,
          from.height,
        ].map((v) => v.toStringAsFixed(1)).join(','),
      ],
      path,
    ]);
    // Hidden once Markup's window is up (its picture then sits where the
    // preview is), or after 3 s if it never comes.
    final existing = {
      for (final window in ref.read(referenceShellProvider).windows)
        if (window.appId == _markupAppId) window.objectId,
    };
    setState(() => _handingOver = true);
    _markupShown?.close();
    _markupShown = ref.listenManual(
      referenceShellProvider.select(
        (state) => state.windows.any(
          (window) =>
              window.appId == _markupAppId &&
              !existing.contains(window.objectId),
        ),
      ),
      (_, shown) {
        if (shown) _handedOver();
      },
    );
    _handOverTimer?.cancel();
    _handOverTimer = Timer(const Duration(seconds: 3), _handedOver);
  }

  static const String _markupAppId = 'org.larks.Markup';

  void _handedOver() {
    _handOverTimer?.cancel();
    _markupShown?.close();
    _markupShown = null;
    if (!mounted || !_handingOver) return;
    setState(() {
      _handingOver = false;
      _shelfVisible = false;
      _dismissing = false;
      _dragOffsetX = 0.0;
      _imageBytes = null;
      _filePath = null;
    });
  }

  /// Share (ScreenshotActionsProvider's share chip): the preview goes and
  /// Android's share sheet opens with the picture, through LarksDroid.
  void _shareScreenshot() {
    final path = _filePath;
    if (path == null) return;
    Haptic.click.play();
    _startDismiss();
    unawaited(() async {
      try {
        final result = await Process.run(
          'larksdroidctl',
          ['share', '--image', path],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        if (result.exitCode != 0) {
          debugPrint(
            'screenshot share failed (${result.exitCode}): ${result.stderr}',
          );
        }
      } on Object catch (error) {
        debugPrint('screenshot share failed: $error');
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final flashActive = _flash.isAnimating;
    if (!flashActive && !_shelfVisible) {
      return const SizedBox.shrink();
    }

    final size = MediaQuery.sizeOf(context);
    final dp = PixelShadeViewport.scaleFor(size);
    final padding = MediaQuery.paddingOf(context);
    final bottomInset = padding.bottom;
    final scheme = phoneSchemeOf(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final sharing = ref.watch(larksdroidRunningProvider).value ?? false;

    // Android ScreenshotShelfView dimens: overlay_x_scale = 80 dp,
    // overlay_border_width = 4 dp, corner radii 16 dp / 12 dp.
    final previewWidth = 80.0 * dp;
    final previewHeight = (previewWidth / _aspectRatio).clamp(
      64.0 * dp,
      188.0 * dp,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_shelfVisible)
          Positioned(
            left: 12.0 * dp,
            // ScreenshotShelfView: the navigation inset plus 8 dp, at least
            // 12 dp.
            bottom: math.max(bottomInset + 8.0 * dp, 12.0 * dp),
            child: ShellInputRegion(
              debugLabel: 'screenshot shelf',
              active: _shelfVisible && !_dismissing && !_handingOver,
              child: AnimatedBuilder(
                animation: Listenable.merge([_entrance, _dismissal]),
                builder: (context, child) {
                  final enterT = Curves.fastOutSlowIn.transform(
                    _entrance.value,
                  );
                  final dismissT = _dismissing
                      ? AndroidInterpolators.emphasizedAccelerate.transform(
                          _dismissal.value,
                        )
                      : 0.0;
                  final slideOut = lerpDouble(
                    _dismissStartX,
                    -280.0 * dp,
                    dismissT,
                  )!;
                  final tx = _dismissing ? slideOut : _dragOffsetX;
                  final dragFade =
                      1.0 - ((-tx) / (260.0 * dp)).clamp(0.0, 0.85);
                  final opacity =
                      (enterT.clamp(0.0, 1.0) * (1.0 - dismissT) * dragFade)
                          .clamp(0.0, 1.0);
                  return Transform.translate(
                    offset: Offset(tx, 0),
                    child: Opacity(opacity: opacity, child: child),
                  );
                },
                child: GestureDetector(
                  onHorizontalDragStart: (_) => _autoDismissTimer?.cancel(),
                  onHorizontalDragUpdate: (details) {
                    if (_dismissing) return;
                    setState(() {
                      final next = _dragOffsetX + details.delta.dx;
                      _dragOffsetX = next > 0 ? next * 0.25 : next;
                    });
                  },
                  onHorizontalDragEnd: (details) {
                    if (_dismissing) return;
                    final velocity = details.velocity.pixelsPerSecond.dx;
                    if (_dragOffsetX < -64.0 * dp || velocity < -450.0) {
                      _startDismiss();
                    } else {
                      setState(() => _dragOffsetX = 0.0);
                      _scheduleAutoDismiss();
                    }
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Preview thumbnail shrinking into bottom-left corner.
                      AnimatedBuilder(
                        animation: _entrance,
                        builder: (context, preview) {
                          final t = AndroidInterpolators.emphasizedDecelerate
                              .transform(_entrance.value);
                          final scale = reducedMotion
                              ? 1.0
                              : lerpDouble(2.1, 1.0, t)!;
                          final dx = reducedMotion
                              ? 0.0
                              : lerpDouble(56.0 * dp, 0.0, t)!;
                          final dy = reducedMotion
                              ? 0.0
                              : lerpDouble(-110.0 * dp, 0.0, t)!;
                          return Transform.translate(
                            offset: Offset(dx, dy),
                            child: Transform.scale(
                              scale: scale,
                              alignment: Alignment.bottomLeft,
                              child: preview,
                            ),
                          );
                        },
                        child: GestureDetector(
                          onTap: _openScreenshot,
                          child: Container(
                            padding: EdgeInsets.all(4.0 * dp),
                            decoration: BoxDecoration(
                              color: scheme.surfaceBright,
                              borderRadius: BorderRadius.circular(16.0 * dp),
                              boxShadow: _elevation(dp),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12.0 * dp),
                              child: SizedBox(
                                key: _previewKey,
                                width: previewWidth,
                                height: previewHeight,
                                child: _imageBytes != null
                                    ? Image.memory(
                                        _imageBytes!,
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true,
                                      )
                                    : ColoredBox(
                                        color: scheme.surfaceContainerHighest,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // actions_container_background: the preview's frame
                      // sits right on it.
                      AnimatedBuilder(
                        animation: _entrance,
                        builder: (context, shelf) {
                          final raw = ((_entrance.value - 0.20) / 0.80).clamp(
                            0.0,
                            1.0,
                          );
                          final t = AndroidInterpolators.standardDecelerate
                              .transform(raw);
                          return Transform.translate(
                            offset: Offset(
                              0,
                              reducedMotion ? 0.0 : (1.0 - t) * 14.0 * dp,
                            ),
                            child: Opacity(opacity: t, child: shelf),
                          );
                        },
                        child: Container(
                          padding: EdgeInsets.all(8.0 * dp),
                          decoration: BoxDecoration(
                            color: scheme.surfaceBright,
                            borderRadius: BorderRadius.circular(20.0 * dp),
                            boxShadow: _elevation(dp),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Android's share sheet: only while LarksDroid
                              // runs.
                              if (sharing) ...[
                                _ShelfChip(
                                  icon: screenshotShareIcon,
                                  scheme: scheme,
                                  dp: dp,
                                  onTap: _shareScreenshot,
                                ),
                                SizedBox(width: 8.0 * dp),
                              ],
                              _ShelfChip(
                                icon: screenshotEditIcon,
                                scheme: scheme,
                                dp: dp,
                                onTap: _openScreenshot,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (flashActive)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _flashAlpha,
                builder: (context, _) {
                  final peak = reducedMotion ? 0.35 : 0.75;
                  return ColoredBox(
                    color: const Color(0xFFFFFFFF)
                        .withValues(alpha: _flashAlpha.value * peak),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// The shelf's 4 dp elevation.
List<BoxShadow> _elevation(double dp) => [
  BoxShadow(
    color: const Color(0x29000000),
    blurRadius: 6.0 * dp,
    offset: Offset(0, 2.0 * dp),
  ),
];

/// An icon-only shelf_action_chip: a 48 dp circle on `secondary` with a
/// 24 sp icon in `onSecondary` (12 dp padding all round).
class _ShelfChip extends StatelessWidget {
  const _ShelfChip({
    required this.icon,
    required this.scheme,
    required this.dp,
    required this.onTap,
  });

  final String icon;
  final ColorScheme scheme;
  final double dp;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.textScalerOf(context).scale(24) * dp;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(12.0 * dp),
        decoration: BoxDecoration(
          color: scheme.secondary,
          shape: BoxShape.circle,
        ),
        child: SvgPicture.string(
          icon,
          width: size,
          height: size,
          colorFilter: ColorFilter.mode(scheme.onSecondary, BlendMode.srcIn),
        ),
      ),
    );
  }
}

/// ic_screenshot_share.
const screenshotShareIcon =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path d="'
    'M36,32.17c-1.52,0 -2.89,0.59 -3.93,1.54L17.82,25.4c0.11,-0.45 0.18,-0.92 '
    '0.18,-1.4s-0.07,-0.95 -0.18,-1.4l14.1,-8.23c1.07,1 2.5,1.62 4.08,1.62 '
    '3.31,0 6,-2.69 6,-6s-2.69,-6 -6,-6 -6,2.69 -6,6c0,0.48 0.07,0.95 '
    '0.18,1.4l-14.1,8.23c-1.07,-1 -2.5,-1.62 -4.08,-1.62 -3.31,0 -6,2.69 '
    '-6,6s2.69,6 6,6c1.58,0 3.01,-0.62 4.08,-1.62l14.25,8.31c-0.1,0.42 '
    '-0.16,0.86 -0.16,1.31 0,3.22 2.61,5.83 5.83,5.83s5.83,-2.61 '
    '5.83,-5.83 -2.61,-5.83 -5.83,-5.83z"/></svg>';

/// ic_screenshot_edit.
const screenshotEditIcon =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="'
    'M20.41,4.94l-1.35,-1.35c-0.78,-0.78 -2.05,-0.78 -2.83,0l0,0L3,16.82V21h4.18'
    'L20.41,7.77C21.2,6.99 21.2,5.72 20.41,4.94zM6.41,19.06L5,19v-1.36l9.82,'
    '-9.82l1.41,1.41L6.41,19.06z"/></svg>';
