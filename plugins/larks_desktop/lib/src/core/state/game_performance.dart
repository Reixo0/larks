import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'game_session.dart';
import 'game_stats_math.dart';

export 'game_power.dart';

const _socket = '/run/nx809j-game/control.sock';

/// The custom profile of Phone Settings, for a game that has none yet.
GameLimits readStartingLimits() {
  final home = Platform.environment['HOME'];
  try {
    return GameLimits.fromSettings(
      File('$home/.config/larks/gaming.json').readAsStringSync(),
    );
  } on FileSystemException {
    return const GameLimits();
  }
}

/// What this device lets a game set; empty where nothing is there to ask.
final gamePowerPartsProvider = FutureProvider.autoDispose<GamePowerParts>((
  ref,
) async {
  Socket? socket;
  try {
    socket = await _connect();
    socket.write('{"query": true}\n');
    final line = await socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(seconds: 5));
    return GamePowerParts.parse(line);
  } on Object {
    return const GamePowerParts();
  } finally {
    socket?.destroy();
  }
});

/// How much of the time the GPU works, for all apps together. Only the service
/// may see them all; asked over a connection of its own, which holds nothing.
class GpuLoadWatch {
  Socket? _link;
  StreamIterator<String>? _answers;
  GpuTime? _last;
  bool _gone = false;

  /// 0 to 1 since the last time; null the first, or when nothing answers.
  Future<double?> look() async {
    try {
      final link = _link ??= await _connect();
      if (_gone) {
        link.destroy();
        return null;
      }
      final answers = _answers ??= StreamIterator(
        link
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter()),
      );
      link.write('{"gpu": true}\n');
      if (!await answers.moveNext().timeout(const Duration(seconds: 2))) {
        drop();
        return null;
      }
      final now = gpuTime(answers.current);
      final load = gpuLoad(_last, now);
      _last = now;
      return load;
    } on Object {
      drop();
      return null;
    }
  }

  /// Closes the idle socket without marking this watcher permanently closed.
  void drop() {
    _link?.destroy();
    _link = null;
    _answers = null;
    _last = null;
  }

  void close() {
    _gone = true;
    drop();
  }
}

Future<Socket> _connect() => Socket.connect(
  InternetAddress(_socket, type: InternetAddressType.unix),
  0,
  timeout: const Duration(seconds: 2),
);

/// What the game in front asks for, as `nx809j-game-ctl` takes it.
final _requestProvider = Provider<({String line, bool cooling})?>((ref) {
  final profile = ref.watch(gameProfileProvider);
  if (profile == null) return null;
  final line = gamePowerRequest(
    profile.performance,
    profile.limits ?? const GameLimits(),
  );
  return line == null
      ? null
      : (line: line, cooling: profile.performance.holdsCooling);
});

/// How bright the lights are in the game in front, of what they are set to.
final gameLightsProvider = Provider<double>((ref) {
  final profile = ref.watch(gameProfileProvider);
  return profile?.performance == GamePerformance.custom
      ? profile?.limits?.lights ?? 1
      : 1;
});

/// Holds the performance profile of the game in front, over a connection:
/// when it closes, or the shell dies, the phone goes back as it was. The
/// state is whether the game has the fan and pump.
final gamePerformanceProvider = NotifierProvider<GamePerformanceLink, bool>(
  GamePerformanceLink.new,
);

class GamePerformanceLink extends Notifier<bool> {
  /// A look at recents or the lock screen does not stop the pump.
  static const _linger = Duration(seconds: 3);
  static const _longestWait = Duration(minutes: 1);

  Socket? _link;
  ({String line, bool cooling})? _wanted;
  Timer? _later;
  Duration _wait = const Duration(seconds: 2);
  bool _connecting = false;
  bool _gone = false;

  @override
  bool build() {
    _gone = false;
    ref.onDispose(() {
      _gone = true;
      _later?.cancel();
      _link?.destroy();
      _link = null;
    });
    ref.listen(_requestProvider, (_, wanted) => _follow(wanted));
    final now = ref.read(_requestProvider);
    if (now != null) scheduleMicrotask(() => _follow(now));
    return false;
  }

  void _follow(({String line, bool cooling})? wanted) {
    if (_gone) return;
    _wanted = wanted;
    _later?.cancel();
    if (wanted == null) {
      // Balanced was chosen, or the game is out of sight.
      if (ref.read(gameProfileProvider) != null) {
        _letGo();
      } else {
        _later = Timer(_linger, _letGo);
      }
    } else {
      _wait = const Duration(seconds: 2);
      _ask();
    }
  }

  void _letGo() {
    _link?.destroy();
    _link = null;
    state = false;
  }

  void _ask() {
    final wanted = _wanted;
    if (wanted == null) return;
    final link = _link;
    if (link == null) {
      unawaited(_open());
      return;
    }
    try {
      link.write('${wanted.line}\n');
      state = wanted.cooling;
    } on Object {
      _lost(link);
    }
  }

  Future<void> _open() async {
    if (_connecting) return;
    _connecting = true;
    Socket? link;
    try {
      link = await _connect();
    } on Object {
      link = null;
    }
    _connecting = false;
    if (_gone || _wanted == null) {
      link?.destroy();
      return;
    }
    if (link == null) {
      _again();
      return;
    }
    _link = link;
    final open = link;
    // A write that fails ends here too.
    unawaited(open.done.then<void>((_) {}, onError: (Object _) {}));
    open
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (answer) {
            if (answer.contains('"error"')) {
              debugPrint('Game performance: $answer');
            }
          },
          onError: (Object _) => _lost(open),
          onDone: () => _lost(open),
          cancelOnError: true,
        );
    _ask();
  }

  void _lost(Socket link) {
    link.destroy();
    if (_gone || !identical(link, _link)) return;
    _link = null;
    state = false;
    if (_wanted != null) _again();
  }

  /// Less and less often: another device may have nothing there.
  void _again() {
    _later?.cancel();
    _later = Timer(_wait, _ask);
    final next = _wait * 2;
    _wait = next > _longestWait ? _longestWait : next;
  }
}
