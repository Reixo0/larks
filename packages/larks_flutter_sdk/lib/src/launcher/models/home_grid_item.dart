import '../../local_apps/local_flutter_application.dart';
import 'desktop_app.dart';

enum HomeGridItemType { clock, app, folder, widget }

/// Home keeps one layout for each orientation, so arranging one never
/// rearranges the other.
enum HomeOrientation { portrait, landscape }

/// An Android app's widget on home, as LarksDroid hosts it.
class HomeWidget {
  const HomeWidget({
    required this.id,
    required this.provider,
    required this.label,
    this.minColSpan = 1,
    this.minRowSpan = 1,
    this.maxColSpan = 1,
    this.maxRowSpan = 1,
    this.adjustable = false,
  });

  static HomeWidget? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final provider = json['provider'];
    if (id is! int || id <= 0 || provider is! String || provider.isEmpty) {
      return null;
    }
    int span(String key) => switch (json[key]) {
      final int value when value > 0 => value,
      _ => 1,
    };
    final label = json['label'];
    return HomeWidget(
      id: id,
      provider: provider,
      label: label is String ? label : '',
      minColSpan: span('minColSpan'),
      minRowSpan: span('minRowSpan'),
      maxColSpan: span('maxColSpan'),
      maxRowSpan: span('maxRowSpan'),
      adjustable: json['adjustable'] == true,
    );
  }

  /// The same widget under the id Android gave it.
  HomeWidget withId(int id) => HomeWidget(
    id: id,
    provider: provider,
    label: label,
    minColSpan: minColSpan,
    minRowSpan: minRowSpan,
    maxColSpan: maxColSpan,
    maxRowSpan: maxRowSpan,
    adjustable: adjustable,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'provider': provider,
    'label': label,
    'minColSpan': minColSpan,
    'minRowSpan': minRowSpan,
    'maxColSpan': maxColSpan,
    'maxRowSpan': maxRowSpan,
    if (adjustable) 'adjustable': true,
  };

  /// Android's appWidgetId; below zero until it has given one, which no
  /// saved layout keeps.
  final int id;

  /// The provider's flattened component name.
  final String provider;
  final String label;
  final int minColSpan;
  final int minRowSpan;
  final int maxColSpan;
  final int maxRowSpan;

  /// Its own setup screen can be opened again.
  final bool adjustable;

  String get package => provider.split('/').first;
}

/// One saved grid slot. A folder lists its applications in [children].
class HomeLayoutSlot {
  const HomeLayoutSlot({
    required this.id,
    this.colSpan,
    this.rowSpan,
    this.name,
    this.children,
    this.widget,
  });

  /// The saved form of [item].
  factory HomeLayoutSlot.of(HomeGridItem item) => switch (item.type) {
    HomeGridItemType.app => HomeLayoutSlot(id: item.id),
    HomeGridItemType.clock => HomeLayoutSlot(
      id: item.id,
      colSpan: item.colSpan,
      rowSpan: item.rowSpan,
    ),
    HomeGridItemType.folder => HomeLayoutSlot(
      id: item.id,
      name: item.folderName,
      children: [for (final app in item.folderApps) app.id],
    ),
    HomeGridItemType.widget => HomeLayoutSlot(
      id: item.id,
      colSpan: item.colSpan,
      rowSpan: item.rowSpan,
      widget: item.widget,
    ),
  };

  final String id;
  final int? colSpan;
  final int? rowSpan;
  final String? name;
  final List<String>? children;
  final HomeWidget? widget;
}

class HomeGridItem {
  const HomeGridItem._({
    required this.type,
    required this.id,
    required this.colSpan,
    required this.rowSpan,
    this.app,
    this.localApp,
    this.folderName,
    this.folderApps = const <HomeGridItem>[],
    this.widget,
  });

  factory HomeGridItem.clock({
    int colSpan = defaultClockColSpan,
    int rowSpan = defaultClockRowSpan,
  }) {
    return HomeGridItem._(
      type: HomeGridItemType.clock,
      id: clockId,
      colSpan: colSpan.clamp(clockMinColSpan, clockMaxColSpan).toInt(),
      rowSpan: rowSpan.clamp(clockMinRowSpan, clockMaxRowSpan).toInt(),
    );
  }

