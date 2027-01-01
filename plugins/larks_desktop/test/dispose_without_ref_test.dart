import 'dart:io';

import 'package:test/test.dart';

/// `ref` throws once a widget is being taken down, and everything after it in
/// `dispose` is skipped. On the lock screen that left the shade held over every
/// app, taking all touches, until a restart (2027-01-01).
void main() {
  final method = RegExp(
    r'\n  (?:@override\n  )?(?:[\w<>?, ]+ )?(_?\w+)\([^()]*\)\s*'
    r'(?:\{\n(.*?)\n  \}|=>(.*?);)',
    dotAll: true,
  );
  final usesRef = RegExp(r'\bref\s*\.');

  List<String> offenders(String source) {
    final bodies = <String, String>{
      for (final m in method.allMatches(source))
        m[1]!: (m[2] ?? m[3]!).replaceAll(RegExp(r'//.*'), ''),
    };
    final dispose = bodies['dispose'];
    if (dispose == null) return const <String>[];
    return <String>[
      if (usesRef.hasMatch(dispose)) 'dispose',
      for (final call in RegExp(r'\b(_\w+)\(').allMatches(dispose))
        if (usesRef.hasMatch(bodies[call[1]] ?? '')) call[1]!,
    ];
  }

  test('finds ref in dispose and in what it calls', () {
    const direct = '\n  void dispose() {\n    ref.read(a);\n  }\n';
    const called =
        '\n  void _let([double v = 0]) {\n    ref.read(a);\n  }\n'
        '\n  void dispose() {\n    _let();\n  }\n';
    const fine = '\n  void dispose() {\n    // ref.read\n    _a.b();\n  }\n';
    expect(offenders(direct), <String>['dispose']);
    expect(offenders(called), <String>['_let']);
    expect(offenders(fine), isEmpty);
  });

  test('no widget uses ref while it is taken down', () {
    final found = <String>[];
    for (final root in <String>['..', '../../packages']) {
      for (final file in Directory(root).listSync(recursive: true)) {
        if (file is! File ||
            !file.path.endsWith('.dart') ||
            !file.path.contains('/lib/')) {
          continue;
        }
        final source = file.readAsStringSync();
        if (!source.contains('ConsumerState')) continue;
        // One class at a time: a file can hold several.
        for (final part in source.split(RegExp(r'\n(?=(?:\w+ )*class )'))) {
          for (final name in offenders(part)) {
            found.add('${file.path}: $name');
          }
        }
      }
    }
    expect(found, isEmpty);
  });
}
