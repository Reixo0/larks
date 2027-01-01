import 'package:larks_flutter_sdk/taskbar_ids.dart';

/// Plain copies of what the shell tells the bar, so this file needs no Flutter.
typedef TaskbarWindow = ({
  int id,
  String appId,
  String title,
  bool active,
  bool minimized,
});

typedef TaskbarApplication = ({
  String id,
  String appId,
  String name,
  List<String> windowAppIds,
});

/// One icon on the taskbar: a pinned application, an open one, or both.
class TaskbarEntry {
  const TaskbarEntry({
    required this.key,
    required this.name,
    required this.iconAppId,
    required this.launchId,
    required this.pinned,
    required this.windows,
    this.pin,
    this.apps = const [],
  });

  /// Stable across opening, closing and pinning.
  final String key;
  final String name;
  final String iconAppId;

  /// Null when the catalogue does not know the window's application.
  final String? launchId;
  final bool pinned;

  /// Those of every application, for a folder.
  final List<TaskbarWindow> windows;

  /// How the pin is kept; null for an open application without one.
  final String? pin;

  /// What a folder holds.
  final List<TaskbarEntry> apps;

  bool get running => windows.isNotEmpty;
  bool get active => windows.any((window) => window.active);
  bool get minimized => running && windows.every((window) => window.minimized);
}

/// What a click on an entry does.
sealed class TaskbarAction {
  const TaskbarAction();
}

final class LaunchEntry extends TaskbarAction {
  const LaunchEntry(this.launchId);
  final String launchId;
}

final class ActivateEntryWindow extends TaskbarAction {
  const ActivateEntryWindow(this.windowId);
  final int windowId;
}

final class MinimizeEntryWindow extends TaskbarAction {
  const MinimizeEntryWindow(this.windowId);
  final int windowId;
}

/// Pinned applications first, in their order, then the open ones in the order
/// they opened. A pin whose application is gone is left out, not forgotten.
List<TaskbarEntry> taskbarEntries({
  required List<String> pins,
  required List<TaskbarApplication> applications,
  required List<TaskbarWindow> windows,
}) {
  final byWindowAppId = <String, TaskbarApplication>{};
  final byAppId = <String, TaskbarApplication>{};
  for (final application in applications) {
    byAppId.putIfAbsent(normalizedAppId(application.appId), () => application);
    for (final id in application.windowAppIds) {
      byWindowAppId.putIfAbsent(normalizedAppId(id), () => application);
    }
  }
  final sorted = windows.toList()..sort((a, b) => a.id.compareTo(b.id));
  final groups = <String, List<TaskbarWindow>>{};
  final owners = <String, TaskbarApplication?>{};
  for (final window in sorted) {
    final id = normalizedAppId(window.appId);
    final owner = byAppId[id] ?? byWindowAppId[id];
    // Windows without an application id must not merge into one icon.
    final key = owner != null
        ? normalizedAppId(owner.appId)
        : id.isEmpty
        ? 'window:${window.id}'
        : id;
    owners[key] = owner;
    groups.putIfAbsent(key, () => <TaskbarWindow>[]).add(window);
  }

  final entries = <TaskbarEntry>[];
  final placed = <String>{};
  TaskbarEntry? pinnedEntry(String app, String pin) {
    final key = normalizedAppId(app);
    final application = byAppId[key];
    if (application == null || !placed.add(key)) return null;
    return TaskbarEntry(
      key: key,
      name: application.name,
      iconAppId: application.appId,
      launchId: application.id,
      pinned: true,
      windows: List.unmodifiable(groups[key] ?? const <TaskbarWindow>[]),
      pin: pin,
    );
  }

  for (final pin in pins) {
    final folder = folderApps(pin);
    final apps = [
      for (final app in folder.isEmpty ? [pin] : folder) ?pinnedEntry(app, pin),
    ];
    if (apps.length < 2) {
      entries.addAll(apps);
      continue;
    }
    entries.add(
      TaskbarEntry(
        key: pin,
        name: apps.map((app) => app.name).join(', '),
        iconAppId: apps.first.iconAppId,
        launchId: null,
        pinned: true,
        windows: List.unmodifiable(apps.expand((app) => app.windows)),
        pin: pin,
        apps: List.unmodifiable(apps),
      ),
    );
  }
  for (final MapEntry(:key, value: group) in groups.entries) {
    if (!placed.add(key)) continue;
    final owner = owners[key];
    entries.add(
      TaskbarEntry(
        key: key,
        name: owner?.name ?? group.first.title,
        iconAppId: owner?.appId ?? group.first.appId,
        launchId: owner?.id,
        pinned: false,
        windows: List.unmodifiable(group),
      ),
    );
  }
  return List.unmodifiable(entries);
}

/// Opens, brings forward or minimizes; several windows take turns.
TaskbarAction? taskbarClick(TaskbarEntry entry) {
  final windows = entry.windows;
  if (windows.isEmpty) {
    final id = entry.launchId;
    return id == null ? null : LaunchEntry(id);
  }
  final active = windows.indexWhere((window) => window.active);
  if (windows.length == 1) {
    return active == 0
        ? MinimizeEntryWindow(windows.first.id)
        : ActivateEntryWindow(windows.first.id);
  }
  if (active >= 0) {
    return ActivateEntryWindow(windows[(active + 1) % windows.length].id);
  }
  final shown = windows.where((window) => !window.minimized);
  return ActivateEntryWindow((shown.isEmpty ? windows : shown).last.id);
}

/// Where a pin dragged from place [from] lands: over the middle of another it
/// joins that one ([onto]), between two it goes there. [position] counts in
/// places, [count] is how many pins there are.
({int to, int? onto}) pinDrop(
  int from,
  double position,
  int count, {
  required bool folders,
}) {
  final last = count - 1;
  final near = position.round();
  if (near < 0) return (to: 0, onto: null);
  if (near > last) return (to: last, onto: null);
  if (near == from) return (to: from, onto: null);
  if (!folders) return (to: near, onto: null);
  if ((position - near).abs() <= 0.3) return (to: from, onto: near);
  final to = position > from ? position.floor() : position.ceil();
  return (to: to.clamp(0, last), onto: null);
}
