import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';

import '../../core/state/game_limits.dart';
import '../../core/state/game_session.dart';
import '../shade/quick_settings_dialogs.dart';
import 'game_choices.dart';

/// The resolution and frame rate of [game], grown out of its
/// tile.
void showGameGraphicsPanel(
  WidgetRef ref, {
  required Game game,
  required Rect origin,
  required VoidCallback onRestart,
  required QsPanelWrap wrap,
}) => showQuickSettingsDialog(
  ref,
  keyName: 'game-graphics',
  debugLabel: 'Game graphics',
  origin: origin,
  wide: true,
  builder: (close) => wrap(
    close,
    _GraphicsPanel(game: game, onRestart: onRestart, onDone: close.call),
  ),
);

/// What the tile says under its name.
String gameGraphicsName(AppLocalizations l10n, GameGraphics graphics) =>
    switch ((graphics.resolution, graphics.fps)) {
      (100, 0) => l10n.gameGraphicsFull,
      (final resolution, 0) => '$resolution%',
      (100, final fps) => l10n.gameGraphicsFps(fps),
      (final resolution, final fps) =>
        '$resolution%, ${l10n.gameGraphicsFps(fps)}',
    };

class _GraphicsPanel extends ConsumerWidget {
  const _GraphicsPanel({
    required this.game,
    required this.onRestart,
    required this.onDone,
  });

  final Game game;
  final VoidCallback onRestart;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final graphics = ref.watch(
      gameLibraryProvider.select((l) => l.profile(game.id).graphics),
    );
    final started = ref.watch(
      gameStartedResolutionsProvider.select((s) => s[game.windowObjectId]),
    );
    final waiting = started != null && started != graphics.resolution;
    void set(GameGraphics next) {
      final library = ref.read(gameLibraryProvider);
      ref
          .read(gameLibraryProvider.notifier)
          .setProfile(
            game.id,
            library.profile(game.id).copyWith(graphics: next),
          );
    }

    return QsDialogPage(
      title: l10n.gameMenuGraphics,
      onDone: onDone,
      rows: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GamePills(
                title: l10n.gameGraphicsFrameRate,
                pills: [
                  for (final fps in GameGraphics.frameRates)
                    (
                      label: fps == 0
                          ? l10n.gameGraphicsNoLimit
                          : l10n.gameGraphicsFps(fps),
                      on: fps == graphics.fps,
                      onTap: () => set(graphics.copyWith(fps: fps)),
                    ),
                ],
              ),
              GameNote(
                game.kind == GameKind.android
                    ? l10n.gameGraphicsFrameRateNote
                    : l10n.gameGraphicsVsyncNote,
              ),
              // Last: its button comes and goes, and moves nothing else to tap.
              GamePills(
                title: l10n.gameGraphicsResolution,
                pills: [
                  for (final percent in GameGraphics.resolutions)
                    (
                      label: '$percent%',
                      on: percent == graphics.resolution,
                      onTap: () => set(graphics.copyWith(resolution: percent)),
                    ),
                ],
              ),
              GameNote(
                waiting
                    ? l10n.gameGraphicsRestartNote
                    : game.keepsStartedResolution
                    ? l10n.gameGraphicsResolutionNote
                    : l10n.gameGraphicsLiveNote,
              ),
              if (waiting)
                GamePills(
                  title: '',
                  pills: [
                    (
                      label: l10n.gameGraphicsRestart,
                      on: true,
                      onTap: onRestart,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
