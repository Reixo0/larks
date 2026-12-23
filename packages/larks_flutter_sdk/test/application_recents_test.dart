import 'package:larks_flutter_sdk/src/launcher/repositories/application_recents_file.dart';
import 'package:test/test.dart';

void main() {
  test('keeps the times of the entries it keeps', () {
    final read = decodeApplicationRecents(
      encodeApplicationRecents((
        entries: ['a', 'b', 'a'],
        times: {'a': 5, 'gone': 7},
      )),
    );
    expect(read.entries, ['a', 'b']);
    expect(read.times, {'a': 5});
  });

  test('reads a file from before the times', () {
    final read = decodeApplicationRecents('{"version":1,"entries":["a"]}');
    expect(read.entries, ['a']);
    expect(read.times, isEmpty);
    expect(decodeApplicationRecents('{"version":2}').entries, isEmpty);
  });
}
