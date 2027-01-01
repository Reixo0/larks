part of 'larks_wire.dart';

// flat_buffers 25.9.23's Dart writeListOfStructs() does not pre-align the
// vector. Without this padding, the trailing fields of one region are read as
// fields of a neighbour, so z/flags migrate between windows. All three wire
// structs are 8-byte aligned and have sizes that are multiples of that
// alignment.
class _AlignedInputLayoutObjectBuilder extends fb.ObjectBuilder {
  _AlignedInputLayoutObjectBuilder({
    required this.epoch,
    required this.flags,
    required this.shellRegions,
    required this.windows,
    required this.visibleSurfaceIds,
    required this.softwareKeyboardRegions,
    required this.edgeSwipeRegions,
  });

  final int epoch;
  final int flags;
  final List<generated.WireRectObjectBuilder> shellRegions;
  final List<generated.InputWindowRegionObjectBuilder> windows;
  final List<int> visibleSurfaceIds;
  final List<generated.WireRectObjectBuilder> softwareKeyboardRegions;

  /// Omitted when empty, so layouts without edge swipes keep their encoding.
  final List<generated.EdgeSwipeRegionObjectBuilder> edgeSwipeRegions;

  @override
  int finish(fb.Builder builder) {
    final shellRegionsOffset = _writeAlignedStructVector(builder, shellRegions);
    final windowsOffset = _writeAlignedStructVector(builder, windows);
    final visibleSurfaceIdsOffset = _writeAlignedUint64Vector(
      builder,
      visibleSurfaceIds,
    );
    final softwareKeyboardRegionsOffset = _writeAlignedStructVector(
      builder,
      softwareKeyboardRegions,
    );
    final edgeSwipeRegionsOffset = edgeSwipeRegions.isEmpty
        ? null
        : _writeAlignedStructVector(builder, edgeSwipeRegions);
    builder.startTable(edgeSwipeRegionsOffset == null ? 6 : 7);
    builder.addUint64(0, epoch);
    builder.addUint32(1, flags);
    builder.addOffset(2, shellRegionsOffset);
    builder.addOffset(3, windowsOffset);
    builder.addOffset(4, visibleSurfaceIdsOffset);
    builder.addOffset(5, softwareKeyboardRegionsOffset);
    builder.addOffset(6, edgeSwipeRegionsOffset);
    return builder.endTable();
  }

  @override
  Uint8List toBytes([String? fileIdentifier]) {
    final builder = fb.Builder(deduplicateTables: false);
    builder.finish(finish(builder), fileIdentifier);
    return builder.buffer;
  }
}

// flat_buffers 25.9.23 has the same length-prefix alignment bug for generated
// List<int> int64 vectors. Keep the setting request strict-verifier compatible
// instead of weakening native verification for all Flutter messages.
class _AlignedSystemBarRequestObjectBuilder extends fb.ObjectBuilder {
  _AlignedSystemBarRequestObjectBuilder({
    required this.side,
    required this.monitorIds,
    required this.systemBarThickness,
    required this.maximizePadding,
    required this.oppositeBarThickness,
  });

  final generated.SystemBarSide side;
  final List<int> monitorIds;
  final double systemBarThickness;
  final double maximizePadding;
  final double oppositeBarThickness;

  @override
  int finish(fb.Builder builder) {
    final monitorIdsOffset = _writeAlignedInt64Vector(builder, monitorIds);
    builder.startTable(14);
    builder.addUint8(0, generated.WindowRequestKind.ConfigureSystemBar.value);
    builder.addUint8(5, side.value);
    builder.addOffset(6, monitorIdsOffset);
    builder.addFloat64(10, systemBarThickness);
    builder.addFloat64(11, maximizePadding);
    // Left out while there is none, as before there was such a bar.
    if (oppositeBarThickness > 0) {
      builder.addFloat64(13, oppositeBarThickness);
    }
    return builder.endTable();
  }

  @override
  Uint8List toBytes([String? fileIdentifier]) {
    final builder = fb.Builder(deduplicateTables: false);
    builder.finish(finish(builder), fileIdentifier);
    return builder.buffer;
  }
}

