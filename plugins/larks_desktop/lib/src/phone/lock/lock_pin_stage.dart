part of 'lock_screen_layer.dart';

/// Mobile PIN entry: Android's PIN bouncer ([KeyguardPinView]) over the
/// blurred lock screen.
///
/// Digits stay in this widget until the enter key, then reach larksd as one
/// response (KeyguardPINView has no auto-confirm by default). A wrong PIN
/// shows "Wrong PIN. Try again." and the shapes go, the last first. Back (the
/// edge swipe or Escape) closes it.
/// While it leaves, touches go through to the face behind it.
class _MobileLockPinStage extends ConsumerStatefulWidget {
  const _MobileLockPinStage({
    super.key,
    required this.reveal,
    required this.interactive,
    required this.onBegin,
    required this.onCancel,
    this.onDismissDragStart,
    this.onDismissDragUpdate,
    this.onDismissDragEnd,
  });

  /// 0 hidden, 1 fully shown; already curved.
  final Animation<double> reveal;

  /// False once the stage is dismissed, while it still fades out.
  final bool interactive;
  final VoidCallback onBegin;
  final VoidCallback onCancel;
  final VoidCallback? onDismissDragStart;
  final ValueChanged<double>? onDismissDragUpdate;
  final ValueChanged<double>? onDismissDragEnd;

  @override
  ConsumerState<_MobileLockPinStage> createState() =>
      _MobileLockPinStageState();
}

class _MobileLockPinStageState extends ConsumerState<_MobileLockPinStage> {
  /// Character codes, scrubbed as soon as they are sent or dropped.
  final List<int> _digits = <int>[];
  final FocusNode _keys = FocusNode(debugLabel: 'lock-pin-keys');
  final KeyguardPinEntryController _entry = KeyguardPinEntryController();

  /// The app a tapped notification opens after unlocking; kept while the
  /// stage fades out.
  String? _opens;

