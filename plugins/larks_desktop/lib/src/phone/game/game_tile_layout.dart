import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shade/qs_tile_layout.dart';

/// The game menu's tiles in order, for every game; kept in
/// `~/.config/larks/game-tiles.json`.
final gameTileLayoutProvider =
    NotifierProvider<GameTileLayoutController, List<QsTileSlot>>(
      GameTileLayoutController.new,
    );

class GameTileLayoutController extends TileLayoutController {
  @override
  String get fileName => 'game-tiles.json';

  @override
  List<QsTileSlot> get initial => const <QsTileSlot>[
    QsTileSlot('quit'),
    QsTileSlot('steam'),
    QsTileSlot('pad'),
    QsTileSlot('notifications'),
    QsTileSlot('picture'),
    QsTileSlot('record'),
    QsTileSlot('brightness'),
    QsTileSlot('awake'),
    QsTileSlot('silent'),
    QsTileSlot('wifi'),
    QsTileSlot('bluetooth'),
    QsTileSlot('rotation'),
    QsTileSlot('fan'),
    QsTileSlot('cooling'),
    QsTileSlot('performance'),
    QsTileSlot('graphics'),
    QsTileSlot('overlay'),
  ];
}
