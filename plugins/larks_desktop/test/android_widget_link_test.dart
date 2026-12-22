import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:larks_desktop/src/launcher/android_widget_link.dart';
import 'package:larks_desktop/src/launcher/shared_pixels.dart';
import 'package:test/test.dart';

/// The phone's 5 x 7 grid, about, in its pixels.
const WidgetCells _cells = (
  width: 234,
  height: 330,
  gap: 0,
  padding: 16,
  columns: 5,
  rows: 7,
);

List<int> _frame(int type, List<int> body) {
  final length = ByteData(4)..setUint32(0, body.length + 1);
  return [...length.buffer.asUint8List(), type, ...body];
}

List<int> _json(Object message) => _frame(1, utf8.encode(jsonEncode(message)));

List<int> _picture(int id, int width, int height, List<int> pixels) {
  final header = ByteData(12)
    ..setUint32(0, id)
    ..setUint32(4, width)
    ..setUint32(8, height);
  return _frame(2, [...header.buffer.asUint8List(), ...pixels]);
}

void main() {
  group('frames', () {
    test('come whole however the bytes are cut', () {
      final stream = [
        ..._frame(1, [1, 2, 3]),
        ..._frame(2, []),
        ..._frame(1, [4]),
      ];
      for (var cut = 1; cut <= stream.length; cut++) {
        final got = <(int, List<int>)>[];
        final frames = WidgetFrames((type, body) => got.add((type, [...body])));
        for (var at = 0; at < stream.length; at += cut) {
          frames.add(
            stream.sublist(at, at + cut > stream.length ? null : at + cut),
          );
        }
        expect(got.map((f) => f.$1), [1, 2, 1], reason: 'cut $cut');
        expect(got.map((f) => f.$2), [
          [1, 2, 3],
          <int>[],
          [4],
        ]);
      }
    });

    test('of no or absurd length are refused', () {
      expect(
        () => WidgetFrames((_, _) {}).add([0, 0, 0, 0]),
        throwsFormatException,
      );
      expect(
        () => WidgetFrames((_, _) {}).add([0xff, 0, 0, 0]),
        throwsFormatException,
      );
    });
  });

  group('spans', () {
    test('follow the least size', () {
      final spans = widgetSpans(
        const AndroidWidgetInfo(
          provider: 'a/b',
          label: '',
          minWidth: 403,
          minHeight: 269,
          minResizeWidth: 228,
          minResizeHeight: 1,
          resizeMode: 3,
        ),
        _cells,
      );
      expect((spans.columns, spans.rows), (2, 1));
      expect((spans.minColumns, spans.minRows), (2, 1));
      expect((spans.maxColumns, spans.maxRows), (5, 7));
    });

    test('take the cells the app aims for when they are allowed', () {
      const info = AndroidWidgetInfo(
        provider: 'a/b',
        label: '',
        minWidth: 100,
        minHeight: 100,
        columns: 4,
        rows: 2,
        resizeMode: 3,
      );
      final spans = widgetSpans(info, _cells);
      expect((spans.columns, spans.rows), (4, 2));
    });

    test('never outgrow the grid, and stay put when not resizable', () {
      final spans = widgetSpans(
        const AndroidWidgetInfo(
          provider: 'a/b',
          label: '',
          minWidth: 5000,
          minHeight: 300,
          minResizeWidth: 5000,
        ),
        _cells,
      );
      expect(spans.columns, 5);
      expect((spans.minColumns, spans.maxColumns), (5, 5));
      expect((spans.minRows, spans.maxRows), (spans.rows, spans.rows));
    });
  });

  test('the link says hello, takes pictures and comes back', () async {
    final dir = await Directory.systemTemp.createTemp('widgets');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/s';
    final server = await ServerSocket.bind(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
    );
    final clients = StreamIterator(server);
    var ready = 0;
    final messages = <Map<String, Object?>>[];
    final pictures = <(int, int, int, List<int>)>[];
    final link = AndroidWidgetLink(
      path: path,
      retry: const Duration(milliseconds: 20),
      onReady: () => ready++,
      onMessage: messages.add,
      onPicture: (id, w, h, pixels, taken) {
        pictures.add((id, w, h, [...pixels]));
        taken();
      },
    );
    addTearDown(link.close);
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 200 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(done(), isTrue);
    }

    link.open();
    await clients.moveNext();
    var android = clients.current;
    final requests = <Object?>[];
    final received = WidgetFrames(
      (_, body) => requests.add(jsonDecode(utf8.decode(body))),
    );
    android.listen(received.add, onError: (Object _) {});
    link.send({'op': 'lost'});
    android.add(_json({'type': 'hello'}));
    await until(() => ready == 1);
    link.send({'op': 'show', 'id': 7});
    await until(() => requests.isNotEmpty);
    expect(requests, [
      {'op': 'show', 'id': 7},
    ]);
    android
      ..add(_json({'type': 'widget', 'id': 7}))
      ..add(_picture(-7, 2, 1, [1, 2, 3, 4, 5, 6, 7, 8]));
    await until(() => pictures.isNotEmpty);
    expect(messages.single['id'], 7);
    // Below zero: a preview.
    expect(pictures.single.$1, -7);
    expect(pictures.single.$4, [1, 2, 3, 4, 5, 6, 7, 8]);

    await until(() => requests.length == 2);
    expect(requests.last, {'op': 'ack', 'id': -7});

    // Nothing is shared here: such a picture ends the connection, as does one
    // that lies about its size.
    android.add(_picture(7, 9, 9, [0]));
    await clients.moveNext();
    android = clients.current;
    expect(link.ready, isFalse);
    android.add(_json({'type': 'hello'}));
    await until(() => ready == 2);
    await server.close();
  });

  test('pictures come through shared memory', () async {
    final directory = Directory.systemTemp.createTempSync('larks-widgets');
    addTearDown(() => directory.deleteSync(recursive: true));
    final memory = File('${directory.path}/${SharedPixels.fileName}')
      ..writeAsBytesSync(List.generate(8192, (i) => i & 0xff));
    final shared = SharedPixels.open(memory.path)!;
    expect(shared.view(8190, 2), [0xfe, 0xff]);
    expect(shared.view(8190, 3), isNull);
    expect(shared.view(9000, 1), isNull);
    expect(shared.view(-1, 1), isNull);
    shared.close();
    expect(shared.view(0, 1), isNull);
    expect(SharedPixels.open('${directory.path}/none'), isNull);

    final path = '${directory.path}/shell.sock';
    final server = await ServerSocket.bind(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
    );
    final requests = <Object?>[];
    final pictures = <List<int>>[];
    final link = AndroidWidgetLink(
      path: path,
      onReady: () {},
      onMessage: (_) {},
      onPicture: (id, w, h, pixels, taken) {
        pictures.add([id, w, h, ...pixels]);
        taken();
      },
    )..open();
    addTearDown(link.close);
    final android = await server.first;
    final done = Completer<void>();
    final received = WidgetFrames((_, body) {
      requests.add(jsonDecode(utf8.decode(body)));
      if (requests.length == 2) done.complete();
    });
    android.listen(received.add, onError: (Object _) {});
    final header = ByteData(16)
      ..setInt32(0, 7)
      ..setUint32(4, 1)
      ..setUint32(8, 2)
      ..setUint32(12, 4096 + 16);
    android
      ..add(_json({'type': 'hello'}))
      ..add(_frame(3, header.buffer.asUint8List()));
    await done.future.timeout(const Duration(seconds: 5));
    expect(pictures, [
      [7, 1, 2, 16, 17, 18, 19, 20, 21, 22, 23],
    ]);
    expect(requests, [
      {'op': 'shared'},
      {'op': 'ack', 'id': 7, 'at': 4112},
    ]);
  });
}
