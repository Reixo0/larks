import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Writes what [boundary] shows as [name] in [folder], whole or not at all.
Future<void> writePicture(
  RenderRepaintBoundary boundary,
  double pixelRatio,
  Directory folder,
  String name,
) async {
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final ByteData? bytes;
  try {
    bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  } finally {
    image.dispose();
  }
  if (bytes == null) return;
  final part = File('${folder.path}/.$name.part');
  await part.writeAsBytes(bytes.buffer.asUint8List());
  await part.rename('${folder.path}/$name');
}

/// Draws home for Phone Settings' Colours page, which shows it over the
/// wallpaper as Android's does. Settings asks by writing `request` in
/// `$XDG_RUNTIME_DIR/larks/home-picture`; `home.png` answers it. The folder is
/// the user's alone and goes with the session: home can show private things.
class HomePicture {
  /// Around what the picture shows. Home stays drawn here, as it last was,
  /// while an app covers it.
  final GlobalKey boundary = GlobalKey(debugLabel: 'Home picture');

  /// The picture's share of home's size: the page shows it little over half
  /// as wide as the screen.
  static const double _scale = 0.55;

  StreamSubscription<FileSystemEvent>? _requests;
  bool _drawing = false;
  bool _disposed = false;

  Future<void> start() async {
    final runtime = Platform.environment['XDG_RUNTIME_DIR'];
    if (runtime == null || runtime.isEmpty) return;
    final folder = Directory('$runtime/larks/home-picture');
    try {
      await folder.create(recursive: true);
      if (_disposed) return;
      _requests = folder
          .watch(events: FileSystemEvent.create | FileSystemEvent.modify)
          .where((event) => event.path.endsWith('/request'))
          .listen((_) => unawaited(_draw(folder)), onError: (Object _) {});
    } on FileSystemException {
      // The page then shows the wallpaper alone.
    }
  }

  Future<void> _draw(Directory folder) async {
    if (_drawing || _disposed) return;
    final context = boundary.currentContext;
    final home = context?.findRenderObject();
    if (context == null || home is! RenderRepaintBoundary || !home.hasSize) {
      return;
    }
    _drawing = true;
    try {
      await writePicture(
        home,
        View.of(context).devicePixelRatio * _scale,
        folder,
        'home.png',
      );
    } on Object {
      // Not drawn yet since the shell started, or no room for the file.
    } finally {
      _drawing = false;
    }
  }

  void dispose() {
    _disposed = true;
    unawaited(_requests?.cancel());
  }
}
