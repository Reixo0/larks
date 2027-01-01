import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'android_widget_link.dart';

final androidWidgetsProvider = Provider<AndroidWidgets>((ref) {
  final widgets = AndroidWidgets(
    path:
        '${Platform.environment['XDG_RUNTIME_DIR'] ?? '/run/user/1000'}'
        '/larksdroid/widgets-shell.sock',
  );
  ref.onDispose(widgets.dispose);
  return widgets;
});

/// The Android widgets home shows: their pictures, and touches back.
class AndroidWidgets {
  AndroidWidgets({required String path}) {
    _link = AndroidWidgetLink(
      path: path,
      onReady: _begin,
      onMessage: _message,
      onPicture: _pictureCame,
    );
  }

  /// How long a widget no longer drawn stays ready: a page swiped away and
  /// back, or a drag handing it over.
  static const _linger = Duration(seconds: 2);
  static const _answer = Duration(seconds: 10);

  /// Desktop widgets run at 160 dpi per unit of logical scale (1 dp = 1 lp),
  /// matching ChromeOS / CapivaOS and LarksDroid's external-monitor density.
  static const int desktopDpiPerScale = 160;

  static int desktopDpi(double devicePixelRatio) =>
      (desktopDpiPerScale * devicePixelRatio).round().clamp(72, 1280);

  late final AndroidWidgetLink _link;
  final _shown = <int, _Shown>{};
  final _removed = <int>{};
  final _providers = <Completer<List<AndroidWidgetInfo>>>[];
  final _adding = <String, Completer<(int, AndroidWidgetInfo)?>>{};
  final _setups = <int, Completer<bool>>{};

  /// The providers previews were asked of, by the previews' ids, all below
  /// zero.
  final _previews = <String, int>{};
  int _tag = 0;
  int _pending = 0;
  int _pictures = 0;
  int _displayDpi = 0;
  bool _visible = true;
  bool _deskVisible = false;
  bool _disposed = false;

  /// Android's default display density, in which [AndroidWidgetInfo] pixel
  /// sizes are expressed; 0 before the first [providers] response.
  int get displayDpi => _displayDpi;

  /// Told when Android has no such widget any more.
  final onGone = <void Function(int id)>{};

  /// The last picture of [id]; null until its first.
  ValueListenable<ui.Image?> picture(int id) =>
      _shown[id]?.picture ?? const _NoPicture();

  /// The id [provider]'s preview is drawn under: what the widget will look
  /// like, before Android has made it.
  int previewOf(String provider) =>
      _previews.putIfAbsent(provider, () => -1 - _previews.length);

  /// The app of [id], a preview, has nothing to show of it but its icon.
  ValueListenable<bool> plain(int id) => _shown[id]?.plain ?? const _Never();

  /// How much of its height the content of [id], a preview, takes; null
  /// until it is laid out.
  ValueListenable<int?> contentHeight(int id) =>
      _shown[id]?.contentHeight ?? const _Unknown();

  /// An id for a widget on home that Android has yet to make.
  int pendingId() => --_pending;

  /// [id] is a new widget of [provider]: it shows the preview until its own
  /// first picture.
  void adopt(int id, String provider) {
    final preview = _shown[_previews[provider]]?.picture.value;
    if (preview == null || _shown.containsKey(id)) return;
    hold(id);
    _shown[id]!.picture.value = preview.clone();
    release(id);
  }

  /// Whether moving a finger up or down in [id] scrolls it.
  bool scrolls(int id) => _shown[id]?.scrolls ?? false;

  /// Keeps [id] drawn until as many [release]s.
  void hold(int id) {
    final shown = _shown[id] ??= _Shown();
    shown.holders++;
    shown.leaving?.cancel();
    shown.leaving = null;
    _link.open();
  }

