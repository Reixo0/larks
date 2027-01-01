import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../launcher/launcher_providers.dart';
import '../../launcher/runtime_paths.dart';
import '../../state/notifier_lifecycle.dart';
import '../providers/local_wallpaper_provider.dart';
import '../wallpaper.dart';
import 'wallpaper_depth.dart';

/// The wallpapers there are to choose from: Larks's own and those in the
/// wallpaper folder, by name.
final localWallpapersProvider = Provider<LocalWallpapers>((ref) {
  final paths = ref.watch(runtimePathsProvider);
  return LocalWallpapers(directory: Directory(paths.wallpaperDirectory));
});

final wallpaperStoreProvider = Provider<WallpaperStore>((ref) {
  return WallpaperStore(ref.watch(runtimePathsProvider));
});

/// A persisted assignment resolved before the production widget tree mounts.
///
/// Tests and embedders which do not preload it retain the asynchronous restore
/// path. The stock shell overrides this so neither its scene nor its accent
/// extractor can observe the default wallpaper before a saved custom one.
final initialWallpaperAssignmentProvider = Provider<WallpaperAssignment?>(
  (ref) => null,
);

final wallpaperControllerProvider =
    NotifierProvider<WallpaperController, WallpaperExperienceState>(
      WallpaperController.new,
    );

@immutable
class WallpaperExperienceState {
  const WallpaperExperienceState({
    required this.assignment,
    this.outgoingAssignment,
    this.transitionTarget = const WallpaperTarget.all(),
    this.revealOriginFraction = const Offset(0.5, 0.5),
    this.transitionId = 0,
  });

  final WallpaperAssignment assignment;

  /// What showed before, until the new one has covered it.
  final WallpaperAssignment? outgoingAssignment;
  final WallpaperTarget transitionTarget;
  final Offset revealOriginFraction;
  final int transitionId;

  WallpaperResource? get outgoing =>
      outgoingAssignment?.forTarget(transitionTarget);

  WallpaperExperienceState copyWith({
    WallpaperAssignment? assignment,
    bool clearOutgoing = false,
  }) => WallpaperExperienceState(
    assignment: assignment ?? this.assignment,
    outgoingAssignment: clearOutgoing ? null : outgoingAssignment,
    transitionTarget: transitionTarget,
    revealOriginFraction: revealOriginFraction,
    transitionId: transitionId,
  );
}

class WallpaperController extends Notifier<WallpaperExperienceState>
    with NotifierLifecycle<WallpaperExperienceState> {
  @override
  WallpaperExperienceState build() {
    _store = ref.watch(wallpaperStoreProvider);
    _storeEventTimer?.cancel();
    unawaited(_storeSubscription?.cancel());
    _storeEventTimer = null;
    _storeSubscription = null;
    _assignmentGeneration = 0;
    _buildGeneration = beginBuildGeneration();
    final initialAssignment = ref.watch(initialWallpaperAssignmentProvider);
    final generation = _buildGeneration;
    ref.onDispose(() {
      _storeEventTimer?.cancel();
      _storeEventTimer = null;
      unawaited(_storeSubscription?.cancel());
      _storeSubscription = null;
    });
    scheduleMicrotask(() {
      if (isBuildGenerationActive(generation)) {
        if (initialAssignment == null) {
          unawaited(_restore(generation));
        }
        unawaited(_watchStore(generation));
      }
    });
    return WallpaperExperienceState(
      assignment: initialAssignment ?? WallpaperAssignment.initial(),
    );
  }

  late WallpaperStore _store;
  late int _buildGeneration;
  Timer? _storeEventTimer;
  StreamSubscription<FileSystemEvent>? _storeSubscription;
  int _assignmentGeneration = 0;

  /// Shows `resource` on every screen, the new one growing from the middle.
  void set(WallpaperResource resource) {
    const target = WallpaperTarget.all();
    final assignment = state.assignment.apply(target, resource);
    if (assignment == state.assignment) {
      return;
    }
    _assignmentGeneration += 1;
    state = WallpaperExperienceState(
      assignment: assignment,
      outgoingAssignment: state.assignment,
      transitionTarget: target,
      transitionId: state.transitionId + 1,
    );
    unawaited(_store.write(assignment));
    ref.read(wallpaperDepthProvider.notifier).wallpaperPicked();
  }

  void completeTransition(int transitionId) {
    if (transitionId != state.transitionId || state.outgoing == null) {
      return;
    }
    state = state.copyWith(clearOutgoing: true);
  }

  Future<void> _restore(int buildGeneration) async {
    final assignmentGeneration = _assignmentGeneration;
    final restored = await _store.read();
    if (!isBuildGenerationActive(buildGeneration) ||
        assignmentGeneration != _assignmentGeneration ||
        restored == null ||
        restored == state.assignment) {
      return;
    }
    state = state.copyWith(assignment: restored);
  }

  Future<void> _watchStore(int buildGeneration) async {
    try {
      final events = await _store.watch();
      if (!isBuildGenerationActive(buildGeneration)) {
        return;
      }
      _storeSubscription = events.listen((_) {
        if (!isBuildGenerationActive(buildGeneration)) {
          return;
        }
        _storeEventTimer?.cancel();
        _storeEventTimer = Timer(const Duration(milliseconds: 24), () {
          if (isBuildGenerationActive(buildGeneration)) {
            unawaited(_restore(buildGeneration));
          }
        });
      });
    } on FileSystemException {
      // The wallpaper remains usable if this filesystem cannot be watched.
    }
  }
}

