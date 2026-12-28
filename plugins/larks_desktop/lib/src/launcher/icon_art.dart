import 'dart:convert';
import 'dart:io';

/// How to draw an app's icon.
enum IconKind {
  /// An uncut square, to be shaped.
  whole,

  /// Artwork on a white disc that fills the image: Larks's own apps'.
  disc,

  /// Android's, already cut to the system's shape.
  cut,

  /// The app's own, with its own outline.
  own,

  /// An icon pack's, with its own outline.
  packed,
}

/// The pictures of one folder of LarksDroid's icon art, or of a Linux icon
/// theme, by icon name.
class IconArt {
  const IconArt(this.icons);

  static const none = IconArt({});

  /// LarksDroid's `art.json` in [folder]; [pack] tells an icon pack's icons
  /// from the apps' own.
  factory IconArt.parse(String text, String folder, {required bool pack}) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return none;
    }
    final listed = json is Map ? json['icons'] : null;
    if (listed is! Map) return none;
    final icons = <String, IconPicture>{};
    for (final MapEntry(key: id, :value) in listed.entries) {
      if (id is! String || value is! Map) continue;
      final name = 'larksdroid-$id';
      final kind = switch (value['kind']) {
        'whole' => IconKind.whole,
        'plain' => IconKind.packed,
        // No uncut icon: the app's is an old one, with its own outline.
        'none' when !pack => IconKind.own,
        _ => null,
      };
      if (kind == null) continue;
      icons[name] = (
        path: kind == IconKind.own ? null : '$folder/$name.png',
        kind: kind,
        version: value['key'],
      );
    }
    return IconArt(icons);
  }

  final Map<String, IconPicture> icons;
}

/// Null [path]: the one the app names itself. [version] changes with the
/// picture in that file.
typedef IconPicture = ({String? path, IconKind kind, Object? version});

/// The best picture for each app in the Linux icon theme at [theme]: a
/// drawing, else the largest. Themes keep their folders by size then kind
/// (`48x48/apps`) or by kind then size (`apps/48`).
Map<String, String> themeIcons(Directory theme) {
  final best = <String, (int, String)>{};
  List<Directory> folders(Directory of) {
    try {
      return of.listSync().whereType<Directory>().toList();
    } on FileSystemException {
      return const [];
    }
  }

  int? size(String name) => switch (name) {
    'scalable' => 512,
    _ when name.contains('@') => null,
    _ => int.tryParse(name.split('x').first),
  };
  String last(Directory folder) =>
      folder.path.substring(folder.path.lastIndexOf('/') + 1);
  for (final outer in folders(theme)) {
    for (final inner in folders(outer)) {
      final (a, b) = (last(outer), last(inner));
      final pixels = b == 'apps'
          ? size(a)
          : a == 'apps'
          ? size(b)
          : null;
      if (pixels == null) continue;
      final List<FileSystemEntity> files;
      try {
        files = inner.listSync();
      } on FileSystemException {
        continue;
      }
      for (final file in files) {
        final name = file.path.substring(file.path.lastIndexOf('/') + 1);
        final dot = name.lastIndexOf('.');
        if (dot <= 0) continue;
        final extension = name.substring(dot);
        if (extension != '.svg' && extension != '.png') continue;
        final icon = name.substring(0, dot);
        final had = best[icon];
        if (had == null || pixels > had.$1) best[icon] = (pixels, file.path);
      }
    }
  }
  return best.map((name, found) => MapEntry(name, found.$2));
}