  bool _submitted = false;
  bool _pendingSubmit = false;
  bool _wrong = false;
  bool _lastScramble = false;
  List<int> _keypadDigits = const <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 0];

  @override
  void initState() {
    super.initState();
    final scramble = ref
        .read(shellSettingsProvider)
        .lockScreen
        .scramblePinLayout;
    _lastScramble = scramble;
    _refreshKeypadDigits(scramble);
  }

  @override
  void didUpdateWidget(covariant _MobileLockPinStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.interactive && !oldWidget.interactive) {
      final scramble = ref
          .read(shellSettingsProvider)
          .lockScreen
          .scramblePinLayout;
      _lastScramble = scramble;
      _refreshKeypadDigits(scramble);
    } else if (!widget.interactive && oldWidget.interactive) {
      _pendingSubmit = false;
      _submitted = false;
      _wrong = false;
      _scrub();
      _entry.reset();
    }
  }

  void _refreshKeypadDigits(bool scramble) {
    if (!scramble) {
      _keypadDigits = const <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 0];
      return;
    }
    final list = <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 0];
    list.shuffle(math.Random.secure());
    _keypadDigits = list;
  }

  @override
  void dispose() {
    _scrub();
    _keys.dispose();
    _entry.dispose();
    super.dispose();
  }

  void _scrub() {
    _digits.fillRange(0, _digits.length, 0);
    _digits.clear();
  }

  bool _acceptsInput(AuthenticationState state) =>
      state.locked && state.available && !state.rateLimited && !_submitted;

  void _press(int digit) {
    final state = ref.read(authenticationProvider);
    final lockScreen = ref.read(shellSettingsProvider).lockScreen;
    final autoLength =
        lockScreen.autoPinConfirm && state.pinLength >= _pinMinLength
        ? state.pinLength
        : null;
    final limit = autoLength ?? _pinMaxLength;
    if (!_acceptsInput(state) || _digits.length >= limit) {
      return;
    }
    // BouncerHapticPlayer: KEYPRESS_STANDARD, PRIMITIVE_CLICK at 0.5.
    Haptic.click.play(scale: 0.5);
    setState(() {
      _digits.add(0x30 + digit);
      _wrong = false;
    });
    _entry.append();
    // A failed attempt ends larksd's prompt; the next digit opens another.
    if (!state.busy) {
      widget.onBegin();
    }
    if (autoLength != null && _digits.length >= autoLength) {
      _submit();
    }
  }

  void _delete() {
    if (_submitted || _digits.isEmpty) {
      return;
    }
    ref.read(hapticsServiceProvider).pulse();
    setState(() {
      _digits.last = 0;
      _digits.removeLast();
    });
    _entry.delete();
  }

  void _clear() {
    if (_submitted || _digits.isEmpty) {
      return;
    }
    ref.read(hapticsServiceProvider).pulse();
    setState(_scrub);
    _entry.reset();
  }

  void _enter() {
    final state = ref.read(authenticationProvider);
    if (!_acceptsInput(state) || _digits.isEmpty) {
      return;
    }
    if (_digits.length < _pinMinLength) {
      // Too short to be a PIN: wrong, but not an attempt
      // (MINIMUM_PASSWORD_LENGTH_BEFORE_REPORT).
      _reject();
      return;
    }
    _submit();
  }

  void _submit() {
    final state = ref.read(authenticationProvider);
    final prompt = state.prompt;
    if (!state.busy || prompt == null || !prompt.isPin) {
      // The prompt is still on its way; submit as soon as it lands.
      setState(() => _submitted = true);
      _pendingSubmit = true;
      return;
    }
    _pendingSubmit = false;
    final pin = String.fromCharCodes(_digits);
    _scrub();
    setState(() => _submitted = true);
    ref.read(authenticationProvider.notifier).respond(pin);
  }

  void _reject() {
    _pinRejectHaptics(ref.read(hapticsServiceProvider));
    final scramble = ref
        .read(shellSettingsProvider)
        .lockScreen
        .scramblePinLayout;
    setState(() {
      _scrub();
      _wrong = true;
      if (scramble) {
        _refreshKeypadDigits(true);
      }
    });
    _entry.reset();
  }

  void _attemptFinished(AuthenticationState state) {
    _submitted = false;
    if (!state.locked) {
      // BouncerHapticPlayer: the UNLOCK token on success.
      Haptic.unlock.play();
      return;
    }
    if (!state.resultIsError || state.resultMessage == null) {
      // Cancelled or timed out: start over quietly.
      setState(_scrub);
      _entry.reset();
      return;
    }
    _reject();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) => _handlePinKey(
    event,
    onDigit: _press,
    onDelete: _delete,
    onCancel: widget.onCancel,
    onSubmit: _enter,
  );

  @override
  Widget build(BuildContext context) {
    final authentication = ref.watch(authenticationProvider);
    final lockScreen = ref.watch(
      shellSettingsProvider.select((s) => s.lockScreen),
    );
    if (lockScreen.scramblePinLayout != _lastScramble) {
      _lastScramble = lockScreen.scramblePinLayout;
      _refreshKeypadDigits(lockScreen.scramblePinLayout);
    }
    ref.listen<AuthenticationState>(authenticationProvider, (previous, next) {
      if (_pendingSubmit && next.busy && (next.prompt?.isPin ?? false)) {
        _submitted = false;
        _submit();
      } else if (_pendingSubmit &&
          (!next.locked || !next.available || next.rateLimited)) {
        // No prompt is coming: drop the waiting PIN.
        _pendingSubmit = false;
        _submitted = false;
        setState(_scrub);
        _entry.reset();
      }
      if (_submitted &&
          !_pendingSubmit &&
          (previous?.busy ?? false) &&
          !next.busy) {
        _attemptFinished(next);
      }
    });
    final l10n = context.l10n;
    if (widget.interactive) {
      final groupKey = ref.watch(lockNotificationOpenProvider);
      final opening = groupKey == null
          ? null
          : ref.watch(
              desktopNotificationsProvider.select(
                (state) => state.groups
                    .where((group) => group.key == groupKey)
                    .firstOrNull
                    ?.newest
                    .notification,
              ),
            );
      _opens = opening == null ? null : notificationAppName(opening, l10n);
    }
    final opens = _opens;
    final cooldownSeconds = (authentication.cooldown.inMilliseconds / 1000)
        .ceil()
        .clamp(1, 30);
    final message = authentication.rateLimited
        ? l10n.lockRetryInSeconds(cooldownSeconds)
        : _wrong
        ? l10n.lockWrongPinTryAgain
        : !authentication.available
        ? authentication.statusMessage ?? l10n.lockAuthenticationUnavailable
        : authentication.fingerprintLockedOut
        ? 'PIN is required after too many attempts'
        : authentication.lockdown
        ? l10n.lockPinAfterLockdown
        : opens != null
        ? l10n.lockEnterPinToOpen(opens)
        : l10n.lockEnterPin;

    return _KeyguardBouncer(
      reveal: widget.reveal,
      interactive: widget.interactive,
      focusNode: _keys,
      onKeyEvent: _handleKey,
      message: message,
      entry: _entry,
      enabled: _acceptsInput(authentication),
      digits: _keypadDigits,
      enhancedPrivacy: lockScreen.enhancedPinPrivacy,
      onDigit: _press,
      onDelete: _delete,
      onClear: _clear,
      onEnter: _enter,
      onBack: widget.onCancel,
      onDismissDragStart: widget.onDismissDragStart,
      onDismissDragUpdate: widget.onDismissDragUpdate,
      onDismissDragEnd: widget.onDismissDragEnd,
    );
  }
}

