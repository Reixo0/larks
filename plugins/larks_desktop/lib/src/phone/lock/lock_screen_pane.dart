part of 'lock_screen_layer.dart';

class _DesktopLockEntrance extends StatelessWidget {
  const _DesktopLockEntrance({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = AndroidInterpolators.standardDecelerate.transform(
          animation.value,
        );
        return Opacity(
          opacity: 0.35 + progress * 0.65,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - progress)),
            child: Transform.scale(
              scale: 0.992 + progress * 0.008,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

enum _LockCredential { pin, password, sim }

/// A part of the lock face the always-on picture leaves out: it fades out as
/// the panel goes to the always-on picture and back in as it lights up.
class _AmbientHidden extends StatelessWidget {
  const _AmbientHidden({required this.opacity, required this.child});

  final Animation<double> opacity;

  /// May be positioned: it sits in a full-size stack of its own.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeSnapshot(
      opacity: opacity,
      child: Stack(fit: StackFit.expand, children: [child]),
    );
  }
}

class _LockScreenPane extends ConsumerStatefulWidget {
  const _LockScreenPane({
    super.key,
    required this.unlockProgress,
    required this.authenticationEnabled,
    required this.desktop,
    this.ambient = kAlwaysDismissedAnimation,
    this.clockDoze = kAlwaysDismissedAnimation,
    this.ambientOnly = false,
    this.ambientCharging = false,
    this.pulse = false,
  });

  final Animation<double> unlockProgress;
  final bool authenticationEnabled;
  final bool desktop;

  /// Only the always-on picture, over an unlocked phone.
  final bool ambientOnly;

  /// True while the charging animation should use its AOD mode.
  final bool ambientCharging;

  /// 1 while the panel shows the always-on picture: the time, the date, the
  /// wallpaper's subject and the fingerprint mark. Everything else fades
  /// with it.
  final Animation<double> ambient;

  /// The same for the clock's weight and width, which have their own curve.
  final Animation<double> clockDoze;

  /// The always-on picture is a notification's pulse: the notifications
  /// stay in it.
  final bool pulse;

  @override
  ConsumerState<_LockScreenPane> createState() => _LockScreenPaneState();
}

class _LockScreenPaneState extends ConsumerState<_LockScreenPane>
    with TickerProviderStateMixin {
  static const double _unlockThreshold = 0.46;

  /// Android 17's swipe to the bouncer, measured on the emulator at this
  /// phone's size: the lock screen stays put; past 5 % of the height the
  /// bouncer comes up (ALPHA_EXPANSION_THRESHOLD 0.95). On release a fling
  /// (FlingAnimationUtils' 250 dp/s) opens it upward, a slower release only
  /// past 41 % of the height (half the panel's travel), and nothing under
  /// 160 dp opens it (the falsing distance classifier).
  static const double _bouncerPeekFraction = 0.05;
  static const double _bouncerFlingVelocity = 250;
  static const Duration _snapDuration = Duration(milliseconds: 210);
  static const Duration _revealDuration = Duration(milliseconds: 250);

  /// Mobile: the clock, notifications and swipe pill move as one face. The
  /// finger drags it, and it slides off the top while a credential is asked
  /// for. Updates move its layers only.
  final ValueNotifier<Offset> _face = ValueNotifier<Offset>(Offset.zero);
  late final Ticker _motion;
  double _motionStart = 0.0;
  double _motionTarget = 0.0;
  Duration _motionDuration = Duration.zero;
  Curve _motionCurve = Curves.linear;
  double _height = 0.0;
  bool _dragging = false;

  /// Mobile: how far the finger has gone since the swipe began (up is
  /// negative), and whether it has brought the bouncer up.
  double _swipeOffset = 0;
  bool _peeked = false;

  /// Mobile: the clock, notifications and the rest of the lock face; out in
  /// 100 ms when the bouncer comes up, back in 200 ms when it goes.
  late final AnimationController _lockContent = AnimationController(
    vsync: this,
    value: 1,
  );

  /// The drag went down first: it pulls the shade over the lock screen, as
  /// on Android, instead of moving the face.
  bool _pullsShade = false;

  /// The shade it pulls. Kept here: [dispose] lets go of it, and `ref` cannot
  /// be used any more by then.
  late final ShadeExpansionHandle _shade;

  /// How far the finger has pulled the shade from the lock screen.
  double _pulled = 0;
  bool _directionKnown = false;
  final TextEditingController _responseController = TextEditingController();
  final FocusNode _responseFocus = FocusNode(
    debugLabel: 'lock-authentication-response',
  );
  bool _authenticationVisible = false;
  int? _focusedPromptSequence;

  /// The user asked for the account password although a PIN is set.
  bool _usePassword = false;

  /// A credential switch waits for the cancelled attempt to end.
  bool _beginWhenIdle = false;

  /// Mobile: the PIN keypad or the password panel comes up as the lock screen
  /// blurs and fades (verified on Android 16/17 emulator: once the upward swipe
  /// crosses 5 % of screen height, the blur and staggered KeyguardPINView
  /// appear cascade trigger immediately at a constant speed independent of
  /// finger velocity).
  late final AnimationController _credentialReveal = AnimationController(
    vsync: this,
    duration: _revealDuration,
  )..addStatusListener(_credentialRevealStatusChanged);
  late final Animation<double> _pinStageReveal = _credentialReveal;
  bool _credentialShown = false;

  /// True while the user's finger is directly driving `_credentialReveal`
  /// (pulling the bouncer up from the lock face or dragging it back down).
  bool _bouncerDragging = false;
  double _dismissDragOffset = 0.0;

  /// Which credential the reveal last showed, so a keypad keeps fading out
  /// after it is dismissed and the password panel never borrows it.
  _LockCredential _revealed = _LockCredential.password;

  /// What larksd last heard: the reader answers only on the fingerprint
  /// face. Null until this pane has said it, and again after a new lock.
  bool? _fingerprintOffered;

  /// The opacity of everything the always-on picture leaves out.
  late Animation<double> _ambientHidden = ReverseAnimation(widget.ambient);

  /// Mobile: the clock goes small while notifications show, as Android's.
  late final AnimationController _clockSmall = AnimationController(
    vsync: this,
    duration: _KeyguardClockSwitch.duration,
  );
  bool? _clockSmallTarget;

  /// Mobile: "Swipe up to open" for a while after a tap on the face.
  final ValueNotifier<bool> _swipeHint = ValueNotifier<bool>(false);
  Timer? _swipeHintTimer;

  /// Mobile: Android's alternate bouncer is up (the fingerprint asked for
  /// before the PIN after a tap on something the lock protects).
  bool get _alternateBouncerUp => ref.read(alternateBouncerProvider).showing;

  /// KeyguardIndicationController's DEFAULT_HIDE_DELAY_MS.
  static const Duration _swipeHintDuration = Duration(milliseconds: 3500);
  StreamSubscription<bool>? _screenPowerOffChanges;

  @override
  void initState() {
    super.initState();
    _shade = ref.read(shadeExpansionProvider);
    _motion = createTicker(_syncMotion);
    widget.ambient.addStatusListener(_ambientStatusChanged);
    _screenPowerOffChanges = ref
        .read(larksBridgeProvider)
        .screenPowerOff
        .listen(_screenPowerOffChanged);
  }

  @override
  void didUpdateWidget(covariant _LockScreenPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ambient != widget.ambient) {
      oldWidget.ambient.removeStatusListener(_ambientStatusChanged);
      widget.ambient.addStatusListener(_ambientStatusChanged);
      _ambientHidden = ReverseAnimation(widget.ambient);
    }
  }

