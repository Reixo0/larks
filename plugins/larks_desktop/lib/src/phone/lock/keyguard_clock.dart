part of 'lock_screen_layer.dart';

/// Android's lock screen layout on the phone, in dp: SystemUI's default
/// clock (FlexClock) and the keyguard's bottom area. Sizes are SystemUI's
/// resources for this screen (919 dp tall: the values-h800dp clock), and
/// positions were measured on the Android 17 emulator at the phone's size.
/// Every number lives here so lock screen settings can change them later.
class _KeyguardGeometry {
  _KeyguardGeometry(this.screen, {this.clockScale = 1.0})
    : dp = PixelShadeViewport.scaleFor(screen);

  final Size screen;

  /// Logical pixels per Android dp.
  final double dp;

  /// The lock screen settings' clock size.
  final double clockScale;

  /// The status bar's height.
  double get statusBarHeight => ReferenceShellMetrics.statusBarDp(screen);

  /// keyguard_clock_top_margin, small_clock_height, clock_padding_start.
  static const double smallTopMargin = 18;
  static const double smallHeight = 114;
  static const double smallStart = 28;

  /// small_clock_text_size, drawn at 0.98 (SMALL_LAYER_CONFIG).
  static const double smallTextSize = 86 * 0.98;

  /// large_clock_text_size for a screen 800 dp or taller.
  static const double largeTextSize = 200;

  /// clock_vertical_digit_buffer: the gap between the large clock's lines.
  static const double digitBuffer = 8;

  /// Google Sans Flex's tallest and widest digit outlines, in em: the large
  /// clock gives every digit a cell this size, as FlexClockViewGroup does.
  static const double digitHeight = 0.749;
  static const double digitWidth = 0.56;

  /// The height of a digit without overshoot, in em, which is centred in its
  /// cell.
  static const double capHeight = 0.716;

  /// keyguard_status_view_bottom_margin: small clock to the notifications.
  static const double notificationGap = 20;

  /// The date beside the small clock and under the large one, and its box
  /// (date_weather_view_height).
  static const double smallDateGap = 16;
  static const double largeDateGap = 21.5;

  /// The weather's own line: from the large clock's date's middle, or up
  /// from the small clock's end so the notifications stay where they are;
  /// as tall as its picture (keyguard_weather_area,
  /// weather_image_max_size), and the room at its end.
  static const double weatherGap = 18;
  static const double weatherHeight = 20;
  static const double weatherEnd = 24;
  static const double dateHeight = 48;
  static const double dateTextSize = 16;

  /// The large clock sits this far above the screen's middle.
  static const double largeLift = 4.5;

  /// The lock icon's centre and the indication line's centre, up from the
  /// bottom edge, and their sizes (keyguard_indication_text_min_height).
  static const double lockIconCentre = 110;
  static const double lockIconSize = 26;
  static const double indicationCentre = 56;
  static const double indicationHeight = 48;
  static const double indicationTextSize = 14;

  /// On its side (values-land): lock_icon_margin_bottom goes from 74 to 24,
  /// keyguard_indication_margin_bottom from 32 to 8, and the notifications
  /// start at keyguard_split_shade_top_margin in the right half.
  static const double lockIconLandscapeDrop = 50;
  static const double indicationLandscapeDrop = 24;
  static const double splitTopMargin = 68;

  /// Between the notifications and the fingerprint mark below them.
  static const double sensorGap = 8;

  /// Android always takes the small clock here
  /// (force_small_clock_on_lockscreen).
  bool get landscape => screen.width > screen.height;

  double get lockIconFromBottom =>
      lockIconCentre - (landscape ? lockIconLandscapeDrop : 0);
  double get indicationFromBottom =>
      indicationCentre - (landscape ? indicationLandscapeDrop : 0);

  /// keyguard_indication_text_padding on each side.
  static const double indicationPadding = 16;

  /// keyguard_lock_padding: the notifications end this far above the lock
  /// icon.
  static const double lockPadding = 20;

  double get smallFontSize => smallTextSize * dp;

  Rect get smallBox => Rect.fromLTWH(
    smallStart * dp,
    (statusBarHeight + smallTopMargin) * dp,
    (landscape ? screen.width / 2 : screen.width) - 2 * smallStart * dp,
    smallHeight * dp,
  );

  /// Where the notifications start under the small clock.
  double get notificationsTop =>
      landscape ? splitTopMargin * dp : smallBox.bottom + notificationGap * dp;

