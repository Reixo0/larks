import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../launcher_providers.dart';
import '../repositories/application_recents_repository.dart';

String desktopApplicationRecentId(String desktopFileId) =>
    'desktop:$desktopFileId';

String localApplicationRecentId(String applicationId) => 'local:$applicationId';

final applicationRecentsStoreProvider = Provider<ApplicationRecentsStore>((
  ref,
) {
  return ApplicationRecentsRepository(paths: ref.watch(runtimePathsProvider));
});

final applicationRecentsProvider =
    NotifierProvider<ApplicationRecentsController, List<String>>(
      ApplicationRecentsController.new,
    );

class ApplicationRecentsController extends Notifier<List<String>> {
  Future<void> _writeQueue = Future<void>.value();
  int _mutationRevision = 0;
  final Map<String, int> _times = <String, int>{};
  bool _disposed = false;

  @override
  List<String> build() {
    _disposed = false;
    final store = ref.watch(applicationRecentsStoreProvider);
    final loadRevision = _mutationRevision;
    ref.onDispose(() => _disposed = true);
    unawaited(_load(store, loadRevision));
    return const <String>[];
  }

  void record(String entryId) {
    if (entryId.isEmpty || entryId.length > 4096) {
      return;
    }
    _times[entryId] = DateTime.now().millisecondsSinceEpoch;
    final next = _prioritize(entryId, state);
    _mutationRevision += 1;
    // The same app again: only its time is new, which nothing here shows.
    if (!listEquals(next, state)) {
      state = next;
    }
    _queueSave(ref.read(applicationRecentsStoreProvider), next);
  }

  Future<void> _load(ApplicationRecentsStore store, int loadRevision) async {
    final (entries: saved, :times) = await store.read();
    if (_disposed) {
      return;
    }
    for (final MapEntry(:key, :value) in times.entries) {
      _times.putIfAbsent(key, () => value);
    }
    if (_mutationRevision == loadRevision) {
      if (!listEquals(saved, state)) {
        state = saved;
      }
      return;
    }

    final merged = _mergeEntries(state, saved);
    if (!listEquals(merged, state)) {
      state = merged;
    }
    // Saved once more: what was opened before the times were read was saved
    // without them.
    _queueSave(store, merged);
  }

  void _queueSave(ApplicationRecentsStore store, List<String> entries) {
    final times = Map<String, int>.of(_times);
    _writeQueue = _writeQueue.then(
      (_) => store.save((entries: entries, times: times)),
    );
  }
}

List<String> _prioritize(String entryId, List<String> entries) {
  return _mergeEntries(<String>[entryId], entries);
}

List<String> _mergeEntries(List<String> first, List<String> second) {
  final seen = <String>{};
  final merged = <String>[];
  for (final entry in <String>[...first, ...second]) {
    if (!seen.add(entry)) {
      continue;
    }
    merged.add(entry);
    if (merged.length == applicationRecentEntryLimit) {
      break;
    }
  }
  return List<String>.unmodifiable(merged);
}
