import 'package:flutter/material.dart' show ColorScheme, IconData, Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart' show rgbLightsProvider;
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../core/state/game_performance.dart';
import '../../core/state/game_session.dart';
import '../shade/quick_settings_dialogs.dart';
import '../shade/torch_strength_dialog.dart' show M3LevelSlider;
import '../theme/phone_scheme.dart';
import 'game_choices.dart';

/// The performance profile of [game], grown out of its tile.
void showGamePerformancePanel(
  WidgetRef ref, {
  required String game,
  required Rect origin,
  required QsPanelWrap wrap,
}) => showQuickSettingsDialog(
  ref,
  keyName: 'game-performance',
  debugLabel: 'Game performance',
  origin: origin,
  wide: true,
  builder: (close) =>
      wrap(close, _PerformancePanel(game: game, onDone: close.call)),
);

/// Whether any light is on, for a game to dim.
final _lightsOnProvider = FutureProvider.autoDispose<bool>((ref) async {
  final lights = ref.watch(rgbLightsProvider);
  final settings = await lights.load();
  return (await lights.leds()).any((led) => settings.forLed(led).on);
});

String gamePerformanceName(AppLocalizations l10n, GamePerformance mode) =>
    switch (mode) {
      GamePerformance.eco => l10n.gamePowerEco,
      GamePerformance.balanced => l10n.gamePowerBalanced,
      GamePerformance.performance => l10n.gamePowerHigh,
      GamePerformance.max => l10n.gamePowerMax,
      GamePerformance.unlimited => l10n.gamePowerUnlimited,
      GamePerformance.custom => l10n.gamePowerCustom,
    };

IconData gamePerformanceIcon(GamePerformance mode) => switch (mode) {
  GamePerformance.eco => Icons.eco_rounded,
  GamePerformance.balanced => Icons.balance_rounded,
  GamePerformance.performance => Icons.speed_rounded,
  GamePerformance.max => Icons.rocket_launch_rounded,
  GamePerformance.unlimited => Icons.whatshot_rounded,
  GamePerformance.custom => Icons.tune_rounded,
};

class _PerformancePanel extends ConsumerWidget {
  const _PerformancePanel({required this.game, required this.onDone});

  final String game;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final profile = ref.watch(
      gameLibraryProvider.select((library) => library.profile(game)),
    );
    final parts =
        ref.watch(gamePowerPartsProvider).value ?? const GamePowerParts();
    final lightsOn = ref.watch(_lightsOnProvider).value ?? false;
    final limits = profile.limits ?? const GameLimits();
    void set(GameProfile next) =>
        ref.read(gameLibraryProvider.notifier).setProfile(game, next);
    void limit(GameLimits next) => set(profile.copyWith(limits: next));

