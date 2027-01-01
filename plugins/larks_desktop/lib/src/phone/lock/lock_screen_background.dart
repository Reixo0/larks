part of 'lock_screen_layer.dart';

class _LockBackdrop extends ConsumerStatefulWidget {
  const _LockBackdrop({
    this.output,
    this.onPainted,
    this.ambient = kAlwaysDismissedAnimation,
  });

  final DisplayOutput? output;

  /// Reports the whole backdrop, blur and dim included, after it or the
  /// wallpaper inside it repaints.
  final ValueChanged<RenderRepaintBoundary>? onPainted;

  final Animation<double> ambient;

  @override
  ConsumerState<_LockBackdrop> createState() => _LockBackdropState();
}

class _LockBackdropState extends ConsumerState<_LockBackdrop> {
  final _boundary = GlobalKey();

  /// The wallpaper repaints within its own boundary, which leaves this one's
  /// paint untouched.
  void _wallpaperPainted(RenderRepaintBoundary _) {
    final boundary = _boundary.currentContext?.findRenderObject();
    if (boundary is RenderRepaintBoundary) widget.onPainted?.call(boundary);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(
      shellSettingsProvider.select((value) => value.lockScreen),
    );
    final output = widget.output;
    final onPainted = widget.onPainted;
    return _PaintedBoundary(
      key: _boundary,
      onPainted: onPainted,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _LockFillPainter(color: context.shellColors.background),
          ),
          if (settings.useSystemWallpaper)
            ClipRect(
              child: ImageFiltered(
                key: ValueKey<String>(
                  output == null
                      ? 'lock-wallpaper-blur'
                      : 'lock-wallpaper-blur-${output.monitorId}',
                ),
                imageFilter: ImageFilter.blur(
                  sigmaX: settings.blurRadius,
                  sigmaY: settings.blurRadius,
                  // The lock wallpaper fills the output. Clamping keeps the
                  // blur kernel from sampling transparent pixels beyond that
                  // boundary and exposing a bright halo around the display.
                  tileMode: TileMode.clamp,
                ),
                child: output == null
                    ? ShellWallpaper(
                        lock: true,
                        onPainted: onPainted == null ? null : _wallpaperPainted,
                      )
                    : ShellOutputWallpaper(output: output, lock: true),
              ),
            ),
          CustomPaint(
            painter: _LockFillPainter(
              color: ShellMediaColors.darkness.withValues(
                alpha: settings.dimAmount,
              ),
            ),
          ),
          if (output == null && settings.mediaArt)
            _LockMediaArtBackdrop(settings: settings, ambient: widget.ambient),
        ],
      ),
    );
  }
}

/// Android's scrim behind the lock screen's content (ScrimController's
/// KEYGUARD_SCRIM_ALPHA): it darkens any wallpaper by a fifth, so the clock
/// and the icons read over it. The always-on display and the PIN's page have
/// darkness of their own.
class _KeyguardScrimPainter extends CustomPainter {
  _KeyguardScrimPainter({
    this.ambient = kAlwaysDismissedAnimation,
    this.bouncer = kAlwaysDismissedAnimation,
  }) : super(repaint: Listenable.merge([ambient, bouncer]));

  static const double alpha = 0.2;

  final Animation<double> ambient;
  final Animation<double> bouncer;

  @override
  void paint(Canvas canvas, Size size) {
    final shown =
        (1 - ambient.value).clamp(0.0, 1.0) *
        (1 - bouncer.value).clamp(0.0, 1.0);
    if (shown <= 0) return;
    // Round-rect geometry, as in _LockFillPainter.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(0.01)),
      Paint()..color = const Color(0xFF000000).withValues(alpha: alpha * shown),
    );
  }

  @override
  bool shouldRepaint(_KeyguardScrimPainter old) =>
      old.ambient != ambient || old.bouncer != bouncer;
}

/// EvolutionX's Media cover art on the lock screen (`ls_media_art_enabled`):
/// cross-fades the playing track's album art over the lock wallpaper with
/// configurable filter (none/blur/grayscale/grayscale+blur/tint), fade scrim,
/// blur strength, and optional AOD display.
class _LockMediaArtBackdrop extends ConsumerWidget {
  const _LockMediaArtBackdrop({required this.settings, required this.ambient});

  final ShellLockScreenSettings settings;
  final Animation<double> ambient;

  static const ColorFilter _grayscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  /// Android MediaViewController sepia: saturation 0, then +30 R / +20 G / -10 B.
  static const ColorFilter _sepia = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 30, //
    0.2126, 0.7152, 0.0722, 0, 20, //
    0.2126, 0.7152, 0.0722, 0, -10, //
    0, 0, 0, 1, 0, //
  ]);

  /// Android MediaViewController invert.
  static const ColorFilter _invert = ColorFilter.matrix(<double>[
    -1, 0, 0, 0, 255, //
    0, -1, 0, 0, 255, //
    0, 0, -1, 0, 255, //
    0, 0, 0, 1, 0, //
  ]);

  static ImageProvider<Object>? _imageFor(String url) {
    if (url.isEmpty) return null;
    if (url.startsWith('file://')) {
      final path = Uri.tryParse(url)?.toFilePath();
      if (path != null && path.isNotEmpty) return FileImage(File(path));
      return null;
    }
    if (url.startsWith('/')) return FileImage(File(url));
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return NetworkImage(url);
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = ref.watch(mediaCardProvider);
    final playing =
        card != null && card.playback.status == MprisPlaybackStatus.playing;
    final artUrl = playing ? card.playback.artUrl : '';
    final provider = _imageFor(artUrl);
    final scheme = phoneSchemeOf(context);
    // Android ls_media_art_filter: 0 none, 1 blur, 2 grayscale, 3 sepia,
    // 4 tint (accent alpha 150 SRC_ATOP), 5 invert, 6 grayscale + blur.
    final filter = settings.mediaArtFilter;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final blurRadius = dpr > 0 ? settings.mediaArtBlur / dpr : 0.0;
    final blurSigma = (filter == 1 || filter == 6) && blurRadius > 0
        ? 0.57735 * blurRadius + 0.5
        : 0.0;
    final ColorFilter? colorFilter = switch (filter) {
      2 || 6 => _grayscale,
      3 => _sepia,
      4 => ColorFilter.mode(scheme.primary.withAlpha(150), BlendMode.srcATop),
      5 => _invert,
      _ => null,
    };
    // Android's art lies over the lock screen's scrim, ours under it.
    final fadeAlpha =
        (1 -
                (1 - settings.mediaArtFade / 100.0) /
                    (1 - _KeyguardScrimPainter.alpha))
            .clamp(0.0, 1.0);
    final aodDim = (settings.mediaArtAodDim / 100.0).clamp(0.0, 1.0);

    Widget art;
    if (provider == null) {
      art = const SizedBox.shrink(key: ValueKey<String>('no-art'));
    } else {
      final image = _LockArt(
        image: provider,
        blurSigma: blurSigma > 0.1 ? blurSigma : 0,
        colorFilter: colorFilter,
      );
      art = Stack(
        key: ValueKey<String>(artUrl),
        fit: StackFit.expand,
        children: [
          image,
          if (fadeAlpha > 0)
            ColoredBox(
              color: const Color(0xFF000000).withValues(alpha: fadeAlpha),
            ),
        ],
      );
    }

    return AnimatedBuilder(
      animation: ambient,
      builder: (context, child) {
        final aodOpacity = settings.mediaArtAod ? aodDim : 0.0;
        final opacity = ui.lerpDouble(1.0, aodOpacity, ambient.value) ?? 1.0;
        if (opacity <= 0.001) return const SizedBox.shrink();
        return Opacity(opacity: opacity, child: child);
      },
      child: AnimatedSwitcher(
        duration: androidDuration(350),
        switchInCurve: AndroidInterpolators.fastOutSlowIn,
        switchOutCurve: AndroidInterpolators.fastOutSlowIn,
        child: art,
      ),
    );
  }
}

