import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_desktop/src/core/state/reference_shell_metrics.dart';
import 'package:larks_desktop/src/core/state/reference_shell_state.dart';

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/motion.dart';

import '../../core/motion/android_motion.dart';
import '../clipboard/clipboard_overlay.dart' show clipboardEditorProvider;
import '../game/game_pad_area.dart' show BesideGamePad;
import '../gestures/bottom_gesture_handle.dart';
import '../theme/phone_scheme.dart';
import 'keyboard_card_ride.dart';
import 'shell_osk_panel.dart';
import '../../core/state/input_deck.dart';

import 'package:larks_flutter_sdk/rendering.dart';

/// Keeps the software keyboard above applications and shell surfaces,
/// including the compositor-owned lock screen.
class SystemKeyboardLayer extends StatelessWidget {
  const SystemKeyboardLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final memory = KeyboardMemory.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([memory.owner, WindowStandIns.instance]),
      builder: (context, _) {
        final owner = memory.owner.value;
        return _SystemKeyboardGate(
          owner: owner,
          riding: WindowStandIns.instance.of(owner) != null,
        );
      },
    );
  }
}

class _SystemKeyboardGate extends ConsumerWidget {
  const _SystemKeyboardGate({required this.owner, required this.riding});

  /// The app the keyboard belongs to.
  final int? owner;

  /// The shell draws that app somewhere else (its flight, its card).
  final bool riding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // During a launch the keyboard shows only riding its own app's flight:
    // the app reopened with its keyboard up. A prompt over the launch is not
    // the app's and has its keyboard at once.
    final enabled = ref.watch(
      referenceShellProvider.select(
        (state) =>
            !state.launchTransitionActive ||
            state.systemOverlay != null ||
            (state.edgePanelVisible &&
                riding &&
                owner != null &&
                state.launchingObjectId == owner),
      ),
    );
    final deckActive = ref.watch(
      inputDeckProvider.select((deck) => deck.activeOutput != null),
    );
    final showKeyboard =
        enabled &&
        (!deckActive ||
            ref.watch(
              referenceShellProvider.select(
                (state) => state.locked || state.systemOverlay != null,
              ),
            ));
    return Offstage(
      offstage: !showKeyboard,
      child: TickerMode(
        enabled: showKeyboard,
        child: IgnorePointer(
          ignoring: !showKeyboard,
          child: const EdgePanelLayer(),
        ),
      ),
    );
  }
}

/// Android's navigation bar with the keyboard up: the home handle and its
/// gestures stay over the keyboard. Not over the lock screen, which has no
/// home gesture.
class _KeyboardNavBar extends ConsumerWidget {
  const _KeyboardNavBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = ref.watch(
      referenceShellProvider.select(
        (state) => state.locked || state.lockLayerVisible,
      ),
    );
    if (locked) return const SizedBox.shrink();
    final scheme = phoneSchemeOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        BottomGestureHandle(overLight: scheme.brightness == Brightness.light),
      ],
    );
  }
}

/// Where the phone's keyboard is stacked. As on Android, an app's keyboard
/// is under the shade, so pulling the shade down covers it; the keyboard of
/// a shell editor (the shade's own fields, the lock screen's password) or of
/// Larks's own prompt, which dims everything else, stays over everything. The one keyboard moves between the two places with its
/// state.
class SystemKeyboardSlot extends ConsumerWidget {
  const SystemKeyboardSlot({super.key, required this.underShade});

  final bool underShade;

  static final GlobalKey _keyboard = GlobalKey(debugLabel: 'system-keyboard');
  static final _ShellEditorFocus _shellEditor = _ShellEditorFocus();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prompted = ref.watch(
      referenceShellProvider.select((state) => state.systemOverlay != null),
    );
    return ValueListenableBuilder<bool>(
      valueListenable: _shellEditor,
      builder: (context, shellEditor, _) =>
          (shellEditor || prompted) == underShade
          ? const SizedBox.shrink()
          : MediaQuery.withNoTextScaling(
              // Gboard's keys do not follow Android's font size.
              child: SystemKeyboardLayer(key: _keyboard),
            ),
    );
  }
}

