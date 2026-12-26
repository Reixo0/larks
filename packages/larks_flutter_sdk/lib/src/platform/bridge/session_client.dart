import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart';

import '../../models/power_button_action.dart';
import '../../models/screen_saver_phase.dart';
import '../../models/suspend_mode.dart';
import '../../models/ui_development.dart';
import '../ui_development_protocol.dart';
import 'context.dart';
import 'control_client.dart' show LarksOutputControlException;

/// What a game's window is held to: [percent] of the screen's resolution and
/// [fps] frames per second, 0 for any. Window 0 is a Steam game that is running
/// or about to, whose resolution all X11 apps share.
typedef GameWindowLimit = ({int window, int percent, int fps});

final class BridgeSessionClient {
  BridgeSessionClient(this._context);

  final BridgeContext _context;
  static const String _hapticsChannel = 'larks/haptics';
  static const String _idlePolicyChannel = 'larks/idle_policy';
  static const String _displayPowerChannel = 'larks/display_power';
  static const String _gameLimitsChannel = 'larks/game_limits';
  static const String _windowFramesChannel = 'larks/window_frames';
  static const String _systemCommandChannel = 'larks/system_command';
  static const String ambientDisplayChannel = 'larks/ambient_display';
  static const int _ambientEnter = 1;
  static const int _ambientLeave = 2;
  static const int _ambientEnterPulse = 3;
  static const int _ambientScreenOff = 4;
  static const int _ambientScreenOn = 5;
  static const int _saverEnter = 6;
  static const int _saverLeave = 7;
  static const int _saverDrop = 8;
  static const int _ambientEnterLive = 9;
  static const int _ambientReady = 1;
  static const int _ambientPulse = 2;
  static final Uint8List _hapticPrewarmPayload = Uint8List.fromList(const <int>[
    0,
  ]);
  static final Uint8List _hapticTapPayload = Uint8List.fromList(const <int>[1]);
  static final ByteData _hapticPrewarmData = ByteData.sublistView(
    _hapticPrewarmPayload,
  );
  static final ByteData _hapticTapData = ByteData.sublistView(
    _hapticTapPayload,
  );
  static const int _launchApplicationCommand = 0;
  static const int _launchDesktopApplicationCommand = 1;
  static const int _takeScreenshotCommand = 2;
  static const int _logoutCommand = 3;
  static const int _screenshotPreparedCommand = 4;
  static const int _cancelScreenshotCommand = 5;
  static const int _systemCommandHeaderBytes = 1 + 8 + 4;
  static const int _maxSystemCommandBytes = 64 * 1024;
  static const int _maxSystemCommandArguments = 64;
  static const int _maxSystemCommandArgumentBytes = 4096;
  final StreamController<LarksUiDevelopmentState> _uiDevelopmentStates =
      StreamController<LarksUiDevelopmentState>.broadcast(sync: true);
  final StreamController<bool> _ambientDisplay =
      StreamController<bool>.broadcast(sync: true);

  /// Whether the screen saver covers the phone, and whether it last left with
  /// the screen already dark.
  final ValueNotifier<ScreenSaverPhase> screenSaver = ValueNotifier(
    ScreenSaverPhase.gone,
  );
  final StreamController<bool> _screenPowerOff =
      StreamController<bool>.broadcast(sync: true);
  final LarksUiDevelopmentProtocol _uiDevelopmentProtocol =
      LarksUiDevelopmentProtocol();

