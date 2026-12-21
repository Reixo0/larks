import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One shortcut an Android app publishes (ShortcutInfo).
class AndroidShortcut {
  const AndroidShortcut({
    required this.id,
    required this.label,
    this.longLabel = '',
    this.icon,
  });

  final String id;
  final String label;

  /// The label where it fits, or empty.
  final String longLabel;

  /// PNG; the same bytes for as long as the answer is kept.
  final Uint8List? icon;
}

/// What a held Android icon's menu needs to know about its app.
class AndroidAppMenu {
  const AndroidAppMenu({required this.system, required this.shortcuts});

  /// Reads LarksDroid's answer to `application_shortcuts`; null when it has
  /// none.
  static AndroidAppMenu? parse(String answer) {
    try {
      final decoded = jsonDecode(answer);
      if (decoded is! Map || decoded['ok'] != true) return null;
      final menu = decoded['shortcuts'];
      if (menu is! Map) return null;
      final items = menu['items'];
      return AndroidAppMenu(
        // Unknown counts as a system app: Uninstall is not offered.
        system: menu['system'] != false,
        shortcuts: [
          if (items is List)
            for (final item in items)
              if (item case {'id': final String id, 'label': final String label}
                  when id.isNotEmpty && label.isNotEmpty)
                AndroidShortcut(
                  id: id,
                  label: label,
                  longLabel: switch (item['long_label']) {
                    final String text => text,
                    _ => '',
                  },
                  icon: _icon(item),
                ),
        ],
      );
    } on FormatException {
      return null;
    }
  }

  static Uint8List? _icon(Map<Object?, Object?> item) {
    final icon = item['icon'];
    if (icon is! String || icon.isEmpty) return null;
    try {
      return base64Decode(icon);
    } on FormatException {
      return null;
    }
  }

  /// An app that cannot be uninstalled.
  final bool system;
  final List<AndroidShortcut> shortcuts;
}

/// Android apps' shortcuts, asked of LarksDroid when a finger lands on an
/// app and kept for its next menu.
class AndroidShortcutStore {
  AndroidShortcutStore({
    required this.onChanged,
    Future<String> Function(String package)? ask,
  }) : _ask = ask ?? _askLarksDroid;

  static const _fresh = Duration(seconds: 10);
  static const _timeout = Duration(seconds: 5);
  static const _maxAnswer = 4 * 1024 * 1024;

  /// A new answer came in.
  final void Function() onChanged;
  final Future<String> Function(String package) _ask;
  final _menus = <String, AndroidAppMenu>{};
  final _asked = <String, DateTime>{};
  final _running = <String, Future<void>>{};
  bool _disposed = false;

  AndroidAppMenu? operator [](String package) => _menus[package];

  /// Asks again unless it did moments ago; completes with the answer in.
  Future<void> refresh(String package) {
    final running = _running[package];
    if (running != null) return running;
    final asked = _asked[package];
    final now = DateTime.now();
    if (asked != null && now.difference(asked).abs() < _fresh) {
      return Future<void>.value();
    }
    _asked[package] = now;
    return _running[package] = _read(package);
  }

  Future<void> _read(String package) async {
    try {
      final menu = AndroidAppMenu.parse(await _ask(package).timeout(_timeout));
      if (menu == null || _disposed) return;
      _menus[package] = menu;
      onChanged();
    } on Object {
      // Android does not run: the menu keeps what it knew.
    } finally {
      unawaited(_running.remove(package));
    }
  }

  void dispose() => _disposed = true;

  static Future<String> _askLarksDroid(String package) async {
    final socket = await Socket.connect(
      InternetAddress(
        '/run/larksdroid/control.sock',
        type: InternetAddressType.unix,
      ),
      0,
      timeout: const Duration(seconds: 1),
    );
    try {
      socket.write(
        jsonEncode({
          'command': 'application_shortcuts',
          'package': package,
          'user': 0,
        }),
      );
      await socket.flush();
      // Ends the request; the answer still comes.
      unawaited(socket.close());
      final answer = BytesBuilder(copy: false);
      await for (final chunk in socket.timeout(_timeout)) {
        answer.add(chunk);
        if (answer.length > _maxAnswer) {
          throw const FormatException('Oversized shortcut answer');
        }
      }
      return utf8.decode(answer.takeBytes());
    } finally {
      socket.destroy();
    }
  }
}
