part of 'lock_screen_layer.dart';

// Android's alternate bouncer: after a tap on something the lock protects
// (a notification on the lock screen, or something in the shade over it),
// while the fingerprint can unlock, SystemUI asks for the fingerprint before
// the PIN. Ported from AOSP SystemUI (android17-security-release), values
// checked against EvolutionX's own SystemUIGoogle (decoded) and the owner's
// EvolutionX capture of it:
// - keyguard/ui/binder/AlternateBouncerViewBinder.kt: its own window over
//   everything else of SystemUI (status bar and shade included; only the
//   navigation bar stays above), a full-screen ScrimView, the UDFPS icon on
//   the sensor, a message area, and tap / swipe-up-anywhere / back.
// - res/layout/alternate_bouncer.xml: the scrim fills the window; the
//   message area sits status_bar_height + keyguard_lock_padding (20 dp) down.
// No hole around the sensor and no prompt text: the message area only shows
// fingerprint messages (AlternateBouncerMessageAreaViewModel).

/// Whether the alternate bouncer is up, and what it asks the lock screen.
final alternateBouncerProvider =
    NotifierProvider<AlternateBouncer, AlternateBouncerState>(
      AlternateBouncer.new,
    );

@immutable
class AlternateBouncerState {
  const AlternateBouncerState({
    this.showing = false,
    this.toGone = false,
    this.pinRequest = 0,
    this.backRequest = 0,
  });

  final bool showing;

  /// It left because the phone unlocked (ALTERNATE_BOUNCER -> GONE).
  final bool toGone;

  /// Bumped when a tap or a swipe up asks for the PIN bouncer
  /// (AlternateBouncerViewModel.onTapped -> showPrimaryBouncer).
  final int pinRequest;

  /// Bumped on Back (AlternateBouncerViewModel.onBackRequested: hide and
  /// drop the dismiss action, so the tapped notification does not open).
  final int backRequest;

  AlternateBouncerState copyWith({
    bool? showing,
    bool? toGone,
    int? pinRequest,
    int? backRequest,
  }) => AlternateBouncerState(
    showing: showing ?? this.showing,
    toGone: toGone ?? this.toGone,
    pinRequest: pinRequest ?? this.pinRequest,
    backRequest: backRequest ?? this.backRequest,
  );
}

class AlternateBouncer extends Notifier<AlternateBouncerState> {
  @override
  AlternateBouncerState build() => const AlternateBouncerState();

  void show() {
    if (!state.showing) state = state.copyWith(showing: true, toGone: false);
  }

  void hide({bool toGone = false}) {
    if (state.showing) state = state.copyWith(showing: false, toGone: toGone);
  }

  void requestPin() => state = state.copyWith(pinRequest: state.pinRequest + 1);

  void requestBack() =>
      state = state.copyWith(backRequest: state.backRequest + 1);
}

/// Drawn by the secure stage over the lock screen and the shade over it.
class AlternateBouncerOverlay extends ConsumerStatefulWidget {
  const AlternateBouncerOverlay({super.key});

  /// AlternateBouncerViewModel.alternateBouncerScrimAlpha (0.66f; the same
  /// in EvolutionX). Measured on the capture: white text 255 -> 87, 0.659.
  static const double scrimAlpha = 0.66;

  /// AlternateBouncerViewModel.scrimColor: Color.BLACK.
  static const Color scrimColor = Color(0xFF000000);

  /// FromLockscreenTransitionInteractor: LOCKSCREEN -> ALTERNATE_BOUNCER
  /// takes DEFAULT_DURATION, 400 ms, LINEAR (getDefaultAnimatorForTransitionsToState).
  static const int enterMs = 400;

  /// FromAlternateBouncerTransitionInteractor, LINEAR: TO_LOCKSCREEN_DURATION
  /// and TO_PRIMARY_BOUNCER_DURATION 300 ms, TO_GONE_DURATION 500 ms.
  static const int exitMs = 300;
  static const int toGoneMs = 500;

