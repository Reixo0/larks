part of 'lock_screen_layer.dart';

class _LockAuthenticationPanel extends StatelessWidget {
  const _LockAuthenticationPanel({
    required this.desktop,
    required this.state,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    required this.onBegin,
    required this.onCancel,
    required this.onSwitchCredential,
    required this.usingPin,
    this.reveal = kAlwaysCompleteAnimation,
    this.interactive = true,
    this.onDismissDragStart,
    this.onDismissDragUpdate,
    this.onDismissDragEnd,
  });

  final bool desktop;
  final AuthenticationState state;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final VoidCallback onBegin;
  final VoidCallback onCancel;

  /// Offered only when a PIN is set: switches between PIN and password.
  final VoidCallback? onSwitchCredential;
  final bool usingPin;
  final Animation<double> reveal;
  final bool interactive;
  final VoidCallback? onDismissDragStart;
  final ValueChanged<double>? onDismissDragUpdate;
  final ValueChanged<double>? onDismissDragEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prompt = state.prompt;
    final pin = prompt?.isPin ?? false;
    final message =
        state.resultMessage ??
        state.statusMessage ??
        (pin ? l10n.lockEnterPin : prompt?.message) ??
        (state.busy ? l10n.lockWaitingForAuthentication : null);
    final error =
        state.resultIsError || prompt?.style == AuthenticationPromptStyle.error;
    final canRespond =
        state.available && state.busy && (prompt?.requiresResponse ?? false);
    final canBegin =
        state.available && state.locked && !state.busy && !state.rateLimited;
    final cooldownSeconds = (state.cooldown.inMilliseconds / 1000).ceil().clamp(
      1,
      30,
    );
    final theme = ShellTheme.of(context);
    final accent = theme.accentPalette;
    final size = MediaQuery.sizeOf(context);

    if (!desktop) {
      return _MobileLockAuthenticationPanel(
        state: state,
        controller: controller,
        focusNode: focusNode,
        onSubmit: onSubmit,
        onBegin: onBegin,
        onCancel: onCancel,
        onUsePin: onSwitchCredential,
        reveal: reveal,
        interactive: interactive,
        onDismissDragStart: onDismissDragStart,
        onDismissDragUpdate: onDismissDragUpdate,
        onDismissDragEnd: onDismissDragEnd,
      );
    }