  double get largeFontSize => largeTextSize * dp * clockScale;

  Size get largeCell =>
      Size(digitWidth * largeFontSize, digitHeight * largeFontSize);

  Rect get largeBox {
    final cell = largeCell;
    return Rect.fromCenter(
      center: Offset(screen.width / 2, screen.height / 2 - largeLift * dp),
      width: 2 * cell.width,
      height: 2 * cell.height + digitBuffer * dp * clockScale,
    );
  }

  Rect largeCellAt(int index) {
    final box = largeBox;
    final cell = largeCell;
    final row = index ~/ 2;
    return Rect.fromLTWH(
      box.left + (index % 2) * cell.width,
      box.top + row * (cell.height + digitBuffer * dp * clockScale),
      cell.width,
      cell.height,
    );
  }

  Rect get largeDateBox => Rect.fromLTWH(
    0,
    largeBox.bottom + largeDateGap * dp,
    screen.width,
    dateHeight * dp,
  );
}

/// The clock's font axes: Android's default clock on the lock screen (weight
/// 500, width 100, round), thinning on the always-on display to weight 200 and
/// width 85 in both sizes (FlexClockTextView; its 74, 133 and 43 are the older
/// FLEX_CLOCK_ID's). Android draws it with Google Sans Flex Clock: at 210 and
/// 90 this font's strokes and digits measure as EvolutionX's do.
List<FontVariation> _keyguardClockAxes({required double doze}) =>
    <FontVariation>[
      FontVariation('wght', ui.lerpDouble(500, 210, doze)!),
      FontVariation('wdth', ui.lerpDouble(100, 90, doze)!),
      const FontVariation('ROND', 100),
    ];

TextPainter _keyguardClockText(
  String text, {
  required double fontSize,
  required List<FontVariation> axes,
  required Color color,
  List<FontFeature> features = const <FontFeature>[],
}) => TextPainter(
  text: TextSpan(
    text: text,
    style: TextStyle(
      fontFamily: ShellText.clockFontFamily,
      fontSize: fontSize,
      height: 1,
      letterSpacing: 0,
      fontVariations: axes,
      fontFeatures: features,
      color: color,
    ),
  ),
  textDirection: TextDirection.ltr,
  textScaler: TextScaler.noScaling,
  maxLines: 1,
)..layout();

/// The top of [painter]'s box that centres a digit's height on [centreY].
double _capCentredTop(TextPainter painter, double fontSize, double centreY) =>
    centreY +
    _KeyguardGeometry.capHeight * fontSize / 2 -
    painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);

/// The small clock's time: Android's TIME_FULL_FORMAT, without a day half.
String _smallClockTime(BuildContext context, DateTime now) {
  final (hour, minute) = localizedClockDigits(context, now);
  // Twelve-hour time drops the hour's leading zero; 24-hour time keeps it.
  final shown = localizedTime(context, now).startsWith(hour)
      ? hour
      : int.parse(hour).toString();
  return '$shown:$minute';
}

/// How far the clock has gone from large (0) to small (1), as the large
/// face fades out (ClockFaceOutTransition, 133 ms) before the small one
/// fades in (ClockFaceInTransition, 167 ms after 133 ms).
abstract final class _KeyguardClockSwitch {
  static final Duration duration = androidDuration(300);
  static const Curve largeOut = Interval(0.0, 133 / 300);
  static const Curve smallIn = Interval(
    133 / 300,
    1.0,
    curve: Cubic(0.0, 0.0, 0.2, 1.0),
  );
}

/// Which part of the clock a layer draws: the large time goes under the
/// wallpaper's subject (the depth effect), the rest over it.
enum _KeyguardClockLayer { largeTime, overlay }

/// Android's lock screen clock: two lines in the middle, hours over
/// minutes, while no notification shows; one line at the top start with the
/// date beside it once one does.
class _KeyguardClock extends ConsumerWidget {
  const _KeyguardClock({
    required this.layer,
    required this.small,
    required this.doze,
    required this.clockScale,
    this.caption,
  });

  final _KeyguardClockLayer layer;

  /// 0 while the large clock shows, 1 once the small one does.
  final Animation<double> small;

  /// The always-on display's share.
  final Animation<double> doze;

  final double clockScale;

