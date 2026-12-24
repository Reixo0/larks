import 'package:flutter/foundation.dart';

/// EvolutionX's status bar settings (Settings > Evolver > Status bar), kept
/// in the settings document's `statusBar` section under the names below.
/// Each says which EvolutionX setting it copies; values, ranges and
/// defaults are EvolutionX's (Evolution-X/packages_apps_Settings and
/// frameworks_base). The section is kept as written, so keys a newer shell
/// adds survive an older one.
@immutable
class ShellStatusBarSettings {
  const ShellStatusBarSettings([this.values = const <String, Object>{}]);

  factory ShellStatusBarSettings.fromJson(Object? json) {
    if (json is! Map) return const ShellStatusBarSettings();
    return ShellStatusBarSettings(<String, Object>{
      for (final entry in json.entries)
        if (entry.key is String &&
            (entry.value is bool ||
                entry.value is num ||
                entry.value is String))
          entry.key as String: entry.value as Object,
    });
  }

  final Map<String, Object> values;

  Map<String, Object> toJson() => Map<String, Object>.of(values);

  ShellStatusBarSettings copyWithValue(String key, Object value) =>
      ShellStatusBarSettings(<String, Object>{...values, key: value});

  bool _bool(String key, bool fallback) {
    final value = values[key];
    return value is bool ? value : fallback;
  }

  int _int(String key, int fallback, int low, int high) {
    final value = values[key];
    return value is num ? value.round().clamp(low, high) : fallback;
  }

  /// A colour kept as 0xAARRGGBB.
  int _color(String key, int fallback) {
    final value = values[key];
    return value is num ? value.round() & 0xffffffff : fallback;
  }

  // Gestures.

  /// double_tap_sleep_gesture: a double tap on the status bar, the lock
  /// screen or empty home turns the screen off.
  bool get tapToSleep => _bool('tapToSleep', true);

  /// status_bar_brightness_control: sliding across the status bar sets the
  /// brightness.
  bool get brightnessControl => _bool('brightnessControl', false);

  /// status_bar_brightness_control_lockscreen: the same on the lock screen.
  bool get brightnessControlLockscreen =>
      brightnessControl && _bool('brightnessControlLockscreen', false);

  /// qs_quick_pulldown: one finger opens the full quick settings when it
  /// pulls from the [QuickPulldown] side.
  QuickPulldown get quickPulldown =>
      QuickPulldown.values[_int('quickPulldown', 0, 0, 3)];

  // Features.

  /// network_traffic_enabled: the network traffic monitor by the system
  /// icons (Network traffic monitor page).
  bool get networkTraffic => _bool('networkTraffic', false);

  /// network_traffic_mode: which direction it shows.
  NetworkTrafficMode get networkTrafficMode =>
      NetworkTrafficMode.values[_int('networkTrafficMode', 0, 0, 2)];

  /// network_traffic_autohide: hidden while the speed is at or under
  /// [networkTrafficThreshold]. Settings shows it on until set.
  bool get networkTrafficAutoHide => _bool('networkTrafficAutoHide', true);

  /// network_traffic_autohide_threshold: KB/s, 0 to 10000 in tens.
  int get networkTrafficThreshold =>
      _int('networkTrafficThreshold', 0, 0, 10000);

  /// network_traffic_refresh_interval: seconds between measurements.
  int get networkTrafficInterval => _int('networkTrafficInterval', 2, 1, 10);

  /// network_traffic_units: bits (false) or bytes (true) per second.
  bool get networkTrafficBytes => _int('networkTrafficUnits', 1, 0, 1) == 1;

  /// network_traffic_hidearrow: no arrows beside the speed.
  bool get networkTrafficHideArrows => _bool('networkTrafficHideArrows', false);

  // Battery bar (its own page; BatteryBar/BatteryBarController).

  /// statusbar_battery_bar: a bar along the top of the status bar.
  bool get batteryBar => _bool('batteryBar', false);

  /// statusbar_battery_bar_thickness: dp, 1 to 4.
  int get batteryBarThickness => _int('batteryBarThickness', 2, 1, 4);