int _writeAlignedStructVector(
  fb.Builder builder,
  List<fb.ObjectBuilder> values,
) {
  builder.pad((-builder.offset) & 7);
  return builder.writeListOfStructs(values);
}

// flat_buffers 25.9.23 aligns writeListUint64()'s 32-bit length prefix rather
// than its first 64-bit element. Build the vector backwards with the public
// scalar API so native verifiers see a specification-compliant alignment.
int _writeAlignedUint64Vector(fb.Builder builder, List<int> values) {
  builder.pad((-builder.offset) & 7);
  for (var index = values.length - 1; index >= 0; index -= 1) {
    builder.putUint64(values[index]);
  }
  return builder.endStructVector(values.length);
}

int _writeAlignedInt64Vector(fb.Builder builder, List<int> values) {
  builder.pad((-builder.offset) & 7);
  for (var index = values.length - 1; index >= 0; index -= 1) {
    builder.putInt64(values[index]);
  }
  return builder.endStructVector(values.length);
}

generated.WireRectObjectBuilder _rectBuilder(Rect rect) {
  return generated.WireRectObjectBuilder(
    x: rect.left,
    y: rect.top,
    width: rect.width,
    height: rect.height,
  );
}

generated.ShortcutBindingObjectBuilder _shortcutBindingBuilder(
  LarksShortcutBinding binding,
) {
  return switch (binding.target) {
    LarksShortcutPluginActionTarget(:final id) =>
      generated.ShortcutBindingObjectBuilder(
        shortcut: binding.shortcut,
        targetType: generated.ShortcutTargetTypeId.ShortcutPluginActionTarget,
        target: generated.ShortcutPluginActionTargetObjectBuilder(id: id),
      ),
    LarksShortcutActionTarget(:final action) =>
      generated.ShortcutBindingObjectBuilder(
        shortcut: binding.shortcut,
        targetType: generated.ShortcutTargetTypeId.ShortcutLarksActionTarget,
        target: generated.ShortcutLarksActionTargetObjectBuilder(
          action: _shortcutActionToWire(action),
        ),
      ),
    LarksShortcutSpawnTarget(:final command, :final desktopFileId) =>
      generated.ShortcutBindingObjectBuilder(
        shortcut: binding.shortcut,
        targetType: generated.ShortcutTargetTypeId.ShortcutSpawnTarget,
        target: generated.ShortcutSpawnTargetObjectBuilder(
          command: command,
          desktopFileId: desktopFileId,
        ),
      ),
    LarksShortcutSpawnShTarget(:final command) =>
      generated.ShortcutBindingObjectBuilder(
        shortcut: binding.shortcut,
        targetType: generated.ShortcutTargetTypeId.ShortcutSpawnShTarget,
        target: generated.ShortcutSpawnShTargetObjectBuilder(command: command),
      ),
  };
}

LarksShortcutBinding? _decodeShortcutBinding(
  generated.ShortcutBinding binding,
) {
  final shortcut = binding.shortcut;
  if (shortcut == null || !_validShortcutWireString(shortcut)) {
    return null;
  }
  final target = binding.target;
  return switch ((binding.targetType, target)) {
    (
      generated.ShortcutTargetTypeId.ShortcutPluginActionTarget,
      generated.ShortcutPluginActionTarget(id: final id?),
    )
        when _validShortcutWireString(id) =>
      LarksShortcutBinding(
        shortcut: shortcut,
        target: LarksShortcutPluginActionTarget(id),
      ),
    (
      generated.ShortcutTargetTypeId.ShortcutLarksActionTarget,
      generated.ShortcutLarksActionTarget(:final action),
    ) =>
      LarksShortcutBinding(
        shortcut: shortcut,
        target: LarksShortcutActionTarget(_shortcutActionFromWire(action)),
      ),
    (
      generated.ShortcutTargetTypeId.ShortcutSpawnTarget,
      generated.ShortcutSpawnTarget(
        command: final command?,
        desktopFileId: final desktopFileId,
      ),
    )
        when command.isNotEmpty &&
            command.length <= _maxShortcutCommandArguments &&
            command.every(
              (argument) =>
                  _validShortcutWireString(argument, emptyAllowed: true),
            ) &&
            command.first.isNotEmpty &&
            (desktopFileId == null || _validDesktopFileId(desktopFileId)) =>
      LarksShortcutBinding(
        shortcut: shortcut,
        target: LarksShortcutSpawnTarget(command, desktopFileId: desktopFileId),
      ),
    (
      generated.ShortcutTargetTypeId.ShortcutSpawnShTarget,
      generated.ShortcutSpawnShTarget(command: final command?),
    )
        when _validShortcutWireString(command) =>
      LarksShortcutBinding(
        shortcut: shortcut,
        target: LarksShortcutSpawnShTarget(command),
      ),
    _ => null,
  };
}