/// The album art over the whole screen, blurred once instead of in every
/// frame. Impeller fades a blur out towards the edges of what it blurs,
/// clamped or not, and shows what is below: so the art goes on beyond the
/// screen, and only its even middle is kept.
class _LockArt extends StatefulWidget {
  const _LockArt({
    required this.image,
    required this.blurSigma,
    required this.colorFilter,
  });

  final ImageProvider<Object> image;
  final double blurSigma;
  final ColorFilter? colorFilter;

  @override
  State<_LockArt> createState() => _LockArtState();
}

class _LockArtState extends State<_LockArt> {
  late final _listener = ImageStreamListener(_came, onError: (_, _) {});
  ImageStream? _stream;
  ImageInfo? _art;

  /// The art as it is shown, at one pixel to a logical one if blurred.
  ui.Image? _drawn;
  Size _drawnSize = Size.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(_LockArt old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _resolve();
    if (old.blurSigma != widget.blurSigma ||
        old.colorFilter != widget.colorFilter) {
      _forget();
    }
  }

  void _resolve() {
    final stream = widget.image.resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _came(ImageInfo art, bool synchronous) {
    void take() {
      _art?.dispose();
      _art = art;
      _forget();
    }

    synchronous ? take() : setState(take);
  }

  void _forget() {
    _drawn?.dispose();
    _drawn = null;
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _art?.dispose();
    _forget();
    super.dispose();
  }

  void _paint(Canvas canvas, ui.Image art, Size size) {
    final whole = Size(art.width.toDouble(), art.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, whole, size);
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = widget.colorFilter;
    final source = Alignment.center.inscribe(
      fitted.source,
      Offset.zero & whole,
    );
    if (widget.blurSigma <= 0) {
      canvas.drawImageRect(art, source, Offset.zero & size, paint);
      return;
    }
    final cover = size.width / source.width;
    final shader = ui.ImageShader(
      art,
      TileMode.clamp,
      TileMode.clamp,
      (Matrix4.diagonal3Values(cover, cover, 1)
            ..setTranslationRaw(-source.left * cover, -source.top * cover, 0))
          .storage,
      filterQuality: FilterQuality.medium,
    );
    canvas.drawRect(
      (Offset.zero & size).inflate(widget.blurSigma * 4),
      paint
        ..shader = shader
        ..imageFilter = ImageFilter.blur(
          sigmaX: widget.blurSigma,
          sigmaY: widget.blurSigma,
          tileMode: TileMode.clamp,
        ),
    );
    shader.dispose();
  }

  /// The last blurred art, kept for the next lock: drawing it anew would
  /// hold up the animation the lock screen appears under.
  static ({
    ui.Image art,
    Size size,
    double sigma,
    ColorFilter? filter,
    ui.Image drawn,
  })?
  _kept;

  ui.Image _draw(ui.Image art, Size size) {
    final drawn = _drawn;
    if (drawn != null && _drawnSize == size) return drawn;
    _forget();
    final kept = _kept;
    if (kept != null &&
        kept.art.isCloneOf(art) &&
        kept.size == size &&
        kept.sigma == widget.blurSigma &&
        kept.filter == widget.colorFilter) {
      _drawnSize = size;
      return _drawn = kept.drawn.clone();
    }
    final recorder = ui.PictureRecorder();
    _paint(Canvas(recorder), art, size);
    final picture = recorder.endRecording();
    _drawnSize = size;
    final image = picture.toImageSync(size.width.ceil(), size.height.ceil());
    picture.dispose();
    kept?.art.dispose();
    kept?.drawn.dispose();
    _kept = (
      art: art.clone(),
      size: size,
      sigma: widget.blurSigma,
      filter: widget.colorFilter,
      drawn: image.clone(),
    );
    return _drawn = image;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final art = _art?.image;
      final size = constraints.biggest;
      if (art == null || size.isEmpty) return const SizedBox.shrink();
      if (widget.blurSigma <= 0) {
        return CustomPaint(
          painter: _LockArtPainter(art, (canvas, size) {
            _paint(canvas, art, size);
          }),
        );
      }
      return RawImage(
        image: _draw(art, size),
        width: size.width,
        height: size.height,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
      );
    },
  );
}

class _LockArtPainter extends CustomPainter {
  const _LockArtPainter(this.art, this.draw);

  final ui.Image art;
  final void Function(Canvas canvas, Size size) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(_LockArtPainter old) => true;
}

class _PaintedBoundary extends SingleChildRenderObjectWidget {
  const _PaintedBoundary({super.key, this.onPainted, super.child});

  final ValueChanged<RenderRepaintBoundary>? onPainted;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPaintedBoundary()..onPainted = onPainted;

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderPaintedBoundary).onPainted = onPainted;
  }
}

class _RenderPaintedBoundary extends RenderRepaintBoundary {
  ValueChanged<RenderRepaintBoundary>? onPainted;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPainted?.call(this);
  }
}

/// Uses round-rect geometry with an imperceptible radius so the backdrop obeys
/// lock-stage transforms without entering Impeller's UberSDF rect path.
class _LockFillPainter extends CustomPainter {
  const _LockFillPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(0.01)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _LockFillPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// The keyguard status bar as KeyguardStatusBarViewController shows it:
/// gone while the bouncer is up (with the bouncer revamp, from the first
/// move of a swipe up), back over ANIMATION_DURATION_STANDARD with
/// LINEAR_OUT_SLOW_IN when it goes (animateKeyguardStatusBarIn), and faded
/// out over the first half of a pull to the shade (alphaQsExpansion).
class _KeyguardStatusBarFade extends ConsumerStatefulWidget {
  const _KeyguardStatusBarFade({required this.face, required this.bouncer});

  /// The lock face; it moves up as the bouncer comes.
  final ValueListenable<Offset> face;

  /// The credential is up.
  final bool bouncer;

  @override
  ConsumerState<_KeyguardStatusBarFade> createState() =>
      _KeyguardStatusBarFadeState();
}

class _KeyguardStatusBarFadeState extends ConsumerState<_KeyguardStatusBarFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(
    vsync: this,
    value: _hidden ? 0 : 1,
  );

  static const Curve _linearOutSlowIn = Cubic(0, 0, 0.2, 1);

  bool get _hidden => widget.bouncer || widget.face.value.dy < 0;

  @override
  void initState() {
    super.initState();
    widget.face.addListener(_follow);
  }

