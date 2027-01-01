import 'dart:convert';
import 'dart:io';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/launcher.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/rendering.dart';
import 'package:larks_flutter_sdk/state.dart' show larksBridgeProvider;
import 'package:larks_flutter_sdk/taskbar.dart' show normalizedAppId;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../launcher/widgets/launcher_icon.dart';
import 'default_shell/panel_composition.dart';
import 'home/desk_carried.dart';
import 'desktop_application_menu.dart';
import 'desktop_menu.dart';
import 'desktop_workspace.dart';
import 'open_elsewhere.dart';

/// Every page and setting of Phone Settings, read again at each opening:
/// they follow the language and what is plugged in.
final _settingsIndexProvider =
    FutureProvider.autoDispose<List<LauncherSetting>>((ref) async {
      final result = await Process.run('larks-phone-settings', const [
        '--index',
      ], stdoutEncoding: utf8);
      if (result.exitCode != 0) return const [];
      return [
        for (final entry
            in (jsonDecode(result.stdout as String) as List).cast<Map>())
          LauncherSetting(
            id: entry['open'] as String,
            name: entry['title'] as String,
            place: entry['place'] as String,
            searchableText: entry['words'] as String,
          ),
      ];
    });

/// Runtime adapter for the statically selected launcher presentation.
class DesktopApplicationLauncher extends ConsumerStatefulWidget {
  const DesktopApplicationLauncher({
    super.key,
    required this.searchFocusNode,
    required this.onEnter,
    required this.onExit,
    required this.onDismiss,
    required this.onLaunch,
    required this.onLaunchLocal,
  });

  final FocusNode searchFocusNode;
  final VoidCallback onEnter;
  final VoidCallback onExit;
  final VoidCallback onDismiss;
  final ValueChanged<DesktopApp> onLaunch;
  final ValueChanged<LocalFlutterApplication> onLaunchLocal;

  @override
  ConsumerState<DesktopApplicationLauncher> createState() =>
      _DesktopApplicationLauncherHostState();
}

class _DesktopApplicationLauncherHostState
    extends ConsumerState<DesktopApplicationLauncher> {
  List<HomeGridItem>? _catalog;
  LocalFlutterApplicationRegistry? _registry;
  Locale? _locale;
  List<LauncherApplication> _applications = const [];
  Map<String, DesktopApp> _desktopApps = const {};
  Map<String, LocalFlutterApplication> _localApps = const {};

  void _updateCatalog(
    BuildContext context,
    List<HomeGridItem>? catalog,
    LocalFlutterApplicationRegistry registry,
  ) {
    final locale = Localizations.localeOf(context);
    if (identical(_catalog, catalog) &&
        identical(_registry, registry) &&
        _locale == locale) {
      return;
    }
    _catalog = catalog;
    _registry = registry;
    _locale = locale;
    final desktopApps = (catalog ?? const <HomeGridItem>[])
        .map((item) => item.app)
        .whereType<DesktopApp>();
    _desktopApps = {
      for (final app in desktopApps) desktopApplicationRecentId(app.id): app,
    };
    _localApps = {
      for (final app in registry.applications)
        localApplicationRecentId(app.id): app,
    };
    // Android has its own Files, Calendar and so on beside ours.
    final names = <String, int>{};
    for (final app in desktopApps) {
      names.update(app.name.toLowerCase(), (n) => n + 1, ifAbsent: () => 1);
    }
    String nameOf(DesktopApp app) => switch (app.androidPackage) {
      final package? when names[app.name.toLowerCase()]! > 1 =>
        '${app.name} (${package.startsWith('com.google.') ? 'Google' : 'Android'})',
      _ => app.name,
    };
    _applications = List.unmodifiable([
      for (final entry in _desktopApps.entries)
        LauncherApplication(
          id: entry.key,
          name: nameOf(entry.value),
          searchableText: entry.value.searchableText,
          categories: entry.value.categories,
          android: entry.value.androidPackage != null,
        ),
      for (final entry in _localApps.entries)
        LauncherApplication(
          id: entry.key,
          name: entry.value.titleFor(context),
          searchableText: [
            entry.value.id,
            entry.value.titleFor(context),
            ...entry.value.categoriesFor(context),
          ].join(' ').toLowerCase(),
          categories: entry.value.categories,
        ),
    ]);
  }

  List<LauncherSetting> _settings = const [];

  void _openSetting(String id) {
    widget.onDismiss();
    ref.read(larksBridgeProvider).launchApplication([
      'larks-phone-settings',
      id,
    ]);
    for (final app in _desktopApps.values) {
      if (normalizedAppId(app.id) == 'org.larks.settings') {
        goToOtherDesk(ref, app);
      }
    }
  }

  void _launch(String id) {
    if (_desktopApps[id] case final app?) {
      widget.onLaunch(app);
    } else if (_localApps[id] case final app?) {
      widget.onLaunchLocal(app);
    }
  }

  void _showMenu(String id, Rect anchor) => showDesktopApplicationMenu(
    ref,
    context: context,
    id: id,
    appId: _desktopApps[id]?.id ?? _localApps[id]?.id ?? id,
    anchor: anchor,
    onLaunch: () => _launch(id),
    onLaunched: widget.onDismiss,
  );

  /// Out of the panel it closes the launcher, and lands on the desktop.
  void _carry(String id, Offset at) {
    final app = _desktopApps[id];
    final panel = context.findRenderObject();
    if (app == null || panel is! RenderBox) return;
    ref
        .read(deskCarriedProvider.notifier)
        .takeApp(
          app.id,
          at,
          from: panel.localToGlobal(Offset.zero) & panel.size,
          onOut: widget.onDismiss,
        );
  }

  /// As on the phone's home screen, with the chosen icon shape and pack.
  Widget _buildIcon(BuildContext context, String id) => LauncherIcon(
    iconPath: _desktopApps[id]?.iconPath,
    icon: _localApps[id]?.icon,
  );

  @override
  Widget build(BuildContext context) {
    final plugin = ref.watch(desktopLauncherProvider);
    if (plugin == null) return const SizedBox.shrink();
    _updateCatalog(
      context,
      ref.watch(
        homeGridControllerProvider.select(
          (state) => state.asData?.value.catalog,
        ),
      ),
      ref.watch(localFlutterApplicationRegistryProvider),
    );
    final visible = ref.watch(
      desktopWorkspaceProvider.select((state) => state.launcherOpen),
    );
    if (visible) {
      _settings = ref.watch(_settingsIndexProvider).value ?? _settings;
    }
    final prefs = ref.watch(desktopLauncherViewProvider);
    return plugin.build(
      context,
      launcher: LauncherContext(
        applications: _applications,
        recentApplicationIds: ref.watch(applicationRecentsProvider),
        visible: visible,
        searchFocusNode: widget.searchFocusNode,
        onEnter: widget.onEnter,
        onExit: widget.onExit,
        onDismiss: widget.onDismiss,
        onLaunch: _launch,
        buildIcon: _buildIcon,
        onShowMenu: _showMenu,
        view: prefs.view,
        onViewChanged: ref.read(desktopLauncherViewProvider.notifier).set,
        folders: prefs.folders,
        onFoldersChanged: ref
            .read(desktopLauncherViewProvider.notifier)
            .setFolders,
        strings: _RuntimeLauncherStrings(context.l10n),
        linkCursor: ShellMouseCursors.link,
        textCursor: ShellMouseCursors.text,
        settings: _settings,
        onOpenSetting: _openSetting,
        onCarry: _carry,
      ),
    );
  }
}