  /// statusbar_battery_bar_style: Regular, Center mirrored, Reversed.
  BatteryBarStyle get batteryBarStyle =>
      BatteryBarStyle.values[_int('batteryBarStyle', 0, 0, 2)];

  /// statusbar_battery_bar_blend_color: the colour moves from the low
  /// colour to the bar colour with the level (in HSV).
  bool get batteryBarBlend => _bool('batteryBarBlend', true);

  /// statusbar_battery_bar_blend_color_reverse: the hue goes round the
  /// other way.
  bool get batteryBarBlendReverse => _bool('batteryBarBlendReverse', false);

  /// statusbar_battery_bar_color.
  int get batteryBarColor => _color('batteryBarColor', 0xff76c124);

  /// statusbar_battery_bar_battery_low_color_warning: at 20 % and under,
  /// or the blend's empty end.
  int get batteryBarLowColor => _color('batteryBarLowColor', 0xfff90028);

  /// statusbar_battery_bar_animate: a segment runs to the level while
  /// charging.
  bool get batteryBarAnimate => _bool('batteryBarAnimate', true);

  /// statusbar_battery_bar_animate_color: that segment's colour (EvolutionX
  /// keeps the setting but paints the segment in the bar's colour).
  int get batteryBarAnimateColor =>
      _color('batteryBarAnimateColor', 0xffff2200);

  /// statusbar_battery_bar_enable_charging_color.
  bool get batteryBarUseChargingColor =>
      _bool('batteryBarUseChargingColor', true);

  /// statusbar_battery_bar_charging_color.
  int get batteryBarChargingColor =>
      _color('batteryBarChargingColor', 0xffffc90f);

  /// statusbar_battery_bar_use_gradient_color: the filled part runs from
  /// the low level colour to the high one. EvolutionX keeps the setting but
  /// does not draw it.
  bool get batteryBarGradient => _bool('batteryBarGradient', false);

  /// statusbar_battery_bar_low_color.
  int get batteryBarGradientLow => _color('batteryBarGradientLow', 0xffff4400);

  /// statusbar_battery_bar_high_color.
  int get batteryBarGradientHigh =>
      _color('batteryBarGradientHigh', 0xff99cc00);

  // Icons.

  /// status_bar_clock: where the clock sits.
  StatusClockPosition get clockPosition =>
      StatusClockPosition.values[_int('clockPosition', 2, 0, 2)];

  // Dynamic Bar (EvolutionX's ax_dynamic_bar_*).

  /// ax_dynamic_bar_enabled: a chip in the status bar for live events.
  bool get dynamicBar => _bool('dynamicBar', false);

  /// ax_dynamic_bar_keyguard_enabled: its chip on the lock screen.
  bool get dynamicBarKeyguard => _bool('dynamicBarKeyguard', true);

  /// ax_dynamic_bar_keyguard_battery_chip_mode: the lock screen's battery
  /// chip never (0), only while charging (1) or always (2).
  int get dynamicBarKeyguardBattery =>
      _int('dynamicBarKeyguardBattery', 1, 0, 2);

  /// ax_dynamic_bar_compact_notifications: a new notification shows as a
  /// small chip first.
  bool get dynamicBarCompactNotifications =>
      _bool('dynamicBarCompactNotifications', true);

  /// Whether the Dynamic Bar shows events of [type] (Settings' Events
  /// switches, all on by default).
  bool dynamicBarShows(DynamicBarEventType type) =>
      _bool('dynamicBarEvent${type.key}', true);

  // Logo.

  /// status_bar_logo: a logo in the status bar.
  bool get logo => _bool('logo', false);

  /// status_bar_logo_position: before the clock on the left (false) or
  /// after the icons on the right (true).
  bool get logoRight => _int('logoPosition', 0, 0, 1) == 1;

  /// status_bar_logo_style: LogoImage's built-in logos 0 to 33, or
  /// [logoCustomImage] for the picture at [logoImage].
  int get logoStyle => _int('logoStyle', 0, 0, logoCustomImage);

  /// The [logoStyle] of the user's own picture.
  static const int logoCustomImage = 34;

