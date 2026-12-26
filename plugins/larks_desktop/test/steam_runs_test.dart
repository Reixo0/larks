import 'package:larks_desktop/src/core/state/steam_runs.dart';
import 'package:test/test.dart';

void main() {
  int half(String id) => id == 'steam_app_504230' ? 50 : 100;

  test('a game runs from its first process until Steam drops it', () {
    final running = const SteamRuns().after([
      '[2026-12-26 00:50:01] AppID 504230 adding PID 446794 as a tracked '
          'process "/home/alarm/.local/share/Steam"',
    ], half);
    expect(running.games, {'steam_app_504230': 50});
    // Its other processes change nothing, nor does another choice by then.
    final more = running.after([
      '[2026-12-26 00:50:02] AppID 504230 adding PID 446795 as a tracked process',
      '[2026-12-26 01:14:45] AppID 504230 no longer tracking PID 460740, exit code -1',
    ], (_) => 70);
    expect(more.games, {'steam_app_504230': 50});
    expect(
      more.after([
        '[2026-12-26 01:14:45] Remove 504230 from running list',
      ], half).games,
      isEmpty,
    );
  });

  test('nothing runs on once Steam starts anew', () {
    const before = SteamRuns({'steam_app_1': 80});
    expect(
      before.after([
        '[2026-12-26 02:46:31] Client version: 1797911173',
        '[2026-12-26 02:46:40] AppID 2 adding PID 5 as a tracked process',
      ], half).games,
      {'steam_app_2': 100},
    );
  });
}