class _RuntimeLauncherStrings implements LauncherStrings {
  const _RuntimeLauncherStrings(this.l10n);
  final AppLocalizations l10n;
  @override
  String get suggestionsTitle => l10n.desktopApplicationSuggestionsTitle;
  @override
  String get searchApplications => l10n.desktopSearchApplications;
  @override
  String get clearSearch => l10n.desktopClearApplicationSearch;
  @override
  String get noApplicationsFound => l10n.desktopNoApplicationsFound;
  @override
  String get loadingApplications => l10n.desktopLoadingApplications;
  @override
  String launchApplication(String name) => l10n.desktopLaunchApplication(name);
  @override
  String get settingsTitle => l10n.desktopMenuSettings;
  @override
  String get edit => l10n.powerMenuEdit;
  @override
  String get done => l10n.quickSettingsDone;
  @override
  String get folderHint => l10n.launcherFolderHint;
  @override
  String get folderDragHint => l10n.launcherFolderDragHint;
  @override
  String get allApplications => l10n.launcherAllApps;
  @override
  String viewName(LauncherView view) => switch (view) {
    LauncherView.categories => l10n.launcherTabCategories,
    LauncherView.tiles => l10n.launcherTabTiles,
    LauncherView.all => l10n.launcherTabAll,
  };
  @override
  String categoryName(LauncherCategory category) => switch (category) {
    LauncherCategory.communication => l10n.launcherCategoryCommunication,
    LauncherCategory.internet => l10n.launcherCategoryInternet,
    LauncherCategory.productivity => l10n.launcherCategoryProductivity,
    LauncherCategory.games => l10n.launcherCategoryGames,
    LauncherCategory.media => l10n.launcherCategoryMedia,
    LauncherCategory.photos => l10n.launcherCategoryPhotos,
    LauncherCategory.development => l10n.launcherCategoryDevelopment,
    LauncherCategory.utilities => l10n.launcherCategoryUtilities,
    LauncherCategory.system => l10n.launcherCategorySystem,
    LauncherCategory.android => l10n.launcherCategoryAndroid,
    LauncherCategory.other => l10n.launcherCategoryOther,
  };
}
