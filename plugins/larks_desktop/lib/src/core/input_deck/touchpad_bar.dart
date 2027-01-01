import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart';

import '../../phone/game/game_stats_overlay.dart'
    show gameHeatColor, gameHeatIcon;
import '../../phone/shade/quick_settings_editor.dart';
import '../../phone/theme/phone_scheme.dart';
import '../shell_plugin_services.dart';
import '../state/game_stats.dart';

import 'package:larks_flutter_sdk/state.dart' show batteryProvider;

import '../state/input_deck.dart';
import 'input_deck_surface.dart';
import 'touchpad_bar_layout.dart';
import 'touchpad_screen_off.dart';

/// One thing the bar can show: a reading, or a button.
class TouchpadBarItem {
  const TouchpadBarItem({
    required this.id,
    required this.category,
    required this.icon,
    required this.label,
    this.reading,
    this.active = false,
    this.enabled = true,
    this.onTap,
  });

  final String id;
  final QsTileCategory category;
  final IconData icon;
  final String label;
  final DeckReading Function(GameStats stats)? reading;
  final bool active;
  final bool enabled;
  final VoidCallback? onTap;
}

/// [share] fills the ring around the icon, 0 to 1.
typedef DeckReading = ({
  String value,
  String? heat,
  double? share,
  bool slowed,
});

String? _degrees(int? celsius) => celsius == null ? null : '$celsius°';

DeckReading _read(
  String? value, {
  String? heat,
  double? share,
  bool slowed = false,
}) => (value: value ?? '–', heat: heat, share: share, slowed: slowed);

String? _percent(double? share) =>
    share == null ? null : '${(share * 100).round()}%';

/// All the bar can show on this device, placed or not.
List<TouchpadBarItem> touchpadBarItems(
  BuildContext context,
  WidgetRef ref, {
  required bool pointerOpen,
  required VoidCallback onPointer,
}) {
  final l10n = context.l10n;
  final rotation = ref.watch(rotationLockProvider);
  final desk = ref.read(deskServicesProvider);
  return [
    TouchpadBarItem(
      id: 'cpu',
      category: QsTileCategory.stats,
      icon: Icons.memory_rounded,
      label: 'CPU',
      reading: (s) => _read(
        _percent(s.cpuLoad),
        heat: _degrees(s.cpuCelsius),
        share: s.cpuLoad,
        slowed: s.cpuSlowed,
      ),
    ),
    TouchpadBarItem(
      id: 'gpu',
      category: QsTileCategory.stats,
      icon: Icons.view_in_ar_rounded,
      label: 'GPU',
      reading: (s) => _read(
        _percent(s.gpuLoad),
        heat: _degrees(s.gpuCelsius),
        share: s.gpuLoad,
        slowed: s.gpuSlowed,
      ),
    ),
    TouchpadBarItem(
      id: 'battery',
      category: QsTileCategory.stats,
      icon: Icons.battery_full_rounded,
      label: l10n.gameStatsBattery,
      reading: (s) => _read(
        s.batteryPercent == null ? null : '${s.batteryPercent}%',
        heat: _degrees(s.batteryCelsius),
        share: s.batteryPercent == null ? null : s.batteryPercent! / 100,
      ),
    ),
    TouchpadBarItem(
      id: 'heat',
      category: QsTileCategory.stats,
      icon: Icons.thermostat_rounded,
      label: l10n.gameStatsPhone,
      reading: (s) => _read(_degrees(s.skinCelsius)),
    ),
    TouchpadBarItem(
      id: 'power',
      category: QsTileCategory.stats,
      icon: Icons.bolt_rounded,
      label: l10n.gameStatsPower,
      reading: (s) =>
          _read(s.watts == null ? null : '${s.watts!.toStringAsFixed(1)} W'),
    ),
    TouchpadBarItem(
      id: 'memory',
      category: QsTileCategory.stats,
      icon: Icons.developer_board_rounded,
      label: l10n.gameStatsMemory,
      reading: (s) => _read(
        s.usedGigabytes == null
            ? null
            : '${s.usedGigabytes!.toStringAsFixed(1)} GB',
      ),
    ),
    TouchpadBarItem(
      id: 'fan',
      category: QsTileCategory.stats,
      icon: Icons.air_rounded,
      label: l10n.gameStatsFan,
      reading: (s) => _read(s.fanRpm == null ? null : '${s.fanRpm} rpm'),
    ),
    TouchpadBarItem(
      id: 'phone',
      category: QsTileCategory.display,
      icon: Icons.smartphone_rounded,
      label: l10n.touchpadPhoneMode,
      onTap: ref.read(inputDeckProvider.notifier).stop,
    ),
    TouchpadBarItem(
      id: 'screen',
      category: QsTileCategory.display,
      icon: Icons.mobile_off_rounded,
      label: l10n.touchpadScreenOff,
      onTap: () => ref.read(touchpadScreenOffProvider.notifier).set(true),
    ),
    if (rotation.supported)
      TouchpadBarItem(
        id: 'rotation',
        category: QsTileCategory.display,
        icon: rotation.locked
            ? Icons.screen_lock_rotation_rounded
            : Icons.screen_rotation_rounded,
        label: l10n.quickSettingsAutoRotate,
        active: !rotation.locked,
        enabled: !rotation.busy,
        onTap: () => ref.read(rotationLockProvider.notifier).toggle(),
      ),
    TouchpadBarItem(
      id: 'pointer',
      category: QsTileCategory.utilities,
      icon: Icons.mouse_rounded,
      label: l10n.touchpadPointer,
      active: pointerOpen,
      onTap: onPointer,
    ),
    TouchpadBarItem(
      id: 'launcher',
      category: QsTileCategory.utilities,
      icon: Icons.apps_rounded,
      label: l10n.touchpadLauncher,
      onTap: () => desk.current?.toggleLauncher(),
    ),
    TouchpadBarItem(
      id: 'panel',
      category: QsTileCategory.utilities,
      icon: Icons.tune_rounded,
      label: l10n.touchpadPanel,
      onTap: () => desk.current?.toggleDashboard(),
    ),
  ];
}

