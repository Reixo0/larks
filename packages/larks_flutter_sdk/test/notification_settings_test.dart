import 'package:larks_flutter_sdk/src/models/desktop_notification.dart';
import 'package:larks_flutter_sdk/src/settings/notification_settings.dart';
import 'package:test/test.dart';

DesktopNotification posted({
  DesktopNotificationUrgency urgency = DesktopNotificationUrgency.normal,
  String category = '',
}) => DesktopNotification(
  id: 1,
  sender: '',
  appName: 'app',
  appIcon: '',
  actions: const [],
  desktopEntry: '',
  imagePath: '',
  imageData: null,
  resident: false,
  transient: false,
  suppressSound: false,
  actionIcons: false,
  soundName: '',
  soundFile: '',
  x: 0,
  y: 0,
  hasPosition: false,
  progress: 0,
  hasProgress: false,
  expireTimeoutMs: -1,
  summary: 'summary',
  body: 'body',
  urgency: urgency,
  category: category,
);

void main() {
  final plain = posted();
  final call = posted(category: 'call');
  final message = posted(category: 'msg');
  final alarm = posted(category: 'alarm');
  final critical = posted(urgency: DesktopNotificationUrgency.critical);

  test('everything pops up by default', () {
    const settings = ShellNotificationSettings();
    for (final each in [plain, call, message, alarm, critical]) {
      expect(settings.popsUp(each), isTrue);
    }
  });

  test('off, only calls and what is critical pop up', () {
    const settings = ShellNotificationSettings(headsUp: false);
    expect(settings.popsUp(plain), isFalse);
    expect(settings.popsUp(message), isFalse);
    expect(settings.popsUp(call), isTrue);
    expect(settings.popsUp(critical), isTrue);
  });

  test('less boring keeps calls, alarms and messages', () {
    const settings = ShellNotificationSettings(lessBoringHeadsUp: true);
    expect(settings.popsUp(plain), isFalse);
    expect(settings.popsUp(call), isTrue);
    expect(settings.popsUp(alarm), isTrue);
    expect(settings.popsUp(message), isTrue);
    expect(settings.popsUp(critical), isTrue);
  });

  test('the lock screen and the Dynamic Bar show the rest themselves', () {
    const settings = ShellNotificationSettings();
    expect(settings.popsUp(message, locked: true), isFalse);
    expect(settings.popsUp(call, locked: true), isFalse);
    expect(settings.popsUp(critical, locked: true), isTrue);
    expect(settings.popsUp(message, dynamicBar: true), isFalse);
    expect(settings.popsUp(call, dynamicBar: true), isTrue);
  });

  test('what is saved comes back, and nonsense gives the defaults', () {
    const settings = ShellNotificationSettings(
      headsUp: false,
      compactHeadsUp: true,
      lessBoringHeadsUp: true,
      headsUpTimeout: 9,
      translucent: false,
      translucentLock: false,
      snooze: true,
    );
    expect(ShellNotificationSettings.fromJson(settings.toJson()), settings);
    expect(
      ShellNotificationSettings.fromJson(const {
        'headsUp': 3,
        'headsUpTimeout': 'x',
      }),
      const ShellNotificationSettings(),
    );
    expect(
      ShellNotificationSettings.fromJson(const {
        'headsUpTimeout': 99,
      }).headsUpTimeout,
      10,
    );
  });
}
