import 'dart:convert';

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

/// What one game is played with. The defaults are Game Space's.
class GameProfile {
  const GameProfile({
    this.steadyBrightness = true,
    this.keepAwake = false,
    this.notifications = GameNotifications.headsUp,
  });

  factory GameProfile.fromJson(Object? json) {
    const defaults = GameProfile();
    if (json is! Map) return defaults;
    final steady = json['steadyBrightness'];
    final awake = json['keepAwake'];
    return GameProfile(
      steadyBrightness: steady is bool ? steady : defaults.steadyBrightness,
      keepAwake: awake is bool ? awake : defaults.keepAwake,
      notifications:
          GameNotifications.named(json['notifications']) ??
          defaults.notifications,
    );
  }

  /// Adaptive brightness waits while the game is in front.
  final bool steadyBrightness;

  /// The screen does not time out while the game is in front.
  final bool keepAwake;
  final GameNotifications notifications;

  GameProfile copyWith({
    bool? steadyBrightness,
    bool? keepAwake,
    GameNotifications? notifications,
  }) => GameProfile(
    steadyBrightness: steadyBrightness ?? this.steadyBrightness,
    keepAwake: keepAwake ?? this.keepAwake,
    notifications: notifications ?? this.notifications,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'steadyBrightness': steadyBrightness,
    'keepAwake': keepAwake,
    'notifications': notifications.name,
  };

  @override
  bool operator ==(Object other) =>
      other is GameProfile &&
      other.steadyBrightness == steadyBrightness &&
      other.keepAwake == keepAwake &&
      other.notifications == notifications;

  @override
  int get hashCode => Object.hash(steadyBrightness, keepAwake, notifications);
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

  /// `steam_app_<AppID>`, the Android package or the desktop ID.
  final String id;
  final GameKind kind;
  final int windowObjectId;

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

/// Steam's own windows: its overlay draws over games, but Steam is none.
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
  final id = appId.toLowerCase().endsWith('.desktop')
      ? appId.substring(0, appId.length - '.desktop'.length)
      : appId;
  if (id.isEmpty || isSteamItself(id)) return null;
  final steam = isSteamGame(id);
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
