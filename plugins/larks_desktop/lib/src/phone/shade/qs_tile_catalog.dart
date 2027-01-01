import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart'
    show DesktopApp, appLauncherProvider, homeGridControllerProvider;
import 'package:larks_flutter_sdk/localization.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../core/state/input_deck.dart';
import '../../core/state/airplane.dart';
import '../../core/state/cooling.dart';
import '../../core/state/flashlight.dart';
import '../state/unlock_then.dart';
import '../../core/state/quick_settings.dart';
import '../../core/state/reference_shell_presentation.dart';
import '../../core/state/reference_shell_profile.dart';

import 'connectivity/bluetooth_detail_surface.dart';
import 'connectivity/mobile_data_tile.dart';

import 'screen_record_dialog.dart';
import 'torch_strength_dialog.dart';
import 'quick_settings_dialogs.dart';
import 'quick_settings_editor.dart';
import 'quick_settings_tiles.dart';
import 'qs_tile_icons.dart';
import 'quick_settings_panel.dart' show wifiStatusLabel;

import 'shade_launch.dart'
    show launchEntryFromShade, openPhoneSettingsFromShade;
import '../../core/output/phone_desk.dart';

/// Quick settings' tiles and what they do, for the phone's shade and the
/// desktop's panel.
mixin QsTileCatalog<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// Settings grows out of what was pressed: a tile held, or a dialog's
  /// button (which closes the shade as before).
  void openSettingsPage(String page) =>
      unlocked(() => openPhoneSettingsFromShade(ref, page));

  /// Takes the surface with the tiles away: the shade.
  void closeTiles() =>
      ref.read(referenceShellProvider.notifier).closeQuickSettings();

  /// A tile's details; [page] is the page of Settings they belong to.
  void showTileDialog({
    required String keyName,
    required String debugLabel,
    required Rect origin,
    required Widget Function(QsDialogClose close) builder,
    String? page,
    bool wide = false,
  }) => showQuickSettingsDialog(
    ref,
    keyName: keyName,
    debugLabel: debugLabel,
    origin: origin,
    wide: wide,
    builder: builder,
  );

  /// Starts [app], which a tile stands for.
  void launchTileApp(DesktopApp app) => unawaited(
    launchEntryFromShade(
      ref,
      desktopEntry: app.id,
      start: (requestId, running) async =>
          running != null ||
          await ref
              .read(appLauncherProvider)
              .launch(app, launchRequestId: requestId),
    ),
  );

  void _showInternet(Rect origin, {bool mobile = false}) => showTileDialog(
    keyName: mobile ? 'internet-details' : 'wifi-details',
    debugLabel: mobile ? 'Internet details' : 'Wi-Fi details',
    origin: origin,
    wide: true,
    page: mobile ? 'mobile' : 'wifi',
    builder: internetPanel(openPage: openSettingsPage, mobile: mobile),
  );

  /// Runs [action] now, or on a locked phone once it is unlocked: what the
  /// lock protects (Android's postQSRunnableDismissingKeyguard). Simple
  /// toggles (Bluetooth, flashlight, rotation, Do Not Disturb, the power
  /// profile) work over the lock screen, as on Android.
  /// Runs [action] after unlocking (for opening Settings, apps, editor).
  void unlocked(VoidCallback action) =>
      ref.read(unlockThenProvider.notifier).run(action);

  /// Runs a secure QS tile action: requires unlock on the lock screen when
  /// EvolutionX's `qstile_requires_unlocking` is enabled.
  void _secureTile(VoidCallback action) {
    if (!ref
        .read(shellSettingsProvider)
        .quickSettings
        .secureTilesRequireUnlock) {
      action();
      return;
    }
    ref.read(unlockThenProvider.notifier).run(action);
  }

  /// VpnTile.showConnectDialogOrDisconnect: disconnects a running VPN;
  /// otherwise connects the only one, or lists them in "Connect to VPN"
  /// as the shade collapses.
  Future<void> _vpnTap() async {
    final network = ref.read(networkConnectivityProvider.notifier);
    if (ref.read(networkConnectivityProvider).snapshot.vpnActive) {
      await network.toggleVpn();
      return;
    }
    final profiles = await network.vpnProfiles();
    if (!mounted || profiles.isEmpty) return;
    if (profiles.length == 1) {
      await network.setVpnProfile(profiles.single.path, true);
      return;
    }
    // The shade collapses first: the dialog's layer would hold the shade's
    // frames back while it shows, and the shade would vanish in place.
    closeTiles();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    showTileDialog(
      keyName: 'vpn-connect',
      debugLabel: 'Connect to VPN',
      // A plain AlertDialog: it grows from the middle, not the tile.
      origin: Rect.zero,
      builder: (close) => QuickSettingsVpnConnectDialog(
        profiles: profiles,
        onCancel: close.call,
        onPick: (profile) {
          close();
          unawaited(network.setVpnProfile(profile.path, true));
        },
      ),
    );
  }

  /// A dialog over a locked phone asks for the unlock instead.
  bool askUnlock() {
    if (!ref
        .read(shellSettingsProvider)
        .quickSettings
        .secureTilesRequireUnlock) {
      return false;
    }
    final gate = ref.read(unlockThenProvider.notifier);
    if (!gate.locked) return false;
    gate.run();
    return true;
  }

  /// ic_qs_compass (EvolutionX, from crDroid).
  static const String _compassIcon =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path '
      'fill="#fff" fill-rule="evenodd" d="M25.9,3.3l7.8,19.1c0.4,1,0.4,2.2,0,'
      '3.3l-7.8,19.1c-0.7,1.7-3.1,1.7-3.8,0l-7.8-19.1c-0.4-1-0.4-2.2,0-3.3'
      'l7.8-19.1C22.8,1.6,25.2,1.6,25.9,3.3Z M24,20c-2.2,0-4,1.8-4,4s1.8,4,4,4'
      's4-1.8,4-4S26.2,20,24,20z M26,14v-4c0-1.1-0.9-2-2-2s-2,0.9-2,2v4c0,1.1,'
      '0.9,2,2,2S26,15.1,26,14z"/></svg>';

  /// CompassTile's label: the heading while on, "Compass" off.
  static String _compassLabel(CompassState compass, AppLocalizations l10n) {
    final heading = compass.heading;
    if (!compass.active) return l10n.quickSettingsCompass;
    if (heading == null) return l10n.quickSettingsCompassInit;
    return l10n.quickSettingsCompassValue(
      heading.toStringAsFixed(0),
      _cardinal(heading),
    );
  }

  /// CompassTile.formatValueWithCardinalDirection's eight directions.
  static String _cardinal(double degrees) {
    const directions = <String>['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return directions[(((degrees - 22.5) % 360) / 45).floor() + 1 & 7];
  }

  static const Set<String> _clockPackages = <String>{
    'com.google.android.deskclock',
    'com.android.deskclock',
  };

  /// The Alarm tile opens the clock app, as AOSP's AlarmTile does.
  void _openClock() => unlocked(() {
    final apps = ref.read(homeGridControllerProvider).value?.known;
    final app = apps
        ?.map((item) => item.app)
        .where((app) => _clockPackages.contains(app?.startupWmClass))
        .firstOrNull;
    if (app == null) return;
    launchTileApp(app);
  });

  /// Every tile this phone can show, for the grid and the editor.
  List<QsTileSpec> qsCatalog(BuildContext context) {
    final ref = this.ref;
    final l10n = context.l10n;
    final profile = ref.watch(
      quickSettingsProvider.select((state) => state.profile),
    );
    final doNotDisturb = ref.watch(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
    );
    final settingsReady =
        ref.watch(shellSettingsSyncStatusProvider).phase ==
        ShellSettingsSyncPhase.ready;
    final rotationLock = ref.watch(rotationLockProvider);
    final recordingAvailable = ref.watch(
      screenRecordingProvider.select((s) => s.available),
    );
    final flashlightAvailable = ref.watch(
      flashlightProvider.select((s) => s.available),
    );
    final presentation = ref.watch(referenceShellPresentationProvider);
    final touchpadAvailable = ref.watch(
      inputDeckProvider.select(
        (deck) => deck.available && deck.touchOutput != null,
      ),
    );
    final singleOutput =
        (ref
                .watch(sceneDisplayLayoutProvider(ShellPart.of(context)))
                ?.outputs
                .length ??
            0) <=
        1;
    final nfc = ref.watch(androidNfcProvider).value ?? -1;
    final compassAvailable = ref.watch(
      compassProvider.select((s) => s.available),
    );
    final cooling = ref.watch(coolingProvider);
    final use24h = localizedClockIs24Hour(context);
    return <QsTileSpec>[
      QsTileSpec(
        id: 'wifi',
        iconSvg: QsTileIcons.wifiOff,
        category: QsTileCategory.connectivity,
        icon: Icons.wifi_rounded,
        label: l10n.commonWifi,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final network = ref.watch(networkConnectivityProvider);
            final networkController = ref.read(
              networkConnectivityProvider.notifier,
            );
            final snapshot = network.snapshot;
            return QuickTile(
              icon: Icons.wifi_rounded,
              iconSvg: !snapshot.wirelessEnabled
                  ? QsTileIcons.wifiOff
                  : snapshot.networks.any((n) => n.connected)
                  ? QsTileIcons.wifiConnected
                  : QsTileIcons.wifiOn,
              onSettings: () => openSettingsPage('wifi'),
              title: l10n.commonWifi,
              subtitle: wifiStatusLabel(network, l10n),
              active: snapshot.wirelessEnabled && snapshot.wifiDeviceAvailable,
              enabled:
                  !network.initializing &&
                  snapshot.serviceAvailable &&
                  snapshot.wifiDeviceAvailable &&
                  snapshot.wirelessHardwareEnabled &&
                  snapshot.radioPermission != NetworkPermission.denied &&
                  !network.radioChanging,
              busy: network.radioChanging,
              wide: wide,
              // Android's Internet tile asks for the unlock.
              onTap: () => _secureTile(networkController.toggleWireless),
              onDetails: (origin) => askUnlock() ? null : _showInternet(origin),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'bluetooth',
        iconSvg: QsTileIcons.bluetoothOff,
        category: QsTileCategory.connectivity,
        icon: Icons.bluetooth_rounded,
        label: l10n.commonBluetooth,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final bluetooth = ref.watch(bluetoothProvider);
            final bluetoothController = ref.read(bluetoothProvider.notifier);
            return QuickTile(
              icon: Icons.bluetooth_rounded,
              iconSvg: bluetooth.powerChanging
                  ? QsTileIcons.bluetoothSearch
                  : !bluetooth.powered
                  ? QsTileIcons.bluetoothOff
                  : bluetooth.devices.any((d) => d.connected)
                  ? QsTileIcons.bluetoothConnected
                  : QsTileIcons.bluetoothOn,
              // BluetoothTile's icons.
              avd: bluetooth.powerChanging
                  ? 'qs_bluetooth_icon_search'
                  : !bluetooth.powered
                  ? 'qs_bluetooth_icon_off'
                  : bluetooth.devices.any((d) => d.connected)
                  ? 'qs_bluetooth_icon_on'
                  : 'qs_bluetooth_icon_disconnected',
              onSettings: () => openSettingsPage('bluetooth'),
              title: l10n.commonBluetooth,
              subtitle: bluetoothStatusLabel(bluetooth, l10n),
              active: bluetooth.powered && bluetooth.available,
              enabled:
                  !bluetooth.initializing &&
                  bluetooth.serviceAvailable &&
                  bluetooth.available &&
                  !bluetooth.powerChanging,
              busy: bluetooth.powerChanging,
              wide: wide,
              onTap: () => _secureTile(bluetoothController.togglePower),
              onDetails: (origin) => askUnlock()
                  ? null
                  : showTileDialog(
                      keyName: 'bluetooth-details',
                      debugLabel: 'Bluetooth details',
                      origin: origin,
                      wide: true,
                      page: 'bluetooth',
                      builder: bluetoothPanel(openPage: openSettingsPage),
                    ),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'airplane',
        iconSvg: QsTileIcons.airplane,
        category: QsTileCategory.connectivity,
        icon: Icons.airplanemode_active_rounded,
        label: l10n.quickSettingsAirplane,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final airplane = ref.watch(airplaneModeProvider);
            return QuickTile(
              icon: Icons.airplanemode_active_rounded,
              iconSvg: QsTileIcons.airplane,
              avd: airplane.on ? 'qs_airplane_icon_on' : 'qs_airplane_icon_off',
              onSettings: () => openSettingsPage('mobile'),
              title: l10n.quickSettingsAirplane,
              active: airplane.on,
              enabled: airplane.available && !airplane.changing,
              busy: airplane.changing,
              wide: wide,
              onTap: () =>
                  _secureTile(ref.read(airplaneModeProvider.notifier).toggle),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'silent',
        iconSvg: QsTileIcons.dndOff,
        category: QsTileCategory.utilities,
        icon: Icons.do_not_disturb_on_rounded,
        label: l10n.quickSettingsDoNotDisturb,
        build: (wide) => QuickTile(
          icon: Icons.do_not_disturb_on_rounded,
          iconSvg: doNotDisturb ? QsTileIcons.dndOn : QsTileIcons.dndOff,
          avd: doNotDisturb ? 'qs_dnd_icon_on' : 'qs_dnd_icon_off',
          onSettings: () => openSettingsPage('notifications'),
          title: l10n.quickSettingsDoNotDisturb,
          active: doNotDisturb,
          enabled: settingsReady,
          wide: wide,
          onTap: ref
              .read(desktopNotificationsProvider.notifier)
              .toggleDoNotDisturb,
        ),
      ),
      if (rotationLock.supported)
        QsTileSpec(
          id: 'rotation',
          iconSvg: QsTileIcons.autoRotate,
          category: QsTileCategory.display,
          icon: Icons.screen_rotation_rounded,
          label: l10n.quickSettingsAutoRotate,
          build: (wide) => QuickTile(
            icon: rotationLock.locked
                ? Icons.screen_lock_rotation_rounded
                : Icons.screen_rotation_rounded,
            iconSvg: QsTileIcons.autoRotate,
            avd: rotationLock.locked
                ? 'qs_auto_rotate_icon_off'
                : 'qs_auto_rotate_icon_on',
            title: l10n.quickSettingsAutoRotate,
            onSettings: () => openSettingsPage('display'),
            active: !rotationLock.locked,
            enabled: !rotationLock.busy,
            busy: rotationLock.busy,
            wide: wide,
            onTap: () => _secureTile(
              () => ref.read(rotationLockProvider.notifier).toggle(),
            ),
          ),
        ),
      QsTileSpec(
        id: 'night_light',
        category: QsTileCategory.display,
        icon: Icons.nightlight_round,
        label: l10n.quickSettingsNightLight,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final on = ref.watch(
              shellSettingsProvider.select((s) => s.display.nightLight),
            );
            final schedule = ref.watch(
              shellSettingsProvider.select((s) => s.display.nightLightSchedule),
            );
            return QuickTile(
              icon: Icons.nightlight_round,
              avd: on ? 'qs_nightlight_icon_on' : 'qs_nightlight_icon_off',
              onSettings: () => openSettingsPage('display.nightlight'),
              title: l10n.quickSettingsNightLight,
              subtitle: _scheduleLabel(schedule, on, l10n, use24h),
              active: on,
              enabled: settingsReady,
              wide: wide,
              onTap: () =>
                  ref.read(shellSettingsProvider.notifier).setNightLight(!on),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'extra_dim',
        category: QsTileCategory.display,
        icon: Icons.brightness_low_rounded,
        label: l10n.quickSettingsExtraDim,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final on = ref.watch(
              shellSettingsProvider.select((s) => s.display.extraDim),
            );
            return QuickTile(
              icon: Icons.brightness_low_rounded,
              avd: on ? 'qs_extra_dim_icon_on' : 'qs_extra_dim_icon_off',
              onSettings: () => openSettingsPage('display.dim'),
              title: l10n.quickSettingsExtraDim,
              active: on,
              enabled: settingsReady,
              wide: wide,
              onTap: () =>
                  ref.read(shellSettingsProvider.notifier).setExtraDim(!on),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'dark_theme',
        category: QsTileCategory.display,
        icon: Icons.contrast_rounded,
        label: l10n.quickSettingsDarkTheme,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final on = ref.watch(
              shellSettingsProvider.select(
                (s) =>
                    s.appearance.colorSchemePreference !=
                    DesktopColorSchemePreference.preferLight,
              ),
            );
            final schedule = ref.watch(
              shellSettingsProvider.select((s) => s.display.darkSchedule),
            );
            return QuickTile(
              icon: Icons.contrast_rounded,
              avd: on
                  ? 'qs_light_dark_theme_icon_on'
                  : 'qs_light_dark_theme_icon_off',
              onSettings: () => openSettingsPage('display.dark'),
              title: l10n.quickSettingsDarkTheme,
              subtitle: _scheduleLabel(schedule, on, l10n, use24h),
              active: on,
              enabled: settingsReady,
              wide: wide,
              onTap: () =>
                  ref.read(shellSettingsProvider.notifier).setDarkTheme(!on),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'power_profile',
        category: QsTileCategory.utilities,
        icon: profileIcon(profile),
        label: profileLabel(profile, l10n),
        build: (wide) => QuickTile(
          icon: profileIcon(profile),
          onSettings: () => openSettingsPage('battery'),
          title: profileLabel(profile, l10n),
          active: profile != PowerProfile.balanced,
          wide: wide,
          onTap: () => _secureTile(
            ref.read(quickSettingsProvider.notifier).cycleProfile,
          ),
        ),
      ),
      if (flashlightAvailable)
        QsTileSpec(
          id: 'flashlight',
          iconSvg: QsTileIcons.flashlightOff,
          category: QsTileCategory.utilities,
          icon: Icons.flashlight_on_rounded,
          label: l10n.quickSettingsFlashlight,
          build: (wide) => Consumer(
            builder: (context, ref, _) {
              final flashlight = ref.watch(flashlightProvider);
              return QuickTile(
                icon: flashlight.on
                    ? Icons.flashlight_on_rounded
                    : Icons.flashlight_off_rounded,
                iconSvg: flashlight.on
                    ? QsTileIcons.flashlightOn
                    : QsTileIcons.flashlightOff,
                avd: flashlight.on
                    ? 'qs_flashlight_icon_on'
                    : 'qs_flashlight_icon_off',
                title: l10n.quickSettingsFlashlight,
                // FlashlightTile with strength control: the level while on.
                subtitle: flashlight.on
                    ? '${(flashlight.percent * 100).round()}%'
                    : null,
                active: flashlight.on,
                wide: wide,
                onTap: () => ref.read(flashlightProvider.notifier).toggle(),
                // A long press opens the strength dialog (FlashlightDialog-
                // Delegate), grown out of the tile.
                onLongDetails: (origin) => showTileDialog(
                  keyName: 'flashlight-strength',
                  debugLabel: 'Flashlight strength',
                  origin: origin,
                  builder: (close) => TorchStrengthDialog(close: close),
                ),
              );
            },
          ),
        ),
      QsTileSpec(
        id: 'battery',
        iconSvg: QsTileIcons.batterySaverOff,
        category: QsTileCategory.utilities,
        icon: Icons.battery_saver_rounded,
        label: l10n.quickSettingsBatterySaver,
        build: (wide) => QuickTile(
          icon: Icons.battery_saver_rounded,
          iconSvg: profile == PowerProfile.powerSave
              ? QsTileIcons.batterySaverOn
              : QsTileIcons.batterySaverOff,
          avd: profile == PowerProfile.powerSave
              ? 'qs_battery_saver_icon_on'
              : 'qs_battery_saver_icon_off',
          onSettings: () => openSettingsPage('battery'),
          title: l10n.quickSettingsBatterySaver,
          active: profile == PowerProfile.powerSave,
          wide: wide,
          onTap: () => ref
              .read(quickSettingsProvider.notifier)
              .setProfile(
                profile == PowerProfile.powerSave
                    ? PowerProfile.balanced
                    : PowerProfile.powerSave,
              ),
        ),
      ),
      QsTileSpec(
        id: 'alarm',
        iconSvg: QsTileIcons.alarm,
        category: QsTileCategory.utilities,
        icon: Icons.alarm_rounded,
        label: l10n.quickSettingsAlarm,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final nextAlarm = ref.watch(nextAlarmProvider).value;
            return QuickTile(
              icon: Icons.alarm_rounded,
              iconSvg: QsTileIcons.alarm,
              title: l10n.quickSettingsAlarm,
              // AOSP AlarmTile: the next alarm as "EHm" (or "Ehma").
              subtitle: nextAlarm == null
                  ? null
                  : DateFormat(use24h ? 'E HH:mm' : 'E h:mm a')
                        .format(nextAlarm),
              active: nextAlarm != null,
              wide: wide,
              onTap: _openClock,
            );
          },
        ),
      ),
      if (compassAvailable)
        QsTileSpec(
          id: 'compass',
          iconSvg: _compassIcon,
          category: QsTileCategory.utilities,
          icon: Icons.explore_rounded,
          label: l10n.quickSettingsCompass,
          build: (wide) => Consumer(
            builder: (context, ref, _) {
              final compass = ref.watch(compassProvider);
              return QuickTile(
                icon: Icons.explore_rounded,
                iconSvg: _compassIcon,
                // CompassTile turns the needle to north.
                iconTurns: -(compass.heading ?? 0) / 360,
                title: _compassLabel(compass, l10n),
                active: compass.active,
                wide: wide,
                onTap: () =>
                    unawaited(ref.read(compassProvider.notifier).toggle()),
              );
            },
          ),
        ),
      for (final part in CoolingPart.values)
        if (cooling.auto(part) case final auto?)
          QsTileSpec(
            id: part == CoolingPart.fan ? 'fan' : 'cooling',
            iconSvg: part == CoolingPart.fan
                ? QsTileIcons.fan
                : QsTileIcons.liquidCooling,
            category: QsTileCategory.utilities,
            icon: part == CoolingPart.fan
                ? Icons.toys_rounded
                : Icons.water_drop_rounded,
            label: part == CoolingPart.fan
                ? l10n.quickSettingsCoolingFan
                : l10n.quickSettingsLiquidCooling,
            build: (wide) => QuickTile(
              icon: part == CoolingPart.fan
                  ? Icons.toys_rounded
                  : Icons.water_drop_rounded,
              iconSvg: part == CoolingPart.fan
                  ? QsTileIcons.fan
                  : QsTileIcons.liquidCooling,
              title: part == CoolingPart.fan
                  ? l10n.quickSettingsCoolingFan
                  : l10n.quickSettingsLiquidCooling,
              // Game Mode's own fan and pump settings win while it runs.
              subtitle: cooling.gameMode
                  ? l10n.quickSettingsGameMode
                  : auto
                  ? l10n.quickSettingsCoolingAuto
                  : l10n.quickSettingsCoolingOff,
              active: auto && !cooling.gameMode,
              enabled: !cooling.gameMode,
              wide: wide,
              onTap: () =>
                  unawaited(ref.read(coolingProvider.notifier).toggle(part)),
            ),
          ),
      if (recordingAvailable)
        QsTileSpec(
          id: 'screen_record',
          iconSvg: QsTileIcons.screenRecordOff,
          category: QsTileCategory.utilities,
          icon: Icons.radio_button_checked_rounded,
          label: l10n.quickSettingsScreenRecording,
          build: (wide) => Consumer(
            builder: (context, ref, _) {
              final recording = ref.watch(screenRecordingProvider);
              return QuickTile(
                icon: recording.recording || recording.countingDown
                    ? Icons.stop_circle_rounded
                    : Icons.radio_button_checked_rounded,
                iconSvg: recording.recording || recording.countingDown
                    ? QsTileIcons.screenRecordOn
                    : QsTileIcons.screenRecordOff,
                avd: recording.recording || recording.countingDown
                    ? 'qs_screen_record_icon_on'
                    : 'qs_screen_record_icon_off',
                title: recording.countingDown
                    ? 'Starting in ${recording.countdownSeconds}...'
                    : recording.recording
                    ? l10n.quickSettingsRecording
                    : l10n.quickSettingsScreenRecording,
                subtitle: recording.countingDown
                    ? 'Tap to cancel'
                    : recording.recording
                    ? 'Tap to stop'
                    : null,
                active: recording.recording || recording.countingDown,
                enabled: !recording.busy,
                busy: recording.busy,
                wide: wide,
                onTap: () {},
                onTapWithOrigin: (origin) {
                  if (recording.countingDown) {
                    ref
                        .read(screenRecordingProvider.notifier)
                        .cancelCountdown();
                    return;
                  }
                  if (recording.recording) {
                    ref.read(screenRecordingProvider.notifier).stop();
                    return;
                  }
                  if (askUnlock()) return;
                  showTileDialog(
                    keyName: 'screen-record',
                    debugLabel: 'Record your screen',
                    origin: origin,
                    builder: (close) => ScreenRecordDialog(
                      close: close,
                      onStart: (options) {
                        close.now();
                        closeTiles();
                        ref
                            .read(screenRecordingProvider.notifier)
                            .startWithOptions(options);
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      QsTileSpec(
        id: 'mobile_data',
        iconSvg: QsTileIcons.cellOff,
        category: QsTileCategory.connectivity,
        icon: Icons.swap_vert_rounded,
        label: l10n.mobileData,
        build: (wide) => MobileDataTile(
          wide: wide,
          onSettings: () => openSettingsPage('mobile'),
          // MobileDataTile: the Internet dialog with the mobile switches.
          onDetails: (origin) =>
              askUnlock() ? null : _showInternet(origin, mobile: true),
        ),
      ),
      QsTileSpec(
        id: 'hotspot',
        iconSvg: QsTileIcons.hotspotOff,
        category: QsTileCategory.connectivity,
        icon: Icons.wifi_tethering_rounded,
        label: l10n.quickSettingsHotspot,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final snapshot = ref.watch(
              networkConnectivityProvider.select((s) => s.snapshot),
            );
            final networkController = ref.read(
              networkConnectivityProvider.notifier,
            );
            return QuickTile(
              icon: Icons.wifi_tethering_rounded,
              iconSvg: snapshot.hotspotActive
                  ? QsTileIcons.hotspotOn
                  : QsTileIcons.hotspotOff,
              avd: snapshot.hotspotActive
                  ? 'qs_hotspot_icon_on'
                  : 'qs_hotspot_icon_off',
              onSettings: () => openSettingsPage('hotspot'),
              title: l10n.quickSettingsHotspot,
              // AOSP HotspotTile: the connected devices while on.
              subtitle: snapshot.hotspotActive
                  ? l10n.quickSettingsHotspotDevices(
                      snapshot.hotspotClientCount,
                    )
                  : null,
              active: snapshot.hotspotActive,
              enabled:
                  snapshot.serviceAvailable && snapshot.wifiDeviceAvailable,
              wide: wide,
              onTap: () => _secureTile(() async {
                if (!await networkController.toggleHotspot()) {
                  openSettingsPage('hotspot');
                }
              }),
            );
          },
        ),
      ),
      QsTileSpec(
        id: 'vpn',
        iconSvg: QsTileIcons.vpn,
        category: QsTileCategory.connectivity,
        icon: Icons.vpn_key_rounded,
        label: l10n.quickSettingsVpn,
        build: (wide) => Consumer(
          builder: (context, ref, _) {
            final snapshot = ref.watch(
              networkConnectivityProvider.select((s) => s.snapshot),
            );
            return QuickTile(
              icon: Icons.vpn_key_rounded,
              iconSvg: QsTileIcons.vpn,
              // VpnTile: a long press opens VPN settings.
              onSettings: () => openSettingsPage('vpn'),
              title: l10n.quickSettingsVpn,
              subtitle: snapshot.activeVpnName,
              active: snapshot.vpnActive,
              // Unavailable without a VPN to connect.
              enabled:
                  snapshot.serviceAvailable &&
                  (ref.watch(_vpnProfilesProvider).value?.isNotEmpty ?? true),
              wide: wide,
              onTap: () => _secureTile(_vpnTap),
            );
          },
        ),
      ),
      if (nfc >= 0)
        QsTileSpec(
          id: 'nfc',
          iconSvg: QsTileIcons.nfc,
          category: QsTileCategory.connectivity,
          icon: Icons.nfc_rounded,
          label: l10n.quickSettingsNfc,
          build: (wide) => QuickTile(
            icon: Icons.nfc_rounded,
            iconSvg: QsTileIcons.nfc,
            title: l10n.quickSettingsNfc,
            active: nfc == 1,
            wide: wide,
            // NfcTile asks for the unlock.
            onTap: () => unlocked(
              () => unawaited(
                ref.read(androidNfcServiceProvider).setEnabled(nfc != 1),
              ),
            ),
          ),
        ),
      if (touchpadAvailable)
        QsTileSpec(
          id: 'touchpad',
          category: QsTileCategory.display,
          icon: Icons.touch_app_rounded,
          label: l10n.inputDeckTouchpad,
          build: (wide) => QuickTile(
            icon: Icons.touch_app_rounded,
            title: l10n.inputDeckTouchpad,
            active: false,
            wide: wide,
            onTap: () => unlocked(() {
              closeTiles();
              ref.read(inputDeckProvider.notifier).start();
            }),
          ),
        ),
      if (singleOutput)
        QsTileSpec(
          id: 'desktop',
          iconSvg: QsTileIcons.desktop,
          category: QsTileCategory.display,
          icon: Icons.desktop_windows_rounded,
          label: l10n.shellPresentationDesktop,
          build: (wide) => QuickTile(
            icon: Icons.desktop_windows_rounded,
            iconSvg: QsTileIcons.desktop,
            onSettings: () => openSettingsPage('monitor'),
            title: l10n.shellPresentationDesktop,
            active: presentation == ReferenceShellProfile.desktop,
            wide: wide,
            onTap: () => unlocked(() {
              closeTiles();
              ref.read(referenceShellPresentationProvider.notifier).toggle();
            }),
          ),
        ),
    ];
  }
}

/// NightDisplayTile's and UiModeNightTile's second line: when the schedule
/// turns it next.
String? _scheduleLabel(
  DaySchedule schedule,
  bool on,
  AppLocalizations l10n,
  bool use24h,
) {
  String clock(int minutes) =>
      DateFormat(use24h ? 'HH:mm' : 'h:mm a')
          .format(DateTime(2000, 1, 1, 0, minutes));
  return switch (schedule.mode) {
    DayScheduleMode.none => null,
    DayScheduleMode.custom =>
      on
          ? l10n.quickSettingsUntil(clock(schedule.end))
          : l10n.quickSettingsOnAt(clock(schedule.start)),
    DayScheduleMode.sun || DayScheduleMode.sunset || DayScheduleMode.sunrise =>
      on ? l10n.quickSettingsUntilSunrise : l10n.quickSettingsOnAtSunset,
  };
}

/// The saved VPNs, for the VPN tile's availability; read again when a VPN
/// starts or stops.
final _vpnProfilesProvider = FutureProvider.autoDispose<List<VpnProfile>>((
  ref,
) {
  ref.watch(
    networkConnectivityProvider.select(
      (state) => (state.snapshot.vpnActive, state.snapshot.serviceAvailable),
    ),
  );
  return ref.read(networkConnectivityProvider.notifier).vpnProfiles();
});