  /// A line under the large clock's date.
  final String? caption;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final color = phoneSchemeOf(context).primaryFixed;
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = _KeyguardGeometry(
          constraints.biggest,
          clockScale: clockScale,
        );
        final largeOpacity = small.drive(
          CurveTween(curve: _KeyguardClockSwitch.largeOut),
        );
        final smallOpacity = small.drive(
          CurveTween(curve: _KeyguardClockSwitch.smallIn),
        );
        if (layer == _KeyguardClockLayer.largeTime) {
          final (hour, minute) = localizedClockDigits(context, now);
          return IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                size: geometry.screen,
                painter: _LargeClockPainter(
                  digits: '$hour$minute',
                  geometry: geometry,
                  color: color,
                  doze: doze,
                  hidden: largeOpacity,
                ),
              ),
            ),
          );
        }
        final time = _smallClockTime(context, now);
        // The date's place beside the small clock, from the time's width on
        // the lock screen, so it stays put on the always-on display.
        final timeWidth = _keyguardClockText(
          time,
          fontSize: geometry.smallFontSize,
          axes: _keyguardClockAxes(doze: 0),
          color: color,
          features: const [FontFeature.proportionalFigures()],
        ).width;
        final date = localizedShortDate(context, now);
        final dateStyle = _keyguardDateStyle(geometry.dp);
        final dp = geometry.dp;
        final dateLeft =
            geometry.smallBox.left +
            timeWidth +
            _KeyguardGeometry.smallDateGap * dp;
        Widget weather({bool centred = false}) => _KeyguardWeather(
          style: dateStyle,
          dp: dp,
          doze: doze,
          centred: centred,
        );
        return IgnorePointer(
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  size: geometry.screen,
                  painter: _SmallClockPainter(
                    time: time,
                    geometry: geometry,
                    color: color,
                    doze: doze,
                    shown: smallOpacity,
                  ),
                ),
              ),
              Positioned(
                left: dateLeft,
                right:
                    (geometry.landscape ? geometry.screen.width / 2 : 0) +
                    _KeyguardGeometry.weatherEnd * dp,
                top: geometry.smallBox.top,
                height: geometry.smallBox.height,
                child: FadeTransition(
                  opacity: smallOpacity,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _KeyguardDate(
                      date: date,
                      style: dateStyle,
                      dp: dp,
                      doze: doze,
                      stacked: true,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: _KeyguardGeometry.weatherEnd * dp,
                right: _KeyguardGeometry.weatherEnd * dp,
                top:
                    geometry.largeDateBox.center.dy +
                    (_KeyguardGeometry.weatherGap +
                            (caption == null ? 0 : 10)) *
                        dp,
                height: _KeyguardGeometry.weatherHeight * dp,
                child: FadeTransition(
                  opacity: ReverseAnimation(largeOpacity),
                  child: weather(centred: true),
                ),
              ),
              Positioned.fromRect(
                rect: geometry.largeDateBox,
                child: FadeTransition(
                  opacity: ReverseAnimation(largeOpacity),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _KeyguardDate(
                        date: date,
                        style: dateStyle,
                        dp: dp,
                        doze: doze,
                      ),
                      if (caption != null)
                        Text(
                          caption!,
                          maxLines: 1,
                          textScaler: TextScaler.noScaling,
                          style: dateStyle.copyWith(fontSize: 14 * geometry.dp),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The weather's picture, which loses its color on the always-on display.
class _KeyguardWeatherIcon extends StatelessWidget {
  const _KeyguardWeatherIcon({
    required this.weather,
    required this.size,
    required this.doze,
    required this.shadows,
  });

  final WeatherNow weather;
  final double size;
  final Animation<double> doze;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = weatherIcon(weather);
    final grey = HSLColor.fromColor(color).withSaturation(0).toColor();
    return AnimatedBuilder(
      animation: doze,
      builder: (context, _) => Icon(
        icon,
        size: size,
        color: Color.lerp(color, grey, doze.value.clamp(0, 1)),
        shadows: shadows,
      ),
    );
  }
}

/// The smartspace's date and, unless the weather has its own line, the
/// weather in short: beside the date under the large clock, and under the
/// date ([stacked], with either weather) beside the small one.
class _KeyguardDate extends ConsumerWidget {
  const _KeyguardDate({
    required this.date,
    required this.style,
    required this.dp,
    required this.doze,
    this.stacked = false,
  });

  final String date;
  final TextStyle style;
  final double dp;
  final Animation<double> doze;
  final bool stacked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final short = ref.watch(
      shellSettingsProvider.select(
        (settings) =>
            settings.lockScreen.smartspace && !settings.lockScreen.weather,
      ),
    );
    final weather = short ? ref.watch(weatherProvider) : null;
    Text text(String words) => Text(
      words,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.fade,
      textScaler: TextScaler.noScaling,
      style: style,
    );
    final brief = weather == null
        ? const <Widget>[]
        : <Widget>[
            _KeyguardWeatherIcon(
              weather: weather,
              size: _KeyguardGeometry.weatherHeight * dp,
              doze: doze,
              shadows: style.shadows,
            ),
            SizedBox(width: (stacked ? 8 : 4) * dp),
            text(weather.degrees),
          ];
    if (stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          text(date),
          if (weather != null)
            Row(mainAxisSize: MainAxisSize.min, children: brief)
          else
            _KeyguardWeather(style: style, dp: dp, doze: doze, centred: false),
        ],
      );
    }
    if (weather == null) return text(date);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: text(date)),
        SizedBox(width: 10 * dp),
        ...brief,
      ],
    );
  }
}