generated.ShortcutActionKind _shortcutActionToWire(LarksShortcutAction action) {
  return switch (action) {
    LarksShortcutAction.shutdown => generated.ShortcutActionKind.Shutdown,
    LarksShortcutAction.openApplications =>
      generated.ShortcutActionKind.OpenApplications,
    LarksShortcutAction.openDashboard =>
      generated.ShortcutActionKind.OpenDashboard,
    LarksShortcutAction.openOverview =>
      generated.ShortcutActionKind.OpenOverview,
    LarksShortcutAction.resizeGrowWidth =>
      generated.ShortcutActionKind.ResizeGrowWidth,
    LarksShortcutAction.resizeShrinkWidth =>
      generated.ShortcutActionKind.ResizeShrinkWidth,
    LarksShortcutAction.resizeGrowHeight =>
      generated.ShortcutActionKind.ResizeGrowHeight,
    LarksShortcutAction.resizeShrinkHeight =>
      generated.ShortcutActionKind.ResizeShrinkHeight,
    LarksShortcutAction.resetWindowHeight =>
      generated.ShortcutActionKind.ResetWindowHeight,
    LarksShortcutAction.resetWindowWidth =>
      generated.ShortcutActionKind.ResetWindowWidth,
    LarksShortcutAction.toggleVerticalMaximize =>
      generated.ShortcutActionKind.ToggleVerticalMaximize,
    LarksShortcutAction.windowSwitcher =>
      generated.ShortcutActionKind.WindowSwitcher,
    LarksShortcutAction.openClipboard =>
      generated.ShortcutActionKind.OpenClipboard,
    LarksShortcutAction.captureRegion =>
      generated.ShortcutActionKind.CaptureRegion,
    LarksShortcutAction.closeWindow => generated.ShortcutActionKind.CloseWindow,
    LarksShortcutAction.minimizeWindow =>
      generated.ShortcutActionKind.MinimizeWindow,
    LarksShortcutAction.minimizeAllWindows =>
      generated.ShortcutActionKind.MinimizeAllWindows,
    LarksShortcutAction.toggleMaximize =>
      generated.ShortcutActionKind.ToggleMaximize,
    LarksShortcutAction.toggleFullscreen =>
      generated.ShortcutActionKind.ToggleFullscreen,
    LarksShortcutAction.toggleWindowAlwaysOnTop =>
      generated.ShortcutActionKind.ToggleWindowAlwaysOnTop,
    LarksShortcutAction.releasePointer =>
      generated.ShortcutActionKind.ReleasePointer,
    LarksShortcutAction.lockScreen => generated.ShortcutActionKind.LockScreen,
    LarksShortcutAction.volumeUp => generated.ShortcutActionKind.VolumeUp,
    LarksShortcutAction.volumeDown => generated.ShortcutActionKind.VolumeDown,
    LarksShortcutAction.volumeMute => generated.ShortcutActionKind.VolumeMute,
    LarksShortcutAction.brightnessUp =>
      generated.ShortcutActionKind.BrightnessUp,
    LarksShortcutAction.brightnessDown =>
      generated.ShortcutActionKind.BrightnessDown,
    LarksShortcutAction.nextKeyboardLayout =>
      generated.ShortcutActionKind.NextKeyboardLayout,
    LarksShortcutAction.previousKeyboardLayout =>
      generated.ShortcutActionKind.PreviousKeyboardLayout,
    LarksShortcutAction.openSettings =>
      generated.ShortcutActionKind.OpenSettings,
    LarksShortcutAction.focusLeft => generated.ShortcutActionKind.FocusLeft,
    LarksShortcutAction.focusRight => generated.ShortcutActionKind.FocusRight,
    LarksShortcutAction.focusUp => generated.ShortcutActionKind.FocusUp,
    LarksShortcutAction.focusDown => generated.ShortcutActionKind.FocusDown,
    LarksShortcutAction.previousWorkspace =>
      generated.ShortcutActionKind.PreviousWorkspace,
    LarksShortcutAction.nextWorkspace =>
      generated.ShortcutActionKind.NextWorkspace,
    LarksShortcutAction.moveToPreviousWorkspace =>
      generated.ShortcutActionKind.MoveToPreviousWorkspace,
    LarksShortcutAction.moveToNextWorkspace =>
      generated.ShortcutActionKind.MoveToNextWorkspace,
    LarksShortcutAction.switchWorkspace1 =>
      generated.ShortcutActionKind.SwitchWorkspace1,
    LarksShortcutAction.switchWorkspace2 =>
      generated.ShortcutActionKind.SwitchWorkspace2,
    LarksShortcutAction.switchWorkspace3 =>
      generated.ShortcutActionKind.SwitchWorkspace3,
    LarksShortcutAction.switchWorkspace4 =>
      generated.ShortcutActionKind.SwitchWorkspace4,
    LarksShortcutAction.switchWorkspace5 =>
      generated.ShortcutActionKind.SwitchWorkspace5,
    LarksShortcutAction.switchWorkspace6 =>
      generated.ShortcutActionKind.SwitchWorkspace6,
    LarksShortcutAction.switchWorkspace7 =>
      generated.ShortcutActionKind.SwitchWorkspace7,
    LarksShortcutAction.switchWorkspace8 =>
      generated.ShortcutActionKind.SwitchWorkspace8,
    LarksShortcutAction.switchWorkspace9 =>
      generated.ShortcutActionKind.SwitchWorkspace9,
    LarksShortcutAction.moveToWorkspace1 =>
      generated.ShortcutActionKind.MoveToWorkspace1,
    LarksShortcutAction.moveToWorkspace2 =>
      generated.ShortcutActionKind.MoveToWorkspace2,
    LarksShortcutAction.moveToWorkspace3 =>
      generated.ShortcutActionKind.MoveToWorkspace3,
    LarksShortcutAction.moveToWorkspace4 =>
      generated.ShortcutActionKind.MoveToWorkspace4,
    LarksShortcutAction.moveToWorkspace5 =>
      generated.ShortcutActionKind.MoveToWorkspace5,
    LarksShortcutAction.moveToWorkspace6 =>
      generated.ShortcutActionKind.MoveToWorkspace6,
    LarksShortcutAction.moveToWorkspace7 =>
      generated.ShortcutActionKind.MoveToWorkspace7,
    LarksShortcutAction.moveToWorkspace8 =>
      generated.ShortcutActionKind.MoveToWorkspace8,
    LarksShortcutAction.moveToWorkspace9 =>
      generated.ShortcutActionKind.MoveToWorkspace9,
  };
}

