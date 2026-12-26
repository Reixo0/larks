import 'dart:io';

import 'package:larks_desktop/src/core/state/kept_resolution.dart';
import 'package:test/test.dart';

String settings(int x, int y, [int cx = 2688, int cy = 1216]) =>
    '[/Script/Engine.GameUserSettings]\r\nbUseVSync=False\r\n'
    'ResolutionSizeX=$x\r\nResolutionSizeY=$y\r\n'
    'LastUserConfirmedResolutionSizeX=$cx\r\n'
    'LastUserConfirmedResolutionSizeY=$cy\r\nFullscreenMode=1\r\n';

void main() {
  const screen = (2688, 1216);
  const all = [100, 90, 80, 70, 60, 50];
  String? at(String text, int percent) => withoutKeptResolution(
    text,
    screen: screen,
    percent: percent,
    resolutions: all,
  );

  test('a lowered size goes back up, and nothing else changes', () {
    expect(at(settings(1344, 608), 100), settings(2688, 1216));
    expect(at(settings(1344, 608), 70), settings(1882, 851));
    // Rounded another way.
    expect(at(settings(1880, 852), 100), settings(2688, 1216));
    expect(at(settings(1344, 608, 1344, 608), 100), settings(2688, 1216));
  });

  test('other sizes are the player\'s own', () {
    expect(at(settings(2688, 1216), 100), isNull);
    expect(at(settings(1280, 720), 100), isNull);
    expect(at(settings(1344, 756), 100), isNull);
    // The game lowers itself.
    expect(at(settings(2688, 1216), 50), isNull);
    expect(at(settings(1344, 608), 50), isNull);
    expect(at('ResolutionSizeX=1344', 100), isNull);
    expect(at('', 100), isNull);
  });

  test('the file of the game that starts is put right', () {
    final top = Directory.systemTemp.createTempSync('kept');
    addTearDown(() => top.deleteSync(recursive: true));
    File file(String app) => File(
      '${top.path}/$app/pfx/drive_c/users/steamuser/AppData/Local/'
      'P3R/Saved/Config/WindowsNoEditor/GameUserSettings.ini',
    );
    for (final app in ['1', '2']) {
      file(app)
        ..createSync(recursive: true)
        ..writeAsStringSync(settings(1344, 608));
    }
    for (final app in ['1', '3']) {
      clearKeptResolution(
        top,
        app,
        screen: screen,
        percent: 100,
        resolutions: all,
      );
    }
    expect(file('1').readAsStringSync(), settings(2688, 1216));
    expect(file('2').readAsStringSync(), settings(1344, 608));
    expect(file('1').parent.listSync(), hasLength(1));
  });
}
