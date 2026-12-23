import 'dart:convert';

import 'package:larks_flutter_sdk/src/settings/power_menu_settings.dart';
import 'package:test/test.dart';

void main() {
  PowerMenuSettings without(Set<PowerMenuAction> hidden) =>
      PowerMenuSettings(hidden: hidden);
  List<PowerMenuAction> actions(PowerMenuLayout layout) =>
      layout.tiles.map((t) => t.action).toList();
  PowerMenuLayout again(PowerMenuLayout layout) =>
      PowerMenuLayout.fromJson(jsonDecode(jsonEncode(layout.toJson())));

  test('settings survive the document, and broken ones fall back', () {
    const settings = PowerMenuSettings(
      redesigned: false,
      restartChoices: false,
      hidden: <PowerMenuAction>{PowerMenuAction.torch},
    );
    expect(
      PowerMenuSettings.fromJson(jsonDecode(jsonEncode(settings.toJson()))),
      settings,
    );
    expect(PowerMenuSettings.fromJson(null), const PowerMenuSettings());
    expect(
      PowerMenuSettings.fromJson(<String, Object?>{
        'redesigned': 3,
        // Power off cannot be switched off.
        'actions': <String, Object?>{'power_off': false, 'torch': 'no'},
      }),
      const PowerMenuSettings(),
    );
    // Airplane mode starts off, as in EvolutionX.
    expect(const PowerMenuSettings().shows(PowerMenuAction.airplane), isFalse);
    expect(
      PowerMenuSettings.fromJson(<String, Object?>{
        'actions': <String, Object?>{'airplane': true},
      }).hidden,
      isEmpty,
    );
  });

  test('a layout from before the switches keeps its tiles, adds none', () {
    final old = PowerMenuLayout.fromJson(<String, Object?>{
      'active_tiles': <Object?>[
        <String, Object?>{'id': 'torch', 'spanCols': 9, 'spanRows': 2},
        <String, Object?>{'id': 'power_off'},
        <String, Object?>{'id': 'torch'},
        <String, Object?>{'id': 'nonsense'},
      ],
    }).under(const PowerMenuSettings());
    expect(old.tiles, const <PowerMenuTile>[
      PowerMenuTile(PowerMenuAction.torch, 4, 2),
      PowerMenuTile(PowerMenuAction.powerOff, 4, 1),
    ]);
    expect(actions(PowerMenuLayout.fromJson(null)), <PowerMenuAction>[
      PowerMenuAction.powerOff,
      PowerMenuAction.restart,
    ]);
  });

  test('switching an action off removes its tile, and on brings one', () {
    var layout = PowerMenuLayout.fromJson(null).withTiles(<PowerMenuTile>[
      const PowerMenuTile(PowerMenuAction.powerOff, 4, 1),
      const PowerMenuTile(PowerMenuAction.torch, 1, 1),
    ]);
    layout = again(layout.under(without({PowerMenuAction.torch})));
    expect(actions(layout), [PowerMenuAction.powerOff]);
    layout = again(layout.under(const PowerMenuSettings()));
    expect(actions(layout), [PowerMenuAction.powerOff, PowerMenuAction.torch]);
  });

  test('a tile removed in the menu stays out', () {
    var layout = PowerMenuLayout.fromJson(null)
        .under(without({PowerMenuAction.lockdown}));
    layout = again(layout.under(const PowerMenuSettings()));
    expect(actions(layout), contains(PowerMenuAction.lockdown));
    layout = layout.withTiles(
      layout.tiles.where((t) => t.action != PowerMenuAction.lockdown).toList(),
    );
    layout = again(layout).under(const PowerMenuSettings());
    expect(actions(layout), isNot(contains(PowerMenuAction.lockdown)));
  });

  test('never an empty menu', () {
    final layout = PowerMenuLayout.fromJson(<String, Object?>{
      'active_tiles': <Object?>[
        <String, Object?>{'id': 'torch'},
      ],
    }).under(without({PowerMenuAction.torch}));
    expect(actions(layout), [
      PowerMenuAction.powerOff,
      PowerMenuAction.restart,
    ]);
  });
}
