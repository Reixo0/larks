import 'package:larks_flutter_sdk/src/launcher/models/desktop_app.dart';
import 'package:larks_flutter_sdk/src/launcher/services/window_app_ids.dart';
import 'package:test/test.dart';

DesktopApp _app(String name, {String? wmClass, String? icon}) => DesktopApp(
  id: '$name.desktop',
  name: name,
  exec: '',
  desktopPath: '/$name.desktop',
  categories: const <String>['Game'],
  startupWmClass: wmClass,
  icon: icon,
);

void main() {
  final game = _app('Celeste', icon: 'steam_icon_504230');
  const start = <String>['steam', 'steam://rungameid/504230'];

  test('a Steam game is not Steam', () {
    final names = windowAppIds(game, start);
    expect(names, contains('steam_app_504230'));
    expect(names, isNot(contains('steam')));
  });

  test('its launch still accepts the Steam window that opens first', () {
    expect(
      firstWindowAppIds(game, start),
      containsAll(<String>['steam', 'steam_app_504230']),
    );
  });

  test('Steam itself and other apps keep their names', () {
    final steam = _app('steam', wmClass: 'steam');
    expect(windowAppIds(steam, ['/usr/local/bin/steam']), contains('steam'));
    final kitty = _app('terminal');
    const argv = <String>['env', 'A=1', '/usr/bin/kitty'];
    expect(windowAppIds(kitty, argv), contains('kitty'));
    expect(firstWindowAppIds(kitty, argv), windowAppIds(kitty, argv));
  });
}