  /// SwipeUpGestureHandler: up by system_gestures_distance_threshold (24 dp)
  /// within SWIPE_TIMEOUT_MS (500 ms).
  static const double swipeDistanceDp = 24;
  static const int swipeTimeoutMs = 500;

  /// keyguard_lock_padding.
  static const double messageTopPaddingDp = 20;

  /// Keyguard.TextView: kg_status_line_font_size.
  static const double messageTextSizeDp = 14;

  /// AlternateBouncerUdfpsIconViewModel.alpha: the icon is in at half way.
  static double iconAlpha(double progress) => (progress * 2).clamp(0.0, 1.0);

  @override
  ConsumerState<AlternateBouncerOverlay> createState() =>
      _AlternateBouncerOverlayState();
}

class _AlternateBouncerOverlayState
    extends ConsumerState<AlternateBouncerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController(vsync: this);

  /// Rejections seen when it came up: a later one shows the message.
  int _rejectionsAtShow = 0;

  Offset? _swipeStart;
  Duration? _swipeStartTime;

  @override
  void initState() {
    super.initState();
    // Mounted while it is already up (the lock layer came back): come in
    // once the tree's inherited values can be read.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(alternateBouncerProvider).showing) _enter();
    });
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _enter() {
    _rejectionsAtShow = ref.read(authenticationProvider).fingerprintRejectCount;
    if (MediaQuery.disableAnimationsOf(context)) {
      _progress.value = 1;
      return;
    }
    _progress.animateTo(
      1,
      duration: androidDuration(AlternateBouncerOverlay.enterMs),
      curve: Curves.linear,
    );
  }

  void _exit(bool toGone) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _progress.value = 0;
      return;
    }
    _progress.animateBack(
      0,
      duration: androidDuration(
        toGone
            ? AlternateBouncerOverlay.toGoneMs
            : AlternateBouncerOverlay.exitMs,
      ),
      curve: Curves.linear,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AlternateBouncerState>(alternateBouncerProvider, (
      previous,
      next,
    ) {
      if (next.showing && !(previous?.showing ?? false)) _enter();
      if (!next.showing && (previous?.showing ?? false)) _exit(next.toGone);
    });
    final state = ref.watch(alternateBouncerProvider);
    final authentication = ref.watch(authenticationProvider);
    final rejected =
        state.showing &&
        authentication.fingerprintRejectCount > _rejectionsAtShow;
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final turns = phoneQuarterTurns(ref);
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        final progress = _progress.value;
        if (progress <= 0 && !state.showing) return const SizedBox.shrink();
        final size = MediaQuery.sizeOf(context);
        // The lock ring's dp (_LockFingerprintRing), so both sit as one.
        final dp = androidDp(size.shortestSide);
        final spot = authentication.fingerprintSensor;
        final sensor = spot == null ? null : turnedPanelRect(spot, turns);
        final center = sensor != null
            ? Offset(
                sensor.center.dx * size.width,
                sensor.center.dy * size.height,
              )
            : Offset(size.width / 2, size.height * 0.753);
        final radius = _AlternateBouncerIcon.radiusDp * dp;
        // registerForDismissGestures: only once fully in.
        final gestures = state.showing && progress >= 1;
        return IgnorePointer(
          ignoring: !state.showing,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) {
                  _swipeStart = event.localPosition;
                  _swipeStartTime = event.timeStamp;
                },
                onPointerMove: (event) {
                  final start = _swipeStart;
                  final startTime = _swipeStartTime;
                  if (!gestures || start == null || startTime == null) return;
                  if (start.dy - event.localPosition.dy >=
                          AlternateBouncerOverlay.swipeDistanceDp * dp &&
                      event.timeStamp - startTime <
                          const Duration(
                            milliseconds:
                                AlternateBouncerOverlay.swipeTimeoutMs,
                          )) {
                    _swipeStart = null;
                    ref.read(alternateBouncerProvider.notifier).requestPin();
                  }
                },
                onPointerUp: (_) => _swipeStart = null,
                onPointerCancel: (_) => _swipeStart = null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // TapGestureDetector (onSingleTapUp) -> onTapped. A touch
                  // on the sensor is the fingerprint's: UdfpsController
                  // takes it before the window's gestures.
                  onTapUp: (details) {
                    if (!gestures) return;
                    if ((details.localPosition - center).distance <= radius) {
                      return;
                    }
                    ref.read(alternateBouncerProvider.notifier).requestPin();
                  },
                  child: ColoredBox(
                    color: AlternateBouncerOverlay.scrimColor.withValues(
                      alpha: AlternateBouncerOverlay.scrimAlpha * progress,
                    ),
                  ),
                ),
              ),
              if (rejected)
                Positioned(
                  left: 0,
                  right: 0,
                  top:
                      (ReferenceShellMetrics.statusBarDp(
                            MediaQuery.sizeOf(context),
                          ) +
                          AlternateBouncerOverlay.messageTopPaddingDp) *
                      dp,
                  child: IgnorePointer(
                    child: Text(
                      // BiometricMessageInteractor.fingerprintFailMessage:
                      // fingerprint_udfps_error_not_match.
                      l10n.lockFingerprintNotRecognized,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _keyguardDateStyle(dp).copyWith(
                        fontSize:
                            AlternateBouncerOverlay.messageTextSizeDp * dp,
                        // Keyguard.TextView: materialColorOnSurface.
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: center.dx - radius,
                top: center.dy - radius,
                width: radius * 2,
                height: radius * 2,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: AlternateBouncerOverlay.iconAlpha(progress),
                    child: _AlternateBouncerIcon(scheme: scheme, dp: dp),
                  ),
                ),
              ),
              // The navigation bar's window is above the alternate bouncer:
              // its handle is not dimmed (capture: 235 under the scrim).
              Positioned(
                left: 0,
                right: 0,
                bottom: AndroidHomeHandle.bottomDp * dp,
                child: IgnorePointer(
                  child: Center(
                    child: AndroidHomeHandle(dp: dp, overLight: false),
                  ),
                ),
              ),
              if (state.showing)
                MobileBackGestureLayer(
                  onBack: ref
                      .read(alternateBouncerProvider.notifier)
                      .requestBack,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The UDFPS icon of the alternate bouncer (DeviceEntryIconView bound by
/// AlternateBouncerViewBinder.optionallyAddUdfpsViews), on the sensor.
class _AlternateBouncerIcon extends StatelessWidget {
  const _AlternateBouncerIcon({required this.scheme, required this.dp});

  final ColorScheme scheme;
  final double dp;

  /// The sensor's bounds (AlternateBouncerUdfpsIconViewModel.iconLocation),
  /// which the lock screen's ring also fills: 32 dp. Capture: 188 px across.
  static const double radiusDp = 32;

  /// The AOSP ic_fingerprint glyph at the lock ring's size. Capture: 64x85 px.
  static const double glyphHeightDp = 48;

  @override
  Widget build(BuildContext context) {
    final h = glyphHeightDp * dp;
    final w = h * (46.0 / 65.0);
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        // DeviceEntryBackgroundViewModel.color: with lockscreen blur,
        // SurfaceEffectColors.surfaceEffect1 (neutral tone 6 at 0.54); bgAlpha 1.
        color: scheme.surfaceEffect1,
      ),
      child: Center(
        child: SvgPicture.string(
          _lockFingerprintSvg,
          width: w,
          height: h,
          // AlternateBouncerUdfpsIconViewModel.fgIconColor:
          // textColorPrimary (materialColorOnSurface, #E0E6EE on the capture).
          colorFilter: ColorFilter.mode(scheme.onSurface, BlendMode.srcIn),
        ),
      ),
    );
  }
}
