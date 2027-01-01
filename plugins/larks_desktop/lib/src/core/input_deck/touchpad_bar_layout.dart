import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../phone/shade/qs_tile_layout.dart';
import '../state/game_profiles.dart' show GameStat;
import '../state/input_deck.dart';

/// What the touchpad's bar shows, in order; kept in
/// `~/.config/larks/touchpad-bar.json`.
final touchpadBarLayoutProvider =
    NotifierProvider<TouchpadBarLayoutController, List<QsTileSlot>>(
      TouchpadBarLayoutController.new,
    );

class TouchpadBarLayoutController extends TileLayoutController {
  @override
  String get fileName => 'touchpad-bar.json';

  @override
  List<QsTileSlot> get initial => const <QsTileSlot>[
    QsTileSlot('cpu'),
    QsTileSlot('gpu'),
    QsTileSlot('battery'),
    QsTileSlot('phone'),
    QsTileSlot('screen'),
    QsTileSlot('rotation'),
    QsTileSlot('pointer'),
  ];
}

/// The stats that take asking for, which the bar shows now.
final touchpadStatsProvider = Provider<Set<GameStat>>((ref) {
  if (ref.watch(inputDeckProvider.select((d) => d.activeOutput == null))) {
    return const {};
  }
  return {
    for (final slot in ref.watch(touchpadBarLayoutProvider))
      ...switch (slot.id) {
        'gpu' => const [GameStat.gpuLoad],
        'memory' => const [GameStat.memory],
        'fan' => const [GameStat.fan],
        _ => const <GameStat>[],
      },
  };
});
