import 'dart:io';

import 'package:path/path.dart' as p;

import '../wallpaper.dart';

class LocalWallpapers {
  const LocalWallpapers({required this._directory});

  final Directory _directory;

  /// Larks's own, then the folder's by name.
  Future<List<WallpaperResource>> list() async {
    final own = p.basename(defaultShellWallpaperAsset).toLowerCase();
    final files = <String>[];
    try {
      if (await _directory.exists()) {
        await for (final entity in _directory.list(followLinks: false)) {
          if (entity is File &&
              _extensions.contains(p.extension(entity.path).toLowerCase()) &&
              p.basename(entity.path).toLowerCase() != own) {
            files.add(entity.path);
          }
        }
      }
    } on FileSystemException {
      // Larks's own is there whatever becomes of the folder.
    }
    String name(String path) => p.basenameWithoutExtension(path).toLowerCase();
    files.sort((a, b) => name(a).compareTo(name(b)));
    return [
      WallpaperResource.defaultWallpaper,
      ...files.map(WallpaperResource.file),
    ];
  }
}

const _extensions = <String>{'.jpg', '.jpeg', '.png', '.webp'};
