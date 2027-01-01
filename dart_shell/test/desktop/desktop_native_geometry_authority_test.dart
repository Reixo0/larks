import 'package:larks_desktop/src/desktop/desktop_workspace.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

LarksWindow nativeWindow({
  required String objectKind,
  required Rect geometry,
  required bool fullscreen,
  int objectId = 7,
  int? transientParentObjectId,
  bool maximized = false,
  LarksWindowContentKind contentKind = LarksWindowContentKind.surfaceTree,
}) {
  return LarksWindow(
    objectId: objectId,
    objectKind: objectKind,
    surfaceId: objectId + 10,
    windowId: objectId + 20,
    textureId: objectId + 30,
    title: 'Protocol client',
    appId: 'protocol.client',
    width: geometry.width.round(),
    height: geometry.height.round(),
    surfaceX: 0,
    surfaceY: 0,
    surfaceWidth: geometry.width,
    surfaceHeight: geometry.height,
    textureSourceX: 0,
    textureSourceY: 0,
    textureSourceWidth: geometry.width,
    textureSourceHeight: geometry.height,
    geometryX: geometry.left,
    geometryY: geometry.top,
    geometryWidth: geometry.width,
    geometryHeight: geometry.height,
    monitorId: 1,
    transientParentObjectId: transientParentObjectId,
    maximized: maximized,
    fullscreen: fullscreen,
    transform: 0,
    scale120: 120,
    contentKind: contentKind,
  );
}