LarksShortcutAction _shortcutActionFromWire(
  generated.ShortcutActionKind action,
) {
  return switch (action) {
    generated.ShortcutActionKind.Shutdown => LarksShortcutAction.shutdown,
    generated.ShortcutActionKind.OpenApplications =>
      LarksShortcutAction.openApplications,
    generated.ShortcutActionKind.OpenDashboard =>
      LarksShortcutAction.openDashboard,
    generated.ShortcutActionKind.OpenOverview =>
      LarksShortcutAction.openOverview,
    generated.ShortcutActionKind.ResizeGrowWidth =>
      LarksShortcutAction.resizeGrowWidth,
    generated.ShortcutActionKind.ResizeShrinkWidth =>
      LarksShortcutAction.resizeShrinkWidth,
    generated.ShortcutActionKind.ResizeGrowHeight =>
      LarksShortcutAction.resizeGrowHeight,
    generated.ShortcutActionKind.ResizeShrinkHeight =>
      LarksShortcutAction.resizeShrinkHeight,
    generated.ShortcutActionKind.ResetWindowHeight =>
      LarksShortcutAction.resetWindowHeight,
    generated.ShortcutActionKind.ResetWindowWidth =>
      LarksShortcutAction.resetWindowWidth,
    generated.ShortcutActionKind.ToggleVerticalMaximize =>
      LarksShortcutAction.toggleVerticalMaximize,
    generated.ShortcutActionKind.WindowSwitcher =>
      LarksShortcutAction.windowSwitcher,
    generated.ShortcutActionKind.OpenClipboard =>
      LarksShortcutAction.openClipboard,
    generated.ShortcutActionKind.CaptureRegion =>
      LarksShortcutAction.captureRegion,
    generated.ShortcutActionKind.CloseWindow => LarksShortcutAction.closeWindow,
    generated.ShortcutActionKind.MinimizeWindow =>
      LarksShortcutAction.minimizeWindow,
    generated.ShortcutActionKind.MinimizeAllWindows =>
      LarksShortcutAction.minimizeAllWindows,
    generated.ShortcutActionKind.ToggleMaximize =>
      LarksShortcutAction.toggleMaximize,
    generated.ShortcutActionKind.ToggleFullscreen =>
      LarksShortcutAction.toggleFullscreen,
    generated.ShortcutActionKind.ToggleWindowAlwaysOnTop =>
      LarksShortcutAction.toggleWindowAlwaysOnTop,
    generated.ShortcutActionKind.ReleasePointer =>
      LarksShortcutAction.releasePointer,
    generated.ShortcutActionKind.LockScreen => LarksShortcutAction.lockScreen,
    generated.ShortcutActionKind.VolumeUp => LarksShortcutAction.volumeUp,
    generated.ShortcutActionKind.VolumeDown => LarksShortcutAction.volumeDown,
    generated.ShortcutActionKind.VolumeMute => LarksShortcutAction.volumeMute,
    generated.ShortcutActionKind.BrightnessUp =>
      LarksShortcutAction.brightnessUp,
    generated.ShortcutActionKind.BrightnessDown =>
      LarksShortcutAction.brightnessDown,
    generated.ShortcutActionKind.NextKeyboardLayout =>
      LarksShortcutAction.nextKeyboardLayout,
    generated.ShortcutActionKind.PreviousKeyboardLayout =>
      LarksShortcutAction.previousKeyboardLayout,
    generated.ShortcutActionKind.OpenSettings =>
      LarksShortcutAction.openSettings,
    generated.ShortcutActionKind.FocusLeft => LarksShortcutAction.focusLeft,
    generated.ShortcutActionKind.FocusRight => LarksShortcutAction.focusRight,
    generated.ShortcutActionKind.FocusUp => LarksShortcutAction.focusUp,
    generated.ShortcutActionKind.FocusDown => LarksShortcutAction.focusDown,
    generated.ShortcutActionKind.PreviousWorkspace =>
      LarksShortcutAction.previousWorkspace,
    generated.ShortcutActionKind.NextWorkspace =>
      LarksShortcutAction.nextWorkspace,
    generated.ShortcutActionKind.MoveToPreviousWorkspace =>
      LarksShortcutAction.moveToPreviousWorkspace,
    generated.ShortcutActionKind.MoveToNextWorkspace =>
      LarksShortcutAction.moveToNextWorkspace,
    generated.ShortcutActionKind.SwitchWorkspace1 =>
      LarksShortcutAction.switchWorkspace1,
    generated.ShortcutActionKind.SwitchWorkspace2 =>
      LarksShortcutAction.switchWorkspace2,
    generated.ShortcutActionKind.SwitchWorkspace3 =>
      LarksShortcutAction.switchWorkspace3,
    generated.ShortcutActionKind.SwitchWorkspace4 =>
      LarksShortcutAction.switchWorkspace4,
    generated.ShortcutActionKind.SwitchWorkspace5 =>
      LarksShortcutAction.switchWorkspace5,
    generated.ShortcutActionKind.SwitchWorkspace6 =>
      LarksShortcutAction.switchWorkspace6,
    generated.ShortcutActionKind.SwitchWorkspace7 =>
      LarksShortcutAction.switchWorkspace7,
    generated.ShortcutActionKind.SwitchWorkspace8 =>
      LarksShortcutAction.switchWorkspace8,
    generated.ShortcutActionKind.SwitchWorkspace9 =>
      LarksShortcutAction.switchWorkspace9,
    generated.ShortcutActionKind.MoveToWorkspace1 =>
      LarksShortcutAction.moveToWorkspace1,
    generated.ShortcutActionKind.MoveToWorkspace2 =>
      LarksShortcutAction.moveToWorkspace2,
    generated.ShortcutActionKind.MoveToWorkspace3 =>
      LarksShortcutAction.moveToWorkspace3,
    generated.ShortcutActionKind.MoveToWorkspace4 =>
      LarksShortcutAction.moveToWorkspace4,
    generated.ShortcutActionKind.MoveToWorkspace5 =>
      LarksShortcutAction.moveToWorkspace5,
    generated.ShortcutActionKind.MoveToWorkspace6 =>
      LarksShortcutAction.moveToWorkspace6,
    generated.ShortcutActionKind.MoveToWorkspace7 =>
      LarksShortcutAction.moveToWorkspace7,
    generated.ShortcutActionKind.MoveToWorkspace8 =>
      LarksShortcutAction.moveToWorkspace8,
    generated.ShortcutActionKind.MoveToWorkspace9 =>
      LarksShortcutAction.moveToWorkspace9,
  };
}