  /// status_bar_logo_custom_image_uri: the copied picture's path.
  String get logoImage {
    final value = values['logoImage'];
    return value is String ? value : '';
  }

  /// status_bar_logo_color: 0 the icons' colour, 1 the accent, 2
  /// [logoColorCustom].
  int get logoColor => _int('logoColor', 0, 0, 2);

  /// status_bar_logo_color_picker (Settings shows white until one is
  /// picked; SystemUI's own fallback, #1A73E8, never shows there).
  int get logoColorCustom => _color('logoColorCustom', 0xffffffff);

  /// statusbar_clock_chip: the background behind the clock, 0 for none,
  /// 1 to 12 for EvolutionX's chips (sb_date_bg1-12), 13 for the custom
  /// gradient.
  int get clockChip => _int('clockChip', 0, 0, clockChipCustomGradient);

  /// The [clockChip] of the custom gradient.
  static const int clockChipCustomGradient = 13;

  /// statusbar_clock_chip_gradient_start_color.
  int get clockChipGradientStart =>
      _color('clockChipGradientStart', 0xffff6b6b);

  /// statusbar_clock_chip_gradient_end_color.
  int get clockChipGradientEnd => _color('clockChipGradientEnd', 0xff4ecdc4);

  /// statusbar_clock_chip_gradient_angle, in degrees: 0 runs left to
  /// right, 90 top to bottom, as Settings describes it.
  int get clockChipGradientAngle => _int('clockChipGradientAngle', 0, 0, 360);

  /// statusbar_clock_chip_gradient_mask_text: the time is cut out of the
  /// gradient chip instead of written on it.
  bool get clockChipMaskText => _int('clockChipMaskText', 0, 0, 1) == 1;

  /// bluetooth_show_battery: a connected device's battery by its icon.
  bool get bluetoothBattery => _bool('bluetoothBattery', true);

  /// statusbar_colored_icons: notifications show their app's icon.
  bool get coloredIcons => _bool('coloredIcons', false);

  /// statusbar_notif_count: a count on each notification icon.
  bool get notificationCount => _bool('notificationCount', false);

  /// The status bar tuner (Status bar > Status bar tuner): whether [icon]
  /// may show. Android keeps the hidden ones in icon_blacklist, rotate and
  /// headset hidden until set (config_statusBarIconsToExclude), and a few
  /// in their own settings; each key here is `icon` plus the name.
  bool shows(StatusIcon icon) => _bool(
    'icon${icon.name[0].toUpperCase()}${icon.name.substring(1)}',
    icon.shownByDefault,
  );

  // Clock & date.

  /// status_bar_clock_auto_hide: no clock while home shows.
  bool get clockAutoHide => _bool('clockAutoHide', false);

  /// status_bar_clock_seconds.
  bool get clockSeconds => _bool('clockSeconds', false);

  /// status_bar_clock_period_separator: 10.45 instead of 10:45.
  bool get clockPeriodSeparator => _bool('clockPeriodSeparator', false);

  /// status_bar_clock_bold.
  bool get clockBold => _bool('clockBold', false);

  /// status_bar_am_pm (12-hour clocks only).
  StatusAmPm get amPm => StatusAmPm.values[_int('amPm', 2, 0, 2)];

  /// status_bar_clock_date_display.
  StatusDateDisplay get dateDisplay =>
      StatusDateDisplay.values[_int('dateDisplay', 0, 0, 2)];

  /// status_bar_clock_date_position: the date before (0) or after (1) the
  /// time.
  bool get dateAfterTime => _int('datePosition', 0, 0, 1) == 1;

  /// status_bar_clock_date_style.
  StatusDateStyle get dateStyle =>
      StatusDateStyle.values[_int('dateStyle', 0, 0, 2)];

  /// status_bar_clock_date_format, a java.text.SimpleDateFormat pattern;
  /// empty is the short weekday (EEE).
  String get dateFormat {
    final value = values['dateFormat'];
    return value is String && value.isNotEmpty ? value : 'EEE';
  }

  // Battery.

