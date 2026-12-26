import 'dart:convert';

import 'game_pad.dart';
import 'game_power.dart';

export 'game_pad.dart';
export 'game_power.dart';

/// How notifications arrive while a game is in front (Game Space's
/// notification mode).
enum GameNotifications {
  /// As everywhere else.
  headsUp,

  /// As a line of text crossing the top of the screen.
  danmaku,

  /// Only in the shade.
  silent;

  static GameNotifications? named(Object? name) {
    for (final mode in values) {
      if (mode.name == name) return mode;
    }
    return null;
  }
}

/// How much the stats over a game tell, as MangoHud's levels.
enum GameStatsLevel {
  off,

  /// The frame rate alone.
  fps,

  /// One line: frame rate, load, heat and power.
  bar,

  /// The same as a list, with the frame time.
  detailed,

  /// All there is, with a graph of the frame times.
  full,

  /// What the owner put together, for all games.
  custom;

  static GameStatsLevel? named(Object? name) {
    for (final level in values) {
      if (level.name == name) return level;
    }
    return null;
  }
}

/// What the stats can tell, in the order they do.
enum GameStat {
  fps,

  /// The lowest, the average and the highest rate of the last minute.
  range,
  low,
  cpuLoad,
  cpuClock,
  cpuHeat,
  gpuLoad,
  gpuClock,
  gpuHeat,
  phoneHeat,
  power,
  battery,
  batteryHeat,
  memory,
  fan,
  frameTime,
  graph,
}

/// What the stats tell and whether they do in one line, not a list.
class GameStatsLook {
  const GameStatsLook(this.items, {this.line = false});

  factory GameStatsLook.fromJson(Object? json) {
    final items = json is Map ? json['items'] : null;
    if (json is! Map || items is! List) return standard;
    return GameStatsLook({
      for (final item in GameStat.values)
        if (items.contains(item.name)) item,
    }, line: json['line'] == true);
  }

  /// What the custom one starts from.
  static const standard = GameStatsLook({
    GameStat.fps,
    GameStat.range,
    GameStat.cpuHeat,
    GameStat.gpuHeat,
    GameStat.power,
  });

  static const _bar = {
    GameStat.fps,
    GameStat.cpuLoad,
    GameStat.cpuHeat,
    GameStat.gpuLoad,
    GameStat.gpuClock,
    GameStat.gpuHeat,
    GameStat.phoneHeat,
    GameStat.power,
  };

  factory GameStatsLook.of(GameStatsLevel level, GameStatsLook custom) =>
      switch (level) {
        GameStatsLevel.off => const GameStatsLook({}),
        GameStatsLevel.fps => const GameStatsLook({GameStat.fps}, line: true),
        GameStatsLevel.bar => const GameStatsLook(_bar, line: true),
        GameStatsLevel.detailed => const GameStatsLook({
          ..._bar,
          GameStat.range,
          GameStat.battery,
          GameStat.batteryHeat,
          GameStat.frameTime,
        }),
        GameStatsLevel.full => GameStatsLook(GameStat.values.toSet()),
        GameStatsLevel.custom => custom,
      };

  final Set<GameStat> items;
  final bool line;

  GameStatsLook toggled(GameStat item) => GameStatsLook({
    for (final each in GameStat.values)
      if (items.contains(each) != (each == item)) each,
  }, line: line);

  GameStatsLook inLine(bool line) => GameStatsLook(items, line: line);

  Map<String, Object?> toJson() => {
    'items': [for (final item in items) item.name],
    'line': line,
  };
}

/// What one game is played with. The defaults are Game Space's.
/// What an Android game is held to while it draws. LarksDroid follows this in
/// the file: the frame rate at once, the resolution when the game next starts.
class GameGraphics {
  const GameGraphics({this.resolution = 100, this.fps = 0});

