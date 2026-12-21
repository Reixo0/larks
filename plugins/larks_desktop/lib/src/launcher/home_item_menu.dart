import 'package:flutter/material.dart';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';

import 'android_shortcuts.dart';
import 'home_interactions.dart';
import 'launcher_profile.dart';

/// Where a held icon is.
enum HomeItemPlace { grid, folder, dock, drawer }

/// The icon a long press opened the menu for.
@immutable
class HomeItemMenuRequest {
  const HomeItemMenuRequest({
    required this.item,
    required this.place,
    required this.iconRect,
  });

  final HomeGridItem item;
  final HomeItemPlace place;

  /// The icon, in global coordinates; the menu opens beside it.
  final Rect iconRect;
}

/// What home knows when it picks a menu's options.
typedef HomeMenuContext = ({HomeGridState grid, AndroidAppMenu? android});

/// One system option in the menu a held icon opens (SystemShortcut); the
/// app's own shortcuts follow them.
///
/// To add an option, implement this and list it in [homeItemActions]. The
/// menu shows, in that order, the options that apply to the held icon.
abstract class HomeItemAction {
  const HomeItemAction();

  IconData get icon;
  String label(BuildContext context);

  /// Whether the option makes sense for [request], with home as it is.
  bool appliesTo(HomeItemMenuRequest request, HomeMenuContext home);

  /// The menu has closed when this runs.
  void invoke(HomeItemMenuRequest request, HomeGridHost home);
}

/// In LawnchairLauncher.getSupportedShortcuts' order.
const List<HomeItemAction> homeItemActions = [
  AppInfoAction(),
  AddToHomeAction(),
  RemoveFromHomeAction(),
  UninstallAction(),
];

/// App info: the app's page in Phone Settings.
class AppInfoAction extends HomeItemAction {
  const AppInfoAction();

  @override
  IconData get icon => Icons.info_outline_rounded;

  @override
  String label(BuildContext context) => context.l10n.homeMenuAppInfo;

  @override
  bool appliesTo(HomeItemMenuRequest request, HomeMenuContext home) =>
      request.item.isApp && request.item.app != null;

  @override
  void invoke(HomeItemMenuRequest request, HomeGridHost home) {
    final package = request.item.app?.androidPackage;
    home.openSettings(package == null ? 'apps' : 'android-app:$package');
  }
}

/// Uninstalls an Android app the user installed, once Phone Settings has
/// asked. Linux apps go through their package manager instead.
class UninstallAction extends HomeItemAction {
  const UninstallAction();

  @override
  IconData get icon => Icons.delete_outline_rounded;

  @override
  String label(BuildContext context) => context.l10n.homeMenuUninstall;

  @override
  bool appliesTo(HomeItemMenuRequest request, HomeMenuContext home) =>
      !LauncherProfile.current.locked &&
      request.item.app?.androidPackage != null &&
      home.android?.system == false;

  @override
  void invoke(HomeItemMenuRequest request, HomeGridHost home) {
    final package = request.item.app?.androidPackage;
    if (package != null) home.openSettings('uninstall-app:$package');
  }
}

/// Puts an app taken off home back, on the current page or the first free
/// cell after it.
class AddToHomeAction extends HomeItemAction {
  const AddToHomeAction();

  @override
  IconData get icon => Icons.add_rounded;

  @override
  String label(BuildContext context) => context.l10n.homeMenuAdd;

  @override
  bool appliesTo(HomeItemMenuRequest request, HomeMenuContext home) =>
      !LauncherProfile.current.locked &&
      request.place == HomeItemPlace.drawer &&
      home.grid.hidden.contains(request.item.id);

  @override
  void invoke(HomeItemMenuRequest request, HomeGridHost home) {
    final pageSize = home.geometry?.pageSize ?? 0;
    home.gridController.addToHome(
      request.item.id,
      (home.grid?.page ?? 0) * pageSize,
    );
  }
}

/// Takes an app, or a folder with its apps, off home. They stay installed
/// and in the app drawer.
class RemoveFromHomeAction extends HomeItemAction {
  const RemoveFromHomeAction();

  @override
  IconData get icon => Icons.close_rounded;

  @override
  String label(BuildContext context) => context.l10n.homeMenuRemove;

  @override
  bool appliesTo(HomeItemMenuRequest request, HomeMenuContext home) {
    final item = request.item;
    if (LauncherProfile.current.locked) return false;
    if (!(item.isApp || item.isFolder)) return false;
    return request.place != HomeItemPlace.drawer ||
        !home.grid.hidden.contains(item.id);
  }

  @override
  void invoke(HomeItemMenuRequest request, HomeGridHost home) =>
      home.gridController.removeFromHome(request.item.id);
}