LarksShortcutInputKind _shortcutInputKindFromWire(
  generated.ShortcutInputKind kind,
) {
  return switch (kind) {
    generated.ShortcutInputKind.Key => LarksShortcutInputKind.key,
    generated.ShortcutInputKind.Gesture => LarksShortcutInputKind.gesture,
  };
}

LarksShortcutInputCategory _shortcutInputCategoryFromWire(
  generated.ShortcutInputCategory category,
) {
  return switch (category) {
    generated.ShortcutInputCategory.Modifier =>
      LarksShortcutInputCategory.modifier,
    generated.ShortcutInputCategory.Navigation =>
      LarksShortcutInputCategory.navigation,
    generated.ShortcutInputCategory.Editing =>
      LarksShortcutInputCategory.editing,
    generated.ShortcutInputCategory.Punctuation =>
      LarksShortcutInputCategory.punctuation,
    generated.ShortcutInputCategory.$Function =>
      LarksShortcutInputCategory.function,
    generated.ShortcutInputCategory.Media => LarksShortcutInputCategory.media,
    generated.ShortcutInputCategory.Hardware =>
      LarksShortcutInputCategory.hardware,
    generated.ShortcutInputCategory.Special =>
      LarksShortcutInputCategory.special,
    generated.ShortcutInputCategory.Gesture =>
      LarksShortcutInputCategory.gesture,
  };
}