  factory HomeGridItem.app(DesktopApp desktopApp) {
    return HomeGridItem._(
      type: HomeGridItemType.app,
      id: 'app:${desktopApp.id}',
      colSpan: 1,
      rowSpan: 1,
      app: desktopApp,
    );
  }

  factory HomeGridItem.localApp(LocalFlutterApplication localApp) {
    return HomeGridItem._(
      type: HomeGridItemType.app,
      id: 'local:${localApp.id}',
      colSpan: 1,
      rowSpan: 1,
      localApp: localApp,
    );
  }

  factory HomeGridItem.widget(
    HomeWidget widget, {
    required int colSpan,
    required int rowSpan,
  }) {
    return HomeGridItem._(
      type: HomeGridItemType.widget,
      id: '$widgetIdPrefix${widget.id}',
      colSpan: colSpan.clamp(1, largestColSpan),
      rowSpan: rowSpan.clamp(1, largestRowSpan),
      widget: widget,
    );
  }

  /// A folder of applications. Folders hold apps only, never widgets or
  /// other folders.
  factory HomeGridItem.folder({
    required String id,
    required String name,
    required List<HomeGridItem> apps,
  }) {
    assert(apps.every((item) => item.isApp));
    return HomeGridItem._(
      type: HomeGridItemType.folder,
      id: id,
      colSpan: 1,
      rowSpan: 1,
      folderName: name,
      folderApps: List<HomeGridItem>.unmodifiable(apps),
    );
  }

  static const String clockId = 'widget:clock';
  static const String folderIdPrefix = 'folder:';
  static const String widgetIdPrefix = 'androidwidget:';

  static const int defaultClockColSpan = 2;
  static const int defaultClockRowSpan = 1;
  static const int clockMinColSpan = 2;
  static const int clockMaxColSpan = 5;
  static const int clockMinRowSpan = 1;
  static const int clockMaxRowSpan = 3;

  /// The largest span of any item. Cell lookups search no further back.
  static const int largestColSpan = 10;
  static const int largestRowSpan = 10;

  final HomeGridItemType type;
  final String id;
  final int colSpan;
  final int rowSpan;
  final DesktopApp? app;
  final LocalFlutterApplication? localApp;
  final String? folderName;
  final List<HomeGridItem> folderApps;
  final HomeWidget? widget;

  bool get isApp => type == HomeGridItemType.app;
  bool get isFolder => type == HomeGridItemType.folder;

  /// Takes any number of cells and moves by its resize frame: a widget, or
  /// the clock.
  bool get resizable =>
      type == HomeGridItemType.clock || type == HomeGridItemType.widget;

  /// The applications this item launches: itself, or a folder's contents.
  Iterable<HomeGridItem> get apps => switch (type) {
    HomeGridItemType.app => <HomeGridItem>[this],
    HomeGridItemType.folder => folderApps,
    HomeGridItemType.clock ||
    HomeGridItemType.widget => const <HomeGridItem>[],
  };

  int get minColSpan => widget?.minColSpan ?? (resizable ? clockMinColSpan : 1);
  int get maxColSpan => widget?.maxColSpan ?? (resizable ? clockMaxColSpan : 1);
  int get minRowSpan => widget?.minRowSpan ?? (resizable ? clockMinRowSpan : 1);
  int get maxRowSpan => widget?.maxRowSpan ?? (resizable ? clockMaxRowSpan : 1);

  HomeGridItem resize({required int colSpan, required int rowSpan}) {
    if (!resizable) {
      return this;
    }
    return switch (widget) {
      final widget? => HomeGridItem.widget(
        widget,
        colSpan: colSpan,
        rowSpan: rowSpan,
      ),
      null => HomeGridItem.clock(colSpan: colSpan, rowSpan: rowSpan),
    };
  }

  HomeGridItem withFolder({String? name, List<HomeGridItem>? apps}) {
    assert(isFolder);
    return HomeGridItem.folder(
      id: id,
      name: name ?? folderName!,
      apps: apps ?? folderApps,
    );
  }
}
