import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

/// What a keyboard language gives the letters layer: its three letter rows
/// and what a long press on a key offers. English and Spanish are built in;
/// any other language comes from its pack,
/// `larks/keyboard/languages/<id>.dkl` in a data directory, whose header
/// holds the same (see
/// compositor/text-prediction/src/pack.rs).
@immutable
class KeyboardLanguage {
  const KeyboardLanguage({
    required this.id,
    required this.name,
    this.rows = qwerty,
    this.accents = const {},
  });

  final String id;

  /// The language's own name for itself.
  final String name;

  /// Top, home and bottom row, one character per key.
  final List<String> rows;

  /// Key -> what a long press on it offers.
  final Map<String, List<String>> accents;

  static const qwerty = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];

  static const english = KeyboardLanguage(id: 'en', name: 'English');

  /// QWERTY with Ñ, as Spanish keyboards have it.
  static const spanish = KeyboardLanguage(
    id: 'es',
    name: 'Español',
    rows: ['qwertyuiop', 'asdfghjklñ', 'zxcvbnm'],
    accents: {
      'a': ['á'],
      'e': ['é'],
      'i': ['í'],
      'o': ['ó'],
      'u': ['ú', 'ü'],
      'n': ['ñ'],
      '?': ['¿'],
      '!': ['¡'],
    },
  );

  static KeyboardLanguage? builtIn(String id) => switch (id) {
    'en' => english,
    'es' => spanish,
    _ => null,
  };

  /// The keys of each row, as characters.
  List<List<String>> get keys => [
    for (final row in rows) row.characters.toList(growable: false),
  ];

  /// Reads the language's pack header from the first data directory
  /// holding it; null when none does or it is not a pack.
  static Future<KeyboardLanguage?> load(String id) async {
    final builtIn = KeyboardLanguage.builtIn(id);
    for (final directory in dataDirectories()) {
      final file = File('$directory/larks/keyboard/languages/$id.dkl');
      if (!file.existsSync()) continue;
      try {
        return await _readHeader(file, id) ?? builtIn;
      } catch (error) {
        debugPrint('keyboard language $id: $error');
        return builtIn;
      }
    }
    return builtIn;
  }

  static Future<KeyboardLanguage?> _readHeader(File file, String id) async {
    final bytes = file.openRead();
    final start = await file.openRead(0, 2).first;
    final gzipped = start.length == 2 && start[0] == 0x1f && start[1] == 0x8b;
    final text = (gzipped ? bytes.transform(gzip.decoder) : bytes)
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    var first = true;
    String? name;
    List<String>? rows;
    final accents = <String, List<String>>{};
    await for (final line in text) {
      if (first) {
        // Packs made before the rename to Larks (2026-12-14) start with
        // the old name: the published ones and those already downloaded.
        if (!line.startsWith('larks-keyboard-language\t') &&
            !line.startsWith('denial-keyboard-language\t')) {
          return null;
        }
        first = false;
        continue;
      }
      // The lists follow the header: leaving the loop stops the read.
      if (line.startsWith('[')) break;
      final fields = line.split('\t');
      switch (fields) {
        case ['id', final value] when value != id:
          return null;
        case ['name', final value]:
          name = value;
        case ['rows', final top, final home, final bottom]:
          rows = [top, home, bottom];
        case ['accents', final key, final choices]
            when key.characters.length == 1:
          accents[key] = choices.characters.toList(growable: false);
      }
    }
    if (first) return null;
    return KeyboardLanguage(
      id: id,
      name: name ?? id.toUpperCase(),
      rows: rows ?? qwerty,
      accents: accents,
    );
  }

  /// The user's data directory, then the system's, as larksd reads them.
  static List<String> dataDirectories() {
    final env = Platform.environment;
    final home = env['XDG_DATA_HOME']?.isNotEmpty == true
        ? env['XDG_DATA_HOME']!
        : '${env['HOME'] ?? ''}/.local/share';
    final system = env['XDG_DATA_DIRS']?.isNotEmpty == true
        ? env['XDG_DATA_DIRS']!
        : '/usr/local/share:/usr/share';
    return [
      home,
      ...system.split(':').where((path) => path.isNotEmpty),
    ].where((path) => path.startsWith('/')).toList(growable: false);
  }
}
