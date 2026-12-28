import 'dart:io';

import 'package:larks_desktop/src/launcher/icon_art.dart';
import 'package:test/test.dart';

void main() {
  test("an app's uncut icon is shaped, an old one keeps its outline", () {
    final art = IconArt.parse(
      '{"name":"","icons":{"0-a":{"key":"1@","kind":"whole"},'
          '"0-b":{"key":"2@","kind":"none"}}}',
      '/art/apps',
      pack: false,
    );
    expect(art.icons['larksdroid-0-a'], (
      path: '/art/apps/larksdroid-0-a.png',
      kind: IconKind.whole,
      version: '1@',
    ));
    expect(art.icons['larksdroid-0-b'], (
      path: null,
      kind: IconKind.own,
      version: '2@',
    ));
  });

  test('a pack leaves the apps it does not know alone', () {
    final art = IconArt.parse(
      '{"name":"Lines","icons":{"0-a":{"key":"1@3","kind":"plain"},'
          '"0-b":{"key":"2@3","kind":"none"},"0-c":7}}',
      '/art/packs/org.lines',
      pack: true,
    );
    expect(art.icons.keys, ['larksdroid-0-a']);
    expect(art.icons['larksdroid-0-a']!.kind, IconKind.packed);
  });

  test('a broken list is no list', () {
    for (final text in ['', '[]', '{"icons":3}']) {
      expect(IconArt.parse(text, '/a', pack: false).icons, isEmpty);
    }
  });

  test('a theme gives its largest picture, in either order of folders', () {
    final theme = Directory.systemTemp.createTempSync('theme');
    addTearDown(() => theme.deleteSync(recursive: true));
    void file(String path) =>
        File('${theme.path}/$path').createSync(recursive: true);
    file('48x48/apps/firefox.png');
    file('16x16/apps/firefox.png');
    file('scalable/apps/kitty.svg');
    file('apps/64/kitty.svg');
    file('apps/64/dolphin.svg');
    file('apps/48@2x/dolphin.svg');
    file('48x48/actions/edit.png');
    file('48x48/apps/readme.txt');
    expect(themeIcons(theme), {
      'firefox': '${theme.path}/48x48/apps/firefox.png',
      'kitty': '${theme.path}/scalable/apps/kitty.svg',
      'dolphin': '${theme.path}/apps/64/dolphin.svg',
    });
  });
}
