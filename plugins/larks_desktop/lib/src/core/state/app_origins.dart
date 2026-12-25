/// Which app each open app was opened from, as Android's back stack has it:
/// closing an app returns to the app that opened it, and to home when it was
/// opened from home or recents.
class AppOrigins {
  final Map<int, int> _from = <int, int>{};

  /// [app] came to the front by itself, over [from]: an app opened it, or a
  /// notification did. Home in front is null.
  void opened(int app, {required int? from}) {
    if (app == from) return;
    if (from == null) {
      _from.remove(app);
    } else {
      _from[app] = from;
    }
  }

  /// The user picked [app] from home, recents or the row of apps: closing it
  /// leads home.
  void picked(int app) => _from.remove(app);

  /// [app] is gone: the app to return to, or null for home. An app on the way
  /// that closed meanwhile is skipped for the one that opened it.
  int? returnFrom(int app, {required bool Function(int app) isOpen}) {
    final seen = <int>{app};
    var next = _from[app];
    while (next != null && !isOpen(next)) {
      next = seen.add(next) ? _from[next] : null;
    }
    return next;
  }

  /// Forgets apps that nothing open leads back to.
  void retainOpen(bool Function(int app) isOpen) {
    final needed = <int>{};
    for (final app in _from.keys) {
      if (!isOpen(app)) continue;
      int? at = app;
      while (at != null && needed.add(at)) {
        at = _from[at];
      }
    }
    _from.removeWhere((app, _) => !needed.contains(app));
  }
}
