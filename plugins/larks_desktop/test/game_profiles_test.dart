import 'dart:convert';

import 'package:larks_desktop/src/core/state/game_profiles.dart';
import 'package:test/test.dart';

Game? _of(
  String appId, {
  GameLibrary library = GameLibrary.empty,
  List<String> categories = const <String>[],
  bool android = false,
}) => gameOf(
  appId: appId,
  windowObjectId: 7,
  library: library,
  categories: categories,
  android: android,
);

void main() {
  test('Steam games and apps filed under games are games', () {
    expect(_of('steam_app_1422450')!.kind, GameKind.steam);
    expect(
      _of('dolphin-emu', categories: ['Game', 'Emulator'])!.kind,
      GameKind.linux,
    );
    expect(_of('org.kde.kate', categories: ['Utility']), isNull);
    expect(_of(''), isNull);
  });

  test('Steam itself is a game unless switched off', () {
    final steam = _of('steam.desktop')!;
    expect((steam.id, steam.kind), ('steam', GameKind.steam));
    expect(_of('steamwebhelper')!.id, 'steam');
    final off = GameLibrary.parse('{"games":{"steam":false}}');
    expect(_of('steam', library: off, categories: ['Game']), isNull);
  });

  test('what the owner chose wins', () {
    final library = GameLibrary.parse(
      '{"games":{"com.supercell.brawlstars":true,"steam_app_1":false}}',
    );
    final brawl = _of(
      'com.supercell.brawlstars',
      library: library,
      android: true,
    );
    expect(brawl!.kind, GameKind.android);
    expect(_of('steam_app_1', library: library), isNull);
  });

  test('a .desktop ending is not part of the id', () {
    expect(_of('dolphin-emu.desktop', categories: ['Game'])!.id, 'dolphin-emu');
  });

  test('profiles start with Game Space defaults and survive broken files', () {
    for (final text in ['', '[]', '{"profiles":3}', '{"profiles":{"a":7}}']) {
      expect(GameLibrary.parse(text).profile('a'), const GameProfile());
    }
    final odd = GameLibrary.parse(
      '{"profiles":{"a":{"keepAwake":"yes","notifications":"loud"}}}',
    );
    expect(odd.profile('a'), const GameProfile());
  });

  test('saving a profile keeps everything else in the file', () {
    final library = GameLibrary.parse(
      '{"games":{"b":true},"later":1,"profiles":{"a":{"fps":60},"b":{"keepAwake":true}}}',
    );
    const profile = GameProfile(
      steadyBrightness: false,
      notifications: GameNotifications.danmaku,
    );
    final saved = GameLibrary.parse(library.withProfile('a', profile).encode());
    expect(saved.profile('a'), profile);
    expect(saved.profile('b').keepAwake, isTrue);
    expect(saved.chosen('b'), isTrue);
    final json = jsonDecode(saved.encode()) as Map;
    expect(json['later'], 1);
    expect(((json['profiles'] as Map)['a'] as Map)['fps'], 60);
    expect(library.profile('a'), const GameProfile(), reason: 'unchanged');
  });

  test('Guide stays with Steam in its games', () {
    final steam = _of('steam_app_5');
    final other = _of('dolphin-emu', categories: ['Game']);
    GameMenuStep step(
      GamePadRequest request,
      Game? game, {
      bool open = false,
      bool locked = false,
    }) => gameMenuStep(request, game: game, open: open, locked: locked);
    expect(step(GamePadRequest.guide, steam), GameMenuStep.nothing);
    expect(step(GamePadRequest.guideB, steam), GameMenuStep.open);
    expect(step(GamePadRequest.guide, other), GameMenuStep.open);
    expect(step(GamePadRequest.guideB, other), GameMenuStep.open);
    expect(step(GamePadRequest.guide, null), GameMenuStep.nothing);
    expect(
      step(GamePadRequest.guideB, other, locked: true),
      GameMenuStep.nothing,
    );
    expect(step(GamePadRequest.guide, steam, open: true), GameMenuStep.close);
    expect(step(GamePadRequest.guideB, null, open: true), GameMenuStep.close);
  });

  test('the handle goes to the nearer side and keeps the rest of the file', () {
    expect(GameLibrary.empty.handle, const GameHandle());
    expect(GameHandle.dropped(0.51, 1.4), const GameHandle(right: true, y: 1));
    expect(GameHandle.dropped(0.2, 0.3), const GameHandle(y: 0.3));
    final library = GameLibrary.parse(
      '{"games": {"a": true}, "handle": {"side": "right", "y": "low"}}',
    );
    expect(library.handle, const GameHandle(right: true));
    final moved = GameLibrary.parse(
      library.withHandle(const GameHandle(y: 0.5)).encode(),
    );
    expect(moved.handle, const GameHandle(y: 0.5));
    expect(moved.chosen('a'), isTrue);
  });

  test('graphics are kept for each game, and only known limits', () {
    final library = GameLibrary.empty.withProfile(
      'a.b',
      const GameProfile(graphics: GameGraphics(resolution: 70, fps: 60)),
    );
    final read = GameLibrary.parse(library.encode());
    expect(read.profile('a.b').graphics.resolution, 70);
    expect(read.profile('a.b').graphics.fps, 60);
    expect(read.profile('c.d').graphics.limited, isFalse);
    expect(
      GameGraphics.fromJson(const {'resolution': 5, 'fps': '60'}),
      const GameGraphics(),
    );
  });
}