bool _validShortcutWireString(String value, {bool emptyAllowed = false}) {
  final bytes = utf8.encode(value);
  return (emptyAllowed || bytes.isNotEmpty) &&
      bytes.length <= larksWireMaxStringLength &&
      !bytes.contains(0);
}

bool _validDesktopFileId(String value) {
  return _validShortcutWireString(value) &&
      value.endsWith('.desktop') &&
      !value.contains('/');
}

bool _validShortcutBindingWire(
  LarksShortcutBinding binding, {
  bool emptyShortcutAllowed = false,
}) {
  if (!_validShortcutWireString(
    binding.shortcut,
    emptyAllowed: emptyShortcutAllowed,
  )) {
    return false;
  }
  return switch (binding.target) {
    LarksShortcutPluginActionTarget(:final id) =>
      id.length <= 256 &&
          !id.startsWith('native.') &&
          RegExp(r'^[a-z0-9_]+\.[A-Za-z0-9_.-]+$').hasMatch(id),
    LarksShortcutActionTarget() => true,
    LarksShortcutSpawnTarget(:final command, :final desktopFileId) =>
      command.length <= _maxShortcutCommandArguments &&
          command.every(
            (argument) =>
                _validShortcutWireString(argument, emptyAllowed: true),
          ) &&
          (desktopFileId == null || _validDesktopFileId(desktopFileId)),
    LarksShortcutSpawnShTarget(:final command) => _validShortcutWireString(
      command,
      emptyAllowed: true,
    ),
  };
}