  @override
  void didUpdateWidget(covariant _KeyguardStatusBarFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.face != widget.face) {
      oldWidget.face.removeListener(_follow);
      widget.face.addListener(_follow);
    }
    _follow();
  }

  void _follow() {
    final target = _hidden ? 0.0 : 1.0;
    if (_shown.value == target || (_shown.isAnimating && _target == target)) {
      return;
    }
    _target = target;
    if (target == 0) {
      // The bouncer covers it within a few frames.
      _shown.animateTo(0, duration: androidDuration(100), curve: Curves.linear);
    } else {
      _shown.animateTo(
        1,
        duration: androidDuration(360),
        curve: _linearOutSlowIn,
      );
    }
  }

  double? _target;

  @override
  void dispose() {
    widget.face.removeListener(_follow);
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shade = ref.watch(shadeProgressProvider);
    final darkOnLock = ref.watch(
      wallpaperSeedsProvider.select((seeds) => seeds.lockSupportsDarkText),
    );
    final lockDim = ref.watch(
      shellSettingsProvider.select(
        (settings) => (
          useWallpaper: settings.lockScreen.useSystemWallpaper,
          dimAmount: settings.lockScreen.dimAmount,
        ),
      ),
    );
    final bar = KeyguardStatusBar(
      color: (darkOnLock && lockDim.useWallpaper && lockDim.dimAmount < 0.35)
          ? const Color(0x99000000)
          : ShellMediaColors.lightForeground,
    );
    return AnimatedBuilder(
      animation: Listenable.merge([_shown, shade]),
      child: RepaintBoundary(child: bar),
      builder: (context, bar) {
        final opacity =
            _shown.value * (1 - math.min(1.0, shade.value * 2)).clamp(0.0, 1.0);
        if (opacity <= 0) return const SizedBox.shrink();
        return Opacity(opacity: opacity, child: bar);
      },
    );
  }
}

/// The desktop lock screen's load readout, top right.
class _LockStatusIcons extends StatelessWidget {
  const _LockStatusIcons({required this.cpu, required this.gpus});

  final LoadSeries cpu;
  final List<GpuLoad> gpus;

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: math.max(24.0, topPadding + 18.0),
      right: 34,
      child: _DesktopLockStatusBar(cpu: cpu, gpus: gpus),
    );
  }
}

class _DesktopLockStatusBar extends StatelessWidget {
  const _DesktopLockStatusBar({required this.cpu, required this.gpus});

