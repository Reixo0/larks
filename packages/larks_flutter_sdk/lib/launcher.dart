import 'package:larks_sdk/composition.dart';
import 'package:flutter/widgets.dart';

/// Launcher presentation selected when the shell application is compiled.
/// The host owns placement, transitions, native input capture and launching.
@ExtensionPoint(cardinality: ContributionCardinality.zeroOrOne)
abstract interface class ShellLauncher {
  Widget build(BuildContext context, {required LauncherContext launcher});
}

/// A launchable application. IDs are opaque and shared with recent history.
@immutable
class LauncherApplication {
  const LauncherApplication({
    required this.id,
    required this.name,
    required this.searchableText,
    this.categories = const [],
    this.android = false,
  });

  final String id;
  final String name;

  /// Normalized lowercase application metadata for searching.
  final String searchableText;

  /// Its desktop file's own categories, unchanged.
  final List<String> categories;

  /// Runs in Android, whose applications name no category.
  final bool android;
}

/// One page or setting of Phone Settings, for searching. IDs are opaque.
@immutable
class LauncherSetting {
  const LauncherSetting({
    required this.id,
    required this.name,
    required this.place,
    required this.searchableText,
  });

  final String id;
  final String name;

  /// Where it is, as "Display · Colours".
  final String place;

  /// Its lowercase words, also in English.
  final String searchableText;
}

/// Applications kept together in [LauncherView.all], by their opaque IDs.
typedef LauncherFolder = ({String name, List<String> apps});

/// How the launcher lists the applications.
enum LauncherView { categories, tiles, all }

/// The groups of [LauncherView.categories] and [LauncherView.tiles], in the
/// order they are shown.
enum LauncherCategory {
  communication,
  internet,
  productivity,
  games,
  media,
  photos,
  development,
  utilities,
  system,
  android,
  other,
}

/// Current host data and actions. Rebuilt when catalog, locale, history or
/// visibility changes. Plugins must not dispose the host's focus node.
@immutable
class LauncherContext {
  const LauncherContext({
    required this.applications,
    required this.recentApplicationIds,
    required this.visible,
    required this.searchFocusNode,
    required this.onEnter,
    required this.onExit,
    required this.onDismiss,
    required this.onLaunch,
    required this.buildIcon,
    required this.onShowMenu,
    required this.view,
    required this.onViewChanged,
    required this.strings,
    required this.linkCursor,
    required this.textCursor,
    this.folders = const [],
    this.onFoldersChanged,
    this.settings = const [],
    this.onOpenSetting,
    this.onCarry,
  });

  /// Immutable snapshot; hosts retain its identity until catalog/locale changes.
  final List<LauncherApplication> applications;
  final List<String> recentApplicationIds;
  final bool visible;
  final FocusNode searchFocusNode;
  final VoidCallback onEnter;
  final VoidCallback onExit;

  /// Immediately dismisses the surface and releases keyboard capture.
  final VoidCallback onDismiss;

  /// Launch by opaque ID; the host records history and dismisses the surface.
  final ValueChanged<String> onLaunch;
  final Widget Function(BuildContext context, String applicationId) buildIcon;

  /// Opens the application's menu beside its tile, in scene coordinates.
  final void Function(String applicationId, Rect anchor) onShowMenu;
  final LauncherView view;
  final ValueChanged<LauncherView> onViewChanged;
  final LauncherStrings strings;
  final MouseCursor linkCursor;
  final MouseCursor textCursor;

  /// Folders of [LauncherView.all]. They may name applications that are gone.
  final List<LauncherFolder> folders;
  final ValueChanged<List<LauncherFolder>>? onFoldersChanged;

  /// What a search finds beside the applications. Empty while it loads.
  final List<LauncherSetting> settings;
  final ValueChanged<String>? onOpenSetting;

  /// The mouse starts to drag an application, at a place in the scene. The
  /// host follows it from there.
  final void Function(String applicationId, Offset at)? onCarry;
}

abstract interface class LauncherStrings {
  String get suggestionsTitle;
  String get searchApplications;
  String get clearSearch;
  String get noApplicationsFound;
  String get loadingApplications;
  String launchApplication(String name);
  String get allApplications;
  String get settingsTitle;
  String get edit;
  String get done;
  String get folderHint;
  String get folderDragHint;
  String viewName(LauncherView view);
  String categoryName(LauncherCategory category);
}
