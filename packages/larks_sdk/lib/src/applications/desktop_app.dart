/// One of a desktop entry's own actions (`[Desktop Action <id>]`): what the
/// launcher shows as the app's shortcuts.
class const DesktopAppAction({
  required final String id,
  required final String name,

  /// Desktop-entry data, as [DesktopApp.exec].
  required final String exec,
  final String? iconPath,
}) {
  @override
  bool operator ==(Object other) =>
      other is DesktopAppAction &&
      other.id == id &&
      other.name == name &&
      other.exec == exec &&
      other.iconPath == iconPath;

  @override
  int get hashCode => Object.hash(id, name, exec, iconPath);
}

/// Desktop-entry metadata shared with Larks's application catalog.
///
/// [exec] is desktop-entry data, not a shell command for plugins to execute.
/// Application launching remains a native runtime operation.
class const DesktopApp({
  required final String id,
  required final String name,
  required final String exec,
  required final String desktopPath,
  required final List<String> categories,
  final List<String> keywords = const <String>[],
  final String? icon,
  final String? iconPath,
  final String? startupWmClass,

  /// The Exec of the entry's `new-window` action, when it has one.
  final String? newWindowExec,

  /// The entry's other actions, in its own order (`Actions=`).
  final List<DesktopAppAction> actions = const <DesktopAppAction>[],

  /// The Android package behind a LarksDroid entry
  /// (`X-LarksDroid-Package`), else null.
  final String? androidPackage,

  /// False for a NoDisplay entry: an app the launcher does not list, as
  /// Markup, but whose name and icon its windows still wear.
  final bool listed = true,
}) {
  String get searchableText =>
      <String>[id, name, ...categories, ...keywords].join(' ').toLowerCase();
}
