import 'package:meta/meta.dart';

/// How the desktop's bars are laid out.
enum TaskbarLayout {
  /// One bar: applications, status area and navigation together.
  single,

  /// A thin bar at the top with clock and status; the applications below.
  two,

  /// One bar along the whole edge, applications first.
  classic,
}

enum TaskbarSize {
  small(48),
  medium(56),
  large(64);

  const TaskbarSize(this.height);
  final double height;
}

/// What the bar can show beside the applications, in its first order.
enum TaskbarItem {
  tray,
  media,
  clipboard,
  clock,
  status,
  power,
  notifications,
  navigation,
  hide;

  /// Off until switched on.
  bool get shownFirst => this != power && this != hide;
}

/// Larks's `taskbar` settings. Whether the bar hides is
/// `layout.systemBarAutoHide`, which larksd's older settings already had.
@immutable
class ShellTaskbarSettings {
  const ShellTaskbarSettings({
    this.layout = TaskbarLayout.single,
    this.dock = true,
    this.floating = true,
    this.attachMaximized = true,
    this.size = TaskbarSize.medium,
    this.hideOnlyMaximized = false,
    this.folders = true,
    this.translucent = true,
    this.solidMaximized = false,
    this.topBarOpacity = 0.6,
    this.mediaCentred = false,
    this.hidden = const {TaskbarItem.power, TaskbarItem.hide},
    this.order = TaskbarItem.values,
  });

  /// The thin bar of [TaskbarLayout.two].
  static const double topBarHeight = 36;

  /// Between a floating bar and the edge, and again above it.
  static const double gap = 6;

  final TaskbarLayout layout;

  /// Centred and as wide as its content. The classic layout has none.
  final bool dock;

  /// Kept off the screen's edge. The classic layout never is.
  final bool floating;

  /// Goes to the edge while a window is maximized.
  final bool attachMaximized;
  final TaskbarSize size;
  final bool hideOnlyMaximized;

  /// Dropping an application on another makes a folder.
  final bool folders;
  final bool translucent;
  final bool solidMaximized;
  final double topBarOpacity;

  /// What plays sits in the middle of the top bar.
  final bool mediaCentred;
  final Set<TaskbarItem> hidden;

  /// Every item once.
  final List<TaskbarItem> order;

  bool get docked => dock && layout != TaskbarLayout.classic;
  bool get floats => floating && layout != TaskbarLayout.classic;
  bool get hasTopBar => layout == TaskbarLayout.two;

  /// The room the bar takes at the bottom, its gaps included.
  double get strip => size.height + (floats ? gap * 2 : 0);

  bool shows(TaskbarItem item) => !hidden.contains(item);

  /// The items shown, in their order.
  Iterable<TaskbarItem> get shown => order.where(shows);

  factory ShellTaskbarSettings.fromJson(Object? raw) {
    const defaults = ShellTaskbarSettings();
    final json = raw is Map ? raw : const <Object?, Object?>{};
    bool flag(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    T word<T extends Enum>(String key, List<T> values, T fallback) =>
        values.where((value) => value.name == json[key]).firstOrNull ??
        fallback;
    final opacity = json['topBarOpacity'];
    final items = json['items'];
    final order = json['order'];
    final kept = <TaskbarItem>{
      if (order is List)
        for (final name in order)
          ...TaskbarItem.values.where((item) => item.name == name),
    };
    return ShellTaskbarSettings(
      layout: word('layout', TaskbarLayout.values, defaults.layout),
      dock: flag('dock', defaults.dock),
      floating: flag('floating', defaults.floating),
      attachMaximized: flag('attachMaximized', defaults.attachMaximized),
      size: word('size', TaskbarSize.values, defaults.size),
      hideOnlyMaximized: flag('hideOnlyMaximized', defaults.hideOnlyMaximized),
      folders: flag('folders', defaults.folders),
      translucent: flag('translucent', defaults.translucent),
      solidMaximized: flag('solidMaximized', defaults.solidMaximized),
      topBarOpacity: opacity is num && opacity.isFinite
          ? opacity.toDouble().clamp(0.0, 1.0)
          : defaults.topBarOpacity,
      mediaCentred: flag('mediaCentred', defaults.mediaCentred),
      hidden: Set.unmodifiable({
        for (final item in TaskbarItem.values)
          if (!switch (items is Map ? items[item.name] : null) {
            final bool on => on,
            _ => item.shownFirst,
          })
            item,
      }),
      // An item this order does not know yet goes where it starts.
      order: List.unmodifiable(_complete(kept.toList())),
    );
  }

  static List<TaskbarItem> _complete(List<TaskbarItem> order) {
    for (final item in TaskbarItem.values) {
      if (order.contains(item)) continue;
      final before = TaskbarItem.values
          .take(item.index)
          .toList()
          .reversed
          .where(order.contains)
          .firstOrNull;
      order.insert(before == null ? 0 : order.indexOf(before) + 1, item);
    }
    return order;
  }

  Map<String, Object> toJson() => {
    'layout': layout.name,
    'dock': dock,
    'floating': floating,
    'attachMaximized': attachMaximized,
    'size': size.name,
    'hideOnlyMaximized': hideOnlyMaximized,
    'folders': folders,
    'translucent': translucent,
    'solidMaximized': solidMaximized,
    'topBarOpacity': topBarOpacity,
    'mediaCentred': mediaCentred,
    'items': {for (final item in TaskbarItem.values) item.name: shows(item)},
    'order': [for (final item in order) item.name],
  };

  Object get _values => (
    layout,
    dock,
    floating,
    attachMaximized,
    size,
    hideOnlyMaximized,
    folders,
    translucent,
    solidMaximized,
    topBarOpacity,
    mediaCentred,
    [for (final item in order) '${item.name}${shows(item)}'].join(' '),
  );

  @override
  bool operator ==(Object other) =>
      other is ShellTaskbarSettings && other._values == _values;

  @override
  int get hashCode => _values.hashCode;
}