  /// status_bar_battery_style.
  StatusBatteryStyle get batteryStyle =>
      switch (_int('batteryStyle', 0, 0, 3)) {
        1 => StatusBatteryStyle.circle,
        2 => StatusBatteryStyle.text,
        3 => StatusBatteryStyle.dottedCircle,
        _ => StatusBatteryStyle.icon,
      };

  /// status_bar_show_battery_percent; the text style always shows it next
  /// to nothing (BatteryRepository).
  StatusBatteryPercent get batteryPercent =>
      batteryStyle == StatusBatteryStyle.text
      ? StatusBatteryPercent.nextTo
      : StatusBatteryPercent.values[_int('batteryPercent', 0, 0, 2)];

  // Carrier label.

  /// lockscreen_show_carrier.
  /// lockscreen_show_custom_carrier_text: shown wherever the carrier
  /// label shows, in its place; empty for the real one.
  String get customCarrierLabel {
    final value = values['customCarrierLabel'];
    return value is String ? value : '';
  }

  StatusCarrierLabel get carrierLabel =>
      StatusCarrierLabel.values[_int('carrierLabel', 1, 0, 3)];

  // Status bar lyrics & Cutout progress ring.

  /// status_bar_show_lyric: show synced lyrics in the status bar.
  bool get lyrics => _bool('lyrics', false);

  /// cutout_progress_enabled: progress ring around the top-center camera.
  bool get cutoutProgress => _bool('cutoutProgress', false);

  /// cutout_progress_ring_color_mode: 0 = Accent, 1 = Rainbow, 2 = Custom.
  int get cutoutRingColorMode => _int('cutoutRingColorMode', 0, 0, 2);

  /// cutout_progress_ring_color (0xAARRGGBB).
  int get cutoutRingColor => _int('cutoutRingColor', 0xFF2196F3, 0, 0xFFFFFFFF);

  /// cutout_progress_opacity (0..100).
  int get cutoutOpacity => _int('cutoutOpacity', 90, 0, 100);

  /// cutout_progress_stroke_width_dp10 (5..80 = 0.5..8.0 dp).
  int get cutoutStrokeWidth => _int('cutoutStrokeWidth', 20, 5, 80);

  /// cutout_progress_battery_indicator_enabled.
  bool get cutoutBatteryRing => _bool('cutoutBatteryRing', false);

  /// cutout_progress_charging_ring_enabled.
  bool get cutoutChargingRing => _bool('cutoutChargingRing', true);

  /// cutout_progress_music_enabled.
  bool get cutoutMusicRing => _bool('cutoutMusicRing', false);

  /// cutout_progress_clockwise.
  bool get cutoutClockwise => _bool('cutoutClockwise', true);

  /// cutout_progress_bg_ring_enabled.
  bool get cutoutBgRing => _bool('cutoutBgRing', true);

  /// cutout_progress_bg_ring_opacity (0..100).
  int get cutoutBgRingOpacity => _int('cutoutBgRingOpacity', 30, 0, 100);

  /// cutout_progress_glow_enabled.
  bool get cutoutGlow => _bool('cutoutGlow', false);

  /// cutout_progress_ring_scale_x_x1000 (500..3000).
  int get cutoutScaleX => _int('cutoutScaleX', 1000, 500, 3000);

  /// cutout_progress_ring_scale_y_x1000 (500..3000).
  int get cutoutScaleY => _int('cutoutScaleY', 1000, 500, 3000);

  /// cutout_progress_ring_offset_x_dp10 (-200..200).
  int get cutoutOffsetX => _int('cutoutOffsetX', 0, -200, 200);

  /// cutout_progress_ring_offset_y_dp10 (-200..200).
  int get cutoutOffsetY => _int('cutoutOffsetY', 0, -200, 200);

  /// cutout_progress_error_color.
  int get cutoutErrorColor =>
      _int('cutoutErrorColor', 0xFFF44336, 0, 0xFFFFFFFF);

  /// cutout_progress_finish_flash_color.
  int get cutoutFlashColor =>
      _int('cutoutFlashColor', 0xFFFFFFFF, 0, 0xFFFFFFFF);

  /// The ring's size against the cutout's, in thousandths.
  int get cutoutRingGap => _int('cutoutRingGap', 1160, 1000, 2000);