  /// The always-on picture shows the face at home: an open PIN pad or
  /// password panel closes as it starts.
  void _ambientStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.forward) {
      _resetBouncerImmediately();
    }
  }

  /// When the screen wakes after powering off, any PIN/password bouncer that
  /// was open or mid-animation before sleep is dismissed immediately so the
  /// user returns to the clean lock screen face—unless the wake was triggered
  /// by fingerprint lockout, in which case the bouncer stays open.
  void _screenPowerOffChanged(bool off) {
    // The alternate bouncer leaves with the screen, and the tap with it.
    if (off && _alternateBouncerUp) _cancelAuthentication();
    if (!off) {
      if (ref.read(authenticationProvider).fingerprintLockedOut) {
        _showAuthentication();
      } else {
        _resetBouncerImmediately();
      }
    }
  }

  void _resetBouncerImmediately() {
    if (!mounted) return;
    final needsReset =
        _authenticationVisible ||
        _peeked ||
        _dragging ||
        _bouncerDragging ||
        _credentialShown ||
        _credentialReveal.value > 0.0 ||
        _lockContent.value < 1.0 ||
        _face.value != Offset.zero;
    if (!needsReset) return;
    _dragging = false;
    _bouncerDragging = false;
    _peeked = false;
    _swipeOffset = 0;
    _dismissDragOffset = 0;
    if (_motion.isActive) _motion.stop();
    _face.value = Offset.zero;
    _credentialReveal.value = 0.0;
    _credentialShown = false;
    _lockContent.value = 1.0;
    _cancelAuthentication();
  }

  @override
  void dispose() {
    // A pull the pane started (an unlock took the lock screen away under
    // the finger) still holds the shade: let it go, or no later pull opens it.
    _releaseShadePull();
    _screenPowerOffChanges?.cancel();
    _responseController.clear();
    _responseController.dispose();
    _responseFocus.dispose();
    widget.ambient.removeStatusListener(_ambientStatusChanged);
    _motion.dispose();
    _face.dispose();
    _credentialReveal.dispose();
    _lockContent.dispose();
    _clockSmall.dispose();
    _swipeHintTimer?.cancel();
    _swipeHint.dispose();
    super.dispose();
  }

  /// The first frame takes the clock's size as it is; later changes
  /// animate after the frame.
  void _syncClockSize(bool small) {
    if (small == _clockSmallTarget) return;
    final first = _clockSmallTarget == null;
    _clockSmallTarget = small;
    if (first || MediaQuery.disableAnimationsOf(context)) {
      _clockSmall.value = small ? 1.0 : 0.0;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || small != _clockSmallTarget) return;
      if (small) {
        _clockSmall.forward();
      } else {
        _clockSmall.reverse();
      }
    });
  }

  void _showSwipeHint() {
    _swipeHint.value = true;
    _swipeHintTimer?.cancel();
    _swipeHintTimer = Timer(_swipeHintDuration, () {
      if (mounted) _swipeHint.value = false;
    });
  }

  bool _pinMode(AuthenticationState authentication) =>
      authentication.pinConfigured &&
      !_usePassword &&
      (authentication.prompt?.isPin ?? true);

  void _credentialRevealStatusChanged(AnimationStatus status) {
    if (mounted && status == AnimationStatus.dismissed) {
      setState(() {});
    }
  }

  /// Visibility is derived in build; the controller starts after the frame so
  /// status callbacks never run inside build. The face follows: off the top
  /// while a credential is shown, home otherwise, from wherever it is.
  void _syncCredentialReveal(bool shown) {
    if (shown == _credentialShown) {
      return;
    }
    _credentialShown = shown;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || shown != _credentialShown) {
        return;
      }
      final hideFace = shown && !widget.desktop;
      if (MediaQuery.disableAnimationsOf(context)) {
        _credentialReveal.value = shown ? 1.0 : 0.0;
        _lockContent.value = hideFace ? 0.0 : 1.0;
        _motion.stop();
        _face.value = Offset.zero;
        return;
      }
      if (_bouncerDragging) {
        return;
      }
      if (shown) {
        if (_credentialReveal.value < 1.0 &&
            _credentialReveal.status != AnimationStatus.forward) {
          _credentialReveal.animateTo(
            1.0,
            duration: androidDuration(150),
            curve: AndroidInterpolators.standardDecelerate,
          );
        }
      } else {
        _credentialReveal.animateBack(
          0.0,
          duration: androidDuration(200),
          curve: AndroidInterpolators.standardAccelerate,
        );
      }
      // Android leaves the lock screen in place: it fades out fast (~100 ms)
      // as the bouncer triggers, and back in after the bouncer starts fading
      // out so the two never overlap.
      if (hideFace) {
        if (_lockContent.value > 0.0 &&
            _lockContent.status != AnimationStatus.reverse) {
          _lockContent.animateBack(
            0,
            duration: androidDuration(100),
            curve: Curves.linear,
          );
        }
      } else {
        _lockContent.animateTo(
          1,
          duration: androidDuration(250),
          curve: Interval(
            0.35,
            1.0,
            curve: AndroidInterpolators.standardDecelerate,
          ),
        );
      }
      if (!_dragging && _face.value.dy != 0) {
        _animateFaceTo(0, curve: Motion.standard);
      }
    });
  }

  /// Sent after the frame, so build stays free of platform messages.
  void _syncFingerprintOffer(bool offered) {
    if (offered == _fingerprintOffered) {
      return;
    }
    _fingerprintOffered = offered;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && offered == _fingerprintOffered) {
        ref.read(authenticationProvider.notifier).offerFingerprint(offered);
      }
    });
  }

  void _beginIfIdle(AuthenticationState authentication) {
    if (!_beginWhenIdle ||
        authentication.busy ||
        authentication.rateLimited ||
        !authentication.locked ||
        !authentication.available) {
      return;
    }
    _beginWhenIdle = false;
    ref.read(authenticationProvider.notifier).begin(password: _usePassword);
  }

  void _switchCredential({required bool password}) {
    _responseController.clear();
    setState(() {
      _usePassword = password;
      _beginWhenIdle = true;
      _authenticationVisible = true;
    });
    final authentication = ref.read(authenticationProvider);
    if (authentication.busy) {
      ref.read(authenticationProvider.notifier).cancel();
    } else {
      _beginIfIdle(authentication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authentication = ref.watch(authenticationProvider);
    if (widget.authenticationEnabled) {
      ref.listen<AuthenticationState>(authenticationProvider, (previous, next) {
        // larksd opens every new lock on the fingerprint face; the rebuild
        // this change causes tells it again what the pane shows.
        if (next.locked && !(previous?.locked ?? false)) {
          _fingerprintOffered = null;
        }
        // Unlocked: the alternate bouncer has done its job.
        if (!next.locked) {
          ref.read(alternateBouncerProvider.notifier).hide(toGone: true);
        }
        if (next.locked &&
            next.fingerprintLockedOut &&
            !(previous?.fingerprintLockedOut ?? false)) {
          _showAuthentication();
        }
        _beginIfIdle(next);
      });
    }
    // The shade over the lock screen asked for the unlock.
    if (widget.authenticationEnabled && !widget.desktop) {
      ref.listen<int>(
        unlockThenProvider.select((state) => state.request),
        (_, _) => _askForUnlock(),
      );
      // Back on the credential over the shade.
      ref.listen<int>(
        unlockThenProvider.select((state) => state.cancel),
        (_, _) => _cancelAuthentication(),
      );
      // The alternate bouncer: a tap or a swipe up asks for the PIN
      // (showPrimaryBouncer), Back gives up the unlock.
      ref.listen<int>(
        alternateBouncerProvider.select((state) => state.pinRequest),
        (_, _) => _showAuthentication(),
      );
      ref.listen<int>(
        alternateBouncerProvider.select((state) => state.backRequest),
        (_, _) => _cancelAuthentication(),
      );
    }
    // A pending SIM PIN comes first and needs no swipe.
    final simPending =
        widget.authenticationEnabled && ref.watch(simPinPendingProvider);
    if (widget.authenticationEnabled) {
      ref.listen<bool>(simPinPendingProvider, (_, pending) {
        if (pending) _cancelAuthentication();
      });
    }
    final pinMode = widget.authenticationEnabled && _pinMode(authentication);
    // Mobile follows the user: a cancelled attempt that larksd has not
    // closed yet must not hold the keypad up or block the next swipe.
    final credentialShown =
        simPending ||
        (!widget.desktop &&
            widget.authenticationEnabled &&
            _authenticationVisible);
    if (credentialShown || _peeked || _bouncerDragging) {
      _revealed = simPending
          ? _LockCredential.sim
          : pinMode
          ? _LockCredential.pin
          : _LockCredential.password;
    }
    _syncCredentialReveal(credentialShown);
    if (widget.authenticationEnabled) {
      _syncFingerprintOffer(!credentialShown);
    }
    final lockSettings = ref.watch(
      shellSettingsProvider.select((settings) => settings.lockScreen),
    );
    if (widget.authenticationEnabled &&
        authentication.prompt?.sequence != _focusedPromptSequence) {
      _focusedPromptSequence = authentication.prompt?.sequence;
      _responseController.clear();
      if (authentication.prompt?.requiresResponse ?? false) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && (_authenticationVisible || authentication.busy)) {
            _responseFocus.requestFocus();
          }
        });
      }
    }
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final power = ref.watch(effectivePowerStatusProvider);
    final cpu = widget.desktop && lockSettings.showSystemStatus
        ? ref.watch(cpuUsageProvider)
        : LoadSeries.empty;
    final gpus = widget.desktop && lockSettings.showSystemStatus
        ? ref.watch(gpuUsageProvider)
        : const <GpuLoad>[];
    final clock = HomeClockInfo.fromShell(
      now: now,
      locale: ref.watch(clockLocaleProvider),
      power: power,
    );
    final turns = phoneQuarterTurns(ref);
    final sensor = switch (authentication.fingerprintSensor) {
      final spot? => turnedPanelRect(spot, turns),
      null => null,
    };
    if (!widget.desktop) {
      // _LockNotifications shows notifications and media card under the small clock.
      final hasNotifs = ref.watch(
        desktopNotificationsProvider.select(
          (state) =>
              state.lockPreview != NotificationPreviewMode.hidden &&
              state.groups.isNotEmpty,
        ),
      );
      // Only active media shows on the lock screen (never a resume player).
      final hasMedia = ref.watch(
        mediaCardProvider.select((c) => c?.active ?? false),
      );
      final dynamicClock = ref.watch(
        shellSettingsProvider.select((s) => s.lockScreen.dynamicClock),
      );
      _syncClockSize(
        MediaQuery.orientationOf(context) == Orientation.landscape ||
            (widget.authenticationEnabled &&
                (!dynamicClock || hasNotifs || hasMedia)),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _height = size.height;
        // Mobile opens only by swiping up; a stray touch leaves the clock,
        // and a double tap turns the screen off, as on home.
        // The face can be caught again while it is still sliding home.
        // A swipe that brought the bouncer up keeps its handlers until it
        // ends: its release decides whether the bouncer stays.
        final allowsSwipe =
            widget.authenticationEnabled &&
            !widget.desktop &&
            (!credentialShown || _dragging);
        final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        final revealed =
            credentialShown || _peeked || _credentialReveal.value > 0.0
            ? _revealed
            : null;

        final content = Listener(
          // The shade gets ready under the finger: a pull may follow.
          onPointerDown: allowsSwipe
              ? (event) {
                  if (!mounted) return;
                  ref
                      .read(shadeExpansionProvider)
                      .current
                      ?.touchDown(event.pointer);
                }
              : null,
          onPointerUp: (event) {
            if (!mounted) return;
            ref.read(shadeExpansionProvider).current?.touchUp(event.pointer);
          },
          onPointerCancel: (event) {
            if (!mounted) return;
            ref.read(shadeExpansionProvider).current?.touchUp(event.pointer);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.authenticationEnabled && widget.desktop
                ? _showAuthentication
                : allowsSwipe
                ? _showSwipeHint
                : null,
            // EvolutionX's tap to sleep covers the lock screen too.
            onDoubleTap:
                allowsSwipe &&
                    ref.watch(
                      shellSettingsProvider.select(
                        (settings) => settings.statusBar.tapToSleep,
                      ),
                    )
                ? _blankDisplays
                : null,
            onPanStart: allowsSwipe ? (_) => _beginGesture() : null,
            onPanUpdate: allowsSwipe
                ? (details) => _updateGesture(details.delta, size.height)
                : null,
            onPanCancel: allowsSwipe ? _cancelGesture : null,
            onPanEnd: allowsSwipe
                ? (details) => _finishGesture(
                    size.height,
                    details.velocity.pixelsPerSecond.dy,
                  )
                : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (!widget.desktop)
                  CustomPaint(
                    painter: _KeyguardScrimPainter(
                      ambient: widget.ambient,
                      bouncer: _credentialReveal,
                    ),
                  ),
                _fadeLockContent([
                  CompositedTranslation(
                    translation: _face,
                    devicePixelRatio: devicePixelRatio,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (widget.desktop)
                          _LockClockBlock(
                            clock: clock,
                            scale: lockSettings.clockScale,
                            showSystemStatus: lockSettings.showSystemStatus,
                          )
                        else
                          _KeyguardClock(
                            layer: _KeyguardClockLayer.largeTime,
                            small: _clockSmall,
                            doze: widget.clockDoze,
                            clockScale: lockSettings.clockScale,
                          ),
                      ],
                    ),
                  ),
                ]),
                // The subject stays put while the clock slides behind it.
                if (!widget.desktop &&
                    (widget.authenticationEnabled || widget.ambientOnly)) ...[
                  const _LockDepthForeground(),
                  CustomPaint(
                    painter: _AmbientFalloffPainter(
                      ambient: widget.ambient,
                      clockScale: lockSettings.clockScale,
                    ),
                  ),
                ],
                if (!widget.desktop && !widget.ambientOnly)
                  _fadeLockContent([
                    _LockPulse(
                      hidden: credentialShown || widget.ambientCharging,
                    ),
                  ]),
                // The status icons stay put like a status bar while the face
                // slides.
                if (lockSettings.showSystemStatus && widget.desktop)
                  _AmbientHidden(
                    opacity: _ambientHidden,
                    child: _LockStatusIcons(cpu: cpu, gpus: gpus),
                  )
                else if (lockSettings.showSystemStatus)
                  _AmbientHidden(
                    opacity: _ambientHidden,
                    child: _KeyguardStatusBarFade(
                      face: _face,
                      bouncer: credentialShown,
                    ),
                  ),
                // The sensor mark and the swipe pill stay put and fade as the
                // face moves away.
                if (!widget.desktop && widget.authenticationEnabled)
                  _fadeLockContent([
                    _AmbientHidden(
                      opacity: _ambientHidden,
                      child: _KeyguardBottomArea(
                        face: _face,
                        fadeDistance:
                            _dragDistance(size.height) * _unlockThreshold,
                        hint: _swipeHint,
                      ),
                    ),
                    _KeyguardNowPlaying(
                      face: _face,
                      fadeDistance:
                          _dragDistance(size.height) * _unlockThreshold,
                      ambient: widget.ambient,
                    ),
                    _AmbientHidden(
                      opacity: _ambientHidden,
                      child: _KeyguardDynamicBar(
                        face: _face,
                        fadeDistance:
                            _dragDistance(size.height) * _unlockThreshold,
                        hint: _swipeHint,
                      ),
                    ),
                    _AmbientHidden(
                      opacity: _ambientHidden,
                      child: _LockSwipePill(
                        face: _face,
                        fadeDistance:
                            _dragDistance(size.height) * _unlockThreshold,
                      ),
                    ),
                    _LockFingerprintRing(
                      present:
                          authentication.fingerprintReader &&
                          !authentication.fingerprintLockedOut,
                      ready: authentication.fingerprintAvailable,
                      scanning: authentication.fingerprintScanning,
                      rejectCount: authentication.fingerprintRejectCount,
                      sensor: sensor,
                      face: _face,
                      fadeDistance:
                          _dragDistance(size.height) * _unlockThreshold,
                      ambient: widget.ambient,
                      iconStyle: lockSettings.udfpsIcon,
                      animStyle: lockSettings.udfpsAnimation,
                      scheme: phoneSchemeOf(context),
                    ),
                  ]),
                _fadeLockContent([
                  CompositedTranslation(
                    translation: _face,
                    devicePixelRatio: devicePixelRatio,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (!widget.desktop)
                          _KeyguardClock(
                            layer: _KeyguardClockLayer.overlay,
                            small: _clockSmall,
                            doze: widget.clockDoze,
                            clockScale: lockSettings.clockScale,
                            // The phone is dark but the desk keeps the session.
                            caption: widget.ambientOnly
                                ? context.l10n.lockDesktopModeEnabled
                                : null,
                          ),
                        if (!widget.desktop &&
                            widget.authenticationEnabled) ...[
                          _AmbientHidden(
                            opacity: widget.pulse
                                ? kAlwaysCompleteAnimation
                                : _ambientHidden,
                            // Hidden while the Dynamic Bar's card is open
                            // (HIDDEN_VIEW_IDS).
                            child: Consumer(
                              builder: (context, ref, child) => Visibility(
                                visible: !ref.watch(
                                  dynamicBarProvider.select(
                                    (s) => s.keyguardExpanded,
                                  ),
                                ),
                                maintainState: true,
                                child: child!,
                              ),
                              // Its rows are Positioned: a stack of their
                              // own under the Visibility.
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  _LockNotifications(
                                    onOpen: _openAfterUnlock,
                                    sensor: sensor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (widget.desktop &&
                            widget.authenticationEnabled &&
                            !simPending &&
                            !_authenticationVisible &&
                            !authentication.busy &&
                            authentication.resultMessage == null)
                          _DesktopUnlockPrompt(onBegin: _showAuthentication),
                      ],
                    ),
                  ),
                ]),
                if (widget.authenticationEnabled &&
                    !simPending &&
                    (widget.desktop
                        ? _authenticationVisible ||
                              authentication.busy ||
                              authentication.resultMessage != null
                        : !pinMode &&
                              (credentialShown ||
                                  _bouncerDragging ||
                                  _credentialReveal.value > 0)))
                  _LockAuthenticationPanel(
                    desktop: widget.desktop,
                    // Peeking under the finger: shown as already asking,
                    // not as a finished attempt to try again.
                    state: _peeked && !authentication.busy
                        ? authentication.copyWith(busy: true)
                        : authentication,
                    controller: _responseController,
                    focusNode: _responseFocus,
                    onSubmit: _submitResponse,
                    onBegin: () => ref
                        .read(authenticationProvider.notifier)
                        .begin(password: _usePassword),
                    onCancel: _cancelAuthentication,
                    onSwitchCredential: authentication.pinConfigured
                        ? () => _switchCredential(password: pinMode)
                        : null,
                    usingPin: pinMode,
                    reveal: widget.desktop
                        ? kAlwaysCompleteAnimation
                        : _pinStageReveal,
                    interactive: widget.desktop ? true : credentialShown,
                    onDismissDragStart: widget.desktop
                        ? null
                        : _beginDismissDrag,
                    onDismissDragUpdate: widget.desktop
                        ? null
                        : (dy) => _updateDismissDrag(dy, size.height),
                    onDismissDragEnd: widget.desktop
                        ? null
                        : (v) => _endDismissDrag(size.height, v),
                  ),
                // Back over the password panel: the keyboard first, then the
                // panel (the shell's own strips stand down while locked).
                if (widget.authenticationEnabled &&
                    !widget.desktop &&
                    !simPending &&
                    credentialShown &&
                    !pinMode)
                  MobileBackGestureLayer(onBack: _passwordBack),
                if (revealed == _LockCredential.sim ||
                    revealed == _LockCredential.pin)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: _BouncerBackdrop(
                        reveal: _credentialReveal,
                        scheme: phoneSchemeOf(context),
                        // EvolutionX's window blur (175 px * pct/100) as a
                        // Gaussian sigma, matching the shade.
                        sigma: ShellTheme.of(context).backdropBlurEnabled
                            ? ShellTheme.of(context).backdropBlurSigma *
                                  (androidDp(size.shortestSide))
                            : 0,
                      ),
                    ),
                  ),
                // Drawn above the bouncer blur and behind the keypad so
                // charging particles/waves stay crisp (matching EvolutionX).
                if (!widget.desktop)
                  _LockChargingAnimation(ambient: widget.ambientCharging),
                if (revealed == _LockCredential.sim)
                  _MobileSimPinStage(
                    key: const ValueKey<String>('mobile-sim-pin-stage'),
                    reveal: _pinStageReveal,
                    interactive: credentialShown,
                    onLater: ref.read(simPinDeferralProvider.notifier).defer,
                  ),
                if (revealed == _LockCredential.pin)
                  _MobileLockPinStage(
                    key: const ValueKey<String>('mobile-lock-pin-stage'),
                    reveal: _pinStageReveal,
                    interactive: credentialShown,
                    onBegin: () =>
                        ref.read(authenticationProvider.notifier).begin(),
                    onCancel: _cancelAuthentication,
                    onDismissDragStart: _beginDismissDrag,
                    onDismissDragUpdate: (dy) =>
                        _updateDismissDrag(dy, size.height),
                    onDismissDragEnd: (v) => _endDismissDrag(size.height, v),
                  ),
                if (widget.authenticationEnabled && widget.desktop)
                  _LockFingerprintFeedback(
                    visible: authentication.fingerprintRejected,
                  ),
              ],
            ),
          ),
        );
        if (!widget.authenticationEnabled) {
          return content;
        }
        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape):
                _cancelAuthentication,
            const SingleActivator(LogicalKeyboardKey.enter):
                _showAuthentication,
          },
          child: Focus(
            autofocus: true,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: context.l10n.lockScreenSemanticsLabel,
              child: content,
            ),
          ),
        );
      },
    );
  }

  /// Lock face content that fades under the bouncer; its own stack keeps
  /// any Positioned child directly in a Stack.
  Widget _fadeLockContent(List<Widget> children) => Positioned.fill(
    child: FadeTransition(
      opacity: _lockContent,
      child: Stack(fit: StackFit.expand, children: children),
    ),
  );

  double _dragDistance(double height) {
    return math.max(240.0, math.min(380.0, height * 0.34));
  }

  void _blankDisplays() => ref.read(larksBridgeProvider).requestDpmsOff();

  /// Lets go of the shade this pane is pulling, if it is; whether it opens.
  bool _releaseShadePull([double velocity = 0.0]) {
    if (!_pullsShade) return false;
    _pullsShade = false;
    final opens = _shade.current?.endDrag(velocity) ?? false;
    RemoteNotificationPull.instance.end(opens: opens);
    LockShadeHandover.held.value = false;
    return opens;
  }

  void _beginGesture() {
    _releaseShadePull();
    if (widget.unlockProgress.value > 0.0) {
      return;
    }

    _motion.stop();
    _dragging = true;
    _directionKnown = false;
    _swipeOffset = 0;
    _peeked = false;
  }

  void _updateGesture(Offset delta, double height) {
    if (!_dragging || widget.unlockProgress.value > 0.0) {
      return;
    }
    if (!_directionKnown) {
      _directionKnown = true;
      final shade = ref.read(shadeExpansionProvider).current;
      final allowPull = ref.read(shellSettingsProvider).quickSettings.lockPull;
      _pullsShade =
          allowPull &&
          delta.dy > 0.0 &&
          _face.value.dy >= 0.0 &&
          shade != null &&
          shade.beginDrag(fromStatusBar: true);
      // Pulled from a card, that card grows with the finger.
      _pulled = 0;
      final card = LockShadeHandover.pressed;
      if (_pullsShade && card != null) {
        RemoteNotificationPull.instance.begin(card);
      }
      if (_pullsShade) LockShadeHandover.held.value = true;
    }
    if (_pullsShade) {
      _pulled += delta.dy;
      RemoteNotificationPull.instance.move(_pulled);
      ref.read(shadeExpansionProvider).current?.dragBy(delta.dy);
      return;
    }

    _swipeOffset += delta.dy;
    if (!_authenticationVisible) {
      final peekThreshold = height * _bouncerPeekFraction;
      if (!_peeked && -_swipeOffset >= peekThreshold) {
        // Emulator-verified Android behavior: once the upward swipe crosses 5 %
        // of screen height, trigger the blur, lock-screen fade, and staggered
        // KeyguardPINView appear cascade immediately at constant speed, even
        // while the finger is still dragging.
        _peeked = true;
        _bouncerDragging = true;
        _credentialReveal.animateTo(
          1.0,
          duration: androidDuration(150),
          curve: AndroidInterpolators.standardDecelerate,
        );
        _lockContent.animateBack(
          0.0,
          duration: androidDuration(100),
          curve: Curves.linear,
        );
        setState(() {});
      } else if (_peeked && -_swipeOffset < peekThreshold) {
        // Finger pulled back down below the trigger threshold without lifting:
        // dismiss the bouncer and restore the lock screen immediately.
        _peeked = false;
        _credentialReveal.animateBack(
          0.0,
          duration: androidDuration(200),
          curve: AndroidInterpolators.standardAccelerate,
        );
        _lockContent.animateTo(
          1.0,
          duration: androidDuration(250),
          curve: Interval(
            0.35,
            1.0,
            curve: AndroidInterpolators.standardDecelerate,
          ),
        );
        setState(() {});
      }
    }
  }

  void _finishGesture(double height, double velocity) {
    // The shade's pull ends with the finger even when an unlock (the
    // fingerprint under it) started meanwhile.
    if (_dragging && _pullsShade) {
      _dragging = false;
      _releaseShadePull(velocity);
      return;
    }
    if (!_dragging || widget.unlockProgress.value > 0.0) {
      return;
    }

    _dragging = false;
    final dp = _KeyguardGeometry(MediaQuery.sizeOf(context)).dp;
    final travel = -_swipeOffset;
    final bool opens;
    if (!_peeked) {
      opens = false;
    } else if (velocity >= _bouncerFlingVelocity * dp) {
      // Explicit downward fling cancels the peeked bouncer.
      opens = false;
    } else {
      opens =
          velocity <= -_bouncerFlingVelocity * dp || travel >= height * 0.14;
    }
    final wasPeeked = _peeked;
    _bouncerDragging = false;
    _peeked = false;
    if (opens) {
      _showAuthentication();
    } else if (wasPeeked) {
      _credentialReveal.animateBack(
        0.0,
        duration: androidDuration(200),
        curve: AndroidInterpolators.standardAccelerate,
      );
      _lockContent.animateTo(
        1,
        duration: androidDuration(250),
        curve: Interval(
          0.35,
          1.0,
          curve: AndroidInterpolators.standardDecelerate,
        ),
      );
      setState(() {});
    }
  }

  void _beginDismissDrag() {
    if (widget.unlockProgress.value > 0.0) return;
    _bouncerDragging = true;
    _dismissDragOffset = 0.0;
    _credentialReveal.stop();
    _lockContent.stop();
    setState(() {});
  }

  void _updateDismissDrag(double dy, double height) {
    if (!_bouncerDragging || widget.unlockProgress.value > 0.0) return;
    _dismissDragOffset = math.max(0.0, _dismissDragOffset + dy);
    final t = (1.0 - _dismissDragOffset / _dragDistance(height)).clamp(
      0.0,
      1.0,
    );
    _credentialReveal.value = t;
    _lockContent.value = t <= 0.08
        ? 1.0
        : (1.0 - (t - 0.08) / 0.40).clamp(0.0, 1.0);
  }

  void _endDismissDrag(double height, double velocity) {
    if (!_bouncerDragging) return;
    _bouncerDragging = false;
    final dp = _KeyguardGeometry(MediaQuery.sizeOf(context)).dp;
    final dismisses =
        velocity >= _bouncerFlingVelocity * dp ||
        _dismissDragOffset > _dragDistance(height) * 0.28;
    _dismissDragOffset = 0.0;
    if (dismisses) {
      _credentialReveal.animateBack(
        0.0,
        duration: androidDuration(200),
        curve: AndroidInterpolators.standardAccelerate,
      );
      _lockContent.animateTo(
        1,
        duration: androidDuration(250),
        curve: Interval(
          0.35,
          1.0,
          curve: AndroidInterpolators.standardDecelerate,
        ),
      );
      _cancelAuthentication();
    } else {
      _credentialReveal.animateTo(
        1.0,
        duration: androidDuration(220),
        curve: AndroidInterpolators.standardDecelerate,
      );
      _lockContent.animateBack(
        0,
        duration: androidDuration(150),
        curve: Curves.linear,
      );
    }
  }

  void _showAuthentication() {
    if (!widget.authenticationEnabled ||
        widget.unlockProgress.value > 0.0 ||
        ref.read(simPinPendingProvider)) {
      return;
    }
    final opening = !_authenticationVisible;
    // The PIN takes over from the fingerprint; a tapped notification still
    // opens after it.
    ref.read(alternateBouncerProvider.notifier).hide();
    if (opening) {
      setState(() => _authenticationVisible = true);
    }
    final authentication = ref.read(authenticationProvider);
    if (authentication.busy) {
      // On mobile a cancelled attempt may still be closing; open a new one
      // after it.
      if (opening && !widget.desktop) _beginWhenIdle = true;
    } else if (authentication.locked &&
        authentication.available &&
        !authentication.rateLimited) {
      ref.read(authenticationProvider.notifier).begin(password: _usePassword);
    }
  }

  /// A tapped notification opens once the session unlocks; the face leaves
  /// for the PIN as on a swipe. A stacked group instead opens in the shade
  /// over the lock screen, without the unlock (Android's goToLockedShade
  /// with the row expanded).
  void _openAfterUnlock(String groupKey) {
    if (widget.unlockProgress.value > 0.0 || _authenticationVisible) return;
    final group = ref
        .read(desktopNotificationsProvider)
        .groups
        .where((candidate) => candidate.key == groupKey)
        .firstOrNull;
    if (group != null && group.stacked) {
      ref.read(expandedNotificationGroupsProvider.notifier).expand(groupKey);
      ref.read(referenceShellProvider.notifier).openNotificationShade();
      return;
    }
    // Android's alternate bouncer: while the fingerprint can unlock, a
    // tap asks for it first and leaves the PIN a swipe (or another tap)
    // away. A fingerprint unlock then opens the notification as the PIN
    // would.
    final fingerprintFirst =
        !widget.desktop &&
        group != null &&
        !_alternateBouncerUp &&
        _fingerprintCanOpen(ref.read(authenticationProvider));
    ref.read(lockNotificationOpenProvider.notifier).request(groupKey);
    if (fingerprintFirst) {
      _swipeHintTimer?.cancel();
      _swipeHint.value = false;
      ref.read(alternateBouncerProvider.notifier).show();
      return;
    }
    _showAuthentication();
  }

  /// The shade over the lock screen asked for the unlock (an opened
  /// notification, an action): the fingerprint first, as on Android,
  /// while it can unlock; the PIN after that or otherwise.
  void _askForUnlock() {
    if (!_alternateBouncerUp &&
        _fingerprintCanOpen(ref.read(authenticationProvider))) {
      _swipeHintTimer?.cancel();
      _swipeHint.value = false;
      ref.read(alternateBouncerProvider.notifier).show();
      return;
    }
    _showAuthentication();
  }

  bool _fingerprintCanOpen(AuthenticationState authentication) =>
      authentication.locked &&
      authentication.fingerprintReader &&
      authentication.pinConfigured &&
      !authentication.fingerprintLockedOut &&
      !authentication.rateLimited;

  void _submitResponse() {
    final prompt = ref.read(authenticationProvider).prompt;
    if (prompt == null || !prompt.requiresResponse) {
      _showAuthentication();
      return;
    }
    final response = _responseController.text;
    _responseController.clear();
    ref.read(authenticationProvider.notifier).respond(response);
  }

  void _cancelAuthentication() {
    ref.read(alternateBouncerProvider.notifier).hide();
    ref.read(lockNotificationOpenProvider.notifier).clear();
    ref.read(unlockThenProvider.notifier).drop();
    _responseController.clear();
    _responseFocus.unfocus();
    _beginWhenIdle = false;
    final authentication = ref.read(authenticationProvider);
    if (authentication.busy) {
      ref.read(authenticationProvider.notifier).cancel();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _authenticationVisible = false;
      // The next open prefers the PIN again.
      _usePassword = false;
    });
  }

  void _passwordBack() {
    final shell = ref.read(referenceShellProvider);
    if (shell.edgePanelVisible) {
      _responseFocus.unfocus();
      ref.read(referenceShellProvider.notifier).closeEdgePanel();
      return;
    }
    _cancelAuthentication();
  }

  void _cancelGesture() {
    if (_dragging && _pullsShade) {
      _dragging = false;
      _releaseShadePull();
      return;
    }
    if (!_dragging || widget.unlockProgress.value > 0.0) {
      return;
    }

    _dragging = false;
    _bouncerDragging = false;
    if (_peeked) {
      _peeked = false;
      _credentialReveal.animateBack(
        0.0,
        duration: androidDuration(200),
        curve: AndroidInterpolators.standardAccelerate,
      );
      _lockContent.animateTo(
        1.0,
        duration: androidDuration(250),
        curve: Interval(
          0.35,
          1.0,
          curve: AndroidInterpolators.standardDecelerate,
        ),
      );
      _cancelAuthentication();
    }
  }

  /// Takes as long as the distance needs: a face released near the top
  /// leaves as quickly as one pushed from home.
  void _animateFaceTo(double target, {required Curve curve}) {
    _motion.stop();
    final distance = (target - _face.value.dy).abs();
    if (distance < 0.5) {
      _face.value = Offset(0.0, target);
      return;
    }
    final fraction = _height > 0.0 ? (distance / _height).clamp(0.0, 1.0) : 1.0;
    _motionStart = _face.value.dy;
    _motionTarget = target;
    _motionDuration = Duration(
      microseconds: math
          .max(
            _snapDuration.inMicroseconds * 0.6,
            _revealDuration.inMicroseconds * fraction,
          )
          .round(),
    );
    _motionCurve = curve;
    _motion.start();
  }

  void _syncMotion(Duration elapsed) {
    final durationMicros = _motionDuration.inMicroseconds;
    final progress = durationMicros <= 0
        ? 1.0
        : (elapsed.inMicroseconds / durationMicros).clamp(0.0, 1.0).toDouble();
    final eased = _motionCurve.transform(progress);
    _face.value = Offset(
      0.0,
      _motionStart + (_motionTarget - _motionStart) * eased,
    );
    if (progress >= 1.0) {
      _motion.stop();
    }
  }
}

