/// The games Steam has running, as its `gameprocess_log.txt` tells: it names
/// one before the game's first window shows, and once more when it is over.
class SteamRuns {
  const SteamRuns([this.games = const <String, int>{}]);

  /// By game ID, `steam_app_<AppID>`, the resolution it started with.
  final Map<String, int> games;

  static final _starts = RegExp(r'AppID (\d+) adding PID ');
  static final _ends = RegExp(r'Remove (\d+) from running list');

  /// After these new lines of the log; [resolution] is what a game that
  /// starts now is held to.
  SteamRuns after(Iterable<String> lines, int Function(String id) resolution) {
    final next = {...games};
    for (final line in lines) {
      if (_starts.firstMatch(line)?.group(1) case final app?) {
        final id = 'steam_app_$app';
        next.putIfAbsent(id, () => resolution(id));
      } else if (_ends.firstMatch(line)?.group(1) case final app?) {
        next.remove('steam_app_$app');
      } else if (line.contains('] Client version: ')) {
        // Steam itself started anew: nothing of before runs on.
        next.clear();
      }
    }
    return SteamRuns(next);
  }
}
