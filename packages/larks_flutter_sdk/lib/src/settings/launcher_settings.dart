import 'package:meta/meta.dart';

/// Reads one settings object of the document: anything missing, of another
/// type or out of range falls back or is brought into range.
class _Reader {
  _Reader(Object? json)
    : _json = json is Map ? json : const <Object?, Object?>{};

  final Map<Object?, Object?> _json;

  bool flag(String key, bool fallback) {
    final value = _json[key];
    return value is bool ? value : fallback;
  }

  double number(String key, double fallback, double low, double high) {
    final value = _json[key];
    return value is num && value.isFinite
        ? value.toDouble().clamp(low, high)
        : fallback;
  }

  int count(String key, int fallback, int low, int high) =>
      number(key, fallback.toDouble(), low.toDouble(), high.toDouble()).round();

  String word(String key, String fallback) {
    final value = _json[key];
    return value is String ? value : fallback;
  }

  Set<String> names(String key) {
    final value = _json[key];
    return value is List ? {...value.whereType<String>()} : const {};
  }
}

/// Lawnchair's App drawer settings (`home.drawer`), with its ranges. The
/// defaults are the owner's Lawnchair: 5 columns, long names on two lines.
@immutable
class ShellDrawerSettings {
  const ShellDrawerSettings({
    this.columns = 5,
    this.rowHeightFactor = 1,
    this.sideFactor = 0.1,
    this.topFactor = 1,
    this.iconSizeFactor = 1,
    this.showLabels = true,
    this.labelSizeFactor = 1,
    this.twoLines = true,
    this.opacity = 0.5,
    this.searchBar = true,
    this.searchBackground = true,
    this.showKeyboard = false,
    this.suggestions = true,
    this.rememberPosition = false,
    this.scrollbar = true,
    this.hiddenApps = const {},
  });

  factory ShellDrawerSettings.fromJson(Object? json) {
    const base = ShellDrawerSettings();
    final read = _Reader(json);
    return ShellDrawerSettings(
      columns: read.count('columns', base.columns, 3, 10),
      rowHeightFactor: read.number('rowHeightFactor', 1, 0.3, 1.5),
      sideFactor: read.number('sideFactor', base.sideFactor, 0, 1.5),
      topFactor: read.number('topFactor', 1, 1, 2),
      iconSizeFactor: read.number('iconSizeFactor', 1, 0.5, 1.5),
      showLabels: read.flag('showLabels', base.showLabels),
      labelSizeFactor: read.number('labelSizeFactor', 1, 0.5, 1.5),
      twoLines: read.flag('twoLines', base.twoLines),
      opacity: read.number('opacity', base.opacity, 0, 1),
      searchBar: read.flag('searchBar', base.searchBar),
      searchBackground: read.flag('searchBackground', base.searchBackground),
      showKeyboard: read.flag('showKeyboard', base.showKeyboard),
      suggestions: read.flag('suggestions', base.suggestions),
      rememberPosition: read.flag('rememberPosition', base.rememberPosition),
      scrollbar: read.flag('scrollbar', base.scrollbar),
      hiddenApps: read.names('hiddenApps'),
    );
  }

  /// `drawer_columns`, 3 to 10.
  final int columns;

  /// `drawer_cell_height_factor`, 0.3 to 1.5.
  final double rowHeightFactor;

  /// `drawer_left_right_factor`, 0 to 1.5.
  final double sideFactor;

  /// `drawer_padding_top`, 1 to 2.
  final double topFactor;

  /// `drawer_icon_size_factor`, 0.5 to 1.5.
  final double iconSizeFactor;

  /// `show_icon_labels_in_drawer`.
  final bool showLabels;

  /// `drawer_icon_label_size_factor`, 0.5 to 1.5.
  final double labelSizeFactor;

  /// `two_line_all_apps`.
  final bool twoLines;

  /// `pref_drawerOpacity`, 0 to 1.
  final double opacity;

  /// `hide_app_drawer_search_bar`, inverted.
  final bool searchBar;

  /// The search bar's plate (`appDrawerSearchBarBackground`).
  final bool searchBackground;

  /// `auto_show_keyboard_in_drawer`.
  final bool showKeyboard;

  /// The row of the apps used last, at the top.
  final bool suggestions;

  /// `all_apps_remember_position`.
  final bool rememberPosition;