class WallpaperStore {
  WallpaperStore(this._paths);

  final RuntimePaths _paths;
  Future<void> _writeQueue = Future<void>.value();

  Future<WallpaperAssignment?> read() async {
    try {
      final file = await _paths.wallpaperStateFile();
      if (!await file.exists()) {
        return null;
      }
      final value = (await file.readAsString()).trim();
      if (value.isEmpty) {
        return null;
      }
      if (!value.startsWith('{')) {
        final legacy = WallpaperResource.fromPersistenceValue(value);
        return await _validResource(legacy)
            ? WallpaperAssignment(all: legacy!)
            : null;
      }
      final decoded = jsonDecode(value);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final parsedAll = WallpaperResource.fromPersistenceValue(
        decoded['all'] is String ? decoded['all'] as String : '',
      );
      final all = await _validResource(parsedAll)
          ? parsedAll!
          : WallpaperResource.defaultWallpaper;
      final legacyAlignment = WallpaperSpanAlignment(
        horizontal: _horizontalAlignment(decoded['horizontalAlignment']),
        vertical: _verticalAlignment(decoded['verticalAlignment']),
      );
      final alignment = WallpaperSpanAlignment.precise(
        x: _alignmentPosition(decoded['alignmentX']) ?? legacyAlignment.x,
        y: _alignmentPosition(decoded['alignmentY']) ?? legacyAlignment.y,
      );
      final allDarkness = _darkness(decoded['darkness']) ?? 0.0;
      final overrides = <String, WallpaperResource>{};
      final rawOverrides = decoded['outputs'];
      if (rawOverrides is Map) {
        for (final entry in rawOverrides.entries) {
          final name = entry.key;
          final value = entry.value;
          if (name is! String || name.isEmpty || value is! String) {
            continue;
          }
          final resource = WallpaperResource.fromPersistenceValue(value);
          if (await _validResource(resource) && resource != all) {
            overrides[name] = resource!;
          }
        }
      }
      final darknessOverrides = <String, double>{};
      final rawDarknessOverrides = decoded['outputDarkness'];
      if (rawDarknessOverrides is Map) {
        for (final entry in rawDarknessOverrides.entries) {
          final name = entry.key;
          final darkness = _darkness(entry.value);
          if (name is! String ||
              name.isEmpty ||
              darkness == null ||
              darkness == allDarkness) {
            continue;
          }
          darknessOverrides[name] = darkness;
        }
      }
      final alignmentOverrides = <String, WallpaperSpanAlignment>{};
      final rawAlignmentOverrides = decoded['outputAlignments'];
      if (rawAlignmentOverrides is Map) {
        for (final entry in rawAlignmentOverrides.entries) {
          final name = entry.key;
          final value = entry.value;
          if (name is! String || name.isEmpty || value is! Map) {
            continue;
          }
          final x = _alignmentPosition(value['x']);
          final y = _alignmentPosition(value['y']);
          if (x == null || y == null) {
            continue;
          }
          alignmentOverrides[name] = WallpaperSpanAlignment.precise(x: x, y: y);
        }
      }
      final zoomOverrides = <String, double>{};
      final rawZoomOverrides = decoded['outputZooms'];
      if (rawZoomOverrides is Map) {
        for (final entry in rawZoomOverrides.entries) {
          final name = entry.key;
          final zoom = _zoom(entry.value);
          if (name is String && name.isNotEmpty && zoom != null) {
            zoomOverrides[name] = zoom;
          }
        }
      }
      WallpaperLockScreen? lock;
      final rawLock = decoded['lock'];
      if (rawLock is Map) {
        final resource = WallpaperResource.fromPersistenceValue(
          rawLock['resource'] is String ? rawLock['resource'] as String : '',
        );
        if (await _validResource(resource)) {
          lock = WallpaperLockScreen(
            resource: resource!,
            alignment: WallpaperSpanAlignment.precise(
              x: _alignmentPosition(rawLock['alignmentX']) ?? 0.0,
              y: _alignmentPosition(rawLock['alignmentY']) ?? 0.0,
            ),
            zoom: _zoom(rawLock['zoom']) ?? 1.0,
          );
        }
      }
      return WallpaperAssignment(
        all: all,
        lock: lock,
        spanAlignment: alignment,
        zoom: _zoom(decoded['zoom']) ?? 1.0,
        allDarkness: allDarkness,
        outputOverrides: overrides,
        outputAlignmentOverrides: alignmentOverrides,
        outputDarknessOverrides: darknessOverrides,
        outputZoomOverrides: zoomOverrides,
      );
    } on FileSystemException catch (_) {
      return null;
    } on FormatException catch (_) {
      return null;
    }
  }