    return Positioned.fill(
      child: SafeArea(
        minimum: desktop
            ? EdgeInsets.fromLTRB(24, 24, math.max(32.0, size.width * 0.06), 24)
            : const EdgeInsets.fromLTRB(16, 16, 16, 30),
        child: Align(
          alignment: desktop ? Alignment.centerRight : Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: desktop ? math.min(460.0, size.width * 0.42) : 520,
              maxHeight: math.max(220.0, size.height * (desktop ? 0.86 : 0.72)),
            ),
            child: DecoratedBox(
              key: const ValueKey<String>('desktop-lock-authentication-panel'),
              decoration: _desktopLockPanelDecoration(
                theme: theme,
                accent: accent,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: FocusTraversalGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: accent.subtle,
                              shape: BoxShape.circle,
                            ),
                            child: SizedBox(
                              width: 42,
                              height: 42,
                              child: Icon(
                                Icons.lock_outline_rounded,
                                size: 21,
                                color: accent.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.lockUnlockLarks,
                                  style: ShellText.statusClock.copyWith(
                                    fontSize: 20,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  state.available
                                      ? l10n.lockPamVerified
                                      : l10n.lockAuthenticationUnavailable,
                                  style: ShellText.base.copyWith(
                                    color: context.shellColors.textTertiary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (message != null && message.isNotEmpty) ...[
                        const SizedBox(height: 15),
                        Semantics(
                          liveRegion: true,
                          label: message,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: error
                                  ? context.shellColors.performanceBad
                                        .withValues(alpha: 0.14)
                                  : accent.subtle,
                              borderRadius: context.shellTheme.borderRadius(14),
                              border: Border.all(
                                color: error
                                    ? context.shellColors.performanceBad
                                          .withValues(alpha: 0.40)
                                    : accent.outline,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 10,
                              ),
                              child: Text(
                                message,
                                style: ShellText.base.copyWith(
                                  color: error
                                      ? context.shellColors.performanceBad
                                      : context.shellColors.textSecondary,
                                  fontSize: 13,
                                  height: 1.25,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (state.rateLimited) ...[
                        const SizedBox(height: 10),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            l10n.lockRetryInSeconds(cooldownSeconds),
                            textAlign: TextAlign.center,
                            style: ShellText.base.copyWith(
                              color: context.shellColors.performanceWarning,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      if (canRespond) ...[
                        const SizedBox(height: 14),
                        Semantics(
                          label: pin
                              ? l10n.lockPinObscured
                              : prompt!.obscure
                              ? l10n.lockPasswordObscured
                              : l10n.lockAuthenticationResponse,
                          textField: true,
                          obscured: prompt!.obscure,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: context.shellColors.surfaceContainerHigh,
                              borderRadius: context.shellTheme.borderRadius(16),
                              border: Border.all(
                                color: focusNode.hasFocus
                                    ? accent.primary
                                    : context.shellColors.hairline,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              child: EditableText(
                                controller: controller,
                                focusNode: focusNode,
                                style: context.shellTheme.text.base.copyWith(
                                  fontSize: 16,
                                  letterSpacing: pin
                                      ? 6
                                      : prompt.obscure
                                      ? 2.5
                                      : 0,
                                ),
                                cursorColor: accent.primary,
                                backgroundCursorColor:
                                    context.shellColors.textTertiary,
                                selectionColor: accent.selection,
                                obscureText: prompt.obscure,
                                obscuringCharacter: '•',
                                autocorrect: false,
                                enableSuggestions: false,
                                enableInteractiveSelection: false,
                                keyboardType: pin
                                    ? TextInputType.number
                                    : TextInputType.visiblePassword,
                                textInputAction: TextInputAction.done,
                                inputFormatters: _responseFormatters(
                                  pin: pin,
                                  pinLength: state.pinLength,
                                ),
                                // The last PIN digit submits, as on mobile.
                                onChanged: pin
                                    ? (text) {
                                        if (text.length == state.pinLength) {
                                          onSubmit();
                                        }
                                      }
                                    : null,
                                onSubmitted: (_) => onSubmit(),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: _LockActionButton(
                              label: l10n.commonCancel,
                              icon: Icons.close_rounded,
                              onPressed: onCancel,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _LockActionButton(
                              label: canRespond
                                  ? l10n.lockUnlock
                                  : state.busy
                                  ? l10n.lockAuthenticating
                                  : state.rateLimited
                                  ? l10n.lockPleaseWait
                                  : l10n.lockTryAgain,
                              icon: Icons.arrow_forward_rounded,
                              primary: true,
                              enabled: canRespond || canBegin,
                              onPressed: canRespond ? onSubmit : onBegin,
                            ),
                          ),
                        ],
                      ),
                      if (onSwitchCredential case final onSwitch?) ...[
                        const SizedBox(height: 6),
                        Center(
                          child: _PinLink(
                            label: usingPin
                                ? l10n.lockUsePassword
                                : l10n.lockUsePin,
                            onPressed: onSwitch,
                          ),
                        ),
                      ],
                    ],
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

List<TextInputFormatter> _responseFormatters({
  required bool pin,
  required int pinLength,
}) => pin
    ? [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(pinLength > 0 ? pinLength : 12),
      ]
    : [LengthLimitingTextInputFormatter(1024)];

/// Android 16 / EvolutionX Password Bouncer (PasswordBouncer.kt):
/// full-screen blurred/scrimmed backdrop matching the PIN bouncer, centered
/// 18 sp primary message, 28 dp pill password field lifted cleanly above the
/// IME, and optional tonal "Use PIN" pill below.
class _MobileLockAuthenticationPanel extends StatelessWidget {
  const _MobileLockAuthenticationPanel({
    required this.state,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    required this.onBegin,
    required this.onCancel,
    required this.onUsePin,
    required this.reveal,
    required this.interactive,
    this.onDismissDragStart,
    this.onDismissDragUpdate,
    this.onDismissDragEnd,
  });

  final AuthenticationState state;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final VoidCallback onBegin;
  final VoidCallback onCancel;

  /// Offered when a PIN is set; this panel only ever asks for the password.
  final VoidCallback? onUsePin;
  final Animation<double> reveal;
  final bool interactive;
  final VoidCallback? onDismissDragStart;
  final ValueChanged<double>? onDismissDragUpdate;
  final ValueChanged<double>? onDismissDragEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final size = MediaQuery.sizeOf(context);
    final dp = androidDp(size.shortestSide);
    final blur = ShellTheme.of(context).backdropBlurEnabled;
    final prompt = state.prompt;
    final error =
        state.resultIsError || prompt?.style == AuthenticationPromptStyle.error;
    final canRespond =
        state.available && state.busy && (prompt?.requiresResponse ?? false);
    final canBegin =
        state.available && state.locked && !state.busy && !state.rateLimited;
    final cooldownSeconds = (state.cooldown.inMilliseconds / 1000).ceil().clamp(
      1,
      30,
    );
    // Keep the message steady ("Enter password") during brief PAM handshakes
    // and verification instead of flashing "Waiting for authentication" or
    // "Authentication response".
    final String primaryMessage;
    if (state.rateLimited) {
      primaryMessage = l10n.lockRetryInSeconds(cooldownSeconds);
    } else if (!state.available) {
      primaryMessage =
          state.statusMessage ?? l10n.lockAuthenticationUnavailable;
    } else if (error &&
        state.resultMessage != null &&
        state.resultMessage!.isNotEmpty) {
      primaryMessage = state.resultMessage!;
    } else {
      primaryMessage = 'Enter password';
    }
    final showField = state.available && !state.rateLimited;
    final obscure = prompt?.obscure ?? true;

    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: _BouncerBackdrop(
              reveal: reveal,
              scheme: scheme,
              sigma: blur ? ShellTheme.of(context).backdropBlurSigma * dp : 0,
            ),
          ),
          IgnorePointer(
            ignoring: !interactive,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onCancel,
              onVerticalDragStart: onDismissDragStart != null
                  ? (_) => onDismissDragStart!()
                  : null,
              onVerticalDragUpdate: onDismissDragUpdate != null
                  ? (details) => onDismissDragUpdate!(details.delta.dy)
                  : null,
              onVerticalDragEnd: onDismissDragEnd != null
                  ? (details) =>
                        onDismissDragEnd!(details.primaryVelocity ?? 0.0)
                  : null,
              child: AnimatedBuilder(
                animation: reveal,
                builder: (context, child) {
                  final t = reveal.value.clamp(0.0, 1.0);
                  return Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, 64 * dp * (1.0 - t)),
                      child: child,
                    ),
                  );
                },
                child: MobileKeyboardViewport(
                  liftWithKeyboard: true,
                  child: SafeArea(
                    minimum: EdgeInsets.fromLTRB(
                      28 * dp,
                      24 * dp,
                      28 * dp,
                      24 * dp,
                    ),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: ConstrainedBox(
                        key: const ValueKey<String>(
                          'mobile-lock-authentication-panel',
                        ),
                        constraints: BoxConstraints(maxWidth: 336 * dp),
                        child: GestureDetector(
                          // Absorb taps inside the bouncer controls so they
                          // don't dismiss the bouncer.
                          behavior: HitTestBehavior.opaque,
                          onTap: () {},
                          child: FocusTraversalGroup(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Semantics(
                                  liveRegion: true,
                                  label: primaryMessage,
                                  child: Text(
                                    primaryMessage,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: ShellText.base.copyWith(
                                      color: error
                                          ? scheme.error
                                          : scheme.onSurface,
                                      fontSize:
                                          KeyguardPinMetrics.messageSize * dp,
                                      fontWeight: FontWeight.w400,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                                SizedBox(height: 20 * dp),
                                if (showField)
                                  Semantics(
                                    label: obscure
                                        ? l10n.lockPasswordObscured
                                        : l10n.lockAuthenticationResponse,
                                    textField: true,
                                    obscured: obscure,
                                    child: TextFieldTapRegion(
                                      child: AnimatedBuilder(
                                        animation: focusNode,
                                        builder: (context, child) =>
                                            DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: scheme
                                                    .surfaceContainerHighest
                                                    .withValues(alpha: 0.88),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      28 * dp,
                                                    ),
                                                border: Border.all(
                                                  color: focusNode.hasFocus
                                                      ? scheme.primary
                                                      : scheme.outlineVariant
                                                            .withValues(
                                                              alpha: 0.45,
                                                            ),
                                                  width: focusNode.hasFocus
                                                      ? 1.5 * dp
                                                      : 1.0 * dp,
                                                ),
                                              ),
                                              child: child,
                                            ),
                                        child: SizedBox(
                                          height: 56 * dp,
                                          child: Padding(
                                            padding: EdgeInsets.fromLTRB(
                                              22 * dp,
                                              0,
                                              8 * dp,
                                              0,
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: EditableText(
                                                    key: const ValueKey<String>(
                                                      'lock-authentication-field',
                                                    ),
                                                    controller: controller,
                                                    focusNode: focusNode,
                                                    textAlign: TextAlign.center,
                                                    style: ShellText.base
                                                        .copyWith(
                                                          color:
                                                              scheme.onSurface,
                                                          fontSize: 18 * dp,
                                                          letterSpacing: obscure
                                                              ? 3.0 * dp
                                                              : 0,
                                                        ),
                                                    cursorColor: scheme.primary,
                                                    backgroundCursorColor:
                                                        scheme.onSurfaceVariant,
                                                    selectionColor: scheme
                                                        .primary
                                                        .withValues(
                                                          alpha: 0.30,
                                                        ),
                                                    obscureText: obscure,
                                                    obscuringCharacter: '•',
                                                    autocorrect: false,
                                                    enableSuggestions: false,
                                                    enableInteractiveSelection:
                                                        false,
                                                    keyboardType: TextInputType
                                                        .visiblePassword,
                                                    textInputAction:
                                                        TextInputAction.done,
                                                    inputFormatters: [
                                                      LengthLimitingTextInputFormatter(
                                                        1024,
                                                      ),
                                                    ],
                                                    onSubmitted: (_) {
                                                      if (canRespond) {
                                                        onSubmit();
                                                      }
                                                    },
                                                  ),
                                                ),
                                                SizedBox(width: 6 * dp),
                                                _MobilePasswordConfirmButton(
                                                  label: l10n.lockUnlock,
                                                  dp: dp,
                                                  scheme: scheme,
                                                  onPressed: canRespond
                                                      ? onSubmit
                                                      : (canBegin
                                                            ? onBegin
                                                            : () {}),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  _MobileBouncerPillButton(
                                    label: state.rateLimited
                                        ? l10n.lockPleaseWait
                                        : l10n.lockTryAgain,
                                    dp: dp,
                                    scheme: scheme,
                                    primary: true,
                                    enabled: canBegin,
                                    onPressed: onBegin,
                                  ),
                                if (onUsePin case final onUsePin?) ...[
                                  SizedBox(height: 16 * dp),
                                  _MobileBouncerPillButton(
                                    label: l10n.lockUsePin,
                                    dp: dp,
                                    scheme: scheme,
                                    primary: false,
                                    enabled: true,
                                    onPressed: onUsePin,
                                  ),
                                ],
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
          ),
        ],
      ),
    );
  }
}

class _MobilePasswordConfirmButton extends StatelessWidget {
  const _MobilePasswordConfirmButton({
    required this.label,
    required this.dp,
    required this.scheme,
    required this.onPressed,
  });

  final String label;
  final double dp;
  final ColorScheme scheme;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: SizedBox(
            width: 40 * dp,
            height: 40 * dp,
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 20 * dp,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileBouncerPillButton extends StatelessWidget {
  const _MobileBouncerPillButton({
    required this.label,
    required this.dp,
    required this.scheme,
    required this.primary,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final double dp;
  final ColorScheme scheme;
  final bool primary;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final bg = primary
        ? (enabled
              ? scheme.primaryContainer
              : scheme.surfaceContainerHighest.withValues(alpha: 0.45))
        : scheme.surfaceContainerHighest.withValues(alpha: 0.72);
    final fg = primary
        ? (enabled
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant.withValues(alpha: 0.6))
        : scheme.onSurface;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onPressed : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(24 * dp),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 24 * dp,
              vertical: 12 * dp,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: ShellText.base.copyWith(
                color: fg,
                fontSize: 14 * dp,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LockActionButton extends StatefulWidget {
  const _LockActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;
  final bool enabled;

  @override
  State<_LockActionButton> createState() => _LockActionButtonState();
}

class _LockActionButtonState extends State<_LockActionButton> {
  bool _highlighted = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && _highlighted;
    final accent = ShellTheme.of(context).accentPalette;
    final foreground = widget.enabled
        ? (widget.primary ? accent.onPrimary : context.shellColors.textPrimary)
        : context.shellColors.textTertiary.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        mouseCursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _highlighted = value),
        onShowHoverHighlight: (value) => setState(() => _highlighted = value),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (widget.enabled) {
                widget.onPressed();
              }
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onPressed : null,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Motion.tile,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: widget.primary
                  ? (widget.enabled ? accent.primary : accent.subtle)
                  : (active
                        ? context.shellColors.surfaceContainerHighest
                        : context.shellColors.surfaceContainerHigh),
              borderRadius: context.shellTheme.borderRadius(16),
              border: Border.all(
                color: active
                    ? accent.primary
                    : context.shellColors.hairlineSoft,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(widget.icon, size: 17, color: foreground),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShellText.base.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w800,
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

BoxDecoration _desktopLockPanelDecoration({
  required ShellThemeData theme,
  required ShellAccentPalette accent,
}) {
  return BoxDecoration(
    color: theme.panelColor(theme.colors.panelBackground),
    borderRadius: BorderRadius.circular(theme.panelRadius),
    border: Border.all(color: accent.outline),
  );
}

/// Independent feedback also appears before the password panel is opened.
class _LockFingerprintFeedback extends StatelessWidget {
  const _LockFingerprintFeedback({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    return Positioned(
      top: 76,
      left: 24,
      right: 24,
      child: SafeArea(
        bottom: false,
        child: IgnorePointer(
          child: Align(
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              child: visible
                  ? Semantics(
                      key: const ValueKey('fingerprint-rejected'),
                      liveRegion: true,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 420),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHigh,
                          borderRadius: context.shellTheme.borderRadius(16),
                          border: Border.all(
                            color: colors.performanceBad.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                Icons.fingerprint_rounded,
                                color: colors.performanceBad,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                context.l10n.lockFingerprintNotRecognized,
                                style: ShellText.base.copyWith(
                                  color: colors.textPrimary,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
