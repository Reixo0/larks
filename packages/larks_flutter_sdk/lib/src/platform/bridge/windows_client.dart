import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../models/larks_pet.dart';
import '../../models/larks_window.dart';
import '../../models/larks_window_event.dart';
import '../../models/larks_window_snapshot.dart';
import '../larks_wire.dart' as wire;
import 'context.dart';

final class BridgeWindowsClient {
  BridgeWindowsClient(this._context);

  final BridgeContext _context;
  final _snapshots = StreamController<LarksWindowSnapshot>.broadcast(
    sync: true,
  );
  final _invalidations = StreamController<void>.broadcast(sync: true);
  final Map<int, Completer<LarksWindowSnapshot>> _pendingWindowRequests = {};
  final StreamController<LarksWindowEvent> _windowEvents =
      StreamController<LarksWindowEvent>.broadcast(sync: true);
  final StreamController<int> _windowActivations =
      StreamController<int>.broadcast(sync: true);
  VoidCallback? _onWindowsChanged;
  ValueChanged<LarksWindowSnapshot>? _onWindowSnapshot;
  ValueChanged<int>? _onWindowActivated;
  static const String _windowCloseCompleteChannel =
      'larks/window_close_complete';

  Future<LarksWindowSnapshot> listWindows(List<LarksWindow> fallback) {
    final requestId = _context.platform.nextRequestId();
    final completer = Completer<LarksWindowSnapshot>();
    _pendingWindowRequests[requestId] = completer;

    final bytes = _context.codec.encodeWindowRequest(
      wire.WindowRequestKind.ListWindows,
      requestId: requestId,
    );
    final response = _context.platform.send(
      wire.larksWireToNativeChannel,
      ByteData.sublistView(bytes),
    );
    response?.catchError((Object error) {
      final pending = _pendingWindowRequests.remove(requestId);
      if (pending != null && !pending.isCompleted) {
        pending.completeError(error);
      }
      return null;
    });

    return completer.future.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        _pendingWindowRequests.remove(requestId);
        return LarksWindowSnapshot(sequence: 0, windows: fallback);
      },
    );
  }

  /// Requests a compositor-owned window whose content is built by the
  /// embedded Flutter shell instead of sampled from a client surface.
  bool createLocalWindow({
    required String appId,
    required String title,
    required Rect geometry,
  }) {
    final bytes = _context.codec.encodeCreateLocalWindow(
      appId: appId,
      title: title,
      geometry: geometry,
    );
    if (bytes == null) {
      return false;
    }
    _context.sendWire(bytes);
    return true;
  }

  void closeWindow(LarksWindow window) {
    if (window.windowId <= 0) {
      return;
    }

    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.CloseWindow,
        windowId: window.windowId,
      ),
    );
  }

  /// Sends the system Back action to [window], as Android's navigation bar
  /// does: the compositor taps the Back key at the window's keyboard focus.
  void navigateBack(LarksWindow window) {
    if (window.windowId <= 0) {
      return;
    }

    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.NavigateBack,
        windowId: window.windowId,
      ),
    );
  }

  /// Releases the native last-frame texture retained for a finished close
  /// animation. Native also owns a bounded watchdog, so a lost message cannot
  /// leak a client buffer or Flutter texture.
  bool completeWindowClose(int windowId) {
    if (windowId <= 0) {
      return false;
    }

    final payload = ByteData(8)..setUint64(0, windowId, Endian.little);
    _context.platform
        .send(_windowCloseCompleteChannel, payload)
        ?.catchError((Object _) => null);
    return true;
  }

  void focusWindow(LarksWindow window) {
    if (window.windowId <= 0) {
      return;
    }
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.FocusWindow,
        windowId: window.windowId,
      ),
    );
  }

  /// The pointer is held on [window]'s title bar and drags it from here on:
  /// native takes the press over and moves the window until it is let go.
  void beginWindowMove(LarksWindow window) {
    if (window.windowId <= 0) return;
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.BeginWindowMove,
        windowId: window.windowId,
      ),
    );
  }

  /// The pointer holds [window] by an edge or a corner and resizes it from
  /// here on, as [beginWindowMove] moves it.
  void beginWindowResize(
    LarksWindow window, {
    bool top = false,
    bool bottom = false,
    bool left = false,
    bool right = false,
  }) {
    if (window.windowId <= 0) return;
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.BeginWindowResize,
        windowId: window.windowId,
        flags:
            (top ? 1 : 0) | (bottom ? 2 : 0) | (left ? 4 : 0) | (right ? 8 : 0),
      ),
    );
  }

  void toggleMaximizeWindow(LarksWindow window) {
    if (window.windowId <= 0) return;
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.ToggleMaximizeWindow,
        windowId: window.windowId,
      ),
    );
  }

  void snapWindow(LarksWindow window, {required bool left}) =>
      _arrangeWindow(window, left ? 0 : 1);

  void toggleFullscreenWindow(LarksWindow window) => _arrangeWindow(window, 2);

  void _arrangeWindow(LarksWindow window, int arrangement) {
    if (window.windowId <= 0) return;
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.ArrangeWindow,
        windowId: window.windowId,
        flags: arrangement,
      ),
    );
  }

  void minimizeWindow(LarksWindow window) {
    if (window.windowId <= 0) return;
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.MinimizeWindow,
        windowId: window.windowId,
      ),
    );
  }

  void switchWorkspace({required int monitorId, required int workspaceId}) {
    if (monitorId < 0 || workspaceId < 1 || workspaceId > 9) {
      return;
    }
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.SwitchWorkspace,
        monitorId: monitorId,
        workspaceId: workspaceId,
      ),
    );
  }

  /// Names the hold a pet the user drags takes if let go now, or none.
  /// Native keeps it only if the pet accepts it and the window may hold
  /// pets, and applies the latest one when the drag ends.
  void holdPet(int petId, LarksPetHold? hold) {
    if (_context.codec.encodePetHold(petId, hold) case final bytes?) {
      _context.sendWire(bytes);
    }
  }

  /// Tells native how fast a held pet moves on screen, in logical px/s, so
  /// the pet can feel it. Zero when it stops.
  void carryPet(int petId, Offset velocity) {
    if (_context.codec.encodePetCarried(petId, velocity) case final bytes?) {
      _context.sendWire(bytes);
    }
  }

  void moveWindowToWorkspace(
    LarksWindow window, {
    int? monitorId,
    required int workspaceId,
    bool follow = true,
  }) {
    if (window.windowId <= 0 || workspaceId < 1 || workspaceId > 9) {
      return;
    }
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.MoveWindowToWorkspace,
        windowId: window.windowId,
        monitorId: monitorId ?? -1,
        workspaceId: workspaceId,
        flags: follow ? 1 : 0,
      ),
    );
  }

  /// Moves [window] between the phone and the desk output [monitorId]. Native
  /// ignores the request unless the mobile shell shares the session with a
  /// desk, and when the window is already on that side.
  void moveWindowToOutput(LarksWindow window, {required int monitorId}) {
    if (window.windowId <= 0 || monitorId < 0) {
      return;
    }
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.MoveWindowToOutput,
        windowId: window.windowId,
        monitorId: monitorId,
      ),
    );
  }

  void configureWindow(
    LarksWindow window,
    Rect contentRect, {
    bool exact = false,
  }) {
    if (window.windowId <= 0 ||
        contentRect.width < 1.0 ||
        contentRect.height < 1.0) {
      return;
    }
    final geometry = Rect.fromLTWH(
      contentRect.left.round().clamp(0, 16384).toDouble(),
      contentRect.top.round().clamp(0, 16384).toDouble(),
      contentRect.width.round().clamp(64, 16384).toDouble(),
      contentRect.height.round().clamp(64, 16384).toDouble(),
    );
    _context.sendWire(
      _context.codec.encodeWindowRequest(
        wire.WindowRequestKind.ConfigureWindow,
        windowId: window.windowId,
        geometry: geometry,
        flags: exact ? 1 : 0,
      ),
    );
  }

  Stream<LarksWindowEvent> get windowEvents => _windowEvents.stream;

  /// Every native activation, including reactivating the already-focused app.
  Stream<int> get windowActivations => _windowActivations.stream;

  /// Assigns optional window callbacks; transport reception is already active.
  /// Prefer the independent window streams for provider-owned subscriptions.
  void setWindowCallbacks({
    required VoidCallback onWindowsChanged,
    ValueChanged<LarksWindowSnapshot>? onWindowSnapshot,
    required ValueChanged<int> onWindowActivated,
  }) {
    _onWindowsChanged = onWindowsChanged;
    _onWindowSnapshot = onWindowSnapshot;
    _onWindowActivated = onWindowActivated;
  }

  void handleEvent(wire.WindowEvent event) {
    if (event.kind == wire.WindowEventKind.WindowsChanged) {
      _onWindowsChanged?.call();
      if (!_invalidations.isClosed) _invalidations.add(null);
      return;
    }
    if (event.windowId <= 0) {
      return;
    }
    if (event.kind == wire.WindowEventKind.Activated) {
      _onWindowActivated?.call(event.windowId);
      if (!_windowActivations.isClosed) _windowActivations.add(event.windowId);
      return;
    }
    if (event.kind == wire.WindowEventKind.Action && !_windowEvents.isClosed) {
      final action = switch (event.action) {
        wire.WindowActionKind.Minimize => LarksWindowAction.minimize,
        wire.WindowActionKind.Maximize => LarksWindowAction.maximize,
        wire.WindowActionKind.Fullscreen => LarksWindowAction.fullscreen,
        wire.WindowActionKind.Restore => LarksWindowAction.restore,
        wire.WindowActionKind.ToggleMaximize =>
          LarksWindowAction.toggleMaximize,
        wire.WindowActionKind.ToggleFullscreen =>
          LarksWindowAction.toggleFullscreen,
        wire.WindowActionKind.SnapPreviewLeft =>
          LarksWindowAction.snapPreviewLeft,
        wire.WindowActionKind.SnapPreviewRight =>
          LarksWindowAction.snapPreviewRight,
        wire.WindowActionKind.SnapPreviewMaximize =>
          LarksWindowAction.snapPreviewMaximize,
        wire.WindowActionKind.SnapPreviewEnd =>
          LarksWindowAction.snapPreviewEnd,
      };
      _windowEvents.add(
        LarksWindowActionEvent(windowId: event.windowId, action: action),
      );
    }
  }

  void completeSnapshot(
    int sequence,
    int requestId,
    wire.WindowSnapshot snapshot,
  ) {
    final windows = _context.codec.decodeWindows(snapshot, sequence: sequence);
    if (windows == null) {
      return;
    }
    final completer = _pendingWindowRequests.remove(requestId);
    final update = LarksWindowSnapshot(sequence: sequence, windows: windows);
    if (completer != null && !completer.isCompleted) {
      completer.complete(update);
    } else if (requestId == 0) {
      // Native publishes this snapshot before marking the corresponding
      // external-texture frame. Keep this synchronous so metadata and EGLImage
      // advance as one ordered transaction.
      _onWindowSnapshot?.call(update);
      if (!_snapshots.isClosed) _snapshots.add(update);
    }
  }

  bool get eventsClosed => _windowEvents.isClosed;
  Stream<LarksWindowSnapshot> get windowSnapshots => _snapshots.stream;
  Stream<void> get windowsChanged => _invalidations.stream;
  void publishPlacement(LarksWindowEvent event) {
    if (!_windowEvents.isClosed) _windowEvents.add(event);
  }

  void reject(int requestId, String? error) {
    final pending = _pendingWindowRequests.remove(requestId);
    if (pending != null && !pending.isCompleted) {
      pending.completeError(StateError(error ?? 'Larks window request failed'));
    }
  }

  void dispose() {
    for (final pending in _pendingWindowRequests.values) {
      if (!pending.isCompleted) {
        pending.completeError(StateError('Larks bridge disposed'));
      }
    }
    _pendingWindowRequests.clear();
    _onWindowsChanged = null;
    _onWindowSnapshot = null;
    _onWindowActivated = null;
    unawaited(_windowEvents.close());
    unawaited(_windowActivations.close());
    unawaited(_snapshots.close());
    unawaited(_invalidations.close());
  }
}
