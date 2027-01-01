import 'package:larks_flutter_sdk/src/settings/taskbar_settings.dart';
import 'package:test/test.dart';

void main() {
  test('nothing saved means the bar as it always was', () {
    final settings = ShellTaskbarSettings.fromJson(null);
    expect(settings, const ShellTaskbarSettings());
    expect(settings.strip, 68);
    expect(settings.shown.map((item) => item.name), [
      'tray',
      'media',
      'clipboard',
      'clock',
      'status',
      'notifications',
      'navigation',
    ]);
  });

  test('settings survive being saved', () {
    final settings = ShellTaskbarSettings.fromJson({
      'layout': 'two',
      'size': 'large',
      'items': {'power': true, 'media': false},
      'order': ['clock', 'clock', 'nonsense', 'tray'],
      'topBarOpacity': 7,
    });
    expect(ShellTaskbarSettings.fromJson(settings.toJson()), settings);
    expect(settings.topBarOpacity, 1);
    expect(settings.order.toSet(), hasLength(TaskbarItem.values.length));
    expect(settings.order.indexOf(TaskbarItem.clock), 0);
    expect(settings.shows(TaskbarItem.power), isTrue);
    expect(settings.shows(TaskbarItem.media), isFalse);
  });

  test('the classic bar neither floats nor docks', () {
    final settings = ShellTaskbarSettings.fromJson({'layout': 'classic'});
    expect(
      (settings.floats, settings.docked, settings.strip),
      (false, false, 56),
    );
  });
}
