// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get shellPresentationDesktop => 'Desktop view';

  @override
  String get shellPresentationMobile => 'Mobile view';

  @override
  String get homeResizeWidget => 'Resize widget';

  @override
  String get homeFolderDefaultName => 'Folder';

  @override
  String get homeFolderGames => 'Games';

  @override
  String get homeFolderInternet => 'Internet';

  @override
  String get homeFolderOffice => 'Office';

  @override
  String get homeFolderGraphics => 'Graphics';

  @override
  String get homeFolderMedia => 'Media';

  @override
  String get homeFolderDevelopment => 'Development';

  @override
  String get homeFolderEducation => 'Education';

  @override
  String get homeFolderScience => 'Science';

  @override
  String get homeFolderSystem => 'System';

  @override
  String get homeFolderUtilities => 'Utilities';

  @override
  String get homeFolderSettings => 'Settings';

  @override
  String get homeFolderRename => 'Rename folder';

  @override
  String homeFolderApps(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apps',
      one: '1 app',
    );
    return '$name, $_temp0';
  }

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionDismiss => 'Dismiss';

  @override
  String get screenshotSelectionHint =>
      'Drag to select an area · Esc to cancel';

  @override
  String get batteryCapacityUnavailable => '--';

  @override
  String get batteryCharging => 'Charging';

  @override
  String get batteryDischarging => 'Discharging';

  @override
  String get batteryIdle => 'Idle';

  @override
  String batteryLowNotificationBody(int percent) {
    return 'Battery is at $percent%. Connect a charger.';
  }

  @override
  String get batteryLowNotificationTitle => 'Low battery';

  @override
  String get batteryCriticalNotificationTitle => 'Critical battery';

  @override
  String batteryStateAndPercent(String state, int percent) {
    return '$state $percent%';
  }

  @override
  String get batteryTitle => 'Battery';

  @override
  String get bluetoothAllow => 'Allow';

  @override
  String bluetoothAllowPairing(String deviceName) {
    return 'Allow $deviceName to pair?';
  }

  @override
  String get bluetoothAllowService => 'Allow a Bluetooth service?';

  @override
  String bluetoothAvailableSignal(int signal) {
    return 'Available · $signal dBm';
  }

  @override
  String get bluetoothBlocked => 'Blocked';

  @override
  String get bluetoothCloseDetails => 'Close Bluetooth details';

  @override
  String get bluetoothCodeDisplayed => 'Code displayed';

  @override
  String bluetoothConfirmCode(String code) {
    return 'Confirm that both devices display $code.';
  }

  @override
  String bluetoothConfirmDevice(String deviceName) {
    return 'Confirm $deviceName';
  }

  @override
  String bluetoothConnectDeviceStatus(String deviceName, String status) {
    return 'Connect $deviceName, $status';
  }

  @override
  String get bluetoothConnectedConfiguring =>
      'Connected · configuring services';

  @override
  String bluetoothDevicesConnected(int count) {
    return 'Connected devices: $count';
  }

  @override
  String get bluetoothDismissError => 'Dismiss Bluetooth error';

  @override
  String bluetoothEnterPasskey(String deviceName) {
    return 'Enter the passkey for $deviceName';
  }

  @override
  String bluetoothEnterPasskeyOnDevice(String deviceName) {
    return 'Enter this passkey on $deviceName';
  }

  @override
  String bluetoothEnterPin(String deviceName) {
    return 'Enter the PIN for $deviceName';
  }

  @override
  String bluetoothEnterPinOnDevice(String deviceName) {
    return 'Enter this PIN on $deviceName';
  }

  @override
  String get bluetoothLoadingService => 'Loading Bluetooth service…';

  @override
  String get bluetoothNoAdapter => 'No Bluetooth adapter';

  @override
  String get bluetoothNoAdapterDescription =>
      'Larks will enable these controls when an adapter appears.';

  @override
  String get bluetoothNoAdapterShort => 'No adapter';

  @override
  String get bluetoothNoDevices => 'No devices found';

  @override
  String get bluetoothNoDevicesDescription =>
      'Start a scan and make the other device discoverable.';

  @override
  String get bluetoothOff => 'Bluetooth is off';

  @override
  String get bluetoothOffDescription =>
      'Turn it on to see paired and nearby devices.';

  @override
  String get bluetoothOperationFailed =>
      'Bluetooth could not complete the request.';

  @override
  String bluetoothPairDevice(String deviceName) {
    return 'Pair $deviceName';
  }

  @override
  String get bluetoothPairedTrusted => 'Paired · trusted';

  @override
  String get bluetoothPasskey => 'Bluetooth passkey';

  @override
  String get bluetoothPasskeyPrivacy =>
      'The passkey is sent once to BlueZ and is not retained by Larks.';

  @override
  String bluetoothPasskeyProgress(String code, int enteredDigits) {
    return '$code · $enteredDigits of 6 digits entered.';
  }

  @override
  String get bluetoothPasskeyRequirements =>
      'Enter a numeric passkey up to 6 digits.';

  @override
  String get bluetoothPinCode => 'Bluetooth PIN code';

  @override
  String get bluetoothPinPrivacy =>
      'The PIN is sent once to BlueZ and is not retained by Larks.';

  @override
  String get bluetoothPinRequirements =>
      'Enter a PIN containing 1–16 characters.';

  @override
  String get bluetoothRecognizeDevice =>
      'Only continue if you recognize this device.';

  @override
  String get bluetoothReject => 'Reject';

  @override
  String bluetoothRemoveDevice(String deviceName) {
    return 'Remove $deviceName';
  }

  @override
  String get bluetoothSameCode => 'the same code';

  @override
  String get bluetoothScanningDescription =>
      'Nearby devices will appear automatically.';

  @override
  String get bluetoothServiceUnavailable => 'BlueZ is unavailable';

  @override
  String get bluetoothServiceUnavailableDescription =>
      'Bluetooth controls will return when the service starts.';

  @override
  String get bluetoothServiceUnavailableShort => 'Bluetooth unavailable';

  @override
  String get bluetoothStopScanning => 'Stop scanning for Bluetooth devices';

  @override
  String bluetoothStopTrustingDevice(String deviceName) {
    return 'Stop trusting $deviceName';
  }

  @override
  String get bluetoothSubmit => 'Submit';

  @override
  String bluetoothTrustDevice(String deviceName) {
    return 'Trust $deviceName';
  }

  @override
  String bluetoothTrustServiceDevice(String deviceName) {
    return 'Only continue if you trust $deviceName.';
  }

  @override
  String bluetoothWaitingForDevice(String code) {
    return '$code · waiting for the other device.';
  }

  @override
  String get celsiusUnit => '°C';

  @override
  String get chargeProtocolFast => 'FAST';

  @override
  String get chargeProtocolPowerDelivery => 'PD';

  @override
  String get chargeProtocolPps => 'PPS';

  @override
  String get chargeProtocolVooc => 'VOOC';

  @override
  String get clipboardCloseHistory => 'Close clipboard history';

  @override
  String get clipboardClearAll => 'Clear all';

  @override
  String get clipboardDelete => 'Delete';

  @override
  String get clipboardDeleteItem => 'Delete clipboard item';

  @override
  String get clipboardDragToClose =>
      'Drag clipboard tray toward its edge to close';

  @override
  String get clipboardEmptyDescription =>
      'Copy text, an image, or files and they will appear here.';

  @override
  String get clipboardEmptyTitle => 'Nothing captured yet';

  @override
  String get clipboardFileSelection => 'File selection';

  @override
  String get clipboardHistoryLockedDescription =>
      'Clipboard contents stay hidden while the session is locked.';

  @override
  String get clipboardHistoryLockedTitle => 'History is sealed';

  @override
  String get clipboardImageFileThumbnail => 'Image file thumbnail';

  @override
  String get clipboardImagePreview => 'Clipboard image preview';

  @override
  String get clipboardItemHint =>
      'Activate to paste it into the focused app. Drag it to drop it.';

  @override
  String clipboardItemSemantics(String type, String preview) {
    return '$type clipboard item. $preview';
  }

  @override
  String get clipboardPin => 'Pin';

  @override
  String get clipboardPinItem => 'Pin clipboard item';

  @override
  String get clipboardNoSearchResultsDescription =>
      'Try a different word, file type, or application.';

  @override
  String get clipboardNoSearchResultsTitle => 'No echoes found';

  @override
  String get clipboardPreviewUnavailable => 'Preview unavailable';

  @override
  String get clipboardTypeFiles => 'FILES';

  @override
  String get clipboardTypeImage => 'IMAGE';

  @override
  String get clipboardTypeText => 'TEXT';

  @override
  String get clipboardUnpin => 'Unpin';

  @override
  String get clipboardUnpinItem => 'Unpin clipboard item';

  @override
  String get clipboardUnavailableDescription =>
      'The native history service did not answer.';

  @override
  String get clipboardUnavailableTitle => 'Clipboard bridge unavailable';

  @override
  String get commonBluetooth => 'Bluetooth';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonConnecting => 'Connecting…';

  @override
  String get commonError => 'Error';

  @override
  String get commonLimited => 'Limited';

  @override
  String get commonNotConnected => 'Not connected';

  @override
  String get commonOff => 'Off';

  @override
  String get commonOn => 'On';

  @override
  String get commonOnline => 'Online';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonScanning => 'Scanning…';

  @override
  String commonTitleAndBody(String title, String body) {
    return '$title. $body';
  }

  @override
  String get commonUnavailable => 'Unavailable';

  @override
  String get commonVolume => 'Volume';

  @override
  String get commonWifi => 'Wi-Fi';

  @override
  String desktopActivateWindow(String windowTitle) {
    return 'Activate $windowTitle';
  }

  @override
  String get desktopAudioOutputDevicesUnavailable =>
      'Audio output devices are unavailable.';

  @override
  String get desktopAudioOutputDeviceNotConnected => 'Not connected';

  @override
  String get desktopApplicationAudioUnavailable =>
      'Application audio is unavailable.';

  @override
  String get desktopApplicationSuggestionsTitle => 'Suggested';

  @override
  String get desktopCurrentUser => 'User';

  @override
  String get desktopMixerTitle => 'Mixer';

  @override
  String get desktopClearApplicationSearch => 'Clear application search';

  @override
  String desktopConnectDevice(String deviceName) {
    return 'Connect $deviceName';
  }

  @override
  String desktopDisconnectDevice(String deviceName) {
    return 'Disconnect $deviceName';
  }

  @override
  String get desktopLoadingAudioOutputDevices => 'Loading output devices…';

  @override
  String get desktopEnableBluetoothForDevices =>
      'Turn on Bluetooth to see devices.';

  @override
  String get desktopGpuLabel => 'GPU';

  @override
  String get desktopGpuPresetAutomatic => 'Automatic';

  @override
  String get desktopGpuPresetHigh => 'High';

  @override
  String get desktopGpuPresetLow => 'Low';

  @override
  String desktopLaunchApplication(String applicationName) {
    return 'Launch $applicationName';
  }

  @override
  String get desktopLoadingApplications => 'Loading applications…';

  @override
  String get desktopNoApplicationAudio => 'No applications are playing audio.';

  @override
  String get desktopNoAudioOutputDevices => 'No audio output devices found.';

  @override
  String get desktopNoApplicationsFound => 'No applications found';

  @override
  String get desktopOpenNotificationCenter => 'Open notification center';

  @override
  String desktopOpenNotificationCenterUnread(int count) {
    return 'Open notification center · $count unread';
  }

  @override
  String get desktopOpenPowerControls => 'Open power controls';

  @override
  String get desktopPboBalanced => 'Balanced';

  @override
  String get desktopPboLabel => 'PBO';

  @override
  String get desktopPboPerformance => 'Performance';

  @override
  String get desktopPboSilent => 'Silent';

  @override
  String get desktopPowerModesTitle => 'Power modes';

  @override
  String get desktopPowerModesUnavailable => 'Power modes are unavailable.';

  @override
  String get desktopRefreshBluetooth => 'Refresh Bluetooth devices';

  @override
  String get desktopRefreshPowerModes => 'Refresh power modes';

  @override
  String desktopRestoreWindow(String windowTitle) {
    return 'Restore $windowTitle';
  }

  @override
  String get desktopScanBluetooth => 'Scan for Bluetooth devices';

  @override
  String get desktopSelectAudioOutputDevice => 'Select audio output device';

  @override
  String get desktopScanningBluetoothDevices =>
      'Scanning for Bluetooth devices…';

  @override
  String get desktopSearchApplications => 'Search applications';

  @override
  String get desktopSystemProfile => 'System profile';

  @override
  String get desktopSystemProfileBalanced => 'Balanced';

  @override
  String get desktopSystemProfilePerformance => 'Performance';

  @override
  String get desktopSystemProfilePowerSaver => 'Power saver';

  @override
  String get desktopTurnBluetoothOff => 'Turn Bluetooth off';

  @override
  String get desktopTurnBluetoothOn => 'Turn Bluetooth on';

  @override
  String desktopVolumeForApplication(String applicationName) {
    return 'Volume for $applicationName';
  }

  @override
  String frameMilliseconds(String value) {
    return '~$value ms';
  }

  @override
  String get frameMillisecondsUnavailable => '--.- ms';

  @override
  String frameShellPhases(String build, String raster, String gap) {
    return 'UI $build  R $raster  GAP $gap';
  }

  @override
  String frameShellRendering(int refreshRate) {
    return 'SHELL · $refreshRate HZ · RENDER';
  }

  @override
  String frameShellStats(String average, String maximum, int overBudget) {
    return 'AVG $average  MAX $maximum  OVER $overBudget';
  }

  @override
  String get frameShellWaiting => 'SHELL · WAIT';

  @override
  String launchOpeningApplication(String applicationName) {
    return 'Opening $applicationName';
  }

  @override
  String localApplicationNotRegistered(String appId) {
    return 'Local application “$appId” is not registered.';
  }

  @override
  String get lockAuthenticating => 'Authenticating…';

  @override
  String get lockAuthenticationResponse => 'Authentication response';

  @override
  String get lockAuthenticationUnavailable => 'Authentication is unavailable.';

  @override
  String get lockCpuLabel => 'CPU';

  @override
  String get lockDesktopModeEnabled => 'Desktop mode enabled';

  @override
  String get lockDesktopPromptDescription =>
      'Enter your password to unlock this desktop session.';

  @override
  String get lockIndicationCharged => 'Charged';

  @override
  String lockIndicationCharging(int percent) {
    return '$percent% • Charging';
  }

  @override
  String lockIndicationChargingRapidly(int percent) {
    return '$percent% • Charging rapidly';
  }

  @override
  String lockIndicationChargingWirelessly(int percent) {
    return '$percent% • Charging wirelessly';
  }

  @override
  String lockIndicationChargingTime(int percent, String time) {
    return '$percent% • Charging • Full in $time';
  }

  @override
  String lockIndicationChargingRapidlyTime(int percent, String time) {
    return '$percent% • Charging rapidly • Full in $time';
  }

  @override
  String lockIndicationChargingWirelesslyTime(int percent, String time) {
    return '$percent% • Charging wirelessly • Full in $time';
  }

  @override
  String durationShortHoursMinutes(int hours, int minutes) {
    return '$hours hr, $minutes min';
  }

  @override
  String durationShortHours(int hours) {
    return '$hours hr';
  }

  @override
  String durationShortMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get dynamicBarSaver => 'Saver';

  @override
  String get lockIndicationSwipeUp => 'Swipe up to open';

  @override
  String get lockMetricUnavailable => '--';

  @override
  String get lockPamVerified => 'Identity verified';

  @override
  String get lockPasswordObscured => 'Password, obscured';

  @override
  String lockPerformanceMetric(String label, String value) {
    return '$label: $value';
  }

  @override
  String get lockPerformanceStatusLabel => 'Desktop performance status';

  @override
  String get lockPleaseWait => 'Please wait…';

  @override
  String lockRetryInSeconds(int seconds) {
    return 'Try again in $seconds s';
  }

  @override
  String get lockScreenSemanticsLabel => 'Desktop lock screen';

  @override
  String get lockSignInSemantics => 'Sign in to Larks';

  @override
  String lockTemperature(int temperature) {
    return '$temperature°C';
  }

  @override
  String get lockTryAgain => 'Try again';

  @override
  String get lockUnlock => 'Unlock';

  @override
  String get lockUnlockLarks => 'Unlock Larks';

  @override
  String get lockWaitingForAuthentication => 'Waiting for authentication…';

  @override
  String get lockWelcomeBack => 'Welcome back';

  @override
  String longDate(String weekday, int day, String month) {
    return '$weekday $day $month';
  }

  @override
  String get mediaControls => 'Media controls';

  @override
  String get mediaNext => 'Next track';

  @override
  String get mediaNowPlaying => 'Now playing';

  @override
  String get mediaPause => 'Pause';

  @override
  String get mediaPlay => 'Play';

  @override
  String get mediaPrevious => 'Previous track';

  @override
  String get metricCpu => 'CPU';

  @override
  String get monthApril => 'April';

  @override
  String get monthAugust => 'August';

  @override
  String get monthDecember => 'December';

  @override
  String get monthFebruary => 'February';

  @override
  String get monthJanuary => 'January';

  @override
  String get monthJuly => 'July';

  @override
  String get monthJune => 'June';

  @override
  String get monthMarch => 'March';

  @override
  String get monthMay => 'May';

  @override
  String get monthNovember => 'November';

  @override
  String get monthOctober => 'October';

  @override
  String get monthSeptember => 'September';

  @override
  String get notificationDismiss => 'Dismiss notification';

  @override
  String get notificationGeneric => 'Notification';

  @override
  String notificationGroupCollapse(String applicationName) {
    return 'Collapse notifications from $applicationName';
  }

  @override
  String notificationGroupExpand(int count, String applicationName) {
    return 'Show $count notifications from $applicationName';
  }

  @override
  String notificationGroupHeader(String applicationName, int count) {
    return '$applicationName · $count';
  }

  @override
  String notificationMessage(String sender, String text) {
    return '$sender: $text';
  }

  @override
  String get notificationNew => 'New notification';

  @override
  String notificationOpen(String summary) {
    return 'Open $summary';
  }

  @override
  String notificationProgress(int percent) {
    return 'Progress: $percent%';
  }

  @override
  String notificationSemantics(String applicationName, String summary) {
    return '$applicationName: $summary';
  }

  @override
  String notificationSemanticsWithBody(
    String applicationName,
    String summary,
    String body,
  ) {
    return '$applicationName: $summary. $body';
  }

  @override
  String get notificationsAllQuiet => 'All quiet';

  @override
  String get notificationsClearAll => 'Clear all notifications';

  @override
  String get notificationsCloseCenter => 'Close notification center';

  @override
  String get notificationsDisableDoNotDisturb => 'Disable do not disturb';

  @override
  String get notificationsDoNotDisturbSemantics =>
      'Do not disturb is on. Ordinary banners are silent. Critical notifications can still appear.';

  @override
  String get notificationsEmptyDescription =>
      'New notifications will appear here.';

  @override
  String get notificationsEnableDoNotDisturb => 'Enable do not disturb';

  @override
  String get notificationsLoadingPolicy => 'Loading do not disturb policy';

  @override
  String get notificationsLockPrivacy => 'Lock screen notification privacy';

  @override
  String get notificationsNone => 'No notifications';

  @override
  String get notificationsOnLockScreen => 'On lock screen';

  @override
  String get notificationsPreviewFull => 'Full';

  @override
  String get notificationsPreviewHidden => 'Hidden';

  @override
  String notificationsPreviewModeSemantics(String mode) {
    return '$mode lock screen previews';
  }

  @override
  String get notificationsQuietMode =>
      'Quiet mode · critical alerts can bypass';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String notificationsUnread(int count) {
    return 'Unread notifications: $count';
  }

  @override
  String numberValue(int value) {
    return '$value';
  }

  @override
  String get oskArrowDown => 'Down';

  @override
  String get oskArrowUp => 'Up';

  @override
  String get oskBackspace => 'Backspace';

  @override
  String get oskCapsLock => 'Caps lock';

  @override
  String get oskEnter => 'Enter';

  @override
  String get oskLetters => 'Letters';

  @override
  String get oskLettersKey => 'ABC';

  @override
  String get oskMoreSymbols => 'More symbols';

  @override
  String get oskMoreSymbolsKey => '=<';

  @override
  String get oskNumbersAndSymbols => 'Numbers and symbols';

  @override
  String get oskNumbersAndSymbolsKey => '?123';

  @override
  String get oskShift => 'Shift';

  @override
  String get oskSpace => 'Space';

  @override
  String outputBrightnessSemantics(String outputName) {
    return '$outputName brightness';
  }

  @override
  String get outputVolumeSemantics => 'Output volume';

  @override
  String get volumeRolesShow => 'Volume for each kind of sound';

  @override
  String get overviewNoWindows => 'No windows';

  @override
  String get overviewScreenshot => 'Screenshot';

  @override
  String get overviewClear => 'Clear';

  @override
  String get overviewClearAll => 'Clear all';

  @override
  String percentCompact(int percent) {
    return '$percent%';
  }

  @override
  String get percentSign => '%';

  @override
  String percentValue(int percent) {
    return '$percent percent';
  }

  @override
  String get powerActionHibernate => 'Hibernate';

  @override
  String get powerActionHibernateDescription => 'Save the session to disk';

  @override
  String get powerMenuLockdown => 'Lockdown';

  @override
  String get powerMenuTorch => 'Flashlight';

  @override
  String get powerMenuRgbLights => 'RGB lights';

  @override
  String get powerMenuAirplane => 'Airplane mode';

  @override
  String get gameMenuQuit => 'Quit game';

  @override
  String get gameMenuQuitConfirm => 'Tap again to quit';

  @override
  String get gameMenuSteam => 'Back to Steam';

  @override
  String get gameMenuScreenshot => 'Screenshot';

  @override
  String get gameMenuRecord => 'Record screen';

  @override
  String get gameMenuRecordStop => 'Stop recording';

  @override
  String get gameMenuThisGame => 'This game';

  @override
  String get gameMenuBrightness => 'Brightness';

  @override
  String get gameMenuBrightnessSteady => 'Steady';

  @override
  String get gameMenuBrightnessAdaptive => 'Adaptive';

  @override
  String get gameMenuAwake => 'Keep screen on';

  @override
  String get gameMenuNotifications => 'Notifications';

  @override
  String get gameMenuNotificationsPopUp => 'Pop up';

  @override
  String get gameMenuNotificationsText => 'Text';

  @override
  String get gameMenuNotificationsNone => 'None';

  @override
  String get gameMenuPerformance => 'Performance';

  @override
  String get gameMenuEditSubtitle =>
      'Hold a tile to move it, tap it to remove it';

  @override
  String get gameMenuPad => 'Touch controls';

  @override
  String get gameMenuGraphics => 'Graphics';

  @override
  String get gameGraphicsFull => 'No limits';

  @override
  String get gameGraphicsNotSteam => 'In its games';

  @override
  String get gameGraphicsResolution => 'Resolution';

  @override
  String get gameGraphicsResolutionNote =>
      'Lower is easier on the battery and the heat, and less sharp.';

  @override
  String get gameGraphicsLiveNote =>
      'Takes effect at once. Lower is easier on the battery and the heat, and less sharp. An emulator also has a resolution setting of its own.';

  @override
  String get gameGraphicsRestartNote =>
      'The new resolution takes effect when the game starts again. Save first: restarting closes it.';

  @override
  String get gameGraphicsRestart => 'Restart game';

  @override
  String get gameGraphicsFrameRate => 'Frame rate limit';

  @override
  String get gameGraphicsNoLimit => 'No limit';

  @override
  String get gameGraphicsFrameRateNote => 'Takes effect at once.';

  @override
  String get gameGraphicsVsyncNote =>
      'Takes effect at once. If a game draws more than this, turn on V-Sync in its own settings.';

  @override
  String gameGraphicsFps(int fps) {
    return '$fps fps';
  }

  @override
  String get gamePadTriggersOnly => 'Triggers only';

  @override
  String get gamePadTriggerTouch => 'Touches the screen';

  @override
  String get gamePadTriggerTouchHint =>
      'Drag L and R to where they touch under Edit layout.';

  @override
  String get gamePadTouchLeft => 'Left trigger touch';

  @override
  String get gamePadTouchRight => 'Right trigger touch';

  @override
  String get gamePadTouchHint =>
      'Drag it to what the trigger should touch. It does not show while you play. Upright and sideways have their own places.';

  @override
  String get gamePadOn => 'On';

  @override
  String get gamePadOff => 'Off';

  @override
  String get gamePadEdit => 'Edit layout';

  @override
  String get gamePadShow => 'Show in this game';

  @override
  String get gamePadOpacity => 'Opacity';

  @override
  String get gamePadHides => 'Hide with a controller';

  @override
  String get gamePadHidden => 'Hidden now, because a controller is connected.';

  @override
  String get gamePadLabels => 'Button names';

  @override
  String get gamePadVibrate => 'Vibrate when pressed';

  @override
  String get gamePadGyro => 'Motion from the phone';

  @override
  String get gamePadLeftTrigger => 'Left shoulder trigger';

  @override
  String get gamePadRightTrigger => 'Right shoulder trigger';

  @override
  String get gamePadTriggerOff => 'Unchanged';

  @override
  String get gamePadStarting => 'Other games';

  @override
  String get gamePadStartingUse => 'Start new games with this';

  @override
  String get gamePadStartingDone => 'New games start with this';

  @override
  String get gamePadLayout => 'Controller layout';

  @override
  String get gamePadLayoutHint =>
      'Drag a control to move it, tap it to change it. Upright and sideways have their own layout.';

  @override
  String get gamePadAdd => 'Add';

  @override
  String get gamePadAddHint => 'What to add';

  @override
  String get gamePadReset => 'Reset';

  @override
  String get gamePadCancel => 'Cancel';

  @override
  String get gamePadSave => 'Save';

  @override
  String get gamePadSize => 'Size';

  @override
  String get gamePadDpad => 'D-pad';

  @override
  String get gamePadLeftStick => 'Left stick';

  @override
  String get gamePadRightStick => 'Right stick';

  @override
  String get gamePadStickIs => 'Stick';

  @override
  String get gamePadFloating => 'Starts anywhere in its area';

  @override
  String get gamePadFollows => 'Follows the finger';

  @override
  String get gamePadAreaHint =>
      'Drag the round corner to change the size of its area. While you play, the stick only shows under your finger. Add an area switch to turn it off for a moment.';

  @override
  String get gamePadAreas => 'Area switch';

  @override
  String get gamePadAreasHint =>
      'Turns the areas of the sticks off, to touch the game there, and on again. The sticks then stay in their places.';

  @override
  String get gamePadTouchpad => 'Touchpad';

  @override
  String get gamePadTouchpadClick => 'Touchpad button';

  @override
  String gamePadStickClick(String name) {
    return '$name (stick click)';
  }

  @override
  String get gamePadClick => 'Double-tap presses it';

  @override
  String get gamePadPresses => 'Presses (more than one is a combination)';

  @override
  String get gamePadBehaviour => 'When tapped';

  @override
  String get gamePadLatch => 'Stays down until tapped again';

  @override
  String get gamePadRemove => 'Remove';

  @override
  String get gamePadCopy => 'Copy';

  @override
  String get gameMenuOverlay => 'Stats overlay';

  @override
  String get gamePowerEco => 'Eco';

  @override
  String get gamePowerEcoAbout => 'Lower clocks, less heat, longer battery';

  @override
  String get gamePowerBalanced => 'Balanced';

  @override
  String get gamePowerBalancedAbout =>
      'The phone decides, as it does without a game';

  @override
  String get gamePowerHigh => 'Performance';

  @override
  String get gamePowerHighAbout =>
      'Quicker to react, with fan and liquid cooling on';

  @override
  String get gamePowerMax => 'Max';

  @override
  String get gamePowerMaxAbout =>
      'Highest clocks, with fan and pump at full speed';

  @override
  String get gamePowerUnlimited => 'Unlimited';

  @override
  String get gamePowerUnlimitedAbout =>
      'Max, without slowing down when the phone gets hot';

  @override
  String get gamePowerCustom => 'Custom';

  @override
  String get gamePowerCustomAbout => 'Your own limits for this game';

  @override
  String get gamePowerCpu => 'CPU limit';

  @override
  String get gamePowerCpuPrime => 'Prime CPU limit';

  @override
  String get gamePowerGpu => 'GPU limit';

  @override
  String get gamePowerLights => 'Lights';

  @override
  String get gamePowerAuto => 'Auto';

  @override
  String get gamePowerOff => 'Off';

  @override
  String get gamePowerLow => 'Low';

  @override
  String get gamePowerFanHigh => 'High';

  @override
  String get gamePowerOn => 'On';

  @override
  String get gamePowerLower => 'Lower';

  @override
  String get gamePowerRaise => 'Raise';

  @override
  String get gamePowerHeat =>
      'The phone still slows down by itself when it gets too hot';

  @override
  String get gamePowerUnlimitedHeat =>
      'The phone can get too hot to hold. It only slows down to protect itself, and drains the battery faster.';

  @override
  String get gameStatsOff => 'Off';

  @override
  String get gameStatsOffAbout => 'Nothing over the game';

  @override
  String get gameStatsFps => 'Frame rate';

  @override
  String get gameStatsFpsAbout => 'Only the frame rate';

  @override
  String get gameStatsBar => 'Bar';

  @override
  String get gameStatsBarAbout => 'One line with load, heat and power';

  @override
  String get gameStatsDetailed => 'Detailed';

  @override
  String get gameStatsDetailedAbout =>
      'The same as a list, with the frame time and the lowest, average and highest FPS';

  @override
  String get gameStatsFull => 'Full';

  @override
  String get gameStatsFullAbout =>
      'Everything, with a graph of the frame times';

  @override
  String get gameStatsCustom => 'Custom';

  @override
  String get gameStatsCustomAbout => 'What you pick below, for every game';

  @override
  String get gameStatsLayout => 'Layout';

  @override
  String get gameStatsLine => 'One line';

  @override
  String get gameStatsList => 'List';

  @override
  String get gameStatsShown => 'Show';

  @override
  String get gameStatsRange => 'Min/avg/max';

  @override
  String get gameStatsFrame => 'Frame';

  @override
  String get gameStatsCpuLoad => 'CPU load';

  @override
  String get gameStatsCpuClock => 'CPU clock';

  @override
  String get gameStatsCpuHeat => 'CPU temperature';

  @override
  String get gameStatsGpuLoad => 'GPU load';

  @override
  String get gameStatsGpuClock => 'GPU clock';

  @override
  String get gameStatsGpuHeat => 'GPU temperature';

  @override
  String get gameStatsPhoneHeat => 'Phone temperature';

  @override
  String get gameStatsBattery => 'Battery';

  @override
  String get gameStatsBatteryHeat => 'Battery temperature';

  @override
  String get gameStatsFrameTime => 'Frame time';

  @override
  String get gameStatsGraph => 'Frame graph';

  @override
  String get gameStatsHold =>
      'Hold the stats to move them. Touches on them do not reach the game.';

  @override
  String get gameStatsHeatNote => 'Heat is slowing this part down';

  @override
  String get gameStatsPhone => 'Phone';

  @override
  String get gameStatsPower => 'Power';

  @override
  String get gameStatsMemory => 'RAM';

  @override
  String get gameStatsFan => 'Fan';

  @override
  String get lockPinAfterLockdown => 'PIN is required after lockdown';

  @override
  String get powerActionLock => 'Lock';

  @override
  String get powerActionLockDescription => 'Secure the session immediately';

  @override
  String get powerActionLogOut => 'Log out';

  @override
  String get powerActionLogOutDescription => 'Close the Larks session';

  @override
  String get powerActionPowerOff => 'Power off';

  @override
  String get powerActionPowerOffDescription => 'Shut down the computer';

  @override
  String get powerActionRestart => 'Restart';

  @override
  String get powerActionRestartDescription => 'Restart the computer';

  @override
  String get powerActionSuspend => 'Suspend';

  @override
  String get powerActionSuspendDescription => 'Keep the session in memory';

  @override
  String get powerMenuSlidePowerOff => 'Slide to power off';

  @override
  String get powerMenuSlideRestart => 'Slide to restart';

  @override
  String get powerMenuTitle => 'Power Menu';

  @override
  String get powerMenuWorking => 'One moment…';

  @override
  String get qsEditTiles => 'Edit tiles';

  @override
  String get qsEditSubtitle => 'Select tiles to rearrange and resize';

  @override
  String get qsEditRemove => 'Remove';

  @override
  String get qsEditReset => 'Reset';

  @override
  String get qsEditBack => 'Back';

  @override
  String get qsEditAddTile => 'Add tile';

  @override
  String get qsEditResizeTile => 'Resize tile';

  @override
  String get qsCategoryConnectivity => 'Connectivity';

  @override
  String get qsCategoryUtilities => 'Utilities';

  @override
  String get qsCategoryDisplay => 'Display';

  @override
  String get powerMenuArrange => 'Arrange Tiles';

  @override
  String get powerMenuAddActions => 'Add Actions';

  @override
  String get powerMenuEdit => 'Edit';

  @override
  String get powerMenuDone => 'Done';

  @override
  String get powerMenuRemove => 'Remove';

  @override
  String get powerMenuResize => 'Resize';

  @override
  String get powerMenuScreenshot => 'Screenshot';

  @override
  String powerAuthenticationRequired(String description) {
    return 'Authentication required · $description';
  }

  @override
  String powerBlockedBy(String blocker) {
    return 'An application is preventing this action: $blocker';
  }

  @override
  String get powerConfirmLogOutBody =>
      'Your graphical session will end. Save work in open applications before continuing.';

  @override
  String get powerConfirmLogOutTitle => 'Log out of Larks?';

  @override
  String get powerConfirmPowerOffBody =>
      'All applications will be closed and the computer will shut down.';

  @override
  String get powerConfirmPowerOffTitle => 'Power off the computer?';

  @override
  String get powerConfirmRestartBody =>
      'All applications will be closed and the operating system will restart.';

  @override
  String get powerConfirmRestartTitle => 'Restart the computer?';

  @override
  String get powerPermissionDenied => 'Not authorized for this session';

  @override
  String get powerPermissionUnavailable => 'Session service unavailable';

  @override
  String get powerPermissionUnsupported => 'Not supported by this system';

  @override
  String get powerSessionBusy => 'Completing system request…';

  @override
  String get powerSessionClose => 'Close power and session controls';

  @override
  String get powerSessionDescription => 'Choose what Larks does';

  @override
  String get powerSessionLoading =>
      'Reading system capabilities and inhibitors…';

  @override
  String get powerSessionRefresh => 'Refresh power capabilities';

  @override
  String get powerSessionRequestError =>
      'The system could not complete the request.';

  @override
  String get powerSessionSemantics => 'Power and session controls';

  @override
  String get powerSessionTitle => 'Power & session';

  @override
  String get powerSessionUnavailable =>
      'System power controls are unavailable. Lock and log out remain local to Larks.';

  @override
  String powerWatts(int watts) {
    return '$watts W';
  }

  @override
  String get quickSettingsAutoRotate => 'Auto-rotate';

  @override
  String quickSettingsActiveApps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apps are active',
      one: '1 app is active',
    );
    return '$_temp0';
  }

  @override
  String get activeAppsTitle => 'Active apps';

  @override
  String get activeAppsMessage =>
      'These apps keep running while you are not using them, which can use battery.';

  @override
  String get activeAppsStop => 'Stop';

  @override
  String get activeAppsStopped => 'Stopped';

  @override
  String get notificationsClearAllButton => 'Clear all';

  @override
  String get notificationSettingsButton => 'Notification settings';

  @override
  String get notificationSectionSilent => 'Silent';

  @override
  String get notificationTimeNow => 'now';

  @override
  String notificationTimeMinutes(int count) {
    return '${count}m';
  }

  @override
  String notificationTimeHours(int count) {
    return '${count}h';
  }

  @override
  String notificationTimeDays(int count) {
    return '${count}d';
  }

  @override
  String get quickSettingsWifiHint => 'Tap a network to connect';

  @override
  String get quickSettingsSeeAll => 'See all';

  @override
  String get quickSettingsSaved => 'Saved';

  @override
  String get quickSettingsDone => 'Done';

  @override
  String quickSettingsItemSettings(String name) {
    return 'Settings for $name';
  }

  @override
  String get quickSettingsBluetoothHint =>
      'Tap to connect or disconnect a device';

  @override
  String get quickSettingsUseBluetooth => 'Use Bluetooth';

  @override
  String get quickSettingsPairNewDevice => 'Pair new device';

  @override
  String get quickSettingsBluetoothActive => 'Active';

  @override
  String quickSettingsBluetoothActiveBattery(String level) {
    return 'Active, $level battery';
  }

  @override
  String quickSettingsBluetoothBattery(String level) {
    return '$level battery';
  }

  @override
  String get quickSettingsBluetoothDisconnecting => 'Disconnecting…';

  @override
  String get quickSettingsFlashlight => 'Flashlight';

  @override
  String get flashlightStrengthTitle => 'Flashlight Strength';

  @override
  String get flashlightStrengthTurnOn => 'Turn on';

  @override
  String get flashlightStrengthTurnOff => 'Turn off';

  @override
  String get quickSettingsScreenRecording => 'Screen recording';

  @override
  String get quickSettingsRecording => 'Recording';

  @override
  String get quickSettingsBalanced => 'Balanced';

  @override
  String get quickSettingsExtraDim => 'Extra dim';

  @override
  String get quickSettingsNightLight => 'Night Light';

  @override
  String get quickSettingsDarkTheme => 'Dark theme';

  @override
  String quickSettingsUntil(String time) {
    return 'Until $time';
  }

  @override
  String quickSettingsOnAt(String time) {
    return 'On at $time';
  }

  @override
  String get quickSettingsUntilSunrise => 'Until sunrise';

  @override
  String get quickSettingsOnAtSunset => 'On at sunset';

  @override
  String get quickSettingsBatterySaver => 'Battery saver';

  @override
  String get quickSettingsHighPerformance => 'High performance';

  @override
  String get settingsApplicationSemanticsLabel => 'Larks Settings';

  @override
  String get settingsApplicationTitle => 'Settings';

  @override
  String get settingsAvailable => 'Available';

  @override
  String get settingsBluetoothUnavailable =>
      'Bluetooth controls are unavailable.';

  @override
  String get settingsBrightness => 'Brightness';

  @override
  String get settingsConnected => 'Connected';

  @override
  String settingsShortcutApplicationTarget(String desktopFileId) {
    return 'Application · $desktopFileId';
  }

  @override
  String get settingsShortcutGestureThreeFingerSwipeUp =>
      'Three-finger swipe up';

  @override
  String get settingsShortcutGestureThreeFingerSwipeLeft =>
      'Three-finger swipe left';

  @override
  String get settingsShortcutGestureThreeFingerSwipeRight =>
      'Three-finger swipe right';

  @override
  String get settingsShortcutGestureFourFingerSwipeLeft =>
      'Four-finger swipe left';

  @override
  String get settingsShortcutGestureFourFingerSwipeRight =>
      'Four-finger swipe right';

  @override
  String get settingsShortcutGestureFourFingerSwipeUp => 'Four-finger swipe up';

  @override
  String get settingsShortcutGestureFourFingerSwipeDown =>
      'Four-finger swipe down';

  @override
  String get settingsShortcutInputCategoryModifier => 'Modifier';

  @override
  String get settingsShortcutInputCategoryNavigation => 'Navigation';

  @override
  String get settingsShortcutInputCategoryEditing => 'Editing';

  @override
  String get settingsShortcutInputCategoryPunctuation => 'Punctuation';

  @override
  String get settingsShortcutInputCategoryFunction => 'Function';

  @override
  String get settingsShortcutInputCategoryMedia => 'Media';

  @override
  String get settingsShortcutInputCategoryHardware => 'Hardware';

  @override
  String get settingsShortcutInputCategorySpecial => 'Special';

  @override
  String get settingsShortcutInputCategoryGesture => 'Gesture';

  @override
  String get settingsShortcutActionShutdown => 'Shut down';

  @override
  String get settingsShortcutActionOpenApplications => 'Open applications';

  @override
  String get settingsShortcutActionOpenDashboard => 'Open dashboard';

  @override
  String get settingsShortcutActionOpenSettings => 'Open Settings';

  @override
  String get settingsShortcutActionOpenOverview => 'Open overview';

  @override
  String get settingsShortcutActionToggleVerticalMaximize =>
      'Maximize vertically';

  @override
  String get settingsShortcutActionWindowSwitcher => 'Switch windows';

  @override
  String get settingsShortcutActionOpenClipboard => 'Open clipboard';

  @override
  String get settingsShortcutActionCaptureRegion => 'Capture region';

  @override
  String get settingsShortcutActionCloseWindow => 'Close window';

  @override
  String get settingsShortcutActionMinimizeWindow => 'Minimize window';

  @override
  String get settingsShortcutActionMinimizeAllWindows => 'Minimize all windows';

  @override
  String get settingsShortcutActionToggleMaximize => 'Maximize or restore';

  @override
  String get settingsShortcutActionToggleFullscreen =>
      'Enter or leave fullscreen';

  @override
  String get settingsShortcutActionToggleWindowAlwaysOnTop =>
      'Toggle always on top';

  @override
  String get settingsShortcutActionReleasePointer => 'Release pointer';

  @override
  String get settingsShortcutActionLockScreen => 'Lock screen';

  @override
  String get settingsShortcutActionVolumeUp => 'Increase volume';

  @override
  String get settingsShortcutActionVolumeDown => 'Decrease volume';

  @override
  String get settingsShortcutActionVolumeMute => 'Mute or unmute';

  @override
  String get settingsShortcutActionBrightnessUp => 'Increase brightness';

  @override
  String get settingsShortcutActionBrightnessDown => 'Decrease brightness';

  @override
  String get settingsShortcutActionNextKeyboardLayout => 'Next keyboard layout';

  @override
  String get settingsShortcutActionPreviousKeyboardLayout =>
      'Previous keyboard layout';

  @override
  String get settingsShortcutActionFocusLeft => 'Focus window left';

  @override
  String get settingsShortcutActionFocusRight => 'Focus window right';

  @override
  String get settingsShortcutActionFocusUp => 'Focus window above';

  @override
  String get settingsShortcutActionFocusDown => 'Focus window below';

  @override
  String get settingsShortcutActionPreviousWorkspace => 'Previous workspace';

  @override
  String get settingsShortcutActionNextWorkspace => 'Next workspace';

  @override
  String get settingsShortcutActionMoveToPreviousWorkspace =>
      'Move window to previous workspace';

  @override
  String get settingsShortcutActionMoveToNextWorkspace =>
      'Move window to next workspace';

  @override
  String settingsShortcutActionSwitchWorkspace(int workspace) {
    return 'Switch to workspace $workspace';
  }

  @override
  String settingsShortcutActionMoveToWorkspace(int workspace) {
    return 'Move window to workspace $workspace';
  }

  @override
  String workspaceLabel(int workspace) {
    return 'Workspace $workspace';
  }

  @override
  String get workspaceActive => 'active';

  @override
  String get workspaceOccupied => 'occupied';

  @override
  String get workspaceEmpty => 'empty';

  @override
  String get settingsNoBluetoothDevices => 'No Bluetooth devices found.';

  @override
  String get settingsPaired => 'Paired';

  @override
  String settingsPercent(int percent) {
    return '$percent%';
  }

  @override
  String shortDate(String weekday, int day, String month) {
    return '$weekday, $day $month';
  }

  @override
  String get statusUnknown => 'Unknown';

  @override
  String temperatureCelsius(int temperature) {
    return '$temperature°C';
  }

  @override
  String get thermalSensorCpu => 'CPU';

  @override
  String get thermalSensorExp2 => 'EXP2';

  @override
  String get thermalSensorPmic => 'PMIC';

  @override
  String get thermalSensorSvooc => 'SVOOC';

  @override
  String timeHoursMinutes(String hour, String minute) {
    return '$hour:$minute';
  }

  @override
  String get valueUnavailable => '--.-';

  @override
  String get volumeTitle => 'Volume';

  @override
  String get wallpaperAllDisplays => 'All displays';

  @override
  String get wallpaperApplyAllDisplays => 'Apply to all displays';

  @override
  String wallpaperApplyCandidate(String wallpaperName) {
    return 'Apply $wallpaperName';
  }

  @override
  String wallpaperApplyDisplay(String displayName) {
    return 'Apply to $displayName';
  }

  @override
  String get wallpaperCloseSelector => 'Close wallpaper selector';

  @override
  String get wallpaperDarkness => 'Wallpaper darkness';

  @override
  String get wallpaperDarknessShort => 'Darkness';

  @override
  String get wallpaperDecodeError => 'This wallpaper could not be decoded.';

  @override
  String get wallpaperDefault => 'Default';

  @override
  String wallpaperDimensions(int width, int height) {
    return '$width × $height';
  }

  @override
  String get wallpaperFinding => 'Finding wallpapers…';

  @override
  String wallpaperFolderHint(String directory) {
    return 'Add your own wallpapers to $directory.';
  }

  @override
  String get wallpaperImageServerUnavailable =>
      'Online wallpapers are unavailable. Local wallpapers still work.';

  @override
  String get wallpaperPreviousPage => 'Previous wallpaper page';

  @override
  String get wallpaperNextPage => 'Next wallpaper page';

  @override
  String wallpaperPageNumber(int page) {
    return 'Page $page';
  }

  @override
  String wallpaperPageOfTotal(int page, int total) {
    return 'Page $page of $total';
  }

  @override
  String get wallpaperLayout => 'Preview layout';

  @override
  String get wallpaperLayoutGallery => 'Gallery';

  @override
  String get wallpaperLayoutGalleryDescription =>
      'Show full wallpaper previews';

  @override
  String get wallpaperLayoutStrips => 'Strips';

  @override
  String get wallpaperLayoutStripsDescription =>
      'Show cropped wallpaper strips';

  @override
  String get wallpaperMobileBackToSelection => 'Back to wallpaper selection';

  @override
  String get wallpaperMobileCenterPosition => 'Center';

  @override
  String get wallpaperMobileChoose => 'Choose a wallpaper';

  @override
  String get wallpaperMobileDone => 'Done';

  @override
  String get wallpaperMobileHideControls => 'Hide controls';

  @override
  String get wallpaperMobileHorizontalPosition => 'Horizontal';

  @override
  String get wallpaperMobilePosition => 'Position';

  @override
  String get wallpaperMobilePositionHint =>
      'Drag the wallpaper, then fine-tune its position';

  @override
  String get wallpaperMobileShowControls => 'Show controls';

  @override
  String get wallpaperMobileTitle => 'Wallpaper';

  @override
  String get wallpaperMobileVerticalPosition => 'Vertical';

  @override
  String get wallpaperNoneFound => 'No wallpapers found';

  @override
  String get wallpaperSearchHint => 'Search wallpapers';

  @override
  String get wallpaperSearchSemantics => 'Search wallpapers';

  @override
  String get wallpaperServiceUnavailable => 'Wallpaper service unavailable';

  @override
  String get wallpaperSpanAlignment => 'Image position';

  @override
  String get wallpaperTarget => 'Target';

  @override
  String get weekdayFriday => 'Friday';

  @override
  String get weekdayMonday => 'Monday';

  @override
  String get weekdaySaturday => 'Saturday';

  @override
  String get weekdaySunday => 'Sunday';

  @override
  String get weekdayThursday => 'Thursday';

  @override
  String get weekdayTuesday => 'Tuesday';

  @override
  String get weekdayWednesday => 'Wednesday';

  @override
  String get wifiHardwareDisabled => 'Wi-Fi hardware disabled';

  @override
  String get wifiLimitedConnection => 'Limited connection';

  @override
  String get wifiLoadingService => 'Loading network service…';

  @override
  String get wifiLocalConnection => 'Local network';

  @override
  String get wifiLocalOnly => 'Local only';

  @override
  String wifiNamedStatus(String networkName, String status) {
    return '$networkName · $status';
  }

  @override
  String get wifiNoAdapter => 'No Wi-Fi adapter';

  @override
  String get wifiOff => 'Wi-Fi is off';

  @override
  String get wifiServiceUnavailableShort => 'Network unavailable';

  @override
  String get wifiSignInRequired => 'Sign-in required';

  @override
  String windowSwitcherSelected(String windowTitle) {
    return 'Selected $windowTitle';
  }

  @override
  String windowUntitled(int windowId) {
    return 'Window $windowId';
  }

  @override
  String get lockFingerprintNotRecognized => 'Fingerprint not recognized';

  @override
  String get mobileData => 'Mobile data';

  @override
  String get mobileConnected => 'Connected';

  @override
  String get mobileDisconnected => 'Not connected';

  @override
  String get mobileUnavailable => 'Mobile network unavailable';

  @override
  String get mobileChangeFailed => 'Unable to change mobile data';

  @override
  String get simPinEnter => 'Enter SIM PIN';

  @override
  String get simPinLengthHint => 'Type a PIN that is 4 to 8 numbers.';

  @override
  String get simPukRequired => 'SIM requires a PUK. Contact your carrier.';

  @override
  String get simLocked => 'SIM locked';

  @override
  String get keyguardNoSim => 'No SIM';

  @override
  String get keyguardNoService => 'No service';

  @override
  String simPinRetries(int count) {
    return '$count attempts remaining';
  }

  @override
  String get settingsShortcutActionResizeGrowWidth => 'Grow window width';

  @override
  String get settingsShortcutActionResizeShrinkWidth => 'Shrink window width';

  @override
  String get settingsShortcutActionResizeGrowHeight => 'Grow window height';

  @override
  String get settingsShortcutActionResizeShrinkHeight => 'Shrink window height';

  @override
  String get settingsShortcutActionResetWindowHeight => 'Reset window height';

  @override
  String get settingsShortcutActionResetWindowWidth => 'Reset window width';

  @override
  String get settingsShortcutProviderUnavailable => 'Provider unavailable';

  @override
  String get polkitTitle => 'Confirm it’s you';

  @override
  String get polkitRunCommandAsAdministrator =>
      'Administrator authentication required.';

  @override
  String polkitRunCommandAsUser(String user) {
    return 'Authentication is required to run this command as $user.';
  }

  @override
  String get polkitAuthenticationRequired => 'Authentication is required.';

  @override
  String get polkitAuthenticationUnavailable =>
      'Authentication is unavailable.';

  @override
  String get polkitPassword => 'Password';

  @override
  String get polkitVerifying => 'Verifying…';

  @override
  String get polkitPreparing => 'Preparing…';

  @override
  String get polkitCapsLock => 'Caps Lock';

  @override
  String get polkitConfirm => 'Confirm';

  @override
  String get polkitContinue => 'Continue';

  @override
  String get polkitClose => 'Close';

  @override
  String get polkitLocked => 'Temporarily locked';

  @override
  String get accessAllow => 'Allow';

  @override
  String get accessAllowOnce => 'Allow once';

  @override
  String get accessAlwaysAllow => 'Always allow';

  @override
  String get accessDecline => 'Decline';

  @override
  String get accessNeverAllow => 'Never allow';

  @override
  String get accessDeclineOnce => 'Decline once';

  @override
  String get accessUnknownApp => 'An app';

  @override
  String get inputDeckPointerSpeed => 'Pointer speed';

  @override
  String get inputDeckNaturalScroll => 'Natural scrolling';

  @override
  String get inputDeckTouchpad => 'Touchpad';

  @override
  String get touchpadPhoneMode => 'Phone mode';

  @override
  String get touchpadScreenOff => 'Screen off';

  @override
  String get touchpadScreenOffHint => 'Double tap to turn the screen on';

  @override
  String get touchpadPointer => 'Pointer';

  @override
  String get touchpadStats => 'Stats';

  @override
  String get touchpadKeyboard => 'Keyboard';

  @override
  String get touchpadHide => 'Hide touchpad';

  @override
  String get touchpadShow => 'Show touchpad';

  @override
  String get touchpadLauncher => 'App drawer';

  @override
  String get touchpadPanel => 'Quick Settings';

  @override
  String get touchpadLeft => 'Left button';

  @override
  String get touchpadMiddle => 'Middle button';

  @override
  String get touchpadRight => 'Right button';

  @override
  String get touchpadBack => 'Back';

  @override
  String get touchpadHome => 'Home';

  @override
  String get touchpadRecents => 'Recents';

  @override
  String get inputDeckTouchpadHint =>
      'Touchpad. One finger moves the pointer. Tap to click. Two fingers scroll or tap for right click. Double tap and hold to drag.';

  @override
  String get lockEnterPassword => 'Enter password';

  @override
  String get lockBack => 'Back';

  @override
  String get lockClickToUnlock => 'Click to unlock';

  @override
  String get lockPreviewHint => 'Preview: nothing is locked. Esc closes it.';

  @override
  String get lockPreviewAction => 'Preview the lock screen';

  @override
  String get lockEnterPin => 'Enter PIN';

  @override
  String lockEnterPinToOpen(String applicationName) {
    return 'Enter PIN to open $applicationName';
  }

  @override
  String get lockPinObscured => 'PIN, obscured';

  @override
  String get lockUsePassword => 'Use password';

  @override
  String get lockWrongPinTryAgain => 'Wrong PIN. Try again.';

  @override
  String get lockUsePin => 'Use PIN';

  @override
  String timeTwelveHour(String hour, String minute, String period) {
    return '$hour:$minute $period';
  }

  @override
  String get timeMorning => 'AM';

  @override
  String get timeAfternoon => 'PM';

  @override
  String get settingsPermissionsKeyboardShortcutsTitle => 'Keyboard shortcuts';

  @override
  String get colorTuningAction => 'Tune colors';

  @override
  String get colorTuningDesktop => 'Desktop';

  @override
  String get colorTuningNoApp => 'Tap a window';

  @override
  String get colorTuningBase => 'Look';

  @override
  String get colorTuningNoBase => 'None';

  @override
  String get colorTuningBefore => 'Before';

  @override
  String get colorTuningReset => 'Reset';

  @override
  String get colorTuningClose => 'Close';

  @override
  String get colorTuningShadows => 'Shadows';

  @override
  String get colorTuningMidtones => 'Midtones';

  @override
  String get colorTuningHighlights => 'Highlights';

  @override
  String get colorTuningExposure => 'Exposure';

  @override
  String get colorTuningContrast => 'Contrast';

  @override
  String get colorTuningSaturation => 'Saturation';

  @override
  String get colorTuningVibrance => 'Vibrance';

  @override
  String get colorTuningWarmth => 'Warmth';

  @override
  String get colorTuningTint => 'Tint';

  @override
  String get colorTuningFailed => 'Couldn’t change the colors.';

  @override
  String get colorPresetWarm => 'Warm';

  @override
  String get colorPresetCool => 'Cool';

  @override
  String get colorPresetLogix => 'Logix';

  @override
  String get colorPresetMatte => 'Matte';

  @override
  String get colorPresetFilm => 'Film';

  @override
  String get colorPresetNight => 'Night';

  @override
  String get colorPresetMono => 'Mono';

  @override
  String get colorTuningPresets => 'Presets';

  @override
  String get moveToMonitor => 'Move to monitor';

  @override
  String get privacyMicrophoneInUse => 'Microphone in use';

  @override
  String get privacyCameraInUse => 'Camera in use';

  @override
  String get privacyLocationInUse => 'Location in use';

  @override
  String get privacyDialogTitle => 'Microphone, camera and location';

  @override
  String get privacyDialogSubtitle => 'Recent app use';

  @override
  String get privacyCamera => 'Camera';

  @override
  String get privacyMicrophone => 'Microphone';

  @override
  String get privacyLocation => 'Location';

  @override
  String privacyInUseBy(String apps) {
    return 'In use by $apps';
  }

  @override
  String get privacyInUse => 'In use';

  @override
  String get privacyCloseApp => 'Close this app';

  @override
  String get privacyManageAccess => 'Manage access';

  @override
  String get notificationGutsDefault => 'Default';

  @override
  String get notificationGutsDefaultSummary =>
      'May ring or vibrate based on device settings';

  @override
  String get notificationGutsSilent => 'Silent';

  @override
  String get notificationGutsSilentSummary => 'No sound or vibration';

  @override
  String get notificationGutsDismiss => 'Dismiss';

  @override
  String get notificationGutsTurnOff => 'Turn off';

  @override
  String get notificationGutsDone => 'Done';

  @override
  String get notificationGutsNotConfigurable =>
      'These notifications can’t be modified.';

  @override
  String get notificationGutsSettings => 'Notification settings';

  @override
  String get notificationSnooze => 'Snooze';

  @override
  String get notificationSnoozeFor => 'Snooze for';

  @override
  String notificationSnoozeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String notificationSnoozeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String get volumePanelPlaysOn => 'Audio will play on';

  @override
  String get volumePanelThisPhone => 'This phone';

  @override
  String get mediaOutputConnectDevice => 'Connect Device';

  @override
  String get mediaOutputSpeakersAndDisplays => 'Speakers & Displays';

  @override
  String get mediaOutputWiredHeadphone => 'Wired headphone';

  @override
  String get mediaOutputExternalDevice => 'External Device';

  @override
  String get volumePanelMedia => 'Media';

  @override
  String get volumePanelCall => 'Call';

  @override
  String get volumePanelRing => 'Ring';

  @override
  String get volumePanelNotification => 'Notification';

  @override
  String get volumePanelAlarm => 'Alarm';

  @override
  String get volumePanelSettings => 'Settings';

  @override
  String get volumePanelDone => 'Done';

  @override
  String get volumeRingerNormal => 'Ring';

  @override
  String get volumeRingerVibrate => 'Vibrate';

  @override
  String get volumeRingerSilent => 'Mute';

  @override
  String get quickSettingsHotspot => 'Hotspot';

  @override
  String get quickSettingsVpn => 'VPN';

  @override
  String get quickSettingsAlarm => 'Alarm';

  @override
  String get quickSettingsDoNotDisturb => 'Do Not Disturb';

  @override
  String quickSettingsHotspotDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count devices',
      one: '1 device',
    );
    return '$_temp0';
  }

  @override
  String get quickSettingsVpnConnectTitle => 'Connect to VPN';

  @override
  String get quickSettingsNfc => 'NFC';

  @override
  String get quickSettingsCompass => 'Compass';

  @override
  String get quickSettingsCompassInit => 'Initializing…';

  @override
  String quickSettingsCompassValue(String degrees, String direction) {
    return '$degrees° $direction';
  }

  @override
  String get quickSettingsCoolingFan => 'Cooling Fan';

  @override
  String get quickSettingsLiquidCooling => 'Liquid Cooling';

  @override
  String get quickSettingsCoolingAuto => 'Auto';

  @override
  String get quickSettingsCoolingOff => 'Off';

  @override
  String get quickSettingsGameMode => 'Game Mode';

  @override
  String get quickSettingsAirplane => 'Airplane mode';

  @override
  String get quickSettingsAdaptiveBrightness => 'Adaptive brightness';

  @override
  String quickSettingsDataUsedToday(String amount, String network) {
    return '$amount used today ($network)';
  }

  @override
  String quickSettingsDataUsedThisWeek(String amount, String network) {
    return '$amount used this week ($network)';
  }

  @override
  String get quickSettingsDataDefault => 'Data';

  @override
  String get quickSettingsInternet => 'Internet';

  @override
  String get quickSettingsWifiIsOff => 'Wi-Fi is off';

  @override
  String get quickSettingsSearchingNetworks => 'Searching for networks…';

  @override
  String get quickSettingsNoOtherNetworks => 'No other networks available';

  @override
  String get quickSettingsNoNetworks => 'No networks available';

  @override
  String get quickSettingsMobileDataOff => 'Mobile data won’t auto‑connect';

  @override
  String get quickSettingsMobileNoConnection => 'No connection';

  @override
  String quickSettingsMobileSummary(String state, String type) {
    return '$state / $type';
  }

  @override
  String get quickSettingsEnable5g => 'Enable 5G';

  @override
  String quickSettingsHotspotConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count devices connected',
      one: '1 device connected',
    );
    return '$_temp0';
  }

  @override
  String get quickSettingsTurnOffAirplane => 'Turn off airplane mode';

  @override
  String get quickSettingsMobileDataOffTitle => 'Turn off mobile data?';

  @override
  String quickSettingsMobileDataOffMessage(String carrier) {
    return 'You won’t have access to data or the internet through $carrier. Internet will only be available via Wi-Fi.';
  }

  @override
  String get quickSettingsYourCarrier => 'your carrier';

  @override
  String get quickSettingsTurnOff => 'Turn off';

  @override
  String get quickSettingsMobileDataOnTitle => 'Turn on mobile data?';

  @override
  String get quickSettingsMobileDataOnMessage =>
      'Using mobile data may incur charges based on your mobile service plan.';

  @override
  String get quickSettingsTurnOn => 'Turn on';

  @override
  String get clipboardEditDone => 'Done';

  @override
  String clipboardEditSource(String appName) {
    return 'From $appName';
  }

  @override
  String get clipboardShare => 'Share';

  @override
  String get homeMenuAppInfo => 'App info';

  @override
  String get homeMenuAdd => 'Add to home';

  @override
  String get homeMenuRemove => 'Remove';

  @override
  String get homeMenuUninstall => 'Uninstall';

  @override
  String get homeMenuNewWindow => 'New window';

  @override
  String get homeMenuCustomize => 'Customize';

  @override
  String get homeOptionWallpaper => 'Wallpaper & style';

  @override
  String get homeOptionWidgets => 'Widgets';

  @override
  String get homeOptionGlance => 'At a Glance';

  @override
  String get homeWidgetsSearch => 'Search';

  @override
  String get homeWidgetsNone => 'Widgets aren\'t available';

  @override
  String get homeWidgetsNoMatch => 'No widgets found';

  @override
  String homeWidgetsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count widgets',
      one: '1 widget',
    );
    return '$_temp0';
  }

  @override
  String get homeWidgetAdd => 'Add';

  @override
  String get homeWidgetAdjust => 'Widget settings';

  @override
  String get homeOptionApps => 'Apps list';

  @override
  String get homeOptionSettings => 'Home settings';

  @override
  String get homeOptionSystemSettings => 'System settings';

  @override
  String get homeOptionLock => 'Lock home screen';

  @override
  String get homeOptionUnlock => 'Unlock home screen';

  @override
  String get glanceBatteryLow => 'Battery low';

  @override
  String get glanceTorchOn => 'Flashlight on';

  @override
  String get glanceTorchOff => 'Tap to turn off';

  @override
  String glanceChargingTime(int level, String time) {
    return '$level% — Full in $time';
  }

  @override
  String glanceDateTime(int day, String month, String time) {
    return '$day $month at $time';
  }

  @override
  String get weatherClear => 'Clear';

  @override
  String get weatherMostlyClear => 'Mostly clear';

  @override
  String get weatherPartlyCloudy => 'Partly cloudy';

  @override
  String get weatherCloudy => 'Cloudy';

  @override
  String get weatherFog => 'Fog';

  @override
  String get weatherDrizzle => 'Drizzle';

  @override
  String get weatherRain => 'Rain';

  @override
  String get weatherHeavyRain => 'Heavy rain';

  @override
  String get weatherSleet => 'Sleet';

  @override
  String get weatherSnow => 'Snow';

  @override
  String get weatherStorm => 'Thunderstorm';

  @override
  String get launcherAllApps => 'All apps';

  @override
  String get launcherTabCategories => 'Categories';

  @override
  String get launcherTabTiles => 'Tiles';

  @override
  String get launcherTabAll => 'A–Z';

  @override
  String get launcherFolderHint =>
      'Hold an app and drop it on another to make a folder';

  @override
  String get launcherFolderDragHint =>
      'Drag an app to move it, or out of the folder to take it out';

  @override
  String get launcherCategoryProductivity => 'Productivity & finance';

  @override
  String get launcherCategoryInternet => 'Internet';

  @override
  String get launcherCategoryCommunication => 'Communication';

  @override
  String get launcherCategoryGames => 'Games';

  @override
  String get launcherCategoryMedia => 'Music & video';

  @override
  String get launcherCategoryPhotos => 'Photos & images';

  @override
  String get launcherCategoryDevelopment => 'Development';

  @override
  String get launcherCategoryUtilities => 'Utilities';

  @override
  String get launcherCategorySystem => 'System';

  @override
  String get launcherCategoryAndroid => 'Android apps';

  @override
  String get launcherCategoryOther => 'Other';

  @override
  String get desktopMenuPin => 'Add to taskbar';

  @override
  String get desktopMenuUnpin => 'Remove from taskbar';

  @override
  String get desktopMenuNewWindow => 'New window';

  @override
  String get desktopMenuOpen => 'Open';

  @override
  String get desktopMenuCloseWindow => 'Close window';

  @override
  String get desktopMenuCloseAll => 'Close all windows';

  @override
  String get desktopMenuWallpaper => 'Change wallpaper';

  @override
  String get desktopMenuSettings => 'Settings';

  @override
  String get desktopMenuShowDesktop => 'Show desktop';

  @override
  String get desktopQuickSettingsEdit => 'Edit tiles';

  @override
  String get desktopSoundSettings => 'Sound settings';

  @override
  String get desktopCalendarTitle => 'Calendar';

  @override
  String get desktopCalendarOpen => 'Open calendar';

  @override
  String get desktopCalendarPrevious => 'Previous';

  @override
  String get desktopCalendarNext => 'Next';

  @override
  String get desktopClipboardTitle => 'Clipboard';

  @override
  String get desktopBack => 'Back';

  @override
  String get desktopShowOverview => 'Show all windows';

  @override
  String get desktopWindowFullScreen => 'Full screen';

  @override
  String get desktopWindowMaximize => 'Maximize';

  @override
  String get desktopWindowResize => 'Resize';

  @override
  String get desktopMenuTaskbar => 'Taskbar settings';

  @override
  String get taskbarHide => 'Hide the taskbar';

  @override
  String get deskMenuNewFolder => 'New folder';

  @override
  String get deskMenuArrange => 'Arrange by name';

  @override
  String get deskMenuWidgets => 'Widgets';

  @override
  String get deskMenuLock => 'Lock layout';

  @override
  String get deskMenuUnlock => 'Unlock layout';

  @override
  String get deskMenuAdd => 'Add to desktop';

  @override
  String get deskMenuRemove => 'Remove from desktop';

  @override
  String get deskMenuRename => 'Rename';

  @override
  String get deskMenuTrashEmpty => 'Empty trash';

  @override
  String get deskTrash => 'Trash';

  @override
  String get deskTrashConfirm => 'Delete for good';

  @override
  String get deskSoundOutput => 'Output';

  @override
  String get deskSoundInput => 'Input';

  @override
  String get deskSoundPlaysOn => 'Audio will play on';

  @override
  String get deskSoundMic => 'Current mic is';

  @override
  String get deskSoundConnect => 'Connect Device';

  @override
  String get deskFolderName => 'Edit Name';

  @override
  String get deskFolderEmpty => 'Drag apps onto the folder';

  @override
  String get deskClock => 'Clock';

  @override
  String get deskWidgetsWaiting => 'Starting Android…';

  @override
  String get deskAdd => 'New desk';

  @override
  String get deskRemove => 'Remove desk';

  @override
  String deskNumber(int number) {
    return 'Desk $number';
  }

  @override
  String get clipboardTitle => 'Clipboard';

  @override
  String get shortcutListSystem => 'System';

  @override
  String get shortcutListWindows => 'Windows';

  @override
  String get shortcutListDesks => 'Desks';

  @override
  String get shortcutListInput => 'Input';

  @override
  String get shortcutListApps => 'Apps';

  @override
  String get shortcutListCustomize => 'Customize';

  @override
  String get shortcutListSearch => 'Search shortcuts';

  @override
  String get shortcutListEmpty => 'No shortcuts here';

  @override
  String get screenshotModeWindow => 'Window';

  @override
  String get screenshotModeArea => 'Area';

  @override
  String get screenshotModeScreen => 'Full screen';
}