  /// Draws [id] in [width] x [height] pixels, optionally at [dpi] (0 uses
  /// Android's default display density).
  void resize(int id, int width, int height, {int dpi = 0}) {
    final shown = _shown[id];
    if (shown == null) return;
    if (shown.width == width && shown.height == height && shown.dpi == dpi) {
      return;
    }
    shown
      ..width = width
      ..height = height
      ..dpi = dpi;
    _show(id, shown);
  }

  void release(int id) {
    final shown = _shown[id];
    if (shown == null || --shown.holders > 0) return;
    shown.leaving = Timer(_linger, () {
      _drop(id);
      _link.send({'op': 'hide', 'id': id});
      _closeIfIdle();
    });
  }

  /// Home is on screen: hidden, no widget draws and no clock ticks.
  set visible(bool value) {
    if (_visible == value) return;
    _visible = value;
    _sendVisible();
  }

  /// A monitor's desktop shows widgets, whatever home does.
  set deskVisible(bool value) {
    if (_deskVisible == value) return;
    _deskVisible = value;
    _sendVisible();
  }

  void _sendVisible() =>
      _link.send({'op': 'visible', 'on': _visible || _deskVisible});

  /// [action] is MotionEvent's: 0 down, 1 up, 2 move, 3 cancel.
  void touch(int id, int action, double x, double y) =>
      _link.send({'op': 'touch', 'id': id, 'a': action, 'x': x, 'y': y});

  /// Every widget Android's apps offer; empty when Android does not answer.
  Future<List<AndroidWidgetInfo>> providers() async {
    final answer = Completer<List<AndroidWidgetInfo>>();
    _providers.add(answer);
    _link.open();
    _link.send({'op': 'list'});
    return answer.future.timeout(
      _answer,
      onTimeout: () {
        _providers.remove(answer);
        _closeIfIdle();
        return const [];
      },
    );
  }

  /// Takes a new widget of [provider]; null when Android refuses.
  Future<(int, AndroidWidgetInfo)?> add(String provider) async {
    final tag = '${++_tag}';
    final answer = Completer<(int, AndroidWidgetInfo)?>();
    _adding[tag] = answer;
    _link.open();
    _link.send({'op': 'add', 'provider': provider, 'tag': tag});
    return answer.future.timeout(
      _answer,
      onTimeout: () {
        _adding.remove(tag);
        return null;
      },
    );
  }

  /// Opens [id]'s own setup screen; true once it is set up, false when the
  /// owner went back or Android went away.
  Future<bool> setup(int id) {
    final answer = _setups[id] ??= Completer<bool>();
    _link.open();
    _link.send({'op': 'setup', 'id': id});
    return answer.future;
  }

  void _setupEnded(int id, bool done) {
    _setups.remove(id)?.complete(done);
    _closeIfIdle();
  }

  /// The owner took [id] off home for good.
  void remove(int id) {
    _drop(id);
    _removed.add(id);
    _link.open();
    _flushRemoved();
  }

  void dispose() {
    _disposed = true;
    for (final id in _setups.keys.toList()) {
      _setupEnded(id, false);
    }
    _link.close();
    for (final id in _shown.keys.toList()) {
      _drop(id);
    }
  }

  void _begin() {
    // A setup screen open before Android came back is gone.
    for (final id in _setups.keys.toList()) {
      _setupEnded(id, false);
    }
    _flushRemoved();
    _sendVisible();
    _shown.forEach(_show);
    if (_providers.isNotEmpty) _link.send({'op': 'list'});
  }

  void _show(int id, _Shown shown) {
    if (shown.width == 0) return;
    if (id < 0) {
      final provider = _previews.entries
          .firstWhere((entry) => entry.value == id)
          .key;
      _link.send({
        'op': 'preview',
        'id': id,
        'provider': provider,
        'w': shown.width,
        'h': shown.height,
        if (shown.dpi > 0) 'dpi': shown.dpi,
      });
      return;
    }
    _link.send({
      'op': 'show',
      'id': id,
      'w': shown.width,
      'h': shown.height,
      if (shown.dpi > 0) 'dpi': shown.dpi,
    });
  }

