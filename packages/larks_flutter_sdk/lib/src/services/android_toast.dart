import 'dart:typed_data';

import 'package:dbus/dbus.dart';

/// A text toast of an Android app.
class AndroidToast {
  const AndroidToast({
    required this.text,
    required this.icon,
    required this.iconSide,
    required this.lines,
  });

  /// Reads the values of `org.larksdroid.Toast`'s `Show` signal (sayu), or
  /// null when they are not a toast's.
  static AndroidToast? parse(List<DBusValue> values) {
    if (values case [DBusString text, DBusArray icon, DBusUint32 lines]
        when text.value.isNotEmpty) {
      final pixels = Uint8List.fromList(icon.asByteArray().toList());
      var side = 0;
      while (side * side * 4 < pixels.length) {
        side++;
      }
      final whole = side * side * 4 == pixels.length;
      return AndroidToast(
        text: text.value,
        icon: whole ? pixels : Uint8List(0),
        iconSide: whole ? side : 0,
        lines: lines.value,
      );
    }
    return null;
  }

  final String text;

  /// The app's icon as RGBA, [iconSide] pixels square; empty for none.
  final Uint8List icon;
  final int iconSide;

  /// The most lines it takes, or 0 for all.
  final int lines;
}