/// Whether a shell (Flutter) text field has the focus.
class _ShellEditorFocus extends ValueNotifier<bool> {
  _ShellEditorFocus() : super(_focused()) {
    FocusManager.instance.addListener(_update);
  }

  static bool _focused() {
    final context = FocusManager.instance.primaryFocus?.context;
    // The field may be gone while its focus still is told of.
    return context != null &&
        context.mounted &&
        context.findAncestorStateOfType<EditableTextState>() != null;
  }

  void _update() => value = _focused();
}

/// Moves mobile content as the user pans it with the keyboard's right-edge
/// scroll strip. The keyboard slides in over the content, which stays in
/// place until the strip lifts it, at most the keyboard's height.
///
/// The keyboard and its strip must remain stationary, so every full-screen
/// surface that should follow the pan wraps itself in this boundary instead
/// of duplicating the translation.
class MobileKeyboardViewport extends ConsumerStatefulWidget {
  const MobileKeyboardViewport({
    required this.child,
    this.appScene = false,
    this.liftWithKeyboard = false,
    super.key,
  });

  final Widget child;

  /// Content anchored to the bottom rises by the keyboard's height as it
  /// comes up (the lock screen's password field), as Android's adjustResize.
  final bool liftWithKeyboard;

  /// The application scene stays in place while its primary window lays
  /// itself out around the keyboard (larks-insets-v1 keyboard inset).
  final bool appScene;

  @override
  ConsumerState<MobileKeyboardViewport> createState() =>
      _MobileKeyboardViewportState();
}

class _MobileKeyboardViewportState
    extends ConsumerState<MobileKeyboardViewport> {
  final _translation = ValueNotifier(Offset.zero);
  double _panelHeight = 0;

  void _updateTranslation(({double progress, double scroll}) position) {
    final keyboardOffset = _panelHeight * position.progress;
    _translation.value = Offset(
      0,
      widget.liftWithKeyboard
          ? -keyboardOffset
          : -position.scroll.clamp(0.0, keyboardOffset),
    );
  }

  ({double progress, double scroll}) _position(ReferenceShellState state) => (
    progress: widget.appScene && state.primaryWindowHandlesKeyboard
        ? 0.0
        : state.edgePanelDragProgress,
    scroll: state.edgePanelViewportScroll,
  );

  @override
  void dispose() {
    _translation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      referenceShellProvider.select(_position),
      (_, next) => _updateTranslation(next),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        _panelHeight = ReferenceShellMetrics.edgePanelHeight(
          constraints.biggest,
        );
        _updateTranslation(_position(ref.read(referenceShellProvider)));
        return CompositedTranslation(
          translation: _translation,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          child: widget.child,
        );
      },
    );
  }
}

class EdgePanelLayer extends ConsumerStatefulWidget {
  const EdgePanelLayer({super.key});

  @override
  ConsumerState<EdgePanelLayer> createState() => _EdgePanelLayerState();
}

