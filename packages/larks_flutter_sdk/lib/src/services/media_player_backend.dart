import 'dart:async';

import 'package:dbus/dbus.dart';

import '../models/mpris_playback.dart';
import 'mpris_dismissals.dart';
import 'mpris_playback_protocol.dart';
import 'mpris_read_reconciliation.dart';

class MediaPlayerService {
  factory MediaPlayerService({
    DBusClient? client,
    DBusRemoteObject Function(String serviceName)? playerFactory,
    DateTime Function()? now,
  }) {
    final bus = client ?? DBusClient.session();
    return MediaPlayerService._(
      bus,
      playerFactory ??
          (name) => DBusRemoteObject(
            bus,
            name: name,
            path: DBusObjectPath(_objectPath),
          ),
      now ?? DateTime.now,
    );
  }

  MediaPlayerService._(this._client, this._createPlayer, this._now);

  static const String _servicePrefix = 'org.mpris.MediaPlayer2.';
  static const String _objectPath = '/org/mpris/MediaPlayer2';
  static const String _rootInterface = 'org.mpris.MediaPlayer2';
  static const String _playerInterface = 'org.mpris.MediaPlayer2.Player';
  static const Duration _readTimeout = Duration(seconds: 2);
  static const Duration _methodTimeout = Duration(seconds: 4);
  static const Duration _recoveryInterval = Duration(minutes: 1);
  static const Duration _signalCoalesce = Duration(milliseconds: 45);
  static const Duration _unavailableGrace = Duration(seconds: 2);
  static const int _maxPlayers = 16;

  final DBusClient _client;
  final DBusRemoteObject Function(String serviceName) _createPlayer;
  final DateTime Function() _now;
  final StreamController<MprisPlaybackState> _snapshots =
      StreamController<MprisPlaybackState>.broadcast(sync: true);

  StreamSubscription<DBusNameOwnerChangedEvent>? _ownerSubscription;
  StreamSubscription<DBusPropertiesChangedSignal>? _propertiesSubscription;
  StreamSubscription<DBusSignal>? _seekedSubscription;
  Timer? _refreshTimer;
  Timer? _signalTimer;
  Timer? _unavailableTimer;
  DBusRemoteObject? _activeObject;
  MprisPlaybackState _current = MprisPlaybackState.unavailable();
  bool _started = false;
  bool _disposed = false;
  Completer<void>? _refreshCompletion;
  bool _refreshAgain = false;
  bool _unavailableGraceElapsed = false;
  MprisReadReconciliation? _activeRead;
  final _dismissals = MprisDismissals();

  /// Tells when a dismissed player plays again.
  final _dismissedWatches = <String, StreamSubscription<void>>{};

  Stream<MprisPlaybackState> get snapshots => _snapshots.stream;

  MprisPlaybackState get current => _current;

  Future<void> start() {
    if (_disposed) return Future<void>.value();
    if (_started) return _refreshCompletion?.future ?? Future<void>.value();
    _started = true;
    _ownerSubscription = _client.nameOwnerChanged
        .where((event) => event.name.startsWith(_servicePrefix))
        .listen((_) => _scheduleRefresh(immediate: true));
    _refreshTimer = Timer.periodic(
      _recoveryInterval,
      (_) => _scheduleRefresh(immediate: true),
    );
    return refresh();
  }

  Future<void> refresh() {
    if (_disposed) return Future<void>.value();
    _signalTimer?.cancel();
    _signalTimer = null;
    _refreshAgain = true;
    if (_refreshCompletion case final completion?) return completion.future;
    final completion = _refreshCompletion = Completer<void>();
    unawaited(_refreshPlayers(completion));
    return completion.future;
  }

  Future<void> _refreshPlayers(Completer<void> completion) async {
    try {
      while (_refreshAgain && !_disposed) {
        _refreshAgain = false;
        try {
          final names = (await _listPlayerNames()).toList();
          if (_disposed) break;
          _dismissals.keep(names.toSet());
          final reads = await Future.wait(names.map(_readPlayer));
          if (_disposed) break;
          // Only the winner is needed. Keep the existing status/name ordering
          // without allocating and sorting a second candidate list.
          _MprisCandidate? candidate;
          for (final read in reads) {
            if (read == null) continue;
            final state = read.resolve();
            if (state == null ||
                _dismissals.hides(
                  state.serviceName,
                  _now(),
                  playing: state.playing,
                )) {
              continue;
            }
            final next = _MprisCandidate(object: read.object, state: state);
            if (candidate == null || _compareCandidates(next, candidate) < 0) {
              candidate = next;
            }
          }
          _dropOldWatches();
          if (candidate == null || !candidate.state.available) {
            await _handleUnavailable();
          } else {
            _cancelUnavailableGrace();
            // Avoid yielding between reconciliation and publication when the
            // subscription already belongs to this player.
            if (_activeObject?.name != candidate.object.name) {
              await _selectPlayer(candidate.object);
            }
            _emit(candidate.state);
          }
        } on Object {
          if (!_disposed) await _handleUnavailable();
        } finally {
          _activeRead = null;
        }
      }
      completion.complete();
    } on Object catch (error, stackTrace) {
      completion.completeError(error, stackTrace);
    } finally {
      _refreshCompletion = null;
    }
  }