bool _validRect(Rect rect) {
  return rect.left.isFinite &&
      rect.top.isFinite &&
      rect.width.isFinite &&
      rect.height.isFinite &&
      rect.width > 0.0 &&
      rect.height > 0.0;
}

bool _validWindowGeometry(Rect rect) {
  return _validRect(rect) &&
      rect.left >= 0.0 &&
      rect.top >= 0.0 &&
      rect.left <= 16384.0 &&
      rect.top <= 16384.0 &&
      rect.width >= 64.0 &&
      rect.height >= 64.0 &&
      rect.width <= 16384.0 &&
      rect.height <= 16384.0 &&
      rect.right.isFinite &&
      rect.bottom.isFinite &&
      rect.right <= 0x7fffffff &&
      rect.bottom <= 0x7fffffff;
}

bool _nativePayloadType(generated.PayloadTypeId type) {
  return type == generated.PayloadTypeId.WindowSnapshot ||
      type == generated.PayloadTypeId.DisplayLayout ||
      type == generated.PayloadTypeId.WindowResponse ||
      type == generated.PayloadTypeId.WindowEvent ||
      type == generated.PayloadTypeId.ShellAction ||
      type == generated.PayloadTypeId.PluginActionInvocation ||
      type == generated.PayloadTypeId.CursorShape ||
      type == generated.PayloadTypeId.CursorState ||
      type == generated.PayloadTypeId.CursorPosition ||
      type == generated.PayloadTypeId.TextInputState ||
      type == generated.PayloadTypeId.TextPrediction ||
      type == generated.PayloadTypeId.DesktopNotificationEvent ||
      type == generated.PayloadTypeId.SettingsResponse ||
      type == generated.PayloadTypeId.XEmbedTrayEvent;
}

LarksSurfaceLayer _decodeSurfaceLayer(generated.SurfaceLayer layer) {
  return LarksSurfaceLayer(
    surfaceId: layer.surfaceId,
    parentSurfaceId: layer.parentSurfaceId,
    popupRootSurfaceId: layer.popupRootSurfaceId,
    role: switch (layer.role) {
      generated.SurfaceRole.Subsurface => LarksSurfaceRole.subsurface,
      generated.SurfaceRole.Popup => LarksSurfaceRole.popup,
      generated.SurfaceRole.Root => LarksSurfaceRole.root,
    },
    textureId: layer.textureId,
    width: layer.width,
    height: layer.height,
    surfaceX: layer.surfaceX,
    surfaceY: layer.surfaceY,
    surfaceWidth: layer.surfaceWidth,
    surfaceHeight: layer.surfaceHeight,
    textureSourceX: layer.textureSourceX,
    textureSourceY: layer.textureSourceY,
    textureSourceWidth: layer.textureSourceWidth,
    textureSourceHeight: layer.textureSourceHeight,
    transform: layer.transform,
    scale120: layer.scale120,
    compositionOrder: layer.compositionOrder,
    opacity: layer.opacity,
    opaque: layer.opaque,
    windowGeometry: _decodeSurfaceWindowGeometry(layer),
  );
}