class _DesktopUnlockPrompt extends StatelessWidget {
  const _DesktopUnlockPrompt({required this.onBegin});

  final VoidCallback onBegin;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final accent = theme.accentPalette;
    final l10n = context.l10n;
    final size = MediaQuery.sizeOf(context);
    return Positioned.fill(
      child: SafeArea(
        minimum: EdgeInsets.fromLTRB(
          24,
          24,
          math.max(32.0, size.width * 0.06),
          24,
        ),
        child: Align(
          alignment: Alignment.centerRight,
          child: Semantics(
            button: true,
            label: l10n.lockSignInSemantics,
            onTap: onBegin,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onBegin,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.min(420.0, size.width * 0.42),
                  ),
                  child: DecoratedBox(
                    key: const ValueKey<String>('desktop-lock-welcome-panel'),
                    decoration: _desktopLockPanelDecoration(
                      theme: theme,
                      accent: accent,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 26, 28, 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: accent.subtle,
                              shape: BoxShape.circle,
                            ),
                            child: SizedBox.square(
                              dimension: 52,
                              child: Icon(
                                Icons.person_outline_rounded,
                                color: accent.primary,
                                size: 26,
                              ),
                            ),
                          ),
                          const SizedBox(height: 42),
                          Text(
                            l10n.lockWelcomeBack,
                            style: ShellText.statusClock.copyWith(fontSize: 27),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.lockDesktopPromptDescription,
                            style: ShellText.base.copyWith(
                              color: context.shellColors.textSecondary,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 24),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: accent.primary,
                              borderRadius: context.shellTheme.borderRadius(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.lock_open_rounded,
                                    size: 18,
                                    color: accent.onPrimary,
                                  ),
                                  const SizedBox(width: 9),
                                  Text(
                                    l10n.lockUnlock,
                                    style: ShellText.cardTitle.copyWith(
                                      color: accent.onPrimary,
                                    ),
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
            ),
          ),
        ),
      ),
    );
  }
}