  /// The arc grows out from the bottom again and again while charging.
  bool get cutoutChargingPulse => _bool('cutoutChargingPulse', true);

  /// 0 = Album icon color, 1 = System accent, 2 = Album art, 3 = Custom.
  int get cutoutMusicColorMode => _int('cutoutMusicColorMode', 0, 0, 3);
  int get cutoutMusicColor =>
      _int('cutoutMusicColor', 0xFF9C27B0, 0, 0xFFFFFFFF);
  int get cutoutMusicOpacity => _int('cutoutMusicOpacity', 85, 0, 100);
  int get cutoutMusicStrokeWidth => _int('cutoutMusicStrokeWidth', 20, 5, 80);
  bool get cutoutMusicClockwise => _bool('cutoutMusicClockwise', true);

  /// The least a download's ring shows for, in ms.
  bool get cutoutMinimumTime => _bool('cutoutMinimumTime', true);
  int get cutoutMinimumMs => _int('cutoutMinimumMs', 500, 100, 3000);

  /// 0 = Linear, 1 = Accelerate, 2 = Decelerate, 3 = Ease in-out.
  int get cutoutEasing => _int('cutoutEasing', 0, 0, 3);

  int get cutoutBgRingColor =>
      _int('cutoutBgRingColor', 0xFF808080, 0, 0xFFFFFFFF);

  /// In tenths of a dp.
  int get cutoutGlowRadius => _int('cutoutGlowRadius', 40, 10, 150);

  /// 0 = Pop, 1 = Segmented cascade, 2 = Snap.
  int get cutoutFinishStyle => _int('cutoutFinishStyle', 0, 0, 2);
  int get cutoutFinishHoldMs => _int('cutoutFinishHoldMs', 500, 0, 2000);
  int get cutoutFinishExitMs => _int('cutoutFinishExitMs', 500, 0, 2000);
  bool get cutoutFinishFlash => _bool('cutoutFinishFlash', true);
  bool get cutoutFinishPulse => _bool('cutoutFinishPulse', true);

  /// A pill around a long cutout instead of a circle.
  bool get cutoutPill => _bool('cutoutPill', false);

  /// cutout_progress_percent_enabled; sizes are in tenths of an sp.
  /// Positions: right, left, top, bottom, top right, top left, bottom
  /// right, bottom left.
  bool get cutoutShowPercent => _bool('cutoutShowPercent', false);
  int get cutoutPercentSize => _int('cutoutPercentSize', 80, 60, 200);
  bool get cutoutPercentBold => _bool('cutoutPercentBold', true);
  int get cutoutPercentPosition => _int('cutoutPercentPosition', 0, 0, 7);

  bool get cutoutShowFilename => _bool('cutoutShowFilename', false);
  int get cutoutFilenameSize => _int('cutoutFilenameSize', 70, 50, 180);
  bool get cutoutFilenameBold => _bool('cutoutFilenameBold', false);
  int get cutoutFilenamePosition => _int('cutoutFilenamePosition', 4, 0, 7);
  int get cutoutFilenameLength => _int('cutoutFilenameLength', 20, 5, 60);

  /// 0 = Middle, 1 = Start, 2 = End.
  int get cutoutFilenameTruncation => _int('cutoutFilenameTruncation', 0, 0, 2);

  /// How many downloads there are, from two on.
  bool get cutoutBadge => _bool('cutoutBadge', false);
  int get cutoutBadgeSize => _int('cutoutBadgeSize', 100, 60, 180);
  int get cutoutBadgeOffsetX => _int('cutoutBadgeOffsetX', 0, -100, 100);
  int get cutoutBadgeOffsetY => _int('cutoutBadgeOffsetY', 0, -100, 100);

  // Extra padding, in dp.

  /// statusbar_extra_padding_start, -30 to 30 dp.
  int get paddingStart => _int('paddingStart', 0, -30, 30);

  /// statusbar_extra_padding_top, -30 to 30 dp.
  int get paddingTop => _int('paddingTop', 0, -30, 30);