  /// The fast scroller (`showScrollbar`).
  final bool scrollbar;

  /// `hidden_apps`: the ids of apps the drawer leaves out.
  final Set<String> hiddenApps;

  Map<String, Object> toJson() => {
    'columns': columns,
    'rowHeightFactor': rowHeightFactor,
    'sideFactor': sideFactor,
    'topFactor': topFactor,
    'iconSizeFactor': iconSizeFactor,
    'showLabels': showLabels,
    'labelSizeFactor': labelSizeFactor,
    'twoLines': twoLines,
    'opacity': opacity,
    'searchBar': searchBar,
    'searchBackground': searchBackground,
    'showKeyboard': showKeyboard,
    'suggestions': suggestions,
    'rememberPosition': rememberPosition,
    'scrollbar': scrollbar,
    'hiddenApps': hiddenApps.toList()..sort(),
  };

  List<Object> get _values => [
    columns,
    rowHeightFactor,
    sideFactor,
    topFactor,
    iconSizeFactor,
    showLabels,
    labelSizeFactor,
    twoLines,
    opacity,
    searchBar,
    searchBackground,
    showKeyboard,
    suggestions,
    rememberPosition,
    scrollbar,
  ];

  @override
  bool operator ==(Object other) =>
      other is ShellDrawerSettings &&
      _same(_values, other._values) &&
      hiddenApps.length == other.hiddenApps.length &&
      hiddenApps.containsAll(other.hiddenApps);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(_values), Object.hashAllUnordered(hiddenApps));
}

/// Lawnchair's Folders settings (`home.folder`), with its ranges.
@immutable
class ShellFolderSettings {
  const ShellFolderSettings({
    this.shape = 'system',
    this.columns = 4,
    this.rows = 4,
    this.previewOpacity = 1,
    this.opacity = 1,
    this.showLabels = true,
    this.labelSizeFactor = 1,
  });

  factory ShellFolderSettings.fromJson(Object? json) {
    const base = ShellFolderSettings();
    final read = _Reader(json);
    return ShellFolderSettings(
      shape: read.word('shape', base.shape),
      columns: read.count('columns', base.columns, 2, 5),
      rows: read.count('rows', base.rows, 2, 5),
      previewOpacity: read.number('previewOpacity', 1, 0, 1),
      opacity: read.number('opacity', 1, 0, 1),
      showLabels: read.flag('showLabels', base.showLabels),
      labelSizeFactor: read.number('labelSizeFactor', 1, 0.5, 1.5),
    );
  }

  /// `folder_shape`: `system`, or the closed folder's own.
  final String shape;

  /// `folder_columns` and `pref_folderRows`, 2 to 5: the most a page has.
  final int columns;
  final int rows;

  /// `folder_preview_background_opacity`: the closed folder's circle.
  final double previewOpacity;

  /// `folder_background_opacity`: the open folder's card.
  final double opacity;

  /// `show_icon_labels_on_home_screen_folder`.
  final bool showLabels;

  /// `home_icon_label_folder_size_factor`, 0.5 to 1.5.
  final double labelSizeFactor;

  Map<String, Object> toJson() => {
    'shape': shape,
    'columns': columns,
    'rows': rows,
    'previewOpacity': previewOpacity,
    'opacity': opacity,
    'showLabels': showLabels,
    'labelSizeFactor': labelSizeFactor,
  };

  List<Object> get _values => [
    shape,
    columns,
    rows,
    previewOpacity,
    opacity,
    showLabels,
    labelSizeFactor,
  ];

  @override
  bool operator ==(Object other) =>
      other is ShellFolderSettings && _same(_values, other._values);

  @override
  int get hashCode => Object.hashAll(_values);
}

