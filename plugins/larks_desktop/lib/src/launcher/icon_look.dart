import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/settings.dart';

import 'icon_art.dart';
import 'icon_shape.dart';

export 'icon_art.dart' show IconKind;

/// How home draws its icons: Lawnchair's Icon shape and Icon pack.
class IconLook {
  const IconLook({
    this.shape = IconShape.circle,
    this.folder = IconShape.circle,
    this.apps = IconArt.none,
    this.pack = IconArt.none,
  });

  final IconShape shape;
  final IconShape folder;
  final IconArt apps;
  final IconArt pack;

  /// The picture of the app whose own icon is the file at [path].
  ({String path, IconKind kind, Object? version}) of(String path) {
    final file = path.substring(path.lastIndexOf('/') + 1);
    final dot = file.lastIndexOf('.');
    final name = dot <= 0 ? file : file.substring(0, dot);
    if ((pack.icons[name] ?? apps.icons[name]) case final art?) {
      return (path: art.path ?? path, kind: art.kind, version: art.version);
    }
    final kind = name.startsWith('larksdroid-')
        ? IconKind.cut
        : name.startsWith('org.larks.')
        ? IconKind.disc
        : IconKind.own;
    return (path: path, kind: kind, version: null);
  }
}

final iconLookProvider = Provider<IconLook>((ref) {
  final chosen = ref.watch(
    shellSettingsProvider.select(
      (settings) => (
        system: settings.appearance.iconShape,
        home: settings.home.iconShape,
        folder: settings.home.folder.shape,
        pack: settings.home.iconPack,
      ),
    ),
  );
  final system = IconShape.system(chosen.system);
  return IconLook(
    shape: IconShape.own(chosen.home, system),
    folder: IconShape.own(chosen.folder, system),
    apps: ref.watch(_artProvider('')).value ?? IconArt.none,
    pack: chosen.pack.isEmpty
        ? IconArt.none
        : ref.watch(_artProvider(chosen.pack)).value ?? IconArt.none,
  );
});

String? get _dataHome {
  final data = Platform.environment['XDG_DATA_HOME'];
  if (data != null && data.startsWith('/')) return data;
  final home = Platform.environment['HOME'];
  return home == null || home.isEmpty ? null : '$home/.local/share';
}

/// The icons of a pack by its name in the settings, or, by an empty one, the
/// apps' own uncut ones.
final _artProvider = StreamProvider.autoDispose.family<IconArt, String>((
  ref,
  pack,
) {
  final data = _dataHome;
  const theme = 'theme:';
  if (pack.startsWith(theme)) {
    final name = pack.substring(theme.length);
    if (name.isEmpty || name.contains('/') || name == '..') {
      return Stream.value(IconArt.none);
    }
    return Stream.fromFuture(_theme(name, data));
  }
  if (data == null || pack.contains('/')) return Stream.value(IconArt.none);
  final art = '$data/larksdroid/icon-art';
  return _follow(
    Directory(pack.isEmpty ? '$art/apps' : '$art/packs/$pack'),
    pack: pack.isNotEmpty,
  );
});

Future<IconArt> _theme(String name, String? data) async {
  final roots = [
    ?data,
    ...(Platform.environment['XDG_DATA_DIRS'] ?? '/usr/local/share:/usr/share')
        .split(':')
        .where((root) => root.startsWith('/')),
  ];
  final found = await Isolate.run(() {
    for (final root in roots) {
      final folder = Directory('$root/icons/$name');
      if (folder.existsSync()) return themeIcons(folder);
    }
    return const <String, String>{};
  });
  return IconArt({
    for (final MapEntry(key: icon, value: path) in found.entries)
      icon: (path: path, kind: IconKind.packed, version: null),
  });
}

/// The art in [folder], and again each time LarksDroid has brought it up to
/// date: an app was installed or updated, or the pack was.
Stream<IconArt> _follow(Directory folder, {required bool pack}) {
  final file = File('${folder.path}/art.json');
  Future<IconArt> read() async {
    try {
      return IconArt.parse(await file.readAsString(), folder.path, pack: pack);
    } on FileSystemException {
      return IconArt.none;
    }
  }

  StreamSubscription<FileSystemEvent>? changes;
  late final StreamController<IconArt> art;
  Future<void> start() async {
    // LarksDroid fills it, and takes a pack's away with the pack.
    try {
      await folder.create(recursive: true);
      if (art.isClosed) return;
      changes = folder.watch().listen(
        (event) async {
          final path = event is FileSystemMoveEvent
              ? event.destination ?? event.path
              : event.path;
          if (path != file.path) return;
          final now = await read();
          if (art.isClosed) return;
          // Pictures are replaced under their names.
          PaintingBinding.instance.imageCache
            ..clear()
            ..clearLiveImages();
          art.add(now);
        },
        onError: (Object _) {},
        onDone: () {
          // The folder is gone: the pack may come back.
          if (!art.isClosed) unawaited(start());
        },
      );
    } on FileSystemException {
      // Without the folder there is nothing to follow.
    }
    final first = await read();
    if (!art.isClosed) art.add(first);
  }

  art = StreamController<IconArt>(
    onListen: start,
    onCancel: () async {
      await changes?.cancel();
      await art.close();
    },
  );
  return art.stream;
}
