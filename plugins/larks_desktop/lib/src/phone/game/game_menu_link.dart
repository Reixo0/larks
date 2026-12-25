import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// What a controller does in the game menu.
enum GameMenuKey { up, down, left, right, accept, back }

/// The socket the controller service (`nx809j-gamepad`) looks for: while it
/// is there, controllers move through the menu and the game gets nothing.
class GameMenuLink {
  GameMenuLink(this.onKey);

  final void Function(GameMenuKey key) onKey;

  ServerSocket? _server;
  final _clients = <Socket>[];
  File? _path;
  bool _closed = false;

  Future<void> open() async {
    final runtime = Platform.environment['XDG_RUNTIME_DIR'];
    if (runtime == null) return;
    try {
      final path = File('$runtime/nx809j/game-menu.sock');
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
      server.listen(_follow, onError: (Object _) {});
    } on IOException {
      // Touch and the keyboard still work the menu.
    }
  }

  void _follow(Socket client) {
    _clients.add(client);
    client
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) {
            for (final key in GameMenuKey.values) {
              if (key.name == line && !_closed) onKey(key);
            }
          },
          onError: (Object _) {},
          cancelOnError: true,
        );
  }

  void close() {
    if (_closed) return;
    _closed = true;
    for (final client in _clients) {
      client.destroy();
    }
    unawaited(_server?.close());
    try {
      _path?.deleteSync();
    } on FileSystemException {
      // The server took it along.
    }
  }
}
