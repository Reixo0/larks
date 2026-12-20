import 'package:flutter/foundation.dart';

/// EvolutionX's quick settings settings (Settings > Evolver > Quick
/// settings, evolution_settings_quick_settings), kept in the settings
/// document's `quickSettings` section under the names below. Each says
/// which EvolutionX setting it copies; options and defaults are EvolutionX's
/// (Evolution-X/packages_apps_Settings, frameworks_base). The section is
/// kept as written, so keys a newer shell adds survive an older one.
@immutable
class ShellQuickSettingsSettings {
  const ShellQuickSettingsSettings([this.values = const <String, Object>{}]);

  factory ShellQuickSettingsSettings.fromJson(Object? json) {
    if (json is! Map) return const ShellQuickSettingsSettings();
    return ShellQuickSettingsSettings(<String, Object>{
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

  ShellQuickSettingsSettings copyWithValue(String key, Object value) =>
      ShellQuickSettingsSettings(<String, Object>{...values, key: value});

  bool _bool(String key, bool fallback) {
    final value = values[key];
    return value is bool ? value : fallback;
  }

  int _int(String key, int fallback, int low, int high) {
    final value = values[key];
    return value is num ? value.round().clamp(low, high) : fallback;
  }

  String _string(String key, String fallback) {
    final value = values[key];
    return value is String ? value : fallback;
  }

  // Interface (header & media).

  /// status_bar_custom_header: custom QS header background image.
  bool get headerImage => _bool('headerImage', false);

  /// Custom header image file path.
  String get headerImagePath => _string('headerImagePath', '');

  /// status_bar_custom_header_height: header image height in dp (100..200).
  int get headerImageHeight => _int('headerImageHeight', 142, 100, 200);

  /// status_bar_custom_header_shadow: dark scrim over header image (0..200).
  int get headerImageShadow => _int('headerImageShadow', 0, 0, 200);

  /// qs_header_clock_style: 0 default, 1 chip, 2 oxygen, 3 analog, 4 simple.
  QsHeaderClockStyle get headerClockStyle =>
      QsHeaderClockStyle.values[_int('headerClockStyle', 0, 0, 4)];

  /// media_waveform_seekbar: animated waveform seekbar on the media card.
  bool get mediaWaveform => _bool('mediaWaveform', false);

  /// media_squiggle_animation: squiggle animation when waveform is off.
  bool get mediaSquiggle => _bool('mediaSquiggle', true);

  /// qs_compact_media_player_mode: compact media player height.
  bool get compactMedia => _bool('compactMedia', false);

  // Brightness slider.

  /// qs_show_brightness_slider: 0 never, 1 when expanded, 2 always.
  QsBrightnessSliderShown get brightnessSlider =>
      QsBrightnessSliderShown.values[_int('brightnessSlider', 1, 0, 2)];

  /// qs_show_volume_slider: 0 brightness only (hide), 1 both side by side,
  /// 2 volume only, 3 volume below brightness.
  QsSliderMode get sliderMode => switch (_int('sliderMode', 1, 0, 3)) {
    0 => QsSliderMode.brightnessOnly,
    1 => QsSliderMode.sideBySide,
    2 => QsSliderMode.volumeOnly,
    _ => QsSliderMode.volumeBelow,
  };

  /// qs_brightness_slider_shape: 0 default, 1 circle, 2 rounded square, 3 square.
  QsBrightnessSliderShape get brightnessSliderShape =>
      QsBrightnessSliderShape.values[_int('brightnessSliderShape', 0, 0, 3)];

  /// qs_brightness_slider_position: 0 top, 1 bottom.
  QsSliderPosition get sliderPosition =>
      QsSliderPosition.values[_int('sliderPosition', 0, 0, 1)];

  /// qs_brightness_slider_haptic: ticks while the slider moves.
  bool get brightnessSliderHaptic => _bool('brightnessSliderHaptic', true);

  /// qs_show_auto_brightness: the adaptive brightness button by the slider.
  bool get autoBrightnessButton => _bool('autoBrightnessButton', true);

  /// qs_show_ringer_mode: ringer mode button next to the volume slider.
  bool get showRingerMode => _bool('showRingerMode', true);

  // Layout.

  /// qs_panel_style: 0 card, 1 classic.
  QsPanelStyle get panelStyle =>
      QsPanelStyle.values[_int('panelStyle', 0, 0, 1)];

  /// qs_tile_shape: 0 dynamic, 1 smooth rounded square, 2 rounded square,
  /// 3 square, 4 circle.
  QsTileShape get tileShape => QsTileShape.values[_int('tileShape', 0, 0, 4)];

  /// qs_tile_icon_shape: 0 default, 1 circle, 2 rounded square, 3 square,
  /// 4 squircle.
  QsTileIconShape get tileIconShape =>
      QsTileIconShape.values[_int('tileIconShape', 0, 0, 4)];

  /// qs_tile_label_hide: show icon only in tiles.
  bool get hideLabel => _bool('hideLabel', false);

  /// qs_tile_animation_style: 0..12 tap animation.
  QsTileAnimation get tileAnimation =>
      QsTileAnimation.values[_int('tileAnimation', 0, 0, 12)];

  /// qs_tiles_columns (2..6, default 4).
  int get columnsPortrait => _int('columnsPortrait', 4, 2, 6);

  /// qs_tiles_columns_landscape (2..6, default 4).
  int get columnsLandscape => _int('columnsLandscape', 4, 2, 6);

  /// qs_tiles_rows (2..5, default 4).
  int get rowsPortrait => _int('rowsPortrait', 4, 2, 5);

  /// qs_tiles_rows_landscape (1..3, default 2).
  int get rowsLandscape => _int('rowsLandscape', 2, 1, 3);

  /// qqs_tiles_rows (1..3, default 2).
  int get quickRowsPortrait => _int('quickRowsPortrait', 2, 1, 3);

  /// qs_tile_haptic: a tap on a tile vibrates.
  bool get tileHaptic => _bool('tileHaptic', true);

  // Footer.

  /// qs_show_data_usage: data used, left of the page dots. EvolutionX has
  /// it off until set; Settings writes the owner's choice.
  bool get dataUsage => _bool('dataUsage', false);

  /// qs_show_data_usage_window: 0 daily, 1 weekly.
  bool get dataUsageWeekly => _int('dataUsageWindow', 0, 0, 1) == 1;

  /// qs_footer_show_edit: the pencil by the page dots.
  bool get showEdit => _bool('showEdit', true);

  /// qs_footer_show_power_menu: the power button in the footer.
  bool get showPowerMenu => _bool('showPowerMenu', true);

  /// qs_footer_show_settings: the gear in the footer.
  bool get showSettings => _bool('showSettings', true);

  // Lock screen.

  /// enable_lockscreen_quick_settings: allow swiping down on the lock screen.
  bool get lockPull => _bool('lockPull', true);

  /// qstile_requires_unlocking: secure tiles require unlock on lock screen.
  bool get secureTilesRequireUnlock => _bool('secureTilesRequireUnlock', true);

  @override
  bool operator ==(Object other) =>
      other is ShellQuickSettingsSettings && mapEquals(other.values, values);

  @override
  int get hashCode => Object.hashAllUnordered(
    values.entries.map((entry) => Object.hash(entry.key, entry.value)),
  );
}

/// qs_show_brightness_slider's options.
enum QsBrightnessSliderShown { never, expanded, always }

/// qs_show_volume_slider's options.
enum QsSliderMode { brightnessOnly, sideBySide, volumeBelow, volumeOnly }

/// qs_brightness_slider_shape's options.
enum QsBrightnessSliderShape { standard, circle, roundedSquare, square }

/// qs_brightness_slider_position's options.
enum QsSliderPosition { top, bottom }

/// qs_header_clock_style's options.
enum QsHeaderClockStyle { standard, chip, oxygen, analog, simple }

/// qs_panel_style's options.
enum QsPanelStyle { card, classic }

/// qs_tile_shape's options.
enum QsTileShape {
  dynamicShape,
  smoothRoundedSquare,
  roundedSquare,
  square,
  circle,
}

/// qs_tile_icon_shape's options.
enum QsTileIconShape { standard, circle, roundedSquare, square, squircle }

/// qs_tile_animation_style's options.
enum QsTileAnimation {
  standard,
  bounce,
  ripple,
  flip,
  fade,
  pulse,
  shake,
  wobble,
  spin,
  squish,
  tilt,
  heartbeat,
  swing,
}
