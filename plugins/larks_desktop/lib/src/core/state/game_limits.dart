import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/platform.dart' show GameWindowLimit;

import 'game_session.dart';
import 'kept_resolution.dart';
import 'reference_shell_controller.dart';
import 'steam_runs.dart';

/// Steam's running games and the resolution each started with.
final steamRunsProvider = NotifierProvider<SteamRunsWatch, SteamRuns>(
  SteamRunsWatch.new,
);

class SteamRunsWatch extends Notifier<SteamRuns> {
  static const _again = Duration(seconds: 30);

  late File _log;
  StreamSubscription<FileSystemEvent>? _changes;
  Timer? _later;
  int _read = 0;
  String _rest = '';

  @override
  SteamRuns build() {
    ref.onDispose(() {
      _later?.cancel();
      unawaited(_changes?.cancel());
    });
    final home = Platform.environment['HOME'] ?? '';
    _log = File('$home/.local/share/Steam/logs/gameprocess_log.txt');
    // What it holds already is over: no game outlives the shell.
    _read = _length();
    _follow();
    return const SteamRuns();
  }

  int _length() {
    try {
      return _log.lengthSync();
    } on FileSystemException {
      return 0;
    }
  }

  /// Steam may not be there yet, and starts the file over once it is long.
  void _follow() {
    _changes = null;
    if (!_log.existsSync()) {
      _later = Timer(_again, _follow);
      return;
    }
    try {
      _changes = _log.watch().listen(
        (event) => event is FileSystemModifyEvent ? _news() : _lost(),
        onError: (Object _) => _lost(),
        onDone: _lost,
      );
      _news();
    } on FileSystemException {
      _later = Timer(_again, _follow);
    }
  }

  void _lost() {
    if (_changes == null) return;
    unawaited(_changes?.cancel());
    _changes = null;
    _later = Timer(const Duration(seconds: 1), _follow);
  }

  void _news() {
    final length = _length();
    if (length < _read) {
      _read = 0;
      _rest = '';
    }
    if (length == _read) return;
    final String text;
    try {
      final file = _log.openSync();
      try {
        file.setPositionSync(_read);
        text = utf8.decode(file.readSync(length - _read), allowMalformed: true);
      } finally {
        file.closeSync();
      }
    } on FileSystemException {
      return;
    }
    _read = length;
    final lines = '$_rest$text'.split('\n');
    _rest = lines.removeLast();
    // From within the first look the state is not there yet.
    scheduleMicrotask(() {
      if (!ref.mounted) return;
      final before = state.games;
      state = state.after(
        lines,
        (id) => ref.read(gameLibraryProvider).profile(id).graphics.resolution,
      );
      for (final MapEntry(key: id, value: percent) in state.games.entries) {
        if (!before.containsKey(id)) _starts(id, percent);
      }
    });
  }

  /// Steam tells a few seconds before the game itself reads its settings.
  void _starts(String id, int percent) {
    final screen = PlatformDispatcher.instance.views.firstOrNull?.physicalSize;
    if (screen == null || screen.isEmpty) return;
    clearKeptResolution(
      Directory('${_log.parent.parent.path}/steamapps/compatdata'),
      id.substring('steam_app_'.length),
      screen: (screen.longestSide.round(), screen.shortestSide.round()),
      percent: percent,
      resolutions: GameGraphics.resolutions,
    );
  }
}

/// The resolution each game's window came up with, by its object, for games
/// that draw at the one they start with. What is chosen later waits until the
/// game starts again.
final gameStartedResolutionsProvider =
    NotifierProvider<GameStartedResolutions, Map<int, int>>(
      GameStartedResolutions.new,
    );

class GameStartedResolutions extends Notifier<Map<int, int>> {
  @override
  Map<int, int> build() {
    final first = ref.read(gameInFrontProvider);
    ref.listen(gameInFrontProvider, (_, game) {
      if (_new(game, state)) {
        state = {...state, game!.windowObjectId: _of(game)};
      }
    });
    return {if (_new(first, const {})) first!.windowObjectId: _of(first)};
  }

  bool _new(Game? game, Map<int, int> known) =>
      game != null &&
      game.keepsStartedResolution &&
      !known.containsKey(game.windowObjectId);

  int _of(Game game) =>
      ref.read(steamRunsProvider).games[game.id] ??
      ref.read(gameLibraryProvider).profile(game.id).graphics.resolution;
}

/// What Larks holds the open games to.
final gameWindowLimitsProvider = Provider<List<GameWindowLimit>>((ref) {
  // As text: the shell's state changes far more often than its windows.
  ref.watch(
    referenceShellProvider.select(
      (s) => s.windows.map((w) => '${w.objectId} ${w.appId}').join('\n'),
    ),
  );
  final library = ref.watch(gameLibraryProvider);
  final started = ref.watch(gameStartedResolutionsProvider);
  final runs = ref.watch(steamRunsProvider).games;
  var steam = runs.values.fold(100, math.min);
  final limits = <GameWindowLimit>[];
  for (final window in ref.read(referenceShellProvider).windows) {
    final game = ref.watch(
      gameOfWindowProvider((window.objectId, window.appId)),
    );
    if (game == null || isSteamItself(game.id)) continue;
    final graphics = library.profile(game.id).graphics;
    if (game.kind == GameKind.steam && !runs.containsKey(game.id)) {
      steam = math.min(steam, started[game.windowObjectId] ?? 100);
    }
    limits.add((
      window: game.windowObjectId,
      // LarksDroid holds Android's games itself.
      percent: game.kind == GameKind.linux ? graphics.resolution : 100,
      fps: game.kind == GameKind.android ? 0 : graphics.fps,
    ));
  }
  return [if (steam < 100) (window: 0, percent: steam, fps: 0), ...limits];
});
