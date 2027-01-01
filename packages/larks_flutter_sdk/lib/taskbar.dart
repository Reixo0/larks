/// The applications kept on the taskbar, shared by the bar and the menus.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'taskbar_ids.dart';

export 'taskbar_ids.dart';

/// Applications that stay on the taskbar, by desktop file name; kept in
/// `~/.config/larks/taskbar.json`.
final taskbarPinsProvider = NotifierProvider<TaskbarPins, List<String>>(
  TaskbarPins.new,
);

const defaultTaskbarPins = <String>[
  'org.larks.files.desktop',
  'org.mozilla.firefox.desktop',
  'org.larks.gallery.desktop',
  'org.larks.messages.desktop',
  'kitty.desktop',
  'org.larks.settings.desktop',
];

class TaskbarPins extends Notifier<List<String>> {
  File? _file() {
    final home = Platform.environment['HOME'];
    return home == null ? null : File('$home/.config/larks/taskbar.json');
  }

  @override
  List<String> build() {
    try {
      final data = jsonDecode(_file()!.readAsStringSync());
      final pins = data is Map ? data['pins'] : null;
      if (pins is List) return List.unmodifiable(pins.whereType<String>());
    } on Object {
      // Never changed, or unreadable.
    }
    return defaultTaskbarPins;
  }

  bool contains(String appId) => pinned(state, appId);

  void toggle(String appId) =>
      set(contains(appId) ? pinsWithout(state, appId) : [...state, appId]);

  void set(List<String> pins) {
    if (identical(pins, state)) return;
    state = List.unmodifiable(pins);
    try {
      final file = _file()!;
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode({'pins': state}));
    } on Object {
      // Not saved: the choice still holds for this session.
    }
  }
}
