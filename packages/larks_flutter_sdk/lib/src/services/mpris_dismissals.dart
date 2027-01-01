/// Players closed with the X of a media card. Many only pause when they are
/// told to stop (Spotify), so they stay out of sight until they play again.
final class MprisDismissals {
  final _closed = <String, ({DateTime at, bool quiet})>{};

  /// How long a player may take to stop before it counts as playing on.
  static const Duration patience = Duration(seconds: 4);

  Iterable<String> get names => _closed.keys;

  void close(String name, DateTime now) =>
      _closed[name] = (at: now, quiet: false);

  /// Forgets those that are gone.
  void keep(Set<String> present) =>
      _closed.removeWhere((name, _) => !present.contains(name));

  bool hides(String name, DateTime now, {required bool playing}) {
    final entry = _closed[name];
    if (entry == null) return false;
    if (!playing) {
      _closed[name] = (at: entry.at, quiet: true);
      return true;
    }
    if (!entry.quiet && now.difference(entry.at) < patience) return true;
    _closed.remove(name);
    return false;
  }
}
