import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/actions.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../core/state/reference_shell_controller.dart';
import 'lock_screen_layer.dart';

/// Whether the monitor's lock screen shows as a preview: the session stays
/// unlocked, and nothing typed there leaves it.
final deskLockPreviewProvider = NotifierProvider<DeskLockPreview, bool>(
  DeskLockPreview.new,
);

class DeskLockPreview extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state && !ref.read(referenceShellProvider).locked;
  void close() => state = false;
}

final class LockPreviewAction implements ShellAction {
  const LockPreviewAction(this._toggle);

  final VoidCallback _toggle;

  /// larksd's name for it, `LOCK_PREVIEW_ACTION`.
  @override
  String get id => 'larks_desktop.lockPreview';
  @override
  String get provider => 'Desktop';
  @override
  String label(BuildContext context) => context.l10n.lockPreviewAction;
  @override
  String description(BuildContext context) => '';
  @override
  void invoke(ShellActionContext context) => _toggle();
}

class DeskLockPreviewLayer extends ConsumerStatefulWidget {
  const DeskLockPreviewLayer({super.key});

  @override
  ConsumerState<DeskLockPreviewLayer> createState() =>
      _DeskLockPreviewLayerState();
}

class _DeskLockPreviewLayerState extends ConsumerState<DeskLockPreviewLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 250),
        reverseDuration: const Duration(milliseconds: 200),
      )..addStatusListener((status) {
        if (status.isDismissed && mounted) setState(() {});
      });

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(deskLockPreviewProvider, (_, shown) {
      if (shown) {
        _fade.forward();
      } else {
        _fade.reverse();
      }
    });
    // The real one takes its place.
    ref.listen(referenceShellProvider.select((state) => state.locked), (
      _,
      locked,
    ) {
      if (locked) {
        ref.read(deskLockPreviewProvider.notifier).close();
        _fade.value = 0;
      }
    });
    final shown = ref.watch(deskLockPreviewProvider);
    if (!shown && _fade.isDismissed) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: !shown,
      child: FadeTransition(
        opacity: _fade,
        child: ProviderScope(
          overrides: [
            authenticationProvider.overrideWith(
              () => _PreviewAuthentication(
                pinLength: ref.read(authenticationProvider).pinLength,
                onUnlocked: ref.read(deskLockPreviewProvider.notifier).close,
              ),
            ),
          ],
          child: const LockScreenLayer(
            unlockProgress: AlwaysStoppedAnimation<double>(0),
            animateDesktopEntrance: false,
            preview: true,
          ),
        ),
      ),
    );
  }
}

/// Stands in for larksd: it takes anything but zeros, and tells nobody.
class _PreviewAuthentication extends AuthenticationController {
  _PreviewAuthentication({required this.pinLength, required this.onUnlocked});

  final int pinLength;
  final VoidCallback onUnlocked;
  Timer? _answer;
  int _sequence = 0;

  @override
  AuthenticationState build() {
    ref.onDispose(() => _answer?.cancel());
    return const AuthenticationState.initial().copyWith(
      synchronized: true,
      locked: true,
      available: true,
      pinLength: pinLength,
    );
  }

  @override
  void lock() {}
  @override
  void lockDown() {}
  @override
  void offerFingerprint(bool offered) {}

  @override
  void begin({bool password = false}) {
    if (state.busy) return;
    _sequence++;
    state = state.copyWith(
      busy: true,
      attemptId: _sequence,
      clearResultMessage: true,
      resultIsError: false,
      prompt: AuthenticationPrompt(
        attemptId: _sequence,
        sequence: _sequence,
        style: password || pinLength == 0
            ? AuthenticationPromptStyle.echoOff
            : AuthenticationPromptStyle.pin,
        message: '',
      ),
    );
  }

  @override
  void respond(String response) {
    if (!state.busy) return;
    final wrong = response.replaceAll('0', '').isEmpty;
    _answer?.cancel();
    _answer = Timer(const Duration(milliseconds: 400), () {
      if (!wrong) {
        onUnlocked();
        return;
      }
      state = state.copyWith(
        busy: false,
        clearPrompt: true,
        resultMessage: 'Wrong. Try again.',
        resultIsError: true,
      );
    });
  }

  @override
  void cancel() {
    _answer?.cancel();
    state = state.copyWith(
      busy: false,
      clearPrompt: true,
      clearResultMessage: true,
      resultIsError: false,
    );
  }
}