  factory GameGraphics.fromJson(Object? json) {
    if (json is! Map) return const GameGraphics();
    final (resolution, fps) = (json['resolution'], json['fps']);
    return GameGraphics(
      resolution: resolution is int && resolutions.contains(resolution)
          ? resolution
          : 100,
      fps: fps is int && frameRates.contains(fps) ? fps : 0,
    );
  }

  /// In percent of the screen's width and height.
  static const resolutions = [100, 90, 80, 70, 60, 50];

  /// Those the panel's 144 and 60 Hz divide into evenly; 0 is no limit.
  static const frameRates = [0, 72, 60, 48, 36, 30];

  final int resolution;
  final int fps;

  bool get limited => resolution < 100 || fps > 0;

  GameGraphics copyWith({int? resolution, int? fps}) => GameGraphics(
    resolution: resolution ?? this.resolution,
    fps: fps ?? this.fps,
  );

  Map<String, Object?> toJson() => {'resolution': resolution, 'fps': fps};

  @override
  bool operator ==(Object other) =>
      other is GameGraphics &&
      other.resolution == resolution &&
      other.fps == fps;

  @override
  int get hashCode => Object.hash(resolution, fps);
}

class GameProfile {
  const GameProfile({
    this.steadyBrightness = true,
    this.keepAwake = false,
    this.notifications = GameNotifications.headsUp,
    this.performance = GamePerformance.balanced,
    this.limits,
    this.stats = GameStatsLevel.off,
    this.pad,
    this.graphics = const GameGraphics(),
  });

  factory GameProfile.fromJson(Object? json) {
    const defaults = GameProfile();
    if (json is! Map) return defaults;
    final steady = json['steadyBrightness'];
    final awake = json['keepAwake'];
    final limits = json['limits'];
    return GameProfile(
      steadyBrightness: steady is bool ? steady : defaults.steadyBrightness,
      keepAwake: awake is bool ? awake : defaults.keepAwake,
      notifications:
          GameNotifications.named(json['notifications']) ??
          defaults.notifications,
      performance:
          GamePerformance.named(json['performance']) ?? defaults.performance,
      limits: limits is Map ? GameLimits.fromJson(limits) : null,
      stats: GameStatsLevel.named(json['stats']) ?? defaults.stats,
      pad: json['pad'] is Map ? GamePad.fromJson(json['pad']) : null,
      graphics: GameGraphics.fromJson(json['graphics']),
    );
  }

  /// Adaptive brightness waits while the game is in front.
  final bool steadyBrightness;

  /// The screen does not time out while the game is in front.
  final bool keepAwake;
  final GameNotifications notifications;
  final GamePerformance performance;

  /// The game's own, once it was set to them.
  final GameLimits? limits;

  final GameStatsLevel stats;

  /// The game's own on-screen controller, once it had one.
  final GamePad? pad;

  final GameGraphics graphics;

  GameProfile copyWith({
    bool? steadyBrightness,
    bool? keepAwake,
    GameNotifications? notifications,
    GamePerformance? performance,
    GameLimits? limits,
    GameStatsLevel? stats,
    GamePad? pad,
    GameGraphics? graphics,
  }) => GameProfile(
    steadyBrightness: steadyBrightness ?? this.steadyBrightness,
    keepAwake: keepAwake ?? this.keepAwake,
    notifications: notifications ?? this.notifications,
    performance: performance ?? this.performance,
    limits: limits ?? this.limits,
    stats: stats ?? this.stats,
    pad: pad ?? this.pad,
    graphics: graphics ?? this.graphics,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'steadyBrightness': steadyBrightness,
    'keepAwake': keepAwake,
    'notifications': notifications.name,
    'performance': performance.name,
    if (limits != null) 'limits': limits!.toJson(),
    'stats': stats.name,
    if (pad != null) 'pad': pad!.toJson(),
    'graphics': graphics.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is GameProfile &&
      other.steadyBrightness == steadyBrightness &&
      other.keepAwake == keepAwake &&
      other.notifications == notifications &&
      other.performance == performance &&
      other.limits == limits &&
      other.stats == stats &&
      other.pad == pad &&
      other.graphics == graphics;

  @override
  int get hashCode => Object.hash(
    steadyBrightness,
    keepAwake,
    notifications,
    performance,
    limits,
    stats,
    pad,
    graphics,
  );
}

/// Where the handle that opens the game menu rests.
class GameHandle {
  const GameHandle({this.right = false, this.y = 0.1});