/// EvolutionX's weather line under the date (keyguard_weather_area). Its
/// marquee is left out: beside the small clock a long line takes two rows,
/// and what still does not fit ends in dots.
class _KeyguardWeather extends ConsumerWidget {
  const _KeyguardWeather({
    required this.style,
    required this.dp,
    required this.doze,
    required this.centred,
  });

  final TextStyle style;
  final double dp;
  final Animation<double> doze;
  final bool centred;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(
      shellSettingsProvider.select((settings) => settings.lockScreen),
    );
    final weather = lock.weather ? ref.watch(weatherProvider) : null;
    if (weather == null) return const SizedBox.shrink();
    return Row(
      mainAxisAlignment: centred
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      children: [
        _KeyguardWeatherIcon(
          weather: weather,
          size: _KeyguardGeometry.weatherHeight * dp,
          doze: doze,
          shadows: style.shadows,
        ),
        SizedBox(width: 8 * dp),
        Flexible(
          child: Text(
            weather.line(
              condition: weatherWords(context.l10n, weather.sky),
              showPlace: lock.weatherLocation,
              showCondition: lock.weatherText,
              showWind: lock.weatherWind,
              showHumidity: lock.weatherHumidity,
            ),
            maxLines: centred ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            textScaler: TextScaler.noScaling,
            style: style,
          ),
        ),
      ],
    );
  }
}

/// The date and the bottom line: white with the keyguard's text shadow
/// (keyguard_shadow_color), as bold as Android's.
TextStyle _keyguardDateStyle(double dp) => TextStyle(
  fontFamily: ShellText.clockFontFamily,
  fontSize: _KeyguardGeometry.dateTextSize * dp,
  height: 1.2,
  letterSpacing: 0,
  fontVariations: const [FontVariation('wght', 600)],
  color: const Color(0xFFFFFFFF),
  shadows: [
    // As dark and as soft as the capture's, measured with this engine: it
    // draws a small blur weaker than Android does.
    Shadow(
      color: const Color(0xB2000000),
      offset: Offset(0.33 * dp, 0.33 * dp),
      blurRadius: 2 * dp,
    ),
  ],
);

/// The large clock's four digits, each centred in a cell as wide and tall
/// as the widest and tallest digit, in two rows 8 dp apart.
class _LargeClockPainter extends CustomPainter {
  _LargeClockPainter({
    required this.digits,
    required this.geometry,
    required this.color,
    required this.doze,
    required this.hidden,
  }) : super(repaint: Listenable.merge([doze, hidden]));

  final String digits;
  final _KeyguardGeometry geometry;
  final Color color;
  final Animation<double> doze;

  /// 0 while shown, 1 once faded out.
  final Animation<double> hidden;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = 1.0 - hidden.value;
    if (alpha <= 0.0 || digits.length != 4) return;
    final fontSize = geometry.largeFontSize;
    final axes = _keyguardClockAxes(doze: doze.value);
    final paintColor = color.withValues(alpha: color.a * alpha);
    for (var i = 0; i < 4; i++) {
      final cell = geometry.largeCellAt(i);
      final painter = _keyguardClockText(
        digits[i],
        fontSize: fontSize,
        axes: axes,
        color: paintColor,
      );
      painter.paint(
        canvas,
        Offset(
          cell.center.dx - painter.width / 2,
          _capCentredTop(painter, fontSize, cell.center.dy),
        ),
      );
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _LargeClockPainter oldDelegate) =>
      oldDelegate.digits != digits ||
      oldDelegate.color != color ||
      oldDelegate.geometry.screen != geometry.screen ||
      oldDelegate.geometry.clockScale != geometry.clockScale ||
      oldDelegate.doze != doze ||
      oldDelegate.hidden != hidden;
}

