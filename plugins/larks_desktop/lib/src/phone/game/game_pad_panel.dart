import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../core/state/game_session.dart';
import '../shade/quick_settings_dialogs.dart';
import '../shade/torch_strength_dialog.dart' show M3LevelSlider;
import '../theme/phone_scheme.dart';
import 'game_choices.dart';
import 'game_pad_link.dart' show controllerConnectedProvider;

/// The on-screen controller of [game], grown out of its tile. [onEdit] puts
/// the menu away and opens the layout.
void showGamePadPanel(
  WidgetRef ref, {
  required String game,
  required Rect origin,
  required VoidCallback onEdit,
  required QsPanelWrap wrap,
}) => showQuickSettingsDialog(
  ref,
  keyName: 'game-pad',
  debugLabel: 'On-screen controller',
  origin: origin,
  wide: true,
  builder: (close) =>
      wrap(close, _PadPanel(game: game, onEdit: onEdit, onDone: close.call)),
);

class _PadPanel extends ConsumerStatefulWidget {
  const _PadPanel({
    required this.game,
    required this.onEdit,
    required this.onDone,
  });

  final String game;
  final VoidCallback onEdit;
  final VoidCallback onDone;

  @override
  ConsumerState<_PadPanel> createState() => _PadPanelState();
}

class _PadPanelState extends ConsumerState<_PadPanel> {
  /// Under the finger; written to the file once it is let go.
  int? _opacity;
  bool _started = false;

  static const _forTriggers = [
    PadButton.l1,
    PadButton.r1,
    PadButton.l2,
    PadButton.r2,
    PadButton.l3,
    PadButton.r3,
    PadButton.a,
    PadButton.b,
    PadButton.x,
    PadButton.y,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final pad = ref.watch(
      gameLibraryProvider.select((library) => library.pad(widget.game)),
    );
    final store = ref.read(gameLibraryProvider.notifier);
    void set(GamePad next) {
      if (_started) setState(() => _started = false);
      store.setPad(widget.game, next);
    }

    final opacity = _opacity ?? (pad.opacity * 100).round();
    return QsDialogPage(
      title: l10n.gameMenuPad,
      onDone: widget.onDone,
      actions: [(label: l10n.gamePadEdit, onTap: widget.onEdit)],
      rows: [
        GameSwitch(
          label: l10n.gamePadShow,
          value: pad.on,
          onChanged: () => set(pad.copyWith(on: !pad.on)),
        ),
        GameSwitch(
          label: l10n.gamePadHides,
          value: pad.hides,
          onChanged: () => set(pad.copyWith(hides: !pad.hides)),
        ),
        if (pad.on && pad.hides && ref.watch(controllerConnectedProvider))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GameNote(l10n.gamePadHidden),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
          child: Row(
            children: [
              Text(l10n.gamePadOpacity, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 16),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: M3LevelSlider(
                    value: opacity,
                    min: (GamePad.leastOpacity * 100).round(),
                    max: 100,
                    scheme: scheme,
                    label: (value) => '$value%',
                    onChanged: (value) => setState(() => _opacity = value),
                    onEnd: () {
                      final chosen = _opacity;
                      if (chosen == null) return;
                      set(pad.copyWith(opacity: chosen / 100));
                      setState(() => _opacity = null);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GamePills(
            title: l10n.gamePadLabels,
            pills: [
              for (final labels in PadLabels.values)
                (
                  label: switch (labels) {
                    PadLabels.xbox => 'Xbox',
                    PadLabels.playstation => 'PlayStation',
                    PadLabels.nintendo => 'Nintendo',
                  },
                  on: pad.labels == labels,
                  onTap: () => set(pad.copyWith(labels: labels)),
                ),
            ],
          ),
        ),
      ],
      side: [
        GameSwitch(
          label: l10n.gamePadVibrate,
          value: pad.vibrate,
          onChanged: () => set(pad.copyWith(vibrate: !pad.vibrate)),
        ),
        GameSwitch(
          label: l10n.gamePadGyro,
          value: pad.gyro,
          onChanged: () => set(pad.copyWith(gyro: !pad.gyro)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final right in const [false, true])
                GamePills(
                  title: right
                      ? l10n.gamePadRightTrigger
                      : l10n.gamePadLeftTrigger,
                  pills: [
                    (
                      label: l10n.gamePadTriggerOff,
                      on:
                          !pad.touches(right: right) &&
                          (right ? pad.rightTrigger : pad.leftTrigger) == null,
                      onTap: () => set(pad.withTrigger(null, right: right)),
                    ),
                    (
                      label: l10n.gamePadTriggerTouch,
                      on: pad.touches(right: right),
                      onTap: () {
                        if (pad.touches(right: right)) return;
                        set(pad.withTouch(right: right));
                      },
                    ),
                    for (final button in _forTriggers)
                      (
                        label: padButtonName(button, pad.labels),
                        on:
                            !pad.touches(right: right) &&
                            (right ? pad.rightTrigger : pad.leftTrigger) ==
                                button,
                        onTap: () => set(pad.withTrigger(button, right: right)),
                      ),
                  ],
                ),
              if (pad.touches(right: false) || pad.touches(right: true))
                GameNote(l10n.gamePadTriggerTouchHint),
            ],
          ),
        ),
      ],
      after: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GamePills(
            title: l10n.gamePadStarting,
            pills: [
              (
                label: _started
                    ? l10n.gamePadStartingDone
                    : l10n.gamePadStartingUse,
                on: _started,
                onTap: () {
                  Haptic.click.play();
                  store.setStartingPad(pad);
                  setState(() => _started = true);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