  factory GameHandle.fromJson(Object? json) {
    const defaults = GameHandle();
    if (json is! Map) return defaults;
    final y = json['y'];
    return GameHandle(
      right: json['side'] == 'right',
      y: y is num && y.isFinite ? y.toDouble().clamp(0.0, 1.0) : defaults.y,
    );
  }

  /// Where it goes when let go with its middle at [x] and [y], both 0 to 1:
  /// the nearer side.
  factory GameHandle.dropped(double x, double y) =>
      GameHandle(right: x > 0.5, y: y.clamp(0.0, 1.0));

  /// At the right edge, not the left.
  final bool right;

  /// From the top of its way (0) to the bottom (1).
  final double y;

  Map<String, Object?> toJson() => <String, Object?>{
    'side': right ? 'right' : 'left',
    'y': y,
  };

  @override
  bool operator ==(Object other) =>
      other is GameHandle && other.right == right && other.y == y;

  @override
  int get hashCode => Object.hash(right, y);
}

/// Where the owner put the stats over games: how far along the way they can
/// go, 0 to 1 across and down.
typedef GameStatsSpot = ({double x, double y});

/// `~/.config/larks/games.json`: the apps the owner calls games (or not),
/// written by Phone Settings, and each game's profile and the handle's
/// place, written by the game menu. Each keeps what it does not know, so neither undoes the other.
class GameLibrary {
  const GameLibrary._(this._document);

  static const GameLibrary empty = GameLibrary._(<String, Object?>{});

  factory GameLibrary.parse(String text) {
    try {
      final json = jsonDecode(text);
      if (json is Map) return GameLibrary._(Map<String, Object?>.from(json));
    } on FormatException {
      // A broken file is as good as none.
    }
    return empty;
  }

  final Map<String, Object?> _document;

  Map<Object?, Object?> _section(String name) {
    final section = _document[name];
    return section is Map ? section : const <Object?, Object?>{};
  }

  /// What the owner said about [id]: a game, not a game, or nothing.
  bool? chosen(String id) {
    final choice = _section('games')[id];
    return choice is bool ? choice : null;
  }

  GameProfile profile(String id) =>
      GameProfile.fromJson(_section('profiles')[id]);

  GameLibrary withProfile(String id, GameProfile profile) {
    final profiles = Map<Object?, Object?>.of(_section('profiles'));
    final known = profiles[id];
    profiles[id] = <Object?, Object?>{
      if (known is Map) ...known,
      ...profile.toJson(),
    };
    return GameLibrary._(<String, Object?>{..._document, 'profiles': profiles});
  }

  GameHandle get handle => GameHandle.fromJson(_document['handle']);

  GameLibrary withHandle(GameHandle handle) =>
      GameLibrary._(<String, Object?>{..._document, 'handle': handle.toJson()});

  /// Null until it was moved: across from the handle.
  GameStatsSpot? get statsSpot {
    final spot = _section('stats');
    final (x, y) = (spot['x'], spot['y']);
    if (x is! num || y is! num || !x.isFinite || !y.isFinite) return null;
    return (x: x.toDouble().clamp(0.0, 1.0), y: y.toDouble().clamp(0.0, 1.0));
  }

  GameLibrary withStatsSpot(GameStatsSpot spot) =>
      GameLibrary._(<String, Object?>{
        ..._document,
        'stats': {..._section('stats'), 'x': spot.x, 'y': spot.y},
      });

