import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'shared_pixels.dart';

/// Splits LarksDroid's byte stream into frames: a big-endian length, then
/// that many bytes, the first of which is the type.
class WidgetFrames {
  WidgetFrames(this.onFrame);

  static const maxFrame = 32 << 20;

  final void Function(int type, Uint8List body) onFrame;
  final _header = Uint8List(4);
  int _headerFill = 0;
  Uint8List? _frame;
  int _fill = 0;

  void add(List<int> bytes) {
    var at = 0;
    while (at < bytes.length) {
      final frame = _frame;
      if (frame == null) {
        _header[_headerFill++] = bytes[at++];
        if (_headerFill < 4) continue;
        _headerFill = 0;
        final length = ByteData.sublistView(_header).getUint32(0);
        if (length == 0 || length > maxFrame) {
          throw const FormatException('Invalid widget frame');
        }
        _frame = Uint8List(length);
        _fill = 0;
        continue;
      }
      final take = math.min(frame.length - _fill, bytes.length - at);
      frame.setRange(_fill, _fill + take, bytes, at);
      _fill += take;
      at += take;
      if (_fill == frame.length) {
        _frame = null;
        onFrame(frame[0], Uint8List.sublistView(frame, 1));
      }
    }
  }
}

/// A widget an app offers (AppWidgetProviderInfo), its sizes in pixels.
class AndroidWidgetInfo {
  const AndroidWidgetInfo({
    required this.provider,
    required this.label,
    this.minWidth = 0,
    this.minHeight = 0,
    this.minResizeWidth = 0,
    this.minResizeHeight = 0,
    this.maxResizeWidth = 0,
    this.maxResizeHeight = 0,
    this.columns = 0,
    this.rows = 0,
    this.resizeMode = 0,
    this.category = 1,
    this.needsSetup = false,
    this.adjustable = false,
    this.hidden = false,
    this.app = '',
    this.description = '',
  });

  static AndroidWidgetInfo? fromJson(Object? json) {
    if (json is! Map) return null;
    final provider = json['provider'];
    if (provider is! String || provider.isEmpty) return null;
    int number(String key) => switch (json[key]) {
      final int value when value > 0 => value,
      _ => 0,
    };
    String text(String key) => switch (json[key]) {
      final String value => value.trim(),
      _ => '',
    };
    return AndroidWidgetInfo(
      provider: provider,
      label: text('label'),
      app: text('app'),
      description: text('description'),
      minWidth: number('min_width'),
      minHeight: number('min_height'),
      minResizeWidth: number('min_resize_width'),
      minResizeHeight: number('min_resize_height'),
      maxResizeWidth: number('max_resize_width'),
      maxResizeHeight: number('max_resize_height'),
      columns: number('columns'),
      rows: number('rows'),
      resizeMode: number('resize'),
      category: number('category'),
      needsSetup: json['configure'] == true,
      adjustable: json['again'] == true,
      hidden: json['hidden'] == true,
    );
  }

  final String provider;
  final String label;
  final int minWidth;
  final int minHeight;
  final int minResizeWidth;
  final int minResizeHeight;
  final int maxResizeWidth;
  final int maxResizeHeight;
  final int columns;
  final int rows;

  /// AppWidgetProviderInfo.RESIZE_HORIZONTAL (1) and _VERTICAL (2).
  final int resizeMode;

  /// AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN is 1.
  final int category;

  /// Its app wants to set it up before it shows anything.
  final bool needsSetup;

  /// Its setup screen can be opened again later.
  final bool adjustable;

  /// Its app keeps it out of pickers.
  final bool hidden;

  /// The name of its app, and what it says of itself.
  final String app;
  final String description;

  String get package => provider.split('/').first;

  bool get forHome => category & 1 != 0;
}

/// Home's cells, in the same pixels as [AndroidWidgetInfo].
typedef WidgetCells = ({
  double width,
  double height,
  double gap,
  double padding,
  int columns,
  int rows,
});

typedef WidgetSpans = ({
  int columns,
  int rows,
  int minColumns,
  int minRows,
  int maxColumns,
  int maxRows,
});

/// How many cells a widget takes, and how few and many it may, as Launcher3's
/// LauncherAppWidgetProviderInfo.initSpans works them out.
WidgetSpans widgetSpans(AndroidWidgetInfo info, WidgetCells cells) {
  int span(int size, double cell) => math.max(
    1,
    ((size + 2 * cells.padding + cells.gap) / (cell + cells.gap)).ceil(),
  );
  var minColumns = span(info.minResizeWidth, cells.width);
  var minRows = span(info.minResizeHeight, cells.height);
  var maxColumns = info.maxResizeWidth > 0
      ? math.min(cells.columns, span(info.maxResizeWidth, cells.width))
      : cells.columns;
  var maxRows = info.maxResizeHeight > 0
      ? math.min(cells.rows, span(info.maxResizeHeight, cells.height))
      : cells.rows;
  maxColumns = math.max(maxColumns, minColumns);
  maxRows = math.max(maxRows, minRows);
  var columns = span(info.minWidth, cells.width);
  var rows = span(info.minHeight, cells.height);
  if (info.columns >= minColumns &&
      info.columns <= maxColumns &&
      info.rows >= minRows &&
      info.rows <= maxRows) {
    columns = info.columns;
    rows = info.rows;
  }
  minColumns = math.min(math.min(columns, minColumns), cells.columns);
  minRows = math.min(math.min(rows, minRows), cells.rows);
  columns = math.min(columns, cells.columns);
  rows = math.min(rows, cells.rows);
  // AppWidgetResizeFrame moves only the edges the widget lets move.
  final across = info.resizeMode & 1 != 0;
  final down = info.resizeMode & 2 != 0;
  return (
    columns: columns,
    rows: rows,
    minColumns: across ? minColumns : columns,
    minRows: down ? minRows : rows,
    maxColumns: across ? math.min(maxColumns, cells.columns) : columns,
    maxRows: down ? math.min(maxRows, cells.rows) : rows,
  );
}

