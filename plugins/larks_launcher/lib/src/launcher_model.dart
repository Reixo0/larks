/// The launcher's logic without Flutter, so `dart test` can run it.
library;

/// The applications [query] finds, best first: a name that starts with it, a
/// word of the name that does, a name that holds it, then other metadata.
/// Applications of one rank keep their order in [applications]. An empty
/// query finds everything.
List<T> searchApplications<T>(
  List<T> applications,
  String query, {
  required String Function(T) name,
  required String Function(T) searchableText,
}) {
  final wanted = query.trim().toLowerCase();
  if (wanted.isEmpty) return applications;
  final ranks = List.generate(4, (_) => <T>[]);
  for (final application in applications) {
    final title = name(application).toLowerCase();
    if (title.startsWith(wanted)) {
      ranks[0].add(application);
    } else if (title.split(_wordBreak).any((word) => word.startsWith(wanted))) {
      ranks[1].add(application);
    } else if (title.contains(wanted)) {
      ranks[2].add(application);
    } else if (searchableText(application).contains(wanted)) {
      ranks[3].add(application);
    }
  }
  return [for (final rank in ranks) ...rank];
}

final _wordBreak = RegExp(r'[\s\-_.:()]+');

/// The first [count] of [recentIds] that are still installed.
List<T> recentApplications<T>(
  List<T> applications,
  List<String> recentIds,
  int count, {
  required String Function(T) id,
}) {
  final byId = {
    for (final application in applications) id(application): application,
  };
  return [for (final recent in recentIds.toSet()) ?byId[recent]]
      .take(count)
      .toList(growable: false);
}

/// The group an application belongs to, by its desktop file's [categories].
/// The more telling ones win: a mail program is `Office;Network;Email`.
String launcherCategoryOf(List<String> categories, {required bool android}) {
  for (final MapEntry(key: group, value: names) in _categoryNames.entries) {
    if (categories.any(names.contains)) return group;
  }
  return android ? 'android' : 'other';
}

const _categoryNames = <String, Set<String>>{
  'games': {'Game', 'Emulator'},
  'communication': {
    'Telephony',
    'InstantMessaging',
    'Email',
    'Chat',
    'ContactManagement',
    'VideoConference',
  },
  'development': {'Development', 'IDE'},
  'photos': {'Graphics', 'Photography'},
  'media': {'AudioVideo', 'Audio', 'Video', 'Music'},
  'productivity': {'Office', 'Finance', 'Calendar', 'Education'},
  'system': {'System', 'Settings'},
  'internet': {'Network', 'WebBrowser'},
  'utilities': {'Utility'},
};

/// [applications] in the groups of [order], without the empty ones.
List<({String category, List<T> applications})> launcherGroups<T>(
  List<T> applications,
  List<String> order, {
  required String Function(T) categoryOf,
}) {
  final groups = {for (final name in order) name: <T>[]};
  for (final application in applications) {
    (groups[categoryOf(application)] ?? groups[order.last]!).add(application);
  }
  return [
    for (final MapEntry(:key, :value) in groups.entries)
      if (value.isNotEmpty) (category: key, applications: value),
  ];
}

enum LauncherMove { left, right, up, down, next, previous }

/// A block of tiles in rows of [columns].
typedef LauncherSection = ({int count, int columns});

/// The tiles as the arrow keys see them: every section starts a row of its
/// own, and positions count through all of them.
class LauncherGrid {
  const LauncherGrid(this.sections);

  final List<LauncherSection> sections;

  int get length => sections.fold(0, (total, section) => total + section.count);

  /// The section, row in it and column of [position].
  ({int section, int row, int column}) placeOf(int position) {
    var rest = position;
    for (final (index, section) in sections.indexed) {
      if (rest < section.count) {
        return (
          section: index,
          row: rest ~/ section.columns,
          column: rest % section.columns,
        );
      }
      rest -= section.count;
    }
    throw RangeError.index(position, sections, 'position', null, length);
  }

