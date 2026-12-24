import 'dart:io';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:flutter_test/flutter_test.dart';

DesktopApp _app(String id) => DesktopApp(
  id: id,
  name: id,
  exec: id,
  desktopPath: '/usr/share/applications/$id.desktop',
  categories: const <String>[],
);

HomeGridItem _item(String id) => HomeGridItem.app(_app(id));

List<String?> _ids(List<HomeGridItem?> slots) => [
  for (final item in slots) item?.id,
];

void main() {
  test('clearing home takes its apps and folders, not At a Glance', () {
    final clock = HomeGridItem.clock(colSpan: 5, rowSpan: 1);
    final folder = HomeGridItem.folder(
      id: 'f',
      name: 'F',
      apps: [_item('b'), _item('c')],
    );
    final cleared = HomeGridLayout.clearPages([
      clock,
      null,
      _item('a'),
      folder,
    ]);
    expect(cleared.slots, [clock, null, null, null]);
    expect(cleared.removed, {'a', 'b', 'c'});
  });

  const pageSize = 16;

  setUp(() => HomeGridLayout.columns = 4);

  group('folders', () {
    test('an app dropped on an app makes a folder in the target cell', () {
      final slots = [_item('a'), null, _item('b')];
      final next = HomeGridLayout.merge(
        slots,
        0,
        2,
        folderId: 'folder:x',
        folderName: 'Games',
      )!;
      expect(next[0], isNull);
      final folder = next[2]!;
      expect(folder.isFolder, isTrue);
      expect(folder.folderName, 'Games');
      expect(folder.folderApps.map((item) => item.id), ['app:b', 'app:a']);
    });

    test('an app dropped on a folder joins it at the end', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b')],
      );
      final next = HomeGridLayout.merge(
        [folder, _item('c')],
        1,
        0,
        folderId: 'folder:unused',
        folderName: 'unused',
      )!;
      expect(next[1], isNull);
      expect(next[0]!.id, 'folder:x');
      expect(next[0]!.folderApps.map((item) => item.id), [
        'app:a',
        'app:b',
        'app:c',
      ]);
    });

    test('widgets and folders never merge into anything', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b')],
      );
      final slots = [HomeGridItem.clock(), null, _item('c'), folder];
      expect(HomeGridLayout.canMerge(slots, 0, 2), isFalse);
      expect(HomeGridLayout.canMerge(slots, 3, 2), isFalse);
      expect(HomeGridLayout.canMerge(slots, 2, 0), isFalse);
      expect(HomeGridLayout.canMerge(slots, 2, 3), isTrue);
    });

    test('a folder left with one app becomes that app', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b')],
      );
      final next = HomeGridLayout.moveOutOfFolder(
        [folder],
        0,
        'app:a',
        5,
        pageSize,
      )!;
      expect(_ids(next), ['app:b', null, null, null, null, 'app:a']);
    });

    test('an app moved out of a folder takes the nearest free cell', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b'), _item('c')],
      );
      final next = HomeGridLayout.moveOutOfFolder(
        [folder, _item('d'), null],
        0,
        'app:c',
        1,
        pageSize,
      )!;
      expect(_ids(next), ['folder:x', 'app:d', 'app:c']);
      expect(next[0]!.folderApps.length, 2);
    });

    test('an app moves from one folder into another', () {
      final first = HomeGridItem.folder(
        id: 'folder:1',
        name: 'One',
        apps: [_item('a'), _item('b'), _item('c')],
      );
      final second = HomeGridItem.folder(
        id: 'folder:2',
        name: 'Two',
        apps: [_item('d'), _item('e')],
      );
      final next = HomeGridLayout.moveFromFolderInto(
        [first, second],
        0,
        'app:a',
        1,
        folderId: 'folder:3',
        folderName: 'Three',
      )!;
      expect(next[0]!.folderApps.map((item) => item.id), ['app:b', 'app:c']);
      expect(next[1]!.folderApps.map((item) => item.id), [
        'app:d',
        'app:e',
        'app:a',
      ]);
    });

    test('reordering keeps every app', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b'), _item('c')],
      );
      final next = HomeGridLayout.reorderFolder([folder], 0, 'app:a', 2)!;
      expect(next[0]!.folderApps.map((item) => item.id), [
        'app:b',
        'app:c',
        'app:a',
      ]);
    });

    test('folder contents count as grid applications', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b')],
      );
      expect(
        HomeGridLayout.appsIn([HomeGridItem.clock(), folder, null, _item('c')])
            .map((item) => item.id),
        ['app:a', 'app:b', 'app:c'],
      );
    });
  });

  group('saved layouts', () {
    test('restore folders, drop missing apps and dissolve a lone app', () {
      final slots = HomeGridLayout.initialSlotsForApps(
        [_app('a'), _app('b'), _app('c'), _app('d')],
        const [],
        const [
          HomeLayoutSlot(id: 'widget:clock', colSpan: 2, rowSpan: 1),
          null,
          HomeLayoutSlot(
            id: 'folder:x',
            name: 'Tools',
            children: ['app:a', 'app:b'],
          ),
          HomeLayoutSlot(
            id: 'folder:y',
            name: 'Gone',
            children: ['app:c', 'app:uninstalled'],
          ),
        ],
      );
      expect(_ids(slots), ['widget:clock', null, 'folder:x', 'app:c', 'app:d']);
      expect(slots[2]!.folderName, 'Tools');
    });

    test('a refresh removes uninstalled apps from folders', () {
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b'), _item('c')],
      );
      final slots = HomeGridLayout.refreshSlotsForApps(
        [folder],
        [_app('a'), _app('c')],
        const [],
      );
      expect(slots.single!.folderApps.map((item) => item.id), [
        'app:a',
        'app:c',
      ]);
    });
  });

  group('orientations', () {
    test('a reflow keeps the order and fits every item in its page', () {
      HomeGridLayout.columns = 6;
      final slots = [
        _item('a'),
        null,
        null,
        null,
        HomeGridItem.clock(colSpan: 4, rowSpan: 3),
        null,
        null,
        null,
        _item('b'),
      ];
      final next = HomeGridLayout.reflowSlots(slots, 18);
      // The widget covers cells 1-4, 7-10 and 13-16 of the first page.
      expect(_ids(next).take(6), [
        'app:a',
        'widget:clock',
        null,
        null,
        null,
        'app:b',
      ]);
      expect(next.skip(6), everyElement(isNull));
      expect([next[1]!.colSpan, next[1]!.rowSpan], [4, 3]);
    });

    test('a reflow shrinks a widget taller than the page', () {
      HomeGridLayout.columns = 6;
      final next = HomeGridLayout.reflowSlots([
        HomeGridItem.clock(colSpan: 2, rowSpan: 3),
      ], 12);
      expect([next[0]!.colSpan, next[0]!.rowSpan], [2, 2]);
    });

    test('each orientation saves its own layout', () async {
      final home = await Directory.systemTemp.createTemp('home-layout');
      addTearDown(() => home.delete(recursive: true));
      final repository = HomeLayoutRepository(
        paths: RuntimePaths(environment: {'HOME': home.path}),
      );
      final folder = HomeGridItem.folder(
        id: 'folder:x',
        name: 'Tools',
        apps: [_item('a'), _item('b')],
      );
      await repository.saveLayouts(
        HomeSavedLayouts(
          layouts: {
            HomeOrientation.portrait: [
              HomeLayoutSlot.of(HomeGridItem.clock(rowSpan: 2)),
              null,
              HomeLayoutSlot.of(folder),
              HomeLayoutSlot.of(
                HomeGridItem.widget(
                  const HomeWidget(
                    id: 7,
                    provider: 'com.example/.Clock',
                    label: 'Clock',
                    maxColSpan: 5,
                  ),
                  colSpan: 3,
                  rowSpan: 2,
                ),
              ),
            ],
            HomeOrientation.landscape: [HomeLayoutSlot.of(_item('c'))],
          },
        ),
      );

      final saved = await repository.readSavedLayouts();
      expect(saved.unassigned, isNull);
      final portrait = saved.layouts[HomeOrientation.portrait]!;
      expect([portrait[0]!.id, portrait[0]!.rowSpan], ['widget:clock', 2]);
      expect(portrait[1], isNull);
      expect(portrait[2]!.children, ['app:a', 'app:b']);
      expect((portrait[3]!.colSpan, portrait[3]!.rowSpan), (3, 2));
      expect(portrait[3]!.widget!.id, 7);
      expect(portrait[3]!.widget!.maxColSpan, 5);
      expect(saved.layouts[HomeOrientation.landscape]!.single!.id, 'app:c');
    });

    test('a layout from before orientations belongs to none yet', () async {
      final home = await Directory.systemTemp.createTemp('home-layout');
      addTearDown(() => home.delete(recursive: true));
      final paths = RuntimePaths(environment: {'HOME': home.path});
      await (await paths.layoutFile()).writeAsString(
        '{"version": 3, "slots": ["app:a", null]}',
      );

      final saved = await HomeLayoutRepository(paths: paths).readSavedLayouts();
      expect(saved.layouts, isEmpty);
      expect([for (final slot in saved.unassigned!) slot?.id], ['app:a', null]);
    });
  });

  group('push reorder', () {
    test('pushDirectionsForOffset pushes away from the held side', () {
      // Finger on left of target -> delta.dx > 0 -> push right.
      expect(
        HomeGridLayout.pushDirectionsForOffset(const Offset(20, 5)).first,
        (1, 0),
      );
      // Finger on right of target -> delta.dx < 0 -> push left.
      expect(
        HomeGridLayout.pushDirectionsForOffset(const Offset(-20, 5)).first,
        (-1, 0),
      );
      // Finger above target -> delta.dy > 0 -> push down.
      expect(
        HomeGridLayout.pushDirectionsForOffset(const Offset(5, 20)).first,
        (0, 1),
      );
      // Finger below target -> delta.dy < 0 -> push up.
      expect(
        HomeGridLayout.pushDirectionsForOffset(const Offset(5, -20)).first,
        (0, -1),
      );
    });

    test('push direction follows held side rather than origin cell', () {
      // Grid 4x4: A at 0, B at 1, C at 2 empty, row 1 empty.
      final slots = [_item('a'), _item('b'), null, null];
      // Drag A (from 0) onto B (at 1), holding on the LEFT side of B -> push B RIGHT to 2.
      final pushRight = HomeGridLayout.moveSlot(
        slots,
        0,
        1,
        pageSize,
        preferredDirections: HomeGridLayout.pushDirectionsForOffset(
          const Offset(20, 0),
        ),
      )!;
      expect(_ids(pushRight), [null, 'app:a', 'app:b', null]);

      // Drag A (from 0) onto B (at 1), holding on the RIGHT side of B -> push B LEFT to 0.
      final pushLeft = HomeGridLayout.moveSlot(
        slots,
        0,
        1,
        pageSize,
        preferredDirections: HomeGridLayout.pushDirectionsForOffset(
          const Offset(-20, 0),
        ),
      )!;
      expect(_ids(pushLeft), ['app:b', 'app:a', null, null]);

      // Drag A (from 0) onto B (at 1), holding ABOVE B -> push B DOWN to 5.
      final pushDown = HomeGridLayout.moveSlot(
        slots,
        0,
        1,
        pageSize,
        preferredDirections: HomeGridLayout.pushDirectionsForOffset(
          const Offset(0, 20),
        ),
      )!;
      expect(pushDown[0], isNull);
      expect(pushDown[1]!.id, 'app:a');
      expect(pushDown[5]!.id, 'app:b');
    });

    test('chains multiple items along the push direction', () {
      // A at 4 (row 1 col 0), B at 1, C at 2, col 3 empty.
      final slots = <HomeGridItem?>[
        null,
        _item('b'),
        _item('c'),
        null,
        _item('a'),
      ];
      final next = HomeGridLayout.moveSlot(
        slots,
        4,
        1,
        pageSize,
        preferredDirections: const [(1, 0)],
      )!;
      expect(_ids(next).take(5), [null, 'app:a', 'app:b', 'app:c', null]);
    });

    test('falls back when primary direction hits grid edge', () {
      // B at col 0 (index 0), A at index 5. Pushing left hits edge -> falls back to down.
      final slots = <HomeGridItem?>[
        _item('b'),
        null,
        null,
        null,
        null,
        _item('a'),
      ];
      final next = HomeGridLayout.moveSlot(
        slots,
        5,
        0,
        pageSize,
        preferredDirections: const [(-1, 0), (0, 1)],
      )!;
      expect(next[0]!.id, 'app:a');
      expect(next[4]!.id, 'app:b');
      expect(next[5], isNull);
    });

    test('apps cannot drop onto or push the At a Glance clock', () {
      // Clock spans row 0 (indices 0..3), B at 4 (row 1 col 0), A at 8 (row 2 col 0).
      final slots = <HomeGridItem?>[
        HomeGridItem.clock(colSpan: 4, rowSpan: 1),
        null,
        null,
        null,
        _item('b'),
        null,
        null,
        null,
        _item('a'),
      ];
      // Dropping directly onto row 0 is rejected.
      expect(
        HomeGridLayout.pushReorderSolution(
          slots,
          _item('a'),
          1,
          pageSize,
          fromIndex: 8,
          columns: 4,
        ),
        isNull,
      );
      // Pushing B upward from row 1 into row 0 cannot displace the clock; it
      // falls back to pushing B right instead.
      final next = HomeGridLayout.moveSlot(
        slots,
        8,
        4,
        pageSize,
        columns: 4,
        preferredDirections: const [(0, -1), (1, 0)],
      )!;
      expect(next[0]!.id, HomeGridItem.clockId);
      expect(next[4]!.id, 'app:a');
      expect(next[5]!.id, 'app:b');
    });
  });

  group('resizing', () {
    test('a widget grows leftward by moving its anchor', () {
      final slots = [null, HomeGridItem.clock()];
      final next = HomeGridLayout.resizeSlot(slots, 1, 0, 3, 1, pageSize)!;
      expect(next[1], isNull);
      expect(next[0]!.colSpan, 3);
    });

    test('a widget cannot grow over another item or off its page', () {
      final slots = [_item('a'), HomeGridItem.clock()];
      expect(
        HomeGridLayout.canResizeSlot(slots, 1, 0, 3, 1, pageSize),
        isFalse,
      );
      expect(HomeGridLayout.canResizeSlot(slots, 1, 1, 3, 1, pageSize), isTrue);
      expect(
        HomeGridLayout.canResizeSlot(slots, 1, 1, 3, 4, pageSize),
        isFalse,
      );
    });
  });

  group('widgets', () {
    const clock = HomeWidget(
      id: 7,
      provider: 'com.example/.Clock',
      label: 'Clock',
      minColSpan: 2,
      maxColSpan: 5,
      maxRowSpan: 6,
    );

    test('survive saving, loading and an app refresh', () async {
      final item = HomeGridItem.widget(clock, colSpan: 3, rowSpan: 2);
      final slots = HomeGridLayout.initialSlotsForApps(const [], const [], [
        HomeLayoutSlot(id: HomeGridItem.clockId, colSpan: 5, rowSpan: 1),
        for (var i = 1; i < 5; i++) null,
        HomeLayoutSlot(
          id: item.id,
          colSpan: 3,
          rowSpan: 2,
          widget: HomeWidget.fromJson(clock.toJson()),
        ),
      ]);
      final loaded = HomeGridLayout.refreshSlotsForApps(
        slots,
        const [],
        const [],
      )[5]!;
      expect((loaded.colSpan, loaded.rowSpan), (3, 2));
      expect((loaded.minColSpan, loaded.maxRowSpan), (2, 6));
      expect(loaded.widget!.package, 'com.example');
    });

    test('shrink to a grid smaller than they ask for', () {
      final placed = HomeGridLayout.placeItemOnPage(
        const [],
        HomeGridItem.widget(clock, colSpan: 9, rowSpan: 9),
        0,
        pageSize,
      );
      expect(placed.index, 0);
      final item = placed.slots[0]!;
      expect((item.colSpan, item.rowSpan), (4, 4));
    });

    test('land on the first free cells and leave by Remove', () {
      HomeGridLayout.columns = 5;
      final slots = [HomeGridItem.clock(colSpan: 5)];
      final placed = HomeGridLayout.placeItemOnPage(
        slots,
        HomeGridItem.widget(clock, colSpan: 5, rowSpan: 6),
        0,
        30,
      );
      // Six rows do not fit under the clock's: a new page.
      expect(placed.index, 30);
      expect(HomeGridLayout.anchorForCell(59, placed.slots), 30);
      final gone = HomeGridLayout.removeFromHome(
        placed.slots,
        const [],
        'androidwidget:7',
      )!;
      expect(gone.slots[30], isNull);
      expect(gone.removed, isEmpty);
      expect(
        HomeGridLayout.removeFromHome(slots, const [], HomeGridItem.clockId),
        isNull,
      );
    });

    test('take the place of the one Android had yet to make', () {
      HomeGridLayout.columns = 5;
      final slots = <HomeGridItem?>[
        null,
        HomeGridItem.widget(clock.withId(-3), colSpan: 3, rowSpan: 2),
      ];
      final made = HomeGridLayout.replaceWidget(slots, -3, clock)!;
      expect(made[1]!.id, 'androidwidget:7');
      expect((made[1]!.colSpan, made[1]!.rowSpan), (3, 2));
      expect(HomeGridLayout.replaceWidget(made, -3, clock), isNull);
    });

    test('resize within their own limits', () {
      HomeGridLayout.columns = 5;
      final slots = <HomeGridItem?>[
        HomeGridItem.widget(clock, colSpan: 3, rowSpan: 1),
      ];
      expect(HomeGridLayout.canResizeSlot(slots, 0, 0, 1, 1, 30), isFalse);
      final tall = HomeGridLayout.resizeSlot(slots, 0, 0, 5, 6, 30)!;
      expect((tall[0]!.colSpan, tall[0]!.rowSpan), (5, 6));
      expect(tall[0]!.widget, same(clock));
    });
  });

  group('At a Glance', () {
    test('off leaves its row free, and on moves what is there aside', () {
      final clock = HomeGridItem.clock(colSpan: 4, rowSpan: 1);
      final slots = HomeGridLayout.placeItemAt(
        [null, null, null, null, _item('a')],
        0,
        clock,
      );
      final off = HomeGridLayout.withoutClock(slots);
      expect(off.take(4), everyElement(isNull));
      expect(off[4]?.id, 'app:a');

      off[1] = _item('b');
      final on = HomeGridLayout.withClockOnTop(off, pageSize);
      expect(on[0]?.id, HomeGridItem.clockId);
      expect(on[0]?.colSpan, 4);
      expect(on[4]?.id, 'app:a');
      expect(on.where((item) => item?.id == 'app:b'), hasLength(1));
      expect(on.indexWhere((item) => item?.id == 'app:b'), greaterThan(4));
    });

    test('a full page sends the first row to the next one', () {
      final full = [for (var i = 0; i < pageSize; i++) _item('$i')];
      final on = HomeGridLayout.withClockOnTop(full, pageSize);
      expect(on[0]?.id, HomeGridItem.clockId);
      expect(HomeGridLayout.appsIn(on), hasLength(pageSize));
      expect(on.indexWhere((item) => item?.id == 'app:0'), pageSize);
    });

    test('a saved clock stays away while it is off', () {
      final slots = HomeGridLayout.initialSlotsForApps(const [], const [], [
        const HomeLayoutSlot(id: HomeGridItem.clockId, colSpan: 4, rowSpan: 1),
      ], showClock: false);
      expect(slots.whereType<HomeGridItem>(), isEmpty);
    });
  });
}