/// The connection to LarksDroid's widget host, kept while [open] and made
/// again when LarksDroid restarts.
class AndroidWidgetLink {
  AndroidWidgetLink({
    required this.path,
    required this.onReady,
    required this.onMessage,
    required this.onPicture,
    this.retry = const Duration(seconds: 3),
  });

  static const _json = 1;
  static const _picture = 2;
  static const _shared = 3;

  final String path;
  final Duration retry;

  /// Android is there and knows of no widget yet.
  final void Function() onReady;
  final void Function(Map<String, Object?> message) onMessage;

  /// Premultiplied RGBA, to be copied before the call returns; an [id] below
  /// zero is a preview's. [taken] tells Android that another may come.
  final void Function(
    int id,
    int width,
    int height,
    Uint8List pixels,
    void Function() taken,
  )
  onPicture;

  /// The memory large pictures come in; null when it cannot be shared, and
  /// they come through the socket.
  SharedPixels? _pixels;

  Socket? _socket;
  Timer? _retry;
  bool _open = false;
  bool _connecting = false;
  bool _ready = false;

  bool get ready => _ready;

  void open() {
    if (_open) return;
    _open = true;
    unawaited(_connect());
  }

  void close() {
    _open = false;
    _retry?.cancel();
    _retry = null;
    _lost(_socket);
  }

  /// Dropped while Android is not there.
  void send(Map<String, Object?> request) {
    final socket = _socket;
    if (socket == null || !_ready) return;
    final body = utf8.encode(jsonEncode(request));
    final frame = Uint8List(body.length + 5);
    ByteData.sublistView(frame).setUint32(0, body.length + 1);
    frame[4] = _json;
    frame.setRange(5, frame.length, body);
    socket.add(frame);
  }

  Future<void> _connect() async {
    if (_connecting || _socket != null) return;
    _connecting = true;
    try {
      final socket = await Socket.connect(
        InternetAddress(path, type: InternetAddressType.unix),
        0,
      );
      if (!_open) {
        socket.destroy();
        return;
      }
      _socket = socket;
      final frames = WidgetFrames(_frame);
      socket.listen(
        (bytes) {
          try {
            frames.add(bytes);
          } on FormatException {
            _lost(socket);
          }
        },
        onError: (Object _) => _lost(socket),
        onDone: () => _lost(socket),
        cancelOnError: true,
      );
      // A failed write shows as the closed stream too.
      unawaited(socket.done.then<void>((_) {}, onError: (Object _) {}));
    } on SocketException {
      _again();
    } finally {
      _connecting = false;
    }
  }

  void _again() {
    if (!_open || _retry != null) return;
    _retry = Timer(retry, () {
      _retry = null;
      unawaited(_connect());
    });
  }

  void _lost(Socket? socket) {
    if (socket == null || !identical(socket, _socket)) return;
    _socket = null;
    _ready = false;
    _pixels?.close();
    _pixels = null;
    socket.destroy();
    _again();
  }

  void _frame(int type, Uint8List body) {
    // Frames read before the link closed are of no use.
    if (_socket == null) return;
    if (type == _picture) {
      if (body.length < 12) throw const FormatException('Short picture');
      final header = ByteData.sublistView(body, 0, 12);
      final width = header.getUint32(4);
      final height = header.getUint32(8);
      if (width == 0 || height == 0 || body.length - 12 != width * height * 4) {
        throw const FormatException('Picture of another size');
      }
      onPicture(
        header.getInt32(0),
        width,
        height,
        Uint8List.sublistView(body, 12),
        () => send({'op': 'ack', 'id': header.getInt32(0)}),
      );
      return;
    }
    if (type == _shared) {
      if (body.length != 16) throw const FormatException('Invalid picture');
      final header = ByteData.sublistView(body);
      final id = header.getInt32(0);
      final width = header.getUint32(4);
      final height = header.getUint32(8);
      final at = header.getUint32(12);
      void taken() => send({'op': 'ack', 'id': id, 'at': at});
      final pixels = _pixels?.view(at, width * height * 4);
      if (width == 0 || height == 0 || pixels == null) {
        throw const FormatException('Picture outside the shared memory');
      }
      onPicture(id, width, height, pixels, taken);
      return;
    }
    if (type != _json) return;
    final message = jsonDecode(utf8.decode(body));
    if (message is! Map<String, Object?>) return;
    switch (message['type']) {
      case 'hello':
        _ready = true;
        _pixels?.close();
        _pixels = SharedPixels.open(
          '${File(path).parent.path}/${SharedPixels.fileName}',
        );
        if (_pixels != null) send({'op': 'shared'});
        onReady();
      case 'bye':
        _ready = false;
      default:
        onMessage(message);
    }
  }
}