  /// Configures the compositor-owned lock, DPMS, and suspend idle policy.
  void setIdlePolicy({
    required PowerButtonAction powerButtonAction,
    required bool lockEnabled,
    required Duration lockTimeout,
    required bool dpmsEnabled,
    required Duration dpmsTimeout,
    required bool suspendEnabled,
    required Duration suspendTimeout,
    required SuspendMode suspendMode,
    Duration? lockAfterScreenOff,
  }) {
    final lockMilliseconds = lockTimeout.inMilliseconds;
    final dpmsMilliseconds = dpmsTimeout.inMilliseconds;
    final suspendMilliseconds = suspendTimeout.inMilliseconds;
    if (lockMilliseconds <= 0 ||
        dpmsMilliseconds <= 0 ||
        suspendMilliseconds <= 0 ||
        lockMilliseconds > suspendMilliseconds ||
        dpmsMilliseconds > suspendMilliseconds) {
      return;
    }
    final screenOffMilliseconds = lockAfterScreenOff?.inMilliseconds ?? 0;
    if (screenOffMilliseconds < 0 || screenOffMilliseconds > 0xffffffff) {
      return;
    }
    final flags =
        (lockEnabled ? 1 : 0) |
        (dpmsEnabled ? 2 : 0) |
        (suspendEnabled ? 4 : 0) |
        (lockAfterScreenOff != null ? 8 : 0);
    final data = ByteData(32)
      ..setUint8(0, 4)
      ..setUint8(1, flags)
      ..setUint8(2, suspendMode.wireValue)
      ..setUint8(3, powerButtonAction.wireValue)
      ..setUint32(4, screenOffMilliseconds, Endian.little)
      ..setUint64(8, lockMilliseconds, Endian.little)
      ..setUint64(16, dpmsMilliseconds, Endian.little)
      ..setUint64(24, suspendMilliseconds, Endian.little);
    _context.platform
        .send(_idlePolicyChannel, data)
        ?.catchError((Object _) => null);
  }

  /// Turns the screen off as the power button does: beside a monitor, the
  /// phone's panel alone. The next physical input wakes it.
  void requestDpmsOff() => _sendDisplayPower(1);

  /// Lights the dark outputs as an input would; the idle timeout starts
  /// again.
  void requestDisplayOn() => _sendDisplayPower(2);

  /// Keeps the screen from timing out, until it is let go again. The power
  /// button still turns it off.
  void holdDisplayOn(bool hold) => _sendDisplayPower(hold ? 3 : 4);

  /// Tells Larks which windows are games, and what each is held to. The list
  /// replaces the one before.
  void setGameLimits(List<GameWindowLimit> limits) {
    const entry = 11;
    final data = ByteData(limits.length * entry);
    for (final (index, limit) in limits.indexed) {
      data
        ..setUint64(index * entry, limit.window, Endian.little)
        ..setUint8(index * entry + 8, limit.percent)
        ..setUint16(index * entry + 9, limit.fps, Endian.little);
    }
    _context.platform
        .send(_gameLimitsChannel, data)
        ?.catchError((Object _) => null);
  }

  /// How many frames the window has drawn since it was first asked about, and
  /// the milliseconds between those that are new since the last time; null when that is not known. Larks counts while it is asked every few
  /// seconds.
  Future<({int frames, List<double> gaps})?> windowFrames(
    int windowObjectId,
  ) async {
    final data = ByteData(8)..setUint64(0, windowObjectId, Endian.little);
    try {
      final answer = await _context.platform.send(_windowFramesChannel, data);
      if (answer == null || answer.lengthInBytes < 8) return null;
      return (
        frames: answer.getUint64(0, Endian.little),
        gaps: [
          for (var at = 8; at + 1 < answer.lengthInBytes; at += 2)
            answer.getUint16(at, Endian.little) / 10,
        ],
      );
    } on Object {
      return null;
    }
  }

  void _sendDisplayPower(int command) {
    final data = ByteData(1)..setUint8(0, command);
    _context.platform
        .send(_displayPowerChannel, data)
        ?.catchError((Object _) => null);
  }

  /// True when the panel is about to keep only the always-on picture lit,
  /// false when it lights up again.
  Stream<bool> get ambientDisplay => _ambientDisplay.stream;

  /// The last of [ambientDisplay], for a lock screen that starts after it.
  bool get ambientDisplayActive => _ambientDisplayActive;
  bool _ambientDisplayActive = false;

  /// Whether the picture last entered is a notification's pulse.
  bool get ambientDisplayPulse => _ambientDisplayPulse;
  bool _ambientDisplayPulse = false;

  /// When the picture last entered with the charging animation to play first;
  /// null when it entered still, or left.
  DateTime? get ambientDisplayLiveSince => _ambientDisplayLiveSince;
  DateTime? _ambientDisplayLiveSince;