/// The rest of Lawnchair's Home screen, Dock and notification dot settings
/// (`home.layout`), with its ranges.
@immutable
class ShellHomeLayoutSettings {
  const ShellHomeLayoutSettings({
    this.sideFactor = 1,
    this.verticalFactor = 1,
    this.widgetPaddingFactor = 1,
    this.addNewApps = true,
    this.glance = true,
    this.dockLabels = false,
    this.dockBackground = false,
    this.dockOpacity = 0.6,
    this.dockRadius = 40,
    this.dockColor = 0,
    this.dockColorCustom = 0xff000000,
    this.dockMarginLeft = 25,
    this.dockMarginRight = 25,
    this.dockMarginTop = 0,
    this.dockMarginBottom = 100,
    this.dockBottomFactor = 1,
    this.indicatorFactor = 1,
    this.notificationDots = true,
    this.notificationCount = false,
    this.doubleTap = 0,
    this.infiniteScroll = false,
    this.textColor = 0,
    this.topShadow = false,
    this.statusBar = true,
    this.darkStatusBar = false,
    this.widgetAnySize = false,
    this.widgetForceResize = false,
  });

  factory ShellHomeLayoutSettings.fromJson(Object? json) {
    const base = ShellHomeLayoutSettings();
    final read = _Reader(json);
    return ShellHomeLayoutSettings(
      sideFactor: read.number('sideFactor', 1, 0, 2),
      verticalFactor: read.number('verticalFactor', 1, 0, 2),
      widgetPaddingFactor: read.number('widgetPaddingFactor', 1, 0, 2),
      addNewApps: read.flag('addNewApps', base.addNewApps),
      glance: read.flag('glance', base.glance),
      dockLabels: read.flag('dockLabels', base.dockLabels),
      dockBackground: read.flag('dockBackground', base.dockBackground),
      dockOpacity: read.number('dockOpacity', base.dockOpacity, 0.05, 1),
      dockRadius: read.number('dockRadius', base.dockRadius, 0, 100),
      dockColor: read.count('dockColor', base.dockColor, 0, 3),
      dockColorCustom: read.count(
        'dockColorCustom',
        base.dockColorCustom,
        0,
        0xffffffff,
      ),
      dockMarginLeft: read.number(
        'dockMarginLeft',
        base.dockMarginLeft,
        0,
        100,
      ),
      dockMarginRight: read.number(
        'dockMarginRight',
        base.dockMarginRight,
        0,
        100,
      ),
      dockMarginTop: read.number('dockMarginTop', base.dockMarginTop, 0, 100),
      dockMarginBottom: read.number(
        'dockMarginBottom',
        base.dockMarginBottom,
        0,
        100,
      ),
      dockBottomFactor: read.number('dockBottomFactor', 1, 0, 1.7),
      indicatorFactor: read.number('indicatorFactor', 1, 0, 1),
      notificationDots: read.flag('notificationDots', base.notificationDots),
      notificationCount: read.flag('notificationCount', base.notificationCount),
      doubleTap: read.count('doubleTap', base.doubleTap, 0, 6),
      infiniteScroll: read.flag('infiniteScroll', base.infiniteScroll),
      textColor: read.count('textColor', base.textColor, 0, 2),
      topShadow: read.flag('topShadow', base.topShadow),
      statusBar: read.flag('statusBar', base.statusBar),
      darkStatusBar: read.flag('darkStatusBar', base.darkStatusBar),
      widgetAnySize: read.flag('widgetAnySize', base.widgetAnySize),
      widgetForceResize: read.flag('widgetForceResize', base.widgetForceResize),
    );
  }

  /// `workspace_padding_horizontal_factor` and `_vertical_factor`, 0 to 2.
  final double sideFactor;
  final double verticalFactor;

  /// `widget_padding_factor`, 0 to 2.
  final double widgetPaddingFactor;

  /// `pref_add_icon_to_home`: a new app goes on home, not only in the drawer.
  final bool addNewApps;

  /// `enable_smartspace`: At a Glance, across home's first row.
  final bool glance;

  /// `enable_label_in_dock`.
  final bool dockLabels;

  /// `pref_hotseatBG`, `pref_hotseatBGTransparency` (0.05 to 1) and
  /// `hotseat_bg_corner_radius` (0 to 100 dp). Lawnchair starts with a black
  /// band across the screen; ours floats.
  final bool dockBackground;
  final double dockOpacity;
  final double dockRadius;

  /// `hotseat_bg_color`: 0 the launcher's own tone, 1 the accent, 2 the
  /// wallpaper's colour, 3 [dockColorCustom] (0xAARRGGBB).
  final int dockColor;
  final int dockColorCustom;

  /// `pref_hotseatBGHRinsetLeft` and its like, 0 to 100 pixels of the panel.
  final double dockMarginLeft;
  final double dockMarginRight;
  final double dockMarginTop;
  final double dockMarginBottom;

