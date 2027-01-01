import 'dart:ui' show Offset;

import '../models/audio.dart';

enum LarksShellAction {
  applications,
  dashboard,
  overview,
  windowSwitcherNext,
  windowSwitcherPrevious,
  windowSwitcherEnd,
  clipboard,
  screenshotPrepare,
  screenshotTextureReady,
  screenshotDone,
  clientPointerPressed,
  wallpaper,
  openSettings,
  workspaceChanged,
  focusLeft,
  focusRight,
  focusUp,
  focusDown,

  /// larksd captured a full-screen screenshot (Power plus Volume Down).
  screenshotCaptured,

  /// The power button was held: the phone shows its power menu.
  powerMenu,

  /// The display just turned: [LarksShellActionEvent.textureId] holds the
  /// frame shown before, and [LarksShellActionEvent.quarterTurns] the
  /// clockwise quarter turns that stand the new layout as the old one stood.
  rotationStarted,

  /// The power button was pressed twice (Android's camera gesture).
  openCamera,

  /// Guide and B on a controller: the phone shows its game menu.
  gameMenu,

  /// Guide alone on a controller; Steam's in Steam's games.
  gameGuide,

  /// A gesture does what the user picked for it: [LarksShellActionEvent.run]
  /// says what.
  runAction,

  /// An application drags [LarksShellActionEvent.paths].
  filesDragged,

  /// They were let go over the shell, at [LarksShellActionEvent.at].
  filesDropped,

  /// They were let go over a window, or not at all.
  filesDragEnded,
}

class LarksShellActionEvent {
  const LarksShellActionEvent({
    required this.action,
    required this.monitorId,
    required this.requestId,
    required this.textureId,
    required this.workspaceId,
    this.quarterTurns = 0,
    this.backLuma = 0,
    this.run = 0,
    this.paths = const [],
    this.at = Offset.zero,
  });

  final LarksShellAction action;
  final int? monitorId;
  final int requestId;
  final int? textureId;
  final int? workspaceId;
  final int quarterTurns;

  /// [LarksShellAction.rotationStarted]: the frozen frame's border luma,
  /// 0-255, the grey behind the turning layers.
  final int backLuma;

  /// [LarksShellAction.runAction]: EvolutionX's number for what to do
  /// (hardware_keys_action_values).
  final int run;

  final List<String> paths;
  final Offset at;
}

// The bridge and services share these immutable snapshots without remapping.
typedef LarksAudioState = AudioLevelState;
typedef LarksAudioStream = AppAudioStream;
typedef LarksAudioDevice = AudioOutputDevice;
typedef LarksAudioRole = AudioRoleLevel;

class LarksBrightnessState {
  const LarksBrightnessState({
    required this.monitorId,
    required this.level,
    this.completesRead = false,
  });

  final int monitorId;
  final double level;

  /// Whether this update satisfied an explicit state read from Dart.
  ///
  /// Reconciliation reads seed controls but must not present the transient
  /// brightness HUD as though the user changed the hardware level.
  final bool completesRead;
}

class LarksSoftwareDimmingState {
  const LarksSoftwareDimmingState({
    required this.monitorId,
    required this.level,
    required this.supported,
    this.completesRead = false,
  });

  final int monitorId;
  final double level;
  final bool supported;
  final bool completesRead;
}

class LarksTextInputState {
  const LarksTextInputState({
    required this.active,
    required this.inputPanelVisible,
    required this.legacy,
    required this.contentHint,
    required this.contentPurpose,
    this.activationSerial = 0,
    this.textBefore,
    this.textAfter,
    this.selection = false,
    this.textStart = false,
  });

  final bool active;
  final bool inputPanelVisible;
  final bool legacy;
  final int contentHint;
  final int contentPurpose;
  final int activationSerial;

  /// The editor's text just before the cursor (or the selection), and just
  /// after it; null when the editor does not tell.
  final String? textBefore;
  final String? textAfter;

  /// Text is selected.
  final bool selection;

  /// [textBefore] reaches the start of the text.
  final bool textStart;
}

/// Suggestions for the word the software keyboard is typing.
class LarksTextPrediction {
  const LarksTextPrediction({
    required this.serial,
    required this.word,
    required this.correction,
    required this.suggestions,
    required this.languages,
  });

  /// The serial of the request this answers.
  final int serial;
  final String word;

  /// What a space commits instead of [word], when it looks mistyped.
  final String? correction;

  /// Other words, best first; never [word] or [correction].
  final List<String> suggestions;

  /// The languages the suggestions come from, such as `en` and `it`.
  final List<String> languages;
}

class LarksSettingsDocument {
  const LarksSettingsDocument({required this.revision, required this.json});

  final int revision;
  final String json;
}
