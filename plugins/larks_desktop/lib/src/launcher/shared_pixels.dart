import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

/// The memory LarksDroid's relay shares between Android's widgets and home,
/// read only: a widget's picture is written there once instead of being sent
/// through two sockets.
class SharedPixels {
  SharedPixels._(this._at, this._length);

  /// Beside the relay's socket for the shell.
  static const fileName = 'widgets-pixels';

  static const _readOnly = 0;
  static const _closeOnExec = 0x80000;
  static const _protRead = 1;
  static const _mapShared = 1;

  static final _libc = DynamicLibrary.open('libc.so.6');
  static final _open = _libc
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, Int32),
        int Function(Pointer<Uint8>, int)
      >('open');
  static final _close = _libc
      .lookupFunction<Int32 Function(Int32), int Function(int)>('close');
  static final _malloc = _libc
      .lookupFunction<
        Pointer<Uint8> Function(IntPtr),
        Pointer<Uint8> Function(int)
      >('malloc');
  static final _free = _libc
      .lookupFunction<
        Void Function(Pointer<Uint8>),
        void Function(Pointer<Uint8>)
      >('free');
  static final _map = _libc
      .lookupFunction<
        Pointer<Uint8> Function(
          Pointer<Void>,
          IntPtr,
          Int32,
          Int32,
          Int32,
          Int64,
        ),
        Pointer<Uint8> Function(Pointer<Void>, int, int, int, int, int)
      >('mmap');
  static final _unmap = _libc
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, IntPtr),
        int Function(Pointer<Uint8>, int)
      >('munmap');

  Pointer<Uint8> _at;
  final int _length;

  /// Null when there is none to share.
  static SharedPixels? open(String path) {
    final stat = FileStat.statSync(path);
    if (stat.type != FileSystemEntityType.file || stat.size <= 0) return null;
    final bytes = utf8.encode('$path\u0000');
    final name = _malloc(bytes.length);
    if (name == nullptr) return null;
    name.asTypedList(bytes.length).setAll(0, bytes);
    final file = _open(name, _readOnly | _closeOnExec);
    _free(name);
    if (file < 0) return null;
    final at = _map(nullptr, stat.size, _protRead, _mapShared, file, 0);
    _close(file);
    return at.address == -1 ? null : SharedPixels._(at, stat.size);
  }

  /// [length] bytes from [offset], good until [close]; null outside of it.
  Uint8List? view(int offset, int length) =>
      _at == nullptr || offset < 0 || length <= 0 || offset > _length - length
      ? null
      : (_at + offset).asTypedList(length);

  void close() {
    if (_at == nullptr) return;
    _unmap(_at, _length);
    _at = nullptr;
  }
}
