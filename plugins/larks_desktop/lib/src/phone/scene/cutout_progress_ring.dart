import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/tokens.dart' show ShellText;

import '../../core/android_text_scaler.dart';
import '../../core/motion/android_motion.dart';
import '../../core/state/reference_shell_metrics.dart';
import '../shade/dynamic_bar_colors.dart';
import '../theme/phone_scheme.dart';
import 'cutout_ring_model.dart';
import 'display_cutout_layer.dart';

/// EvolutionX's Cutout progress ring: around the camera, over everything on
/// the phone, for downloads, else the battery, else the music. Values and
/// behaviour after CutoutRingView in Evolution-X/frameworks_base
/// (Apache-2.0).
class CutoutProgressRing extends ConsumerWidget {
  const CutoutProgressRing({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(shellSettingsProvider.select((s) => s.statusBar.cutoutProgress))
      ? const _Ring()
      : const SizedBox.shrink();
}

enum _Source { download, charging, battery, music }

class _Ring extends ConsumerStatefulWidget {
  const _Ring();

  @override
  ConsumerState<_Ring> createState() => _RingState();
}

class _RingState extends ConsumerState<_Ring> with TickerProviderStateMixin {
  final CutoutRingDownloads _downloads = CutoutRingDownloads();
  final Stopwatch _clock = Stopwatch()..start();
  final _Repaint _frames = _Repaint();

  /// Runs only while a finish or an error plays.
  late final Ticker _ticker = createTicker((_) => _tick());

  /// The battery ring's level, 0 to 100.
  late final AnimationController _level = AnimationController(
    vsync: this,
    upperBound: 100,
  );

  /// One pulse of the charging ring: in and back out.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: androidDuration(1800),
  )..addStatusListener(_pulsed);
  Timer? _pulseGap;
  bool _pulsing = false;

  Timer? _wake;
  Timer? _music;
  StreamSubscription<bool>? _ambientChanges;
  bool _ambient = false;
  double? _levelTarget;
  _Source? _source;

  int get _now => _clock.elapsedMilliseconds;

  ShellStatusBarSettings get _settings =>
      ref.read(shellSettingsProvider).statusBar;

  CutoutFinish get _finish {
    final s = _settings;
    return CutoutFinish(
      style: s.cutoutFinishStyle,
      holdMs: s.cutoutFinishHoldMs,
      exitMs: s.cutoutFinishExitMs,
      pulse: s.cutoutFinishPulse,
    );
  }

  @override
  void initState() {
    super.initState();
    final bridge = ref.read(larksBridgeProvider);
    _ambient = bridge.ambientDisplayActive;
    _ambientChanges = bridge.ambientDisplay.listen((on) {
      if (on != _ambient) setState(() => _ambient = on);
    });
    ref.listenManual(
      desktopNotificationsProvider,
      _notified,
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    unawaited(_ambientChanges?.cancel());
    _wake?.cancel();
    _music?.cancel();
    _pulseGap?.cancel();
    _ticker.dispose();
    _level.dispose();
    _pulse.dispose();
    _frames.dispose();
    super.dispose();
  }

  void _notified(
    DesktopNotificationsState? before,
    DesktopNotificationsState now,
  ) {
    if (before != null && identical(before.active, now.active)) return;
    final settings = _settings;
    _downloads.update(
      [
        for (final n in now.active.values)
          // A volume or brightness pop-up is no download.
          if (n.hasProgress &&
              !n.progressIndeterminate &&
              !n.groupSummary &&
              !n.transient)
            CutoutRingItem(
              id: n.id,
              app: n.appPackage.isEmpty ? n.appName : n.appPackage,
              progress: n.progress.clamp(0, 100),
              label: n.summary,
            ),
      ],
      dismissed: before?.pendingDismissals ?? const {},
      now: _now,
      minimumMs: settings.cutoutMinimumTime ? settings.cutoutMinimumMs : 0,
    );
    _follow();
    if (before != null) setState(() {});
  }

  /// Sets the timer and the ticker to what the downloads do next.
  void _follow() {
    _wake?.cancel();
    _wake = null;
    final now = _now;
    if (_downloads.nextChange(now) case final next?) {
      _wake = Timer(Duration(milliseconds: math.max(1, next - now)), () {
        _advance();
        _follow();
        if (mounted) setState(() {});
      });
    }
    final plays =
        _downloads.phase == CutoutRingPhase.finishing ||
        _downloads.phase == CutoutRingPhase.error;
    if (plays && !_ticker.isActive) {
      unawaited(_ticker.start());
    } else if (!plays && _ticker.isActive) {
      _ticker.stop();
    }
  }

  bool _advance() => _downloads.advance(
    _now,
    finishMs: androidDuration(_finish.durationMs).inMilliseconds,
    errorMs: androidDuration(cutoutErrorMs).inMilliseconds,
  );

  void _tick() {
    if (_advance()) {
      _follow();
      setState(() {});
    } else {
      _frames.repaint();
    }
  }

  void _pulsed(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    // The whole level stands between two pulses.
    _pulse.value = 0;
    _pulseGap = Timer(const Duration(milliseconds: 1500), () {
      if (_pulsing) unawaited(_pulse.forward(from: 0));
    });
  }

  void _setPulsing(bool on) {
    if (_pulsing == on) return;
    _pulsing = on;
    _pulseGap?.cancel();
    if (on) {
      unawaited(_pulse.forward(from: 0));
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  void _setLevel(double? level, {required bool charging}) {
    if (_levelTarget == level) return;
    final fresh = _levelTarget == null;
    _levelTarget = level;
    if (level == null) {
      _level
        ..stop()
        ..value = 0;
      return;
    }
    if (fresh) _level.value = 0;
    unawaited(
      _level.animateTo(
        level,
        duration: androidDuration(cutoutLevelMs(_level.value, level)),
        curve: charging ? Curves.linear : Curves.decelerate,
      ),
    );
  }

  void _setMusic(bool on) {
    if (on == (_music != null)) return;
    _music?.cancel();
    // Half a second is less than a pixel of most songs.
    _music = on
        ? Timer.periodic(
            const Duration(milliseconds: 500),
            (_) => _frames.repaint(),
          )
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(shellSettingsProvider.select((x) => x.statusBar));
    final battery = ref.watch(batteryProvider);
    final capacity = battery.capacity?.clamp(0, 100).toDouble();
    final plugged = battery.charging || battery.full;
    final media = s.cutoutMusicRing
        ? ref.watch(mediaPlaybackProvider).value
        : null;
    final playing =
        media != null &&
        media.available &&
        media.playing &&
        media.length > Duration.zero;

    // Not on the always-on display, where it would burn in.
    final source = _ambient
        ? null
        : _downloads.shows(_now)
        ? _Source.download
        : plugged && s.cutoutChargingRing && capacity != null
        ? _Source.charging
        : !plugged && s.cutoutBatteryRing && capacity != null
        ? _Source.battery
        : playing
        ? _Source.music
        : null;
    final charging = source == _Source.charging;
    if (_source != source) {
      // A battery ring fills up anew each time it comes.
      if (source == _Source.charging || source == _Source.battery) {
        _levelTarget = null;
      }
      _source = source;
    }
    _setLevel(
      charging || source == _Source.battery ? capacity : null,
      charging: charging,
    );
    _setPulsing(charging && s.cutoutChargingPulse);
    _setMusic(source == _Source.music);
    if (source == null) return const SizedBox.shrink();

    final scheme = phoneSchemeOf(context);
    final dark = scheme.brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final dp = math.max(1.0, androidDp(size.shortestSide));
    // On the lock screen a file's name is as private as its notification.
    final named =
        s.cutoutShowFilename &&
        (!ref.watch(authenticationProvider.select((a) => a.locked)) ||
            ref.watch(
              desktopNotificationsProvider.select(
                (n) => n.lockPreview == NotificationPreviewMode.full,
              ),
            ));

    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: size,
          painter: _RingPainter(
            state: this,
            source: source,
            settings: s,
            dp: dp,
            bounds: _bounds(s, size, dp, phoneQuarterTurns(ref)),
            color: switch (s.cutoutRingColorMode) {
              0 =>
                dark
                    ? Color.lerp(scheme.primary, const Color(0xFFFFFFFF), 0.5)!
                    : scheme.primary,
              1 => _rainbow.first,
              _ => Color(s.cutoutRingColor),
            },
            musicColor: source == _Source.music
                ? _musicColor(s, media!.artUrl, scheme.primary, dark: dark)
                : null,
            media: media,
            named: named,
            text: MediaQuery.textScalerOf(context),
            repaint: Listenable.merge([_frames, _level, _pulse]),
          ),
        ),
      ),
    );
  }

  Color _musicColor(
    ShellStatusBarSettings s,
    String art,
    Color accent, {
    required bool dark,
  }) {
    if (s.cutoutMusicColorMode == 3) return Color(s.cutoutMusicColor);
    final picked = switch (s.cutoutMusicColorMode) {
      0 => ref.watch(_artMeanProvider(art)).value,
      2 => ref.watch(_artSwatchProvider(art)).value,
      _ => null,
    };
    // MusicRingColorManager.ensureVisible.
    final hsl = HSLColor.fromColor(picked ?? accent);
    if (dark && hsl.lightness < 0.45) return hsl.withLightness(0.55).toColor();
    if (!dark && hsl.lightness > 0.65) return hsl.withLightness(0.45).toColor();
    return hsl.toColor();
  }

  /// Where the ring runs, on the screen as it is turned; it stays at the
  /// phone's own top edge, with the camera.
  static ({Rect ring, Rect cutout}) _bounds(
    ShellStatusBarSettings s,
    Size size,
    double dp,
    int turns,
  ) {
    final upright = turns.isOdd ? size.flipped : size;
    final cutout = switch (ReferenceShellMetrics.cutout) {
      // Its second notch is at the other end of the phone.
      DisplayCutout.double => DisplayCutout.wide,
      final cutout => cutout,
    };
    final shape = DisplayCutoutPainter.paints(cutout)
        ? DisplayCutoutPainter.shape(
            cutout,
            upright.width / dp,
            upright.height / dp,
          ).getBounds()
        // A phone without one gets a circle in the middle.
        : Rect.fromCircle(
            center: Offset(upright.width / dp / 2, 30),
            radius: 15,
          );
    final gap = s.cutoutRingGap / 1000;
    var half = Size(shape.width, shape.height) * (gap / 2);
    final cutoutHalf = half;
    if (!s.cutoutPill) half = Size.square(half.longestSide);
    half = Size(
      half.width * s.cutoutScaleX / 1000,
      half.height * s.cutoutScaleY / 1000,
    );
    Offset turned(Offset p) => switch (turns) {
      1 => Offset(p.dy, size.height - p.dx),
      2 => Offset(size.width - p.dx, size.height - p.dy),
      3 => Offset(size.width - p.dy, p.dx),
      _ => p,
    };
    Rect around(Offset center, Size half) {
      final at = turned(center * dp);
      final h = (turns.isOdd ? half.flipped : half) * dp;
      return Rect.fromCenter(
        center: at,
        width: h.width * 2,
        height: h.height * 2,
      );
    }

    return (
      ring: around(
        shape.center + Offset(s.cutoutOffsetX / 10, s.cutoutOffsetY / 10),
        half,
      ),
      cutout: around(shape.center, cutoutHalf),
    );
  }
}

class _Repaint extends ChangeNotifier {
  void repaint() => notifyListeners();
}

const List<Color> _rainbow = [
  Color(0xFFFF0000),
  Color(0xFFFF7F00),
  Color(0xFFFFFF00),
  Color(0xFF00FF00),
  Color(0xFF00FFFF),
  Color(0xFF0000FF),
  Color(0xFF8B00FF),
  Color(0xFFFF0000),
];

String? _artPath(String url) {
  if (url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  if (uri.scheme == 'file') return uri.toFilePath();
  return uri.scheme.isEmpty && url.startsWith('/') ? url : null;
}

/// "Album icon color": the picture's mean.
final _artMeanProvider = FutureProvider.autoDispose.family<Color?, String>((
  ref,
  url,
) async {
  final path = _artPath(url);
  final pixels = path == null ? null : await imagePixels(path, 24);
  if (pixels == null || pixels.length < 4) return null;
  var r = 0, g = 0, b = 0;
  for (var i = 0; i + 3 < pixels.length; i += 4) {
    r += pixels[i];
    g += pixels[i + 1];
    b += pixels[i + 2];
  }
  final n = pixels.length ~/ 4;
  return Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n);
});

/// "Album art": the picture's liveliest colour that is neither grey, near
/// black nor near white.
final _artSwatchProvider = FutureProvider.autoDispose.family<Color?, String>((
  ref,
  url,
) async {
  final path = _artPath(url);
  final pixels = path == null ? null : await imagePixels(path, 64);
  if (pixels == null) return null;
  final palette = SmallPalette(pixels);
  for (final color in [
    palette.vibrant,
    palette.muted,
    palette.dominant,
    palette.darkVibrant,
    palette.darkMuted,
  ]) {
    if (color == null) continue;
    final hsl = HSLColor.fromColor(color);
    if (hsl.saturation >= 0.25 &&
        hsl.lightness >= 0.15 &&
        hsl.lightness <= 0.9) {
      return color;
    }
  }
  return palette.dominant;
});

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.state,
    required this.source,
    required this.settings,
    required this.dp,
    required ({Rect ring, Rect cutout}) bounds,
    required this.color,
    required this.musicColor,
    required this.media,
    required this.named,
    required this.text,
    required Listenable repaint,
  }) : ring = bounds.ring,
       cutout = bounds.cutout,
       super(repaint: repaint);

  final _RingState state;
  final _Source source;
  final ShellStatusBarSettings settings;
  final double dp;

  /// The ring's box, and the cutout's it was made from.
  final Rect ring;
  final Rect cutout;
  final Color color;
  final Color? musicColor;
  final MprisPlaybackState? media;
  final bool named;
  final TextScaler text;

  double get _stroke => settings.cutoutStrokeWidth / 10 * dp;
  double get _opacity => settings.cutoutOpacity / 100;

  Paint _line(Color color, double alpha, [double? width]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width ?? _stroke
    ..color = color.withValues(alpha: color.a * alpha.clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    switch (source) {
      case _Source.download:
        _paintDownload(canvas);
      case _Source.charging || _Source.battery:
        _paintBattery(canvas);
      case _Source.music:
        _paintMusic(canvas);
    }
  }

  void _paintBattery(Canvas canvas) {
    _background(canvas);
    final level = state._level.value;
    final paint = _line(Color(cutoutBatteryColor(level)), _opacity);
    if (source == _Source.battery) {
      _arc(canvas, level / 100, clockwise: true, paint: paint);
      return;
    }
    // From the bottom up both sides.
    final pulse = state._pulse;
    final out = pulse.isAnimating ? cutoutPulse(pulse.value) : 1.0;
    final sweep = math.pi * (level / 100 * out).clamp(0.0, 1.0);
    if (sweep <= 0) return;
    canvas.drawArc(ring, math.pi / 2 - sweep, sweep * 2, false, paint);
  }

  void _paintMusic(Canvas canvas) {
    _background(canvas);
    final media = this.media!;
    final done =
        media.positionAt(DateTime.now()).inMicroseconds /
        media.length.inMicroseconds;
    _arc(
      canvas,
      done.clamp(0.0, 1.0),
      clockwise: settings.cutoutMusicClockwise,
      paint: _line(
        musicColor!,
        settings.cutoutMusicOpacity / 100,
        settings.cutoutMusicStrokeWidth / 10 * dp,
      ),
    );
  }

  void _paintDownload(Canvas canvas) {
    final downloads = state._downloads;
    final elapsed = downloads.elapsed(state._now) / androidAnimatorScale;
    if (downloads.phase == CutoutRingPhase.error) {
      canvas.drawPath(
        _outline(),
        _line(
          Color(settings.cutoutErrorColor),
          cutoutErrorAlpha(elapsed),
          _stroke * 1.5,
        ),
      );
      return;
    }

    final finishing = downloads.phase == CutoutRingPhase.finishing;
    final frame = finishing ? state._finish.at(elapsed) : null;
    if (frame != null && frame.scale != 1) {
      canvas
        ..save()
        ..translate(cutout.center.dx, cutout.center.dy)
        ..scale(frame.scale)
        ..translate(-cutout.center.dx, -cutout.center.dy);
    }
    final alpha = _opacity * (frame?.alpha ?? 1);
    if (frame != null) {
      final flash = settings.cutoutFinishFlash
          ? Color(settings.cutoutFlashColor)
          : Color.lerp(color, const Color(0xFFFFFFFF), frame.flash)!;
      final shown = Color.lerp(color, flash, frame.flash)!;
      final paint = _line(shown, alpha);
      if (settings.cutoutFinishStyle == 1) {
        _segments(canvas, frame, paint);
      } else {
        final outline = _outline();
        _glow(canvas, outline, shown, alpha);
        canvas.drawPath(outline, paint);
      }
    } else {
      final progress = downloads.progress;
      if (progress < 100) _background(canvas);
      final paint = _line(color, alpha);
      if (settings.cutoutRingColorMode == 1) {
        paint.shader = const SweepGradient(
          colors: _rainbow,
          transform: GradientRotation(-math.pi / 2),
        ).createShader(ring);
      }
      _arc(
        canvas,
        cutoutEased(progress / 100, settings.cutoutEasing),
        clockwise: settings.cutoutClockwise,
        paint: paint,
        glow: (color, alpha),
      );
      if (progress < 100) _labels(canvas, downloads);
    }
    if (settings.cutoutBadge && downloads.count > 1) {
      _badge(canvas, downloads.count);
    }
    if (frame != null && frame.scale != 1) canvas.restore();
  }

  void _background(Canvas canvas) {
    if (!settings.cutoutBgRing) return;
    canvas.drawPath(
      _outline(),
      _line(
        Color(settings.cutoutBgRingColor),
        settings.cutoutBgRingOpacity / 100,
      ),
    );
  }

  /// The whole ring, from its top on and clockwise.
  Path _outline() {
    if (!settings.cutoutPill) {
      return Path()
        ..addArc(ring, -math.pi / 2, 2 * math.pi - 1e-4)
        ..close();
    }
    final r = ring.shortestSide / 2;
    return Path()
      ..moveTo(ring.center.dx, ring.top)
      ..lineTo(ring.right - r, ring.top)
      ..arcToPoint(Offset(ring.right, ring.top + r), radius: Radius.circular(r))
      ..lineTo(ring.right, ring.bottom - r)
      ..arcToPoint(
        Offset(ring.right - r, ring.bottom),
        radius: Radius.circular(r),
      )
      ..lineTo(ring.left + r, ring.bottom)
      ..arcToPoint(
        Offset(ring.left, ring.bottom - r),
        radius: Radius.circular(r),
      )
      ..lineTo(ring.left, ring.top + r)
      ..arcToPoint(Offset(ring.left + r, ring.top), radius: Radius.circular(r))
      ..close();
  }

  void _arc(
    Canvas canvas,
    double fraction, {
    required bool clockwise,
    required Paint paint,
    (Color, double)? glow,
  }) {
    if (fraction <= 0) return;
    final Path path;
    if (fraction >= 1) {
      path = _outline();
    } else if (settings.cutoutPill) {
      final metric = _outline().computeMetrics().firstOrNull;
      if (metric == null) return;
      final length = metric.length * fraction;
      path = clockwise
          ? metric.extractPath(0, length)
          : metric.extractPath(metric.length - length, metric.length);
    } else {
      path = Path()
        ..addArc(
          ring,
          -math.pi / 2,
          2 * math.pi * fraction * (clockwise ? 1 : -1),
        );
    }
    if (glow != null) _glow(canvas, path, glow.$1, glow.$2);
    canvas.drawPath(path, paint);
  }

  void _glow(Canvas canvas, Path path, Color color, double alpha) {
    if (!settings.cutoutGlow) return;
    canvas.drawPath(
      path,
      _line(color, alpha)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          Shadow.convertRadiusToSigma(settings.cutoutGlowRadius / 10 * dp),
        ),
    );
  }

  void _segments(Canvas canvas, CutoutFinishFrame frame, Paint paint) {
    final metric = _outline().computeMetrics().firstOrNull;
    if (metric == null) return;
    final shine = _line(
      Color(settings.cutoutFlashColor),
      frame.alpha,
      _stroke * 1.2,
    );
    const share = 360 / CutoutFinish.segments;
    for (var i = 0; i < CutoutFinish.segments; i++) {
      final from = metric.length * i / CutoutFinish.segments;
      canvas.drawPath(
        metric.extractPath(
          from,
          from + metric.length / CutoutFinish.segments * (share - 6) / share,
        ),
        frame.segment >= 0 && (i == frame.segment || i == frame.segment - 1)
            ? shine
            : paint,
      );
    }
  }

  TextPainter _words(String words, int size, {required bool bold}) =>
      TextPainter(
        text: TextSpan(
          text: words,
          style: ShellText.base.copyWith(
            fontFamily: ShellText.clockFontFamily,
            fontSize: text.scale(size / 10 * dp),
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            color: color.withValues(alpha: _opacity),
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();

  void _labels(Canvas canvas, CutoutRingDownloads downloads) {
    if (settings.cutoutShowPercent) {
      final words = _words(
        '${downloads.progress}%',
        settings.cutoutPercentSize,
        bold: settings.cutoutPercentBold,
      );
      _place(canvas, words, settings.cutoutPercentPosition, centered: true);
    }
    final label = downloads.label;
    if (named && label != null && downloads.count <= 1) {
      final words = _words(
        cutoutTruncated(
          label,
          settings.cutoutFilenameLength,
          settings.cutoutFilenameTruncation,
        ),
        settings.cutoutFilenameSize,
        bold: settings.cutoutFilenameBold,
      );
      _place(canvas, words, settings.cutoutFilenamePosition, centered: false);
    }
  }

  /// labelXY. The percentage is centred on its corner there; a name runs
  /// away from the ring instead of over it, where EvolutionX lets it.
  void _place(
    Canvas canvas,
    TextPainter words,
    int position, {
    required bool centered,
  }) {
    final pad = 4 * dp;
    final baseline = words.computeDistanceToActualBaseline(
      ui.TextBaseline.alphabetic,
    );
    final width = words.width;
    final height = text.scale(
      (centered ? settings.cutoutPercentSize : settings.cutoutFilenameSize) /
          10 *
          dp,
    );
    final x = switch (position) {
      0 => ring.right + pad,
      1 => ring.left - pad - width,
      2 || 3 => ring.center.dx - width / 2,
      4 || 6 => ring.right + pad - (centered ? width / 2 : 0),
      _ => ring.left - pad - (centered ? width / 2 : width),
    };
    final y = switch (position) {
      0 || 1 => ring.center.dy + height / 3,
      2 || 4 || 5 => ring.top - pad,
      _ => ring.bottom + height + pad,
    };
    words
      ..paint(canvas, Offset(x, y - baseline))
      ..dispose();
  }

  void _badge(Canvas canvas, int count) {
    Color toned(double Function(double lightness) change) {
      final hsl = HSLColor.fromColor(color);
      return hsl.withLightness(change(hsl.lightness).clamp(0, 1)).toColor();
    }

    final size = settings.cutoutBadgeSize / 10 * dp;
    final words = TextPainter(
      text: TextSpan(
        text: '$count',
        style: ShellText.base.copyWith(
          fontFamily: ShellText.clockFontFamily,
          fontSize: size,
          fontWeight: FontWeight.w700,
          color:
              (color.computeLuminance() > 0.4
                      ? const Color(0xFFFFFFFF)
                      : toned((l) => l + (1 - l) * 0.8))
                  .withValues(alpha: _opacity),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Rect.fromLTWH(
      0,
      0,
      math.max(words.width + 12 * dp, 20 * dp),
      size + 6 * dp,
    );
    final at = box.shift(
      Offset(
        cutout.center.dx +
            settings.cutoutBadgeOffsetX / 10 * dp -
            box.width / 2,
        cutout.bottom + (4 + settings.cutoutBadgeOffsetY / 10) * dp,
      ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(at, Radius.circular(at.height / 2)),
      Paint()
        ..color = toned((l) => l * 0.25)
            .withValues(alpha: _opacity * 230 / 255),
    );
    words
      ..paint(canvas, at.center - Offset(words.width / 2, words.height / 2))
      ..dispose();
  }

  // Built again only when something it shows changed.
  @override
  bool shouldRepaint(_RingPainter old) => true;
}
