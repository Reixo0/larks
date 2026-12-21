import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:larks_flutter_sdk/applications.dart';

void main() {
  late Directory home;

  setUp(() async {
    home = await Directory.systemTemp.createTemp('larks-actions');
    await Directory('${home.path}/applications').create();
  });
  tearDown(() => home.delete(recursive: true));

  Future<DesktopApp> load(String entry, {String lang = 'en_US.UTF-8'}) async {
    await File('${home.path}/applications/larks-actions-test.desktop')
        .writeAsString(entry);
    final apps = await DesktopAppsRepository(
      paths: RuntimePaths(
        environment: {
          'HOME': home.path,
          'XDG_DATA_HOME': home.path,
          'XDG_DATA_DIRS': '${home.path}/none',
          'LANG': lang,
        },
      ),
    ).loadApplications();
    // The system's own entries are listed too.
    return apps.singleWhere((app) => app.id == 'larks-actions-test.desktop');
  }

  test('actions keep the entry order and its language', () async {
    const entry = '''
[Desktop Entry]
Type=Application
Name=Browser
Exec=browser %u
Actions=private;new-window;missing;profile;

[Desktop Action new-window]
Name=New window
Exec=browser --new-window

[Desktop Action profile]
Name=Profiles
Exec=browser --profiles

[Desktop Action private]
Name=Private window
Name[es]=Ventana privada
Exec=browser --private

[Desktop Action unlisted]
Name=Unlisted
Exec=browser --unlisted
''';
    final app = await load(entry, lang: 'es_ES.UTF-8');
    expect(app.exec, 'browser %u');
    expect(app.newWindowExec, 'browser --new-window');
    expect(app.actions.map((action) => action.id), ['private', 'profile']);
    expect(app.actions.first.name, 'Ventana privada');
    expect(app.androidPackage, isNull);
  });

  test('a LarksDroid entry names its Android package', () async {
    final app = await load('''
[Desktop Entry]
Type=Application
Name=Chrome
Exec=/usr/bin/larksdroidctl launch com.android.chrome
X-LarksDroid-Package=com.android.chrome
''');
    expect(app.androidPackage, 'com.android.chrome');
    expect(app.actions, isEmpty);
  });
}
