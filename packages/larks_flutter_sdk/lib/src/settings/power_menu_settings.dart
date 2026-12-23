import 'package:meta/meta.dart';

/// Everything the power menu can do, in the order the classic menu lists it
/// (Android's config_globalActionsList, then Larks's own).
enum PowerMenuAction {
  powerOff('power_off', 4),
  restart('restart', 4),
  screenshot('screenshot', 2),
  airplane('airplane', 2),
  lockdown('lockdown', 2),
  lock('lock', 2),
  torch('torch', 2),
  rgbLights('rgb_lights', 2);

  const PowerMenuAction(this.id, this.columns);

  /// How the saved layout and the settings name it.
  final String id;

  /// The columns its tile gets when placed.
  final int columns;

  /// Power off and Restart are always there, as on Android.
  bool get optional => this != powerOff && this != restart;
}

/// Larks's `powerMenu` settings: EvolutionX's Power menu page.
@immutable
class PowerMenuSettings {
  const PowerMenuSettings({
    this.redesigned = true,
    this.restartChoices = true,
    this.hidden = _defaultHidden,
  });

  /// Off until switched on, as in EvolutionX.
  static const Set<PowerMenuAction> _defaultHidden = <PowerMenuAction>{
    PowerMenuAction.airplane,
  };

  /// EvolutionX's global_actions_use_compose_dialog: the menu with tiles to
  /// arrange; off shows Android's classic one.
  final bool redesigned;

  /// EvolutionX's own advanced_reboot: Restart in the redesigned menu lists
  /// what to restart into, once the phone is unlocked.
  final bool restartChoices;

  /// The actions switched off under Power menu actions.
  final Set<PowerMenuAction> hidden;

  bool shows(PowerMenuAction action) => !hidden.contains(action);

  factory PowerMenuSettings.fromJson(Object? raw) {
    const defaults = PowerMenuSettings();
    final json = raw is Map ? raw : const <Object?, Object?>{};
    bool flag(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    final actions = json['actions'];
    return PowerMenuSettings(
      redesigned: flag('redesigned', defaults.redesigned),
      restartChoices: flag('restartChoices', defaults.restartChoices),
      hidden: <PowerMenuAction>{
        for (final action in PowerMenuAction.values)
          if (action.optional &&
              !switch (actions is Map ? actions[action.id] : null) {
                final bool on => on,
                _ => defaults.shows(action),
              })
            action,
      },
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'redesigned': redesigned,
    'restartChoices': restartChoices,
    'actions': <String, Object>{
      for (final action in PowerMenuAction.values)
        if (action.optional) action.id: shows(action),
    },
  };

  @override
  bool operator ==(Object other) =>
      other is PowerMenuSettings &&
      other.redesigned == redesigned &&
      other.restartChoices == restartChoices &&
      other.hidden.length == hidden.length &&
      other.hidden.containsAll(hidden);

  @override
  int get hashCode =>
      Object.hash(redesigned, restartChoices, Object.hashAllUnordered(hidden));
}

/// One placed tile (EvolutionX's TileConfig): 1-4 columns, 1-3 rows.
@immutable
class PowerMenuTile {
  const PowerMenuTile(this.action, this.columns, this.rows);

  PowerMenuTile.placed(this.action) : columns = action.columns, rows = 1;

  final PowerMenuAction action;
  final int columns;
  final int rows;

  PowerMenuTile resized(int columns, int rows) =>
      PowerMenuTile(action, columns, rows);

  @override
  bool operator ==(Object other) =>
      other is PowerMenuTile &&
      other.action == action &&
      other.columns == columns &&
      other.rows == rows;

  @override
  int get hashCode => Object.hash(action, columns, rows);
}

/// The redesigned menu's tiles, kept as EvolutionX keeps `active_tiles`.
///
/// [known] is what was switched on when the layout was last saved. An action
/// switched on since then gets a tile by itself, so the switch does what it
/// says; one the user removed in the menu stays out until it is switched off
/// and on again.
@immutable
class PowerMenuLayout {
  const PowerMenuLayout(this.tiles, this.known);

  static const List<PowerMenuTile> _defaults = <PowerMenuTile>[
    PowerMenuTile(PowerMenuAction.powerOff, 4, 1),
    PowerMenuTile(PowerMenuAction.restart, 4, 1),
  ];

  final List<PowerMenuTile> tiles;
  final Set<PowerMenuAction> known;

  /// Reads a saved layout; a missing or broken one gives the defaults.
  factory PowerMenuLayout.fromJson(Object? raw) {
    PowerMenuAction? named(Object? id) =>
        PowerMenuAction.values.where((a) => a.id == id).firstOrNull;
    final json = raw is Map ? raw : const <Object?, Object?>{};
    final tiles = <PowerMenuTile>[];
    final entries = json['active_tiles'];
    if (entries is List) {
      for (final entry in entries.whereType<Map<Object?, Object?>>()) {
        final action = named(entry['id']);
        if (action == null || tiles.any((t) => t.action == action)) continue;
        int span(Object? value, int fallback, int most) =>
            value is int ? value.clamp(1, most) : fallback;
        tiles.add(
          PowerMenuTile(
            action,
            span(entry['spanCols'], action.columns, 4),
            span(entry['spanRows'], 1, 3),
          ),
        );
      }
    }
    final known = json['known'];
    return PowerMenuLayout(
      tiles.isEmpty ? _defaults : tiles,
      known is List
          ? known.map(named).whereType<PowerMenuAction>().toSet()
          // Saved before the switches existed, when everything was on.
          : PowerMenuAction.values.toSet(),
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'active_tiles': <Object>[
      for (final tile in tiles)
        <String, Object>{
          'id': tile.action.id,
          'spanCols': tile.columns,
          'spanRows': tile.rows,
        },
    ],
    'known': <String>[for (final action in known) action.id],
  };

  /// The layout under [settings]: tiles switched off go, ones switched on
  /// since the last save come at the end. The same object when nothing
  /// changed.
  PowerMenuLayout under(PowerMenuSettings settings) {
    final shown = PowerMenuAction.values.where(settings.shows).toSet();
    if (shown.length == known.length && shown.containsAll(known)) return this;
    final kept = <PowerMenuTile>[
      for (final tile in tiles)
        if (shown.contains(tile.action)) tile,
      for (final action in shown)
        if (!known.contains(action) && !tiles.any((t) => t.action == action))
          PowerMenuTile.placed(action),
    ];
    return PowerMenuLayout(kept.isEmpty ? _defaults : kept, shown);
  }

  PowerMenuLayout withTiles(List<PowerMenuTile> tiles) =>
      PowerMenuLayout(tiles, known);
}
