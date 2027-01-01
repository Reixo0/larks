import 'package:larks_desktop/src/core/state/adaptive_brightness.dart';
import 'package:larks_desktop/src/core/state/airplane.dart';
import 'package:larks_desktop/src/core/state/cooling.dart';
import 'package:larks_desktop/src/core/state/day_schedules.dart';

import '../launcher/icon_shape.dart';
import 'output/phone_desk.dart';
import '../phone/lock/music_ticker.dart';

import 'package:larks_desktop/src/core/state/notification_groups.dart';
import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_desktop/src/phone/notifications/notification_open.dart';
import 'package:larks_desktop/src/phone/theme/phone_scheme.dart'
    show
        phoneColorScheme,
        phoneDynamicScheme,
        publishMonetPaletteState,
        publishWallpaperSeedsState;

import 'dart:async';

import 'package:larks_flutter_sdk/popups.dart';
import 'package:larks_flutter_sdk/surfaces.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/wallpaper.dart';

typedef LarksPairingSurfaceBuilder = Widget Function(
  BuildContext context,
  VoidCallback close,
);
typedef LarksShellEffect = void Function(WidgetRef ref);

/// Owns process-lifetime synchronization independently of feature UI.
class ShellRuntimeBindings extends ConsumerStatefulWidget {
  const ShellRuntimeBindings({
    super.key,
    required this.child,
    this.pairingSurfaceBuilder,
    this.onLocked,
    this.workArea,
    this.mobilePresentation = false,
    this.deskBeside = false,
  });

  final Widget child;
  final LarksPairingSurfaceBuilder? pairingSurfaceBuilder;
  final LarksShellEffect? onLocked;
  final ShellWorkArea? workArea;
  final bool mobilePresentation;

  /// A monitor runs the desktop shell beside the phone: its windows keep
  /// desktop padding and it locks after its own idle timeout.
  final bool deskBeside;

  @override
  ConsumerState<ShellRuntimeBindings> createState() =>
      _ShellRuntimeBindingsState();
}

