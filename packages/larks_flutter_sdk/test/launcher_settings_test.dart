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
    const layout = ShellHomeLayoutSettings(dockBackground: true, sideFactor: 0);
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

  test('hidden apps count in equality', () {
    expect(
      const ShellDrawerSettings(hiddenApps: {'a'}) ==
          const ShellDrawerSettings(hiddenApps: {'b'}),
      isFalse,
    );
  });
}
