import 'dart:math' as math;

import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';

import '../core/state/system_level_hud.dart';

import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../core/output/phone_desk.dart';
import '../phone/theme/phone_scheme.dart';

class SystemLevelHudLayer extends ConsumerWidget {
  const SystemLevelHudLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(systemLevelHudProvider);
    final output = _outputFor(ref.watch(deskDisplayLayoutProvider), hud);
    if (hud == null || output == null || !showsTransientOverlay(context, ref)) {
      return const SizedBox.shrink();
    }
    final isBrightness = hud.kind == SystemLevelHudKind.brightness;
    final l10n = context.l10n;
    final area = output.logicalRect;
    final width = math.min(360.0, area.width - 60);
    return Positioned(
      left: area.right - 30 - width,
      top: area.top + 40,
      width: width,
      height: 56,
      child: IgnorePointer(
        child: _LevelPill(
          level: hud.muted ? 0 : hud.level,
          limitReached: hud.limitReached,
          revision: hud.revision,
          visible: hud.visible,
          onDismissed: () => ref
              .read(systemLevelHudProvider.notifier)
              .completeDismissal(hud.revision),
          icon: isBrightness
              ? Icons.brightness_6_rounded
              : _volumeIcon(hud.level, hud.muted),
          semanticLabel: isBrightness
              ? l10n.outputBrightnessSemantics(output.name)
              : l10n.outputVolumeSemantics,
        ),
      ),
    );
  }

  DisplayOutput? _outputFor(DisplayLayout? layout, SystemLevelHudState? hud) {
    if (layout == null || hud == null) {
      return null;
    }
    if (hud.kind == SystemLevelHudKind.audio) {
      return layout.mainOutput;
    }
    for (final output in layout.outputs) {
      if (output.monitorId == hud.monitorId) {
        return output;
      }
    }
    return null;
  }

  IconData _volumeIcon(double level, bool muted) {
    if (muted || level <= 0.01) {
      return Icons.volume_off_rounded;
    }
    if (level < 0.5) {
      return Icons.volume_down_rounded;
    }
    return Icons.volume_up_rounded;
  }
}

/// Android's level bar in a pill at the monitor's top right corner.
class _LevelPill extends StatelessWidget {
  const _LevelPill({
    required this.level,
    required this.limitReached,
    required this.revision,
    required this.visible,
    required this.onDismissed,
    required this.icon,
    required this.semanticLabel,
  });

  final double level;
  final bool limitReached;
  final int revision;
  final bool visible;
  final VoidCallback onDismissed;
  final IconData icon;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final theme = ShellTheme.of(context);
    final scheme = phoneSchemeOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: visible ? 1 : 0),
      duration: still ? Duration.zero : Motion.systemLevelHud,
      curve: visible
          ? Motion.md3EmphasizedDecelerate
          : Motion.md3EmphasizedAccelerate,
      onEnd: visible ? null : onDismissed,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, -16 * (1 - progress)),
          child: child,
        ),
      ),
      child: Semantics(
        container: true,
        role: .status,
        hidden: !visible,
        label: semanticLabel,
        value: context.l10n.percentValue((level * 100).round()),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.panelColor(context.shellColors.surfaceContainer),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: level.clamp(0.0, 1.0)),
              duration: still ? Duration.zero : Motion.systemLevelHudValue,
              curve: Motion.md3EmphasizedDecelerate,
              child: _LimitPulse(
                revision: revision,
                active: limitReached,
                child: Icon(icon, size: 20),
              ),
              builder: (context, value, symbol) => LayoutBuilder(
                builder: (context, constraints) {
                  // The icon stands at the right end until the handle comes
                  // near, then on the filled part before it.
                  final rest = (constraints.maxWidth - 4) * (1 - value);
                  final filled = rest < 38;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(
                        painter: _LevelBarPainter(
                          value: value,
                          active: scheme.primary,
                          track: scheme.secondaryContainer,
                        ),
                      ),
                      Positioned(
                        right: filled ? rest + 16 : 6,
                        top: 0,
                        bottom: 0,
                        child: IconTheme(
                          data: IconThemeData(
                            color: filled
                                ? scheme.onPrimary
                                : scheme.onSecondaryContainer,
                          ),
                          child: symbol!,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LimitPulse extends StatelessWidget {
  const _LimitPulse({
    required this.revision,
    required this.active,
    required this.child,
  });

  final int revision;
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Motion.systemLevelHudLimit;
    return TweenAnimationBuilder<double>(
      key: ValueKey<int?>(active ? revision : null),
      tween: Tween<double>(begin: 0, end: active ? 1 : 0),
      duration: duration,
      curve: Curves.easeInOut,
      builder: (context, progress, child) {
        final pulse = math.sin(progress * math.pi);
        return Transform.scale(scale: 1 + pulse * 0.14, child: child);
      },
      child: child,
    );
  }
}

/// The filled part, the upright handle and the rest, with gaps between.
class _LevelBarPainter extends CustomPainter {
  const _LevelBarPainter({
    required this.value,
    required this.active,
    required this.track,
  });

  final double value;
  final Color active;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const handle = 4.0, gap = 6.0;
    const outer = Radius.circular(10), inner = Radius.circular(2);
    final x = (size.width - handle) * value;
    void part(double from, double to, Color color, {required bool first}) {
      if (to - from < 1) return;
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          from,
          0,
          to,
          size.height,
          topLeft: first ? outer : inner,
          bottomLeft: first ? outer : inner,
          topRight: first ? inner : outer,
          bottomRight: first ? inner : outer,
        ),
        Paint()..color = color,
      );
    }

    part(0, x - gap, active, first: true);
    part(x + handle + gap, size.width, track, first: false);
    canvas.drawRRect(
      RRect.fromLTRBR(x, 0, x + handle, size.height, inner),
      Paint()..color = active,
    );
  }

  @override
  bool shouldRepaint(_LevelBarPainter old) =>
      old.value != value || old.active != active || old.track != track;
}