void main() {
  test('placement events retain immutable prior workspace snapshots', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final workspace = container.read(desktopWorkspaceProvider.notifier);
    final window = nativeWindow(
      objectKind: 'xdg',
      geometry: const Rect.fromLTWH(100, 80, 900, 700),
      fullscreen: false,
    );
    workspace.syncWindows(
      [window],
      const Size(1920, 1080),
      1,
      snapshotSequence: 1,
    );
    final before = container.read(desktopWorkspaceProvider);
    final original = before.placements[window.objectId]!;
    expect(
      workspace.applyNativePlacement(
        window.objectId,
        LarksWindowPlacementEvent(
          sequence: 2,
          windowId: window.windowId,
          contentRect: const Rect.fromLTWH(100, 80, 1000, 750),
          monitorId: 1,
          workspaceId: 1,
          phase: LarksWindowPlacementPhase.update,
          change: LarksWindowPlacementChange.resize,
        ),
      ),
      isTrue,
    );
    final after = container.read(desktopWorkspaceProvider);
    expect(identical(before.placements[window.objectId], original), isTrue);
    expect(
      after.placements[window.objectId]!.contentRect,
      const Rect.fromLTWH(100, 80, 1000, 750),
    );
    expect(after.inputLayoutRevision, before.inputLayoutRevision + 1);
    expect(() => after.placements.clear(), throwsUnsupportedError);
    expect(identical(after.activeWorkspaces, before.activeWorkspaces), isTrue);
  });

  for (final objectKind in <String>['xdg', 'x11']) {
    test(
      '$objectKind startup-fullscreen action cannot block a later layout split',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final workspace = container.read(desktopWorkspaceProvider.notifier);
        const viewSize = Size(1920, 1080);
        const fullscreenGeometry = Rect.fromLTWH(0, 0, 1920, 1080);
        final fullscreen = nativeWindow(
          objectKind: objectKind,
          geometry: fullscreenGeometry,
          fullscreen: true,
        );

        workspace.syncWindows(
          <LarksWindow>[fullscreen],
          viewSize,
          1,
          snapshotSequence: 10,
        );

        expect(
          workspace.applyFlutterOwnedWindowAction(
            fullscreen,
            LarksWindowAction.restore,
            maximizeBounds: fullscreenGeometry,
            fullscreenBounds: fullscreenGeometry,
          ),
          isFalse,
        );
        expect(
          container.read(desktopWorkspaceProvider).placements[7]!.frame,
          fullscreenGeometry,
        );

        const tileGeometry = Rect.fromLTWH(10, 30, 900, 1000);
        workspace.syncWindows(
          <LarksWindow>[
            nativeWindow(
              objectKind: objectKind,
              geometry: tileGeometry,
              fullscreen: false,
            ),
          ],
          viewSize,
          1,
          snapshotSequence: 11,
        );

        final placement = container
            .read(desktopWorkspaceProvider)
            .placements[7]!;
        expect(placement.fullscreen, isFalse);
        expect(placement.contentRect, tileGeometry);
      },
    );
  }

  test('popup surfaces never enter the desktop placement stack', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final workspace = container.read(desktopWorkspaceProvider.notifier);

    workspace.syncWindows(
      <LarksWindow>[
        nativeWindow(
          objectKind: 'x11',
          geometry: const Rect.fromLTWH(240, 180, 320, 72),
          fullscreen: false,
          contentKind: LarksWindowContentKind.popupSurface,
        ),
      ],
      const Size(1920, 1080),
      1,
      snapshotSequence: 12,
    );

    expect(container.read(desktopWorkspaceProvider).placements, isEmpty);
  });

  test('activating a transient parent keeps its dialog above the family', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final workspace = container.read(desktopWorkspaceProvider.notifier);
    const viewSize = Size(1920, 1080);

    final parent = nativeWindow(
      objectKind: 'xdg',
      geometry: const Rect.fromLTWH(100, 80, 900, 700),
      fullscreen: false,
    );
    final dialog = nativeWindow(
      objectId: 8,
      objectKind: 'xdg',
      geometry: const Rect.fromLTWH(350, 260, 400, 260),
      fullscreen: false,
      transientParentObjectId: parent.objectId,
    );
    final unrelated = nativeWindow(
      objectId: 9,
      objectKind: 'xdg',
      geometry: const Rect.fromLTWH(1100, 100, 600, 600),
      fullscreen: false,
    );

    workspace.syncWindows(
      <LarksWindow>[parent, dialog, unrelated],
      viewSize,
      1,
      snapshotSequence: 13,
    );
    workspace.activate(parent.objectId);

    final placements = container.read(desktopWorkspaceProvider).placements;
    expect(
      placements[parent.objectId]!.z,
      greaterThan(placements[unrelated.objectId]!.z),
    );
    expect(
      placements[dialog.objectId]!.z,
      greaterThan(placements[parent.objectId]!.z),
    );
  });

  test('stacking maximize remains frameless', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final workspace = container.read(desktopWorkspaceProvider.notifier);
    const geometry = Rect.fromLTWH(8, 40, 1904, 1032);

    workspace.syncWindows(
      <LarksWindow>[
        nativeWindow(
          objectKind: 'xdg',
          geometry: geometry,
          fullscreen: false,
          maximized: true,
        ),
      ],
      const Size(1920, 1080),
      1,
      snapshotSequence: 25,
    );

    final placement = container.read(desktopWorkspaceProvider).placements[7]!;
    expect(placement.frame, geometry);
    expect(placement.drawsLiveServerFrame, isFalse);
    expect(placement.frameBorder, 0);
  });

  test('local maximize-fullscreen-maximize-restore is reversible', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final workspace = container.read(desktopWorkspaceProvider.notifier);
    const viewSize = Size(1920, 1080);
    const normal = Rect.fromLTWH(200, 120, 900, 700);
    const maximized = Rect.fromLTWH(8, 40, 1904, 1032);
    const fullscreen = Rect.fromLTWH(0, 0, 1920, 1080);
    final window = nativeWindow(
      objectKind: 'flutter',
      geometry: normal,
      fullscreen: false,
      contentKind: LarksWindowContentKind.localFlutter,
    );

    workspace.syncWindows(
      <LarksWindow>[window],
      viewSize,
      1,
      snapshotSequence: 27,
    );
    final normalFrame = container
        .read(desktopWorkspaceProvider)
        .placements[7]!
        .frame;
    workspace.applyFlutterOwnedWindowAction(
      window,
      LarksWindowAction.toggleMaximize,
      maximizeBounds: maximized,
      fullscreenBounds: fullscreen,
    );
    expect(
      workspace.applyFlutterOwnedWindowAction(
        window,
        LarksWindowAction.toggleFullscreen,
        maximizeBounds: maximized,
        fullscreenBounds: fullscreen,
      ),
      isTrue,
    );
    workspace.applyFlutterOwnedWindowAction(
      window,
      LarksWindowAction.toggleMaximize,
      maximizeBounds: maximized,
      fullscreenBounds: fullscreen,
    );

    var placement = container.read(desktopWorkspaceProvider).placements[7]!;
    expect(placement.fullscreen, isFalse);
    expect(placement.maximized, isTrue);
    expect(placement.frame, maximized);
    expect(placement.restoreFrame, normalFrame);

    workspace.applyFlutterOwnedWindowAction(
      window,
      LarksWindowAction.toggleMaximize,
      maximizeBounds: maximized,
      fullscreenBounds: fullscreen,
    );
    placement = container.read(desktopWorkspaceProvider).placements[7]!;
    expect(placement.fullscreen, isFalse);
    expect(placement.maximized, isFalse);
    expect(placement.frame, normalFrame);
  });

  test('only a begun move marks a window as actively dragged', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final workspace = container.read(desktopWorkspaceProvider.notifier);
    const viewSize = Size(3840, 1080);
    const initial = Rect.fromLTWH(100, 50, 600, 500);

    workspace.syncWindows(
      <LarksWindow>[
        nativeWindow(objectKind: 'xdg', geometry: initial, fullscreen: false),
      ],
      viewSize,
      1,
      snapshotSequence: 30,
    );

    for (final event in const <LarksWindowPlacementEvent>[
      LarksWindowPlacementEvent(
        sequence: 31,
        windowId: 27,
        contentRect: Rect.fromLTWH(2000, 50, 700, 500),
        monitorId: 1,
        workspaceId: 1,
        phase: LarksWindowPlacementPhase.begin,
        change: LarksWindowPlacementChange.resize,
      ),
      LarksWindowPlacementEvent(
        sequence: 32,
        windowId: 27,
        contentRect: Rect.fromLTWH(2000, 50, 750, 500),
        monitorId: 1,
        workspaceId: 1,
        phase: LarksWindowPlacementPhase.update,
        change: LarksWindowPlacementChange.resize,
      ),
      LarksWindowPlacementEvent(
        sequence: 33,
        windowId: 27,
        contentRect: Rect.fromLTWH(2050, 50, 750, 500),
        monitorId: 1,
        workspaceId: 1,
        phase: LarksWindowPlacementPhase.update,
        change: LarksWindowPlacementChange.move,
      ),
    ]) {
      expect(workspace.applyNativePlacement(7, event), isTrue);
      expect(
        container.read(desktopWorkspaceProvider).placements[7]!.dragging,
        isFalse,
      );
    }

    expect(
      workspace.applyNativePlacement(
        7,
        const LarksWindowPlacementEvent(
          sequence: 34,
          windowId: 27,
          contentRect: Rect.fromLTWH(2100, 50, 750, 500),
          monitorId: 1,
          workspaceId: 1,
          phase: LarksWindowPlacementPhase.begin,
          change: LarksWindowPlacementChange.move,
        ),
      ),
      isTrue,
    );
    expect(
      container.read(desktopWorkspaceProvider).placements[7]!.dragging,
      isTrue,
    );

    expect(
      workspace.applyNativePlacement(
        7,
        const LarksWindowPlacementEvent(
          sequence: 35,
          windowId: 27,
          contentRect: Rect.fromLTWH(2150, 50, 750, 500),
          monitorId: 1,
          workspaceId: 1,
          phase: LarksWindowPlacementPhase.end,
          change: LarksWindowPlacementChange.move,
        ),
      ),
      isTrue,
    );
    expect(
      container.read(desktopWorkspaceProvider).placements[7]!.dragging,
      isFalse,
    );
  });
}