/// The bar over the touchpad: what the owner placed, and Edit.
class TouchpadBar extends ConsumerWidget {
  const TouchpadBar({required this.items, required this.onEdit, super.key});

  static const double height = 64;

  final List<TouchpadBarItem> items;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = phoneSchemeOf(context);
    final byId = {for (final item in items) item.id: item};
    final placed = [
      for (final slot in ref.watch(touchpadBarLayoutProvider)) ?byId[slot.id],
    ];
    return Container(
      height: height,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                child: Row(
                  children: [
                    for (final (index, item) in placed.indexed)
                      Padding(
                        key: ValueKey(item.id),
                        padding: EdgeInsets.only(left: index == 0 ? 0 : 4),
                        child: item.reading == null
                            ? DeckButton(
                                label: item.label,
                                width: 48,
                                active: item.active,
                                enabled: item.enabled,
                                onTap: item.onTap!,
                                child: Icon(item.icon),
                              )
                            : _Reading(item: item),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          DeckButton(
            label: context.l10n.qsEditTiles,
            width: 48,
            onTap: onEdit,
            child: const Icon(Icons.edit_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class _Reading extends ConsumerWidget {
  const _Reading({required this.item});

  final TouchpadBarItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = phoneSchemeOf(context);
    // Only its own figures redraw it.
    final reading = ref.watch(gameStatsProvider.select(item.reading!));
    final heat = reading.heat;
    final charging =
        item.id == 'battery' &&
        ref.watch(batteryProvider.select((battery) => battery.charging));
    return Semantics(
      label: '${item.label} ${reading.value} ${heat ?? ''}',
      excludeSemantics: true,
      child: RepaintBoundary(
        child: Container(
          height: 48,
          padding: const EdgeInsets.only(left: 6, right: 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              CustomPaint(
                painter: _Ring(
                  share: reading.share,
                  track: scheme.outlineVariant,
                  color: reading.slowed ? gameHeatColor : scheme.primary,
                ),
                child: SizedBox.square(
                  dimension: 34,
                  child: Icon(
                    reading.slowed
                        ? gameHeatIcon
                        : charging
                        ? Icons.battery_charging_full_rounded
                        : item.icon,
                    size: 18,
                    color: reading.slowed
                        ? gameHeatColor
                        : charging
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reading.value,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 15,
                      height: 18 / 15,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: scheme.onSurface,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  Text(
                    heat == null ? item.label : '${item.label} $heat',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      height: 14 / 11,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: scheme.onSurfaceVariant,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring({required this.share, required this.track, required this.color});

  final double? share;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final share = this.share;
    if (share == null) return;
    final bounds = (Offset.zero & size).deflate(2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(bounds, 0, 2 * math.pi, false, line..color = track);
    if (share <= 0) return;
    canvas.drawArc(
      bounds,
      -math.pi / 2,
      2 * math.pi * share.clamp(0.0, 1.0),
      false,
      line..color = color,
    );
  }

  @override
  bool shouldRepaint(_Ring old) =>
      share != old.share || track != old.track || color != old.color;
}
