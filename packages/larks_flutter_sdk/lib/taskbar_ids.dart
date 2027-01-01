/// Application ids as the taskbar compares them. Without Flutter, so that
/// `dart test` can run what uses it.
library;

String normalizedAppId(String id) {
  final lower = id.trim().toLowerCase();
  return lower.endsWith('.desktop')
      ? lower.substring(0, lower.length - '.desktop'.length)
      : lower;
}

const String _folder = 'folder:';

/// The applications of a pin that is a folder; none for an application's.
List<String> folderApps(String pin) => pin.startsWith(_folder)
    ? pin.substring(_folder.length).split('|')
    : const [];

/// The pin that keeps [apps]: their folder, or the only one itself.
String? folderPin(List<String> apps) => switch (apps) {
  [] => null,
  [final only] => only,
  _ => '$_folder${apps.join('|')}',
};

bool pinned(List<String> pins, String appId) {
  final key = normalizedAppId(appId);
  return pins
      .expand((pin) => [pin, ...folderApps(pin)])
      .any((pin) => normalizedAppId(pin) == key);
}

/// [pins] without [appId], wherever it is.
List<String> pinsWithout(List<String> pins, String appId) {
  final key = normalizedAppId(appId);
  bool stays(String pin) => normalizedAppId(pin) != key;
  return List.unmodifiable(
    pins.where(stays).map((pin) {
      final apps = folderApps(pin);
      return apps.isEmpty ? pin : folderPin([...apps.where(stays)]);
    }).nonNulls,
  );
}

/// [pin] put before [before], or last.
List<String> pinsMoved(List<String> pins, String pin, String? before) {
  if (pin == before) return pins;
  final rest = [...pins.where((other) => other != pin)];
  final at = before == null ? -1 : rest.indexOf(before);
  return List.unmodifiable(rest..insert(at < 0 ? rest.length : at, pin));
}

/// [pin] dropped on [onto]: one folder in the place of the second.
List<String> pinsJoined(List<String> pins, String pin, String onto) {
  if (pin == onto) return pins;
  List<String> apps(String pin) => switch (folderApps(pin)) {
    [] => [pin],
    final apps => apps,
  };
  return List.unmodifiable([
    for (final other in pins)
      if (other == onto)
        folderPin([...apps(onto), ...apps(pin)])!
      else if (other != pin)
        other,
  ]);
}