  /// The on-screen controller of [id], or what a game without one starts from.
  GamePad pad(String id) =>
      profile(id).pad ??
      GamePad.fromJson(_document['pad']).untouched.copyWith(on: false);

  GameLibrary withPad(String id, GamePad pad) =>
      withProfile(id, profile(id).copyWith(pad: pad));

  /// What games without one of their own start from.
  GameLibrary withStartingPad(GamePad pad) => GameLibrary._(<String, Object?>{
    ..._document,
    'pad': pad.untouched.copyWith(on: false).toJson(),
  });

  GameStatsLook get customStats => GameStatsLook.fromJson(_section('stats'));

  GameLibrary withCustomStats(GameStatsLook look) =>
      GameLibrary._(<String, Object?>{
        ..._document,
        'stats': {..._section('stats'), ...look.toJson()},
      });

  String encode() => const JsonEncoder.withIndent('  ').convert(_document);
}

enum GameKind { steam, android, linux }

/// The game in front.
class Game {
  const Game({
    required this.id,
    required this.kind,
    required this.windowObjectId,
  });

  /// `steam_app_<AppID>`, `steam` for Steam itself, the Android package or the
  /// desktop ID.
  final String id;
  final GameKind kind;
  final int windowObjectId;

  /// Whether another resolution waits until the game starts again: Android
  /// tells an app its size once, and Windows games ask for the screen's once.
  bool get keepsStartedResolution =>
      kind != GameKind.linux && !isSteamItself(id);

  @override
  bool operator ==(Object other) =>
      other is Game &&
      other.id == id &&
      other.kind == kind &&
      other.windowObjectId == windowObjectId;

  @override
  int get hashCode => Object.hash(id, kind, windowObjectId);
}

/// A game Steam started, whatever entry it has on the home screen.
bool isSteamGame(String appId) => _steamGame.hasMatch(appId);

final _steamGame = RegExp(r'^steam_app_\d+$');

/// Steam's own windows, whichever of its programs draws them.
bool isSteamItself(String appId) => switch (appId.toLowerCase()) {
  'steam' || 'steamwebhelper' => true,
  _ => false,
};

/// The game [appId]'s window is, or null when it is no game: what the owner
/// chose, else a Steam game or an app its entry files under games.
Game? gameOf({
  required String appId,
  required int windowObjectId,
  required GameLibrary library,
  required Iterable<String> categories,
  required bool android,
}) {
  final plain = appId.toLowerCase().endsWith('.desktop')
      ? appId.substring(0, appId.length - '.desktop'.length)
      : appId;
  if (plain.isEmpty) return null;
  final itself = isSteamItself(plain);
  final id = itself ? 'steam' : plain;
  // Guide is Steam's in its own window as in its games.
  final steam = itself || isSteamGame(id);
  final game =
      library.chosen(id) ??
      (steam || categories.any((c) => c.toLowerCase() == 'game'));
  if (!game) return null;
  return Game(
    id: id,
    kind: steam
        ? GameKind.steam
        : android
        ? GameKind.android
        : GameKind.linux,
    windowObjectId: windowObjectId,
  );
}

/// What a controller asked for.
enum GamePadRequest {
  /// Guide, pressed and let go alone.
  guide,

  /// Guide and B together.
  guideB,
}

enum GameMenuStep { open, close, nothing }

/// Guide belongs to Steam in its games, so the menu takes Guide and B there;
/// elsewhere either opens it. Both close it.
GameMenuStep gameMenuStep(
  GamePadRequest request, {
  required Game? game,
  required bool open,
  required bool locked,
}) {
  if (open) return GameMenuStep.close;
  if (game == null || locked) return GameMenuStep.nothing;
  if (request == GamePadRequest.guide && game.kind == GameKind.steam) {
    return GameMenuStep.nothing;
  }
  return GameMenuStep.open;
}