  /// True when the screen is playing its non-AOD screen-off animation to black;
  /// false when the panel wakes and should play the screen-on reveal.
  Stream<bool> get screenPowerOff => _screenPowerOff.stream;

  bool get screenPowerOffActive => _screenPowerOffActive;
  bool _screenPowerOffActive = false;

  /// Optional frozen-screen external texture id supplied by larksd for
  /// GPU-cheap CRT/Scale screen-off animations.
  int? get screenPowerOffTextureId => _screenPowerOffTextureId;
  int? _screenPowerOffTextureId;

  Future<ByteData?> handleAmbientDisplay(ByteData? data) async {
    if (data == null || data.lengthInBytes < 1 || _ambientDisplay.isClosed) {
      return null;
    }
    switch (data.getUint8(0)) {
      case _ambientEnter || _ambientEnterPulse || _ambientEnterLive:
        if (data.lengthInBytes != 1) return null;
        _ambientDisplayActive = true;
        _ambientDisplayLiveSince = data.getUint8(0) == _ambientEnterLive
            ? DateTime.now()
            : null;
        _ambientDisplayPulse = data.getUint8(0) == _ambientEnterPulse;
        _ambientDisplay.add(true);
      case _ambientLeave:
        if (data.lengthInBytes != 1) return null;
        _ambientDisplayActive = false;
        _ambientDisplayPulse = false;
        _ambientDisplayLiveSince = null;
        _ambientDisplay.add(false);
      case _saverEnter:
        screenSaver.value = ScreenSaverPhase.shown;
      case _saverLeave:
        screenSaver.value = ScreenSaverPhase.leaving;
      case _saverDrop:
        screenSaver.value = ScreenSaverPhase.gone;
      case _ambientScreenOff:
        _screenPowerOffActive = true;
        _screenPowerOffTextureId = data.lengthInBytes >= 9
            ? data.getInt64(1, Endian.little)
            : null;
        if (!_screenPowerOff.isClosed) _screenPowerOff.add(true);
      case _ambientScreenOn:
        _screenPowerOffActive = false;
        _screenPowerOffTextureId = null;
        if (!_screenPowerOff.isClosed) _screenPowerOff.add(false);
    }
    return null;
  }

  /// The always-on picture is on screen: larksd may turn the output off.
  void ambientDisplayReady() {
    final data = ByteData(1)..setUint8(0, _ambientReady);
    _context.platform
        .send(ambientDisplayChannel, data)
        ?.catchError((Object _) => null);
  }

  /// A notification came while the screen is dark: light the always-on
  /// picture for a few seconds.
  void requestAmbientPulse() {
    final data = ByteData(1)..setUint8(0, _ambientPulse);
    _context.platform
        .send(ambientDisplayChannel, data)
        ?.catchError((Object _) => null);
  }

  int queryUiDevelopmentState() {
    return _sendUiDevelopmentCommand(LarksUiDevelopmentCommand.query);
  }

  int enableLiveUiDevelopment() {
    return _sendUiDevelopmentCommand(
      LarksUiDevelopmentCommand.enableLiveDevelopment,
    );
  }

  int disableLiveUiDevelopment() {
    return _sendUiDevelopmentCommand(
      LarksUiDevelopmentCommand.disableLiveDevelopment,
    );
  }

  int setUiDevelopmentWorkspace(String workspace) {
    return _sendUiDevelopmentCommand(
      LarksUiDevelopmentCommand.setWorkspace,
      workspace: workspace,
    );
  }

  int hotReloadUi() {
    return _sendUiDevelopmentCommand(LarksUiDevelopmentCommand.hotReload);
  }

  int hotRestartUi() {
    return _sendUiDevelopmentCommand(LarksUiDevelopmentCommand.hotRestart);
  }

  int buildAndActivateOptimizedUi() {
    return _sendUiDevelopmentCommand(
      LarksUiDevelopmentCommand.buildAndActivateOptimized,
    );
  }

  int restoreOfficialUi() {
    return _sendUiDevelopmentCommand(LarksUiDevelopmentCommand.restoreOfficial);
  }

