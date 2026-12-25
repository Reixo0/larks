import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';

import '../../core/state/game_session.dart';
import '../shade/quick_settings_dialogs.dart';
import 'game_choices.dart';
import 'game_stats_overlay.dart' show gameHeatColor, gameHeatIcon;

/// How much the stats over [game] tell, grown out of their tile.
void showGameStatsPanel(
  WidgetRef ref, {
  required String game,
  required Rect origin,
  required QsPanelWrap wrap,
}) => showQuickSettingsDialog(
  ref,
  keyName: 'game-stats',
  debugLabel: 'Stats overlay',
  origin: origin,
  wide: true,
  builder: (close) => wrap(close, _StatsPanel(game: game, onDone: close.call)),
);

String gameStatsName(AppLocalizations l10n, GameStatsLevel level) =>
    switch (level) {
      GameStatsLevel.off => l10n.gameStatsOff,
      GameStatsLevel.fps => l10n.gameStatsFps,
      GameStatsLevel.bar => l10n.gameStatsBar,
      GameStatsLevel.detailed => l10n.gameStatsDetailed,
      GameStatsLevel.full => l10n.gameStatsFull,
      GameStatsLevel.custom => l10n.gameStatsCustom,
    };

class _StatsPanel extends ConsumerWidget {
  const _StatsPanel({required this.game, required this.onDone});

  final String game;
  final VoidCallback onDone;

  static IconData _icon(GameStatsLevel level) => switch (level) {
    GameStatsLevel.off => Icons.visibility_off_rounded,
    GameStatsLevel.fps => Icons.sixty_fps_rounded,
    GameStatsLevel.bar => Icons.short_text_rounded,
    GameStatsLevel.detailed => Icons.list_rounded,
    GameStatsLevel.full => Icons.query_stats_rounded,
    GameStatsLevel.custom => Icons.tune_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final profile = ref.watch(
      gameLibraryProvider.select((library) => library.profile(game)),
    );
    final about = {
      GameStatsLevel.off: l10n.gameStatsOffAbout,
      GameStatsLevel.fps: l10n.gameStatsFpsAbout,
      GameStatsLevel.bar: l10n.gameStatsBarAbout,
      GameStatsLevel.detailed: l10n.gameStatsDetailedAbout,
      GameStatsLevel.full: l10n.gameStatsFullAbout,
      GameStatsLevel.custom: l10n.gameStatsCustomAbout,
    };
    final custom = ref
        .watch(
          gameLibraryProvider.select(
            (library) =>
                profile.stats == GameStatsLevel.custom ? library : null,
          ),
        )
        ?.customStats;
    void set(GameStatsLook look) =>
        ref.read(gameLibraryProvider.notifier).setCustomStats(look);
    String name(GameStat item) => switch (item) {
      GameStat.fps => l10n.gameStatsFps,
      GameStat.range => l10n.gameStatsRange,
      GameStat.low => '1% low',
      GameStat.cpuLoad => l10n.gameStatsCpuLoad,
      GameStat.cpuClock => l10n.gameStatsCpuClock,
      GameStat.cpuHeat => l10n.gameStatsCpuHeat,
      GameStat.gpuLoad => l10n.gameStatsGpuLoad,
      GameStat.gpuClock => l10n.gameStatsGpuClock,
      GameStat.gpuHeat => l10n.gameStatsGpuHeat,
      GameStat.phoneHeat => l10n.gameStatsPhoneHeat,
      GameStat.power => l10n.gameStatsPower,
      GameStat.battery => l10n.gameStatsBattery,
      GameStat.batteryHeat => l10n.gameStatsBatteryHeat,
      GameStat.memory => l10n.gameStatsMemory,
      GameStat.fan => l10n.gameStatsFan,
      GameStat.frameTime => l10n.gameStatsFrameTime,
      GameStat.graph => l10n.gameStatsGraph,
    };
    return QsDialogPage(
      title: l10n.gameMenuOverlay,
      onDone: onDone,
      rows: [
        GameChoices<GameStatsLevel>(
          choices: [
            for (final level in GameStatsLevel.values)
              (
                value: level,
                icon: _icon(level),
                title: gameStatsName(l10n, level),
                about: about[level]!,
              ),
          ],
          chosen: profile.stats,
          onChosen: (level) => ref
              .read(gameLibraryProvider.notifier)
              .setProfile(game, profile.copyWith(stats: level)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (custom != null) ...[
                GamePills(
                  title: l10n.gameStatsLayout,
                  pills: [
                    for (final line in const [false, true])
                      (
                        label: line ? l10n.gameStatsLine : l10n.gameStatsList,
                        on: custom.line == line,
                        onTap: () => set(custom.inLine(line)),
                      ),
                  ],
                ),
                GamePills(
                  title: l10n.gameStatsShown,
                  pills: [
                    for (final item in GameStat.values)
                      (
                        label: name(item),
                        on: custom.items.contains(item),
                        onTap: () => set(custom.toggled(item)),
                      ),
                  ],
                ),
              ],
              GameNote(
                l10n.gameStatsHeatNote,
                icon: gameHeatIcon,
                iconColor: gameHeatColor,
              ),
              GameNote(l10n.gameStatsHold),
            ],
          ),
        ),
      ],
    );
  }
}
