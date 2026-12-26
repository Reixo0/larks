import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/applications.dart'
    show DesktopApp, homeGridControllerProvider;

import 'game_profiles.dart';
import 'reference_shell_controller.dart';

export 'game_profiles.dart';

/// `~/.config/larks/games.json`, followed as Phone Settings changes it.
final gameLibraryProvider = NotifierProvider<GameLibraryStore, GameLibrary>(
  GameLibraryStore.new,
);

class GameLibraryStore extends Notifier<GameLibrary> {
  static const _name = 'games.json';

  File? _file;

  @override
  GameLibrary build() {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return GameLibrary.empty;
    final folder = Directory('$home/.config/larks');
    _file = File('${folder.path}/$_name');
    try {
      folder.createSync(recursive: true);
      final changes = folder.watch().where((event) {
        final to = event is FileSystemMoveEvent ? event.destination : null;
        return event.path.endsWith('/$_name') ||
            (to?.endsWith('/$_name') ?? false);
      });
      final following = changes.listen(
        (_) => state = _read(),
        onError: (Object _) {},
      );
      ref.onDispose(following.cancel);
    } on FileSystemException {
      // Read once, then.
    }
    return _read();
  }

  GameLibrary _read() {
    try {
      return GameLibrary.parse(_file?.readAsStringSync() ?? '');
    } on FileSystemException {
      return GameLibrary.empty;
    }
  }

  void setProfile(String id, GameProfile profile) =>
      _change((library) => library.withProfile(id, profile));

  void setHandle(GameHandle handle) =>
      _change((library) => library.withHandle(handle));

  void setCustomStats(GameStatsLook look) =>
      _change((library) => library.withCustomStats(look));

  void setPad(String id, GamePad pad) =>
      _change((library) => library.withPad(id, pad));

  void setStartingPad(GamePad pad) =>
      _change((library) => library.withStartingPad(pad));

  void setStatsSpot(GameStatsSpot spot) =>
      _change((library) => library.withStatsSpot(spot));

  void _change(GameLibrary Function(GameLibrary library) change) {
    // From the file, not the state: Phone Settings may just have written.
    final next = change(_read());
    state = next;
    final file = _file;
    if (file == null) return;
    try {
      final aside = File('${file.path}.shell');
      aside.writeAsStringSync(next.encode(), flush: true);
      aside.renameSync(file.path);
    } on FileSystemException {
      // It holds until the shell restarts.
    }
  }
}

/// The app a window belongs to.
DesktopApp? _appOf(String windowAppId, Iterable<DesktopApp> apps) {
  final id = _plain(windowAppId);
  // Named after their number; their entry has Steam start that.
  if (RegExp(r'^steam_app_(\d+)$').firstMatch(id)?.group(1) case final game?) {
    final starts = RegExp('steam://(?:rungameid|run|launch)/$game(?!\\d)');
    for (final app in apps) {
      if (starts.hasMatch(app.exec)) return app;
    }
  }
  for (final app in apps) {
    if (_plain(app.id) == id || app.startupWmClass?.toLowerCase() == id) {
      return app;
    }
  }
  return null;
}

String _plain(String id) =>
    id.toLowerCase().replaceFirst(RegExp(r'\.desktop$'), '');

/// The app in front on an unlocked phone, with what its entry says.
final _frontAppProvider = Provider<DesktopApp?>((ref) {
  final appId = ref.watch(
    referenceShellProvider.select((s) => s.primaryWindow?.appId),
  );
  return appId == null ? null : ref.watch(_appProvider(appId));
});

/// The app whose windows call themselves so.
final _appProvider = Provider.autoDispose.family<DesktopApp?, String>((
  ref,
  appId,
) {
  final known = ref.watch(homeGridControllerProvider).value?.known;
  if (known == null) return null;
  return _appOf(appId, [for (final item in known) ?item.app]);
});

/// The game in front; none while the phone is locked or shows recents.
final gameInFrontProvider = Provider<Game?>((ref) {
  final window = ref.watch(
    referenceShellProvider.select((s) {
      final window = s.primaryWindow;
      return window == null || s.lockLayerVisible || s.overviewVisible
          ? null
          : (window.objectId, window.appId);
    }),
  );
  return window == null ? null : ref.watch(gameOfWindowProvider(window));
});

/// The game a window is, by its object and app ID, in front or not.
final gameOfWindowProvider = Provider.autoDispose.family<Game?, (int, String)>((
  ref,
  window,
) {
  final app = ref.watch(_appProvider(window.$2));
  final android = app?.id.startsWith('larksdroid-') ?? false;
  return gameOf(
    // The name Phone Settings knows it by too: Android's package, or the
    // desktop entry, whatever the window calls itself.
    appId: isSteamGame(window.$2)
        ? window.$2
        : android
        ? app?.startupWmClass ?? window.$2
        : app?.id ?? window.$2,
    windowObjectId: window.$1,
    library: ref.watch(gameLibraryProvider),
    categories: app?.categories ?? const <String>[],
    android: android,
  );
});

/// The resolution each Android game's window came up with, by its object. What
/// is chosen later waits until the game starts again.
final gameStartedResolutionsProvider =
    NotifierProvider<GameStartedResolutions, Map<int, int>>(
      GameStartedResolutions.new,
    );

class GameStartedResolutions extends Notifier<Map<int, int>> {
  @override
  Map<int, int> build() {
    final first = ref.read(gameInFrontProvider);
    ref.listen(gameInFrontProvider, (_, game) {
      if (_new(game)) state = {...state, game!.windowObjectId: _of(game)};
    });
    return {
      if (first != null && first.kind == GameKind.android)
        first.windowObjectId: _of(first),
    };
  }

  bool _new(Game? game) =>
      game != null &&
      game.kind == GameKind.android &&
      !state.containsKey(game.windowObjectId);

  int _of(Game game) =>
      ref.read(gameLibraryProvider).profile(game.id).graphics.resolution;
}

/// What the game in front is played with; null without one.
final gameProfileProvider = Provider<GameProfile?>((ref) {
  final game = ref.watch(gameInFrontProvider);
  if (game == null) return null;
  return ref.watch(gameLibraryProvider.select((l) => l.profile(game.id)));
});

/// What the stats over the game in front tell.
final gameStatsLookProvider = Provider<GameStatsLook>((ref) {
  final level = ref.watch(gameProfileProvider.select((p) => p?.stats));
  return GameStatsLook.of(
    level ?? GameStatsLevel.off,
    ref.watch(gameLibraryProvider).customStats,
  );
});

/// The game's name and icon for the menu.
final gameAppProvider = Provider<DesktopApp?>(
  (ref) => ref.watch(_frontAppProvider),
);
