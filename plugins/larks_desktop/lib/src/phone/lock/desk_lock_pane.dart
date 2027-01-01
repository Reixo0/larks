part of 'lock_screen_layer.dart';

/// The lock screen of a monitor, after CapivaOS's: the time in two rows at the
/// left, notifications at the top right and a line at the bottom. A click or
/// a key brings up a wide card over the blurred wallpaper that asks for the
/// PIN or the password.
///
/// The PIN itself stays with [_MobileLockPinStage], the phone's own.
class _DeskLockPane extends ConsumerStatefulWidget {
  const _DeskLockPane({
    super.key,
    required this.unlockProgress,
    this.authenticationEnabled = true,
    this.output,
    this.preview = false,
  });

  final Animation<double> unlockProgress;

  /// False on the further outputs of one scene: they show the face only.
  final bool authenticationEnabled;
  final DisplayOutput? output;

  /// Only a look at it, over an unlocked session.
  final bool preview;

  @override
  ConsumerState<_DeskLockPane> createState() => _DeskLockPaneState();
}

/// Measured on CapivaOS at 1920 x 1012.
abstract final class _DeskLockMetrics {
  static const double height = 1012;
  static const double clockX = 499 / 1920;
  static const double clockY = 605 / 1012;
  static const double digitHeight = 147;
  static const double digitPitchX = 112;
  static const double digitPitchY = 159;
  static const double edge = 40;
  static const double notificationWidth = 344;
  static const double cardWidth = 1382 / 1920;
  static const double cardHeight = 728;
  static const double cardRadius = 28;

  /// The keypad inside the card, in dp.
  static const double padBottom = 96;
  static const double entryAboveKeys = 55;
  static const Size field = Size(276, 56);
  static const double fieldTop = 245;
}

