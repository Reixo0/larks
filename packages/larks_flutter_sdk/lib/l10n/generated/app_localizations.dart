import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// Desktop presentation toggle in the mobile Quick Settings panel. This changes the widget layout, not native session policy.
  ///
  /// In en, this message translates to:
  /// **'Desktop view'**
  String get shellPresentationDesktop;

  /// Accessible label for the mobile presentation button in the desktop Dashboard. This changes the widget layout, not native session policy.
  ///
  /// In en, this message translates to:
  /// **'Mobile view'**
  String get shellPresentationMobile;

  /// Accessible label for a home widget resize handle.
  ///
  /// In en, this message translates to:
  /// **'Resize widget'**
  String get homeResizeWidget;

  /// Name of a new home screen folder whose apps share no category.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get homeFolderDefaultName;

  /// Suggested name of a new home screen folder of games.
  ///
  /// In en, this message translates to:
  /// **'Games'**
  String get homeFolderGames;

  /// Suggested name of a new home screen folder of network apps.
  ///
  /// In en, this message translates to:
  /// **'Internet'**
  String get homeFolderInternet;

  /// Suggested name of a new home screen folder of office apps.
  ///
  /// In en, this message translates to:
  /// **'Office'**
  String get homeFolderOffice;

  /// Suggested name of a new home screen folder of graphics apps.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get homeFolderGraphics;

  /// Suggested name of a new home screen folder of audio and video apps.
  ///
  /// In en, this message translates to:
  /// **'Media'**
  String get homeFolderMedia;

  /// Suggested name of a new home screen folder of developer tools.
  ///
  /// In en, this message translates to:
  /// **'Development'**
  String get homeFolderDevelopment;

  /// Suggested name of a new home screen folder of education apps.
  ///
  /// In en, this message translates to:
  /// **'Education'**
  String get homeFolderEducation;

  /// Suggested name of a new home screen folder of science apps.
  ///
  /// In en, this message translates to:
  /// **'Science'**
  String get homeFolderScience;

  /// Suggested name of a new home screen folder of system tools.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get homeFolderSystem;

  /// Suggested name of a new home screen folder of utilities.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get homeFolderUtilities;

  /// Suggested name of a new home screen folder of settings apps.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get homeFolderSettings;

  /// Accessible hint for the editable name of an open home screen folder.
  ///
  /// In en, this message translates to:
  /// **'Rename folder'**
  String get homeFolderRename;

  /// Accessible label of a home screen folder: its name and how many apps it holds.
  ///
  /// In en, this message translates to:
  /// **'{name}, {count, plural, =1{1 app} other{{count} apps}}'**
  String homeFolderApps(String name, int count);

  /// English UI text for actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// English UI text for actionDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get actionDismiss;

  /// Instruction shown while selecting a desktop screenshot region.
  ///
  /// In en, this message translates to:
  /// **'Drag to select an area · Esc to cancel'**
  String get screenshotSelectionHint;

  /// English UI text for batteryCapacityUnavailable.
  ///
  /// In en, this message translates to:
  /// **'--'**
  String get batteryCapacityUnavailable;

  /// English UI text for batteryCharging.
  ///
  /// In en, this message translates to:
  /// **'Charging'**
  String get batteryCharging;

  /// English UI text for batteryDischarging.
  ///
  /// In en, this message translates to:
  /// **'Discharging'**
  String get batteryDischarging;

  /// English UI text for batteryIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get batteryIdle;

  /// Message shown when the battery crosses a low-charge warning threshold.
  ///
  /// In en, this message translates to:
  /// **'Battery is at {percent}%. Connect a charger.'**
  String batteryLowNotificationBody(int percent);

  /// Title for the 20% and 15% battery notifications.
  ///
  /// In en, this message translates to:
  /// **'Low battery'**
  String get batteryLowNotificationTitle;

  /// Title for the 10%, 5%, and 1% battery notifications.
  ///
  /// In en, this message translates to:
  /// **'Critical battery'**
  String get batteryCriticalNotificationTitle;

  /// English UI text for batteryStateAndPercent.
  ///
  /// In en, this message translates to:
  /// **'{state} {percent}%'**
  String batteryStateAndPercent(String state, int percent);

  /// English UI text for batteryTitle.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get batteryTitle;

  /// English UI text for bluetoothAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get bluetoothAllow;

  /// English UI text for bluetoothAllowPairing.
  ///
  /// In en, this message translates to:
  /// **'Allow {deviceName} to pair?'**
  String bluetoothAllowPairing(String deviceName);

  /// English UI text for bluetoothAllowService.
  ///
  /// In en, this message translates to:
  /// **'Allow a Bluetooth service?'**
  String get bluetoothAllowService;

  /// English UI text for bluetoothAvailableSignal.
  ///
  /// In en, this message translates to:
  /// **'Available · {signal} dBm'**
  String bluetoothAvailableSignal(int signal);

  /// English UI text for bluetoothBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get bluetoothBlocked;

  /// English UI text for bluetoothCloseDetails.
  ///
  /// In en, this message translates to:
  /// **'Close Bluetooth details'**
  String get bluetoothCloseDetails;

  /// English UI text for bluetoothCodeDisplayed.
  ///
  /// In en, this message translates to:
  /// **'Code displayed'**
  String get bluetoothCodeDisplayed;

  /// English UI text for bluetoothConfirmCode.
  ///
  /// In en, this message translates to:
  /// **'Confirm that both devices display {code}.'**
  String bluetoothConfirmCode(String code);

  /// English UI text for bluetoothConfirmDevice.
  ///
  /// In en, this message translates to:
  /// **'Confirm {deviceName}'**
  String bluetoothConfirmDevice(String deviceName);

  /// English UI text for bluetoothConnectDeviceStatus.
  ///
  /// In en, this message translates to:
  /// **'Connect {deviceName}, {status}'**
  String bluetoothConnectDeviceStatus(String deviceName, String status);

  /// English UI text for bluetoothConnectedConfiguring.
  ///
  /// In en, this message translates to:
  /// **'Connected · configuring services'**
  String get bluetoothConnectedConfiguring;

  /// English UI text for bluetoothDevicesConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected devices: {count}'**
  String bluetoothDevicesConnected(int count);

  /// English UI text for bluetoothDismissError.
  ///
  /// In en, this message translates to:
  /// **'Dismiss Bluetooth error'**
  String get bluetoothDismissError;

  /// English UI text for bluetoothEnterPasskey.
  ///
  /// In en, this message translates to:
  /// **'Enter the passkey for {deviceName}'**
  String bluetoothEnterPasskey(String deviceName);

  /// English UI text for bluetoothEnterPasskeyOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Enter this passkey on {deviceName}'**
  String bluetoothEnterPasskeyOnDevice(String deviceName);

  /// English UI text for bluetoothEnterPin.
  ///
  /// In en, this message translates to:
  /// **'Enter the PIN for {deviceName}'**
  String bluetoothEnterPin(String deviceName);

  /// English UI text for bluetoothEnterPinOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Enter this PIN on {deviceName}'**
  String bluetoothEnterPinOnDevice(String deviceName);

  /// English UI text for bluetoothLoadingService.
  ///
  /// In en, this message translates to:
  /// **'Loading Bluetooth service…'**
  String get bluetoothLoadingService;

  /// English UI text for bluetoothNoAdapter.
  ///
  /// In en, this message translates to:
  /// **'No Bluetooth adapter'**
  String get bluetoothNoAdapter;

  /// English UI text for bluetoothNoAdapterDescription.
  ///
  /// In en, this message translates to:
  /// **'Larks will enable these controls when an adapter appears.'**
  String get bluetoothNoAdapterDescription;

  /// English UI text for bluetoothNoAdapterShort.
  ///
  /// In en, this message translates to:
  /// **'No adapter'**
  String get bluetoothNoAdapterShort;

  /// English UI text for bluetoothNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No devices found'**
  String get bluetoothNoDevices;

  /// English UI text for bluetoothNoDevicesDescription.
  ///
  /// In en, this message translates to:
  /// **'Start a scan and make the other device discoverable.'**
  String get bluetoothNoDevicesDescription;

  /// English UI text for bluetoothOff.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth is off'**
  String get bluetoothOff;

  /// English UI text for bluetoothOffDescription.
  ///
  /// In en, this message translates to:
  /// **'Turn it on to see paired and nearby devices.'**
  String get bluetoothOffDescription;

  /// English UI text for bluetoothOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth could not complete the request.'**
  String get bluetoothOperationFailed;

  /// English UI text for bluetoothPairDevice.
  ///
  /// In en, this message translates to:
  /// **'Pair {deviceName}'**
  String bluetoothPairDevice(String deviceName);

  /// English UI text for bluetoothPairedTrusted.
  ///
  /// In en, this message translates to:
  /// **'Paired · trusted'**
  String get bluetoothPairedTrusted;

  /// English UI text for bluetoothPasskey.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth passkey'**
  String get bluetoothPasskey;

  /// English UI text for bluetoothPasskeyPrivacy.
  ///
  /// In en, this message translates to:
  /// **'The passkey is sent once to BlueZ and is not retained by Larks.'**
  String get bluetoothPasskeyPrivacy;

  /// English UI text for bluetoothPasskeyProgress.
  ///
  /// In en, this message translates to:
  /// **'{code} · {enteredDigits} of 6 digits entered.'**
  String bluetoothPasskeyProgress(String code, int enteredDigits);

  /// English UI text for bluetoothPasskeyRequirements.
  ///
  /// In en, this message translates to:
  /// **'Enter a numeric passkey up to 6 digits.'**
  String get bluetoothPasskeyRequirements;

  /// English UI text for bluetoothPinCode.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth PIN code'**
  String get bluetoothPinCode;

  /// English UI text for bluetoothPinPrivacy.
  ///
  /// In en, this message translates to:
  /// **'The PIN is sent once to BlueZ and is not retained by Larks.'**
  String get bluetoothPinPrivacy;

  /// English UI text for bluetoothPinRequirements.
  ///
  /// In en, this message translates to:
  /// **'Enter a PIN containing 1–16 characters.'**
  String get bluetoothPinRequirements;

  /// English UI text for bluetoothRecognizeDevice.
  ///
  /// In en, this message translates to:
  /// **'Only continue if you recognize this device.'**
  String get bluetoothRecognizeDevice;

  /// English UI text for bluetoothReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get bluetoothReject;

  /// English UI text for bluetoothRemoveDevice.
  ///
  /// In en, this message translates to:
  /// **'Remove {deviceName}'**
  String bluetoothRemoveDevice(String deviceName);

  /// English UI text for bluetoothSameCode.
  ///
  /// In en, this message translates to:
  /// **'the same code'**
  String get bluetoothSameCode;

  /// English UI text for bluetoothScanningDescription.
  ///
  /// In en, this message translates to:
  /// **'Nearby devices will appear automatically.'**
  String get bluetoothScanningDescription;

  /// English UI text for bluetoothServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'BlueZ is unavailable'**
  String get bluetoothServiceUnavailable;

  /// English UI text for bluetoothServiceUnavailableDescription.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth controls will return when the service starts.'**
  String get bluetoothServiceUnavailableDescription;

  /// English UI text for bluetoothServiceUnavailableShort.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth unavailable'**
  String get bluetoothServiceUnavailableShort;

  /// English UI text for bluetoothStopScanning.
  ///
  /// In en, this message translates to:
  /// **'Stop scanning for Bluetooth devices'**
  String get bluetoothStopScanning;

  /// English UI text for bluetoothStopTrustingDevice.
  ///
  /// In en, this message translates to:
  /// **'Stop trusting {deviceName}'**
  String bluetoothStopTrustingDevice(String deviceName);

  /// English UI text for bluetoothSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get bluetoothSubmit;

  /// English UI text for bluetoothTrustDevice.
  ///
  /// In en, this message translates to:
  /// **'Trust {deviceName}'**
  String bluetoothTrustDevice(String deviceName);

  /// English UI text for bluetoothTrustServiceDevice.
  ///
  /// In en, this message translates to:
  /// **'Only continue if you trust {deviceName}.'**
  String bluetoothTrustServiceDevice(String deviceName);

  /// English UI text for bluetoothWaitingForDevice.
  ///
  /// In en, this message translates to:
  /// **'{code} · waiting for the other device.'**
  String bluetoothWaitingForDevice(String code);

  /// English UI text for celsiusUnit.
  ///
  /// In en, this message translates to:
  /// **'°C'**
  String get celsiusUnit;

  /// English UI text for chargeProtocolFast.
  ///
  /// In en, this message translates to:
  /// **'FAST'**
  String get chargeProtocolFast;

  /// English UI text for chargeProtocolPowerDelivery.
  ///
  /// In en, this message translates to:
  /// **'PD'**
  String get chargeProtocolPowerDelivery;

  /// English UI text for chargeProtocolPps.
  ///
  /// In en, this message translates to:
  /// **'PPS'**
  String get chargeProtocolPps;

  /// English UI text for chargeProtocolVooc.
  ///
  /// In en, this message translates to:
  /// **'VOOC'**
  String get chargeProtocolVooc;

  /// Accessible label for the barrier that closes clipboard history.
  ///
  /// In en, this message translates to:
  /// **'Close clipboard history'**
  String get clipboardCloseHistory;

  /// Label for clearing all unpinned clipboard-history entries.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clipboardClearAll;

  /// Tooltip for deleting a clipboard-history entry.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get clipboardDelete;

  /// Accessible label for deleting a clipboard-history entry.
  ///
  /// In en, this message translates to:
  /// **'Delete clipboard item'**
  String get clipboardDeleteItem;

  /// Accessible instruction for the clipboard tray drag handle.
  ///
  /// In en, this message translates to:
  /// **'Drag clipboard tray toward its edge to close'**
  String get clipboardDragToClose;

  /// Clipboard-history empty-state guidance.
  ///
  /// In en, this message translates to:
  /// **'Copy text, an image, or files and they will appear here.'**
  String get clipboardEmptyDescription;

  /// Title shown when clipboard history has no entries.
  ///
  /// In en, this message translates to:
  /// **'Nothing captured yet'**
  String get clipboardEmptyTitle;

  /// Fallback label for a clipboard entry containing selected files.
  ///
  /// In en, this message translates to:
  /// **'File selection'**
  String get clipboardFileSelection;

  /// Explanation shown when clipboard history is hidden on the lock screen.
  ///
  /// In en, this message translates to:
  /// **'Clipboard contents stay hidden while the session is locked.'**
  String get clipboardHistoryLockedDescription;

  /// Title shown when clipboard history is hidden on the lock screen.
  ///
  /// In en, this message translates to:
  /// **'History is sealed'**
  String get clipboardHistoryLockedTitle;

  /// Accessible label for an image-file thumbnail in clipboard history.
  ///
  /// In en, this message translates to:
  /// **'Image file thumbnail'**
  String get clipboardImageFileThumbnail;

  /// Accessible label for an image preview in clipboard history.
  ///
  /// In en, this message translates to:
  /// **'Clipboard image preview'**
  String get clipboardImagePreview;

  /// Accessible interaction hint for a clipboard-history entry.
  ///
  /// In en, this message translates to:
  /// **'Activate to paste it into the focused app. Drag it to drop it.'**
  String get clipboardItemHint;

  /// Accessible summary of a clipboard-history entry.
  ///
  /// In en, this message translates to:
  /// **'{type} clipboard item. {preview}'**
  String clipboardItemSemantics(String type, String preview);

  /// Tooltip for pinning a clipboard-history entry.
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get clipboardPin;

  /// Accessible label for pinning a clipboard-history entry.
  ///
  /// In en, this message translates to:
  /// **'Pin clipboard item'**
  String get clipboardPinItem;

  /// Guidance shown when clipboard search has no results.
  ///
  /// In en, this message translates to:
  /// **'Try a different word, file type, or application.'**
  String get clipboardNoSearchResultsDescription;

  /// Title shown when clipboard search has no results.
  ///
  /// In en, this message translates to:
  /// **'No echoes found'**
  String get clipboardNoSearchResultsTitle;

  /// Fallback label when a clipboard image preview cannot be rendered.
  ///
  /// In en, this message translates to:
  /// **'Preview unavailable'**
  String get clipboardPreviewUnavailable;

  /// Accessible clipboard-entry type label for files.
  ///
  /// In en, this message translates to:
  /// **'FILES'**
  String get clipboardTypeFiles;

  /// Accessible clipboard-entry type label for an image.
  ///
  /// In en, this message translates to:
  /// **'IMAGE'**
  String get clipboardTypeImage;

  /// Accessible clipboard-entry type label for text.
  ///
  /// In en, this message translates to:
  /// **'TEXT'**
  String get clipboardTypeText;

  /// Tooltip for unpinning a clipboard-history entry.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get clipboardUnpin;

  /// Accessible label for unpinning a clipboard-history entry.
  ///
  /// In en, this message translates to:
  /// **'Unpin clipboard item'**
  String get clipboardUnpinItem;

  /// Explanation shown when the native clipboard-history service is unavailable.
  ///
  /// In en, this message translates to:
  /// **'The native history service did not answer.'**
  String get clipboardUnavailableDescription;

  /// Title shown when the native clipboard-history service is unavailable.
  ///
  /// In en, this message translates to:
  /// **'Clipboard bridge unavailable'**
  String get clipboardUnavailableTitle;

  /// English UI text for commonBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth'**
  String get commonBluetooth;

  /// English UI text for commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// English UI text for commonConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get commonConnecting;

  /// English UI text for commonError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get commonError;

  /// English UI text for commonLimited.
  ///
  /// In en, this message translates to:
  /// **'Limited'**
  String get commonLimited;

  /// English UI text for commonNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get commonNotConnected;

  /// English UI text for commonOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get commonOff;

  /// English UI text for commonOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get commonOn;

  /// English UI text for commonOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get commonOnline;

  /// English UI text for commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// English UI text for commonScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning…'**
  String get commonScanning;

  /// English UI text for commonTitleAndBody.
  ///
  /// In en, this message translates to:
  /// **'{title}. {body}'**
  String commonTitleAndBody(String title, String body);

  /// English UI text for commonUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get commonUnavailable;

  /// English UI text for commonVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get commonVolume;

  /// English UI text for commonWifi.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi'**
  String get commonWifi;

  /// English UI text for desktopActivateWindow.
  ///
  /// In en, this message translates to:
  /// **'Activate {windowTitle}'**
  String desktopActivateWindow(String windowTitle);

  /// English UI text for desktopAudioOutputDevicesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Audio output devices are unavailable.'**
  String get desktopAudioOutputDevicesUnavailable;

  /// Status shown for an audio output whose jack or route is explicitly unavailable.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get desktopAudioOutputDeviceNotConnected;

  /// English UI text for desktopApplicationAudioUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Application audio is unavailable.'**
  String get desktopApplicationAudioUnavailable;

  /// Heading for the dedicated row of recently opened launcher applications.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get desktopApplicationSuggestionsTitle;

  /// Fallback user name in the dashboard when the session has no account name.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get desktopCurrentUser;

  /// Expandable application audio mixer row in the desktop dashboard.
  ///
  /// In en, this message translates to:
  /// **'Mixer'**
  String get desktopMixerTitle;

  /// English UI text for desktopClearApplicationSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear application search'**
  String get desktopClearApplicationSearch;

  /// English UI text for desktopConnectDevice.
  ///
  /// In en, this message translates to:
  /// **'Connect {deviceName}'**
  String desktopConnectDevice(String deviceName);

  /// English UI text for desktopDisconnectDevice.
  ///
  /// In en, this message translates to:
  /// **'Disconnect {deviceName}'**
  String desktopDisconnectDevice(String deviceName);

  /// English UI text for desktopLoadingAudioOutputDevices.
  ///
  /// In en, this message translates to:
  /// **'Loading output devices…'**
  String get desktopLoadingAudioOutputDevices;

  /// English UI text for desktopEnableBluetoothForDevices.
  ///
  /// In en, this message translates to:
  /// **'Turn on Bluetooth to see devices.'**
  String get desktopEnableBluetoothForDevices;

  /// English UI text for desktopGpuLabel.
  ///
  /// In en, this message translates to:
  /// **'GPU'**
  String get desktopGpuLabel;

  /// English UI text for desktopGpuPresetAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get desktopGpuPresetAutomatic;

  /// English UI text for desktopGpuPresetHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get desktopGpuPresetHigh;

  /// English UI text for desktopGpuPresetLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get desktopGpuPresetLow;

  /// English UI text for desktopLaunchApplication.
  ///
  /// In en, this message translates to:
  /// **'Launch {applicationName}'**
  String desktopLaunchApplication(String applicationName);

  /// English UI text for desktopLoadingApplications.
  ///
  /// In en, this message translates to:
  /// **'Loading applications…'**
  String get desktopLoadingApplications;

  /// English UI text for desktopNoApplicationAudio.
  ///
  /// In en, this message translates to:
  /// **'No applications are playing audio.'**
  String get desktopNoApplicationAudio;

  /// English UI text for desktopNoAudioOutputDevices.
  ///
  /// In en, this message translates to:
  /// **'No audio output devices found.'**
  String get desktopNoAudioOutputDevices;

  /// English UI text for desktopNoApplicationsFound.
  ///
  /// In en, this message translates to:
  /// **'No applications found'**
  String get desktopNoApplicationsFound;

  /// English UI text for desktopOpenNotificationCenter.
  ///
  /// In en, this message translates to:
  /// **'Open notification center'**
  String get desktopOpenNotificationCenter;

  /// English UI text for desktopOpenNotificationCenterUnread.
  ///
  /// In en, this message translates to:
  /// **'Open notification center · {count} unread'**
  String desktopOpenNotificationCenterUnread(int count);

  /// English UI text for desktopOpenPowerControls.
  ///
  /// In en, this message translates to:
  /// **'Open power controls'**
  String get desktopOpenPowerControls;

  /// English UI text for desktopPboBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get desktopPboBalanced;

  /// English UI text for desktopPboLabel.
  ///
  /// In en, this message translates to:
  /// **'PBO'**
  String get desktopPboLabel;

  /// English UI text for desktopPboPerformance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get desktopPboPerformance;

  /// English UI text for desktopPboSilent.
  ///
  /// In en, this message translates to:
  /// **'Silent'**
  String get desktopPboSilent;

  /// English UI text for desktopPowerModesTitle.
  ///
  /// In en, this message translates to:
  /// **'Power modes'**
  String get desktopPowerModesTitle;

  /// English UI text for desktopPowerModesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Power modes are unavailable.'**
  String get desktopPowerModesUnavailable;

  /// English UI text for desktopRefreshBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Refresh Bluetooth devices'**
  String get desktopRefreshBluetooth;

  /// English UI text for desktopRefreshPowerModes.
  ///
  /// In en, this message translates to:
  /// **'Refresh power modes'**
  String get desktopRefreshPowerModes;

  /// English UI text for desktopRestoreWindow.
  ///
  /// In en, this message translates to:
  /// **'Restore {windowTitle}'**
  String desktopRestoreWindow(String windowTitle);

  /// English UI text for desktopScanBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Scan for Bluetooth devices'**
  String get desktopScanBluetooth;

  /// English UI text for desktopSelectAudioOutputDevice.
  ///
  /// In en, this message translates to:
  /// **'Select audio output device'**
  String get desktopSelectAudioOutputDevice;

  /// English UI text for desktopScanningBluetoothDevices.
  ///
  /// In en, this message translates to:
  /// **'Scanning for Bluetooth devices…'**
  String get desktopScanningBluetoothDevices;

  /// English UI text for desktopSearchApplications.
  ///
  /// In en, this message translates to:
  /// **'Search applications'**
  String get desktopSearchApplications;

  /// English UI text for desktopSystemProfile.
  ///
  /// In en, this message translates to:
  /// **'System profile'**
  String get desktopSystemProfile;

  /// English UI text for desktopSystemProfileBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get desktopSystemProfileBalanced;

  /// English UI text for desktopSystemProfilePerformance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get desktopSystemProfilePerformance;

  /// English UI text for desktopSystemProfilePowerSaver.
  ///
  /// In en, this message translates to:
  /// **'Power saver'**
  String get desktopSystemProfilePowerSaver;

  /// English UI text for desktopTurnBluetoothOff.
  ///
  /// In en, this message translates to:
  /// **'Turn Bluetooth off'**
  String get desktopTurnBluetoothOff;

  /// English UI text for desktopTurnBluetoothOn.
  ///
  /// In en, this message translates to:
  /// **'Turn Bluetooth on'**
  String get desktopTurnBluetoothOn;

  /// English UI text for desktopVolumeForApplication.
  ///
  /// In en, this message translates to:
  /// **'Volume for {applicationName}'**
  String desktopVolumeForApplication(String applicationName);

  /// English UI text for frameMilliseconds.
  ///
  /// In en, this message translates to:
  /// **'~{value} ms'**
  String frameMilliseconds(String value);

  /// English UI text for frameMillisecondsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'--.- ms'**
  String get frameMillisecondsUnavailable;

  /// English UI text for frameShellPhases.
  ///
  /// In en, this message translates to:
  /// **'UI {build}  R {raster}  GAP {gap}'**
  String frameShellPhases(String build, String raster, String gap);

  /// English UI text for frameShellRendering.
  ///
  /// In en, this message translates to:
  /// **'SHELL · {refreshRate} HZ · RENDER'**
  String frameShellRendering(int refreshRate);

  /// English UI text for frameShellStats.
  ///
  /// In en, this message translates to:
  /// **'AVG {average}  MAX {maximum}  OVER {overBudget}'**
  String frameShellStats(String average, String maximum, int overBudget);

  /// English UI text for frameShellWaiting.
  ///
  /// In en, this message translates to:
  /// **'SHELL · WAIT'**
  String get frameShellWaiting;

  /// English UI text for launchOpeningApplication.
  ///
  /// In en, this message translates to:
  /// **'Opening {applicationName}'**
  String launchOpeningApplication(String applicationName);

  /// English UI text for localApplicationNotRegistered.
  ///
  /// In en, this message translates to:
  /// **'Local application “{appId}” is not registered.'**
  String localApplicationNotRegistered(String appId);

  /// English UI text for lockAuthenticating.
  ///
  /// In en, this message translates to:
  /// **'Authenticating…'**
  String get lockAuthenticating;

  /// English UI text for lockAuthenticationResponse.
  ///
  /// In en, this message translates to:
  /// **'Authentication response'**
  String get lockAuthenticationResponse;

  /// English UI text for lockAuthenticationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Authentication is unavailable.'**
  String get lockAuthenticationUnavailable;

  /// English UI text for lockCpuLabel.
  ///
  /// In en, this message translates to:
  /// **'CPU'**
  String get lockCpuLabel;

  /// Over the date on the phone's always-on picture while a desk keeps the session unlocked.
  ///
  /// In en, this message translates to:
  /// **'Desktop mode enabled'**
  String get lockDesktopModeEnabled;

  /// English UI text for lockDesktopPromptDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter your password to unlock this desktop session.'**
  String get lockDesktopPromptDescription;

  /// Android's lock screen line while plugged in and full.
  ///
  /// In en, this message translates to:
  /// **'Charged'**
  String get lockIndicationCharged;

  /// Android's lock screen line while charging.
  ///
  /// In en, this message translates to:
  /// **'{percent}% • Charging'**
  String lockIndicationCharging(int percent);

  /// Android's lock screen line while fast charging.
  ///
  /// In en, this message translates to:
  /// **'{percent}% • Charging rapidly'**
  String lockIndicationChargingRapidly(int percent);

  /// Android's lock screen line while charging wirelessly (keyguard_plugged_in_wireless).
  ///
  /// In en, this message translates to:
  /// **'{percent}% • Charging wirelessly'**
  String lockIndicationChargingWirelessly(int percent);

  /// Android's lock screen line while charging, with the time to full (keyguard_indication_charging_time).
  ///
  /// In en, this message translates to:
  /// **'{percent}% • Charging • Full in {time}'**
  String lockIndicationChargingTime(int percent, String time);

  /// Android's lock screen line while fast charging, with the time to full.
  ///
  /// In en, this message translates to:
  /// **'{percent}% • Charging rapidly • Full in {time}'**
  String lockIndicationChargingRapidlyTime(int percent, String time);

  /// Android's lock screen line while charging wirelessly, with the time to full.
  ///
  /// In en, this message translates to:
  /// **'{percent}% • Charging wirelessly • Full in {time}'**
  String lockIndicationChargingWirelesslyTime(int percent, String time);

  /// A short duration (Android's formatShortElapsedTime).
  ///
  /// In en, this message translates to:
  /// **'{hours} hr, {minutes} min'**
  String durationShortHoursMinutes(int hours, int minutes);

  /// A short duration in whole hours.
  ///
  /// In en, this message translates to:
  /// **'{hours} hr'**
  String durationShortHours(int hours);

  /// A short duration in minutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String durationShortMinutes(int minutes);

  /// The Dynamic Bar's lock screen battery chip while Battery Saver is on (ax_dynamic_bar_saver).
  ///
  /// In en, this message translates to:
  /// **'Saver'**
  String get dynamicBarSaver;

  /// Android's lock screen hint after a tap on the face.
  ///
  /// In en, this message translates to:
  /// **'Swipe up to open'**
  String get lockIndicationSwipeUp;

  /// English UI text for lockMetricUnavailable.
  ///
  /// In en, this message translates to:
  /// **'--'**
  String get lockMetricUnavailable;

  /// English UI text for lockPamVerified.
  ///
  /// In en, this message translates to:
  /// **'Identity verified'**
  String get lockPamVerified;

  /// English UI text for lockPasswordObscured.
  ///
  /// In en, this message translates to:
  /// **'Password, obscured'**
  String get lockPasswordObscured;

  /// English UI text for lockPerformanceMetric.
  ///
  /// In en, this message translates to:
  /// **'{label}: {value}'**
  String lockPerformanceMetric(String label, String value);

  /// English UI text for lockPerformanceStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Desktop performance status'**
  String get lockPerformanceStatusLabel;

  /// English UI text for lockPleaseWait.
  ///
  /// In en, this message translates to:
  /// **'Please wait…'**
  String get lockPleaseWait;

  /// English UI text for lockRetryInSeconds.
  ///
  /// In en, this message translates to:
  /// **'Try again in {seconds} s'**
  String lockRetryInSeconds(int seconds);

  /// English UI text for lockScreenSemanticsLabel.
  ///
  /// In en, this message translates to:
  /// **'Desktop lock screen'**
  String get lockScreenSemanticsLabel;

  /// English UI text for lockSignInSemantics.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Larks'**
  String get lockSignInSemantics;

  /// English UI text for lockTemperature.
  ///
  /// In en, this message translates to:
  /// **'{temperature}°C'**
  String lockTemperature(int temperature);

  /// English UI text for lockTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get lockTryAgain;

  /// English UI text for lockUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get lockUnlock;

  /// English UI text for lockUnlockLarks.
  ///
  /// In en, this message translates to:
  /// **'Unlock Larks'**
  String get lockUnlockLarks;

  /// English UI text for lockWaitingForAuthentication.
  ///
  /// In en, this message translates to:
  /// **'Waiting for authentication…'**
  String get lockWaitingForAuthentication;

  /// English UI text for lockWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get lockWelcomeBack;

  /// English UI text for longDate.
  ///
  /// In en, this message translates to:
  /// **'{weekday} {day} {month}'**
  String longDate(String weekday, int day, String month);

  /// Accessible label for the system bar media controls.
  ///
  /// In en, this message translates to:
  /// **'Media controls'**
  String get mediaControls;

  /// Accessible label for the next-track action.
  ///
  /// In en, this message translates to:
  /// **'Next track'**
  String get mediaNext;

  /// Heading for the active media popup.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get mediaNowPlaying;

  /// Accessible label for pausing media.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get mediaPause;

  /// Accessible label for playing media.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get mediaPlay;

  /// Accessible label for the previous-track action.
  ///
  /// In en, this message translates to:
  /// **'Previous track'**
  String get mediaPrevious;

  /// English UI text for metricCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU'**
  String get metricCpu;

  /// English UI text for monthApril.
  ///
  /// In en, this message translates to:
  /// **'April'**
  String get monthApril;

  /// English UI text for monthAugust.
  ///
  /// In en, this message translates to:
  /// **'August'**
  String get monthAugust;

  /// English UI text for monthDecember.
  ///
  /// In en, this message translates to:
  /// **'December'**
  String get monthDecember;

  /// English UI text for monthFebruary.
  ///
  /// In en, this message translates to:
  /// **'February'**
  String get monthFebruary;

  /// English UI text for monthJanuary.
  ///
  /// In en, this message translates to:
  /// **'January'**
  String get monthJanuary;

  /// English UI text for monthJuly.
  ///
  /// In en, this message translates to:
  /// **'July'**
  String get monthJuly;

  /// English UI text for monthJune.
  ///
  /// In en, this message translates to:
  /// **'June'**
  String get monthJune;

  /// English UI text for monthMarch.
  ///
  /// In en, this message translates to:
  /// **'March'**
  String get monthMarch;

  /// English UI text for monthMay.
  ///
  /// In en, this message translates to:
  /// **'May'**
  String get monthMay;

  /// English UI text for monthNovember.
  ///
  /// In en, this message translates to:
  /// **'November'**
  String get monthNovember;

  /// English UI text for monthOctober.
  ///
  /// In en, this message translates to:
  /// **'October'**
  String get monthOctober;

  /// English UI text for monthSeptember.
  ///
  /// In en, this message translates to:
  /// **'September'**
  String get monthSeptember;

  /// English UI text for notificationDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss notification'**
  String get notificationDismiss;

  /// English UI text for notificationGeneric.
  ///
  /// In en, this message translates to:
  /// **'Notification'**
  String get notificationGeneric;

  /// Button that folds an expanded notification group back into one card.
  ///
  /// In en, this message translates to:
  /// **'Collapse notifications from {applicationName}'**
  String notificationGroupCollapse(String applicationName);

  /// Tapping a stacked notification group shows its notifications.
  ///
  /// In en, this message translates to:
  /// **'Show {count} notifications from {applicationName}'**
  String notificationGroupExpand(int count, String applicationName);

  /// Header of a stacked notification group: app and how many notifications it holds.
  ///
  /// In en, this message translates to:
  /// **'{applicationName} · {count}'**
  String notificationGroupHeader(String applicationName, int count);

  /// One message of a conversation in a notification.
  ///
  /// In en, this message translates to:
  /// **'{sender}: {text}'**
  String notificationMessage(String sender, String text);

  /// English UI text for notificationNew.
  ///
  /// In en, this message translates to:
  /// **'New notification'**
  String get notificationNew;

  /// English UI text for notificationOpen.
  ///
  /// In en, this message translates to:
  /// **'Open {summary}'**
  String notificationOpen(String summary);

  /// English UI text for notificationProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress: {percent}%'**
  String notificationProgress(int percent);

  /// English UI text for notificationSemantics.
  ///
  /// In en, this message translates to:
  /// **'{applicationName}: {summary}'**
  String notificationSemantics(String applicationName, String summary);

  /// English UI text for notificationSemanticsWithBody.
  ///
  /// In en, this message translates to:
  /// **'{applicationName}: {summary}. {body}'**
  String notificationSemanticsWithBody(
    String applicationName,
    String summary,
    String body,
  );

  /// English UI text for notificationsAllQuiet.
  ///
  /// In en, this message translates to:
  /// **'All quiet'**
  String get notificationsAllQuiet;

  /// English UI text for notificationsClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all notifications'**
  String get notificationsClearAll;

  /// English UI text for notificationsCloseCenter.
  ///
  /// In en, this message translates to:
  /// **'Close notification center'**
  String get notificationsCloseCenter;

  /// English UI text for notificationsDisableDoNotDisturb.
  ///
  /// In en, this message translates to:
  /// **'Disable do not disturb'**
  String get notificationsDisableDoNotDisturb;

  /// English UI text for notificationsDoNotDisturbSemantics.
  ///
  /// In en, this message translates to:
  /// **'Do not disturb is on. Ordinary banners are silent. Critical notifications can still appear.'**
  String get notificationsDoNotDisturbSemantics;

  /// English UI text for notificationsEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'New notifications will appear here.'**
  String get notificationsEmptyDescription;

  /// English UI text for notificationsEnableDoNotDisturb.
  ///
  /// In en, this message translates to:
  /// **'Enable do not disturb'**
  String get notificationsEnableDoNotDisturb;

  /// English UI text for notificationsLoadingPolicy.
  ///
  /// In en, this message translates to:
  /// **'Loading do not disturb policy'**
  String get notificationsLoadingPolicy;

  /// English UI text for notificationsLockPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Lock screen notification privacy'**
  String get notificationsLockPrivacy;

  /// English UI text for notificationsNone.
  ///
  /// In en, this message translates to:
  /// **'No notifications'**
  String get notificationsNone;

  /// English UI text for notificationsOnLockScreen.
  ///
  /// In en, this message translates to:
  /// **'On lock screen'**
  String get notificationsOnLockScreen;

  /// English UI text for notificationsPreviewFull.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get notificationsPreviewFull;

  /// English UI text for notificationsPreviewHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get notificationsPreviewHidden;

  /// English UI text for notificationsPreviewModeSemantics.
  ///
  /// In en, this message translates to:
  /// **'{mode} lock screen previews'**
  String notificationsPreviewModeSemantics(String mode);

  /// English UI text for notificationsQuietMode.
  ///
  /// In en, this message translates to:
  /// **'Quiet mode · critical alerts can bypass'**
  String get notificationsQuietMode;

  /// English UI text for notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// English UI text for notificationsUnread.
  ///
  /// In en, this message translates to:
  /// **'Unread notifications: {count}'**
  String notificationsUnread(int count);

  /// English UI text for numberValue.
  ///
  /// In en, this message translates to:
  /// **'{value}'**
  String numberValue(int value);

  /// English UI text for oskArrowDown.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get oskArrowDown;

  /// English UI text for oskArrowUp.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get oskArrowUp;

  /// English UI text for oskBackspace.
  ///
  /// In en, this message translates to:
  /// **'Backspace'**
  String get oskBackspace;

  /// English UI text for oskCapsLock.
  ///
  /// In en, this message translates to:
  /// **'Caps lock'**
  String get oskCapsLock;

  /// English UI text for oskEnter.
  ///
  /// In en, this message translates to:
  /// **'Enter'**
  String get oskEnter;

  /// English UI text for oskLetters.
  ///
  /// In en, this message translates to:
  /// **'Letters'**
  String get oskLetters;

  /// English UI text for oskLettersKey.
  ///
  /// In en, this message translates to:
  /// **'ABC'**
  String get oskLettersKey;

  /// English UI text for oskMoreSymbols.
  ///
  /// In en, this message translates to:
  /// **'More symbols'**
  String get oskMoreSymbols;

  /// English UI text for oskMoreSymbolsKey.
  ///
  /// In en, this message translates to:
  /// **'=<'**
  String get oskMoreSymbolsKey;

  /// English UI text for oskNumbersAndSymbols.
  ///
  /// In en, this message translates to:
  /// **'Numbers and symbols'**
  String get oskNumbersAndSymbols;

  /// English UI text for oskNumbersAndSymbolsKey.
  ///
  /// In en, this message translates to:
  /// **'?123'**
  String get oskNumbersAndSymbolsKey;

  /// English UI text for oskShift.
  ///
  /// In en, this message translates to:
  /// **'Shift'**
  String get oskShift;

  /// English UI text for oskSpace.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get oskSpace;

  /// English UI text for outputBrightnessSemantics.
  ///
  /// In en, this message translates to:
  /// **'{outputName} brightness'**
  String outputBrightnessSemantics(String outputName);

  /// English UI text for outputVolumeSemantics.
  ///
  /// In en, this message translates to:
  /// **'Output volume'**
  String get outputVolumeSemantics;

  /// Button that shows the volume sliders for media, notifications, ringtone, alarms and calls.
  ///
  /// In en, this message translates to:
  /// **'Volume for each kind of sound'**
  String get volumeRolesShow;

  /// English UI text for overviewNoWindows.
  ///
  /// In en, this message translates to:
  /// **'No windows'**
  String get overviewNoWindows;

  /// Recents action that screenshots the centred app.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get overviewScreenshot;

  /// Recents card menu item that closes the app.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get overviewClear;

  /// Recents action that closes every app.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get overviewClearAll;

  /// English UI text for percentCompact.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String percentCompact(int percent);

  /// English UI text for percentSign.
  ///
  /// In en, this message translates to:
  /// **'%'**
  String get percentSign;

  /// English UI text for percentValue.
  ///
  /// In en, this message translates to:
  /// **'{percent} percent'**
  String percentValue(int percent);

  /// English UI text for powerActionHibernate.
  ///
  /// In en, this message translates to:
  /// **'Hibernate'**
  String get powerActionHibernate;

  /// English UI text for powerActionHibernateDescription.
  ///
  /// In en, this message translates to:
  /// **'Save the session to disk'**
  String get powerActionHibernateDescription;

  /// English UI text for powerMenuLockdown.
  ///
  /// In en, this message translates to:
  /// **'Lockdown'**
  String get powerMenuLockdown;

  /// English UI text for powerMenuTorch.
  ///
  /// In en, this message translates to:
  /// **'Flashlight'**
  String get powerMenuTorch;

  /// English UI text for powerMenuRgbLights.
  ///
  /// In en, this message translates to:
  /// **'RGB lights'**
  String get powerMenuRgbLights;

  /// English UI text for powerMenuAirplane.
  ///
  /// In en, this message translates to:
  /// **'Airplane mode'**
  String get powerMenuAirplane;

  /// The menu over a game: Quit game.
  ///
  /// In en, this message translates to:
  /// **'Quit game'**
  String get gameMenuQuit;

  /// The menu over a game: Tap again to quit.
  ///
  /// In en, this message translates to:
  /// **'Tap again to quit'**
  String get gameMenuQuitConfirm;

  /// The menu over a game: Return to Steam.
  ///
  /// In en, this message translates to:
  /// **'Back to Steam'**
  String get gameMenuSteam;

  /// The menu over a game: Screenshot.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get gameMenuScreenshot;

  /// The menu over a game: Record screen.
  ///
  /// In en, this message translates to:
  /// **'Record screen'**
  String get gameMenuRecord;

  /// The menu over a game: Stop recording.
  ///
  /// In en, this message translates to:
  /// **'Stop recording'**
  String get gameMenuRecordStop;

  /// The menu over a game: This game.
  ///
  /// In en, this message translates to:
  /// **'This game'**
  String get gameMenuThisGame;

  /// The menu over a game: Keep brightness steady.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get gameMenuBrightness;

  /// Under the game menu's Brightness tile: adaptive brightness waits while this game is in front.
  ///
  /// In en, this message translates to:
  /// **'Steady'**
  String get gameMenuBrightnessSteady;

  /// Under the game menu's Brightness tile: adaptive brightness goes on as usual.
  ///
  /// In en, this message translates to:
  /// **'Adaptive'**
  String get gameMenuBrightnessAdaptive;

  /// The menu over a game: Keep screen on.
  ///
  /// In en, this message translates to:
  /// **'Keep screen on'**
  String get gameMenuAwake;

  /// The menu over a game: Notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get gameMenuNotifications;

  /// The menu over a game: Pop up.
  ///
  /// In en, this message translates to:
  /// **'Pop up'**
  String get gameMenuNotificationsPopUp;

  /// The menu over a game: Text.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get gameMenuNotificationsText;

  /// The menu over a game: None.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get gameMenuNotificationsNone;

  /// The menu over a game: Performance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get gameMenuPerformance;

  /// Under Edit tiles, for the game menu: its tiles have one size.
  ///
  /// In en, this message translates to:
  /// **'Hold a tile to move it, tap it to remove it'**
  String get gameMenuEditSubtitle;

  /// Tile and panel: the controller drawn over a game
  ///
  /// In en, this message translates to:
  /// **'Touch controls'**
  String get gameMenuPad;

  /// Tile and panel: the resolution and frame rate of a game
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get gameMenuGraphics;

  /// Graphics tile: full resolution, any frame rate
  ///
  /// In en, this message translates to:
  /// **'No limits'**
  String get gameGraphicsFull;

  /// Graphics tile, greyed out, in Steam's own window: only the games in it have these settings
  ///
  /// In en, this message translates to:
  /// **'In its games'**
  String get gameGraphicsNotSteam;

  /// Title over the resolutions a game can be held to
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get gameGraphicsResolution;

  /// Under the resolutions
  ///
  /// In en, this message translates to:
  /// **'Lower is easier on the battery and the heat, and less sharp.'**
  String get gameGraphicsResolutionNote;

  /// Under the resolutions of a Linux game, which follows while it runs
  ///
  /// In en, this message translates to:
  /// **'Takes effect at once. Lower is easier on the battery and the heat, and less sharp. An emulator also has a resolution setting of its own.'**
  String get gameGraphicsLiveNote;

  /// Under the resolutions, once another was chosen while the game runs
  ///
  /// In en, this message translates to:
  /// **'The new resolution takes effect when the game starts again. Save first: restarting closes it.'**
  String get gameGraphicsRestartNote;

  /// Closes the game and opens it again
  ///
  /// In en, this message translates to:
  /// **'Restart game'**
  String get gameGraphicsRestart;

  /// Title over the frame rates a game can be held to
  ///
  /// In en, this message translates to:
  /// **'Frame rate limit'**
  String get gameGraphicsFrameRate;

  /// The game may draw as many frames as it likes
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get gameGraphicsNoLimit;

  /// Under the frame rates
  ///
  /// In en, this message translates to:
  /// **'Takes effect at once.'**
  String get gameGraphicsFrameRateNote;

  /// Under the frame rates of a Steam or Linux game
  ///
  /// In en, this message translates to:
  /// **'Takes effect at once. If a game draws more than this, turn on V-Sync in its own settings.'**
  String get gameGraphicsVsyncNote;

  /// A frame rate limit
  ///
  /// In en, this message translates to:
  /// **'{fps} fps'**
  String gameGraphicsFps(int fps);

  /// The on-screen controller does not show, but the shoulder triggers touch the game
  ///
  /// In en, this message translates to:
  /// **'Triggers only'**
  String get gamePadTriggersOnly;

  /// What a shoulder trigger does: a touch at a place the owner chose
  ///
  /// In en, this message translates to:
  /// **'Touches the screen'**
  String get gamePadTriggerTouch;

  /// Under the shoulder triggers, once one touches the screen
  ///
  /// In en, this message translates to:
  /// **'Drag L and R to where they touch under Edit layout.'**
  String get gamePadTriggerTouchHint;

  /// The place the left shoulder trigger touches
  ///
  /// In en, this message translates to:
  /// **'Left trigger touch'**
  String get gamePadTouchLeft;

  /// The place the right shoulder trigger touches
  ///
  /// In en, this message translates to:
  /// **'Right trigger touch'**
  String get gamePadTouchRight;

  /// In the layout, about the places the shoulder triggers touch
  ///
  /// In en, this message translates to:
  /// **'Drag it to what the trigger should touch. It does not show while you play. Upright and sideways have their own places.'**
  String get gamePadTouchHint;

  /// The on-screen controller shows
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get gamePadOn;

  /// The on-screen controller does not show
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get gamePadOff;

  /// Opens the layout of the on-screen controller
  ///
  /// In en, this message translates to:
  /// **'Edit layout'**
  String get gamePadEdit;

  /// Switch for the on-screen controller
  ///
  /// In en, this message translates to:
  /// **'Show in this game'**
  String get gamePadShow;

  /// How see-through the on-screen controller is
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get gamePadOpacity;

  /// Switch: no on-screen controls while a controller is connected
  ///
  /// In en, this message translates to:
  /// **'Hide with a controller'**
  String get gamePadHides;

  /// Under the switches of the on-screen controller
  ///
  /// In en, this message translates to:
  /// **'Hidden now, because a controller is connected.'**
  String get gamePadHidden;

  /// Whose names the buttons wear
  ///
  /// In en, this message translates to:
  /// **'Button names'**
  String get gamePadLabels;

  /// Switch
  ///
  /// In en, this message translates to:
  /// **'Vibrate when pressed'**
  String get gamePadVibrate;

  /// The phone's gyroscope is the controller's
  ///
  /// In en, this message translates to:
  /// **'Motion from the phone'**
  String get gamePadGyro;

  /// What the phone's left trigger presses
  ///
  /// In en, this message translates to:
  /// **'Left shoulder trigger'**
  String get gamePadLeftTrigger;

  /// What the phone's right trigger presses
  ///
  /// In en, this message translates to:
  /// **'Right shoulder trigger'**
  String get gamePadRightTrigger;

  /// The shoulder trigger does what it did
  ///
  /// In en, this message translates to:
  /// **'Unchanged'**
  String get gamePadTriggerOff;

  /// Title over the button that makes this the starting layout
  ///
  /// In en, this message translates to:
  /// **'Other games'**
  String get gamePadStarting;

  /// Makes this controller the one games without their own start from
  ///
  /// In en, this message translates to:
  /// **'Start new games with this'**
  String get gamePadStartingUse;

  /// After it was tapped
  ///
  /// In en, this message translates to:
  /// **'New games start with this'**
  String get gamePadStartingDone;

  /// Title of the editor's card
  ///
  /// In en, this message translates to:
  /// **'Controller layout'**
  String get gamePadLayout;

  /// In the editor's card
  ///
  /// In en, this message translates to:
  /// **'Drag a control to move it, tap it to change it. Upright and sideways have their own layout.'**
  String get gamePadLayoutHint;

  /// Adds a control
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get gamePadAdd;

  /// Title over the controls to add
  ///
  /// In en, this message translates to:
  /// **'What to add'**
  String get gamePadAddHint;

  /// Puts the standard layout back
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get gamePadReset;

  /// Leaves without saving
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get gamePadCancel;

  /// Saves the layout
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get gamePadSave;

  /// Of a control
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get gamePadSize;

  /// A control
  ///
  /// In en, this message translates to:
  /// **'D-pad'**
  String get gamePadDpad;

  /// A control
  ///
  /// In en, this message translates to:
  /// **'Left stick'**
  String get gamePadLeftStick;

  /// A control
  ///
  /// In en, this message translates to:
  /// **'Right stick'**
  String get gamePadRightStick;

  /// Title over what a stick does
  ///
  /// In en, this message translates to:
  /// **'Stick'**
  String get gamePadStickIs;

  /// The stick's middle is where the finger lands
  ///
  /// In en, this message translates to:
  /// **'Starts anywhere in its area'**
  String get gamePadFloating;

  /// The stick is dragged along by a finger that goes past its end
  ///
  /// In en, this message translates to:
  /// **'Follows the finger'**
  String get gamePadFollows;

  /// Under the options of a stick that starts anywhere in its area
  ///
  /// In en, this message translates to:
  /// **'Drag the round corner to change the size of its area. While you play, the stick only shows under your finger. Add an area switch to turn it off for a moment.'**
  String get gamePadAreaHint;

  /// A control that turns the areas of the sticks off and on while playing
  ///
  /// In en, this message translates to:
  /// **'Area switch'**
  String get gamePadAreas;

  /// Under the options of the area switch
  ///
  /// In en, this message translates to:
  /// **'Turns the areas of the sticks off, to touch the game there, and on again. The sticks then stay in their places.'**
  String get gamePadAreasHint;

  /// A control: the touchpad of a DualSense
  ///
  /// In en, this message translates to:
  /// **'Touchpad'**
  String get gamePadTouchpad;

  /// A control that only presses the touchpad
  ///
  /// In en, this message translates to:
  /// **'Touchpad button'**
  String get gamePadTouchpadClick;

  /// A button that presses a stick in
  ///
  /// In en, this message translates to:
  /// **'{name} (stick click)'**
  String gamePadStickClick(String name);

  /// A second tap presses the stick in
  ///
  /// In en, this message translates to:
  /// **'Double-tap presses it'**
  String get gamePadClick;

  /// Title over the buttons a control presses
  ///
  /// In en, this message translates to:
  /// **'Presses (more than one is a combination)'**
  String get gamePadPresses;

  /// Title over how a button behaves
  ///
  /// In en, this message translates to:
  /// **'When tapped'**
  String get gamePadBehaviour;

  /// A button that latches
  ///
  /// In en, this message translates to:
  /// **'Stays down until tapped again'**
  String get gamePadLatch;

  /// Takes a control away
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get gamePadRemove;

  /// Adds another like this one
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get gamePadCopy;

  /// The menu over a game: Performance overlay.
  ///
  /// In en, this message translates to:
  /// **'Stats overlay'**
  String get gameMenuOverlay;

  /// A performance profile of a game.
  ///
  /// In en, this message translates to:
  /// **'Eco'**
  String get gamePowerEco;

  /// Under Eco.
  ///
  /// In en, this message translates to:
  /// **'Lower clocks, less heat, longer battery'**
  String get gamePowerEcoAbout;

  /// A performance profile of a game.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get gamePowerBalanced;

  /// Under Balanced.
  ///
  /// In en, this message translates to:
  /// **'The phone decides, as it does without a game'**
  String get gamePowerBalancedAbout;

  /// A performance profile of a game.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get gamePowerHigh;

  /// Under Performance.
  ///
  /// In en, this message translates to:
  /// **'Quicker to react, with fan and liquid cooling on'**
  String get gamePowerHighAbout;

  /// A performance profile of a game.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get gamePowerMax;

  /// Under Max.
  ///
  /// In en, this message translates to:
  /// **'Highest clocks, with fan and pump at full speed'**
  String get gamePowerMaxAbout;

  /// Performance profile of a game that ignores how hot the case gets
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get gamePowerUnlimited;

  /// What the unlimited performance profile does
  ///
  /// In en, this message translates to:
  /// **'Max, without slowing down when the phone gets hot'**
  String get gamePowerUnlimitedAbout;

  /// A performance profile of a game.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get gamePowerCustom;

  /// Under Custom.
  ///
  /// In en, this message translates to:
  /// **'Your own limits for this game'**
  String get gamePowerCustomAbout;

  /// The highest clock of the phone's cores.
  ///
  /// In en, this message translates to:
  /// **'CPU limit'**
  String get gamePowerCpu;

  /// The highest clock of the fastest cores.
  ///
  /// In en, this message translates to:
  /// **'Prime CPU limit'**
  String get gamePowerCpuPrime;

  /// The highest clock of the graphics.
  ///
  /// In en, this message translates to:
  /// **'GPU limit'**
  String get gamePowerGpu;

  /// How bright the lights are in a game.
  ///
  /// In en, this message translates to:
  /// **'Lights'**
  String get gamePowerLights;

  /// A fan or pump mode.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get gamePowerAuto;

  /// A fan or pump mode.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get gamePowerOff;

  /// A fan mode.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get gamePowerLow;

  /// A fan mode.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get gamePowerFanHigh;

  /// A pump mode.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get gamePowerOn;

  /// Button before a slider.
  ///
  /// In en, this message translates to:
  /// **'Lower'**
  String get gamePowerLower;

  /// Button after a slider.
  ///
  /// In en, this message translates to:
  /// **'Raise'**
  String get gamePowerRaise;

  /// Under the performance profiles.
  ///
  /// In en, this message translates to:
  /// **'The phone still slows down by itself when it gets too hot'**
  String get gamePowerHeat;

  /// Warning under the unlimited performance profile
  ///
  /// In en, this message translates to:
  /// **'The phone can get too hot to hold. It only slows down to protect itself, and drains the battery faster.'**
  String get gamePowerUnlimitedHeat;

  /// No stats over a game.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get gameStatsOff;

  /// Under Off.
  ///
  /// In en, this message translates to:
  /// **'Nothing over the game'**
  String get gameStatsOffAbout;

  /// A level of stats over a game.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get gameStatsFps;

  /// Under Frame rate.
  ///
  /// In en, this message translates to:
  /// **'Only the frame rate'**
  String get gameStatsFpsAbout;

  /// A level of stats over a game.
  ///
  /// In en, this message translates to:
  /// **'Bar'**
  String get gameStatsBar;

  /// Under Bar.
  ///
  /// In en, this message translates to:
  /// **'One line with load, heat and power'**
  String get gameStatsBarAbout;

  /// A level of stats over a game.
  ///
  /// In en, this message translates to:
  /// **'Detailed'**
  String get gameStatsDetailed;

  /// Under Detailed.
  ///
  /// In en, this message translates to:
  /// **'The same as a list, with the frame time and the lowest, average and highest FPS'**
  String get gameStatsDetailedAbout;

  /// A level of stats over a game.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get gameStatsFull;

  /// Under Full.
  ///
  /// In en, this message translates to:
  /// **'Everything, with a graph of the frame times'**
  String get gameStatsFullAbout;

  /// A choice of stats over a game
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get gameStatsCustom;

  /// What the custom choice does
  ///
  /// In en, this message translates to:
  /// **'What you pick below, for every game'**
  String get gameStatsCustomAbout;

  /// Title: line or list
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get gameStatsLayout;

  /// Layout of the stats
  ///
  /// In en, this message translates to:
  /// **'One line'**
  String get gameStatsLine;

  /// Layout of the stats
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get gameStatsList;

  /// Title over the stats to pick
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get gameStatsShown;

  /// Lowest, average and highest frame rate; short
  ///
  /// In en, this message translates to:
  /// **'Min/avg/max'**
  String get gameStatsRange;

  /// Time of one frame; short
  ///
  /// In en, this message translates to:
  /// **'Frame'**
  String get gameStatsFrame;

  /// A stat
  ///
  /// In en, this message translates to:
  /// **'CPU load'**
  String get gameStatsCpuLoad;

  /// A stat
  ///
  /// In en, this message translates to:
  /// **'CPU clock'**
  String get gameStatsCpuClock;

  /// A stat
  ///
  /// In en, this message translates to:
  /// **'CPU temperature'**
  String get gameStatsCpuHeat;

  /// A stat over a game: how busy the GPU is
  ///
  /// In en, this message translates to:
  /// **'GPU load'**
  String get gameStatsGpuLoad;

  /// A stat
  ///
  /// In en, this message translates to:
  /// **'GPU clock'**
  String get gameStatsGpuClock;

  /// A stat
  ///
  /// In en, this message translates to:
  /// **'GPU temperature'**
  String get gameStatsGpuHeat;

  /// A stat
  ///
  /// In en, this message translates to:
  /// **'Phone temperature'**
  String get gameStatsPhoneHeat;

  /// A stat over a game: the battery level
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get gameStatsBattery;

  /// A stat over a game
  ///
  /// In en, this message translates to:
  /// **'Battery temperature'**
  String get gameStatsBatteryHeat;

  /// A stat
  ///
  /// In en, this message translates to:
  /// **'Frame time'**
  String get gameStatsFrameTime;

  /// A stat
  ///
  /// In en, this message translates to:
  /// **'Frame graph'**
  String get gameStatsGraph;

  /// Under the levels of stats.
  ///
  /// In en, this message translates to:
  /// **'Hold the stats to move them. Touches on them do not reach the game.'**
  String get gameStatsHold;

  /// What the flame icon beside the CPU or GPU in the stats means
  ///
  /// In en, this message translates to:
  /// **'Heat is slowing this part down'**
  String get gameStatsHeatNote;

  /// The phone's temperature, in the stats over a game.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get gameStatsPhone;

  /// The power the battery gives, in the stats over a game.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get gameStatsPower;

  /// Memory in use, in the stats over a game.
  ///
  /// In en, this message translates to:
  /// **'RAM'**
  String get gameStatsMemory;

  /// The fan's speed, in the stats over a game.
  ///
  /// In en, this message translates to:
  /// **'Fan'**
  String get gameStatsFan;

  /// English UI text for lockPinAfterLockdown.
  ///
  /// In en, this message translates to:
  /// **'PIN is required after lockdown'**
  String get lockPinAfterLockdown;

  /// English UI text for powerActionLock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get powerActionLock;

  /// English UI text for powerActionLockDescription.
  ///
  /// In en, this message translates to:
  /// **'Secure the session immediately'**
  String get powerActionLockDescription;

  /// English UI text for powerActionLogOut.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get powerActionLogOut;

  /// English UI text for powerActionLogOutDescription.
  ///
  /// In en, this message translates to:
  /// **'Close the Larks session'**
  String get powerActionLogOutDescription;

  /// English UI text for powerActionPowerOff.
  ///
  /// In en, this message translates to:
  /// **'Power off'**
  String get powerActionPowerOff;

  /// English UI text for powerActionPowerOffDescription.
  ///
  /// In en, this message translates to:
  /// **'Shut down the computer'**
  String get powerActionPowerOffDescription;

  /// English UI text for powerActionRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get powerActionRestart;

  /// English UI text for powerActionRestartDescription.
  ///
  /// In en, this message translates to:
  /// **'Restart the computer'**
  String get powerActionRestartDescription;

  /// English UI text for powerActionSuspend.
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get powerActionSuspend;

  /// English UI text for powerActionSuspendDescription.
  ///
  /// In en, this message translates to:
  /// **'Keep the session in memory'**
  String get powerActionSuspendDescription;

  /// English UI text for powerMenuSlidePowerOff.
  ///
  /// In en, this message translates to:
  /// **'Slide to power off'**
  String get powerMenuSlidePowerOff;

  /// English UI text for powerMenuSlideRestart.
  ///
  /// In en, this message translates to:
  /// **'Slide to restart'**
  String get powerMenuSlideRestart;

  /// English UI text for powerMenuTitle.
  ///
  /// In en, this message translates to:
  /// **'Power Menu'**
  String get powerMenuTitle;

  /// English UI text for powerMenuWorking.
  ///
  /// In en, this message translates to:
  /// **'One moment…'**
  String get powerMenuWorking;

  /// English UI text for qsEditTiles.
  ///
  /// In en, this message translates to:
  /// **'Edit tiles'**
  String get qsEditTiles;

  /// English UI text for qsEditSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Select tiles to rearrange and resize'**
  String get qsEditSubtitle;

  /// English UI text for qsEditRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get qsEditRemove;

  /// English UI text for qsEditReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get qsEditReset;

  /// English UI text for qsEditBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get qsEditBack;

  /// English UI text for qsEditAddTile.
  ///
  /// In en, this message translates to:
  /// **'Add tile'**
  String get qsEditAddTile;

  /// English UI text for qsEditResizeTile.
  ///
  /// In en, this message translates to:
  /// **'Resize tile'**
  String get qsEditResizeTile;

  /// English UI text for qsCategoryConnectivity.
  ///
  /// In en, this message translates to:
  /// **'Connectivity'**
  String get qsCategoryConnectivity;

  /// English UI text for qsCategoryUtilities.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get qsCategoryUtilities;

  /// English UI text for qsCategoryDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get qsCategoryDisplay;

  /// English UI text for powerMenuArrange.
  ///
  /// In en, this message translates to:
  /// **'Arrange Tiles'**
  String get powerMenuArrange;

  /// English UI text for powerMenuAddActions.
  ///
  /// In en, this message translates to:
  /// **'Add Actions'**
  String get powerMenuAddActions;

  /// English UI text for powerMenuEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get powerMenuEdit;

  /// English UI text for powerMenuDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get powerMenuDone;

  /// English UI text for powerMenuRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get powerMenuRemove;

  /// English UI text for powerMenuResize.
  ///
  /// In en, this message translates to:
  /// **'Resize'**
  String get powerMenuResize;

  /// English UI text for powerMenuScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get powerMenuScreenshot;

  /// English UI text for powerAuthenticationRequired.
  ///
  /// In en, this message translates to:
  /// **'Authentication required · {description}'**
  String powerAuthenticationRequired(String description);

  /// English UI text for powerBlockedBy.
  ///
  /// In en, this message translates to:
  /// **'An application is preventing this action: {blocker}'**
  String powerBlockedBy(String blocker);

  /// English UI text for powerConfirmLogOutBody.
  ///
  /// In en, this message translates to:
  /// **'Your graphical session will end. Save work in open applications before continuing.'**
  String get powerConfirmLogOutBody;

  /// English UI text for powerConfirmLogOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Log out of Larks?'**
  String get powerConfirmLogOutTitle;

  /// English UI text for powerConfirmPowerOffBody.
  ///
  /// In en, this message translates to:
  /// **'All applications will be closed and the computer will shut down.'**
  String get powerConfirmPowerOffBody;

  /// English UI text for powerConfirmPowerOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Power off the computer?'**
  String get powerConfirmPowerOffTitle;

  /// English UI text for powerConfirmRestartBody.
  ///
  /// In en, this message translates to:
  /// **'All applications will be closed and the operating system will restart.'**
  String get powerConfirmRestartBody;

  /// English UI text for powerConfirmRestartTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart the computer?'**
  String get powerConfirmRestartTitle;

  /// English UI text for powerPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Not authorized for this session'**
  String get powerPermissionDenied;

  /// English UI text for powerPermissionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Session service unavailable'**
  String get powerPermissionUnavailable;

  /// English UI text for powerPermissionUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not supported by this system'**
  String get powerPermissionUnsupported;

  /// English UI text for powerSessionBusy.
  ///
  /// In en, this message translates to:
  /// **'Completing system request…'**
  String get powerSessionBusy;

  /// English UI text for powerSessionClose.
  ///
  /// In en, this message translates to:
  /// **'Close power and session controls'**
  String get powerSessionClose;

  /// English UI text for powerSessionDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose what Larks does'**
  String get powerSessionDescription;

  /// English UI text for powerSessionLoading.
  ///
  /// In en, this message translates to:
  /// **'Reading system capabilities and inhibitors…'**
  String get powerSessionLoading;

  /// English UI text for powerSessionRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh power capabilities'**
  String get powerSessionRefresh;

  /// English UI text for powerSessionRequestError.
  ///
  /// In en, this message translates to:
  /// **'The system could not complete the request.'**
  String get powerSessionRequestError;

  /// English UI text for powerSessionSemantics.
  ///
  /// In en, this message translates to:
  /// **'Power and session controls'**
  String get powerSessionSemantics;

  /// English UI text for powerSessionTitle.
  ///
  /// In en, this message translates to:
  /// **'Power & session'**
  String get powerSessionTitle;

  /// English UI text for powerSessionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'System power controls are unavailable. Lock and log out remain local to Larks.'**
  String get powerSessionUnavailable;

  /// English UI text for powerWatts.
  ///
  /// In en, this message translates to:
  /// **'{watts} W'**
  String powerWatts(int watts);

  /// Quick Settings toggle that is on while the screen follows the orientation sensor.
  ///
  /// In en, this message translates to:
  /// **'Auto-rotate'**
  String get quickSettingsAutoRotate;

  /// Chip at the bottom of the full quick settings: how many Android apps run in the foreground.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 app is active} other{{count} apps are active}}'**
  String quickSettingsActiveApps(int count);

  /// Title of the dialog that lists the active Android apps.
  ///
  /// In en, this message translates to:
  /// **'Active apps'**
  String get activeAppsTitle;

  /// Text under the title of the dialog that lists the active Android apps.
  ///
  /// In en, this message translates to:
  /// **'These apps keep running while you are not using them, which can use battery.'**
  String get activeAppsMessage;

  /// Button that stops an active Android app.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get activeAppsStop;

  /// The stop button of an Android app that was just stopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get activeAppsStopped;

  /// Button under the phone shade's notifications that dismisses them all, as on Android.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get notificationsClearAllButton;

  /// Accessibility label of the button under the phone shade's notifications that opens the notification settings.
  ///
  /// In en, this message translates to:
  /// **'Notification settings'**
  String get notificationSettingsButton;

  /// Heading above low-importance notifications in the phone shade, as on Android.
  ///
  /// In en, this message translates to:
  /// **'Silent'**
  String get notificationSectionSilent;

  /// Android-style notification age under a minute.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get notificationTimeNow;

  /// Android-style notification age in minutes (short).
  ///
  /// In en, this message translates to:
  /// **'{count}m'**
  String notificationTimeMinutes(int count);

  /// Android-style notification age in hours (short).
  ///
  /// In en, this message translates to:
  /// **'{count}h'**
  String notificationTimeHours(int count);

  /// Android-style notification age in days (short).
  ///
  /// In en, this message translates to:
  /// **'{count}d'**
  String notificationTimeDays(int count);

  /// Subtitle of the phone's Wi-Fi dialog opened from Quick Settings.
  ///
  /// In en, this message translates to:
  /// **'Tap a network to connect'**
  String get quickSettingsWifiHint;

  /// Row at the end of the phone's Wi-Fi dialog that opens the Wi-Fi page in Phone Settings.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get quickSettingsSeeAll;

  /// State of a saved Wi-Fi network or a paired Bluetooth device that is not connected.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get quickSettingsSaved;

  /// Button that closes a Quick Settings dialog.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get quickSettingsDone;

  /// Gear button on a network or device row; opens its settings.
  ///
  /// In en, this message translates to:
  /// **'Settings for {name}'**
  String quickSettingsItemSettings(String name);

  /// Subtitle of the phone's Bluetooth dialog opened from Quick Settings.
  ///
  /// In en, this message translates to:
  /// **'Tap to connect or disconnect a device'**
  String get quickSettingsBluetoothHint;

  /// Switch in the phone's Bluetooth dialog that turns Bluetooth on or off.
  ///
  /// In en, this message translates to:
  /// **'Use Bluetooth'**
  String get quickSettingsUseBluetooth;

  /// Row in the phone's Bluetooth dialog that opens Bluetooth pairing in Phone Settings.
  ///
  /// In en, this message translates to:
  /// **'Pair new device'**
  String get quickSettingsPairNewDevice;

  /// State of the Bluetooth device that plays the phone's audio (SettingsLib bluetooth_active_no_battery_level).
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get quickSettingsBluetoothActive;

  /// State of the Bluetooth device that plays the phone's audio, with its battery, such as "Active, 80% battery".
  ///
  /// In en, this message translates to:
  /// **'Active, {level} battery'**
  String quickSettingsBluetoothActiveBattery(String level);

  /// State of a connected Bluetooth device with its battery, such as "80% battery".
  ///
  /// In en, this message translates to:
  /// **'{level} battery'**
  String quickSettingsBluetoothBattery(String level);

  /// State of a Bluetooth device while it disconnects.
  ///
  /// In en, this message translates to:
  /// **'Disconnecting…'**
  String get quickSettingsBluetoothDisconnecting;

  /// Quick Settings tile that turns the rear flash on as a torch.
  ///
  /// In en, this message translates to:
  /// **'Flashlight'**
  String get quickSettingsFlashlight;

  /// Title of the dialog a long press on the flashlight tile opens (EvolutionX flashlight_strength_title).
  ///
  /// In en, this message translates to:
  /// **'Flashlight Strength'**
  String get flashlightStrengthTitle;

  /// Flashlight strength dialog button that turns the torch on.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get flashlightStrengthTurnOn;

  /// Flashlight strength dialog button that turns the torch off.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get flashlightStrengthTurnOff;

  /// Quick Settings tile that starts a screen recording, and stops it when tapped again.
  ///
  /// In en, this message translates to:
  /// **'Screen recording'**
  String get quickSettingsScreenRecording;

  /// Subtitle of the Screen recording tile while it records.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get quickSettingsRecording;

  /// English UI text for quickSettingsBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get quickSettingsBalanced;

  /// English UI text for quickSettingsExtraDim.
  ///
  /// In en, this message translates to:
  /// **'Extra dim'**
  String get quickSettingsExtraDim;

  /// English UI text for quickSettingsNightLight.
  ///
  /// In en, this message translates to:
  /// **'Night Light'**
  String get quickSettingsNightLight;

  /// English UI text for quickSettingsDarkTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark theme'**
  String get quickSettingsDarkTheme;

  /// English UI text for quickSettingsUntil.
  ///
  /// In en, this message translates to:
  /// **'Until {time}'**
  String quickSettingsUntil(String time);

  /// English UI text for quickSettingsOnAt.
  ///
  /// In en, this message translates to:
  /// **'On at {time}'**
  String quickSettingsOnAt(String time);

  /// English UI text for quickSettingsUntilSunrise.
  ///
  /// In en, this message translates to:
  /// **'Until sunrise'**
  String get quickSettingsUntilSunrise;

  /// English UI text for quickSettingsOnAtSunset.
  ///
  /// In en, this message translates to:
  /// **'On at sunset'**
  String get quickSettingsOnAtSunset;

  /// English UI text for quickSettingsBatterySaver.
  ///
  /// In en, this message translates to:
  /// **'Battery saver'**
  String get quickSettingsBatterySaver;

  /// English UI text for quickSettingsHighPerformance.
  ///
  /// In en, this message translates to:
  /// **'High performance'**
  String get quickSettingsHighPerformance;

  /// Accessibility label for the complete Settings application.
  ///
  /// In en, this message translates to:
  /// **'Larks Settings'**
  String get settingsApplicationSemanticsLabel;

  /// Display name of the built-in Larks Settings application.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsApplicationTitle;

  /// English UI text for settingsAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get settingsAvailable;

  /// English UI text for settingsBluetoothUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth controls are unavailable.'**
  String get settingsBluetoothUnavailable;

  /// English UI text for settingsBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get settingsBrightness;

  /// English UI text for settingsConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get settingsConnected;

  /// Configured shortcut target carrying a standard desktop-file identity.
  ///
  /// In en, this message translates to:
  /// **'Application · {desktopFileId}'**
  String settingsShortcutApplicationTarget(String desktopFileId);

  /// Friendly display name for the three-finger swipe-up gesture.
  ///
  /// In en, this message translates to:
  /// **'Three-finger swipe up'**
  String get settingsShortcutGestureThreeFingerSwipeUp;

  /// Friendly display name for the three-finger swipe-left gesture.
  ///
  /// In en, this message translates to:
  /// **'Three-finger swipe left'**
  String get settingsShortcutGestureThreeFingerSwipeLeft;

  /// Friendly display name for the three-finger swipe-right gesture.
  ///
  /// In en, this message translates to:
  /// **'Three-finger swipe right'**
  String get settingsShortcutGestureThreeFingerSwipeRight;

  /// Friendly display name for the four-finger swipe-left gesture.
  ///
  /// In en, this message translates to:
  /// **'Four-finger swipe left'**
  String get settingsShortcutGestureFourFingerSwipeLeft;

  /// Friendly display name for the four-finger swipe-right gesture.
  ///
  /// In en, this message translates to:
  /// **'Four-finger swipe right'**
  String get settingsShortcutGestureFourFingerSwipeRight;

  /// Friendly display name for the four-finger swipe-up gesture.
  ///
  /// In en, this message translates to:
  /// **'Four-finger swipe up'**
  String get settingsShortcutGestureFourFingerSwipeUp;

  /// Friendly display name for the four-finger swipe-down gesture.
  ///
  /// In en, this message translates to:
  /// **'Four-finger swipe down'**
  String get settingsShortcutGestureFourFingerSwipeDown;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Modifier'**
  String get settingsShortcutInputCategoryModifier;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get settingsShortcutInputCategoryNavigation;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Editing'**
  String get settingsShortcutInputCategoryEditing;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Punctuation'**
  String get settingsShortcutInputCategoryPunctuation;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Function'**
  String get settingsShortcutInputCategoryFunction;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Media'**
  String get settingsShortcutInputCategoryMedia;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Hardware'**
  String get settingsShortcutInputCategoryHardware;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Special'**
  String get settingsShortcutInputCategorySpecial;

  /// Supported shortcut input category.
  ///
  /// In en, this message translates to:
  /// **'Gesture'**
  String get settingsShortcutInputCategoryGesture;

  /// Display name for the shutdown shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Shut down'**
  String get settingsShortcutActionShutdown;

  /// Display name for the open applications shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Open applications'**
  String get settingsShortcutActionOpenApplications;

  /// Display name for the open dashboard shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Open dashboard'**
  String get settingsShortcutActionOpenDashboard;

  /// Display name for the open Settings shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get settingsShortcutActionOpenSettings;

  /// Display name for the open overview shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Open overview'**
  String get settingsShortcutActionOpenOverview;

  /// Display name for the vertical maximize shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Maximize vertically'**
  String get settingsShortcutActionToggleVerticalMaximize;

  /// Display name for the window switcher shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Switch windows'**
  String get settingsShortcutActionWindowSwitcher;

  /// Display name for the clipboard shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Open clipboard'**
  String get settingsShortcutActionOpenClipboard;

  /// Display name for the region capture shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Capture region'**
  String get settingsShortcutActionCaptureRegion;

  /// Display name for the close window shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Close window'**
  String get settingsShortcutActionCloseWindow;

  /// Display name for the minimize window shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Minimize window'**
  String get settingsShortcutActionMinimizeWindow;

  /// Display name for the minimize all windows shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Minimize all windows'**
  String get settingsShortcutActionMinimizeAllWindows;

  /// Display name for the toggle maximize shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Maximize or restore'**
  String get settingsShortcutActionToggleMaximize;

  /// Display name for the toggle fullscreen shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Enter or leave fullscreen'**
  String get settingsShortcutActionToggleFullscreen;

  /// Display name for the shortcut action that pins or unpins the focused window above other windows.
  ///
  /// In en, this message translates to:
  /// **'Toggle always on top'**
  String get settingsShortcutActionToggleWindowAlwaysOnTop;

  /// Display name for the release pointer shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Release pointer'**
  String get settingsShortcutActionReleasePointer;

  /// Display name for the lock screen shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Lock screen'**
  String get settingsShortcutActionLockScreen;

  /// Display name for the volume up shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Increase volume'**
  String get settingsShortcutActionVolumeUp;

  /// Display name for the volume down shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Decrease volume'**
  String get settingsShortcutActionVolumeDown;

  /// Display name for the volume mute shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Mute or unmute'**
  String get settingsShortcutActionVolumeMute;

  /// Display name for the brightness up shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Increase brightness'**
  String get settingsShortcutActionBrightnessUp;

  /// Display name for the brightness down shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Decrease brightness'**
  String get settingsShortcutActionBrightnessDown;

  /// Display name for the next keyboard layout shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Next keyboard layout'**
  String get settingsShortcutActionNextKeyboardLayout;

  /// Display name for the previous keyboard layout shortcut action.
  ///
  /// In en, this message translates to:
  /// **'Previous keyboard layout'**
  String get settingsShortcutActionPreviousKeyboardLayout;

  /// Display name for focusing the tiled window to the left.
  ///
  /// In en, this message translates to:
  /// **'Focus window left'**
  String get settingsShortcutActionFocusLeft;

  /// Display name for focusing the tiled window to the right.
  ///
  /// In en, this message translates to:
  /// **'Focus window right'**
  String get settingsShortcutActionFocusRight;

  /// Display name for focusing the tiled window above.
  ///
  /// In en, this message translates to:
  /// **'Focus window above'**
  String get settingsShortcutActionFocusUp;

  /// Display name for focusing the tiled window below.
  ///
  /// In en, this message translates to:
  /// **'Focus window below'**
  String get settingsShortcutActionFocusDown;

  /// Display name for switching to the previous monitor-local workspace.
  ///
  /// In en, this message translates to:
  /// **'Previous workspace'**
  String get settingsShortcutActionPreviousWorkspace;

  /// Display name for switching to the next monitor-local workspace.
  ///
  /// In en, this message translates to:
  /// **'Next workspace'**
  String get settingsShortcutActionNextWorkspace;

  /// Display name for moving the focused window to the previous workspace.
  ///
  /// In en, this message translates to:
  /// **'Move window to previous workspace'**
  String get settingsShortcutActionMoveToPreviousWorkspace;

  /// Display name for moving the focused window to the next workspace.
  ///
  /// In en, this message translates to:
  /// **'Move window to next workspace'**
  String get settingsShortcutActionMoveToNextWorkspace;

  /// Display name for switching directly to a numbered workspace.
  ///
  /// In en, this message translates to:
  /// **'Switch to workspace {workspace}'**
  String settingsShortcutActionSwitchWorkspace(int workspace);

  /// Display name for moving the focused window to a numbered workspace.
  ///
  /// In en, this message translates to:
  /// **'Move window to workspace {workspace}'**
  String settingsShortcutActionMoveToWorkspace(int workspace);

  /// Accessible and visible label for a numbered workspace.
  ///
  /// In en, this message translates to:
  /// **'Workspace {workspace}'**
  String workspaceLabel(int workspace);

  /// Accessible workspace state for the currently active workspace.
  ///
  /// In en, this message translates to:
  /// **'active'**
  String get workspaceActive;

  /// Accessible workspace state when ordinary windows are present.
  ///
  /// In en, this message translates to:
  /// **'occupied'**
  String get workspaceOccupied;

  /// Accessible workspace state when no ordinary windows are present.
  ///
  /// In en, this message translates to:
  /// **'empty'**
  String get workspaceEmpty;

  /// English UI text for settingsNoBluetoothDevices.
  ///
  /// In en, this message translates to:
  /// **'No Bluetooth devices found.'**
  String get settingsNoBluetoothDevices;

  /// English UI text for settingsPaired.
  ///
  /// In en, this message translates to:
  /// **'Paired'**
  String get settingsPaired;

  /// English UI text for settingsPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String settingsPercent(int percent);

  /// English UI text for shortDate.
  ///
  /// In en, this message translates to:
  /// **'{weekday}, {day} {month}'**
  String shortDate(String weekday, int day, String month);

  /// English UI text for statusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get statusUnknown;

  /// English UI text for temperatureCelsius.
  ///
  /// In en, this message translates to:
  /// **'{temperature}°C'**
  String temperatureCelsius(int temperature);

  /// English UI text for thermalSensorCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU'**
  String get thermalSensorCpu;

  /// English UI text for thermalSensorExp2.
  ///
  /// In en, this message translates to:
  /// **'EXP2'**
  String get thermalSensorExp2;

  /// English UI text for thermalSensorPmic.
  ///
  /// In en, this message translates to:
  /// **'PMIC'**
  String get thermalSensorPmic;

  /// English UI text for thermalSensorSvooc.
  ///
  /// In en, this message translates to:
  /// **'SVOOC'**
  String get thermalSensorSvooc;

  /// English UI text for timeHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hour}:{minute}'**
  String timeHoursMinutes(String hour, String minute);

  /// English UI text for valueUnavailable.
  ///
  /// In en, this message translates to:
  /// **'--.-'**
  String get valueUnavailable;

  /// English UI text for volumeTitle.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get volumeTitle;

  /// English UI text for wallpaperAllDisplays.
  ///
  /// In en, this message translates to:
  /// **'All displays'**
  String get wallpaperAllDisplays;

  /// English UI text for wallpaperApplyAllDisplays.
  ///
  /// In en, this message translates to:
  /// **'Apply to all displays'**
  String get wallpaperApplyAllDisplays;

  /// English UI text for wallpaperApplyCandidate.
  ///
  /// In en, this message translates to:
  /// **'Apply {wallpaperName}'**
  String wallpaperApplyCandidate(String wallpaperName);

  /// English UI text for wallpaperApplyDisplay.
  ///
  /// In en, this message translates to:
  /// **'Apply to {displayName}'**
  String wallpaperApplyDisplay(String displayName);

  /// English UI text for wallpaperCloseSelector.
  ///
  /// In en, this message translates to:
  /// **'Close wallpaper selector'**
  String get wallpaperCloseSelector;

  /// English UI text for wallpaperDarkness.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper darkness'**
  String get wallpaperDarkness;

  /// English UI text for wallpaperDarknessShort.
  ///
  /// In en, this message translates to:
  /// **'Darkness'**
  String get wallpaperDarknessShort;

  /// English UI text for wallpaperDecodeError.
  ///
  /// In en, this message translates to:
  /// **'This wallpaper could not be decoded.'**
  String get wallpaperDecodeError;

  /// English UI text for wallpaperDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get wallpaperDefault;

  /// English UI text for wallpaperDimensions.
  ///
  /// In en, this message translates to:
  /// **'{width} × {height}'**
  String wallpaperDimensions(int width, int height);

  /// English UI text for wallpaperFinding.
  ///
  /// In en, this message translates to:
  /// **'Finding wallpapers…'**
  String get wallpaperFinding;

  /// Hint identifying the folder scanned for manually added wallpapers.
  ///
  /// In en, this message translates to:
  /// **'Add your own wallpapers to {directory}.'**
  String wallpaperFolderHint(String directory);

  /// Warning shown when the remote wallpaper image server cannot be reached.
  ///
  /// In en, this message translates to:
  /// **'Online wallpapers are unavailable. Local wallpapers still work.'**
  String get wallpaperImageServerUnavailable;

  /// Wallpaper catalog pagination control.
  ///
  /// In en, this message translates to:
  /// **'Previous wallpaper page'**
  String get wallpaperPreviousPage;

  /// Wallpaper catalog pagination control.
  ///
  /// In en, this message translates to:
  /// **'Next wallpaper page'**
  String get wallpaperNextPage;

  /// Wallpaper catalog pagination control.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String wallpaperPageNumber(int page);

  /// Wallpaper catalog pagination control.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {total}'**
  String wallpaperPageOfTotal(int page, int total);

  /// Accessibility label for the wallpaper selector's strip/gallery layout switch.
  ///
  /// In en, this message translates to:
  /// **'Preview layout'**
  String get wallpaperLayout;

  /// Wallpaper selector layout option that shows each wallpaper uncropped in a grid.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get wallpaperLayoutGallery;

  /// Accessibility label for switching the wallpaper selector to its uncropped gallery.
  ///
  /// In en, this message translates to:
  /// **'Show full wallpaper previews'**
  String get wallpaperLayoutGalleryDescription;

  /// Wallpaper selector layout option that shows narrow cropped strips.
  ///
  /// In en, this message translates to:
  /// **'Strips'**
  String get wallpaperLayoutStrips;

  /// Accessibility label for switching the wallpaper selector to its default narrow strips.
  ///
  /// In en, this message translates to:
  /// **'Show cropped wallpaper strips'**
  String get wallpaperLayoutStripsDescription;

  /// Accessibility label for leaving mobile wallpaper positioning.
  ///
  /// In en, this message translates to:
  /// **'Back to wallpaper selection'**
  String get wallpaperMobileBackToSelection;

  /// Button that centers the mobile wallpaper position.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get wallpaperMobileCenterPosition;

  /// Heading above mobile wallpaper choices.
  ///
  /// In en, this message translates to:
  /// **'Choose a wallpaper'**
  String get wallpaperMobileChoose;

  /// Button that finishes precise mobile wallpaper positioning.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get wallpaperMobileDone;

  /// Accessibility label for hiding the mobile wallpaper selector UI.
  ///
  /// In en, this message translates to:
  /// **'Hide controls'**
  String get wallpaperMobileHideControls;

  /// Label for precise horizontal wallpaper positioning.
  ///
  /// In en, this message translates to:
  /// **'Horizontal'**
  String get wallpaperMobileHorizontalPosition;

  /// Action and title for precise mobile wallpaper positioning.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get wallpaperMobilePosition;

  /// Instruction shown while positioning a mobile wallpaper.
  ///
  /// In en, this message translates to:
  /// **'Drag the wallpaper, then fine-tune its position'**
  String get wallpaperMobilePositionHint;

  /// Accessibility label for restoring the hidden mobile wallpaper selector UI.
  ///
  /// In en, this message translates to:
  /// **'Show controls'**
  String get wallpaperMobileShowControls;

  /// Title of the dedicated mobile wallpaper selector.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper'**
  String get wallpaperMobileTitle;

  /// Label for precise vertical wallpaper positioning.
  ///
  /// In en, this message translates to:
  /// **'Vertical'**
  String get wallpaperMobileVerticalPosition;

  /// English UI text for wallpaperNoneFound.
  ///
  /// In en, this message translates to:
  /// **'No wallpapers found'**
  String get wallpaperNoneFound;

  /// English UI text for wallpaperSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search wallpapers'**
  String get wallpaperSearchHint;

  /// English UI text for wallpaperSearchSemantics.
  ///
  /// In en, this message translates to:
  /// **'Search wallpapers'**
  String get wallpaperSearchSemantics;

  /// English UI text for wallpaperServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper service unavailable'**
  String get wallpaperServiceUnavailable;

  /// Accessibility label for positioning the wallpaper within its selected display target.
  ///
  /// In en, this message translates to:
  /// **'Image position'**
  String get wallpaperSpanAlignment;

  /// English UI text for wallpaperTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get wallpaperTarget;

  /// English UI text for weekdayFriday.
  ///
  /// In en, this message translates to:
  /// **'Friday'**
  String get weekdayFriday;

  /// English UI text for weekdayMonday.
  ///
  /// In en, this message translates to:
  /// **'Monday'**
  String get weekdayMonday;

  /// English UI text for weekdaySaturday.
  ///
  /// In en, this message translates to:
  /// **'Saturday'**
  String get weekdaySaturday;

  /// English UI text for weekdaySunday.
  ///
  /// In en, this message translates to:
  /// **'Sunday'**
  String get weekdaySunday;

  /// English UI text for weekdayThursday.
  ///
  /// In en, this message translates to:
  /// **'Thursday'**
  String get weekdayThursday;

  /// English UI text for weekdayTuesday.
  ///
  /// In en, this message translates to:
  /// **'Tuesday'**
  String get weekdayTuesday;

  /// English UI text for weekdayWednesday.
  ///
  /// In en, this message translates to:
  /// **'Wednesday'**
  String get weekdayWednesday;

  /// English UI text for wifiHardwareDisabled.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi hardware disabled'**
  String get wifiHardwareDisabled;

  /// English UI text for wifiLimitedConnection.
  ///
  /// In en, this message translates to:
  /// **'Limited connection'**
  String get wifiLimitedConnection;

  /// English UI text for wifiLoadingService.
  ///
  /// In en, this message translates to:
  /// **'Loading network service…'**
  String get wifiLoadingService;

  /// English UI text for wifiLocalConnection.
  ///
  /// In en, this message translates to:
  /// **'Local network'**
  String get wifiLocalConnection;

  /// English UI text for wifiLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Local only'**
  String get wifiLocalOnly;

  /// English UI text for wifiNamedStatus.
  ///
  /// In en, this message translates to:
  /// **'{networkName} · {status}'**
  String wifiNamedStatus(String networkName, String status);

  /// English UI text for wifiNoAdapter.
  ///
  /// In en, this message translates to:
  /// **'No Wi-Fi adapter'**
  String get wifiNoAdapter;

  /// English UI text for wifiOff.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi is off'**
  String get wifiOff;

  /// English UI text for wifiServiceUnavailableShort.
  ///
  /// In en, this message translates to:
  /// **'Network unavailable'**
  String get wifiServiceUnavailableShort;

  /// English UI text for wifiSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign-in required'**
  String get wifiSignInRequired;

  /// English UI text for windowSwitcherSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected {windowTitle}'**
  String windowSwitcherSelected(String windowTitle);

  /// English UI text for windowUntitled.
  ///
  /// In en, this message translates to:
  /// **'Window {windowId}'**
  String windowUntitled(int windowId);

  /// Brief lock screen feedback when a fingerprint does not match.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint not recognized'**
  String get lockFingerprintNotRecognized;

  /// Mobile connectivity and SIM authentication UI.
  ///
  /// In en, this message translates to:
  /// **'Mobile data'**
  String get mobileData;

  /// Mobile connectivity and SIM authentication UI.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get mobileConnected;

  /// Mobile connectivity and SIM authentication UI.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get mobileDisconnected;

  /// Mobile connectivity and SIM authentication UI.
  ///
  /// In en, this message translates to:
  /// **'Mobile network unavailable'**
  String get mobileUnavailable;

  /// Mobile connectivity and SIM authentication UI.
  ///
  /// In en, this message translates to:
  /// **'Unable to change mobile data'**
  String get mobileChangeFailed;

  /// SIM PIN bouncer prompt (Android's kg_sim_pin_instructions).
  ///
  /// In en, this message translates to:
  /// **'Enter SIM PIN'**
  String get simPinEnter;

  /// SIM PIN bouncer message when the PIN is too short (Android's kg_invalid_sim_pin_hint).
  ///
  /// In en, this message translates to:
  /// **'Type a PIN that is 4 to 8 numbers.'**
  String get simPinLengthHint;

  /// Mobile connectivity and SIM authentication UI.
  ///
  /// In en, this message translates to:
  /// **'SIM requires a PUK. Contact your carrier.'**
  String get simPukRequired;

  /// Mobile connectivity and SIM authentication UI.
  ///
  /// In en, this message translates to:
  /// **'SIM locked'**
  String get simLocked;

  /// Lock screen carrier text when no SIM card is in the phone (Android's keyguard_missing_sim_message_short).
  ///
  /// In en, this message translates to:
  /// **'No SIM'**
  String get keyguardNoSim;

  /// Lock screen carrier text when the SIM is not registered on a network.
  ///
  /// In en, this message translates to:
  /// **'No service'**
  String get keyguardNoService;

  /// No description provided for @simPinRetries.
  ///
  /// In en, this message translates to:
  /// **'{count} attempts remaining'**
  String simPinRetries(int count);

  /// Shortcut action label: grow window width.
  ///
  /// In en, this message translates to:
  /// **'Grow window width'**
  String get settingsShortcutActionResizeGrowWidth;

  /// Shortcut action label: shrink window width.
  ///
  /// In en, this message translates to:
  /// **'Shrink window width'**
  String get settingsShortcutActionResizeShrinkWidth;

  /// Shortcut action label: grow window height.
  ///
  /// In en, this message translates to:
  /// **'Grow window height'**
  String get settingsShortcutActionResizeGrowHeight;

  /// Shortcut action label: shrink window height.
  ///
  /// In en, this message translates to:
  /// **'Shrink window height'**
  String get settingsShortcutActionResizeShrinkHeight;

  /// Shortcut action label: reset window height.
  ///
  /// In en, this message translates to:
  /// **'Reset window height'**
  String get settingsShortcutActionResetWindowHeight;

  /// Shortcut action label: reset window width.
  ///
  /// In en, this message translates to:
  /// **'Reset window width'**
  String get settingsShortcutActionResetWindowWidth;

  /// Shown for a shortcut whose plugin action is currently unavailable.
  ///
  /// In en, this message translates to:
  /// **'Provider unavailable'**
  String get settingsShortcutProviderUnavailable;

  /// Title of the password prompt on a phone
  ///
  /// In en, this message translates to:
  /// **'Confirm it’s you'**
  String get polkitTitle;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Administrator authentication required.'**
  String get polkitRunCommandAsAdministrator;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Authentication is required to run this command as {user}.'**
  String polkitRunCommandAsUser(String user);

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Authentication is required.'**
  String get polkitAuthenticationRequired;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Authentication is unavailable.'**
  String get polkitAuthenticationUnavailable;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get polkitPassword;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Verifying…'**
  String get polkitVerifying;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get polkitPreparing;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Caps Lock'**
  String get polkitCapsLock;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get polkitConfirm;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get polkitContinue;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get polkitClose;

  /// Authentication prompt text.
  ///
  /// In en, this message translates to:
  /// **'Temporarily locked'**
  String get polkitLocked;

  /// Permission prompt: grants what an app asked for.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get accessAllow;

  /// Permission prompt: grants it while the app keeps running.
  ///
  /// In en, this message translates to:
  /// **'Allow once'**
  String get accessAllowOnce;

  /// Permission prompt: grants it and remembers the answer.
  ///
  /// In en, this message translates to:
  /// **'Always allow'**
  String get accessAlwaysAllow;

  /// Permission prompt: refuses what an app asked for.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get accessDecline;

  /// Permission prompt: refuses it and remembers the answer.
  ///
  /// In en, this message translates to:
  /// **'Never allow'**
  String get accessNeverAllow;

  /// Permission prompt: refuses it while the app keeps running.
  ///
  /// In en, this message translates to:
  /// **'Decline once'**
  String get accessDeclineOnce;

  /// Permission prompt: names an app that did not say which one it is.
  ///
  /// In en, this message translates to:
  /// **'An app'**
  String get accessUnknownApp;

  /// Touch display keyboard and touchpad mode.
  ///
  /// In en, this message translates to:
  /// **'Pointer speed'**
  String get inputDeckPointerSpeed;

  /// Touch display keyboard and touchpad mode.
  ///
  /// In en, this message translates to:
  /// **'Natural scrolling'**
  String get inputDeckNaturalScroll;

  /// Touch display keyboard and touchpad mode.
  ///
  /// In en, this message translates to:
  /// **'Touchpad'**
  String get inputDeckTouchpad;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Phone mode'**
  String get touchpadPhoneMode;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Screen off'**
  String get touchpadScreenOff;

  /// Shown dimly for a moment on the dark phone.
  ///
  /// In en, this message translates to:
  /// **'Double tap to turn the screen on'**
  String get touchpadScreenOffHint;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Pointer'**
  String get touchpadPointer;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Stats'**
  String get touchpadStats;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Keyboard'**
  String get touchpadKeyboard;

  /// Button beside the open keyboard.
  ///
  /// In en, this message translates to:
  /// **'Hide touchpad'**
  String get touchpadHide;

  /// Button beside the open keyboard.
  ///
  /// In en, this message translates to:
  /// **'Show touchpad'**
  String get touchpadShow;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'App drawer'**
  String get touchpadLauncher;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Quick Settings'**
  String get touchpadPanel;

  /// A mouse button under the touchpad.
  ///
  /// In en, this message translates to:
  /// **'Left button'**
  String get touchpadLeft;

  /// A mouse button under the touchpad.
  ///
  /// In en, this message translates to:
  /// **'Middle button'**
  String get touchpadMiddle;

  /// A mouse button under the touchpad.
  ///
  /// In en, this message translates to:
  /// **'Right button'**
  String get touchpadRight;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get touchpadBack;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get touchpadHome;

  /// The phone as touchpad beside a monitor.
  ///
  /// In en, this message translates to:
  /// **'Recents'**
  String get touchpadRecents;

  /// Touch display keyboard and touchpad mode.
  ///
  /// In en, this message translates to:
  /// **'Touchpad. One finger moves the pointer. Tap to click. Two fingers scroll or tap for right click. Double tap and hold to drag.'**
  String get inputDeckTouchpadHint;

  /// Lock screen of a monitor.
  ///
  /// In en, this message translates to:
  /// **'Enter password'**
  String get lockEnterPassword;

  /// Lock screen of a monitor.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get lockBack;

  /// Lock screen of a monitor.
  ///
  /// In en, this message translates to:
  /// **'Click to unlock'**
  String get lockClickToUnlock;

  /// Lock screen of a monitor.
  ///
  /// In en, this message translates to:
  /// **'Preview: nothing is locked. Esc closes it.'**
  String get lockPreviewHint;

  /// Lock screen of a monitor.
  ///
  /// In en, this message translates to:
  /// **'Preview the lock screen'**
  String get lockPreviewAction;

  /// Title above the lock screen PIN entry.
  ///
  /// In en, this message translates to:
  /// **'Enter PIN'**
  String get lockEnterPin;

  /// Title above the lock screen PIN entry after a notification was tapped; it opens once unlocked.
  ///
  /// In en, this message translates to:
  /// **'Enter PIN to open {applicationName}'**
  String lockEnterPinToOpen(String applicationName);

  /// Screen reader label for the hidden PIN field.
  ///
  /// In en, this message translates to:
  /// **'PIN, obscured'**
  String get lockPinObscured;

  /// Switches the lock screen from the PIN to the account password.
  ///
  /// In en, this message translates to:
  /// **'Use password'**
  String get lockUsePassword;

  /// Shown after a rejected lock screen PIN (Android's kg_wrong_pin_try_again).
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN. Try again.'**
  String get lockWrongPinTryAgain;

  /// Switches the lock screen from the account password back to the PIN.
  ///
  /// In en, this message translates to:
  /// **'Use PIN'**
  String get lockUsePin;

  /// A time on a 12-hour clock: 5:45 PM.
  ///
  /// In en, this message translates to:
  /// **'{hour}:{minute} {period}'**
  String timeTwelveHour(String hour, String minute, String period);

  /// Before noon on a 12-hour clock.
  ///
  /// In en, this message translates to:
  /// **'AM'**
  String get timeMorning;

  /// From noon on a 12-hour clock.
  ///
  /// In en, this message translates to:
  /// **'PM'**
  String get timeAfternoon;

  /// Permissions page: the permission to receive Larks's shortcut keys.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get settingsPermissionsKeyboardShortcutsTitle;

  /// Shell action and panel title: the color tuning editor.
  ///
  /// In en, this message translates to:
  /// **'Tune colors'**
  String get colorTuningAction;

  /// Color tuning target: the whole desktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get colorTuningDesktop;

  /// Color tuning target chip when no app window has been focused yet.
  ///
  /// In en, this message translates to:
  /// **'Tap a window'**
  String get colorTuningNoApp;

  /// Color tuning: the base LUT the grade sits on.
  ///
  /// In en, this message translates to:
  /// **'Look'**
  String get colorTuningBase;

  /// Color tuning: no base LUT.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get colorTuningNoBase;

  /// Color tuning: hold to show the target without the grade.
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get colorTuningBefore;

  /// Color tuning: return every control to neutral.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get colorTuningReset;

  /// Color tuning: close the editor.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get colorTuningClose;

  /// Color tuning wheel: lift.
  ///
  /// In en, this message translates to:
  /// **'Shadows'**
  String get colorTuningShadows;

  /// Color tuning wheel: gamma.
  ///
  /// In en, this message translates to:
  /// **'Midtones'**
  String get colorTuningMidtones;

  /// Color tuning wheel: gain.
  ///
  /// In en, this message translates to:
  /// **'Highlights'**
  String get colorTuningHighlights;

  /// Color tuning slider.
  ///
  /// In en, this message translates to:
  /// **'Exposure'**
  String get colorTuningExposure;

  /// Color tuning slider.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get colorTuningContrast;

  /// Color tuning slider.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get colorTuningSaturation;

  /// Color tuning slider.
  ///
  /// In en, this message translates to:
  /// **'Vibrance'**
  String get colorTuningVibrance;

  /// Color tuning slider: white balance between cool and warm.
  ///
  /// In en, this message translates to:
  /// **'Warmth'**
  String get colorTuningWarmth;

  /// Color tuning slider: white balance between green and magenta.
  ///
  /// In en, this message translates to:
  /// **'Tint'**
  String get colorTuningTint;

  /// Color tuning: the compositor refused a change.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t change the colors.'**
  String get colorTuningFailed;

  /// Color tuning: a built-in look.
  ///
  /// In en, this message translates to:
  /// **'Warm'**
  String get colorPresetWarm;

  /// Color tuning: a built-in look.
  ///
  /// In en, this message translates to:
  /// **'Cool'**
  String get colorPresetCool;

  /// Color tuning: a built-in look, named after its author. Not translated.
  ///
  /// In en, this message translates to:
  /// **'Logix'**
  String get colorPresetLogix;

  /// Color tuning: a built-in look.
  ///
  /// In en, this message translates to:
  /// **'Matte'**
  String get colorPresetMatte;

  /// Color tuning: a built-in look.
  ///
  /// In en, this message translates to:
  /// **'Film'**
  String get colorPresetFilm;

  /// Color tuning: a built-in look.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get colorPresetNight;

  /// Color tuning: a built-in look.
  ///
  /// In en, this message translates to:
  /// **'Mono'**
  String get colorPresetMono;

  /// Color tuning: shows the built-in looks.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get colorTuningPresets;

  /// Button on a phone recents card: moves the app to the external monitor.
  ///
  /// In en, this message translates to:
  /// **'Move to monitor'**
  String get moveToMonitor;

  /// Status bar indicator, read by screen readers: an app is recording from the microphone.
  ///
  /// In en, this message translates to:
  /// **'Microphone in use'**
  String get privacyMicrophoneInUse;

  /// Status bar indicator, read by screen readers: an app is using the camera.
  ///
  /// In en, this message translates to:
  /// **'Camera in use'**
  String get privacyCameraInUse;

  /// Status bar indicator, read by screen readers: an app is getting the phone's location.
  ///
  /// In en, this message translates to:
  /// **'Location in use'**
  String get privacyLocationInUse;

  /// Title of the dialog the shade's privacy chip opens, as on Android.
  ///
  /// In en, this message translates to:
  /// **'Microphone, camera and location'**
  String get privacyDialogTitle;

  /// Under the privacy dialog's title, as on Android.
  ///
  /// In en, this message translates to:
  /// **'Recent app use'**
  String get privacyDialogSubtitle;

  /// Privacy dialog row: the camera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get privacyCamera;

  /// Privacy dialog row: the microphone.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get privacyMicrophone;

  /// Privacy dialog row: the location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get privacyLocation;

  /// Privacy dialog row: which apps use the sensor now.
  ///
  /// In en, this message translates to:
  /// **'In use by {apps}'**
  String privacyInUseBy(String apps);

  /// Privacy dialog row: the sensor is in use by an app that didn't say its name.
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get privacyInUse;

  /// Privacy dialog card, expanded: stops the app using the sensor, as on Android.
  ///
  /// In en, this message translates to:
  /// **'Close this app'**
  String get privacyCloseApp;

  /// Privacy dialog card, expanded: opens the privacy settings with each app's switches, as on Android.
  ///
  /// In en, this message translates to:
  /// **'Manage access'**
  String get privacyManageAccess;

  /// Notification settings on a long press: the choice that lets this kind of notification alert, as on Android.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get notificationGutsDefault;

  /// Under Default when it is chosen.
  ///
  /// In en, this message translates to:
  /// **'May ring or vibrate based on device settings'**
  String get notificationGutsDefaultSummary;

  /// Notification settings: the choice that keeps this kind of notification quiet.
  ///
  /// In en, this message translates to:
  /// **'Silent'**
  String get notificationGutsSilent;

  /// Under Silent when it is chosen.
  ///
  /// In en, this message translates to:
  /// **'No sound or vibration'**
  String get notificationGutsSilentSummary;

  /// Notification settings: button that clears this notification.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get notificationGutsDismiss;

  /// Notification settings: button that turns off this kind of notification.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get notificationGutsTurnOff;

  /// Notification settings: button that applies the choice and closes the settings.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get notificationGutsDone;

  /// Notification settings for a notification whose sender takes no settings.
  ///
  /// In en, this message translates to:
  /// **'These notifications can’t be modified.'**
  String get notificationGutsNotConfigurable;

  /// Screen readers: the gear that opens the app's notification settings.
  ///
  /// In en, this message translates to:
  /// **'Notification settings'**
  String get notificationGutsSettings;

  /// Screen readers: the clock in a notification's settings that lists how long to put it off.
  ///
  /// In en, this message translates to:
  /// **'Snooze'**
  String get notificationSnooze;

  /// Heading over the times a notification can be put off for.
  ///
  /// In en, this message translates to:
  /// **'Snooze for'**
  String get notificationSnoozeFor;

  /// How long to put a notification off.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String notificationSnoozeMinutes(int count);

  /// How long to put a notification off.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String notificationSnoozeHours(int count);

  /// Volume panel: heading over where sound plays.
  ///
  /// In en, this message translates to:
  /// **'Audio will play on'**
  String get volumePanelPlaysOn;

  /// Volume panel: sound plays on the phone's own speaker.
  ///
  /// In en, this message translates to:
  /// **'This phone'**
  String get volumePanelThisPhone;

  /// Output switcher: button that opens Bluetooth pairing (media_output_dialog_button_connect_device).
  ///
  /// In en, this message translates to:
  /// **'Connect Device'**
  String get mediaOutputConnectDevice;

  /// Output switcher: heading over the outputs not playing (media_output_group_title_speakers_and_displays).
  ///
  /// In en, this message translates to:
  /// **'Speakers & Displays'**
  String get mediaOutputSpeakersAndDisplays;

  /// Output switcher: headphones on a cable (media_transfer_wired_headphone_name).
  ///
  /// In en, this message translates to:
  /// **'Wired headphone'**
  String get mediaOutputWiredHeadphone;

  /// Output switcher: a display on the USB-C port (media_transfer_external_device_name).
  ///
  /// In en, this message translates to:
  /// **'External Device'**
  String get mediaOutputExternalDevice;

  /// Volume panel: the media volume's label.
  ///
  /// In en, this message translates to:
  /// **'Media'**
  String get volumePanelMedia;

  /// Volume panel: the call volume's label.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get volumePanelCall;

  /// Volume panel: the ringtone volume's label.
  ///
  /// In en, this message translates to:
  /// **'Ring'**
  String get volumePanelRing;

  /// Volume panel: the notifications volume's label.
  ///
  /// In en, this message translates to:
  /// **'Notification'**
  String get volumePanelNotification;

  /// Volume panel: the alarm volume's label.
  ///
  /// In en, this message translates to:
  /// **'Alarm'**
  String get volumePanelAlarm;

  /// Volume panel: opens the sound settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get volumePanelSettings;

  /// Volume panel: closes it.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get volumePanelDone;

  /// Volume dialog: ringer mode that rings.
  ///
  /// In en, this message translates to:
  /// **'Ring'**
  String get volumeRingerNormal;

  /// Volume dialog: ringer mode that only vibrates.
  ///
  /// In en, this message translates to:
  /// **'Vibrate'**
  String get volumeRingerVibrate;

  /// Volume dialog: ringer mode with neither sound nor vibration.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get volumeRingerSilent;

  /// Quick Settings tile: Wi-Fi hotspot.
  ///
  /// In en, this message translates to:
  /// **'Hotspot'**
  String get quickSettingsHotspot;

  /// Quick Settings tile: VPN.
  ///
  /// In en, this message translates to:
  /// **'VPN'**
  String get quickSettingsVpn;

  /// Quick Settings tile: next alarm.
  ///
  /// In en, this message translates to:
  /// **'Alarm'**
  String get quickSettingsAlarm;

  /// Quick Settings tile: Do Not Disturb.
  ///
  /// In en, this message translates to:
  /// **'Do Not Disturb'**
  String get quickSettingsDoNotDisturb;

  /// Quick Settings hotspot tile: devices connected.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 device} other{{count} devices}}'**
  String quickSettingsHotspotDevices(int count);

  /// Title of the list the VPN tile shows when several VPNs are saved (quick_settings_vpn_connect_dialog_title).
  ///
  /// In en, this message translates to:
  /// **'Connect to VPN'**
  String get quickSettingsVpnConnectTitle;

  /// Quick Settings text: quickSettingsNfc.
  ///
  /// In en, this message translates to:
  /// **'NFC'**
  String get quickSettingsNfc;

  /// Quick Settings text: quickSettingsCompass.
  ///
  /// In en, this message translates to:
  /// **'Compass'**
  String get quickSettingsCompass;

  /// Quick Settings text: quickSettingsCompassInit.
  ///
  /// In en, this message translates to:
  /// **'Initializing…'**
  String get quickSettingsCompassInit;

  /// Quick Settings text: quickSettingsCompassValue.
  ///
  /// In en, this message translates to:
  /// **'{degrees}° {direction}'**
  String quickSettingsCompassValue(String degrees, String direction);

  /// Quick Settings text: quickSettingsCoolingFan.
  ///
  /// In en, this message translates to:
  /// **'Cooling Fan'**
  String get quickSettingsCoolingFan;

  /// Quick Settings text: quickSettingsLiquidCooling.
  ///
  /// In en, this message translates to:
  /// **'Liquid Cooling'**
  String get quickSettingsLiquidCooling;

  /// Quick Settings text: quickSettingsCoolingAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get quickSettingsCoolingAuto;

  /// Quick Settings text: quickSettingsCoolingOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get quickSettingsCoolingOff;

  /// Quick Settings text: quickSettingsGameMode.
  ///
  /// In en, this message translates to:
  /// **'Game Mode'**
  String get quickSettingsGameMode;

  /// Quick Settings text: quickSettingsAirplane.
  ///
  /// In en, this message translates to:
  /// **'Airplane mode'**
  String get quickSettingsAirplane;

  /// Quick Settings text: quickSettingsAdaptiveBrightness.
  ///
  /// In en, this message translates to:
  /// **'Adaptive brightness'**
  String get quickSettingsAdaptiveBrightness;

  /// Quick Settings footer: data used since midnight on a network.
  ///
  /// In en, this message translates to:
  /// **'{amount} used today ({network})'**
  String quickSettingsDataUsedToday(String amount, String network);

  /// Quick Settings footer: data used this week on a network.
  ///
  /// In en, this message translates to:
  /// **'{amount} used this week ({network})'**
  String quickSettingsDataUsedThisWeek(String amount, String network);

  /// Quick Settings footer: name for mobile data when the carrier is unknown.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get quickSettingsDataDefault;

  /// Internet dialog title (Wi-Fi and mobile data tiles).
  ///
  /// In en, this message translates to:
  /// **'Internet'**
  String get quickSettingsInternet;

  /// Internet dialog subtitle while Wi-Fi is off.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi is off'**
  String get quickSettingsWifiIsOff;

  /// Internet dialog subtitle while scanning with no networks yet.
  ///
  /// In en, this message translates to:
  /// **'Searching for networks…'**
  String get quickSettingsSearchingNetworks;

  /// Internet dialog subtitle: Wi-Fi on, no Wi-Fi networks, mobile data available.
  ///
  /// In en, this message translates to:
  /// **'No other networks available'**
  String get quickSettingsNoOtherNetworks;

  /// Internet dialog subtitle: no Wi-Fi networks and no mobile network.
  ///
  /// In en, this message translates to:
  /// **'No networks available'**
  String get quickSettingsNoNetworks;

  /// Internet dialog: the mobile row's summary while mobile data is off.
  ///
  /// In en, this message translates to:
  /// **'Mobile data won’t auto‑connect'**
  String get quickSettingsMobileDataOff;

  /// Internet dialog: the mobile row's summary when out of service.
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get quickSettingsMobileNoConnection;

  /// Internet dialog: mobile row summary, connection state and network type (e.g. Connected / 5G).
  ///
  /// In en, this message translates to:
  /// **'{state} / {type}'**
  String quickSettingsMobileSummary(String state, String type);

  /// Internet dialog (EvolutionX): switch allowing 5G.
  ///
  /// In en, this message translates to:
  /// **'Enable 5G'**
  String get quickSettingsEnable5g;

  /// Internet dialog: hotspot row summary with clients.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 device connected} other{{count} devices connected}}'**
  String quickSettingsHotspotConnected(int count);

  /// Internet dialog button while airplane mode is on.
  ///
  /// In en, this message translates to:
  /// **'Turn off airplane mode'**
  String get quickSettingsTurnOffAirplane;

  /// Confirmation when switching mobile data off the first time.
  ///
  /// In en, this message translates to:
  /// **'Turn off mobile data?'**
  String get quickSettingsMobileDataOffTitle;

  /// Confirmation message when switching mobile data off.
  ///
  /// In en, this message translates to:
  /// **'You won’t have access to data or the internet through {carrier}. Internet will only be available via Wi-Fi.'**
  String quickSettingsMobileDataOffMessage(String carrier);

  /// Stands for the carrier's name when it is unknown.
  ///
  /// In en, this message translates to:
  /// **'your carrier'**
  String get quickSettingsYourCarrier;

  /// Confirmation button.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get quickSettingsTurnOff;

  /// Confirmation when the mobile data tile turns data on.
  ///
  /// In en, this message translates to:
  /// **'Turn on mobile data?'**
  String get quickSettingsMobileDataOnTitle;

  /// Confirmation message when turning mobile data on.
  ///
  /// In en, this message translates to:
  /// **'Using mobile data may incur charges based on your mobile service plan.'**
  String get quickSettingsMobileDataOnMessage;

  /// Confirmation button.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get quickSettingsTurnOn;

  /// Button that saves the edited copied text (clipboard_edit_text_done).
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get clipboardEditDone;

  /// Which app the copied text came from, in the clipboard editor (clipboard_edit_source).
  ///
  /// In en, this message translates to:
  /// **'From {appName}'**
  String clipboardEditSource(String appName);

  /// Share chip of the clipboard overlay, read aloud (com.android.internal.R.string.share).
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get clipboardShare;

  /// Home icon menu: opens the app's settings.
  ///
  /// In en, this message translates to:
  /// **'App info'**
  String get homeMenuAppInfo;

  /// Home icon menu: puts an app from the drawer on home.
  ///
  /// In en, this message translates to:
  /// **'Add to home'**
  String get homeMenuAdd;

  /// Home icon menu: takes the icon off home.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get homeMenuRemove;

  /// Home icon menu: uninstalls the Android app.
  ///
  /// In en, this message translates to:
  /// **'Uninstall'**
  String get homeMenuUninstall;

  /// Home icon menu: opens another window of the app.
  ///
  /// In en, this message translates to:
  /// **'New window'**
  String get homeMenuNewWindow;

  /// At a Glance menu: opens its settings.
  ///
  /// In en, this message translates to:
  /// **'Customize'**
  String get homeMenuCustomize;

  /// Home options: opens the wallpaper settings.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper & style'**
  String get homeOptionWallpaper;

  /// Home options: adds widgets.
  ///
  /// In en, this message translates to:
  /// **'Widgets'**
  String get homeOptionWidgets;

  /// Home options: puts At a Glance back on home.
  ///
  /// In en, this message translates to:
  /// **'At a Glance'**
  String get homeOptionGlance;

  /// Widget picker: hint of the search field.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get homeWidgetsSearch;

  /// Widget picker: no app offers a widget.
  ///
  /// In en, this message translates to:
  /// **'Widgets aren\'\'t available'**
  String get homeWidgetsNone;

  /// Widget picker: the search found nothing.
  ///
  /// In en, this message translates to:
  /// **'No widgets found'**
  String get homeWidgetsNoMatch;

  /// Widget picker: how many widgets an app offers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 widget} other{{count} widgets}}'**
  String homeWidgetsCount(int count);

  /// Widget picker: puts the widget on home.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get homeWidgetAdd;

  /// Resize frame: opens the widget's own setup screen.
  ///
  /// In en, this message translates to:
  /// **'Widget settings'**
  String get homeWidgetAdjust;

  /// Home options: opens the app drawer.
  ///
  /// In en, this message translates to:
  /// **'Apps list'**
  String get homeOptionApps;

  /// Home options: opens the home screen settings.
  ///
  /// In en, this message translates to:
  /// **'Home settings'**
  String get homeOptionSettings;

  /// Home options: opens the settings app.
  ///
  /// In en, this message translates to:
  /// **'System settings'**
  String get homeOptionSystemSettings;

  /// Home options: keeps icons from being moved.
  ///
  /// In en, this message translates to:
  /// **'Lock home screen'**
  String get homeOptionLock;

  /// Home options: lets icons be moved again.
  ///
  /// In en, this message translates to:
  /// **'Unlock home screen'**
  String get homeOptionUnlock;

  /// At a Glance title while the battery is low.
  ///
  /// In en, this message translates to:
  /// **'Battery low'**
  String get glanceBatteryLow;

  /// At a Glance title while the flashlight is on.
  ///
  /// In en, this message translates to:
  /// **'Flashlight on'**
  String get glanceTorchOn;

  /// At a Glance subtitle while the flashlight is on.
  ///
  /// In en, this message translates to:
  /// **'Tap to turn off'**
  String get glanceTorchOff;

  /// At a Glance subtitle while charging.
  ///
  /// In en, this message translates to:
  /// **'{level}% — Full in {time}'**
  String glanceChargingTime(int level, String time);

  /// At a Glance date with the time.
  ///
  /// In en, this message translates to:
  /// **'{day} {month} at {time}'**
  String glanceDateTime(int day, String month, String time);

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get weatherClear;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Mostly clear'**
  String get weatherMostlyClear;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Partly cloudy'**
  String get weatherPartlyCloudy;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Cloudy'**
  String get weatherCloudy;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Fog'**
  String get weatherFog;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Drizzle'**
  String get weatherDrizzle;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Rain'**
  String get weatherRain;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Heavy rain'**
  String get weatherHeavyRain;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Sleet'**
  String get weatherSleet;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Snow'**
  String get weatherSnow;

  /// The weather now, on the lock screen and At a Glance.
  ///
  /// In en, this message translates to:
  /// **'Thunderstorm'**
  String get weatherStorm;

  /// English UI text for launcherAllApps.
  ///
  /// In en, this message translates to:
  /// **'All apps'**
  String get launcherAllApps;

  /// English UI text for launcherTabCategories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get launcherTabCategories;

  /// English UI text for launcherTabTiles.
  ///
  /// In en, this message translates to:
  /// **'Tiles'**
  String get launcherTabTiles;

  /// English UI text for launcherTabAll.
  ///
  /// In en, this message translates to:
  /// **'A–Z'**
  String get launcherTabAll;

  /// English UI text for launcherFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Hold an app and drop it on another to make a folder'**
  String get launcherFolderHint;

  /// English UI text for launcherFolderDragHint.
  ///
  /// In en, this message translates to:
  /// **'Drag an app to move it, or out of the folder to take it out'**
  String get launcherFolderDragHint;

  /// English UI text for launcherCategoryProductivity.
  ///
  /// In en, this message translates to:
  /// **'Productivity & finance'**
  String get launcherCategoryProductivity;

  /// English UI text for launcherCategoryInternet.
  ///
  /// In en, this message translates to:
  /// **'Internet'**
  String get launcherCategoryInternet;

  /// English UI text for launcherCategoryCommunication.
  ///
  /// In en, this message translates to:
  /// **'Communication'**
  String get launcherCategoryCommunication;

  /// English UI text for launcherCategoryGames.
  ///
  /// In en, this message translates to:
  /// **'Games'**
  String get launcherCategoryGames;

  /// English UI text for launcherCategoryMedia.
  ///
  /// In en, this message translates to:
  /// **'Music & video'**
  String get launcherCategoryMedia;

  /// English UI text for launcherCategoryPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos & images'**
  String get launcherCategoryPhotos;

  /// English UI text for launcherCategoryDevelopment.
  ///
  /// In en, this message translates to:
  /// **'Development'**
  String get launcherCategoryDevelopment;

  /// English UI text for launcherCategoryUtilities.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get launcherCategoryUtilities;

  /// English UI text for launcherCategorySystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get launcherCategorySystem;

  /// English UI text for launcherCategoryAndroid.
  ///
  /// In en, this message translates to:
  /// **'Android apps'**
  String get launcherCategoryAndroid;

  /// English UI text for launcherCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get launcherCategoryOther;

  /// English UI text for desktopMenuPin.
  ///
  /// In en, this message translates to:
  /// **'Add to taskbar'**
  String get desktopMenuPin;

  /// English UI text for desktopMenuUnpin.
  ///
  /// In en, this message translates to:
  /// **'Remove from taskbar'**
  String get desktopMenuUnpin;

  /// English UI text for desktopMenuNewWindow.
  ///
  /// In en, this message translates to:
  /// **'New window'**
  String get desktopMenuNewWindow;

  /// English UI text for desktopMenuOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get desktopMenuOpen;

  /// English UI text for desktopMenuCloseWindow.
  ///
  /// In en, this message translates to:
  /// **'Close window'**
  String get desktopMenuCloseWindow;

  /// English UI text for desktopMenuCloseAll.
  ///
  /// In en, this message translates to:
  /// **'Close all windows'**
  String get desktopMenuCloseAll;

  /// English UI text for desktopMenuWallpaper.
  ///
  /// In en, this message translates to:
  /// **'Change wallpaper'**
  String get desktopMenuWallpaper;

  /// English UI text for desktopMenuSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get desktopMenuSettings;

  /// English UI text for desktopMenuShowDesktop.
  ///
  /// In en, this message translates to:
  /// **'Show desktop'**
  String get desktopMenuShowDesktop;

  /// Desktop quick settings.
  ///
  /// In en, this message translates to:
  /// **'Edit tiles'**
  String get desktopQuickSettingsEdit;

  /// Desktop quick settings.
  ///
  /// In en, this message translates to:
  /// **'Sound settings'**
  String get desktopSoundSettings;

  /// Desktop bar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get desktopCalendarTitle;

  /// Desktop bar.
  ///
  /// In en, this message translates to:
  /// **'Open calendar'**
  String get desktopCalendarOpen;

  /// Desktop bar.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get desktopCalendarPrevious;

  /// Desktop bar.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get desktopCalendarNext;

  /// Desktop bar.
  ///
  /// In en, this message translates to:
  /// **'Clipboard'**
  String get desktopClipboardTitle;

  /// Desktop bar.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get desktopBack;

  /// Desktop bar.
  ///
  /// In en, this message translates to:
  /// **'Show all windows'**
  String get desktopShowOverview;

  /// Puts a window in full screen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get desktopWindowFullScreen;

  /// Makes a window as large as the desktop.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get desktopWindowMaximize;

  /// Puts a window on half of the desktop.
  ///
  /// In en, this message translates to:
  /// **'Resize'**
  String get desktopWindowResize;

  /// English UI text for desktopMenuTaskbar.
  ///
  /// In en, this message translates to:
  /// **'Taskbar settings'**
  String get desktopMenuTaskbar;

  /// English UI text for taskbarHide.
  ///
  /// In en, this message translates to:
  /// **'Hide the taskbar'**
  String get taskbarHide;

  /// English UI text for deskMenuNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get deskMenuNewFolder;

  /// English UI text for deskMenuArrange.
  ///
  /// In en, this message translates to:
  /// **'Arrange by name'**
  String get deskMenuArrange;

  /// English UI text for deskMenuWidgets.
  ///
  /// In en, this message translates to:
  /// **'Widgets'**
  String get deskMenuWidgets;

  /// English UI text for deskMenuLock.
  ///
  /// In en, this message translates to:
  /// **'Lock layout'**
  String get deskMenuLock;

  /// English UI text for deskMenuUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock layout'**
  String get deskMenuUnlock;

  /// English UI text for deskMenuAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to desktop'**
  String get deskMenuAdd;

  /// English UI text for deskMenuRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from desktop'**
  String get deskMenuRemove;

  /// English UI text for deskMenuRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get deskMenuRename;

  /// English UI text for deskMenuTrashEmpty.
  ///
  /// In en, this message translates to:
  /// **'Empty trash'**
  String get deskMenuTrashEmpty;

  /// English UI text for deskTrash.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get deskTrash;

  /// English UI text for deskTrashConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete for good'**
  String get deskTrashConfirm;

  /// Volume page of the desktop panel.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get deskSoundOutput;

  /// Volume page of the desktop panel.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get deskSoundInput;

  /// Volume page of the desktop panel.
  ///
  /// In en, this message translates to:
  /// **'Audio will play on'**
  String get deskSoundPlaysOn;

  /// Volume page of the desktop panel.
  ///
  /// In en, this message translates to:
  /// **'Current mic is'**
  String get deskSoundMic;

  /// Volume page of the desktop panel.
  ///
  /// In en, this message translates to:
  /// **'Connect Device'**
  String get deskSoundConnect;

  /// Hint where the name of a desktop folder is typed.
  ///
  /// In en, this message translates to:
  /// **'Edit Name'**
  String get deskFolderName;

  /// English UI text for deskFolderEmpty.
  ///
  /// In en, this message translates to:
  /// **'Drag apps onto the folder'**
  String get deskFolderEmpty;

  /// English UI text for deskClock.
  ///
  /// In en, this message translates to:
  /// **'Clock'**
  String get deskClock;

  /// English UI text for deskWidgetsWaiting.
  ///
  /// In en, this message translates to:
  /// **'Starting Android…'**
  String get deskWidgetsWaiting;

  /// Adds a desk, in the overview.
  ///
  /// In en, this message translates to:
  /// **'New desk'**
  String get deskAdd;

  /// Removes a desk; its windows move to the one before.
  ///
  /// In en, this message translates to:
  /// **'Remove desk'**
  String get deskRemove;

  /// A desk by its number, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Desk {number}'**
  String deskNumber(int number);

  /// English UI text for clipboardTitle.
  ///
  /// In en, this message translates to:
  /// **'Clipboard'**
  String get clipboardTitle;

  /// English UI text for shortcutListSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get shortcutListSystem;

  /// English UI text for shortcutListWindows.
  ///
  /// In en, this message translates to:
  /// **'Windows'**
  String get shortcutListWindows;

  /// English UI text for shortcutListDesks.
  ///
  /// In en, this message translates to:
  /// **'Desks'**
  String get shortcutListDesks;

  /// English UI text for shortcutListInput.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get shortcutListInput;

  /// English UI text for shortcutListApps.
  ///
  /// In en, this message translates to:
  /// **'Apps'**
  String get shortcutListApps;

  /// English UI text for shortcutListCustomize.
  ///
  /// In en, this message translates to:
  /// **'Customize'**
  String get shortcutListCustomize;

  /// English UI text for shortcutListSearch.
  ///
  /// In en, this message translates to:
  /// **'Search shortcuts'**
  String get shortcutListSearch;

  /// English UI text for shortcutListEmpty.
  ///
  /// In en, this message translates to:
  /// **'No shortcuts here'**
  String get shortcutListEmpty;

  /// English UI text for screenshotModeWindow.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get screenshotModeWindow;

  /// English UI text for screenshotModeArea.
  ///
  /// In en, this message translates to:
  /// **'Area'**
  String get screenshotModeArea;

  /// English UI text for screenshotModeScreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get screenshotModeScreen;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