    final about = {
      GamePerformance.eco: l10n.gamePowerEcoAbout,
      GamePerformance.balanced: l10n.gamePowerBalancedAbout,
      GamePerformance.performance: l10n.gamePowerHighAbout,
      GamePerformance.max: l10n.gamePowerMaxAbout,
      GamePerformance.unlimited: l10n.gamePowerUnlimitedAbout,
      GamePerformance.custom: l10n.gamePowerCustomAbout,
    };
    final custom = profile.performance == GamePerformance.custom;
    final controls = <Widget>[
      if (custom) ...[
        for (final (group, steps) in parts.cpuKhz.indexed)
          if (steps.length > 1)
            _StepSlider(
              title: group == parts.cpuKhz.length - 1 && group > 0
                  ? l10n.gamePowerCpuPrime
                  : l10n.gamePowerCpu,
              steps: steps.length,
              at: nearestStep(steps, limits.cpuMax(group)),
              label: (at) => '${(steps[at] / 1e6).toStringAsFixed(2)} GHz',
              scheme: scheme,
              onChanged: (at) => limit(
                limits.withCpuMax(
                  group,
                  at == steps.length - 1 ? null : steps[at],
                ),
              ),
            ),
        if (parts.gpuHz.length > 1)
          _StepSlider(
            title: l10n.gamePowerGpu,
            steps: parts.gpuHz.length,
            at: nearestStep(parts.gpuHz, limits.gpuMaxHz),
            label: (at) => '${parts.gpuHz[at] ~/ 1000000} MHz',
            scheme: scheme,
            onChanged: (at) => limit(
              limits.withGpuMax(
                at == parts.gpuHz.length - 1 ? null : parts.gpuHz[at],
              ),
            ),
          ),
        if (lightsOn)
          _StepSlider(
            title: l10n.gamePowerLights,
            steps: 11,
            at: (limits.lights * 10).round(),
            label: (at) => '${at * 10}%',
            scheme: scheme,
            onChanged: (at) => limit(limits.withLights(at / 10)),
          ),
        if (parts.fan)
          _Choice(
            title: l10n.quickSettingsCoolingFan,
            modes: gameFanModes,
            chosen: limits.fan,
            onChosen: (mode) => limit(limits.withFan(mode)),
          ),
        if (parts.pump)
          _Choice(
            title: l10n.quickSettingsLiquidCooling,
            modes: gamePumpModes,
            chosen: limits.pump,
            onChosen: (mode) => limit(limits.withPump(mode)),
          ),
      ],
    ];
    final wide = QsDialogPage.wideIn(context);
    return QsDialogPage(
      title: l10n.gameMenuPerformance,
      onDone: onDone,
      rows: [
        GameChoices<GamePerformance>(
          choices: [
            for (final mode in GamePerformance.values)
              if (mode != GamePerformance.unlimited ||
                  parts.unlimited ||
                  mode == profile.performance)
                (
                  value: mode,
                  icon: gamePerformanceIcon(mode),
                  title: gamePerformanceName(l10n, mode),
                  about: about[mode]!,
                ),
          ],
          chosen: profile.performance,
          onChosen: (mode) => set(
            profile.copyWith(
              performance: mode,
              limits: mode == GamePerformance.custom
                  ? profile.limits ?? readStartingLimits()
                  : null,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!wide)
                ...controls
              else
                for (var at = 0; at < controls.length; at += 2)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: controls[at]),
                      const SizedBox(width: 24),
                      Expanded(
                        child: at + 1 < controls.length
                            ? controls[at + 1]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
              GameNote(
                profile.performance == GamePerformance.unlimited
                    ? l10n.gamePowerUnlimitedHeat
                    : l10n.gamePowerHeat,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A slider over steps, with a button at either end for a controller.
class _StepSlider extends StatefulWidget {
  const _StepSlider({
    required this.title,
    required this.steps,
    required this.at,
    required this.label,
    required this.scheme,
    required this.onChanged,
  });

  final String title;
  final int steps;
  final int at;
  final String Function(int at) label;
  final ColorScheme scheme;

  /// Once the finger is off it.
  final ValueChanged<int> onChanged;

  @override
  State<_StepSlider> createState() => _StepSliderState();
}

class _StepSliderState extends State<_StepSlider> {
  int? _held;

  void _end() {
    final held = _held;
    if (held == null) return;
    setState(() => _held = null);
    if (held != widget.at) widget.onChanged(held);
  }

  void _step(int by) {
    final next = (widget.at + by).clamp(0, widget.steps - 1);
    if (next != widget.at) widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = widget.scheme;
    final at = _held ?? widget.at;
    Widget button(IconData icon, String label, int by) => Semantics(
      button: true,
      label: '${widget.title}: $label',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _step(by),
        child: SizedBox.square(
          dimension: 40,
          child: Icon(icon, size: 20, color: scheme.onSurfaceVariant),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(fontSize: 14, color: scheme.onSurface),
                  ),
                ),
                Text(
                  widget.label(at),
                  style: TextStyle(
                    fontSize: 14,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              button(Icons.remove_rounded, context.l10n.gamePowerLower, -1),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: M3LevelSlider(
                    value: at,
                    min: 0,
                    max: widget.steps - 1,
                    scheme: scheme,
                    label: widget.label,
                    onChanged: (next) {
                      if (next == _held) return;
                      Haptic.tick.play();
                      setState(() => _held = next);
                    },
                    onEnd: _end,
                  ),
                ),
              ),
              button(Icons.add_rounded, context.l10n.gamePowerRaise, 1),
            ],
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.modes,
    required this.chosen,
    required this.onChosen,
  });

  final String title;
  final List<String> modes;
  final String chosen;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GamePills(
      title: title,
      pills: [
        for (final mode in modes)
          (
            label: switch (mode) {
              'off' => l10n.gamePowerOff,
              'low' => l10n.gamePowerLow,
              'high' => l10n.gamePowerFanHigh,
              'max' => l10n.gamePowerMax,
              'on' => l10n.gamePowerOn,
              _ => l10n.gamePowerAuto,
            },
            on: mode == chosen,
            onTap: () => onChosen(mode),
          ),
      ],
    );
  }
}
