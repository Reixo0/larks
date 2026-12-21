import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/settings.dart';

import '../core/state/reference_shell_metrics.dart';

/// Home screen settings, after Lawnchair's (Settings > Home screen and
/// Dock). The defaults are the owner's Lawnchair setup on EvolutionX:
/// 5 x 6 grid, 5 apps in the dock, labels on home but not in the dock, no
/// search bar in the dock. Kept in one place so a settings page can drive
/// them later.
@immutable
class LauncherProfile {
  const LauncherProfile({
    this.columns = 5,
    this.rows = 6,
    this.dockIcons = 5,
    this.iconSizeFactor = 1,
    this.labelSizeFactor = 1,
    this.showLabels = true,
    this.showDockLabels = false,
    this.showDock = true,
    this.glanceShowsTime = true,
    this.glanceBattery = true,
    this.glanceTorch = true,
    this.glanceNowPlaying = true,
    this.locked = false,
    this.wrapIcons = false,
  });

  /// The profile [settings] describe.
  factory LauncherProfile.of(ShellHomeSettings settings) => LauncherProfile(
    columns: settings.columns,
    rows: settings.rows,
    dockIcons: settings.dockIcons,
    showLabels: settings.showLabels,
    showDock: settings.showDock,
    glanceShowsTime: settings.glanceShowsTime,
    glanceBattery: settings.glanceBattery,
    glanceTorch: settings.glanceTorch,
    glanceNowPlaying: settings.glanceNowPlaying,
    locked: settings.locked,
    wrapIcons: settings.wrapIcons,
    iconSizeFactor: settings.iconSizeFactor,
    labelSizeFactor: settings.labelSizeFactor,
  );

  /// Lawnchair `pref_workspaceColumns`.
  final int columns;

  /// Lawnchair `pref_workspaceRows`.
  final int rows;

  /// Lawnchair `pref_hotseatColumns`.
  final int dockIcons;

  /// Lawnchair `home_icon_size_factor`.
  final double iconSizeFactor;

  /// Lawnchair `home_icon_label_size_factor`.
  final double labelSizeFactor;

  /// Lawnchair `show_icon_labels_on_home_screen`.
  final bool showLabels;

  /// Lawnchair `enable_label_in_dock`.
  final bool showDockLabels;

  /// Lawnchair `pref_show_hotseat`.
  final bool showDock;

  /// Lawnchair `smartspace_show_time`.
  final bool glanceShowsTime;

  /// Lawnchair `enable_smartspace_battery_status`, `_torch` and
  /// `_now_playing`.
  final bool glanceBattery;
  final bool glanceTorch;
  final bool glanceNowPlaying;

  /// Lawnchair `lock_home_screen`.
  final bool locked;

  /// Lawnchair `prefs_wrapAdaptive` ("Auto-adapt icons").
  final bool wrapIcons;

  @override
  bool operator ==(Object other) =>
      other is LauncherProfile &&
      other.columns == columns &&
      other.rows == rows &&
      other.dockIcons == dockIcons &&
      other.iconSizeFactor == iconSizeFactor &&
      other.labelSizeFactor == labelSizeFactor &&
      other.showLabels == showLabels &&
      other.showDockLabels == showDockLabels &&
      other.showDock == showDock &&
      other.glanceShowsTime == glanceShowsTime &&
      other.glanceBattery == glanceBattery &&
      other.glanceTorch == glanceTorch &&
      other.glanceNowPlaying == glanceNowPlaying &&
      other.locked == locked &&
      other.wrapIcons == wrapIcons;

  @override
  int get hashCode => Object.hash(
    columns,
    rows,
    dockIcons,
    iconSizeFactor,
    labelSizeFactor,
    showLabels,
    showDockLabels,
    showDock,
    glanceShowsTime,
    glanceBattery,
    glanceTorch,
    glanceNowPlaying,
    locked,
    wrapIcons,
  );

  /// The profile home uses. Settings will replace it.
  static LauncherProfile current = const LauncherProfile();
}

/// Where Lawnchair's home puts its parts on an upright phone (Launcher3
/// DeviceProfile, non-scalable grid, dock search bar off), in the logical
/// pixels of a view of [size].
///
/// Measured on the Android 17 emulator at the phone's 1216 x 2688 px and
/// 468 dpi (2.925 px per dp) with Lawnchair 16 nightly 2fcaea8 set to 5 x 6,
/// dock 5, search bar off, and checked against the owner's EvolutionX
/// Lawnchair screenshot (dock icon centres identical):
/// - workspace from the status bar inset + 10.77 dp (dynamic_grid_edge_margin)
///   to 25.6 dp above the dock, 8 dp in from each side; cells split it evenly
///   with no border space;
/// - page indicator 24 dp tall (workspace_page_indicator_height), 9.6 dp
///   under the workspace;
/// - dock band 113.8 dp tall, its bottom 10.26 dp above the 24 dp
///   navigation inset; its icons centred in it, one per column.
@immutable
class PhoneHomeMetrics {
  PhoneHomeMetrics(this.size, {this.profile = const LauncherProfile()})
    : dp = _dp(size);

  final Size size;
  final LauncherProfile profile;

  /// Logical pixels per Android dp.
  final double dp;

  static double _dp(Size size) => size.shortestSide / (1216 * 160 / 468);

  /// The side margin of the workspace and the dock.
  double get side => 8 * dp;

  double get workspaceTop =>
      ReferenceShellMetrics.appStatusInset(size) + 10.77 * dp;

  double get dockBottom =>
      size.height - ReferenceShellMetrics.appNavigationInset(size) - 10.26 * dp;

  /// The dock band grows with the icon (Lawnchair's DockCellSize).
  double get dockHeight =>
      profile.showDock ? (113.8 + 65 * (profile.iconSizeFactor - 1)) * dp : 0;

  double get dockTop => dockBottom - dockHeight;

  double get workspaceBottom => dockTop - 25.6 * dp;

  /// From the workspace's bottom to the top of the page indicator.
  double get indicatorGap => 9.6 * dp;

  double get indicatorHeight => 24 * dp;

  /// The pages' area: the workspace and the page indicator under it.
  Rect get pages => Rect.fromLTRB(
    0,
    workspaceTop,
    size.width,
    workspaceBottom + indicatorGap + indicatorHeight,
  );

  double get workspaceHeight => workspaceBottom - workspaceTop;

  Rect get dock => Rect.fromLTRB(side, dockTop, size.width - side, dockBottom);

  /// Launcher3's Remove drop target while dragging (drop_target_bar):
  /// 47 below the status bar, 82 tall, 173 wide, centred.
  Rect get removeTarget => Rect.fromCenter(
    center: Offset(
      size.width / 2,
      ReferenceShellMetrics.appStatusInset(size) + 47 + 41,
    ),
    width: 173,
    height: 82,
  );

  /// Launcher3's spring-loaded workspace: 0.793 of its size about a point
  /// 0.646 down it (measured on the emulator).
  double get springScale => 0.793;

  Offset get springPivot =>
      Offset(size.width / 2, workspaceTop + 0.646 * workspaceHeight);

  Rect get workspace =>
      Rect.fromLTRB(side, workspaceTop, size.width - side, workspaceBottom);

  /// Whether [size] is an upright phone, which gets this layout.
  static bool applies(Size size) =>
      size.height > size.width && size.shortestSide < 700;
}