/// The same bouncer for the modem's SIM PIN (KeyguardSimPinView): 4 to 8
/// digits, confirmed with the enter key. Back puts it off until later.
///
/// The SIM PIN goes to the modem only; it never authenticates the session.
class _MobileSimPinStage extends ConsumerStatefulWidget {
  const _MobileSimPinStage({
    super.key,
    required this.reveal,
    required this.interactive,
    required this.onLater,
  });

  /// 0 hidden, 1 fully shown; already curved.
  final Animation<double> reveal;

  /// False once the stage is dismissed, while it still fades out.
  final bool interactive;
  final VoidCallback onLater;

  @override
  ConsumerState<_MobileSimPinStage> createState() => _MobileSimPinStageState();
}

class _MobileSimPinStageState extends ConsumerState<_MobileSimPinStage> {
  static const int _minLength = 4;
  static const int _maxLength = 8;

  /// Character codes, scrubbed as soon as they are sent or dropped.
  final List<int> _digits = <int>[];
  final FocusNode _keys = FocusNode(debugLabel: 'sim-pin-keys');
  final KeyguardPinEntryController _entry = KeyguardPinEntryController();

  bool _busy = false;
  bool _wrong = false;

  /// The last PIN was not 4 to 8 digits (kg_invalid_sim_pin_hint).
  bool _badLength = false;

  @override
  void dispose() {
    _scrub();
    _keys.dispose();
    _entry.dispose();
    super.dispose();
  }

  void _scrub() {
    _digits.fillRange(0, _digits.length, 0);
    _digits.clear();
  }

  MobileNetworkSnapshot get _sim =>
      ref.read(mobileNetworkProvider).value ?? const MobileNetworkSnapshot();

  bool _acceptsInput(MobileNetworkSnapshot sim) =>
      sim.pinRequired && sim.pinRetries != 0 && !_busy;

  void _press(int digit) {
    if (!_acceptsInput(_sim) || _digits.length >= _maxLength) {
      return;
    }
    // BouncerHapticPlayer: KEYPRESS_STANDARD, PRIMITIVE_CLICK at 0.5.
    Haptic.click.play(scale: 0.5);
    setState(() {
      _digits.add(0x30 + digit);
      _wrong = false;
      _badLength = false;
    });
    _entry.append();
  }

  void _delete() {
    if (_busy || _digits.isEmpty) {
      return;
    }
    ref.read(hapticsServiceProvider).pulse();
    setState(() {
      _digits.last = 0;
      _digits.removeLast();
    });
    _entry.delete();
  }

  void _clear() {
    if (_busy || _digits.isEmpty) {
      return;
    }
    ref.read(hapticsServiceProvider).pulse();
    setState(_scrub);
    _entry.reset();
  }

  void _later() {
    if (_busy) {
      return;
    }
    _scrub();
    widget.onLater();
  }

  void _reject({bool badLength = false}) {
    _pinRejectHaptics(ref.read(hapticsServiceProvider));
    setState(() {
      _scrub();
      _wrong = !badLength;
      _badLength = badLength;
    });
    _entry.reset();
  }