  Future<Stream<FileSystemEvent>> watch() async {
    final file = await _paths.wallpaperStateFile();
    final watchedPath = file.absolute.path;
    final temporaryPath = '$watchedPath.tmp';
    return file.parent
        .watch(
          events:
              FileSystemEvent.create |
              FileSystemEvent.modify |
              FileSystemEvent.move,
        )
        .where((event) {
          final eventPath = File(event.path).absolute.path;
          if (eventPath == watchedPath || eventPath == temporaryPath) {
            return true;
          }
          return event is FileSystemMoveEvent &&
              event.destination != null &&
              File(event.destination!).absolute.path == watchedPath;
        });
  }

  Future<void> write(WallpaperAssignment assignment) async {
    final write = _writeQueue.then((_) => _write(assignment));
    _writeQueue = write;
    await write;
  }

  Future<void> _write(WallpaperAssignment assignment) async {
    try {
      final file = await _paths.wallpaperStateFile();
      final temporary = File('${file.path}.tmp');
      final payload = jsonEncode(<String, Object>{
        'version': 5,
        'all': assignment.all.persistenceValue,
        'horizontalAlignment': assignment.spanAlignment.horizontal.name,
        'verticalAlignment': assignment.spanAlignment.vertical.name,
        'alignmentX': assignment.spanAlignment.x,
        'alignmentY': assignment.spanAlignment.y,
        'zoom': assignment.zoom,
        'darkness': assignment.allDarkness,
        'outputs': <String, String>{
          for (final entry in assignment.outputOverrides.entries)
            entry.key: entry.value.persistenceValue,
        },
        'outputAlignments': <String, Map<String, double>>{
          for (final entry in assignment.outputAlignmentOverrides.entries)
            entry.key: <String, double>{'x': entry.value.x, 'y': entry.value.y},
        },
        'outputDarkness': assignment.outputDarknessOverrides,
        'outputZooms': assignment.outputZoomOverrides,
        if (assignment.lock case final lock?)
          'lock': <String, Object>{
            'resource': lock.resource.persistenceValue,
            'alignmentX': lock.alignment.x,
            'alignmentY': lock.alignment.y,
            'zoom': lock.zoom,
          },
      });
      await temporary.writeAsString('$payload\n', flush: true);
      await temporary.rename(file.path);
    } on FileSystemException {
      // Persistence is best-effort; the committed wallpaper remains visible.
    }
  }

  Future<bool> _validResource(WallpaperResource? resource) async {
    if (resource == null) {
      return false;
    }
    if (resource.kind == WallpaperResourceKind.asset) {
      return true;
    }
    return File(resource.path).exists();
  }

  WallpaperHorizontalAlignment _horizontalAlignment(Object? value) {
    for (final alignment in WallpaperHorizontalAlignment.values) {
      if (alignment.name == value) {
        return alignment;
      }
    }
    return WallpaperHorizontalAlignment.center;
  }

  WallpaperVerticalAlignment _verticalAlignment(Object? value) {
    for (final alignment in WallpaperVerticalAlignment.values) {
      if (alignment.name == value) {
        return alignment;
      }
    }
    return WallpaperVerticalAlignment.center;
  }

  double? _darkness(Object? value) {
    if (value is! num) {
      return null;
    }
    final darkness = value.toDouble();
    if (!darkness.isFinite) {
      return null;
    }
    return darkness.clamp(0.0, 1.0).toDouble();
  }

  double? _zoom(Object? value) {
    if (value is! num) {
      return null;
    }
    final zoom = value.toDouble();
    if (!zoom.isFinite) {
      return null;
    }
    return zoom.clamp(1.0, WallpaperAssignment.maxZoom).toDouble();
  }

  double? _alignmentPosition(Object? value) {
    if (value is! num) {
      return null;
    }
    final position = value.toDouble();
    if (!position.isFinite) {
      return null;
    }
    return position.clamp(-1.0, 1.0).toDouble();
  }
}