  Future<void> play() => _invoke('Play', _current.canPlay);

  Future<void> pause() => _invoke('Pause', _current.canPause);

  /// Jumps to [position] in the current track (MPRIS `SetPosition`).
  Future<void> seekTo(Duration position) async {
    final object = _activeObject;
    final current = _current;
    if (object == null || !current.canSeek || _disposed) return;
    if (current.trackId.isEmpty || !current.trackId.startsWith('/')) return;
    final target = position < Duration.zero
        ? Duration.zero
        : current.length > Duration.zero && position > current.length
        ? current.length
        : position;
    // Show the new position at once; the player's Seeked confirms it.
    _emit(current.copyWith(position: target, observedAt: _now()));
    try {
      await object
          .callMethod(_playerInterface, 'SetPosition', <DBusValue>[
            DBusObjectPath(current.trackId),
            DBusInt64(target.inMicroseconds),
          ], replySignature: DBusSignature(''))
          .timeout(_methodTimeout);
    } on Object {
      // The player can disappear between the drag and its release.
    }
  }

  /// Ends playback and puts the player out of sight until it plays again:
  /// some go away on `Stop`, others only pause.
  Future<void> dismiss() async {
    final object = _activeObject;
    final playback = _current;
    if (object == null || !playback.available || _disposed) return;
    final name = object.name;
    _dismissals.close(name, _now());
    await _dismissedWatches.remove(name)?.cancel();
    _dismissedWatches[name] = _createPlayer(name).propertiesChanged
        .where((signal) => signal.propertiesInterface == _playerInterface)
        .listen((_) => _scheduleRefresh(), onError: (_) {});
    _cancelUnavailableGrace();
    await _selectPlayer(null);
    _emit(MprisPlaybackState.unavailable());
    await _call(object, 'Stop');
    if (playback.playing) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (_disposed) return;
      if (await _isPlaying(object)) await _call(object, 'Pause');
    }
    _scheduleRefresh();
  }

  Future<bool> _isPlaying(DBusRemoteObject object) async {
    try {
      final status = await object
          .getProperty(_playerInterface, 'PlaybackStatus')
          .timeout(_readTimeout);
      return status == const DBusString('Playing');
    } on Object {
      return false;
    }
  }

  void _dropOldWatches() {
    final names = _dismissals.names.toSet();
    _dismissedWatches.removeWhere((name, watch) {
      if (names.contains(name)) return false;
      unawaited(watch.cancel());
      return true;
    });
  }

  Future<void> setShuffle(bool shuffle) => _set(
    'Shuffle',
    DBusBoolean(shuffle),
    supported: _current.shuffle != null,
  );

  /// `None`, `Track` or `Playlist`.
  Future<void> setLoopStatus(String loop) => _set(
    'LoopStatus',
    DBusString(loop),
    supported: _current.loopStatus != null,
  );

  Future<void> _set(
    String property,
    DBusValue value, {
    required bool supported,
  }) async {
    final object = _activeObject;
    if (object == null || !supported || _disposed) return;
    try {
      await object
          .setProperty(_playerInterface, property, value)
          .timeout(_methodTimeout);
    } on Object {
      // The player can disappear, or not let this be changed.
    }
  }

  /// Presses one of the player's own buttons ([MprisCustomAction.id]).
  Future<void> invokeAction(String id) async {
    final object = _activeObject;
    if (object == null ||
        _disposed ||
        !_current.actions.any((action) => action.id == id)) {
      return;
    }
    try {
      await object
          .callMethod(mprisActionsInterface, 'Invoke', <DBusValue>[
            DBusString(id),
          ], replySignature: DBusSignature(''))
          .timeout(_methodTimeout);
    } on Object {
      // The player can disappear between hover and click.
    }
  }

  /// Plays a gone Android app's media again (Android's resume player).
  Future<void> resume(String androidPackage) async {
    if (_disposed || androidPackage.isEmpty) return;
    try {
      await DBusRemoteObject(
            _client,
            name: 'org.larksdroid.MediaResume',
            path: DBusObjectPath('/org/larksdroid/MediaResume'),
          )
          .callMethod('org.larksdroid.MediaResume', 'Resume', <DBusValue>[
            DBusString(androidPackage),
          ], replySignature: DBusSignature(''))
          .timeout(_methodTimeout);
    } on Object {
      // LarksDroid is not running.
    }
  }

  Future<void> previous() => _invoke('Previous', _current.canGoPrevious);

  Future<void> next() => _invoke('Next', _current.canGoNext);

  Future<void> playPause() => _invoke(
    'PlayPause',
    _current.playing ? _current.canPause : _current.canPlay,
  );

  Future<void> _invoke(String method, bool supported) async {
    final object = _activeObject;
    if (object == null || !supported || _disposed) {
      return;
    }
    await _call(object, method);
  }

  Future<void> _call(DBusRemoteObject object, String method) async {
    try {
      await object
          .callMethod(
            _playerInterface,
            method,
            const <DBusValue>[],
            replySignature: DBusSignature(''),
          )
          .timeout(_methodTimeout);
    } on Object {
      // The player can disappear between hover and click.
    }
  }

  Future<Iterable<String>> _listPlayerNames() async {
    return (await _client.listNames().timeout(_readTimeout))
        .where((name) => name.startsWith(_servicePrefix))
        .take(_maxPlayers);
  }

  Future<_MprisRead?> _readPlayer(String serviceName) async {
    // The selected object already owns the properties subscription. Reuse its
    // proxy instead of rebuilding its signal streams on each recovery scan.
    final active = _activeObject;
    final object = active?.name == serviceName
        ? active!
        : _createPlayer(serviceName);
    final changes = identical(object, active)
        ? _activeRead = MprisReadReconciliation(_current)
        : null;
    try {
      final (player, root, actions) = await (
        object
            .getAllProperties(_playerInterface)
            .timeout(_readTimeout)
            .then((properties) => (properties: properties, observedAt: _now())),
        object.getAllProperties(_rootInterface).timeout(_readTimeout),
        // Only LarksDroid's players have their own buttons.
        object
            .getAllProperties(mprisActionsInterface)
            .timeout(_readTimeout)
            .then(
              (properties) => (
                actions: parseMprisCustomActions(properties['Actions']),
                icon: parseMprisAppIcon(properties['Icon']),
                package: switch (properties['Package']) {
                  final DBusString value => value.value,
                  _ => '',
                },
                resumable: switch (properties['Resumable']) {
                  final DBusBoolean value => value.value,
                  _ => false,
                },
              ),
              onError: (Object _) => (
                actions: const <MprisCustomAction>[],
                icon: const <int>[],
                package: '',
                resumable: false,
              ),
            ),
      ).wait;
      if (_disposed) return null;
      return _MprisRead(
        object: object,
        player: player.properties,
        root: root,
        actions: actions.actions,
        icon: actions.icon,
        androidPackage: actions.package,
        resumable: actions.resumable,
        observedAt: player.observedAt,
        changes: changes,
      );
    } on Object {
      return null;
    }
  }

  Future<void> _selectPlayer(DBusRemoteObject? object) async {
    if (_disposed || _activeObject?.name == object?.name) {
      return;
    }
    final previous = _propertiesSubscription;
    final previousSeeked = _seekedSubscription;
    _propertiesSubscription = null;
    _seekedSubscription = null;
    await previous?.cancel();
    await previousSeeked?.cancel();
    if (_disposed) return;
    _activeObject = object;
    if (object != null) {
      _propertiesSubscription = object.propertiesChanged
          .where(
            (signal) =>
                signal.propertiesInterface == _playerInterface ||
                signal.propertiesInterface == mprisActionsInterface,
          )
          .listen(_handlePropertiesChanged, onError: (_) => _scheduleRefresh());
      _seekedSubscription =
          DBusRemoteObjectSignalStream(
            object: object,
            interface: _playerInterface,
            name: 'Seeked',
            signature: DBusSignature('x'),
          ).listen((signal) {
            if (_disposed || _activeObject?.name != _current.serviceName) {
              return;
            }
            final micros = (signal.values.first as DBusInt64).value;
            _emit(
              _current.copyWith(
                position: Duration(microseconds: micros < 0 ? 0 : micros),
                observedAt: _now(),
              ),
            );
          }, onError: (_) {});
    }
  }

  void _handlePropertiesChanged(DBusPropertiesChangedSignal signal) {
    if (_disposed || _activeObject?.name != _current.serviceName) {
      return;
    }
    if (signal.propertiesInterface == mprisActionsInterface) {
      final actions = signal.changedProperties['Actions'];
      final icon = signal.changedProperties['Icon'];
      if (actions != null || icon != null) {
        _emit(
          _current.copyWith(
            actions: actions == null ? null : parseMprisCustomActions(actions),
            appIcon: icon == null ? null : parseMprisAppIcon(icon),
          ),
        );
      }
      return;
    }
    if (signal.values[2].asStringArray().any(mprisPlayerProperties.contains)) {
      _scheduleRefresh();
    }
    final changed = signal.changedProperties;
    final activeRead = _activeRead;
    final changes = activeRead?.current.serviceName == _activeObject?.name
        ? activeRead
        : null;
    final next = applyMprisPlayerProperties(
      changes?.current ?? _current,
      changed,
      _now(),
    );
    if (next == null) {
      return;
    }
    changes?.record(changed, next);
    if (!next.available) {
      // Another paused or playing service may already be available. A full
      // scan happens only on this topology-relevant transition, not for every
      // metadata or position signal.
      _scheduleRefresh();
      return;
    }
    _cancelUnavailableGrace();
    _emit(next);
  }

  void _scheduleRefresh({bool immediate = false}) {
    if (_disposed) {
      return;
    }
    _signalTimer?.cancel();
    _signalTimer = Timer(immediate ? Duration.zero : _signalCoalesce, () {
      _signalTimer = null;
      unawaited(refresh().catchError((Object _) {}));
    });
  }

  Future<void> _handleUnavailable() async {
    if (_disposed) return;
    if (_current.available && !_unavailableGraceElapsed) {
      _unavailableTimer ??= Timer(_unavailableGrace, () {
        _unavailableTimer = null;
        _unavailableGraceElapsed = true;
        _scheduleRefresh(immediate: true);
      });
      return;
    }
    _cancelUnavailableGrace();
    await _selectPlayer(null);
    _emit(MprisPlaybackState.unavailable());
  }

  void _cancelUnavailableGrace() {
    _unavailableTimer?.cancel();
    _unavailableTimer = null;
    _unavailableGraceElapsed = false;
  }

  void _emit(MprisPlaybackState state) {
    if (_disposed || identical(state, _current)) return;
    _current = state;
    if (!_snapshots.isClosed) {
      _snapshots.add(state);
    }
  }

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _refreshAgain = false;
    _refreshTimer?.cancel();
    _signalTimer?.cancel();
    _unavailableTimer?.cancel();
    for (final watch in _dismissedWatches.values) {
      await watch.cancel();
    }
    await _ownerSubscription?.cancel();
    await _propertiesSubscription?.cancel();
    await _seekedSubscription?.cancel();
    await _snapshots.close();
    await _client.close();
  }
}

