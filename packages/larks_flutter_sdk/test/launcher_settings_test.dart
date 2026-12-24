import 'package:larks_flutter_sdk/src/settings/launcher_settings.dart';
import 'package:test/test.dart';

void main() {
  test('nothing saved gives the defaults', () {
    expect(ShellDrawerSettings.fromJson(null), const ShellDrawerSettings());
    expect(ShellFolderSettings.fromJson('x'), const ShellFolderSettings());
    expect(
      ShellHomeLayoutSettings.fromJson(const {}),
      const ShellHomeLayoutSettings(),
    );
  });

  test('what is saved comes back', () {
    const drawer = ShellDrawerSettings(
      columns: 4,
      twoLines: false,
      opacity: 0.25,
      searchBar: false,
      hiddenApps: {'b.desktop', 'a.desktop'},
    );
    expect(ShellDrawerSettings.fromJson(drawer.toJson()), drawer);
    expect(drawer.toJson()['hiddenApps'], ['a.desktop', 'b.desktop']);
    const folder = ShellFolderSettings(columns: 3, rows: 5, opacity: 0.5);
    expect(ShellFolderSettings.fromJson(folder.toJson()), folder);
    const layout = ShellHomeLayoutSettings(
      dockBackground: true,
      sideFactor: 0,
      dockColor: 3,
      dockColorCustom: 0xff336699,
      dockMarginLeft: 5,
      dockMarginBottom: 0,
    );
    expect(ShellHomeLayoutSettings.fromJson(layout.toJson()), layout);
  });

  test('wrong types fall back and numbers stay in range', () {
    final drawer = ShellDrawerSettings.fromJson(const {
      'columns': 40,
      'opacity': double.nan,
      'twoLines': 'yes',
      'hiddenApps': [1, 'a.desktop', null],
    });
    expect(drawer.columns, 10);
    expect(drawer.opacity, 0.5);
    expect(drawer.twoLines, isTrue);
    expect(drawer.hiddenApps, {'a.desktop'});
  });

  test('the home screen options come back and stay in range', () {
    const layout = ShellHomeLayoutSettings(
      doubleTap: 5,
      infiniteScroll: true,
      textColor: 2,
      topShadow: true,
      statusBar: false,
      darkStatusBar: true,
      widgetAnySize: true,
      widgetForceResize: true,
    );
    expect(ShellHomeLayoutSettings.fromJson(layout.toJson()), layout);
    final wild = ShellHomeLayoutSettings.fromJson(const {
      'doubleTap': 99,
      'textColor': -4,
      'statusBar': 'no',
    });
    expect(wild.doubleTap, HomeGesture.values.length - 1);
    expect(wild.textColor, 0);
    expect(wild.statusBar, isTrue);
  });

  test('hidden apps count in equality', () {
    expect(
      const ShellDrawerSettings(hiddenApps: {'a'}) ==
          const ShellDrawerSettings(hiddenApps: {'b'}),
      isFalse,
    );
  });

  test('the home options keep their order and gain what is missing', () {
    expect(HomeOption.ordered(const []), HomeOption.values);
    expect(HomeOption.ordered(const ['apps', 'nonsense', 'apps', 'lock']), [
      HomeOption.apps,
      HomeOption.home,
      HomeOption.system,
      HomeOption.lock,
      HomeOption.wallpaper,
      HomeOption.widgets,
    ]);
    final turned = [for (final row in HomeOption.values.reversed) row.name];
    expect([for (final row in HomeOption.ordered(turned)) row.name], turned);
  });
}
