import 'dart:io';

import 'package:test/test.dart';

/// `dart test` has no `dart:ui`, so this reads the drawings as text.
void main() {
  final text = File(
    '../packages/larks_flutter_sdk/lib/src/theme/pointer_shapes.g.dart',
  ).readAsStringSync();

  test('every pointer but the waiting one has a drawing', () {
    final kinds = RegExp(r'^  (\w+),$', multiLine: true)
        .allMatches(
          File(
            '../packages/larks_flutter_sdk/lib/src/theme/pointer_shapes.dart',
          ).readAsStringSync().split('enum ShellCursorKind {')[1].split('}')[0],
        )
        .map((match) => match[1]!)
        .toSet();
    final drawn = RegExp(r'ShellCursorKind\.(\w+): PointerShape')
        .allMatches(text)
        .map((match) => match[1]!)
        .toSet();
    expect(kinds.difference(drawn), {'busy'});
    expect(drawn.difference(kinds), isEmpty);
  });

  test('paths hold only whole absolute steps', () {
    const wants = {'M': 2, 'L': 2, 'C': 6, 'Z': 0};
    final paths = RegExp("PointerInk\\(\\s*0x[0-9A-F]{8},\\s*'([^']+)'")
        .allMatches(text)
        .map((match) => match[1]!);
    expect(paths.length, greaterThan(40));
    for (final path in paths) {
      expect(path.replaceAll(RegExp(r'[MLCZ0-9. -]'), ''), isEmpty);
      for (final step in RegExp('([MLCZ])([^MLCZ]*)').allMatches(path)) {
        final numbers = step[2]!.trim().split(' ').where((n) => n.isNotEmpty);
        expect(numbers.length, wants[step[1]], reason: step[0]);
        for (final number in numbers) {
          expect(double.parse(number), inInclusiveRange(-1, 25));
        }
      }
    }
  });

  test('the waiting pointer has eight dots in every picture', () {
    final frames = RegExp(
      r'^  <int>\[(.*)\],$',
      multiLine: true,
    ).allMatches(text).map((match) => match[1]!.split(', ').length).toList();
    expect(frames, List.filled(88, 8));
  });
}
