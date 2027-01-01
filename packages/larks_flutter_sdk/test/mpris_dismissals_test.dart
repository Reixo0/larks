import 'package:larks_flutter_sdk/src/services/mpris_dismissals.dart';
import 'package:test/test.dart';

void main() {
  final start = DateTime(2026);
  DateTime at(int ms) => start.add(Duration(milliseconds: ms));

  test('a player that only pauses stays hidden until it plays again', () {
    final closed = MprisDismissals()..close('a', start);
    expect(closed.hides('a', at(50), playing: true), isTrue);
    expect(closed.hides('a', at(300), playing: false), isTrue);
    expect(closed.hides('a', at(900000), playing: false), isTrue);
    expect(closed.hides('b', at(300), playing: false), isFalse);
    expect(closed.hides('a', at(900100), playing: true), isFalse);
    expect(closed.hides('a', at(900200), playing: false), isFalse);
  });

  test('played again at once, it shows at once', () {
    final closed = MprisDismissals()..close('a', start);
    expect(closed.hides('a', at(300), playing: false), isTrue);
    expect(closed.hides('a', at(600), playing: true), isFalse);
  });

  test('one that will not stop comes back', () {
    final closed = MprisDismissals()..close('a', start);
    expect(closed.hides('a', at(3900), playing: true), isTrue);
    expect(closed.hides('a', at(4100), playing: true), isFalse);
  });

  test('a new player with the same name is not hidden', () {
    final closed = MprisDismissals()
      ..close('a', start)
      ..keep({'b'});
    expect(closed.names, isEmpty);
    expect(closed.hides('a', at(100), playing: false), isFalse);
  });
}