class _EdgePanelLayerState extends ConsumerState<EdgePanelLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _translation = ValueNotifier(Offset.zero);
  double _panelHeight = 0;
  bool _shown = false;
  bool _scrollReady = false;

  /// The keyboard height last reported to applications laid out around it.
  int? _reportedHeight;

  /// Where the app the keyboard types into is drawn while the shell moves
  /// it (recents, its flight home); the keyboard goes with it.
  final _ride = StandInPose();
  bool _riding = false;

  /// The keyboard's own layer, for the picture an app's card keeps.
  final _sheetKey = GlobalKey(debugLabel: 'keyboard-sheet');

  @override
  void initState() {
    super.initState();
    final state = ref.read(referenceShellProvider);
    final memory = KeyboardMemory.instance;
    memory.owner.value ??= state.foregroundWindow?.objectId;
    _ride
      ..objectId = memory.owner.value
      ..addListener(_rideChanged);
    memory.owner.addListener(_ownerChanged);
    memory.capture = _capture;
    _controller = AnimationController.unbounded(
      vsync: this,
      animationBehavior: AnimationBehavior.normal,
      value: state.edgePanelVisible ? 1.0 : state.edgePanelDragProgress,
    )..addListener(_updatePresentation);
    _shown = unit(_controller.value) > 0.001;
    _scrollReady = unit(_controller.value) >= 0.98;
    ref.read(hapticsServiceProvider).prewarm();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _panelHeight = ReferenceShellMetrics.edgePanelHeight(
      MediaQuery.sizeOf(context),
    );
    _updateTranslation();
    _reportMotion(ref.read(referenceShellProvider).edgePanelVisible);
  }

  @override
  void dispose() {
    KeyboardMemory.instance.owner.removeListener(_ownerChanged);
    if (KeyboardMemory.instance.capture == _capture) {
      KeyboardMemory.instance.capture = null;
    }
    _ride
      ..removeListener(_rideChanged)
      ..dispose();
    _controller.dispose();
    _translation.dispose();
    super.dispose();
  }

  void _ownerChanged() {
    _ride.objectId = KeyboardMemory.instance.owner.value;
  }

  ui.Image? _capture() {
    if (!_shown || !mounted) return null;
    final boundary = _sheetKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) {
      return null;
    }
    return boundary.toImageSync(
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
  }

  void _rideChanged() {
    final riding = _ride.value != null;
    if (riding == _riding) return;
    _riding = riding;
    if (riding) return;
    // The ride is over: the app is back in front, or gone with its card or
    // into its icon. A keyboard on its way out leaves with it rather than
    // sliding down the screen.
    final state = ref.read(referenceShellProvider);
    if (!state.edgePanelVisible && !state.edgePanelDragActive) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  /// Tells applications laid out around the keyboard where it settles and
  /// how long the IME transition takes, once per motion. A drag is reported
  /// when it is released.
  void _reportMotion(bool visible) {
    final height = visible ? _panelHeight.round() : 0;
    if (height == _reportedHeight) return;
    _reportedHeight = height;
    final duration = animationsRemoved
        ? Duration.zero
        : androidDuration(visible ? 240 : 165);
    ref.read(larksBridgeProvider).reportKeyboardPanelMotion(height, duration);
  }

  void _updateTranslation() {
    _translation.value = Offset(
      0,
      _panelHeight * (1 - unit(_controller.value)),
    );
  }

  void _updatePresentation() {
    _updateTranslation();
    final progress = unit(_controller.value);
    final shown = progress > 0.001;
    final scrollReady = progress >= 0.98;
    if (_shown == shown && _scrollReady == scrollReady) return;
    setState(() {
      _shown = shown;
      _scrollReady = scrollReady;
    });
  }

  void _onPanelChanged((bool, double, bool) signal) {
    final (visible, drag, dragActive) = signal;
    final memory = KeyboardMemory.instance;
    final owner = _ride.objectId;
    final front = ref.read(referenceShellProvider).foregroundObjectId;
    if (!dragActive) {
      // Its app left (home, recents, another app): the keyboard goes with
      // it, as Android's IME does, and stays as it is on the app's card or
      // flight; its picture keeps it there after. Decided here by who is in
      // front, whatever order the shell's listeners run in.
      if (!visible &&
          owner != null &&
          (owner != front || memory.contains(owner))) {
        _controller.stop();
        if (!_riding) _controller.value = 0;
        return;
      }
      // Its app came back with it: there at once, as the app left it.
      if (visible &&
          front != null &&
          (memory.takeRestored(front) || memory.contains(front))) {
        _ride.objectId = front;
        _reportMotion(true);
        _controller
          ..stop()
          ..value = 1;
        return;
      }
    }
    if (dragActive) {
      _controller.stop();
      _controller.value = drag;
    } else {
      _reportMotion(visible);
      _controller.animateTo(
        visible ? 1.0 : 0.0,
        duration: androidDuration(visible ? 240 : 165),
        curve: visible
            ? AndroidInterpolators.emphasizedDecelerate
            : AndroidInterpolators.emphasizedAccelerate,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<(bool, double, bool)>(
      referenceShellProvider.select(
        (state) => (
          state.edgePanelVisible,
          state.edgePanelDragProgress,
          state.edgePanelDragActive,
        ),
      ),
      (_, next) => _onPanelChanged(next),
    );

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: !_shown,
            child: TickerMode(
              enabled: _shown,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _EdgePanelScrollStrip(enabled: _scrollReady),
                  KeyboardCardRide(
                    pose: _ride,
                    child: RetainedTranslation(
                      translation: _translation,
                      child: _EdgePanelSheet(boundaryKey: _sheetKey),
                    ),
                  ),
                  // The navigation bar stays over the keyboard, as Android
                  // draws it in the keyboard's window.
                  const _KeyboardNavBar(),
                ],
              ),
            ),
          ),
          const _EdgePanelGestureTarget(),
        ],
      ),
    );
  }
}

