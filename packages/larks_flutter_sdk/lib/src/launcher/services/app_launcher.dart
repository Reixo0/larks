import 'package:path/path.dart' as p;

import '../../models/larks_window.dart';
import '../../platform/larks_bridge.dart';
import '../models/desktop_app.dart';
import 'desktop_exec_parser.dart';

class AppLauncher {
  const AppLauncher({
    required this._bridge,
    this._execParser = const DesktopExecParser(),
  });

  final LarksBridge _bridge;
  final DesktopExecParser _execParser;

  static const Set<String> _genericIconNames = <String>{
    'application-default',
    'applications-system-symbolic',
    'network-wired',
  };

  List<String> expectedWindowAppIds(DesktopApp app) {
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

    final argv = _execParser.parse(app.exec, app);
    final executable = _executableFrom(argv);
    if (executable != null) {
      add(p.basename(executable));
    }

    return List<String>.unmodifiable(candidates);
  }

  LarksWindow? findOpenWindow(DesktopApp app, Iterable<LarksWindow> windows) {
    final expected = expectedWindowAppIds(app).map(_normalizeIdentity).toSet();
    for (final window in windows) {
      if (window.isUserApp &&
          expected.contains(_normalizeIdentity(window.appId))) {
        return window;
      }
    }
    return null;
  }

  bool usesLegacyTextInput(DesktopApp app) {
    return app.categories.any(
      (category) => category.toLowerCase() == 'terminalemulator',
    );
  }

  Future<bool> launch(DesktopApp app, {int? launchRequestId}) async {
    final argv = _execParser.parse(app.exec, app);
    if (argv.isEmpty) {
      return false;
    }

    return _bridge.launchDesktopApplication(
      app.id,
      argv,
      launchRequestId: launchRequestId,
    );
  }

  /// Starts another window of [app]: its `new-window` action when it has
  /// one, else the app again.
  Future<bool> launchNewWindow(DesktopApp app, {int? launchRequestId}) async {
    final argv = _execParser.parse(app.newWindowExec ?? app.exec, app);
    if (argv.isEmpty) {
      return false;
    }

    return _bridge.launchDesktopApplication(
      app.id,
      argv,
      launchRequestId: launchRequestId,
    );
  }

  /// Runs one of [app]'s own desktop actions.
  Future<bool> launchAction(
    DesktopApp app,
    DesktopAppAction action, {
    int? launchRequestId,
  }) => launchCommand(
    app,
    _execParser.parse(action.exec, app),
    launchRequestId: launchRequestId,
  );

  /// Runs [argv] as [app], such as LarksDroid opening an Android shortcut.
  Future<bool> launchCommand(
    DesktopApp app,
    List<String> argv, {
    int? launchRequestId,
  }) async {
    if (argv.isEmpty) {
      return false;
    }

    return _bridge.launchDesktopApplication(
      app.id,
      argv,
      launchRequestId: launchRequestId,
    );
  }

  String? _executableFrom(List<String> argv) {
    if (argv.isEmpty) {
      return null;
    }
    var index = 0;
    final first = p.basename(argv.first);
    if (first == 'env') {
      index = 1;
      while (index < argv.length) {
        final value = argv[index];
        if (!value.startsWith('-') && !value.contains('=')) {
          break;
        }
        index += 1;
      }
    }
    return index < argv.length ? argv[index] : null;
  }

  String _normalizeIdentity(String value) => value.trim().toLowerCase();
}
