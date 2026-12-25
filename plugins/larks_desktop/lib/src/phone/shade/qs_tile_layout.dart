import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One placed quick-settings tile: its id and whether it is large (two
/// columns, icon and label) or an icon tile (one column).
class QsTileSlot {
  const QsTileSlot(this.id, {this.wide = false});

  final String id;
  final bool wide;
}

/// The quick-settings tiles in order, as AOSP keeps `sysui_qs_tiles` and
/// its large-tile set; kept in `~/.config/larks/qs-tiles.json`.
final qsTileLayoutProvider =
    NotifierProvider<QsTileLayoutController, List<QsTileSlot>>(
      QsTileLayoutController.new,
    );

class QsTileLayoutController extends TileLayoutController {
  @override
  String get fileName => 'qs-tiles.json';

  @override
  List<QsTileSlot> get initial => defaults;

  static const List<QsTileSlot> defaults = <QsTileSlot>[
    QsTileSlot('wifi', wide: true),
    QsTileSlot('bluetooth', wide: true),
    QsTileSlot('airplane'),
    QsTileSlot('silent'),
    QsTileSlot('rotation'),
    QsTileSlot('power_profile'),
    QsTileSlot('flashlight'),
    QsTileSlot('screen_record'),
    QsTileSlot('mobile_data', wide: true),
    QsTileSlot('desktop'),
  ];
}

/// A grid of tiles in the owner's order, kept in `~/.config/larks`.
abstract class TileLayoutController extends Notifier<List<QsTileSlot>> {
  String get fileName;

  /// Before the owner changes any, and after a reset.
  List<QsTileSlot> get initial;

  @override
  List<QsTileSlot> build() => _load();

  File? _file() {
    final home = Platform.environment['HOME'];
    return home == null ? null : File('$home/.config/larks/$fileName');
  }

  List<QsTileSlot> _load() {
    try {
      final data = jsonDecode(_file()!.readAsStringSync());
      final entries = data is Map ? data['tiles'] : null;
      if (entries is! List) return initial;
      final slots = <QsTileSlot>[];
      for (final entry in entries.whereType<Map<Object?, Object?>>()) {
        final id = entry['id'];
        if (id is! String || slots.any((s) => s.id == id)) continue;
        slots.add(QsTileSlot(id, wide: entry['wide'] == true));
      }
      return slots;
    } on Object {
      return initial;
    }
  }

  void _set(List<QsTileSlot> slots) {
    state = slots;
    final file = _file();
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode(<String, Object>{
          'tiles': <Object>[
            for (final slot in slots)
              <String, Object>{'id': slot.id, 'wide': slot.wide},
          ],
        }),
      );
    } on Object {
      // Not saved: the layout still holds for this session.
    }
  }

  void remove(String id) =>
      _set(<QsTileSlot>[...state]..removeWhere((s) => s.id == id));

  /// AOSP adds a tile at the end, as an icon tile.
  void add(String id) {
    if (state.any((s) => s.id == id)) return;
    _set(<QsTileSlot>[...state, QsTileSlot(id)]);
  }

  void setWide(String id, bool wide) => _set(<QsTileSlot>[
    for (final slot in state) slot.id == id ? QsTileSlot(id, wide: wide) : slot,
  ]);

  /// Moves [id] into [target]'s place in the order.
  void move(String id, String target) {
    final from = state.indexWhere((s) => s.id == id);
    final to = state.indexWhere((s) => s.id == target);
    if (from < 0 || to < 0 || from == to) return;
    final slots = <QsTileSlot>[...state];
    slots.insert(to, slots.removeAt(from));
    _set(slots);
  }

  void reset() => _set(initial);
}

/// Whether the shade shows "Edit tiles" in place of quick settings.
final qsEditingProvider = NotifierProvider<QsEditingController, bool>(
  QsEditingController.new,
);

class QsEditingController extends Notifier<bool> {
  @override
  bool build() => false;

  void start() => state = true;

  void stop() => state = false;
}