class const _MprisCandidate({
  required final DBusRemoteObject object,
  required final MprisPlaybackState state,
});

class const _MprisRead({
  required final DBusRemoteObject object,
  required final Map<String, DBusValue> player,
  required final Map<String, DBusValue> root,
  required final List<MprisCustomAction> actions,
  required final List<int> icon,
  required final String androidPackage,
  required final bool resumable,
  required final DateTime observedAt,
  required final MprisReadReconciliation? changes,
}) {
  MprisPlaybackState? resolve() {
    try {
      final reconciliation = changes;
      final state = reconciliation == null
          ? parseMprisPlaybackState(object.name, player, root, observedAt)
          : reconciliation.resolve(object.name, player, root, observedAt);
      if (actions.isEmpty && icon.isEmpty && androidPackage.isEmpty) {
        return state;
      }
      return state?.copyWith(
        actions: actions,
        appIcon: icon,
        androidPackage: androidPackage,
        resumable: resumable,
      );
    } on Object {
      // One malformed player must not discard the other candidates.
      return null;
    }
  }
}

int _statusPriority(MprisPlaybackStatus status) => switch (status) {
  MprisPlaybackStatus.playing => 0,
  MprisPlaybackStatus.paused => 1,
  MprisPlaybackStatus.stopped => 2,
};

int _compareCandidates(_MprisCandidate left, _MprisCandidate right) {
  final byStatus = _statusPriority(left.state.status)
      .compareTo(_statusPriority(right.state.status));
  return byStatus != 0
      ? byStatus
      : left.state.identity.compareTo(right.state.identity);
}
