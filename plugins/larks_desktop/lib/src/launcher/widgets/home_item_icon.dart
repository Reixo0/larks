import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart';

import '../icon_look.dart';
import '../icon_shape.dart';
import '../launcher_profile.dart';
import '../launcher_tones.dart';
import 'launcher_icon.dart';

/// The closed folder's plate, as solid as Folders says.
Color folderPreviewColor(LauncherTones tones) => tones.folderPreview.withValues(
  alpha: LauncherProfile.current.folder.previewOpacity,
);

/// The icon of an app or folder on home, filling its parent's square.
class HomeItemIcon extends StatelessWidget {
  const HomeItemIcon({
    super.key,
    required this.item,
    this.rasterize = false,
    this.hiddenFolderAppId,
  });

  final HomeGridItem item;
  final bool rasterize;
  final String? hiddenFolderAppId;

  @override
  Widget build(BuildContext context) {
    if (!item.isFolder) {
      return LauncherIcon.of(item, rasterize: rasterize);
    }
    final apps = hiddenFolderAppId == null
        ? item.folderApps
        : item.folderApps
              .where((app) => app.id != hiddenFolderAppId)
              .toList(growable: false);
    return HomeFolderIcon(apps: apps);
  }
}

/// A folder's plate, showing its first nine apps in a 3 x 3 grid.
class HomeFolderIcon extends StatelessWidget {
  const HomeFolderIcon({super.key, required this.apps});

  final List<HomeGridItem> apps;

  /// Launcher3's folder icon (ClippedFolderIconLayoutRule): the first four
  /// apps 2 x 2 on a faint circle, measured on Lawnchair 16: each 0.42 of
  /// the icon across, their centres 0.235 of it from the middle; on an
  /// opaque circle of the folder preview colour.
  static const double miniFraction = 0.42;
  static const double miniOffset = 0.235;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest.shortestSide;
        final mini = size * miniFraction;
        final center = size / 2;
        return Stack(
          children: [
            const Positioned.fill(child: HomeFolderPlate()),
            for (var index = 0; index < apps.length && index < 4; index++)
              Positioned(
                left:
                    center +
                    (index.isEven ? -1 : 1) * size * miniOffset -
                    mini / 2,
                top:
                    center +
                    (index < 2 ? -1 : 1) * size * miniOffset -
                    mini / 2,
                width: mini,
                height: mini,
                child: LauncherIcon.of(apps[index]),
              ),
          ],
        );
      },
    );
  }
}

/// Launcher3's PreviewBackground: the closed folder's plate, in the shape
/// Icon shape gives folders.
class HomeFolderPlate extends ConsumerWidget {
  const HomeFolderPlate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ShapedIcon(
      shape: ref.watch(iconLookProvider.select((look) => look.folder)),
      child: ColoredBox(
        color: folderPreviewColor(LauncherTones.of(context)),
        child: const SizedBox.expand(),
      ),
    );
  }
}