/// The small clock's single line, from the start of its box and centred in
/// it, with proportional figures.
class _SmallClockPainter extends CustomPainter {
  _SmallClockPainter({
    required this.time,
    required this.geometry,
    required this.color,
    required this.doze,
    required this.shown,
  }) : super(repaint: Listenable.merge([doze, shown]));

  final String time;
  final _KeyguardGeometry geometry;
  final Color color;
  final Animation<double> doze;
  final Animation<double> shown;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = shown.value;
    if (alpha <= 0.0) return;
    final fontSize = geometry.smallFontSize;
    final painter = _keyguardClockText(
      time,
      fontSize: fontSize,
      axes: _keyguardClockAxes(doze: doze.value),
      color: color.withValues(alpha: color.a * alpha),
      features: const [FontFeature.proportionalFigures()],
    );
    final box = geometry.smallBox;
    painter.paint(
      canvas,
      Offset(box.left, _capCentredTop(painter, fontSize, box.center.dy)),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(covariant _SmallClockPainter oldDelegate) =>
      oldDelegate.time != time ||
      oldDelegate.color != color ||
      oldDelegate.geometry.screen != geometry.screen ||
      oldDelegate.doze != doze ||
      oldDelegate.shown != shown;
}

/// The keyguard's bottom area: the lock icon, and under it the indication
/// line (the charging state, or "Swipe up to open" for a while after a tap
/// on the face). Both fade as the face is swiped away.
class _KeyguardBottomArea extends ConsumerWidget {
  const _KeyguardBottomArea({
    required this.face,
    required this.fadeDistance,
    required this.hint,
  });

  final ValueListenable<Offset> face;
  final double fadeDistance;

  /// Whether the swipe hint replaces the charging state.
  final ValueListenable<bool> hint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // The Dynamic Bar's chip replaces the indication (ax_dynamic_bar_
    // keyguard_enabled); otherwise the charging line, with the charging
    // stats under it.
    final chip = ref.watch(
      shellSettingsProvider.select(
        (s) => s.statusBar.dynamicBar && s.statusBar.dynamicBarKeyguard,
      ),
    );
    final lines = chip
        ? const <String>[]
        : watchKeyguardChargingLines(context, ref);
    // The owner's text takes turns with the charging state, and shows under
    // the chip's place only while that is empty.
    final free =
        !chip ||
        ref.watch(dynamicBarProvider.select((s) => s.keyguardEvent == null));
    final text = ref.watch(
      shellSettingsProvider.select((s) => s.lockScreen.text),
    );
    final said = <String>[
      if (lines.isNotEmpty) lines.join('\n'),
      if (free && text.isNotEmpty) text,
    ];
    final size = MediaQuery.sizeOf(context);
    final geometry = _KeyguardGeometry(size);
    final dp = geometry.dp;
    final style = _keyguardDateStyle(dp).copyWith(
      fontSize: _KeyguardGeometry.indicationTextSize * dp,
      fontVariations: const [FontVariation('wght', 400)],
    );
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: face,
        builder: (context, child) =>
            Opacity(opacity: 1.0 - _swiped(face, fadeDistance), child: child),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top:
                  size.height -
                  (geometry.lockIconFromBottom +
                          _KeyguardGeometry.lockIconSize / 2) *
                      dp,
              height: _KeyguardGeometry.lockIconSize * dp,
              child: Center(
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: _KeyguardGeometry.lockIconSize * dp,
                  color: ShellMediaColors.lightForeground,
                  shadows: style.shadows,
                ),
              ),
            ),
            Positioned(
              left: _KeyguardGeometry.indicationPadding * dp,
              right: _KeyguardGeometry.indicationPadding * dp,
              top:
                  size.height -
                  (geometry.indicationFromBottom +
                          _KeyguardGeometry.indicationHeight / 2) *
                      dp,
              height: _KeyguardGeometry.indicationHeight * dp,
              child: ValueListenableBuilder<bool>(
                valueListenable: hint,
                // The chip takes touches: _KeyguardDynamicBar draws it.
                builder: (context, hinting, _) => _KeyguardIndication(
                  said: hinting ? [l10n.lockIndicationSwipeUp] : said,
                  style: style,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The indication line: each of [said] in turn
/// (KeyguardIndicationRotateTextViewController).
class _KeyguardIndication extends ConsumerStatefulWidget {
  const _KeyguardIndication({required this.said, required this.style});

  final List<String> said;
  final TextStyle style;

  @override
  ConsumerState<_KeyguardIndication> createState() =>
      _KeyguardIndicationState();
}

class _KeyguardIndicationState extends ConsumerState<_KeyguardIndication> {
  /// DEFAULT_INDICATION_SHOW_LENGTH.
  static const Duration _each = Duration(milliseconds: 3500);

  Timer? _turn;
  int _at = 0;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_KeyguardIndication old) {
    super.didUpdateWidget(old);
    if (old.said.length != widget.said.length) _follow();
  }

  void _follow() {
    _turn?.cancel();
    _turn = null;
    _at = 0;
    if (widget.said.length < 2) return;
    _turn = Timer.periodic(_each, (_) {
      // Nothing moves on a dark screen or the always-on display.
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != null && state != AppLifecycleState.resumed) return;
      if (ref.read(larksBridgeProvider).ambientDisplayActive) return;
      setState(() => _at = (_at + 1) % widget.said.length);
    });
  }

  @override
  void dispose() {
    _turn?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _at < widget.said.length ? widget.said[_at] : null;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: text == null
          ? const SizedBox.shrink()
          : Center(
              key: ValueKey<String>(text),
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: widget.style,
              ),
            ),
    );
  }
}

