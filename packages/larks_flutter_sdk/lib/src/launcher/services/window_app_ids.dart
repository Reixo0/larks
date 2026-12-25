import 'package:path/path.dart' as p;

import '../models/desktop_app.dart';

const Set<String> _genericIconNames = <String>{
  'application-default',
  'applications-system-symbolic',
  'network-wired',
};

final RegExp _steamGameUrl = RegExp(r'^steam://(?:rungameid|run|launch)/(\d+)');

/// The names the windows of [app], started by [argv], go by.
List<String> windowAppIds(DesktopApp app, List<String> argv) {
  final candidates = <String>{};

  void add(String? value) {
    final candidate = value?.trim();
    if (candidate != null && candidate.isNotEmpty) {
      candidates.add(candidate);
    }
  }

  add(app.id);
  if (app.id.toLowerCase().endsWith('.desktop')) {
    add(app.id.substring(0, app.id.length - '.desktop'.length));
  }
  add(app.startupWmClass);

  final icon = app.icon;
  if (icon != null && !_genericIconNames.contains(icon.toLowerCase())) {
    add(icon);
  }

  final steamGame = _steamGameIn(argv);
  // Steam starts a game, but Steam's window is not the game's.
  add(steamGame == null ? _programIn(argv) : 'steam_app_$steamGame');

  return List<String>.unmodifiable(candidates);
}

/// The windows that may open first once [app] is started by [argv]: its own,
/// and for a Steam game Steam's, which opens before the game when Steam was
/// closed.
List<String> firstWindowAppIds(DesktopApp app, List<String> argv) {
  final program = _steamGameIn(argv) == null ? null : _programIn(argv);
  return List<String>.unmodifiable(<String>{
    ...windowAppIds(app, argv),
    ?program,
  });
}

/// The Steam game [argv] asks Steam to start, if any.
String? _steamGameIn(List<String> argv) {
  for (final argument in argv) {
    final match = _steamGameUrl.firstMatch(argument);
    if (match != null) return match.group(1);
  }
  return null;
}

String? _programIn(List<String> argv) {
  if (argv.isEmpty) return null;
  var index = 0;
  if (p.basename(argv.first) == 'env') {
    index = 1;
    while (index < argv.length) {
      final value = argv[index];
      if (!value.startsWith('-') && !value.contains('=')) break;
      index += 1;
    }
  }
  return index < argv.length ? p.basename(argv[index]) : null;
}