  void _flushRemoved() {
    if (!_link.ready) return;
    for (final id in _removed) {
      _link.send({'op': 'remove', 'id': id});
    }
    _removed.clear();
    _closeIfIdle();
  }

  /// Without a widget there is nothing to stay connected for.
  void _closeIfIdle() {
    if (_shown.isNotEmpty ||
        _removed.isNotEmpty ||
        _providers.isNotEmpty ||
        _setups.isNotEmpty ||
        _adding.isNotEmpty) {
      return;
    }
    // What was sent just now still has to leave.
    Timer(_linger, () {
      if (_shown.isEmpty &&
          _removed.isEmpty &&
          _providers.isEmpty &&
          _setups.isEmpty &&
          _adding.isEmpty) {
        _link.close();
      }
    });
  }

  void _drop(int id) {
    final shown = _shown.remove(id);
    if (shown == null) return;
    shown.leaving?.cancel();
    final image = shown.picture.value;
    shown.picture.value = null;
    image?.dispose();
  }

  void _message(Map<String, Object?> message) {
    final id = message['id'];
    switch (message['type']) {
      case 'widget':
        if (id is int) _shown[id]?.scrolls = message['scrollable'] == true;
      case 'plain':
        if (id is int) _shown[id]?.plain.value = true;
      case 'preview':
        final height = message['height'];
        if (id is int && height is int && height > 0) {
          _shown[id]?.contentHeight.value = height;
        }
      case 'configured' || 'cancelled':
        if (id is int) _setupEnded(id, message['type'] == 'configured');
      case 'removed':
        if (id is int) {
          for (final gone in onGone.toList()) {
            gone(id);
          }
        }
      case 'providers':
        final dpi = message['dpi'];
        if (dpi is int && dpi > 0) _displayDpi = dpi;
        final items = message['items'];
        final all = [
          if (items is List)
            for (final item in items) ?AndroidWidgetInfo.fromJson(item),
        ];
        for (final answer in _providers) {
          answer.complete(all);
        }
        _providers.clear();
        _closeIfIdle();
      case 'added':
        final answer = _adding.remove(message['tag']);
        final info = AndroidWidgetInfo.fromJson(message['info']);
        if (id is! int) return;
        if (answer == null || info == null) {
          // Too late: nobody waits for it any more.
          answer?.complete(null);
          remove(id);
          return;
        }
        answer.complete((id, info));
      case 'refused':
        _adding.remove(message['tag'])?.complete(null);
        _closeIfIdle();
    }
  }

  void _pictureCame(
    int id,
    int width,
    int height,
    Uint8List pixels,
    void Function() taken,
  ) {
    final number = ++_pictures;
    ui.decodeImageFromPixels(pixels, width, height, ui.PixelFormat.rgba8888, (
      image,
    ) {
      if (!_disposed) taken();
      final shown = _shown[id];
      // Two of a widget may be decoded at a time, and end in any order.
      if (_disposed || shown == null || number < shown.number) {
        image.dispose();
        return;
      }
      shown.number = number;
      final old = shown.picture.value;
      shown.picture.value = image;
      old?.dispose();
    });
  }
}

class _Unknown implements ValueListenable<int?> {
  const _Unknown();

  @override
  int? get value => null;
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

class _Never implements ValueListenable<bool> {
  const _Never();

  @override
  bool get value => false;
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

class _NoPicture implements ValueListenable<ui.Image?> {
  const _NoPicture();

  @override
  ui.Image? get value => null;
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

class _Shown {
  final picture = ValueNotifier<ui.Image?>(null);
  final plain = ValueNotifier(false);
  final contentHeight = ValueNotifier<int?>(null);
  int holders = 0;

  /// Of the picture shown, among all that came.
  int number = 0;
  int width = 0;
  int height = 0;
  int dpi = 0;
  bool scrolls = false;
  Timer? leaving;
}