/// The Dynamic Bar on the lock screen (AxDynamicBarKeyguardChipSection):
/// the chip where the indication goes, and, once tapped, the event's card
/// in its place between the small clock and 16 dp above the lock icon, the
/// lock screen notifications hidden meanwhile. A tap beside the card closes
/// it. Both fade as the face is swiped away.
class _KeyguardDynamicBar extends ConsumerStatefulWidget {
  const _KeyguardDynamicBar({
    required this.face,
    required this.fadeDistance,
    required this.hint,
  });

  final ValueListenable<Offset> face;
  final double fadeDistance;

  /// Whether the swipe hint takes the indication's place.
  final ValueListenable<bool> hint;

  @override
  ConsumerState<_KeyguardDynamicBar> createState() =>
      _KeyguardDynamicBarState();
}

class _KeyguardDynamicBarState extends ConsumerState<_KeyguardDynamicBar> {
  @override
  void initState() {
    super.initState();
    // canShow: the card closes as the shade comes over the lock screen.
    LockShadeHandover.covering.addListener(_covered);
  }

  @override
  void dispose() {
    LockShadeHandover.covering.removeListener(_covered);
    super.dispose();
  }

  void _covered() {
    if (LockShadeHandover.covering.value) {
      ref.read(dynamicBarProvider.notifier).collapseKeyguard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(
      shellSettingsProvider.select(
        (s) => s.statusBar.dynamicBar && s.statusBar.dynamicBarKeyguard,
      ),
    );
    if (!enabled) return const SizedBox.shrink();
    final state = ref.watch(dynamicBarProvider);
    final event = state.keyguardEvent;
    final expanded = state.keyguardExpanded && event != null;
    final size = MediaQuery.sizeOf(context);
    final geometry = _KeyguardGeometry(size);
    final dp = geometry.dp;
    final areaTop = geometry.smallBox.bottom;
    final areaBottom =
        size.height -
        (geometry.lockIconFromBottom +
                _KeyguardGeometry.lockIconSize / 2 +
                16) *
            dp;
    return AnimatedBuilder(
      animation: widget.face,
      builder: (context, child) => Opacity(
        opacity: 1.0 - _swiped(widget.face, widget.fadeDistance),
        child: child,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The card: fadeIn (defaultEffects), fadeOut 250 ms.
          Positioned(
            left: 0,
            right: 0,
            top: areaTop,
            height: math.max(0.0, areaBottom - areaTop),
            child: IgnorePointer(
              ignoring: !expanded,
              child: AnimatedOpacity(
                opacity: expanded ? 1 : 0,
                duration: Duration(milliseconds: expanded ? 200 : 250),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      ref.read(dynamicBarProvider.notifier).collapseKeyguard(),
                  child: event == null
                      ? const SizedBox.shrink()
                      : PixelShadeViewport(
                          scale: dp,
                          child: Center(
                            child: DynamicBarKeyguardCard(
                              key: ValueKey(event.id),
                              event: event,
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
          // The chip: in after 300 ms (fade + scale 0.9 over 200 ms), out
          // fast, while the card is open.
          Positioned(
            left: _KeyguardGeometry.indicationPadding * dp + 56 * dp,
            right: _KeyguardGeometry.indicationPadding * dp + 56 * dp,
            top:
                size.height -
                (geometry.indicationFromBottom +
                        _KeyguardGeometry.indicationHeight / 2) *
                    dp,
            height: _KeyguardGeometry.indicationHeight * dp,
            child: ValueListenableBuilder<bool>(
              valueListenable: widget.hint,
              builder: (context, hinting, child) {
                final shown = !hinting && !expanded;
                return IgnorePointer(
                  ignoring: !shown,
                  child: _KeyguardChipVisibility(visible: shown, child: child!),
                );
              },
              child: Center(child: KeyguardDynamicBarChip(dp: dp)),
            ),
          ),
          // Bottom-left and bottom-right quick affordance shortcuts
          // (long-press to activate, matching Android 14+ KeyguardBottomArea).
          _KeyguardBottomShortcuts(
            dp: dp,
            expanded: expanded,
            hint: widget.hint,
          ),
        ],
      ),
    );
  }
}

/// EvolutionX's Now Playing on the lock screen & AOD (`nowplaying_enabled`):
/// track title and artist near the bottom, above the charging pill.
class _KeyguardNowPlaying extends ConsumerWidget {
  const _KeyguardNowPlaying({
    required this.face,
    required this.fadeDistance,
    required this.ambient,
  });

  final ValueListenable<Offset> face;
  final double fadeDistance;
  final Animation<double> ambient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(
      shellSettingsProvider.select((s) => s.lockScreen),
    );
    if (!settings.nowPlaying) return const SizedBox.shrink();
    final card = ref.watch(mediaCardProvider);
    if (card == null || card.playback.status != MprisPlaybackStatus.playing) {
      return const SizedBox.shrink();
    }
    final title = card.playback.title.trim();
    if (title.isEmpty) return const SizedBox.shrink();
    final artist = card.playback.artists.join(', ').trim();
    final size = MediaQuery.sizeOf(context);
    final geometry = _KeyguardGeometry(size);
    final dp = geometry.dp;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: Listenable.merge([face, ambient]),
        builder: (context, child) {
          final swipeOpacity = fadeDistance <= 0
              ? 1.0
              : (1.0 - face.value.dy.abs() / fadeDistance).clamp(0.0, 1.0);
          final aodFactor = settings.nowPlayingAod
              ? 1.0
              : (1.0 - ambient.value).clamp(0.0, 1.0);
          final opacity = swipeOpacity * aodFactor;
          if (opacity <= 0.001) return const SizedBox.shrink();
          return Opacity(opacity: opacity, child: child);
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 32 * dp,
              right: 32 * dp,
              bottom:
                  (geometry.lockIconFromBottom +
                      _KeyguardGeometry.lockIconSize / 2 +
                      16) *
                  dp,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15 * dp,
                      height: 20 / 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFFFFFFF),
                      shadows: const <Shadow>[
                        Shadow(color: Color(0x66000000), blurRadius: 4),
                      ],
                    ),
                  ),
                  if (artist.isNotEmpty)
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13 * dp,
                        height: 18 / 13,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xB8FFFFFF),
                        shadows: const <Shadow>[
                          Shadow(color: Color(0x66000000), blurRadius: 4),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom-corner 48 dp quick-affordance shortcut buttons on the lock screen.
class _KeyguardBottomShortcuts extends ConsumerWidget {
  const _KeyguardBottomShortcuts({
    required this.dp,
    required this.expanded,
    required this.hint,
    this.shownLeft,
    this.shownRight,
  });

  final double dp;

  /// Shortcuts to show in place of the settings', for a picture of them.
  final String? shownLeft;
  final String? shownRight;
  final bool expanded;
  final ValueListenable<bool> hint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String left =
        shownLeft ??
        ref.watch(
          shellSettingsProvider.select((s) => s.lockScreen.leftShortcut),
        );
    final String right =
        shownRight ??
        ref.watch(
          shellSettingsProvider.select((s) => s.lockScreen.rightShortcut),
        );
    if (left == 'none' && right == 'none') return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final geometry = _KeyguardGeometry(size);
    final top =
        size.height -
        (geometry.indicationFromBottom +
                _KeyguardGeometry.indicationHeight / 2) *
            dp;
    final buttonSize = 48 * dp;
    return ValueListenableBuilder<bool>(
      valueListenable: hint,
      builder: (context, hinting, _) {
        final shown = !hinting && !expanded;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (left != 'none')
              Positioned(
                left: _KeyguardGeometry.indicationPadding * dp,
                top: top,
                width: buttonSize,
                height: buttonSize,
                child: IgnorePointer(
                  ignoring: !shown,
                  child: AnimatedOpacity(
                    opacity: shown ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: _KeyguardShortcutButton(
                      action: left,
                      size: buttonSize,
                    ),
                  ),
                ),
              ),
            if (right != 'none')
              Positioned(
                right: _KeyguardGeometry.indicationPadding * dp,
                top: top,
                width: buttonSize,
                height: buttonSize,
                child: IgnorePointer(
                  ignoring: !shown,
                  child: AnimatedOpacity(
                    opacity: shown ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: _KeyguardShortcutButton(
                      action: right,
                      size: buttonSize,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _KeyguardShortcutButton extends ConsumerStatefulWidget {
  const _KeyguardShortcutButton({required this.action, required this.size});

  final String action;
  final double size;

  @override
  ConsumerState<_KeyguardShortcutButton> createState() =>
      _KeyguardShortcutButtonState();
}

class _KeyguardShortcutButtonState
    extends ConsumerState<_KeyguardShortcutButton> {
  bool _pressed = false;

  void _trigger() {
    Haptic.heavyClick.play();
    switch (widget.action) {
      case 'flashlight':
        ref.read(flashlightProvider.notifier).toggle();
      case 'dnd':
        ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
      case 'mute':
        final current = ref.read(shellSettingsProvider).sound.ringerMode;
        ref
            .read(shellSettingsProvider.notifier)
            .setRingerMode(
              current == PhoneRingerMode.silent
                  ? PhoneRingerMode.normal
                  : PhoneRingerMode.silent,
            );
      case 'camera':
        ref.read(unlockThenProvider.notifier).run(cameraOpener(ref));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final active = switch (widget.action) {
      'flashlight' => ref.watch(flashlightProvider.select((s) => s.on)),
      'dnd' => ref.watch(
        desktopNotificationsProvider.select((s) => s.doNotDisturb),
      ),
      'mute' =>
        ref.watch(shellSettingsProvider.select((s) => s.sound.ringerMode)) ==
            PhoneRingerMode.silent,
      _ => false,
    };
    final icon = switch (widget.action) {
      'flashlight' =>
        active ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
      'camera' => Icons.photo_camera_outlined,
      'dnd' =>
        active
            ? Icons.do_not_disturb_on_rounded
            : Icons.do_not_disturb_off_outlined,
      'mute' =>
        active ? Icons.notifications_off_rounded : Icons.notifications_outlined,
      _ => Icons.circle_outlined,
    };
    final bg = active ? scheme.primaryContainer : const Color(0x8A1E1E1E);
    final fg = active ? scheme.onPrimaryContainer : const Color(0xFFFFFFFF);
    return HoldDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onLongPress: () {
        setState(() => _pressed = false);
        _trigger();
      },
      child: AnimatedScale(
        scale: _pressed ? 1.12 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: AndroidInterpolators.fastOutSlowIn,
        child: DecoratedBox(
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Center(
            child: Icon(icon, size: widget.size * 0.46, color: fg),
          ),
        ),
      ),
    );
  }
}

/// AnimatedVisibility for the chip: in with fade + scale from 0.9 over
/// 200 ms after 300 ms; out with fade + scale to 0.9 over 150 ms.
class _KeyguardChipVisibility extends StatefulWidget {
  const _KeyguardChipVisibility({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  State<_KeyguardChipVisibility> createState() =>
      _KeyguardChipVisibilityState();
}

class _KeyguardChipVisibilityState extends State<_KeyguardChipVisibility>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.visible ? 1 : 0,
  );
  Timer? _delay;

  @override
  void didUpdateWidget(_KeyguardChipVisibility old) {
    super.didUpdateWidget(old);
    if (old.visible == widget.visible) return;
    _delay?.cancel();
    if (widget.visible) {
      _delay = Timer(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        _controller.animateTo(
          1,
          duration: const Duration(milliseconds: 200),
          curve: AndroidInterpolators.fastOutSlowIn,
        );
      });
    } else {
      _controller.animateTo(
        0,
        duration: const Duration(milliseconds: 150),
        curve: AndroidInterpolators.fastOutSlowIn,
      );
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _controller,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.9, end: 1).animate(_controller),
        child: widget.child,
      ),
    );
  }
}