  /// `hotseat_bottom_factor`, 0 to 1.7.
  final double dockBottomFactor;

  /// `page_indicator_height_factor`, 0 to 1.
  final double indicatorFactor;

  /// Android's notification dots, and Lawnchair's count in them.
  final bool notificationDots;
  final bool notificationCount;

  /// `double_tap_gesture_handler`, an index of [HomeGesture].
  final int doubleTap;

  /// `pref_infiniteScrolling`: the last page leads on to the first.
  final bool infiniteScroll;

  /// `workspace_text_color`: 0 by the wallpaper, 1 light, 2 dark.
  final int textColor;

  /// `show_top_shadow`.
  final bool topShadow;

  /// `show_status_bar` and `dark_status_bar`, over home only.
  final bool statusBar;
  final bool darkStatusBar;

  /// `widget_unlimited_size` and `force_widget_resize`.
  final bool widgetAnySize;
  final bool widgetForceResize;

  /// These with At a Glance shown or not.
  ShellHomeLayoutSettings withGlance(bool glance) =>
      ShellHomeLayoutSettings.fromJson({...toJson(), 'glance': glance});

  Map<String, Object> toJson() => {
    'sideFactor': sideFactor,
    'verticalFactor': verticalFactor,
    'widgetPaddingFactor': widgetPaddingFactor,
    'addNewApps': addNewApps,
    'glance': glance,
    'dockLabels': dockLabels,
    'dockBackground': dockBackground,
    'dockOpacity': dockOpacity,
    'dockRadius': dockRadius,
    'dockColor': dockColor,
    'dockColorCustom': dockColorCustom,
    'dockMarginLeft': dockMarginLeft,
    'dockMarginRight': dockMarginRight,
    'dockMarginTop': dockMarginTop,
    'dockMarginBottom': dockMarginBottom,
    'dockBottomFactor': dockBottomFactor,
    'indicatorFactor': indicatorFactor,
    'notificationDots': notificationDots,
    'notificationCount': notificationCount,
    'doubleTap': doubleTap,
    'infiniteScroll': infiniteScroll,
    'textColor': textColor,
    'topShadow': topShadow,
    'statusBar': statusBar,
    'darkStatusBar': darkStatusBar,
    'widgetAnySize': widgetAnySize,
    'widgetForceResize': widgetForceResize,
  };

  List<Object> get _values => [
    sideFactor,
    verticalFactor,
    widgetPaddingFactor,
    addNewApps,
    glance,
    dockLabels,
    dockBackground,
    dockOpacity,
    dockRadius,
    dockColor,
    dockColorCustom,
    dockMarginLeft,
    dockMarginRight,
    dockMarginTop,
    dockMarginBottom,
    dockBottomFactor,
    indicatorFactor,
    notificationDots,
    notificationCount,
    doubleTap,
    infiniteScroll,
    textColor,
    topShadow,
    statusBar,
    darkStatusBar,
    widgetAnySize,
    widgetForceResize,
  ];

  @override
  bool operator ==(Object other) =>
      other is ShellHomeLayoutSettings && _same(_values, other._values);

  @override
  int get hashCode => Object.hashAll(_values);
}

bool _same(List<Object> a, List<Object> b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// What a double tap on home does, in Lawnchair's order
/// (GestureHandlerOption).
enum HomeGesture {
  nothing,
  sleep,
  recents,
  notifications,
  quickSettings,
  drawer,
  drawerSearch,
}

/// The rows of the menu a long press on home opens, in Lawnchair's order
/// (LauncherOptionsPopup.DEFAULT_ORDER).
enum HomeOption {
  lock,
  wallpaper,
  widgets,
  apps,
  home,
  system;

  /// Every row once: those [kept] names first and in its order, then the
  /// rest, each behind the row it follows by default.
  static List<HomeOption> ordered(List<String> kept) {
    final rows = <HomeOption>[];
    for (final name in kept) {
      final row = values.asNameMap()[name];
      if (row != null && !rows.contains(row)) rows.add(row);
    }
    for (final row in values) {
      if (rows.contains(row)) continue;
      final before = row.index == 0 ? -1 : rows.indexOf(values[row.index - 1]);
      rows.insert(before + 1, row);
    }
    return rows;
  }
}