  /// Where [move] leads from [current]. With nothing selected any move picks
  /// the first tile. The arrows stop at the edges, Tab goes round.
  int? move(int? current, LauncherMove move) {
    if (length == 0) return null;
    if (current == null || current >= length) {
      return move == LauncherMove.previous ? length - 1 : 0;
    }
    return switch (move) {
      LauncherMove.left => current > 0 ? current - 1 : 0,
      LauncherMove.right => current < length - 1 ? current + 1 : current,
      LauncherMove.next => (current + 1) % length,
      LauncherMove.previous => (current - 1) % length,
      LauncherMove.up => _vertical(current, -1),
      LauncherMove.down => _vertical(current, 1),
    };
  }

  int _vertical(int current, int step) {
    final place = placeOf(current);
    var section = place.section;
    var row = place.row + step;
    if (row < 0 || row >= _rows(section)) {
      do {
        section += step;
        if (section < 0 || section >= sections.length) return current;
      } while (sections[section].count == 0);
      row = step < 0 ? _rows(section) - 1 : 0;
    }
    final (:count, :columns) = sections[section];
    final wanted = row * columns + place.column.clamp(0, columns - 1);
    var first = 0;
    for (var i = 0; i < section; i++) {
      first += sections[i].count;
    }
    // The row's last tile when it is shorter.
    return first + (wanted < count ? wanted : count - 1);
  }

  int _rows(int section) =>
      (sections[section].count + sections[section].columns - 1) ~/
      sections[section].columns;
}

/// Applications kept together, by their IDs.
typedef FolderApps = ({String name, List<String> apps});

/// The folders with at least two applications that are [installed], by name,
/// each with its position in [folders]; the rest stay loose.
({List<({int index, List<String> apps})> folders, Set<String> kept})
shownFolders(List<FolderApps> folders, bool Function(String id) installed) {
  final shown =
      <({int index, List<String> apps})>[
        for (final (index, folder) in folders.indexed)
          if (folder.apps.where(installed).toList() case final apps
              when apps.length > 1)
            (index: index, apps: apps),
      ]..sort(
        (a, b) => folders[a.index].name.toLowerCase().compareTo(
          folders[b.index].name.toLowerCase(),
        ),
      );
  return (folders: shown, kept: {for (final folder in shown) ...folder.apps});
}

/// [app] dropped on the loose application [onto]: a new folder, last.
List<FolderApps> folderMade(
  List<FolderApps> folders,
  String app,
  String onto,
  String name,
) => app == onto
    ? folders
    : [
        ...folderWithout(folderWithout(folders, app), onto),
        (name: name, apps: [onto, app]),
      ];

/// [app] put at the end of the folder at [index].
List<FolderApps> folderJoined(
  List<FolderApps> folders,
  String app,
  int index,
) => _tidy([
  for (final (at, folder) in folders.indexed)
    (
      name: folder.name,
      apps: [...folder.apps.where((id) => id != app), if (at == index) app],
    ),
]);

/// Without [app]; a folder left with one application comes apart.
List<FolderApps> folderWithout(List<FolderApps> folders, String app) => _tidy([
  for (final folder in folders)
    (name: folder.name, apps: [...folder.apps.where((id) => id != app)]),
]);

/// [app] takes the place of [other] in the folder they share.
List<FolderApps> folderMoved(
  List<FolderApps> folders,
  String app,
  String other,
) => [
  for (final folder in folders)
    if (app != other &&
        folder.apps.contains(app) &&
        folder.apps.contains(other))
      (
        name: folder.name,
        apps: [...folder.apps]
          ..remove(app)
          ..insert(folder.apps.indexOf(other), app),
      )
    else
      folder,
];

/// Renames the folder at [index]; a blank name changes nothing.
List<FolderApps> folderRenamed(
  List<FolderApps> folders,
  int index,
  String name,
) => name.trim().isEmpty
    ? folders
    : [
        for (final (at, folder) in folders.indexed)
          at == index ? (name: name.trim(), apps: folder.apps) : folder,
      ];

List<FolderApps> _tidy(List<FolderApps> folders) => [
  for (final folder in folders)
    if (folder.apps.length > 1) folder,
];
