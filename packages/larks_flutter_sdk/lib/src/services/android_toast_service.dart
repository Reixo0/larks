import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'android_toast.dart';

/// The toasts of Android's apps, which LarksDroid passes on as
/// `org.larksdroid.Toast`. Android says when each ends.
class AndroidToastService {
  AndroidToastService({DBusClient? client})
    : _client = client ?? DBusClient.session();

  static const String _name = 'org.larksdroid.Toast';

  /// Longer than any toast: one whose end never came leaves by itself.
  static const Duration _longest = Duration(seconds: 15);

  final DBusClient _client;
  final StreamController<AndroidToast?> _changes =
      StreamController<AndroidToast?>.broadcast();
  StreamSubscription<DBusNameOwnerChangedEvent>? _owner;
  StreamSubscription<DBusSignal>? _signals;
  Timer? _end;

  /// The toast to show, or null when it ends.
  Stream<AndroidToast?> get changes => _changes.stream;

  void start() {
    if (_owner != null || _changes.isClosed) return;
    _owner = _client.nameOwnerChanged
        .where((event) => event.name == _name && event.newOwner == null)
        .listen((_) => _set(null));
    _signals =
        DBusSignalStream(
          _client,
          sender: _name,
          interface: _name,
          path: DBusObjectPath('/org/larksdroid/Toast'),
        ).listen((signal) {
          switch (signal.name) {
            case 'Show':
              final toast = AndroidToast.parse(signal.values);
              if (toast != null) _set(toast);
            case 'Hide':
              _set(null);
          }
        });
  }

  void _set(AndroidToast? toast) {
    if (_changes.isClosed) return;
    _end?.cancel();
    _end = toast == null ? null : Timer(_longest, () => _set(null));
    _changes.add(toast);
  }

  Future<void> dispose() async {
    _end?.cancel();
    await _owner?.cancel();
    await _signals?.cancel();
    await _changes.close();
    await _client.close();
  }
}

final androidToastServiceProvider = Provider<AndroidToastService>((ref) {
  final service = AndroidToastService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});
