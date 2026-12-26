import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../core/state/game_pad_touches.dart' show PadTouches;
import '../../core/state/game_session.dart';
import '../../core/state/reference_shell_controller.dart';

/// The game whose on-screen controller is plugged in. It stays so while the
/// owner looks at recents or another app: many games never look for a
/// controller again once theirs is gone.
final gamePadLinkProvider = NotifierProvider<GamePadLinkHolder, GamePadLink?>(
  GamePadLinkHolder.new,
);

/// Whether a controller is connected, as `nx809j-gamepad` tells the link of
/// a game that has an on-screen one.
final controllerConnectedProvider = NotifierProvider<ControllerConnected, bool>(
  ControllerConnected.new,
);

class ControllerConnected extends Notifier<bool> {
  @override
  bool build() => false;

  // ignore: use_setters_to_change_properties
  void tell(bool connected) => state = connected;
}

/// The on-screen controller of a game as it is now, beside a controller that
/// may be connected.
final gamePadNowProvider = Provider.autoDispose.family<GamePad, String>(
  (ref, game) => ref
      .watch(gameLibraryProvider.select((library) => library.pad(game)))
      .beside(connected: ref.watch(controllerConnectedProvider)),
);

class GamePadLinkHolder extends Notifier<GamePadLink?> {
  GamePadLink? _link;
  Game? _game;

  @override
  GamePadLink? build() {
    ref.onDispose(() => _link?.close());
    ref.listen(gameInFrontProvider, (_, _) => _follow());
    ref.listen(gameLibraryProvider, (_, _) => _follow());
    ref.listen(controllerConnectedProvider, (_, _) => _follow());
    ref.listen(
      referenceShellProvider.select(
        (s) => s.windows.map((w) => w.objectId).join(' '),
      ),
      (_, _) => _follow(),
    );
    return _pick();
  }

  void _follow() {
    final next = _pick();
    if (!identical(next, state)) state = next;
  }

  GamePadLink? _pick() {
    final library = ref.read(gameLibraryProvider);
    final front = ref.read(gameInFrontProvider);
    final game =
        front ??
        (ref
                .read(referenceShellProvider)
                .windows
                .any((w) => w.objectId == _game?.windowObjectId)
            ? _game
            : null);
    final pad = game == null ? null : library.pad(game.id);
    if (pad == null || !pad.used) {
      final link = _link;
      _link = null;
      _game = null;
      if (link != null) {
        link.close();
        ref.read(controllerConnectedProvider.notifier).tell(false);
      }
      return null;
    }
    if (game!.windowObjectId != _game?.windowObjectId) {
      _link?.areas.value = true;
    }
    _game = game;
    final link = _link ??= GamePadLink(
      onController: ref.read(controllerConnectedProvider.notifier).tell,
    )..open();
    link
      ..window = game.windowObjectId
      ..request = pad
          .beside(connected: ref.read(controllerConnectedProvider))
          .request
      ..vibrate = pad.vibrate;
    return link;
  }
}

/// The socket `nx809j-gamepad` looks for: while it is there, the shoulder
/// triggers and one more controller do what the lines sent here say.
class GamePadLink {
  GamePadLink({required this.onController});

  /// A controller was connected, or the last one left.
  final void Function(bool connected) onController;

  ServerSocket? _server;
  final _clients = <Socket>[];
  File? _path;
  bool _closed = false;
  String _line = PadTouches.rest;
  Map<String, Object?> _asked = const {};
  List<List<List<double>>> _touch = noTouch;
  String _request = '';

  /// Whether the sticks' areas are on; the switch among the controls turns
  /// them off for as long as the game is played.
  final areas = ValueNotifier(true);

  /// The window of the game it belongs to.
  int? window;

  /// Whether the shoulder triggers are felt.
  bool vibrate = true;

  static const noTouch = <List<List<double>>>[[], []];

  /// What the game's layout wants.
  set request(Map<String, Object?> asked) {
    _asked = asked;
    _ask();
  }

  /// Where the triggers touch the screen now, as [triggerTouches] says.
  set touch(List<List<List<double>>> touch) {
    _touch = touch;
    _ask();
  }

  void _ask() {
    final request = jsonEncode({..._asked, 'touch': _touch});
    if (request == _request) return;
    _request = request;
    _tell(request);
  }

  /// What is pressed now.
  void send(String line) {
    if (line == _line) return;
    _line = line;
    _tell(line);
  }

  void _tell(String line) {
    for (final client in _clients) {
      client.write('$line\n');
    }
  }

  Future<void> open() async {
    final runtime = Platform.environment['XDG_RUNTIME_DIR'];
    if (runtime == null) return;
    try {
      final path = File('$runtime/nx809j/game-pad.sock');
      path.parent.createSync(recursive: true);
      // Left behind by a shell that was killed.
      if (FileSystemEntity.typeSync(path.path) !=
          FileSystemEntityType.notFound) {
        path.deleteSync();
      }
      final server = await ServerSocket.bind(
        InternetAddress(path.path, type: InternetAddressType.unix),
        0,
      );
      if (_closed) {
        await server.close();
        return;
      }
      _path = path;
      _server = server;
      server.listen(_greet, onError: (Object _) {});
    } on IOException {
      // The game goes without.
    }
  }

  void _greet(Socket client) {
    if (_closed) {
      client.destroy();
      return;
    }
    void gone() => _clients.remove(client);
    // Only once it told of a controller: a game that saw an on-screen one
    // come and go may not look for another.
    void answer(bool connected) {
      onController(connected);
      if (_closed || _clients.contains(client)) return;
      _clients.add(client);
      client.write('$_request\n$_line\n');
    }

    // A letter for each thing it says.
    void told(List<int> letters) {
      if (_closed) return;
      for (final letter in letters) {
        switch (String.fromCharCode(letter)) {
          case 't':
            // A shoulder trigger is pressed.
            if (vibrate) Haptic.tick.play();
          case 'C':
            answer(true);
          case 'c':
            answer(false);
        }
      }
    }

    client.listen(told, onError: (Object _) => gone(), onDone: gone);
    // A write to a service that was restarted.
    unawaited(client.done.then((_) => gone(), onError: (Object _) => gone()));
  }

  void close() {
    if (_closed) return;
    _closed = true;
    for (final client in [..._clients]) {
      client.destroy();
    }
    _clients.clear();
    // Only its own: the next one may be there already.
    if (_server != null) {
      try {
        _path?.deleteSync();
      } on FileSystemException {
        // The server took it along.
      }
    }
    unawaited(_server?.close());
  }
}
