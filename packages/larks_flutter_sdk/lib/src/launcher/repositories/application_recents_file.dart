import 'dart:convert';

const int applicationRecentEntryLimit = 8;
const int _maximumEntryIdLength = 4096;

/// What the recents file says: the entries, the latest first, and when each
/// was last opened, in milliseconds since the epoch. Phone Settings reads it
/// too, for its Apps page.
typedef ApplicationRecents = ({List<String> entries, Map<String, int> times});

const ApplicationRecents noApplicationRecents = (
  entries: <String>[],
  times: <String, int>{},
);

ApplicationRecents decodeApplicationRecents(String text) {
  final decoded = jsonDecode(text);
  if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
    return noApplicationRecents;
  }
  final times = decoded['times'];
  return (
    entries: _normalizeEntries(decoded['entries']),
    times: <String, int>{
      if (times is Map<String, dynamic>)
        for (final MapEntry(:key, :value) in times.entries)
          if (value is int) key: value,
    },
  );
}

String encodeApplicationRecents(ApplicationRecents recents) {
  final entries = _normalizeEntries(recents.entries);
  return jsonEncode(<String, Object>{
    'version': 1,
    'entries': entries,
    'times': <String, int>{
      for (final entry in entries) entry: ?recents.times[entry],
    },
  });
}

List<String> _normalizeEntries(Object? value) {
  if (value is! List) {
    return const <String>[];
  }
  final seen = <String>{};
  final entries = <String>[];
  for (final candidate in value) {
    if (candidate is! String ||
        candidate.isEmpty ||
        candidate.length > _maximumEntryIdLength ||
        !seen.add(candidate)) {
      continue;
    }
    entries.add(candidate);
    if (entries.length == applicationRecentEntryLimit) {
      break;
    }
  }
  return List<String>.unmodifiable(entries);
}