  int revertLastWorkingUi() {
    return _sendUiDevelopmentCommand(
      LarksUiDevelopmentCommand.revertLastWorking,
    );
  }

  int setUiDevelopmentAutoReload(bool enabled) {
    return _sendUiDevelopmentCommand(
      LarksUiDevelopmentCommand.setAutoReload,
      autoReload: enabled,
    );
  }

  int _sendUiDevelopmentCommand(
    LarksUiDevelopmentCommand command, {
    String workspace = '',
    bool autoReload = false,
  }) {
    if (!_context.useControlSocket) {
      return _sendUiDevelopmentCommandToPlatform(
        command,
        workspace: workspace,
        autoReload: autoReload,
      );
    }
    final requestId = _context.platform.nextRequestId();
    final method = switch (command) {
      LarksUiDevelopmentCommand.query => 'ui.get',
      LarksUiDevelopmentCommand.enableLiveDevelopment => 'ui.live.enable',
      LarksUiDevelopmentCommand.disableLiveDevelopment => 'ui.live.disable',
      LarksUiDevelopmentCommand.setWorkspace => 'ui.workspace.set',
      LarksUiDevelopmentCommand.hotReload => 'ui.reload',
      LarksUiDevelopmentCommand.hotRestart => 'ui.restart',
      LarksUiDevelopmentCommand.buildAndActivateOptimized => 'ui.build',
      LarksUiDevelopmentCommand.restoreOfficial => 'ui.restore',
      LarksUiDevelopmentCommand.revertLastWorking => 'ui.revert',
      LarksUiDevelopmentCommand.setAutoReload => 'ui.auto_reload.set',
    };
    if (command == LarksUiDevelopmentCommand.setWorkspace &&
        (workspace.isEmpty || workspace.contains('\u0000'))) {
      return 0;
    }
    unawaited(
      _context.control
          .request(
            method,
            requestId: requestId,
            parameters: switch (command) {
              LarksUiDevelopmentCommand.setWorkspace => <String, Object>{
                'path': workspace,
              },
              LarksUiDevelopmentCommand.setAutoReload => <String, Object>{
                'enabled': autoReload,
              },
              _ => null,
            },
          )
          .then((result) {
            final state = LarksUiDevelopmentState.fromJson(result);
            if (!_uiDevelopmentStates.isClosed) {
              _uiDevelopmentStates.add(state);
            }
          })
          .catchError((Object _) {}),
    );
    return requestId;
  }

  int _sendUiDevelopmentCommandToPlatform(
    LarksUiDevelopmentCommand command, {
    required String workspace,
    required bool autoReload,
  }) {
    final requestId = _context.platform.nextRequestId();
    final bytes = _uiDevelopmentProtocol.encodeCommand(
      command: command,
      requestId: requestId,
      workspace: workspace,
      autoReload: autoReload,
    );
    if (bytes == null) return 0;
    _context.platform
        .send(larksUiDevelopmentControlChannel, ByteData.sublistView(bytes))
        ?.catchError((Object _) => null);
    return requestId;
  }

  bool launchApplication(List<String> argv, {int? launchRequestId}) {
    if (argv.isEmpty) {
      return false;
    }
    return _sendSystemCommand(
      _launchApplicationCommand,
      argv: argv,
      requestId: launchRequestId,
    );
  }

  bool launchDesktopApplication(
    String desktopFileId,
    List<String> argv, {
    int? launchRequestId,
  }) {
    if (desktopFileId.isEmpty ||
        !desktopFileId.endsWith('.desktop') ||
        desktopFileId.contains('/') ||
        desktopFileId.contains('\u0000') ||
        argv.isEmpty) {
      return false;
    }
    return _sendSystemCommand(
      _launchDesktopApplicationCommand,
      argv: <String>[desktopFileId, ...argv],
      requestId: launchRequestId,
    );
  }

  bool takeScreenshot() => _sendSystemCommand(_takeScreenshotCommand);

  bool screenshotPrepared(int requestId) =>
      _sendSystemCommand(_screenshotPreparedCommand, requestId: requestId);

