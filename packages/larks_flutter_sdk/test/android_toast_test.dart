import 'package:dbus/dbus.dart';
import 'package:larks_flutter_sdk/src/services/android_toast.dart';
import 'package:test/test.dart';

void main() {
  List<DBusValue> signal(String text, int bytes) => [
    DBusString(text),
    DBusArray.byte(List<int>.filled(bytes, 7)),
    const DBusUint32(2),
  ];

  test('a toast carries its text, square icon and lines', () {
    final toast = AndroidToast.parse(signal('Copied', 72 * 72 * 4))!;
    expect(toast.text, 'Copied');
    expect(toast.iconSide, 72);
    expect(toast.icon.length, 72 * 72 * 4);
    expect(toast.lines, 2);
  });

  test('an icon that is missing or not square is left out', () {
    expect(AndroidToast.parse(signal('Copied', 0))!.iconSide, 0);
    final odd = AndroidToast.parse(signal('Copied', 20))!;
    expect(odd.iconSide, 0);
    expect(odd.icon, isEmpty);
  });

  test('anything else is no toast', () {
    expect(AndroidToast.parse(signal('', 0)), isNull);
    expect(AndroidToast.parse(const [DBusString('Copied')]), isNull);
  });
}
