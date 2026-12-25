import '../../models/larks_window.dart';
import '../../platform/larks_bridge.dart';
import '../models/desktop_app.dart';
import 'desktop_exec_parser.dart';
import 'window_app_ids.dart';

class AppLauncher {
  const AppLauncher({
    required this._bridge,
    this._execParser = const DesktopExecParser(),
  });

  final LarksBridge _bridge;
  final DesktopExecParser _execParser;

  /// The names [app]'s own windows go by.
  List<String> expectedWindowAppIds(DesktopApp app) =>
      windowAppIds(app, _execParser.parse(app.exec, app));

  /// The windows a launch of [app] may open first: its own, and for a Steam
  /// game Steam's, which opens before the game when Steam was closed.
  List<String> launchWindowAppIds(DesktopApp app) =>
      firstWindowAppIds(app, _execParser.parse(app.exec, app));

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

  String _normalizeIdentity(String value) => value.trim().toLowerCase();
}
