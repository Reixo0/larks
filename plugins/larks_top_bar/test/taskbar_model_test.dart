import 'package:larks_flutter_sdk/taskbar_ids.dart';
import 'package:larks_top_bar/src/taskbar_model.dart';
import 'package:test/test.dart';

TaskbarApplication app(String id, {List<String> windows = const []}) => (
  id: 'desktop:$id',
  appId: id,
  name: id.toUpperCase(),
  windowAppIds: windows,
);

TaskbarWindow window(
  int id,
  String appId, {
  bool active = false,
  bool minimized = false,
}) => (
  id: id,
  appId: appId,
  title: 'title $id',
  active: active,
  minimized: minimized,
);

void main() {
  final apps = [
    app('files.desktop', windows: ['org.files']),
    app('web'),
  ];

  test('pins come first and keep their order, open apps follow', () {
    final entries = taskbarEntries(
      pins: ['web', 'files.desktop'],
      applications: [...apps, app('edit')],
      windows: [window(2, 'edit'), window(1, 'ORG.FILES')],
    );
    expect(entries.map((e) => e.key), ['web', 'files', 'edit']);
    expect(entries.map((e) => e.running), [false, true, true]);
    expect(entries.map((e) => e.pinned), [true, true, false]);
  });

  test('a removed or repeated pin shows nothing extra', () {
    final entries = taskbarEntries(
      pins: ['gone', 'web', 'web.desktop'],
      applications: apps,
      windows: const [],
    );
    expect(entries.map((e) => e.key), ['web']);
  });

  test('windows of one app share an icon, nameless windows do not', () {
    final entries = taskbarEntries(
      pins: const [],
      applications: apps,
      windows: [
        window(1, 'web'),
        window(2, ''),
        window(3, 'web'),
        window(4, ''),
      ],
    );
    expect(entries.map((e) => e.windows.length), [2, 1, 1]);
  });

  test('an unknown window keeps its own name and cannot be launched', () {
    final entry = taskbarEntries(
      pins: const [],
      applications: apps,
      windows: [window(7, 'mystery')],
    ).single;
    expect(entry.name, 'title 7');
    expect(entry.launchId, isNull);
  });

  TaskbarAction? click(List<TaskbarWindow> windows) => taskbarClick(
    taskbarEntries(pins: ['web'], applications: apps, windows: windows).first,
  );

  test('a click opens, brings forward, minimizes, then takes turns', () {
    expect((click([])! as LaunchEntry).launchId, 'desktop:web');
    expect((click([window(1, 'web')])! as ActivateEntryWindow).windowId, 1);
    expect(
      (click([window(1, 'web', active: true)])! as MinimizeEntryWindow)
          .windowId,
      1,
    );
    expect(
      (click([window(1, 'web'), window(2, 'web', active: true)])!
              as ActivateEntryWindow)
          .windowId,
      1,
    );
    expect(
      (click([window(1, 'web'), window(2, 'web', minimized: true)])!
              as ActivateEntryWindow)
          .windowId,
      1,
    );
  });

  test('a folder is one entry with the windows of all it holds', () {
    final entries = taskbarEntries(
      pins: ['folder:web|files.desktop', 'gone.desktop'],
      applications: apps,
      windows: [window(4, 'web', active: true)],
    );
    expect(entries, hasLength(1));
    expect(entries.single.apps.map((app) => app.key), ['web', 'files']);
    expect(entries.single.active, isTrue);
    expect(entries.single.pin, 'folder:web|files.desktop');
  });

  test('a folder with one application left shows that application', () {
    final entry = taskbarEntries(
      pins: ['folder:web|gone'],
      applications: apps,
      windows: const [],
    ).single;
    expect(entry.apps, isEmpty);
    expect(entry.key, 'web');
    expect(entry.pin, 'folder:web|gone');
  });

  test('pins move, join and leave folders', () {
    const pins = ['a', 'b', 'c', 'd'];
    expect(pinsMoved(pins, 'a', 'd'), ['b', 'c', 'a', 'd']);
    expect(pinsMoved(pins, 'a', null), ['b', 'c', 'd', 'a']);
    expect(pinsMoved(pins, 'd', 'a'), ['d', 'a', 'b', 'c']);
    final joined = pinsJoined(pins, 'a', 'c');
    expect(joined, ['b', 'folder:c|a', 'd']);
    expect(pinned(joined, 'A.desktop'), isTrue);
    expect(pinsJoined(joined, 'folder:c|a', 'd'), ['b', 'folder:d|c|a']);
    expect(pinsWithout(joined, 'a'), ['b', 'c', 'd']);
  });

  test('a dragged pin lands between others, or on the middle of one', () {
    expect(pinDrop(0, 2.1, 5, folders: true), (to: 0, onto: 2));
    expect(pinDrop(0, 2.5, 5, folders: true), (to: 2, onto: null));
    expect(pinDrop(4, 2.5, 5, folders: true), (to: 3, onto: null));
    expect(pinDrop(0, 2.1, 5, folders: false), (to: 2, onto: null));
    expect(pinDrop(1, 1.2, 5, folders: true), (to: 1, onto: null));
    expect(pinDrop(1, 9, 5, folders: true), (to: 4, onto: null));
    expect(pinDrop(1, -3, 5, folders: true), (to: 0, onto: null));
  });
}