/// Only a non-empty geometry inside the surface can restrict its materials;
/// anything else conservatively treats the complete surface as visible.
Rect? _decodeSurfaceWindowGeometry(generated.SurfaceLayer layer) {
  final geometry = layer.windowGeometry;
  if (geometry == null) {
    return null;
  }
  final rect = Rect.fromLTWH(
    geometry.x,
    geometry.y,
    geometry.width,
    geometry.height,
  );
  final surface = Rect.fromLTWH(0, 0, layer.surfaceWidth, layer.surfaceHeight);
  return _validRect(rect) &&
          rect.left >= 0 &&
          rect.top >= 0 &&
          rect.right <= surface.right &&
          rect.bottom <= surface.bottom
      ? rect
      : null;
}

bool _validXkbName(String value, {required bool emptyAllowed}) {
  final bytes = value.codeUnits;
  return (emptyAllowed || bytes.isNotEmpty) &&
      bytes.length <= 64 &&
      bytes.every(
        (byte) =>
            (byte >= 0x30 && byte <= 0x39) ||
            (byte >= 0x41 && byte <= 0x5a) ||
            (byte >= 0x61 && byte <= 0x7a) ||
            byte == 0x5f ||
            byte == 0x2b ||
            byte == 0x2d,
      );
}

bool _validXkbOption(String value) {
  if (value.isEmpty || value.length > 64) {
    return false;
  }
  return _validXkbName(value.replaceAll(':', ''), emptyAllowed: false);
}

bool _finiteWindow(LarksWindow window) {
  return (window.clientTexture == null ||
          (window.clientTexture!.isValid &&
              window.contentKind == LarksWindowContentKind.surfaceTree)) &&
      window.surfaceX.isFinite &&
      window.surfaceY.isFinite &&
      window.surfaceWidth.isFinite &&
      window.surfaceHeight.isFinite &&
      window.textureSourceX.isFinite &&
      window.textureSourceY.isFinite &&
      window.textureSourceWidth.isFinite &&
      window.textureSourceHeight.isFinite &&
      window.geometryX.isFinite &&
      window.geometryY.isFinite &&
      window.geometryWidth.isFinite &&
      window.geometryHeight.isFinite &&
      window.contentX.isFinite &&
      window.contentY.isFinite &&
      window.contentWidth.isFinite &&
      window.contentHeight.isFinite &&
      window.opacity.isFinite &&
      window.opacity >= 0.0 &&
      window.opacity <= 1.0 &&
      (window.pet == null ||
          (window.pet!.anchor.isFinite &&
              (window.pet!.held?.share.isFinite ?? true))) &&
      (window.surfaceLayers.isEmpty ||
          (window.contentWidth > 0.0 && window.contentHeight > 0.0));
}

bool _validSurfaceLayer(LarksSurfaceLayer layer) {
  final hasTexture = layer.textureId > 0;
  return layer.surfaceId > 0 &&
      layer.surfaceX.isFinite &&
      layer.surfaceY.isFinite &&
      layer.surfaceWidth.isFinite &&
      layer.surfaceHeight.isFinite &&
      layer.textureSourceX.isFinite &&
      layer.textureSourceY.isFinite &&
      layer.textureSourceWidth.isFinite &&
      layer.textureSourceHeight.isFinite &&
      layer.opacity.isFinite &&
      layer.opacity >= 0.0 &&
      layer.opacity <= 1.0 &&
      layer.surfaceWidth > 0.0 &&
      layer.surfaceHeight > 0.0 &&
      (!hasTexture ||
          (layer.width > 0 &&
              layer.height > 0 &&
              layer.textureSourceWidth > 0.0 &&
              layer.textureSourceHeight > 0.0));
}

int _compareInputWindows(InputWindowRegion left, InputWindowRegion right) {
  final zOrder = right.z.compareTo(left.z);
  return zOrder != 0
      ? zOrder
      : right.targetSurfaceId.compareTo(left.targetSurfaceId);
}

bool _inputWindowsAreOrdered(List<InputWindowRegion> windows) {
  for (var index = 1; index < windows.length; index += 1) {
    if (_compareInputWindows(windows[index - 1], windows[index]) > 0) {
      return false;
    }
  }
  return true;
}
