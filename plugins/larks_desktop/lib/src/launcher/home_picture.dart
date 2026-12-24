import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'home_grid_moves.dart';
import 'launcher_profile.dart';

/// Writes what [boundary] shows as [name] in [folder], whole or not at all.
Future<void> writePicture(
  RenderRepaintBoundary boundary,
  double pixelRatio,
  Directory folder,
  String name,
) async {
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  try {
    await _write(image, folder, name);
  } finally {
    image.dispose();
  }
}

Future<void> _write(ui.Image image, Directory folder, String name) async {
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  if (bytes == null) return;
  final part = File('${folder.path}/.$name.part');
  await part.writeAsBytes(bytes.buffer.asUint8List());
  await part.rename('${folder.path}/$name');
}

/// What Settings asks for: a picture under a name of its own, its share of
/// home's size, how far down home it starts, and a grid to show home on
/// instead of its own.
@immutable
class HomePictureRequest {
  const HomePictureRequest({
    required this.name,
    this.scale = 0.55,
    this.from = 0,
    this.grid,
  });

  final String name;
  final double scale;
  final double from;
  final ({int columns, int rows})? grid;

  /// Null for a request that makes no sense.
  static HomePictureRequest? parse(String said) {
    final Object? decoded;
    try {
      decoded = jsonDecode(said);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    final Map<String, Object?> request = decoded;
    final name = request['ask'];
    if (name is! int) return null;
    final columns = request['columns'];
    final rows = request['rows'];
    double number(String key, double low, double high, double otherwise) {
      final value = request[key];
      return value is num ? value.toDouble().clamp(low, high) : otherwise;
    }

    return HomePictureRequest(
      name: 'home-$name.png',
      scale: number('scale', 0.1, 1, 0.55),
      from: number('from', 0, 0.95, 0),
      grid: columns is int && rows is int && columns > 0 && rows > 0
          ? (columns: math.min(columns, 10), rows: math.min(rows, 10))
          : null,
    );
  }
}

/// Draws home for Phone Settings' pages that show it, over the wallpaper as
/// Android's do. Settings asks by writing `request` in
/// `$XDG_RUNTIME_DIR/larks/home-picture`; `home-<ask>.png` answers it. The
/// folder is the user's alone and goes with the session: home can show
/// private things.
class HomePicture {
  HomePicture({required this.moves, required this.clear});

  /// Where home's items would go on another grid.
  final List<HomeMove>? Function(int columns, int rows) moves;

  /// Settings' Clear home screen, asked for by a file named `clear`.
  final void Function() clear;

  /// Around what the picture shows.
  final GlobalKey boundary = GlobalKey(debugLabel: 'Home picture');

  StreamSubscription<FileSystemEvent>? _requests;
  bool _drawing = false;
  bool _again = false;

  /// Writing a request says so more than once.
  String? _answered;
  bool _disposed = false;

  Future<void> start() async {
    final runtime = Platform.environment['XDG_RUNTIME_DIR'];
    if (runtime == null || runtime.isEmpty) return;
    final folder = Directory('$runtime/larks/home-picture');
    try {
      await folder.create(recursive: true);
      if (_disposed) return;
      // One left from before this shell is not for now.
      await _takeClear(folder);
      if (_disposed) return;
      _requests = folder
          .watch(events: FileSystemEvent.create | FileSystemEvent.modify)
          .listen((event) {
            if (event.path.endsWith('/request')) {
              unawaited(_answer(folder));
            } else if (event.path.endsWith('/clear')) {
              unawaited(_clear(folder));
            }
          }, onError: (Object _) {});
    } on FileSystemException {
      // The page then shows the wallpaper alone.
    }
  }

  /// Whether a request to clear home was there; it is gone now.
  Future<bool> _takeClear(Directory folder) async {
    try {
      await File('${folder.path}/clear').delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _clear(Directory folder) async {
    if (await _takeClear(folder) && !_disposed) clear();
  }

  /// Draws what the request says now, and once more if it changed meanwhile.
  Future<void> _answer(Directory folder) async {
    if (_drawing) {
      _again = true;
      return;
    }
    _drawing = true;
    try {
      do {
        _again = false;
        final request = HomePictureRequest.parse(
          await File('${folder.path}/request').readAsString(),
        );
        if (request == null || request.name == _answered || _disposed) continue;
        _answered = request.name;
        await _draw(folder, request);
      } while (_again && !_disposed);
    } on Object {
      // Not drawn yet since the shell started, or no room for the file.
    } finally {
      _drawing = false;
    }
  }

  Future<void> _draw(Directory folder, HomePictureRequest request) async {
    final context = boundary.currentContext;
    final home = context?.findRenderObject();
    if (context == null || home is! RenderRepaintBoundary || !home.hasSize) {
      return;
    }
    final ratio = View.of(context).devicePixelRatio * request.scale;
    final size = home.size;
    // Covered by an app, home is laid out but no longer painted: a setting
    // changed since then would not show.
    if (!TickerMode.valuesOf(context).enabled) {
      PaintingContext.repaintCompositedChild(home);
    }
    final grid = request.grid;
    final moved = grid == null ? null : moves(grid.columns, grid.rows);
    var image = await home.toImage(pixelRatio: ratio);
    try {
      if (moved != null || request.from > 0) {
        final drawn = _arrange(image, size, ratio, request.from, moved);
        image.dispose();
        image = drawn;
      }
      await _write(image, folder, request.name);
    } finally {
      image.dispose();
    }
  }

  /// [home]'s picture from [from] down, its items where [moved] puts them.
  ui.Image _arrange(
    ui.Image home,
    Size size,
    double ratio,
    double from,
    List<HomeMove>? moved,
  ) {
    final start = (size.height * from * ratio).floorToDouble();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..translate(0, -start);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    Rect pixels(Rect rect) => Rect.fromLTRB(
      rect.left * ratio,
      rect.top * ratio,
      rect.right * ratio,
      rect.bottom * ratio,
    );
    if (moved == null) {
      canvas.drawImage(home, Offset.zero, paint);
    } else {
      final screen = LauncherProfile.current.showDock
          ? PhoneHomeMetrics(size, profile: LauncherProfile.current).dockTop
          : size.height;
      final dock = Rect.fromLTRB(0, screen, size.width, size.height);
      canvas.drawImageRect(home, pixels(dock), pixels(dock), paint);
      for (final move in moved) {
        canvas.drawImageRect(home, pixels(move.from), pixels(move.to), paint);
      }
    }
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(home.width, home.height - start.toInt());
    } finally {
      picture.dispose();
    }
  }

  void dispose() {
    _disposed = true;
    unawaited(_requests?.cancel());
  }
}