  /// statusbar_extra_padding_end, -30 to 30 dp.
  int get paddingEnd => _int('paddingEnd', 0, -30, 30);

  @override
  bool operator ==(Object other) =>
      other is ShellStatusBarSettings && mapEquals(other.values, values);

  @override
  int get hashCode => Object.hashAllUnordered(
    values.entries.map((entry) => Object.hash(entry.key, entry.value)),
  );
}

/// Where one finger opens the full quick settings (qs_quick_pulldown).
enum QuickPulldown { off, right, left, always }

/// status_bar_clock's values, in order.
enum StatusClockPosition { right, center, left }

/// status_bar_am_pm's values, in order.
enum StatusAmPm { normal, small, hidden }

/// status_bar_clock_date_display's values, in order.
enum StatusDateDisplay { none, small, normal }

/// status_bar_clock_date_style's values, in order.
enum StatusDateStyle { regular, lowercase, uppercase }

/// BatteryRepository's icon styles. Their numbers: icon 0, circle 1,
/// text 2, dotted circle 3.
enum StatusBatteryStyle { icon, circle, text, dottedCircle }

/// status_bar_show_battery_percent's values, in order.
enum StatusBatteryPercent { hidden, inside, nextTo }

/// lockscreen_show_carrier's values, in order.
enum StatusCarrierLabel { never, lockScreen, statusBar, both }

/// The status bar tuner's switches (SystemUI status_bar_prefs.xml), in its
/// order, with the setting each one writes.
enum StatusIcon {
  rotate('rotate', false),
  headset('headset', false),
  firewall('firewall'),
  managedProfile('managed_profile'),
  cast('cast'),
  hotspot('hotspot'),
  bluetooth('bluetooth'),
  nfc('nfc'),
  zen('zen'),
  mute('mute'),
  volume('volume'),
  wifi('wifi'),
  ethernet('ethernet'),
  mobile('mobile'),
  dataSaver('data_saver'),
  callStrength('call_strength'),
  airplane('airplane'),
  roaming('roaming'),
  hdCalling('status_bar_show_hd_calling', false),
  vowifi('status_bar_show_vowifi', false),
  vpn('vpn'),
  battery('battery'),
  alarmClock('alarm_clock'),
  clock('clock'),

  /// Silent notifications' icons in the status bar.
  lowPriority('low_priority', false),

  /// 4G instead of LTE.
  fourG('system:show_fourg_icon', false),

  /// The mobile icon's cross while mobile data is off.
  dataDisabled('system:data_disabled_icon'),

  /// The Wi-Fi standard (6, 7) on the Wi-Fi icon.
  wifiStandard('system:wifi_standard_icon', false),

  /// The camera and microphone privacy dot.
  cameraPrivacy('enable_camera_privacy_indicator'),

  /// The location privacy dot.
  locationPrivacy('enable_location_privacy_indicator'),

  /// The screen-sharing privacy dot.
  projectionPrivacy('enable_projection_privacy_indicator');

  const StatusIcon(this.android, [this.shownByDefault = true]);

  /// Android's slot in icon_blacklist, or the tuner setting it writes.
  final String android;
  final bool shownByDefault;
}

/// network_traffic_mode's options, in EvolutionX's order.
enum NetworkTrafficMode { all, up, down }

/// statusbar_battery_bar_style's options.
enum BatteryBarStyle { regular, centerMirrored, reversed }

/// The Dynamic Bar's kinds of event, as its Events switches list them.
enum DynamicBarEventType {
  audioRecording('Audiorecording'),
  media('Media'),
  call('Call'),
  notification('Notification'),
  timer('Timer'),
  stopwatch('Stopwatch'),
  alarm('Alarm'),
  charging('Charging'),
  bluetooth('Bluetooth'),
  hotspot('Hotspot'),
  ringer('Ringer'),
  vpn('Vpn'),
  clipboard('Clipboard'),
  torch('Torch'),
  promoted('Promoted'),
  sports('Sports'),
  appSwitch('Appswitch'),
  biometric('Biometric');

  const DynamicBarEventType(this.key);

  /// The setting's key after `dynamicBarEvent`.
  final String key;
}
