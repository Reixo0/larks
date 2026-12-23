import 'dart:io';

import '../runtime_paths.dart';
import 'application_recents_file.dart';

export 'application_recents_file.dart';

abstract interface class ApplicationRecentsStore {
  Future<ApplicationRecents> read();

  Future<void> save(ApplicationRecents recents);
}

class ApplicationRecentsRepository implements ApplicationRecentsStore {
  const ApplicationRecentsRepository({required this.paths});

  final RuntimePaths paths;

  @override
  Future<ApplicationRecents> read() async {
    try {
      final file = await paths.applicationRecentsFile();
      if (!await file.exists()) {
        return noApplicationRecents;
      }
      return decodeApplicationRecents(await file.readAsString());
    } on Object {
      return noApplicationRecents;
    }
  }

  @override
  Future<void> save(ApplicationRecents recents) async {
    try {
      final file = await paths.applicationRecentsFile();
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        '${encodeApplicationRecents(recents)}\n',
        flush: true,
      );
      await temporary.rename(file.path);
    } on Object {
      // Recency is a best-effort enhancement; launching remains authoritative.
    }
  }
}