class _ShellRuntimeBindingsState extends ConsumerState<ShellRuntimeBindings> {
  @override
  void didUpdateWidget(ShellRuntimeBindings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workArea != widget.workArea ||
        oldWidget.mobilePresentation != widget.mobilePresentation ||
        oldWidget.deskBeside != widget.deskBeside) {
      _scheduleLayoutSync();
    }
    if (oldWidget.mobilePresentation != widget.mobilePresentation ||
        oldWidget.deskBeside != widget.deskBeside) {
      _schedulePowerSync(ref.read(shellSettingsProvider).power);
    }
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      shellSettingsProvider.select(
        (settings) => (settings.layout, settings.taskbar),
      ),
      (_, _) => _scheduleLayoutSync(),
      fireImmediately: true,
    );
    // A second monitor, or another one on the same cable.
    ref.listenManual(phoneDeskProvider, (_, _) => _scheduleLayoutSync());
    ref.listenManual(
      shellSettingsProvider.select((settings) => settings.power),
      (_, power) => _schedulePowerSync(power),
      fireImmediately: true,
    );
    ref.listenManual(
      shellAccentProvider,
      (_, accent) => _scheduleAccentSync(accent),
      fireImmediately: true,
    );
    ref.listenManual(
      shellSettingsProvider.select(
        (settings) => (
          settings.appearance.paletteStyle,
          settings.appearance.paletteContrast,
          settings.appearance.paletteFidelity,
          settings.appearance.paletteTuning,
          settings.appearance.iconShape,
          settings.appearance.colorSchemePreference,
        ),
      ),
      (_, _) => _scheduleAccentSync(ref.read(shellAccentProvider)),
    );
    void publishColors() {
      final seeds = ref.read(wallpaperSeedsProvider);
      unawaited(
        publishWallpaperSeedsState(
          seeds.home,
          seeds.lock,
          contrast: ref.read(shellSettingsProvider).appearance.paletteContrast,
        ),
      );
    }

    ref.listenManual(
      wallpaperSeedsProvider,
      (_, _) => publishColors(),
      fireImmediately: true,
    );
    ref.listenManual(
      shellSettingsProvider.select(
        (settings) => settings.appearance.paletteContrast,
      ),
      (_, _) => publishColors(),
    );
  }

  @override
  Widget build(BuildContext context) {
    // These providers own process-lifetime integrations. Keeping the eager
    // subscriptions here makes that runtime contract explicit.
    ref.watch(referenceShellProvider.select((_) => null));
    ref.watch(desktopNotificationsProvider.select((_) => null));
    // Sets the saved fan and pump choice from the start, not at the first
    // pull of the shade.
    ref.watch(coolingProvider.select((_) => null));
    // Turns Wi-Fi and Bluetooth with airplane mode, also when Phone
    // Settings flipped it while no tile shows.
    ref.watch(airplaneModeProvider.select((_) => null));
    // Night Light, the dark theme's schedule and adaptive brightness run
    // whether or not the shade was ever opened.
    ref.watch(daySchedulesProvider);
    ref.watch(musicTickerProvider);
    ref.watch(adaptiveBrightnessProvider.select((_) => null));
    ref.listen<bool>(
      referenceShellProvider.select((state) => state.lockLayerVisible),
      (_, lockLayerVisible) {
        // Android's lock screen keeps a row only for what was not seen
        // (KeyguardCoordinator's unseen filter): unlocking sees every
        // notification, and what came while the phone was unlocked was
        // seen too, so on the lock screen it waits on the shelf.
        ref.read(desktopNotificationsProvider.notifier).markAllRead();
        if (!lockLayerVisible) {
          openLockNotification(ref);
          return;
        }
        ref.read(lockNotificationOpenProvider.notifier).clear();
        ref.read(shellPopupControllerProvider.notifier).dismissAllImmediately();
        widget.onLocked?.call(ref);
      },
    );
    ref.listen<int?>(
      bluetoothProvider.select((state) => state.pairingRequest?.id),
      (_, requestId) => _presentPairingRequest(requestId),
    );
    return widget.child;
  }

  void _presentPairingRequest(int? requestId) {
    if (requestId == null) {
      return;
    }
    final bluetooth = ref.read(bluetoothProvider.notifier);
    if (ref.read(referenceShellProvider).lockLayerVisible) {
      bluetooth.respondToPairing(accepted: false);
      return;
    }
    final builder = widget.pairingSurfaceBuilder;
    if (builder == null) {
      // A custom shell that omits pairing UI must fail closed.
      bluetooth.respondToPairing(accepted: false);
      return;
    }
    ref
        .read(shellPopupControllerProvider.notifier)
        .show(
          keyName: 'bluetooth-details',
          debugLabel: 'Bluetooth pairing',
          builder: (context, handle) => builder(context, handle.close),
        );
  }

  void _scheduleLayoutSync() {
    scheduleMicrotask(() {
      if (!mounted) {
        return;
      }
      final settings = ref.read(shellSettingsProvider);
      final reservation = widget.workArea?.reserve(settings);
      // Beside a phone the bar belongs on the desk. A choice naming none of
      // the desks, such as the phone's own panel, means all of them.
      final desks = [
        for (final desk
            in ref.read(phoneDeskProvider)?.desks ?? const <DisplayOutput>[])
          desk.name,
      ];
      final chosen = reservation?.outputNames ?? const <String>[];
      final hosts = desks.isEmpty
          ? chosen
          : chosen.any(desks.contains)
          ? chosen.where(desks.contains).toList(growable: false)
          : desks;
      ref
          .read(displayLayoutProvider.notifier)
          .applyShellConfiguration(
            side: reservation?.edge ?? PanelEdge.hidden,
            outputNames: reservation == null ? const [] : hosts,
            systemBarThickness: reservation?.thickness ?? 0,
            oppositeBarThickness: reservation?.oppositeThickness ?? 0,
            // Freely placed windows go right up to the edges.
            maximizePadding: 0,
          );
    });
  }

  void _schedulePowerSync(ShellPowerSettings power) {
    scheduleMicrotask(() {
      if (!mounted) {
        return;
      }
      ref
          .read(larksBridgeProvider)
          .setIdlePolicy(
            powerButtonAction: power.powerButtonAction,
            // A phone locks a set time after its screen goes dark, or never.
            // Beside a desk, the desk's idle timeout locks both screens,
            // unless the phone's screen timeout is "never".
            lockEnabled:
                power.idleLockEnabled &&
                (!widget.mobilePresentation ||
                    (widget.deskBeside && power.idleDpmsEnabled)),
            lockTimeout: Duration(seconds: power.idleLockTimeoutSeconds),
            dpmsEnabled: power.idleDpmsEnabled,
            dpmsTimeout: Duration(seconds: power.idleDpmsTimeoutSeconds),
            suspendEnabled: power.idleSuspendEnabled,
            suspendTimeout: Duration(seconds: power.idleSuspendTimeoutSeconds),
            suspendMode: power.suspendMode,
            lockAfterScreenOff:
                power.idleLockEnabled && widget.mobilePresentation
                ? Duration(seconds: power.screenOffLockDelaySeconds)
                : null,
          );
    });
  }

  void _scheduleAccentSync(WallpaperAccent accent) {
    // Keep the cached portal accent authoritative while wallpaper decoding is
    // still in flight; publishing the fallback would flash the wrong accent.
    if (!accent.isResolved) {
      return;
    }
    scheduleMicrotask(() async {
      if (!mounted) return;
      final appearance = ref.read(shellSettingsProvider).appearance;
      final dark =
          appearance.colorSchemePreference.effectiveBrightness ==
          Brightness.dark;
      final primary = phoneColorScheme(
        phoneDynamicScheme(
          accent.color,
          appearance.paletteStyle,
          dark: dark,
          contrast: appearance.paletteContrast,
          fidelity: appearance.paletteFidelity,
          tuning: appearance.paletteTuning,
        ),
      ).primary;
      await publishMonetPaletteState(
        accent.color,
        appearance.paletteStyle,
        contrast: appearance.paletteContrast,
        fidelity: appearance.paletteFidelity,
        tuning: appearance.paletteTuning,
        iconMask: IconShape.system(appearance.iconShape).mask,
        brightness: dark ? Brightness.dark : Brightness.light,
      );
      if (!mounted) return;
      ref.read(larksBridgeProvider).publishThemeAccent(primary.toARGB32());
    });
  }
}