  bool finishScreenshotRegion(int requestId, Rect region) {
    if (requestId <= 0 ||
        region.isEmpty ||
        !region.left.isFinite ||
        !region.top.isFinite ||
        !region.width.isFinite ||
        !region.height.isFinite ||
        region.left < 0 ||
        region.top < 0) {
      return false;
    }
    return _sendSystemCommand(
      _takeScreenshotCommand,
      requestId: requestId,
      argv: <String>[
        region.left.toStringAsFixed(6),
        region.top.toStringAsFixed(6),
        region.width.toStringAsFixed(6),
        region.height.toStringAsFixed(6),
      ],
    );
  }

  bool cancelScreenshot(int requestId) =>
      _sendSystemCommand(_cancelScreenshotCommand, requestId: requestId);

  /// Asks the native compositor to end this graphical session cleanly.
  ///
  /// This is deliberately not a process launch: larksd terminates its own
  /// Wayland loop and executes the normal runtime/compositor teardown path.
  bool requestLogout() => _sendSystemCommand(_logoutCommand);

  /// Publishes the shell's fully resolved accent to larksd. Standalone
  /// Larks clients deliberately cannot author compositor theme state.
  void publishThemeAccent(int argb) {
    if (_context.useControlSocket) {
      return;
    }
    final bytes = _context.codec.encodeThemeAccent(argb);
    if (bytes != null) {
      _context.sendWire(bytes);
    }
  }

  /// Read mapped desktop-background metadata without starting the shell scene.

  Future<Map<String, Object?>> getWallpaperStatus() =>
      _context.control.request('wallpaper.status');

  Future<void> openWallpaperSelector() async {
    try {
      await _context.control.request('shell.wallpaper.open');
    } on LarksOutputControlException catch (error) {
      throw StateError(error.message);
    }
  }

  bool _sendSystemCommand(
    int command, {
    List<String> argv = const <String>[],
    int? requestId,
  }) {
    if (argv.length > _maxSystemCommandArguments ||
        (requestId != null && requestId <= 0)) {
      return false;
    }

    final encodedArguments = <List<int>>[];
    var size = _systemCommandHeaderBytes;
    for (final argument in argv) {
      final encoded = utf8.encode(argument);
      if (encoded.isEmpty ||
          encoded.length > _maxSystemCommandArgumentBytes ||
          encoded.contains(0)) {
        return false;
      }
      size += 4 + encoded.length;
      if (size > _maxSystemCommandBytes) {
        return false;
      }
      encodedArguments.add(encoded);
    }

    final data = ByteData(size)
      ..setUint8(0, command)
      ..setUint64(1, requestId ?? 0, Endian.little)
      ..setUint32(9, encodedArguments.length, Endian.little);
    var offset = _systemCommandHeaderBytes;
    final bytes = data.buffer.asUint8List();
    for (final argument in encodedArguments) {
      data.setUint32(offset, argument.length, Endian.little);
      offset += 4;
      bytes.setRange(offset, offset + argument.length, argument);
      offset += argument.length;
    }

    _context.platform
        .send(_systemCommandChannel, data)
        ?.catchError((Object _) => null);
    return true;
  }

  void prewarmHaptics() {
    _context.platform.send(_hapticsChannel, _hapticPrewarmData);
  }

  void sendHapticTap() {
    _context.platform.send(_hapticsChannel, _hapticTapData);
  }

  void sendHaptic(int code) {
    _context.platform.send(
      _hapticsChannel,
      ByteData.sublistView(Uint8List.fromList([code])),
    );
  }

  Stream<LarksUiDevelopmentState> get uiDevelopmentStates =>
      _uiDevelopmentStates.stream;

  Future<ByteData?> handleDevelopmentState(ByteData? data) async {
    final state = _uiDevelopmentProtocol.decodeState(data);
    if (state != null && !_uiDevelopmentStates.isClosed) {
      _uiDevelopmentStates.add(state);
    }
    return null;
  }

  void dispose() {
    unawaited(_uiDevelopmentStates.close());
    unawaited(_ambientDisplay.close());
    unawaited(_screenPowerOff.close());
  }
}