class _DeskLockPaneState extends ConsumerState<_DeskLockPane>
    with SingleTickerProviderStateMixin {
  late final AnimationController _card = AnimationController(
    vsync: this,
    duration: androidDuration(250),
    reverseDuration: androidDuration(200),
  )..addStatusListener(_cardChanged);
  late final Animation<double> _reveal = CurvedAnimation(
    parent: _card,
    curve: AndroidInterpolators.standardDecelerate,
    reverseCurve: AndroidInterpolators.standardAccelerate.flipped,
  );
  late final Animation<double> _faceOpacity = ReverseAnimation(_reveal);
  final FocusNode _face = FocusNode(debugLabel: 'desk-lock-face');
  final FocusScopeNode _cardScope = FocusScopeNode(
    debugLabel: 'desk-lock-card',
  );
  final TextEditingController _response = TextEditingController();
  final FocusNode _responseFocus = FocusNode(debugLabel: 'desk-lock-password');
  bool _open = false;
  bool _usePassword = false;

  /// The credential the card shows, kept while it fades out.
  bool _pin = true;
  bool _showsText = false;

  /// A new attempt waits for the cancelled one to end.
  bool _beginWhenIdle = false;
  int? _focusedPrompt;

  /// Enter came before the question: the answer goes out with it.
  bool _submitWhenAsked = false;

  @override
  void initState() {
    super.initState();
    if (!widget.authenticationEnabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _face.requestFocus();
      _offerFingerprint();
      if (ref.read(authenticationProvider).fingerprintLockedOut) _show();
    });
  }

  @override
  void dispose() {
    _response.clear();
    _response.dispose();
    _responseFocus.dispose();
    _cardScope.dispose();
    _face.dispose();
    _card.dispose();
    super.dispose();
  }

  void _cardChanged(AnimationStatus status) {
    if (mounted && status == AnimationStatus.dismissed) setState(() {});
  }

  void _offerFingerprint() =>
      ref.read(authenticationProvider.notifier).offerFingerprint(true);

  void _show() {
    if (!widget.authenticationEnabled ||
        _open ||
        widget.unlockProgress.value > 0) {
      return;
    }
    setState(() => _open = true);
    if (MediaQuery.disableAnimationsOf(context)) {
      _card.value = 1;
    } else {
      _card.forward();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _open) _cardScope.requestFocus();
    });
    _begin();
  }

  void _hide() {
    if (!_open) return;
    _response.clear();
    _submitWhenAsked = false;
    _beginWhenIdle = false;
    if (ref.read(authenticationProvider).busy) {
      ref.read(authenticationProvider.notifier).cancel();
    }
    if (!widget.preview) {
      ref.read(lockNotificationOpenProvider.notifier).clear();
    }
    setState(() {
      _open = false;
      _usePassword = false;
      _showsText = false;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _card.value = 0;
    } else {
      _card.reverse();
    }
    _face.requestFocus();
  }

  void _begin() {
    final authentication = ref.read(authenticationProvider);
    if (authentication.busy) {
      // One attempt may still be closing, or be of the other kind.
      _beginWhenIdle = true;
      return;
    }
    ref.read(authenticationProvider.notifier).begin(password: _usePassword);
  }

  void _switchCredential() {
    _response.clear();
    _submitWhenAsked = false;
    setState(() {
      _usePassword = !_usePassword;
      _showsText = false;
    });
    final authentication = ref.read(authenticationProvider);
    _beginWhenIdle = true;
    if (authentication.busy) {
      ref.read(authenticationProvider.notifier).cancel();
    } else {
      _authenticationChanged(null, authentication);
    }
  }

  void _submit() {
    final prompt = ref.read(authenticationProvider).prompt;
    if (_response.text.isEmpty) return;
    if (prompt == null || !prompt.requiresResponse || prompt.isPin) {
      _submitWhenAsked = true;
      _begin();
      return;
    }
    _submitWhenAsked = false;
    final response = _response.text;
    _response.clear();
    ref.read(authenticationProvider.notifier).respond(response);
  }

  void _authenticationChanged(
    AuthenticationState? previous,
    AuthenticationState next,
  ) {
    if (next.locked && !(previous?.locked ?? true)) _offerFingerprint();
    if (next.locked &&
        next.fingerprintLockedOut &&
        !(previous?.fingerprintLockedOut ?? true)) {
      _show();
    }
    if (_beginWhenIdle &&
        _open &&
        !next.busy &&
        !next.rateLimited &&
        next.locked &&
        next.available) {
      _beginWhenIdle = false;
      ref.read(authenticationProvider.notifier).begin(password: _usePassword);
      return;
    }
    final prompt = next.prompt;
    if (_submitWhenAsked &&
        _open &&
        next.busy &&
        prompt != null &&
        prompt.requiresResponse &&
        !prompt.isPin) {
      _submit();
    }
  }

  static final Set<LogicalKeyboardKey> _modifiers = {
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.altGraph,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.capsLock,
    LogicalKeyboardKey.numLock,
    LogicalKeyboardKey.fn,
  };

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final escape = event.logicalKey == LogicalKeyboardKey.escape;
    if (_open) {
      if (!escape) return KeyEventResult.ignored;
      _hide();
      return KeyEventResult.handled;
    }
    if (escape) {
      if (widget.preview) ref.read(deskLockPreviewProvider.notifier).close();
      return KeyEventResult.handled;
    }
    if (_modifiers.contains(event.logicalKey)) return KeyEventResult.ignored;
    _show();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final authentication = ref.watch(authenticationProvider);
    if (widget.authenticationEnabled) {
      ref.listen(authenticationProvider, _authenticationChanged);
    }
    if (_open) {
      _pin =
          authentication.pinConfigured &&
          !_usePassword &&
          (authentication.prompt?.isPin ?? true);
    }
    final prompt = authentication.prompt;
    if (_open && !_pin && prompt?.sequence != _focusedPrompt) {
      _focusedPrompt = prompt?.sequence;
      if (prompt?.requiresResponse ?? false) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _open) _responseFocus.requestFocus();
        });
      }
    }
    final carded = _open || !_card.isDismissed;
    final scene = LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _KeyguardScrimPainter(bouncer: _reveal)),
            FadeSnapshot(
              opacity: _faceOpacity,
              child: _DeskLockFace(
                size: size,
                interactive: widget.authenticationEnabled && !_open,
                preview: widget.preview,
                onOpen: _openNotification,
              ),
            ),
            if (carded) ...[
              // The wallpaper blurred once; only its opacity moves.
              FadeSnapshot(
                opacity: _reveal,
                child: _DeskLockBlur(output: widget.output),
              ),
              _cardFor(context, size, authentication),
            ],
          ],
        );
      },
    );
    if (!widget.authenticationEnabled) return scene;
    return Focus(
      focusNode: _face,
      onKeyEvent: _key,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: context.l10n.lockScreenSemanticsLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _open ? null : _show,
          child: scene,
        ),
      ),
    );
  }

  /// It opens once the session unlocks.
  void _openNotification(String groupKey) {
    if (!widget.preview) {
      ref.read(lockNotificationOpenProvider.notifier).request(groupKey);
    }
    _show();
  }

  Widget _cardFor(
    BuildContext context,
    Size size,
    AuthenticationState authentication,
  ) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final height = math.min(_DeskLockMetrics.cardHeight, size.height - 48);
    final dp = height / _DeskLockMetrics.cardHeight;
    final width = math.max(
      math.min(size.width - 48, 560.0),
      size.width * _DeskLockMetrics.cardWidth,
    );
    return Center(
      child: SizedBox(
        width: width,
        height: height,
        child: IgnorePointer(
          ignoring: !_open,
          child: FadeTransition(
            opacity: _reveal,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainer.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(
                  _DeskLockMetrics.cardRadius,
                ),
              ),
              child: FocusScope(
                node: _cardScope,
                child: Stack(
                  children: [
                    if (_pin)
                      Positioned.fill(child: _pinPad(context, height, dp))
                    else
                      Positioned.fill(
                        child: _passwordPage(context, dp, authentication),
                      ),
                    Positioned(
                      left: 24,
                      bottom: 24,
                      child: _DeskLockButton(
                        label: l10n.lockBack,
                        onPressed: _hide,
                      ),
                    ),
                    Positioned(
                      right: 24,
                      bottom: 24,
                      child: Row(
                        spacing: 8,
                        children: [
                          if (authentication.pinConfigured)
                            _DeskLockButton(
                              label: _pin
                                  ? l10n.lockUsePassword
                                  : l10n.lockUsePin,
                              onPressed: _switchCredential,
                            ),
                          if (!_pin)
                            _DeskLockButton(
                              label: l10n.lockUnlock,
                              filled: true,
                              onPressed:
                                  authentication.rateLimited ||
                                      !authentication.available
                                  ? null
                                  : _submit,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The phone's keypad on a phone's width in the middle of the card.
  Widget _pinPad(BuildContext context, double height, double dp) {
    final scheme = phoneSchemeOf(context);
    final page = Size(androidDp(1) > 0 ? dp / androidDp(1) : 416 * dp, height);
    return Center(
      child: SizedBox.fromSize(
        size: page,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: page,
            padding: EdgeInsets.zero,
            viewPadding: EdgeInsets.zero,
            viewInsets: EdgeInsets.zero,
          ),
          child: KeyguardPinPlacement(
            padBottom: _DeskLockMetrics.padBottom,
            entryAboveKeys: _DeskLockMetrics.entryAboveKeys,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top:
                      height -
                      (_DeskLockMetrics.padBottom +
                              3 * KeyguardPinMetrics.rowPitch +
                              KeyguardPinMetrics.key +
                              _DeskLockMetrics.entryAboveKeys +
                              _DeskLockMetrics.field.height / 2) *
                          dp,
                  child: Center(
                    child: Container(
                      width: _DeskLockMetrics.field.width * dp,
                      height: _DeskLockMetrics.field.height * dp,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12 * dp),
                        border: Border.all(color: scheme.primary, width: 2),
                      ),
                    ),
                  ),
                ),
                _MobileLockPinStage(
                  reveal: _card,
                  interactive: _open,
                  onBegin: () =>
                      ref.read(authenticationProvider.notifier).begin(),
                  onCancel: _hide,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _passwordPage(
    BuildContext context,
    double dp,
    AuthenticationState authentication,
  ) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final seconds = (authentication.cooldown.inMilliseconds / 1000)
        .ceil()
        .clamp(1, 30);
    final message = authentication.rateLimited
        ? l10n.lockRetryInSeconds(seconds)
        : authentication.resultMessage ??
              authentication.statusMessage ??
              (authentication.available
                  ? l10n.lockEnterPassword
                  : l10n.lockAuthenticationUnavailable);
    final text = ShellText.base.copyWith(
      fontFamily: ShellText.clockFontFamily,
      fontSize: 18,
      height: 1.2,
      letterSpacing: 0,
      color: scheme.onSurface,
      fontVariations: const [FontVariation('wght', 400)],
    );
    return Column(
      children: [
        SizedBox(height: 92 * dp),
        SizedBox(
          height: 28 * dp,
          child: Semantics(
            liveRegion: true,
            child: Text(message, maxLines: 1, style: text),
          ),
        ),
        SizedBox(height: (_DeskLockMetrics.fieldTop - 120) * dp),
        Container(
          width: _DeskLockMetrics.field.width,
          height: _DeskLockMetrics.field.height,
          padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: scheme.outline),
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  label: l10n.lockPasswordObscured,
                  textField: true,
                  obscured: !_showsText,
                  child: EditableText(
                    controller: _response,
                    focusNode: _responseFocus,
                    style: text,
                    cursorColor: scheme.primary,
                    backgroundCursorColor: scheme.outline,
                    selectionColor: scheme.primaryContainer,
                    obscureText: !_showsText,
                    obscuringCharacter: '•',
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.visiblePassword,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [LengthLimitingTextInputFormatter(1024)],
                    // The field stays focused for another try.
                    onEditingComplete: () {},
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ),
              _HoverTap(
                onTap: () => setState(() => _showsText = !_showsText),
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(
                    _showsText
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                    size: 22,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HoverTap extends StatelessWidget {
  const _HoverTap({required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: child,
    ),
  );
}

class _DeskLockButton extends StatefulWidget {
  const _DeskLockButton({
    required this.label,
    required this.onPressed,
    this.filled = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  State<_DeskLockButton> createState() => _DeskLockButtonState();
}

class _DeskLockButtonState extends State<_DeskLockButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final ink = widget.filled ? scheme.onPrimary : scheme.primary;
    return Semantics(
      button: true,
      enabled: widget.onPressed != null,
      label: widget.label,
      child: ExcludeSemantics(
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: _HoverTap(
            onTap: widget.onPressed,
            child: Opacity(
              opacity: widget.onPressed == null ? 0.38 : 1,
              child: Container(
                height: 52,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    ink.withValues(alpha: _hovered ? 0.08 : 0),
                    widget.filled ? scheme.primary : const Color(0x00000000),
                  ),
                  borderRadius: BorderRadius.circular(26),
                  border: widget.filled
                      ? null
                      : Border.all(color: scheme.outlineVariant),
                ),
                child: Text(
                  widget.label,
                  style: ShellText.base.copyWith(
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: ink,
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

/// The lock wallpaper under the card.
class _DeskLockBlur extends StatelessWidget {
  const _DeskLockBlur({this.output});

  final DisplayOutput? output;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: ImageFiltered(
      imageFilter: ImageFilter.blur(
        sigmaX: 28,
        sigmaY: 28,
        tileMode: TileMode.clamp,
      ),
      child: output == null
          ? const ShellWallpaper(lock: true)
          : ShellOutputWallpaper(output: output!, lock: true),
    ),
  );
}

/// What shows before anything is asked for.
class _DeskLockFace extends ConsumerWidget {
  const _DeskLockFace({
    required this.size,
    required this.interactive,
    required this.preview,
    required this.onOpen,
  });

  final Size size;
  final bool interactive;
  final bool preview;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final clockScale = ref.watch(
      shellSettingsProvider.select((s) => s.lockScreen.clockScale),
    );
    final notifications = ref.watch(desktopNotificationsProvider);
    // Android's lock screen shows only active media, never a resume player.
    final media = ref.watch(
      mediaCardProvider.select((card) => card?.active ?? false),
    );
    final scale =
        (size.height / _DeskLockMetrics.height).clamp(0.6, 2.0) * clockScale;
    final (hour, minute) = localizedClockDigits(context, now);
    final centre = Offset(
      size.width * _DeskLockMetrics.clockX,
      size.height * _DeskLockMetrics.clockY,
    );
    final clockBottom =
        centre.dy +
        (_DeskLockMetrics.digitPitchY + _DeskLockMetrics.digitHeight) /
            2 *
            scale;
    final line = _keyguardDateStyle(1).copyWith(fontSize: 14);
    final groups = notifications.lockPreview == NotificationPreviewMode.hidden
        ? const <DesktopNotificationGroup>[]
        : notifications.groups;
    // As many whole cards as surely fit, in the shade's order.
    final fits = math.max(1, ((size.height - 240) / 110).floor());
    final shown = groups.take(fits).toList();
    return IgnorePointer(
      ignoring: !interactive,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: _DeskClockPainter(
                  digits: '$hour$minute',
                  centre: centre,
                  scale: scale,
                  color: phoneSchemeOf(context).primaryFixed,
                ),
              ),
            ),
          ),
          if (media)
            Positioned(
              left: math.max(
                _DeskLockMetrics.edge,
                centre.dx - _DeskLockMetrics.notificationWidth / 2,
              ),
              top: math.min(
                clockBottom + 32,
                size.height - PixelMediaCard.height - 24,
              ),
              width: _DeskLockMetrics.notificationWidth,
              height: PixelMediaCard.height,
              child: const PixelMediaCard(),
            ),
          if (shown.isNotEmpty)
            Positioned(
              top: _DeskLockMetrics.edge,
              right: _DeskLockMetrics.edge,
              width: _DeskLockMetrics.notificationWidth,
              child: Column(
                spacing: 2,
                children: [
                  for (final (index, group) in shown.indexed)
                    _HoverTap(
                      onTap: () => onOpen(group.key),
                      child: PixelNotificationCard(
                        notification: group.newest.notification,
                        group: group,
                        interactive: false,
                        groupLines: 2,
                        previewMode: notifications.lockPreview,
                        roundTop: index == 0,
                        roundBottom: index == shown.length - 1,
                      ),
                    ),
                ],
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 8,
            child: Column(
              children: [
                Icon(
                  Icons.lock_rounded,
                  size: 22,
                  color: line.color,
                  shadows: line.shadows,
                ),
                const SizedBox(height: 4),
                Text(
                  preview ? l10n.lockPreviewHint : l10n.lockClickToUnlock,
                  style: line,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hours over minutes, each digit centred in its place, in the keyguard's
/// font.
class _DeskClockPainter extends CustomPainter {
  const _DeskClockPainter({
    required this.digits,
    required this.centre,
    required this.scale,
    required this.color,
  });

  final String digits;
  final Offset centre;
  final double scale;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (digits.length != 4) return;
    final fontSize =
        _DeskLockMetrics.digitHeight / _KeyguardGeometry.capHeight * scale;
    for (var i = 0; i < 4; i++) {
      final painter = _keyguardClockText(
        digits[i],
        fontSize: fontSize,
        axes: _keyguardClockAxes(doze: 0),
        color: color,
      );
      final x =
          centre.dx +
          (i.isEven ? -0.5 : 0.5) * _DeskLockMetrics.digitPitchX * scale;
      final y =
          centre.dy +
          (i < 2 ? -0.5 : 0.5) * _DeskLockMetrics.digitPitchY * scale;
      painter
        ..paint(
          canvas,
          Offset(x - painter.width / 2, _capCentredTop(painter, fontSize, y)),
        )
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_DeskClockPainter old) =>
      old.digits != digits ||
      old.centre != centre ||
      old.scale != scale ||
      old.color != color;
}