  final LoadSeries cpu;
  final List<GpuLoad> gpus;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      container: true,
      label: l10n.lockPerformanceStatusLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.shellTheme.panelColor(
            context.shellColors.panelBackground,
          ),
          borderRadius: context.shellTheme.borderRadius(16),
          border: Border.all(color: context.shellColors.hairlineSoft),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DesktopPerformanceMetric(
                icon: Icons.memory_rounded,
                label: l10n.lockCpuLabel,
                series: cpu,
              ),
              for (final gpu in gpus) ...[
                const SizedBox(width: 8),
                _DesktopPerformanceMetric(
                  icon: Icons.developer_board_rounded,
                  label: gpu.label,
                  series: gpu.series,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopPerformanceMetric extends StatelessWidget {
  const _DesktopPerformanceMetric({
    required this.icon,
    required this.label,
    required this.series,
  });

  final IconData icon;
  final String label;
  final LoadSeries series;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final usage = series.current;
    final value = usage == null
        ? l10n.lockMetricUnavailable
        : l10n.settingsPercent((usage * 100).round());
    final temperature = series.temperatureC;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.shellColors.surfaceContainerHigh.withValues(alpha: 0.72),
        borderRadius: context.shellTheme.borderRadius(11),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: context.shellColors.textTertiary),
            const SizedBox(width: 7),
            Text(
              l10n.lockPerformanceMetric(label, value),
              style: ShellText.cardTitle.copyWith(fontSize: 11),
            ),
            if (temperature != null) ...[
              const SizedBox(width: 7),
              Text(
                l10n.lockTemperature(temperature.round()),
                style: ShellText.base.copyWith(
                  color: context.shellColors.textTertiary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The desktop lock screen's clock, date and status, left of the middle.
/// The phone draws Android's clock instead (_KeyguardClock).
class _LockClockBlock extends StatelessWidget {
  const _LockClockBlock({
    required this.clock,
    required this.scale,
    required this.showSystemStatus,
  });

  final HomeClockInfo clock;
  final double scale;
  final bool showSystemStatus;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Positioned(
      left: math.max(48.0, size.width * 0.065),
      right: size.width * 0.48,
      top: math.max(72.0, size.height * 0.22),
      height: math.min(280.0, size.height * 0.36),
      child: Transform.scale(
        alignment: Alignment.center,
        scale: scale,
        child: RepaintBoundary(
          child: HomeClockWidget(
            clock: clock,
            showStatus: showSystemStatus,
            dateColor: ShellMediaColors.lightForegroundSecondary,
          ),
        ),
      ),
    );
  }
}

/// The swipe-up pill of the mobile face: wider than the navigation pill and
/// centred where it sits. Like the fingerprint ring it stays put and fades
/// out as the face is swiped away.
class _LockSwipePill extends StatelessWidget {
  const _LockSwipePill({required this.face, required this.fadeDistance});

  final ValueListenable<Offset> face;
  final double fadeDistance;

  @override
  Widget build(BuildContext context) {
    final dp = androidDp(MediaQuery.sizeOf(context).shortestSide);
    return Positioned(
      left: 0,
      right: 0,
      bottom: AndroidHomeHandle.bottomDp * dp,
      child: Center(
        child: IgnorePointer(
          child: CustomPaint(
            size: Size(
              AndroidHomeHandle.widthDp * dp,
              AndroidHomeHandle.heightDp * dp,
            ),
            painter: _LockSwipePillPainter(
              face: face,
              fadeDistance: fadeDistance,
              color: AndroidHomeHandle.lightColor,
              radius: BorderRadius.circular(AndroidHomeHandle.radiusDp * dp),
            ),
          ),
        ),
      ),
    );
  }
}

class _LockSwipePillPainter extends CustomPainter {
  _LockSwipePillPainter({
    required this.face,
    required this.fadeDistance,
    required this.color,
    required this.radius,
  }) : super(repaint: face);

  final ValueListenable<Offset> face;
  final double fadeDistance;
  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = 1.0 - _swiped(face, fadeDistance);
    if (alpha <= 0.0) {
      return;
    }
    canvas.drawRRect(
      radius.toRRect(Offset.zero & size),
      Paint()
        ..isAntiAlias = true
        ..color = color.withValues(alpha: color.a * alpha),
    );
  }

  @override
  bool shouldRepaint(covariant _LockSwipePillPainter oldDelegate) =>
      oldDelegate.face != face ||
      oldDelegate.fadeDistance != fadeDistance ||
      oldDelegate.color != color ||
      oldDelegate.radius != radius;
}

/// How far the face has been swiped toward gone for marks that stay put:
/// 0 at rest, 1 once it has moved [fadeDistance] up.
double _swiped(ValueListenable<Offset> face, double fadeDistance) =>
    fadeDistance > 0.0 ? (-face.value.dy / fadeDistance).clamp(0.0, 1.0) : 0.0;

/// Marks the fingerprint sensor: on an under-display sensor the ring sits on
/// Android 16 / EvolutionX under-display fingerprint icon (UDFPS):
/// on the lock screen a 64 dp dark translucent circle with white fingerprint
/// ridges; on AOD the backing circle fades away and the ridges turn dashed
/// (matching EvolutionX's `16-lockscreen-art.png` and `15-aod-pulse-1.png`).
/// Supports EvolutionX's `udfpsIcon` and `udfpsAnimation` styles plus a
/// damped horizontal shake on rejection.
class _LockFingerprintRing extends StatefulWidget {
  const _LockFingerprintRing({
    required this.present,
    required this.ready,
    required this.scanning,
    required this.rejectCount,
    required this.sensor,
    required this.face,
    required this.fadeDistance,
    required this.ambient,
    required this.iconStyle,
    required this.animStyle,
    required this.scheme,
  });

  final bool present;
  final bool ready;
  final bool scanning;
  final int rejectCount;

  /// Panel fractions in the panel's native orientation.
  final Rect? sensor;

  /// The face's offset; the icon is gone once it has moved [fadeDistance] up.
  final ValueListenable<Offset> face;
  final double fadeDistance;
  final Animation<double> ambient;
  final String iconStyle;
  final String animStyle;
  final ColorScheme scheme;

  @override
  State<_LockFingerprintRing> createState() => _LockFingerprintRingState();
}

class _LockFingerprintRingState extends State<_LockFingerprintRing>
    with TickerProviderStateMixin {
  late final AnimationController _present = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: widget.present ? 1.0 : 0.0,
  );

  late final AnimationController _scanning = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 220),
    value: widget.scanning ? 1.0 : 0.0,
  );

  /// Repeating phase for UDFPS scanning animations while a finger is down.
  late final AnimationController _scanLoop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// Damped horizontal shake + brief error tint on rejected scan.
  late final AnimationController _rejectShake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  @override
  void initState() {
    super.initState();
    if (widget.scanning && widget.animStyle != 'none') {
      _scanLoop.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _LockFingerprintRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    final still = MediaQuery.disableAnimationsOf(context);
    if (oldWidget.present != widget.present) {
      if (still) {
        _present.value = widget.present ? 1.0 : 0.0;
      } else if (widget.present) {
        _present.forward();
      } else {
        _present.reverse();
      }
    }
    if (oldWidget.scanning != widget.scanning ||
        oldWidget.animStyle != widget.animStyle) {
      if (still) {
        _scanning.value = widget.scanning ? 1.0 : 0.0;
        _scanLoop.stop();
      } else if (widget.scanning) {
        _scanning.forward();
        if (widget.animStyle != 'none') {
          _scanLoop.repeat();
        } else {
          _scanLoop.stop();
        }
      } else {
        _scanning.reverse();
        _scanLoop.stop();
      }
    }
    if (widget.rejectCount != oldWidget.rejectCount && !still) {
      _rejectShake.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _present.dispose();
    _scanning.dispose();
    _scanLoop.dispose();
    _rejectShake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dp = androidDp(MediaQuery.sizeOf(context).shortestSide);
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final sensor = widget.sensor;
          final baseCenter = sensor != null
              ? Offset(
                  sensor.center.dx * size.width,
                  sensor.center.dy * size.height,
                )
              : Offset(size.width / 2, size.height * 0.753);
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _LockFingerprintRingPainter(
                  present: _present,
                  scanning: _scanning,
                  scanLoop: _scanLoop,
                  rejectShake: _rejectShake,
                  ambient: widget.ambient,
                  face: widget.face,
                  fadeDistance: widget.fadeDistance,
                  sensor: widget.sensor,
                  iconStyle: widget.iconStyle,
                  animStyle: widget.animStyle,
                  scheme: widget.scheme,
                ),
              ),
              AnimatedBuilder(
                animation: Listenable.merge([
                  _present,
                  _rejectShake,
                  widget.ambient,
                  widget.face,
                ]),
                builder: (context, _) {
                  final alpha =
                      _present.value *
                      (1.0 - _swiped(widget.face, widget.fadeDistance));
                  if (alpha <= 0.001) return const SizedBox.shrink();
                  final shakeT = _rejectShake.value;
                  final shakeDx = shakeT > 0.0 && shakeT < 1.0
                      ? math.sin(shakeT * 4.0 * math.pi) *
                            (1.0 - shakeT) *
                            9.0 *
                            dp
                      : 0.0;
                  final errorFlash = shakeT > 0.0 && shakeT < 1.0
                      ? math.sin(shakeT * math.pi)
                      : 0.0;
                  final aod = widget.ambient.value.clamp(0.0, 1.0);
                  final glyphColor = Color.lerp(
                    widget.iconStyle == 'outline'
                        ? Color.lerp(
                            widget.scheme.primary,
                            ShellMediaColors.lightForeground,
                            aod,
                          )!
                        : ShellMediaColors.lightForeground,
                    ShellTelemetryColors.danger,
                    errorFlash,
                  )!.withValues(alpha: (0.95 - 0.12 * aod) * alpha);
                  final h = (widget.iconStyle == 'ring' ? 38.0 : 48.0) * dp;
                  final w = h * (46.0 / 65.0);
                  return Positioned(
                    left: baseCenter.dx + shakeDx - w / 2,
                    top: baseCenter.dy - h / 2,
                    width: w,
                    height: h,
                    child: SvgPicture.string(
                      aod > 0.5 ? _aodFingerprintSvg : _lockFingerprintSvg,
                      width: w,
                      height: h,
                      colorFilter: ColorFilter.mode(
                        glyphColor,
                        BlendMode.srcIn,
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

// Exact AOSP SystemUI ic_fingerprint.xml (46x65 viewport, translate 3.75,8.25).
const String _lockFingerprintSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 46 65">'
    '<g transform="translate(3.75,8.25)" fill="none" stroke="#ffffff" '
    'stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M27.52 38.98 C26.49,39.95 25.29,40.73 23.98,41.29 '
    'C23.17,41.65 22.31,41.91 21.41,42.07 C20.74,42.19 20.05,42.25 19.34,42.25 '
    'C18.44,42.25 17.56,42.15 16.72,41.96 C15.93,41.77 15.16,41.51 14.43,41.18 '
    'C13.23,40.63 12.13,39.88 11.16,38.98"/>'
    '<path d="M8.64 34.07 C7.89,31.97 7.89,29.85 7.89,29.85 '
    'C7.89,24.05 12.81,19.34 19.34,19.34 C25.87,19.34 30.8,24.05 30.8,29.85 '
    'C30.8,29.85 30.8,30.16 30.8,30.16 C30.8,32.32 29.04,34.07 26.89,34.07 '
    'C25.28,34.07 23.86,33.1 23.27,31.61 C23.27,31.61 21.96,28.34 21.96,28.34 '
    'C21.37,26.85 19.93,25.89 18.34,25.89 C16.18,25.89 14.43,27.64 14.43,29.8 '
    'C14.43,31.42 14.87,32.99 15.68,34.36 C16.22,35.26 16.93,36.08 17.77,36.75 '
    'C17.77,36.75 18.52,37.34 18.52,37.34"/>'
    '<path d="M6.25 19.34 C7.48,17.3 9.46,15.58 11.9,14.42 '
    'C12.93,13.94 14.03,13.55 15.2,13.27 C16.51,12.96 17.9,12.8 19.34,12.8 '
    'C20.77,12.8 22.14,12.96 23.45,13.26 C24.9,13.6 26.26,14.12 27.48,14.78 '
    'C29.6,15.92 31.32,17.5 32.43,19.34"/>'
    '<path d="M9.52 8.7 C10.98,7.91 12.58,7.28 14.28,6.86 '
    'C15.89,6.46 17.58,6.25 19.34,6.25 C21.06,6.25 22.72,6.45 24.3,6.83 '
    'C26.04,7.25 27.67,7.89 29.16,8.7"/>'
    '</g></svg>';

const String _aodFingerprintSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 46 65">'
    '<g transform="translate(3.75,8.25)" fill="none" stroke="#ffffff" '
    'stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round" '
    'stroke-dasharray="3.2 2.4">'
    '<path d="M27.52 38.98 C26.49,39.95 25.29,40.73 23.98,41.29 '
    'C23.17,41.65 22.31,41.91 21.41,42.07 C20.74,42.19 20.05,42.25 19.34,42.25 '
    'C18.44,42.25 17.56,42.15 16.72,41.96 C15.93,41.77 15.16,41.51 14.43,41.18 '
    'C13.23,40.63 12.13,39.88 11.16,38.98"/>'
    '<path d="M8.64 34.07 C7.89,31.97 7.89,29.85 7.89,29.85 '
    'C7.89,24.05 12.81,19.34 19.34,19.34 C25.87,19.34 30.8,24.05 30.8,29.85 '
    'C30.8,29.85 30.8,30.16 30.8,30.16 C30.8,32.32 29.04,34.07 26.89,34.07 '
    'C25.28,34.07 23.86,33.1 23.27,31.61 C23.27,31.61 21.96,28.34 21.96,28.34 '
    'C21.37,26.85 19.93,25.89 18.34,25.89 C16.18,25.89 14.43,27.64 14.43,29.8 '
    'C14.43,31.42 14.87,32.99 15.68,34.36 C16.22,35.26 16.93,36.08 17.77,36.75 '
    'C17.77,36.75 18.52,37.34 18.52,37.34"/>'
    '<path d="M6.25 19.34 C7.48,17.3 9.46,15.58 11.9,14.42 '
    'C12.93,13.94 14.03,13.55 15.2,13.27 C16.51,12.96 17.9,12.8 19.34,12.8 '
    'C20.77,12.8 22.14,12.96 23.45,13.26 C24.9,13.6 26.26,14.12 27.48,14.78 '
    'C29.6,15.92 31.32,17.5 32.43,19.34"/>'
    '<path d="M9.52 8.7 C10.98,7.91 12.58,7.28 14.28,6.86 '
    'C15.89,6.46 17.58,6.25 19.34,6.25 C21.06,6.25 22.72,6.45 24.3,6.83 '
    'C26.04,7.25 27.67,7.89 29.16,8.7"/>'
    '</g></svg>';

class _LockFingerprintRingPainter extends CustomPainter {
  _LockFingerprintRingPainter({
    required this.present,
    required this.scanning,
    required this.scanLoop,
    required this.rejectShake,
    required this.ambient,
    required this.face,
    required this.fadeDistance,
    required this.sensor,
    required this.iconStyle,
    required this.animStyle,
    required this.scheme,
  }) : super(
         repaint: Listenable.merge([
           present,
           scanning,
           scanLoop,
           rejectShake,
           ambient,
           face,
         ]),
       );

  /// The mark's radius.
  static const double discDp = 32;

  final Animation<double> present;
  final Animation<double> scanning;
  final Animation<double> scanLoop;
  final Animation<double> rejectShake;
  final Animation<double> ambient;
  final ValueListenable<Offset> face;
  final double fadeDistance;
  final Rect? sensor;
  final String iconStyle;
  final String animStyle;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = present.value * (1.0 - _swiped(face, fadeDistance));
    if (alpha <= 0.0) {
      return;
    }
    final dp = androidDp(size.shortestSide);
    final sensor = this.sensor;
    final baseCenter = sensor != null
        ? Offset(sensor.center.dx * size.width, sensor.center.dy * size.height)
        : Offset(size.width / 2, size.height * 0.753);

    // Damped horizontal shake on rejected scan.
    final shakeT = rejectShake.value;
    final shakeDx = shakeT > 0.0 && shakeT < 1.0
        ? math.sin(shakeT * 4.0 * math.pi) * (1.0 - shakeT) * 9.0 * dp
        : 0.0;
    final center = Offset(baseCenter.dx + shakeDx, baseCenter.dy);

    final aod = ambient.value.clamp(0.0, 1.0);
    final scan = scanning.value.clamp(0.0, 1.0);
    final loop = scanLoop.value;
    final errorFlash = shakeT > 0.0 && shakeT < 1.0
        ? math.sin(shakeT * math.pi)
        : 0.0;
    final discRadius = discDp * dp;
    final accent = scheme.primary;

    // 1. Scanning animation behind/around the UDFPS icon.
    if (scan > 0.0 && animStyle != 'none') {
      _paintScanAnimation(
        canvas,
        center,
        discRadius,
        dp,
        scan * alpha,
        loop,
        accent,
      );
    }

    // 2. Backing circle (fades out on AOD).
    final lockAlpha = alpha * (1.0 - aod);
    if (lockAlpha > 0.001) {
      if (iconStyle == 'default') {
        final discColor = Color.lerp(
          const Color(0xA8202225),
          scheme.surfaceContainerHighest.withValues(alpha: 0.72),
          0.25,
        )!;
        canvas.drawCircle(
          center,
          discRadius,
          Paint()
            ..color = Color.lerp(
              discColor,
              ShellTelemetryColors.danger.withValues(alpha: 0.55),
              errorFlash * 0.6,
            )!.withValues(alpha: discColor.a * lockAlpha),
        );
      } else if (iconStyle == 'outline') {
        canvas.drawCircle(
          center,
          discRadius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0 * dp
            ..color = Color.lerp(
              accent,
              ShellTelemetryColors.danger,
              errorFlash,
            )!.withValues(alpha: 0.85 * lockAlpha),
        );
      } else if (iconStyle == 'ring') {
        canvas.drawCircle(
          center,
          discRadius * 0.86,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4 * dp
            ..color = Color.lerp(
              ShellMediaColors.lightForeground,
              ShellTelemetryColors.danger,
              errorFlash,
            )!.withValues(alpha: 0.9 * lockAlpha),
        );
      }
    }
  }

  void _paintScanAnimation(
    Canvas canvas,
    Offset center,
    double discRadius,
    double dp,
    double intensity,
    double phase,
    Color accent,
  ) {
    switch (animStyle) {
      case 'ripple':
        for (var i = 0; i < 2; i++) {
          final p = (phase + i * 0.5) % 1.0;
          final r = discRadius * (0.95 + 1.15 * p);
          final a = (1.0 - p) * 0.65 * intensity;
          canvas.drawCircle(
            center,
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = (2.8 - 1.6 * p) * dp
              ..color = accent.withValues(alpha: a),
          );
        }
      case 'orbit':
        final angle = phase * 2.0 * math.pi;
        final rect = Rect.fromCircle(center: center, radius: discRadius * 1.18);
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3.0 * dp
          ..color = accent.withValues(alpha: 0.85 * intensity);
        canvas.drawArc(rect, angle, math.pi * 0.55, false, paint);
        canvas.drawArc(rect, angle + math.pi, math.pi * 0.55, false, paint);
      case 'glow':
        final glowR =
            discRadius * (1.8 + 0.35 * math.sin(phase * 2.0 * math.pi));
        final shader = ui.Gradient.radial(center, glowR, [
          accent.withValues(alpha: 0.55 * intensity),
          accent.withValues(alpha: 0.0),
        ]);
        canvas.drawCircle(center, glowR, Paint()..shader = shader);
      case 'pulse':
      default:
        final pulse = 0.5 - 0.5 * math.cos(phase * 2.0 * math.pi);
        final r = discRadius * (1.05 + 0.42 * pulse);
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (2.6 - 0.8 * pulse) * dp
            ..color = accent.withValues(
              alpha: (0.75 - 0.35 * pulse) * intensity,
            ),
        );
    }
  }

  @override
  bool shouldRepaint(covariant _LockFingerprintRingPainter oldDelegate) =>
      oldDelegate.present != present ||
      oldDelegate.scanning != scanning ||
      oldDelegate.scanLoop != scanLoop ||
      oldDelegate.rejectShake != rejectShake ||
      oldDelegate.ambient != ambient ||
      oldDelegate.face != face ||
      oldDelegate.fadeDistance != fadeDistance ||
      oldDelegate.sensor != sensor ||
      oldDelegate.iconStyle != iconStyle ||
      oldDelegate.animStyle != animStyle ||
      oldDelegate.scheme != scheme;
}

/// Depth effect: the subject cut out of the lock wallpaper, drawn over the
/// clock so the clock sits behind it. The mask comes from the optional
/// `wallpaper-depth` program ([wallpaperDepthProvider]):
/// `lock-mask.png` (alpha marks the subject, in wallpaper space) with a
/// sidecar naming the wallpaper it belongs to. This layer is the backdrop
/// again, kept where the mask is, with the mask blurred like the backdrop:
/// away from the clock it matches the backdrop under it exactly.
class _LockDepthForeground extends ConsumerStatefulWidget {
  const _LockDepthForeground({this.spread = 0.0});

  /// Blur beyond the backdrop's, in logical pixels: a spread mask lights
  /// the scene around the subject instead of cutting the subject out.
  final double spread;

  @override
  ConsumerState<_LockDepthForeground> createState() =>
      _LockDepthForegroundState();
}

class _LockDepthForegroundState extends ConsumerState<_LockDepthForeground> {
  String? _wallpaper;
  int? _masks;
  ui.Image? _source;
  ui.Image? _mask;
  (double, Size)? _maskKey;
  int _generation = 0;

  @override
  void dispose() {
    _generation++;
    _source?.dispose();
    _mask?.dispose();
    super.dispose();
  }

  void _forget() {
    _generation++;
    _source?.dispose();
    _mask?.dispose();
    _source = null;
    _mask = null;
    _maskKey = null;
  }

  Future<void> _load(String wallpaper) async {
    final generation = _generation;
    ui.Image? image;
    try {
      final directory = wallpaperDepthDirectory(ref.read(runtimePathsProvider));
      final sidecar = jsonDecode(
        await File('$directory/lock-mask.json').readAsString(),
      );
      if (sidecar is Map && sidecar['wallpaper'] == wallpaper) {
        final codec = await ui.instantiateImageCodec(
          await File('$directory/lock-mask.png').readAsBytes(),
        );
        image = (await codec.getNextFrame()).image;
        codec.dispose();
      }
    } on Object {
      image = null;
    }
    if (!mounted || generation != _generation) {
      image?.dispose();
      return;
    }
    setState(() => _source = image);
  }

  /// Blurs the mask once with the backdrop's blur, in mask pixels.
  Future<void> _bake(ui.Image source, double sigma, Size size) async {
    final key = (sigma, size);
    _maskKey = key;
    final generation = _generation;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImage(
      source,
      Offset.zero,
      Paint()
        ..imageFilter = ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = recorder.endRecording();
    final result = await picture.toImage(source.width, source.height);
    picture.dispose();
    if (!mounted || generation != _generation || _maskKey != key) {
      result.dispose();
      return;
    }
    setState(() {
      _mask?.dispose();
      _mask = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(
      shellSettingsProvider.select((value) => value.lockScreen),
    );
    if (!settings.depthWallpaper) {
      if (_wallpaper != null) {
        _wallpaper = null;
        _forget();
      }
      return const SizedBox.shrink();
    }
    final outputName = ref.watch(
      sceneDisplayLayoutProvider(ShellPart.of(context))
          .select((layout) => layout?.mainOutput?.name),
    );
    final assignment = ref.watch(
      wallpaperControllerProvider.select((state) => state.assignment.forLock()),
    );
    final resource = outputName == null
        ? assignment.all
        : assignment.forOutput(outputName);
    final alignment = outputName == null
        ? assignment.spanAlignment
        : assignment.alignmentForOutput(outputName);
    final wallpaper =
        settings.useSystemWallpaper &&
            resource.kind == WallpaperResourceKind.file
        ? resource.path
        : null;
    // A new mask may be for this wallpaper: read the cache again.
    final masks = ref.watch(wallpaperDepthProvider);
    if (wallpaper != _wallpaper || masks != _masks) {
      _wallpaper = wallpaper;
      _masks = masks;
      _forget();
      if (wallpaper != null) {
        _load(wallpaper);
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final source = _source;
        final size = constraints.biggest;
        if (source == null || size.isEmpty) {
          return const SizedBox.shrink();
        }
        // Covered, then zoomed about the alignment's point, as the
        // wallpaper is drawn.
        final cover =
            math.max(size.width / source.width, size.height / source.height) *
            (outputName == null
                ? assignment.zoom
                : assignment.zoomForOutput(outputName));
        final sigma = (settings.blurRadius + widget.spread) / cover;
        if (sigma > 0.0 && _maskKey != (sigma, size)) {
          _bake(source, sigma, size);
        }
        final mask = sigma > 0.0 ? _mask : source;
        if (mask == null) {
          return const SizedBox.shrink();
        }
        final matrix = Matrix4.diagonal3Values(cover, cover, 1.0)
          ..setTranslationRaw(
            (size.width - source.width * cover) * (alignment.x + 1) / 2,
            (size.height - source.height * cover) * (alignment.y + 1) / 2,
            0.0,
          );
        return IgnorePointer(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (_) => ImageShader(
              mask,
              TileMode.clamp,
              TileMode.clamp,
              matrix.storage,
              filterQuality: FilterQuality.medium,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const _LockBackdrop(),
                // As dark as the scene around it; the always-on picture has
                // no scrim.
                if (widget.spread <= 0)
                  CustomPaint(painter: _KeyguardScrimPainter()),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The phone's notifications under the small clock, unless the lock screen
/// settings hide them. Android's compact lock screen
/// (LockScreenMinimalismCoordinator, on by default): the top ongoing and
/// the newest unseen notification keep their rows (the shade's template,
/// collapsed and opaque); everything else, and any row that does not fit
/// above the lock icon, waits as an icon on the shelf. They slide with the
/// face and let drags through to the swipe; a tap asks for the PIN, then
/// opens.
class _LockNotifications extends ConsumerWidget {
  const _LockNotifications({required this.onOpen, this.sensor});

  /// The fingerprint sensor, in fractions of the screen as it is turned.
  final Rect? sensor;

  /// The tapped group's key.
  final ValueChanged<String> onOpen;

  /// LOCK_SCREEN_NOTIFICATION_MINIMALISM's default; a lock screen setting
  /// later.
  static const bool compact = true;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(desktopNotificationsProvider);
    final hasNotifs =
        state.lockPreview != NotificationPreviewMode.hidden &&
        state.groups.isNotEmpty;
    // Android's lock screen shows only active media, never a resume player.
    final hasMedia = ref.watch(
      mediaCardProvider.select((c) => c?.active ?? false),
    );
    final nowPlayingShown =
        ref.watch(
          shellSettingsProvider.select((s) => s.lockScreen.nowPlaying),
        ) &&
        ref.watch(
          mediaCardProvider.select(
            (c) =>
                c != null &&
                c.playback.status == MprisPlaybackStatus.playing &&
                c.playback.title.trim().isNotEmpty,
          ),
        );
    if (!hasNotifs && !hasMedia) {
      LockShadeHandover.lockTop = null;
      LockShadeHandover.kept = const <String>{};
      return const SizedBox.shrink();
    }
    if (!hasNotifs) {
      LockShadeHandover.lockTop = null;
      LockShadeHandover.kept = const <String>{};
    }
    final groups = hasNotifs
        ? state.groups
        : const <DesktopNotificationGroup>[];
    return ValueListenableBuilder<bool>(
      valueListenable: LockShadeHandover.covering,
      builder: (context, covering, _) => _build(
        context,
        groups,
        state.lockPreview,
        covering,
        hasMedia: hasMedia,
        nowPlayingShown: nowPlayingShown,
      ),
    );
  }

  /// The groups that had rows when the shade came over the lock screen.
  static List<String>? _frozen;

  Widget _build(
    BuildContext context,
    List<DesktopNotificationGroup> groups,
    NotificationPreviewMode preview,
    bool covering, {
    required bool hasMedia,
    required bool nowPlayingShown,
  }) {
    var rows = _rows(groups);
    if (covering) {
      // The lock screen's stack is the shade's while it is open: it does
      // not refilter what was seen until it is back (filtering is off while
      // the shade is open).
      final frozen = _frozen ??= [for (final group in rows) group.key];
      rows = [
        for (final group in groups)
          if (frozen.contains(group.key)) group,
      ];
    } else {
      _frozen = null;
    }
    final geometry = _KeyguardGeometry(MediaQuery.sizeOf(context));
    final dp = geometry.dp;
    // The stack ends keyguard_lock_padding above the lock icon (and above
    // Now Playing when shown).
    final bottom =
        (geometry.lockIconFromBottom +
            _KeyguardGeometry.lockIconSize / 2 +
            _KeyguardGeometry.lockPadding +
            (nowPlayingShown ? 44 : 0)) *
        dp;
    // On its side the stack has the right half, and stays above the
    // fingerprint sensor when the sensor is there too.
    final sensorTop = sensor != null && sensor!.center.dx > 0.5
        ? (sensor!.center.dy * geometry.screen.height) -
              (_LockFingerprintRingPainter.discDp +
                      _KeyguardGeometry.sensorGap) *
                  dp
        : double.infinity;
    return Positioned(
      left: geometry.landscape ? geometry.screen.width / 2 : 0,
      right: 0,
      top: geometry.notificationsTop,
      bottom: geometry.landscape
          ? math.max(bottom, geometry.screen.height - sensorTop)
          : bottom,
      // The shade draws these cards while it is over the lock screen, from
      // this place; they come back as it leaves (keyguard alpha), or at
      // once when the shade sprang back with them still here.
      child: AnimatedOpacity(
        opacity: covering ? 0 : 1,
        duration: covering || LockShadeHandover.returned
            ? Duration.zero
            : const Duration(milliseconds: 200),
        child: PixelShadeViewport(
          scale: dp,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasMedia)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: PixelMediaCard(),
                ),
              if (groups.isNotEmpty)
                Expanded(
                  child: _LockNotificationStack(
                    groups: groups,
                    rows: rows,
                    preview: preview,
                    onOpen: onOpen,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<DesktopNotificationGroup> _rows(List<DesktopNotificationGroup> groups) {
    final List<DesktopNotificationGroup> rows;
    if (compact) {
      // LockScreenMinimalismCoordinator: of the alerting notifications
      // (importance DEFAULT and up), the top rich ongoing one (a call; the
      // colourised and promoted kinds don't reach Larks) and the top one
      // not seen yet keep a row.
      bool alerting(DesktopNotificationRecord record) =>
          record.notification.urgency != DesktopNotificationUrgency.low;
      bool richOngoing(DesktopNotificationRecord record) =>
          !record.notification.clearable &&
          (record.notification.category.startsWith('call') ||
              record.notification.urgency ==
                  DesktopNotificationUrgency.critical);
      final ongoing = groups
          .where(
            (group) => group.members.any(
              (record) => alerting(record) && richOngoing(record),
            ),
          )
          .firstOrNull;
      final unseen = groups
          .where(
            (group) =>
                !identical(group, ongoing) &&
                group.members.any(
                  (record) =>
                      record.unread && alerting(record) && !richOngoing(record),
                ),
          )
          .firstOrNull;
      rows = [
        for (final group in groups)
          if (identical(group, ongoing) || identical(group, unseen)) group,
      ];
    } else {
      rows = groups;
    }
    return rows;
  }
}

/// The stack itself, in dp. Rows differ in height, so it lays out all of
/// them, then drops rows from the end until they and the shelf fit; it
/// stays hidden until it has, and starts over when the notifications or
/// its room change.
class _LockNotificationStack extends ConsumerStatefulWidget {
  const _LockNotificationStack({
    required this.groups,
    required this.rows,
    required this.preview,
    required this.onOpen,
  });

  /// Every group, in the shade's order.
  final List<DesktopNotificationGroup> groups;

  /// The groups that may show as rows, in the same order.
  final List<DesktopNotificationGroup> rows;
  final NotificationPreviewMode preview;
  final ValueChanged<String> onOpen;

  @override
  ConsumerState<_LockNotificationStack> createState() =>
      _LockNotificationStackState();
}

class _LockNotificationStackState
    extends ConsumerState<_LockNotificationStack> {
  final GlobalKey _column = GlobalKey();
  List<String> _keys = const <String>[];
  double _room = -1;
  int _fit = 0;
  bool _settled = false;

  /// Tells the shade where this stack is and which cards it shows, for
  /// opening over it (LockShadeHandover).
  void _publish(List<DesktopNotificationGroup> shown) {
    if (!mounted) return;
    final box = _column.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    LockShadeHandover.locked = true;
    LockShadeHandover.lockTop = box.localToGlobal(Offset.zero).dy;
    LockShadeHandover.kept = {for (final group in shown) group.key};
  }

  @override
  void dispose() {
    LockShadeHandover.locked = false;
    LockShadeHandover.lockTop = null;
    LockShadeHandover.kept = const <String>{};
    super.dispose();
  }

  /// The rows let the wallpaper through, blurred.
  bool _translucent = true;

  void _measure() {
    if (!mounted || _settled) return;
    final box = _column.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    setState(() {
      if (box.size.height > _room + 0.5 && _fit > 0) {
        _fit--;
      } else {
        _settled = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final notifications = ref.read(desktopNotificationsProvider.notifier);
    _translucent = ref.watch(
      shellSettingsProvider.select((s) => s.notifications.translucentLock),
    );
    final rows = widget.rows;
    return LayoutBuilder(
      builder: (context, constraints) {
        final keys = [
          for (final group in rows) group.key,
          '|',
          for (final group in widget.groups) group.key,
        ];
        if (!listEquals(keys, _keys) || constraints.maxHeight != _room) {
          _keys = keys;
          _room = constraints.maxHeight;
          _fit = rows.length;
          _settled = false;
        }
        if (!_settled) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
        }
        final fit = math.min(_fit, rows.length);
        final shown = rows.take(fit).toSet();
        if (_settled) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _publish(shown.toList()),
          );
        }
        final shelf = [
          for (final group in widget.groups)
            if (!shown.contains(group)) group,
        ];
        final column = Column(
          key: _column,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < fit; i++)
              Padding(
                key: ValueKey(rows[i].key),
                padding: EdgeInsets.fromLTRB(
                  PixelNotificationMetrics.margin,
                  i == 0 ? 0 : PixelNotificationMetrics.divider,
                  PixelNotificationMetrics.margin,
                  0,
                ),
                child: _row(
                  rows[i],
                  notifications,
                  roundTop: i == 0,
                  roundBottom: i == fit - 1,
                ),
              ),
            if (shelf.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(
                  top: fit == 0 ? 0 : PixelNotificationMetrics.divider,
                ),
                child: _LockNotificationShelf(groups: shelf),
              ),
          ],
        );
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Opacity(opacity: _settled ? 1 : 0, child: column),
          ),
        );
      },
    );
  }

  Widget _row(
    DesktopNotificationGroup group,
    DesktopNotificationsController notifications, {
    required bool roundTop,
    required bool roundBottom,
  }) {
    // Swiped aside, it leaves the history; a swipe up still opens the
    // phone.
    return Dismissible(
      key: ValueKey(group.key),
      direction: group.clearable
          ? DismissDirection.horizontal
          : DismissDirection.none,
      confirmDismiss: (_) async {
        // The controller drops the rows when it can.
        notifications.dismissGroupFromHistory(group.key);
        return false;
      },
      child: Listener(
        // A pull that starts here opens this card in the shade.
        onPointerDown: (_) => LockShadeHandover.pressed = group.stacked
            ? group.key
            : lockPullKey(group.newest.notification),
        onPointerUp: (_) => LockShadeHandover.pressed = null,
        onPointerCancel: (_) => LockShadeHandover.pressed = null,
        child: _LockNotificationPress(
          onTap: () {
            ref.read(hapticsServiceProvider).pulse();
            widget.onOpen(group.key);
          },
          child: PixelNotificationCard(
            notification: group.newest.notification,
            group: group,
            interactive: false,
            blurred: _translucent,
            opaque: !_translucent,
            groupLines: 2,
            previewMode: widget.preview,
            roundTop: roundTop,
            roundBottom: roundBottom,
          ),
        ),
      ),
    );
  }
}

/// NotificationShelf on the compact lock screen: a pill at the start, on
/// the rows' opaque colour, holding the icons of what has no row
/// (notification_shelf_height 48 dp, shelf_icon_container_padding 13 dp,
/// the status bar's 22 dp icon slots; measured on the emulator).
class _LockNotificationShelf extends StatelessWidget {
  const _LockNotificationShelf({required this.groups});

  final List<DesktopNotificationGroup> groups;

  static const double height = 48;
  static const double padding = 13;
  static const double slot = 22;
  static const double glyph = 16;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final room =
            constraints.maxWidth -
            2 * PixelNotificationMetrics.margin -
            2 * padding;
        final fits = math.max(1, (room / slot).floor());
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: PixelNotificationMetrics.margin,
            ),
            child: Container(
              height: height,
              padding: const EdgeInsets.symmetric(horizontal: padding),
              decoration: ShapeDecoration(
                color: scheme.surfaceContainerHigh.withValues(alpha: 0.82),
                shape: const StadiumBorder(),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final group in groups.take(fits))
                    SizedBox.square(
                      dimension: slot,
                      child: Center(
                        child: SizedBox.square(
                          dimension: glyph,
                          child: _shelfIcon(
                            group.newest.notification,
                            scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _shelfIcon(DesktopNotification notification, Color color) =>
      switch (notification.smallIcon) {
        final small? => NotificationSmallIcon(image: small, color: color),
        null => ClipOval(
          child: NotificationAppIcon(notification: notification),
        ),
      };
}

/// The card gives under the finger and springs back as the face leaves for
/// the PIN.
class _LockNotificationPress extends StatefulWidget {
  const _LockNotificationPress({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_LockNotificationPress> createState() => _LockNotificationPressState();
}

class _LockNotificationPressState extends State<_LockNotificationPress>
    with SingleTickerProviderStateMixin {
  static const double _pressedScale = 0.95;

  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
    reverseDuration: const Duration(milliseconds: 380),
  );

  // The release overshoots a little past full size before settling.
  late final Animation<double> _scale = CurvedAnimation(
    parent: _press,
    curve: AndroidInterpolators.linearOutSlowIn,
    reverseCurve: AndroidInterpolators.emphasizedAccelerate,
  ).drive(Tween<double>(begin: 1.0, end: _pressedScale));

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _release() => _press.reverse();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      onTap: widget.onTap,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _LiftTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<_LiftTapGestureRecognizer>(
                _LiftTapGestureRecognizer.new,
                (recognizer) => recognizer
                  ..onTapDown = ((_) => _press.forward())
                  ..onTapCancel = _release
                  ..onTap = () {
                    // A quick tap still shows the press before the release.
                    _press.forward().whenCompleteOrCancel(_release);
                    widget.onTap();
                  },
              ),
        },
        child: ScaleTransition(scale: _scale, child: widget.child),
      ),
    );
  }
}

/// Takes the tap as the finger lifts instead of waiting out the face's
/// double tap, so the PIN comes up at once.
class _LiftTapGestureRecognizer extends TapGestureRecognizer {
  @override
  void handlePrimaryPointer(PointerEvent event) {
    super.handlePrimaryPointer(event);
    if (event is PointerUpEvent) resolve(GestureDisposition.accepted);
  }
}
