import 'dart:convert';
import 'dart:io';

/// Unreal Engine's games save the screen's size at every start and stay at it
/// when the screen is larger again. So one that ran lowered would never come
/// back to the full size by itself.
///
/// [settings] is such a game's `GameUserSettings.ini` and [screen] the full
/// size, the long side first. Returns the file with the size that belongs to
/// [percent], or null if the one it has is not a smaller one of [resolutions].
String? withoutKeptResolution(
  String settings, {
  required (int, int) screen,
  required int percent,
  required List<int> resolutions,
}) {
  (int, int) at(int percent) => (
    (screen.$1 * percent / 100).round(),
    (screen.$2 * percent / 100).round(),
  );
  final (wide, high) = at(percent);
  var text = settings;
  for (final key in const ['', 'LastUserConfirmed']) {
    final x = RegExp('^(${key}ResolutionSizeX=)(\\d+)', multiLine: true);
    final y = RegExp('^(${key}ResolutionSizeY=)(\\d+)', multiLine: true);
    final width = int.tryParse(x.firstMatch(text)?.group(2) ?? '');
    final height = int.tryParse(y.firstMatch(text)?.group(2) ?? '');
    if (width == null || height == null) continue;
    final ours = resolutions
        .where((each) => each < percent)
        .map(at)
        .any(
          // Larks rounds the scale and games like even sizes.
          (each) =>
              (each.$1 - width).abs() <= 4 && (each.$2 - height).abs() <= 4,
        );
    if (!ours) continue;
    text = text
        .replaceFirstMapped(x, (match) => '${match[1]}$wide')
        .replaceFirstMapped(y, (match) => '${match[1]}$high');
  }
  return text == settings ? null : text;
}

/// Puts that right for the Steam game [app], which is about to start.
void clearKeptResolution(
  Directory compatData,
  String app, {
  required (int, int) screen,
  required int percent,
  required List<int> resolutions,
}) {
  final local = Directory(
    '${compatData.path}/$app/pfx/drive_c/users/steamuser/AppData/Local',
  );
  try {
    if (!local.existsSync()) return;
    for (final folder in local.listSync(followLinks: false)) {
      if (folder is! Directory) continue;
      for (final kind in const [
        'WindowsNoEditor',
        'Windows',
        'WindowsClient',
      ]) {
        final file = File(
          '${folder.path}/Saved/Config/$kind/GameUserSettings.ini',
        );
        if (!file.existsSync()) continue;
        // Byte for byte, whatever it is written in.
        final text = withoutKeptResolution(
          latin1.decode(file.readAsBytesSync()),
          screen: screen,
          percent: percent,
          resolutions: resolutions,
        );
        if (text == null) continue;
        final next = File('${file.path}.larks');
        next.writeAsBytesSync(latin1.encode(text), flush: true);
        next.renameSync(file.path);
      }
    }
  } on FileSystemException {
    // The game then keeps the size it has.
  }
}