  Future<void> _submit() async {
    final sim = _sim;
    if (!_acceptsInput(sim) || _digits.isEmpty) {
      return;
    }
    if (_digits.length < _minLength) {
      _reject(badLength: true);
      return;
    }
    final pin = String.fromCharCodes(_digits);
    _scrub();
    setState(() => _busy = true);
    try {
      await ref.read(mobileNetworkServiceProvider).sendPin(sim.simPath!, pin);
    } on Object {
      if (mounted) {
        _reject();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) => _handlePinKey(
    event,
    onDigit: _press,
    onDelete: _delete,
    onCancel: _later,
    onSubmit: _submit,
  );

  @override
  Widget build(BuildContext context) {
    final sim =
        ref.watch(mobileNetworkProvider).value ?? const MobileNetworkSnapshot();
    final l10n = context.l10n;
    final retries = sim.pinRetries;
    final message = sim.unlockRequired == 4
        ? l10n.simPukRequired
        : !sim.pinRequired
        ? l10n.simLocked
        : _badLength
        ? l10n.simPinLengthHint
        : _wrong
        ? (retries != null
              ? l10n.simPinRetries(retries)
              : l10n.lockWrongPinTryAgain)
        : l10n.simPinEnter;

    return _KeyguardBouncer(
      reveal: widget.reveal,
      interactive: widget.interactive,
      focusNode: _keys,
      onKeyEvent: _handleKey,
      message: message,
      entry: _entry,
      enabled: _acceptsInput(sim),
      onDigit: _press,
      onDelete: _delete,
      onClear: _clear,
      onEnter: _submit,
      onBack: _later,
    );
  }
}

/// PasswordTextView takes at most 16 digits here; the enter key needs 4.
const int _pinMaxLength = 16;
const int _pinMinLength = 4;

/// A double buzz for a wrong PIN.
/// BouncerHapticPlayer: the FAILURE token (three clicks 114 ms apart).
void _pinRejectHaptics(HapticsService haptics) => Haptic.failure.play();

KeyEventResult _handlePinKey(
  KeyEvent event, {
  required ValueChanged<int> onDigit,
  required VoidCallback onDelete,
  required VoidCallback onCancel,
  required VoidCallback onSubmit,
}) {
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
    return KeyEventResult.ignored;
  }
  final key = event.logicalKey;
  final digit = _digitKeys.indexOf(key);
  final numpad = _numpadKeys.indexOf(key);
  if (digit >= 0 || numpad >= 0) {
    onDigit(digit >= 0 ? digit : numpad);
  } else if (key == LogicalKeyboardKey.backspace) {
    onDelete();
  } else if (key == LogicalKeyboardKey.escape) {
    onCancel();
  } else if (key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter) {
    onSubmit();
  } else {
    return KeyEventResult.ignored;
  }
  return KeyEventResult.handled;
}

/// The bouncer stage shared by the device PIN and the SIM PIN: the blurred,
/// tinted lock screen behind, the PIN view with its 650 ms appear each time
/// it comes up, and Back.
class _KeyguardBouncer extends StatefulWidget {
  const _KeyguardBouncer({
    required this.reveal,
    required this.interactive,
    required this.focusNode,
    required this.onKeyEvent,
    required this.message,
    required this.entry,
    required this.enabled,
    required this.onDigit,
    required this.onDelete,
    required this.onClear,
    required this.onEnter,
    required this.onBack,
    this.onDismissDragStart,
    this.onDismissDragUpdate,
    this.onDismissDragEnd,
    this.digits = const <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 0],
    this.enhancedPrivacy = false,
  });

  final Animation<double> reveal;
  final bool interactive;
  final FocusNode focusNode;
  final FocusOnKeyEventCallback onKeyEvent;
  final String message;
  final KeyguardPinEntryController entry;
  final bool enabled;
  final ValueChanged<int> onDigit;
  final VoidCallback onDelete;
  final VoidCallback onClear;
  final VoidCallback onEnter;
  final VoidCallback onBack;
  final VoidCallback? onDismissDragStart;
  final ValueChanged<double>? onDismissDragUpdate;
  final ValueChanged<double>? onDismissDragEnd;
  final List<int> digits;
  final bool enhancedPrivacy;

  @override
  State<_KeyguardBouncer> createState() => _KeyguardBouncerState();
}