class _EdgePanelGestureTarget extends ConsumerWidget {
  const _EdgePanelGestureTarget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final edgePanelVisible = ref.watch(
      referenceShellProvider.select((state) => state.edgePanelVisible),
    );
    final controller = ref.read(referenceShellProvider.notifier);
    return Positioned(
      right: 0,
      bottom: 0,
      width: ReferenceShellMetrics.edgePanelGestureWidth,
      height: ReferenceShellMetrics.bottomGestureHeight(
        MediaQuery.sizeOf(context),
      ),
      child: TextFieldTapRegion(
        child: IgnorePointer(
          ignoring: edgePanelVisible,
          child: BesideGamePad(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragStart: (_) => controller.startEdgePanelDrag(),
              onVerticalDragUpdate: (details) {
                controller.updateEdgePanelDrag(Offset(0.0, details.delta.dy));
              },
              onVerticalDragEnd: (details) {
                controller.endEdgePanelDrag(details.primaryVelocity ?? 0.0);
              },
              onVerticalDragCancel: () => controller.endEdgePanelDrag(0.0),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

class _EdgePanelScrollStrip extends ConsumerWidget {
  const _EdgePanelScrollStrip({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showStrip = ref.watch(
      referenceShellProvider.select(
        (state) =>
            state.edgePanelVisible && !state.primaryWindowHandlesKeyboard,
      ),
    );
    if (!showStrip || !enabled) {
      return const SizedBox.expand();
    }

    final controller = ref.read(referenceShellProvider.notifier);
    final size = MediaQuery.sizeOf(context);
    final panelHeight = ReferenceShellMetrics.edgePanelHeight(size);

    return Positioned(
      top: 0,
      right: 0,
      bottom: panelHeight,
      width: ReferenceShellMetrics.edgePanelScrollStripWidth,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The content follows the finger: up lifts it from under the
        // keyboard.
        onVerticalDragUpdate: (details) {
          controller.updateEdgePanelViewportScroll(
            -details.delta.dy * ReferenceShellMetrics.edgePanelScrollMultiplier,
            panelHeight,
          );
        },
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _EdgePanelSheet extends ConsumerWidget {
  const _EdgePanelSheet({required this.boundaryKey});

  final GlobalKey boundaryKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    final panelHeight = ReferenceShellMetrics.edgePanelHeight(size);

    return Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: double.infinity,
        height: panelHeight,
        child: RepaintBoundary(
          key: boundaryKey,
          child: const _EdgePanelContent(),
        ),
      ),
    );
  }
}

class _EdgePanelContent extends ConsumerWidget {
  const _EdgePanelContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bridge = ref.read(larksBridgeProvider);
    final haptics = ref.read(hapticsServiceProvider);
    final osk = ref.watch(
      shellSettingsProvider.select((settings) => settings.osk),
    );
    final vibrate = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.sound.keyboardVibration,
      ),
    );
    final terminal = ref.watch(
      referenceShellProvider.select(
        (state) => _isTerminal(state.primaryWindow?.appId),
      ),
    );
    final clipboardEntries = ref.watch(
      clipboardHistoryProvider.select((state) => state.entries),
    );
    final scheme = phoneSchemeOf(context);
    // Flat opaque Monet Gboard canvas; key popups rise above the top edge.
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        ColoredBox(color: scheme.surfaceContainerLow),
        RepaintBoundary(
          // Keep OSK presses inside the focused EditableText tap group. A
          // keyboard key must not look like an outside tap and retire the
          // editor before its command is delivered.
          child: TextFieldTapRegion(
            child: ShellOskPanel(
              onKeyDown: vibrate ? () => haptics.play(Haptic.keyTap) : null,
              onKey: (intent) => _sendOskIntent(bridge, intent),
              textInputStates: bridge.textInputStates,
              predictions: bridge.textPredictions,
              onPredict: (word) => bridge.requestTextPrediction(
                serial: word.serial,
                word: word.word,
                touchX: word.touchX,
                touchY: word.touchY,
                manualCapital: word.manualCapital,
                previous: word.previous,
                languages: osk.suggestionLanguages.join(','),
              ),
              layout: osk.layout,
              languages: osk.languages ?? const [],
              onLanguageChanged: (id) => ref
                  .read(shellSettingsProvider.notifier)
                  .setKeyboardLayout(id),
              pcKeys: osk.pcKeys,
              autocorrect: osk.autocorrect,
              terminal: terminal,
              clipboardEntries: clipboardEntries,
              onPasteClipboardText: (text) {
                if (text.isNotEmpty) bridge.sendKeyboardText(text);
              },
              onPasteClipboardImage: (entry) async {
                await ref
                    .read(clipboardHistoryProvider.notifier)
                    .activate(entry.id);
              },
              onLoadClipboardImage: (entry) async {
                try {
                  final data = await ref
                      .read(clipboardHistoryServiceProvider)
                      .readData(entry.id, entry.primaryMimeType);
                  return data.bytes;
                } on Object {
                  return null;
                }
              },
              onPinClipboardEntry: (entry) {
                ref
                    .read(clipboardHistoryProvider.notifier)
                    .setPinned(entry.id, pinned: !entry.pinned);
              },
              onEditClipboardEntry: (entry) {
                ref.read(clipboardEditorProvider.notifier).open(entry);
              },
              onDeleteClipboardEntry: (entry) {
                ref.read(clipboardHistoryProvider.notifier).delete(entry.id);
              },
              onDismiss: () {
                ref.read(referenceShellProvider.notifier).dismissEdgePanel();
              },
              onPcKeysChanged: (value) => ref
                  .read(shellSettingsProvider.notifier)
                  .setKeyboardPcKeys(value),
              toolbarTools: osk.toolbarTools,
              menuTools: osk.menuTools,
              onToolsChanged: (toolbar, menu) => ref
                  .read(shellSettingsProvider.notifier)
                  .setKeyboardTools(toolbar, menu),
            ),
          ),
        ),
      ],
    );
  }

  void _sendOskIntent(LarksBridge bridge, ShellOskKeyIntent intent) {
    switch (intent.action) {
      case ShellOskKeyAction.text:
        bridge.sendKeyboardText(intent.text ?? '');
      case ShellOskKeyAction.key:
        bridge.sendKeyboardKey(
          intent.key ?? '',
          ctrl: intent.ctrl,
          alt: intent.alt,
          shift: intent.shift,
        );
      case ShellOskKeyAction.space:
        if (intent.ctrl) {
          bridge.sendKeyboardKey(intent.key ?? 'space', ctrl: true);
        } else {
          bridge.sendKeyboardText(' ');
        }
      case ShellOskKeyAction.backspace:
        bridge.sendKeyboardKey(intent.key ?? 'BackSpace', ctrl: intent.ctrl);
      case ShellOskKeyAction.enter:
        bridge.sendKeyboardKey(intent.key ?? 'Return', ctrl: intent.ctrl);
      case ShellOskKeyAction.replace:
        bridge.sendKeyboardReplace(
          intent.replaced ?? '',
          intent.text ?? '',
          after: intent.after ?? '',
        );
    }
  }
}

/// Terminals copy and paste with Ctrl+Shift: Ctrl+C there stops a program.
const _terminalAppIds = {
  'kitty',
  'foot',
  'footclient',
  'alacritty',
  'org.wezfurlong.wezterm',
  'com.mitchellh.ghostty',
  'org.gnome.console',
  'org.gnome.terminal',
  'org.gnome.ptyxis',
  'org.kde.konsole',
  'konsole',
  'xfce4-terminal',
  'io.elementary.terminal',
  'com.raggesilver.blackbox',
  'xterm',
  'urxvt',
  'st',
  'st-256color',
};

bool _isTerminal(String? appId) =>
    appId != null && _terminalAppIds.contains(appId.toLowerCase());