class _KeyguardBouncerState extends State<_KeyguardBouncer>
    with SingleTickerProviderStateMixin {
  /// KeyguardPINView.startAppearAnimation, linear: the view curves each row.
  late final AnimationController _appear = AnimationController(
    vsync: this,
    duration: androidDuration(KeyguardPinMetrics.appearMs),
  );

  /// True while opening so KeyguardPINView's 650 ms staggered STANDARD_DECELERATE
  /// appear animation always drives the row rise at Android's constant speed,
  /// regardless of swipe velocity. Flips to false on dismiss (Back or swipe down)
  /// so widget.reveal drives the 80 dp downward dismiss translation.
  bool _usingAppear = true;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _usingAppear = widget.reveal.status != AnimationStatus.reverse;
    widget.reveal.addStatusListener(_onRevealStatus);
    if (_usingAppear) {
      _appear.forward(from: 0);
    } else {
      _appear.value = 1;
    }
  }

  void _onRevealStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse && _usingAppear) {
      _usingAppear = false;
    } else if (status == AnimationStatus.forward &&
        !_usingAppear &&
        !_dismissing &&
        !widget.interactive) {
      _usingAppear = true;
      _appear.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant _KeyguardBouncer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reveal != widget.reveal) {
      oldWidget.reveal.removeStatusListener(_onRevealStatus);
      widget.reveal.addStatusListener(_onRevealStatus);
    }
    if (!widget.interactive && oldWidget.interactive) {
      _usingAppear = false;
    }
  }

  void _startAppear() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _appear.value = 1;
      } else {
        _appear.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    widget.reveal.removeStatusListener(_onRevealStatus);
    _appear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final size = MediaQuery.sizeOf(context);
    final dp = androidDp(size.width);
    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            ignoring: !widget.interactive,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragStart: widget.onDismissDragStart != null
                  ? (_) {
                      _usingAppear = false;
                      _dismissing = true;
                      _appear.value = 1;
                      widget.onDismissDragStart!();
                    }
                  : null,
              onVerticalDragUpdate: widget.onDismissDragUpdate != null
                  ? (details) => widget.onDismissDragUpdate!(details.delta.dy)
                  : null,
              onVerticalDragEnd: widget.onDismissDragEnd != null
                  ? (details) {
                      _dismissing = false;
                      widget.onDismissDragEnd!(details.primaryVelocity ?? 0.0);
                    }
                  : null,
              onVerticalDragCancel: widget.onDismissDragEnd != null
                  ? () {
                      _dismissing = false;
                      widget.onDismissDragEnd!(0.0);
                    }
                  : null,
              child: Focus(
                focusNode: widget.focusNode,
                autofocus: true,
                onKeyEvent: widget.onKeyEvent,
                child: AnimatedBuilder(
                  animation: widget.reveal,
                  // Opening: KeyguardPINView's 650 ms staggered appear animation
                  // drives the constant-speed spring-like row rise while reveal
                  // fades the container in (matching AOSP KeyguardBouncerViewBinder).
                  // Dismissing: reveal fades and translates 80 dp down.
                  builder: (context, child) {
                    final t = _usingAppear
                        ? 1.0
                        : widget.reveal.value.clamp(0.0, 1.0);
                    return Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, 80 * dp * (1 - t)),
                        child: child,
                      ),
                    );
                  },
                  child: KeyguardPinView(
                    scheme: scheme,
                    message: widget.message,
                    entry: widget.entry,
                    appear: _appear,
                    enabled: widget.enabled && widget.interactive,
                    digits: widget.digits,
                    enhancedPrivacy: widget.enhancedPrivacy,
                    onDigit: widget.onDigit,
                    onDelete: widget.onDelete,
                    onClear: widget.onClear,
                    onEnter: widget.onEnter,
                  ),
                ),
              ),
            ),
          ),
          // The shell's own Back strips stand down under the lock screen.
          if (widget.interactive) MobileBackGestureLayer(onBack: widget.onBack),
        ],
      ),
    );
  }
}

/// The lock screen behind the bouncer: blurred like under the shade, then
/// the shade's scrim and panel tint, all with the reveal.
class _BouncerBackdrop extends StatelessWidget {
  const _BouncerBackdrop({
    required this.reveal,
    required this.scheme,
    required this.sigma,
  });

  final Animation<double> reveal;
  final ColorScheme scheme;
  final double sigma;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: reveal,
    builder: (context, _) {
      final t = reveal.value.clamp(0.0, 1.0);
      if (t <= 0) return const SizedBox.shrink();
      // Lighter than compounding shadePanel + shadeScrim so the blurred
      // wallpaper stays visible behind the PIN keypad like EvolutionX.
      final tint = phoneShadePanel(scheme);
      final fill = ColoredBox(color: tint.withValues(alpha: 0.48 * t));
      if (sigma <= 0) return fill;
      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: sigma * t,
          sigmaY: sigma * t,
          tileMode: TileMode.clamp,
        ),
        child: fill,
      );
    },
  );
}

const List<LogicalKeyboardKey> _digitKeys = <LogicalKeyboardKey>[
  LogicalKeyboardKey.digit0,
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

const List<LogicalKeyboardKey> _numpadKeys = <LogicalKeyboardKey>[
  LogicalKeyboardKey.numpad0,
  LogicalKeyboardKey.numpad1,
  LogicalKeyboardKey.numpad2,
  LogicalKeyboardKey.numpad3,
  LogicalKeyboardKey.numpad4,
  LogicalKeyboardKey.numpad5,
  LogicalKeyboardKey.numpad6,
  LogicalKeyboardKey.numpad7,
  LogicalKeyboardKey.numpad8,
  LogicalKeyboardKey.numpad9,
];

class _PinLink extends StatelessWidget {
  const _PinLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Text(
                label,
                style: ShellText.base.copyWith(
                  color: context.shellColors.textSecondary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
