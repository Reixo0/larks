import 'dart:convert';
import 'dart:typed_data';

import 'package:flat_buffers/flat_buffers.dart' as fb;
import 'package:flutter/widgets.dart';

import 'package:larks_wire_protocol/larks_larks.wire_generated.dart'
    as generated;

import '../core/utf8_size.dart';
import '../input/input_layout.dart';
import '../models/display_layout.dart';
import '../models/larks_drag_icon.dart';
import '../models/larks_cursor_state.dart';
import '../models/desktop_notification.dart' as model;
import '../models/input_device_capabilities.dart';
import '../models/keyboard_configuration.dart';
import '../models/output_configuration.dart' show LarksOutputTransform;
import '../models/shortcut_configuration.dart';
import '../models/system_tray_item.dart' as tray_model;
import '../models/larks_pet.dart';
import '../models/larks_window.dart';
import '../models/larks_window_event.dart';

export 'package:larks_wire_protocol/larks_larks.wire_generated.dart';

part 'larks_wire_aligned_builders.dart';

const int larksWireVersion = 1;
const int larksWireMaxBytes = 1024 * 1024;
const int larksWireMaxWindows = 4096;
const int larksWireMaxRegions = 8192;
const int larksWireMaxSurfaces = 32768;
const int larksWireMaxStringLength = 4096;
const int larksWireMaxNotificationActions = 16;
const int larksWireMaxNotificationMessages = 5;
const int larksWireMaxNotificationImageBytes = 512 * 1024;
const int larksWireMaxTrayIconBytes = 512 * 1024;
const int larksWireMaxLocalAppIdBytes = 256;
const int larksWireMaxLocalWindowTitleBytes = 1024;
const int larksWireMaxSettingsDocumentBytes = 256 * 1024;
const double larksWireMaxSystemBarThickness = 512;
const double larksWireMaxMaximizePadding = 256;
const int _maxShortcutBindings = 256;
const int _maxShortcutInputs = 256;
const int _maxShortcutCommandArguments = 64;

const String larksWireToNativeChannel = 'larks/wire/to_native';
const String larksWireToFlutterChannel = 'larks/wire/to_flutter';

const int _inputLayoutKeyboardCapture = 1 << 0;
const int _inputLayoutExclusiveShell = 1 << 1;
const int _inputLayoutObserveClientPointerPresses = 1 << 2;
const int _inputLayoutHomeShown = 1 << 5;
const int _inputLayoutOverviewShown = 1 << 6;
const int _inputLayoutPresentationSpecified = 1 << 3;
const int _inputLayoutMobilePresentation = 1 << 4;
const int _inputWindowVisible = 1 << 0;
const int _inputWindowHitTestDisabled = 1 << 1;
const int _inputWindowGeometryLocked = 1 << 2;
const int _keyboardCtrl = 1 << 0;
const int _keyboardPressed = 1 << 1;
const int _keyboardReleased = 1 << 2;
const int _keyboardAlt = 1 << 3;
const int _keyboardShift = 1 << 4;
const int _placementPacketBytes = 80;
const int _dragIconPacketBytes = 128;
const int _placementPacketMagic = 0x504e4544; // DENP, little-endian.
const int _dragIconPacketMagic = 0x444e4544; // DEND, little-endian.
const int _structuredPacketMagic = 0x574e4544; // DENW, little-endian.

enum LarksKeyboardKeyPhase { tap, pressed, released }

bool isLarksPlacementPacket(ByteData? data) {
  return data != null &&
      data.lengthInBytes >= 4 &&
      data.getUint32(0, Endian.little) == _placementPacketMagic;
}

bool isLarksDragIconPacket(ByteData? data) {
  return data != null &&
      data.lengthInBytes >= 4 &&
      data.getUint32(0, Endian.little) == _dragIconPacketMagic;
}

class LarksDecodedEnvelope {
  const LarksDecodedEnvelope({
    required this.sequence,
    required this.requestId,
    required this.payloadType,
    required this.payload,
  });

  final int sequence;
  final int requestId;
  final generated.PayloadTypeId payloadType;
  final Object payload;
}

class LarksWireCodec {
  Map<int, LarksWindow>? _publishedWindows;
  List<LarksWindow>? _publishedWindowList;
  int _lastWindowSequence = 0;
  int _nextSequence = 1;
  int _lastPlacementSequence = 0;
  int _lastDragIconSequence = 0;
  int rejectedStructuredMessages = 0;
  int rejectedPlacementPackets = 0;
  int rejectedDragIconPackets = 0;

  Uint8List? encodePluginActionCatalog(
    int generation,
    List<Map<String, Object>> actions,
  ) => _encodeEnvelope(
    generated.PayloadTypeId.PluginActionCatalog,
    generated.PluginActionCatalogObjectBuilder(
      generation: generation,
      actionsJson: jsonEncode(actions),
    ),
  );

  /// The hold a pet the user drags takes if let go now, or none.
  Uint8List? encodePetHold(int petId, LarksPetHold? hold) {
    if (petId <= 0 ||
        (hold != null &&
            (hold.windowId <= 0 ||
                !hold.share.isFinite ||
                hold.share < 0.0 ||
                hold.share > 1.0))) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.PetRequest,
      generated.PetRequestObjectBuilder(
        kind: generated.PetRequestKind.Hold,
        petId: petId,
        windowId: hold?.windowId ?? 0,
        hold: hold?.hold.value ?? 0,
        share: hold?.share ?? 0.0,
      ),
    );
  }

  /// How fast a held pet moves on screen, in logical px/s.
  Uint8List? encodePetCarried(int petId, Offset velocity) {
    if (petId <= 0 || !velocity.isFinite) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.PetRequest,
      generated.PetRequestObjectBuilder(
        kind: generated.PetRequestKind.Carried,
        petId: petId,
        velocityX: velocity.dx,
        velocityY: velocity.dy,
      ),
    );
  }

  Uint8List? encodeThemeAccent(int argb) {
    if (argb < 0 || argb > 0xffffffff) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.ThemeState,
      generated.ThemeStateObjectBuilder(accentSrgb: argb & 0x00ffffff),
    );
  }

  Uint8List? encodeInputLayout(InputLayoutSnapshot snapshot) {
    if (snapshot.shellRegions.length > larksWireMaxRegions ||
        snapshot.softwareKeyboardRegions.length > larksWireMaxRegions ||
        snapshot.edgeSwipeRegions.length > larksWireMaxRegions ||
        snapshot.windows.length > larksWireMaxRegions ||
        snapshot.visibleSurfaceIds.length > larksWireMaxSurfaces ||
        snapshot.visibleSurfaceIds.any((surfaceId) => surfaceId <= 0)) {
      return null;
    }

    final shellRegions = <generated.WireRectObjectBuilder>[];
    for (final rect in snapshot.shellRegions) {
      if (!_validRect(rect)) {
        return null;
      }
      shellRegions.add(_rectBuilder(rect));
    }

    final softwareKeyboardRegions = <generated.WireRectObjectBuilder>[];
    for (final rect in snapshot.softwareKeyboardRegions) {
      if (!_validRect(rect)) {
        return null;
      }
      softwareKeyboardRegions.add(_rectBuilder(rect));
    }

    final edgeSwipeRegions = <generated.EdgeSwipeRegionObjectBuilder>[];
    for (final region in snapshot.edgeSwipeRegions) {
      if (!_validRect(region.rect)) {
        return null;
      }
      edgeSwipeRegions.add(
        generated.EdgeSwipeRegionObjectBuilder(
          rect: _rectBuilder(region.rect),
          edge: switch (region.edge) {
            InputEdge.left => generated.InputEdge.Left,
            InputEdge.right => generated.InputEdge.Right,
            InputEdge.top => generated.InputEdge.Top,
            InputEdge.bottom => generated.InputEdge.Bottom,
          },
        ),
      );
    }

    final orderedWindows = _inputWindowsAreOrdered(snapshot.windows)
        ? snapshot.windows
        : (snapshot.windows.toList(growable: false)
            ..sort(_compareInputWindows));
    final windows = <generated.InputWindowRegionObjectBuilder>[];
    for (final window in orderedWindows) {
      if (window.window.objectId <= 0 ||
          window.targetSurfaceId <= 0 ||
          window.window.windowId <= 0 ||
          !_validRect(window.rect) ||
          !_validRect(window.sourceRect)) {
        return null;
      }
      var flags = 0;
      if (window.visible) {
        flags |= _inputWindowVisible;
      }
      // Preserve the JSON protocol's safe default: a missing input flag means
      // the visible client is hit-testable. Only explicit opt-out sets a bit.
      if (!window.hitTest) {
        flags |= _inputWindowHitTestDisabled;
      }
      if (window.geometryLocked) {
        flags |= _inputWindowGeometryLocked;
      }
      windows.add(
        generated.InputWindowRegionObjectBuilder(
          objectId: window.window.objectId,
          surfaceId: window.targetSurfaceId,
          windowId: window.window.windowId,
          rect: _rectBuilder(window.rect),
          sourceRect: _rectBuilder(window.sourceRect),
          z: window.z,
          flags: flags,
        ),
      );
    }

    var flags = 0;
    if (snapshot.keyboardCapture) {
      flags |= _inputLayoutKeyboardCapture;
    }
    if (snapshot.exclusiveShellMode) {
      flags |= _inputLayoutExclusiveShell;
    }
    if (snapshot.observeClientPointerPresses) {
      flags |= _inputLayoutObserveClientPointerPresses;
    }
    if (snapshot.homeShown) {
      flags |= _inputLayoutHomeShown;
    }
    if (snapshot.overviewShown) {
      flags |= _inputLayoutOverviewShown;
    }
    if (snapshot.mobilePresentation case final mobile?) {
      flags |= _inputLayoutPresentationSpecified;
      if (mobile) {
        flags |= _inputLayoutMobilePresentation;
      }
    }

    return _encodeEnvelope(
      generated.PayloadTypeId.InputLayout,
      _AlignedInputLayoutObjectBuilder(
        epoch: snapshot.epoch,
        flags: flags,
        shellRegions: shellRegions,
        windows: windows,
        visibleSurfaceIds: snapshot.visibleSurfaceIds,
        softwareKeyboardRegions: softwareKeyboardRegions,
        edgeSwipeRegions: edgeSwipeRegions,
      ),
    );
  }

  Uint8List encodeWindowRequest(
    generated.WindowRequestKind kind, {
    int requestId = 0,
    int windowId = 0,
    Rect? geometry,
    String? appId,
    String? title,
    generated.SystemBarSide? systemBarSide,
    List<int>? systemBarMonitorIds,
    int flags = 0,
    int monitorId = -1,
    int workspaceId = 1,
  }) {
    return _encodeEnvelope(
      generated.PayloadTypeId.WindowRequest,
      generated.WindowRequestObjectBuilder(
        kind: kind,
        windowId: windowId,
        geometry: geometry == null ? null : _rectBuilder(geometry),
        appId: appId,
        title: title,
        systemBarSide: systemBarSide,
        systemBarMonitorIds: systemBarMonitorIds,
        flags: flags,
        monitorId: monitorId,
        workspaceId: workspaceId,
        windowDeltas: kind == generated.WindowRequestKind.ListWindows,
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeSystemBarConfiguration({
    required int requestId,
    required SystemBarSide side,
    required List<int> monitorIds,
    required double systemBarThickness,
    required double maximizePadding,
  }) {
    final hidden = side == SystemBarSide.hidden;
    if (requestId <= 0 ||
        (hidden ? monitorIds.isNotEmpty : monitorIds.isEmpty) ||
        monitorIds.length > larksWireMaxWindows ||
        monitorIds.any((monitorId) => monitorId < 0) ||
        monitorIds.toSet().length != monitorIds.length ||
        !systemBarThickness.isFinite ||
        (hidden ? systemBarThickness != 0 : systemBarThickness <= 0) ||
        systemBarThickness > larksWireMaxSystemBarThickness ||
        !maximizePadding.isFinite ||
        maximizePadding < 0 ||
        maximizePadding > larksWireMaxMaximizePadding) {
      return null;
    }
    final wireSide = switch (side) {
      SystemBarSide.left => generated.SystemBarSide.Left,
      SystemBarSide.right => generated.SystemBarSide.Right,
      SystemBarSide.top => generated.SystemBarSide.Top,
      SystemBarSide.bottom => generated.SystemBarSide.Bottom,
      SystemBarSide.hidden => generated.SystemBarSide.Hidden,
    };
    return _encodeEnvelope(
      generated.PayloadTypeId.WindowRequest,
      _AlignedSystemBarRequestObjectBuilder(
        side: wireSide,
        monitorIds: List<int>.unmodifiable(monitorIds),
        systemBarThickness: systemBarThickness,
        maximizePadding: maximizePadding,
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeCreateLocalWindow({
    required String appId,
    required String title,
    required Rect geometry,
  }) {
    final appIdBytes = utf8.encode(appId);
    final titleBytes = utf8.encode(title);
    if (appIdBytes.isEmpty ||
        appIdBytes.length > larksWireMaxLocalAppIdBytes ||
        titleBytes.isEmpty ||
        titleBytes.length > larksWireMaxLocalWindowTitleBytes ||
        appId.contains('\u0000') ||
        title.contains('\u0000') ||
        !_validWindowGeometry(geometry)) {
      return null;
    }
    return encodeWindowRequest(
      generated.WindowRequestKind.CreateLocalWindow,
      geometry: geometry,
      appId: appId,
      title: title,
    );
  }

  Uint8List encodeKeyboardText(String text) {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.Text,
        text: text,
      ),
    );
  }

  Uint8List encodeKeyboardReplace(
    String replaced,
    String text, {
    String after = '',
  }) {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.Replace,
        replaced: replaced,
        text: text,
        replacedAfter: after.isEmpty ? null : after,
      ),
    );
  }

  /// [touchX] and [touchY] hold one offset per character of [word], in key
  /// pitches from the key's center (NaN when unknown), or are both empty.
  Uint8List encodeTextPredictionRequest({
    required int serial,
    required String word,
    required List<double> touchX,
    required List<double> touchY,
    required bool manualCapital,
    String previous = '',
    String languages = '',
  }) {
    return _encodeEnvelope(
      generated.PayloadTypeId.TextPredictionRequest,
      generated.TextPredictionRequestObjectBuilder(
        serial: serial,
        word: word,
        touchX: touchX,
        touchY: touchY,
        manualCapital: manualCapital,
        previous: previous,
        languages: languages.isEmpty ? null : languages,
      ),
    );
  }

  Uint8List encodeKeyboardPanelDismissal(int activationSerial) {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.DismissPanel,
        activationSerial: activationSerial,
      ),
    );
  }

  Uint8List encodeKeyboardPanelMotion(int height, Duration duration) {
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.PanelMotion,
        panelHeight: height,
        panelDurationMs: duration.inMilliseconds,
      ),
    );
  }

  Uint8List encodeKeyboardKey(
    String key, {
    bool ctrl = false,
    bool alt = false,
    bool shift = false,
    LarksKeyboardKeyPhase phase = LarksKeyboardKeyPhase.tap,
  }) {
    final phaseFlag = switch (phase) {
      LarksKeyboardKeyPhase.tap => 0,
      LarksKeyboardKeyPhase.pressed => _keyboardPressed,
      LarksKeyboardKeyPhase.released => _keyboardReleased,
    };
    return _encodeEnvelope(
      generated.PayloadTypeId.KeyboardCommand,
      generated.KeyboardCommandObjectBuilder(
        kind: generated.KeyboardCommandKind.Key,
        key: key,
        flags:
            (ctrl ? _keyboardCtrl : 0) |
            (alt ? _keyboardAlt : 0) |
            (shift ? _keyboardShift : 0) |
            phaseFlag,
      ),
    );
  }

  Uint8List encodeSettingsRead(
    generated.SettingsRequestKind kind, {
    required int requestId,
  }) {
    if (requestId <= 0 ||
        (kind != generated.SettingsRequestKind.ReadDocument &&
            kind != generated.SettingsRequestKind.ReadKeyboard &&
            kind != generated.SettingsRequestKind.ReadInputDevices)) {
      throw ArgumentError('invalid settings read request');
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(kind: kind),
      requestId: requestId,
    );
  }

  Uint8List? encodeSettingsDocumentWrite({
    required int requestId,
    required int expectedRevision,
    required String document,
  }) {
    final bytes = utf8.encode(document);
    if (requestId <= 0 ||
        expectedRevision <= 0 ||
        bytes.isEmpty ||
        bytes.length > larksWireMaxSettingsDocumentBytes ||
        bytes.contains(0)) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.WriteDocument,
        expectedRevision: expectedRevision,
        document: document,
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeKeyboardConfiguration({
    required int requestId,
    required LarksKeyboardConfiguration configuration,
  }) {
    if (requestId <= 0 ||
        configuration.revision <= 0 ||
        configuration.layouts.isEmpty ||
        configuration.layouts.length > 8 ||
        configuration.options.length > 32 ||
        configuration.repeatDelayMs < 100 ||
        configuration.repeatDelayMs > 5000 ||
        configuration.repeatRateHz < 0 ||
        configuration.repeatRateHz > 100) {
      return null;
    }
    final layouts = <generated.KeyboardLayoutObjectBuilder>[];
    for (final layout in configuration.layouts) {
      if (!_validXkbName(layout.layout, emptyAllowed: false) ||
          !_validXkbName(layout.variant, emptyAllowed: true)) {
        return null;
      }
      layouts.add(
        generated.KeyboardLayoutObjectBuilder(
          layout: layout.layout,
          variant: layout.variant,
        ),
      );
    }
    if (configuration.options.any((option) => !_validXkbOption(option)) ||
        configuration.options.toSet().length != configuration.options.length) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ConfigureKeyboard,
        expectedRevision: configuration.revision,
        keyboard: generated.KeyboardConfigurationObjectBuilder(
          layouts: layouts,
          options: configuration.options,
          repeatDelayMs: configuration.repeatDelayMs,
          repeatRateHz: configuration.repeatRateHz,
          activeLayout: 0,
        ),
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeTouchpadConfiguration({
    required int requestId,
    required LarksInputDeviceCapabilities capabilities,
  }) {
    if (requestId <= 0 ||
        capabilities.revision <= 0 ||
        !capabilities.scrollSpeedFactor.isFinite ||
        capabilities.scrollSpeedFactor < touchpadScrollSpeedFactorMinimum ||
        capabilities.scrollSpeedFactor > touchpadScrollSpeedFactorMaximum ||
        !capabilities.scrollingLayoutSwipeSpeedFactor.isFinite ||
        capabilities.scrollingLayoutSwipeSpeedFactor <
            touchpadScrollingLayoutSwipeSpeedFactorMinimum ||
        capabilities.scrollingLayoutSwipeSpeedFactor >
            touchpadScrollingLayoutSwipeSpeedFactorMaximum) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ConfigureTouchpad,
        expectedRevision: capabilities.revision,
        touchpad: generated.TouchpadConfigurationObjectBuilder(
          tapToClickEnabled: capabilities.tapToClickEnabled,
          naturalScrollEnabled: capabilities.naturalScrollEnabled,
          scrollSpeedFactor: capabilities.scrollSpeedFactor,
          scrollingLayoutSwipeSpeedFactor:
              capabilities.scrollingLayoutSwipeSpeedFactor,
        ),
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeMouseConfiguration({
    required int requestId,
    required LarksInputDeviceCapabilities capabilities,
  }) {
    if (requestId <= 0 ||
        capabilities.revision <= 0 ||
        !capabilities.mouseSpeed.isFinite ||
        capabilities.mouseSpeed < mouseSpeedMinimum ||
        capabilities.mouseSpeed > mouseSpeedMaximum) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ConfigureMouse,
        expectedRevision: capabilities.revision,
        mouse: generated.MouseConfigurationObjectBuilder(
          speed: capabilities.mouseSpeed,
          accelerationEnabled: capabilities.mouseAccelerationEnabled,
        ),
      ),
      requestId: requestId,
    );
  }

  Uint8List encodeShortcutRead({required int requestId}) {
    if (requestId <= 0) {
      throw ArgumentError('invalid shortcut read request');
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ReadShortcuts,
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeShortcutValidation({
    required int requestId,
    required LarksShortcutBinding shortcut,
    String? existingShortcut,
  }) {
    if (requestId <= 0 ||
        !_validShortcutBindingWire(shortcut, emptyShortcutAllowed: true) ||
        (existingShortcut != null &&
            !_validShortcutWireString(existingShortcut))) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: generated.SettingsRequestKind.ValidateShortcut,
        shortcut: _shortcutBindingBuilder(shortcut),
        existingShortcut: existingShortcut,
      ),
      requestId: requestId,
    );
  }

  Uint8List? encodeShortcutMutation({
    required generated.SettingsRequestKind kind,
    required int requestId,
    required int expectedRevision,
    LarksShortcutBinding? shortcut,
    String? existingShortcut,
  }) {
    final shapeIsValid = switch (kind) {
      generated.SettingsRequestKind.AddShortcut =>
        shortcut != null && existingShortcut == null,
      generated.SettingsRequestKind.UpdateShortcut =>
        shortcut != null && existingShortcut != null,
      generated.SettingsRequestKind.RemoveShortcut =>
        shortcut == null && existingShortcut != null,
      generated.SettingsRequestKind.RestoreShortcuts =>
        shortcut == null && existingShortcut == null,
      _ => false,
    };
    if (!shapeIsValid ||
        requestId <= 0 ||
        expectedRevision <= 0 ||
        (shortcut != null &&
            !_validShortcutBindingWire(shortcut, emptyShortcutAllowed: true)) ||
        (existingShortcut != null &&
            !_validShortcutWireString(existingShortcut))) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.SettingsRequest,
      generated.SettingsRequestObjectBuilder(
        kind: kind,
        expectedRevision: expectedRevision,
        shortcut: shortcut == null ? null : _shortcutBindingBuilder(shortcut),
        existingShortcut: existingShortcut,
      ),
      requestId: requestId,
    );
  }

  LarksInputDeviceCapabilities? decodeInputDeviceCapabilities(
    generated.SettingsResponse response,
  ) {
    final inputDevices = response.inputDevices;
    final touchpad = inputDevices?.touchpad;
    final mouse = inputDevices?.mouse;
    final scrollSpeedFactor = touchpad?.scrollSpeedFactor;
    final scrollingLayoutSwipeSpeedFactor =
        touchpad?.scrollingLayoutSwipeSpeedFactor;
    final mouseSpeed = mouse?.speed;
    if (!response.success ||
        response.kind != generated.SettingsResponseKind.InputDevices ||
        response.revision <= 0 ||
        inputDevices == null ||
        touchpad == null ||
        mouse == null ||
        scrollSpeedFactor == null ||
        scrollingLayoutSwipeSpeedFactor == null ||
        mouseSpeed == null ||
        !scrollSpeedFactor.isFinite ||
        scrollSpeedFactor < touchpadScrollSpeedFactorMinimum ||
        scrollSpeedFactor > touchpadScrollSpeedFactorMaximum ||
        !scrollingLayoutSwipeSpeedFactor.isFinite ||
        scrollingLayoutSwipeSpeedFactor <
            touchpadScrollingLayoutSwipeSpeedFactorMinimum ||
        scrollingLayoutSwipeSpeedFactor >
            touchpadScrollingLayoutSwipeSpeedFactorMaximum ||
        !mouseSpeed.isFinite ||
        mouseSpeed < mouseSpeedMinimum ||
        mouseSpeed > mouseSpeedMaximum) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return LarksInputDeviceCapabilities(
      revision: response.revision,
      hasMouse: inputDevices.hasMouse,
      mouseSpeed: mouseSpeed,
      mouseAccelerationEnabled: mouse.accelerationEnabled,
      hasTouchpad: inputDevices.hasTouchpad,
      tapToClickEnabled: touchpad.tapToClickEnabled,
      naturalScrollEnabled: touchpad.naturalScrollEnabled,
      scrollSpeedFactor: scrollSpeedFactor,
      scrollingLayoutSwipeSpeedFactor: scrollingLayoutSwipeSpeedFactor,
    );
  }

  LarksKeyboardConfiguration? decodeKeyboardConfiguration(
    generated.SettingsResponse response,
  ) {
    final keyboard = response.keyboard;
    final sourceLayouts = keyboard?.layouts;
    final sourceOptions = keyboard?.options;
    if (response.kind != generated.SettingsResponseKind.Keyboard ||
        response.revision <= 0 ||
        keyboard == null ||
        sourceLayouts == null ||
        sourceLayouts.isEmpty ||
        sourceLayouts.length > 8 ||
        sourceOptions == null ||
        sourceOptions.length > 32 ||
        keyboard.activeLayout < 0 ||
        keyboard.activeLayout >= sourceLayouts.length ||
        keyboard.repeatDelayMs < 100 ||
        keyboard.repeatDelayMs > 5000 ||
        keyboard.repeatRateHz < 0 ||
        keyboard.repeatRateHz > 100) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final layouts = <LarksKeyboardLayout>[];
    for (final source in sourceLayouts) {
      final layout = source.layout ?? '';
      final variant = source.variant ?? '';
      final displayName = source.displayName ?? '';
      if (!_validXkbName(layout, emptyAllowed: false) ||
          !_validXkbName(variant, emptyAllowed: true) ||
          !fitsUtf8ByteLimit(displayName, larksWireMaxStringLength)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      layouts.add(
        LarksKeyboardLayout(
          layout: layout,
          variant: variant,
          displayName: displayName,
        ),
      );
    }
    if (sourceOptions.any((option) => !_validXkbOption(option)) ||
        sourceOptions.toSet().length != sourceOptions.length) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return LarksKeyboardConfiguration(
      revision: response.revision,
      layouts: List<LarksKeyboardLayout>.unmodifiable(layouts),
      options: List<String>.unmodifiable(sourceOptions),
      repeatDelayMs: keyboard.repeatDelayMs,
      repeatRateHz: keyboard.repeatRateHz,
      activeLayout: keyboard.activeLayout,
    );
  }

  LarksShortcutConfiguration? decodeShortcutConfiguration(
    generated.SettingsResponse response,
  ) {
    final configuration = response.shortcuts;
    final sourceShortcuts = configuration?.shortcuts;
    final sourceActions = configuration?.supportedActions;
    final sourceInputs = configuration?.supportedInputs;
    if (response.kind != generated.SettingsResponseKind.Shortcuts ||
        response.revision <= 0 ||
        configuration == null ||
        sourceShortcuts == null ||
        sourceShortcuts.length > _maxShortcutBindings ||
        sourceActions == null ||
        sourceActions.isEmpty ||
        sourceActions.length > LarksShortcutAction.values.length ||
        sourceInputs == null ||
        sourceInputs.length > _maxShortcutInputs) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final shortcuts = <LarksShortcutBinding>[];
    final shortcutIdentities = <String>{};
    for (final source in sourceShortcuts) {
      final binding = _decodeShortcutBinding(source);
      if (binding == null || !shortcutIdentities.add(binding.shortcut)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      shortcuts.add(binding);
    }

    final actions = sourceActions.map(_shortcutActionFromWire).toList();
    if (actions.toSet().length != actions.length) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final inputs = <LarksShortcutInput>[];
    final inputIdentities = <String>{};
    for (final source in sourceInputs) {
      final canonical = source.canonical;
      final aliases = source.aliases;
      if (canonical == null ||
          !_validShortcutWireString(canonical) ||
          aliases == null ||
          aliases.any((alias) => !_validShortcutWireString(alias)) ||
          aliases.toSet().length != aliases.length ||
          !inputIdentities.add(canonical)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      inputs.add(
        LarksShortcutInput(
          canonical: canonical,
          kind: _shortcutInputKindFromWire(source.kind),
          category: _shortcutInputCategoryFromWire(source.category),
          aliases: aliases,
        ),
      );
    }

    return LarksShortcutConfiguration(
      revision: response.revision,
      shortcuts: shortcuts,
      supportedActions: actions,
      actionGeneration: configuration.actionGeneration,
      pluginActions:
          (jsonDecode(configuration.pluginActionsJson ?? '[]') as List)
              .map(
                (a) => PluginActionDescriptor.fromJson(
                  (a as Map).cast<String, Object?>(),
                ),
              )
              .toList(),
      supportedInputs: inputs,
    );
  }

  LarksShortcutValidation? decodeShortcutValidation(
    generated.SettingsResponse response,
  ) {
    final validation = response.shortcutValidation;
    if (!response.success ||
        response.kind != generated.SettingsResponseKind.ShortcutValidation ||
        response.revision <= 0 ||
        validation == null) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final canonical = validation.canonical;
    final conflict = validation.conflict == null
        ? null
        : _decodeShortcutBinding(validation.conflict!);
    final error = validation.error;
    final kind = switch (validation.kind) {
      generated.ShortcutValidationKind.Valid =>
        LarksShortcutValidationKind.valid,
      generated.ShortcutValidationKind.Conflict =>
        LarksShortcutValidationKind.conflict,
      generated.ShortcutValidationKind.Invalid =>
        LarksShortcutValidationKind.invalid,
    };
    final shapeIsValid = switch (kind) {
      LarksShortcutValidationKind.valid =>
        canonical != null && conflict == null && error == null,
      LarksShortcutValidationKind.conflict =>
        canonical != null && conflict != null && error == null,
      LarksShortcutValidationKind.invalid =>
        canonical == null &&
            conflict == null &&
            error != null &&
            _validShortcutWireString(error),
    };
    if (!shapeIsValid ||
        (canonical != null && !_validShortcutWireString(canonical))) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return LarksShortcutValidation(
      revision: response.revision,
      kind: kind,
      canonical: canonical,
      conflict: conflict,
      error: error,
    );
  }

  Uint8List? encodeNotificationCommand(
    generated.DesktopNotificationCommandKind kind,
    int notificationId, {
    String? actionKey,
    String? replyText,
  }) {
    if (notificationId <= 0 || notificationId > 0xffffffff) {
      return null;
    }
    final invokesNamedAction =
        kind == generated.DesktopNotificationCommandKind.InvokeAction;
    final sendsReply = kind == generated.DesktopNotificationCommandKind.Reply;
    if (invokesNamedAction) {
      if (actionKey == null ||
          actionKey.isEmpty ||
          !fitsUtf8ByteLimit(actionKey, larksWireMaxStringLength)) {
        return null;
      }
    } else if (actionKey != null && actionKey.isNotEmpty) {
      return null;
    }
    if (sendsReply) {
      if (replyText == null ||
          replyText.isEmpty ||
          !fitsUtf8ByteLimit(replyText, larksWireMaxStringLength)) {
        return null;
      }
    } else if (replyText != null && replyText.isNotEmpty) {
      return null;
    }

    return _encodeEnvelope(
      generated.PayloadTypeId.DesktopNotificationCommand,
      generated.DesktopNotificationCommandObjectBuilder(
        kind: kind,
        notificationId: notificationId,
        actionKey: invokesNamedAction ? actionKey : null,
        replyText: sendsReply ? replyText : null,
      ),
    );
  }

  Uint8List? encodeXEmbedTrayCommand(
    generated.XembedTrayCommandKind kind,
    int windowId,
    Offset position,
  ) {
    if (windowId <= 0 ||
        windowId > 0xffffffff ||
        !position.dx.isFinite ||
        !position.dy.isFinite) {
      return null;
    }
    final x = position.dx.round();
    final y = position.dy.round();
    if (x < -0x80000000 ||
        x > 0x7fffffff ||
        y < -0x80000000 ||
        y > 0x7fffffff) {
      return null;
    }
    return _encodeEnvelope(
      generated.PayloadTypeId.XEmbedTrayCommand,
      generated.XembedTrayCommandObjectBuilder(
        kind: kind,
        windowId: windowId,
        x: x,
        y: y,
      ),
    );
  }

  tray_model.XEmbedTrayEvent? decodeXEmbedTrayEvent(
    generated.XembedTrayEvent event,
  ) {
    if (event.windowId <= 0) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final kind = switch (event.kind) {
      generated.XembedTrayEventKind.Added =>
        tray_model.XEmbedTrayEventKind.added,
      generated.XembedTrayEventKind.Updated =>
        tray_model.XEmbedTrayEventKind.updated,
      generated.XembedTrayEventKind.Removed =>
        tray_model.XEmbedTrayEventKind.removed,
    };
    if (kind == tray_model.XEmbedTrayEventKind.removed) {
      if (event.icon != null) {
        rejectedStructuredMessages += 1;
        return null;
      }
      return tray_model.XEmbedTrayEvent(kind: kind, windowId: event.windowId);
    }
    final icon = event.icon;
    final rgba = icon?.rgba;
    if (icon == null ||
        icon.windowId != event.windowId ||
        icon.width <= 0 ||
        icon.height <= 0 ||
        icon.width > 512 ||
        icon.height > 512 ||
        (icon.title?.length ?? 0) > larksWireMaxStringLength ||
        rgba == null ||
        rgba.length != icon.width * icon.height * 4 ||
        rgba.length > larksWireMaxTrayIconBytes) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return tray_model.XEmbedTrayEvent(
      kind: kind,
      windowId: event.windowId,
      item: tray_model.SystemTrayItem(
        id: 'xembed:${event.windowId}',
        source: tray_model.SystemTrayItemSource.xEmbed,
        title: icon.title ?? 'X11 tray icon',
        status: tray_model.SystemTrayStatus.active,
        iconName: '',
        iconThemePath: '',
        iconPixmap: tray_model.SystemTrayIconPixmap(
          width: icon.width,
          height: icon.height,
          rgba: Uint8List.fromList(rgba),
        ),
        menuAvailable: true,
        primaryOpensMenu: false,
      ),
    );
  }

  LarksCursorState? decodeCursorState(generated.CursorState state) {
    final hotspot = state.hotspot;
    final shape = state.shape?.trim().toLowerCase() ?? '';
    final sourceLayers = state.surfaces ?? const <generated.SurfaceLayer>[];
    if (state.epoch <= 0 ||
        hotspot == null ||
        !hotspot.x.isFinite ||
        !hotspot.y.isFinite ||
        sourceLayers.length > larksWireMaxSurfaces) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final kind = switch (state.kind) {
      generated.CursorStateKind.Hidden => LarksCursorStateKind.hidden,
      generated.CursorStateKind.Named => LarksCursorStateKind.named,
      generated.CursorStateKind.Surface => LarksCursorStateKind.surface,
    };
    if ((kind == LarksCursorStateKind.named &&
            (shape.isEmpty || shape.length > larksWireMaxStringLength)) ||
        (kind != LarksCursorStateKind.named && shape.isNotEmpty) ||
        (kind != LarksCursorStateKind.surface && sourceLayers.isNotEmpty)) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final sourceDragLayers =
        state.dragSurfaces ?? const <generated.SurfaceLayer>[];
    if (sourceDragLayers.length > larksWireMaxSurfaces ||
        (!state.dragActive && sourceDragLayers.isNotEmpty)) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final identities = <int>{};
    List<LarksSurfaceLayer>? decodeTree(
      List<generated.SurfaceLayer> sourceLayers,
    ) {
      final layers = <LarksSurfaceLayer>[];
      final treeIdentities = <int>{};
      var lastCompositionOrder = -1;
      for (var index = 0; index < sourceLayers.length; index += 1) {
        final layer = _decodeSurfaceLayer(sourceLayers[index]);
        final isRoot = index == 0;
        if (!_validSurfaceLayer(layer) ||
            layer.transform > 7 ||
            layer.scale120 <= 0 ||
            !identities.add(layer.surfaceId) ||
            !treeIdentities.add(layer.surfaceId) ||
            layer.popupRootSurfaceId != 0 ||
            layer.compositionOrder < lastCompositionOrder ||
            (isRoot &&
                (layer.role != LarksSurfaceRole.root ||
                    layer.parentSurfaceId != 0)) ||
            (!isRoot &&
                (layer.role != LarksSurfaceRole.subsurface ||
                    layer.parentSurfaceId <= 0 ||
                    !treeIdentities.contains(layer.parentSurfaceId)))) {
          return null;
        }
        lastCompositionOrder = layer.compositionOrder;
        layers.add(layer);
      }
      return List<LarksSurfaceLayer>.unmodifiable(layers);
    }

    final layers = decodeTree(sourceLayers);
    final dragLayers = decodeTree(sourceDragLayers);
    if (layers == null || dragLayers == null) {
      rejectedStructuredMessages += 1;
      return null;
    }
    return LarksCursorState(
      epoch: state.epoch,
      kind: kind,
      shape: shape,
      hotspot: Offset(hotspot.x, hotspot.y),
      surfaceLayers: layers,
      dragActive: state.dragActive,
      dragSurfaceLayers: dragLayers,
    );
  }

  LarksDecodedEnvelope? decodeStructured(ByteData? data) {
    if (data == null ||
        data.lengthInBytes < 12 ||
        data.lengthInBytes > larksWireMaxBytes) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final bytes = Uint8List.view(
      data.buffer,
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (data.getUint32(4, Endian.little) != _structuredPacketMagic) {
      rejectedStructuredMessages += 1;
      return null;
    }

    try {
      final envelope = generated.Envelope(bytes);
      final sequence = envelope.sequence;
      final payloadType = envelope.payloadType;
      final payload = envelope.payload;
      if (envelope.protocolVersion != larksWireVersion ||
          sequence <= 0 ||
          payloadType == null ||
          payloadType == generated.PayloadTypeId.NONE ||
          payload == null ||
          !_nativePayloadType(payloadType)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      return LarksDecodedEnvelope(
        sequence: sequence,
        requestId: envelope.requestId,
        payloadType: payloadType,
        payload: payload as Object,
      );
    } on Object {
      rejectedStructuredMessages += 1;
      return null;
    }
  }

  LarksWindowPlacementEvent? decodePlacement(ByteData? data) {
    if (data == null || data.lengthInBytes != _placementPacketBytes) {
      rejectedPlacementPackets += 1;
      return null;
    }

    try {
      if (!isLarksPlacementPacket(data) ||
          data.getUint16(4, Endian.little) != larksWireVersion ||
          data.getUint16(6, Endian.little) != 2 ||
          data.getUint32(8, Endian.little) != _placementPacketBytes ||
          data.getUint16(46, Endian.little) != 0) {
        rejectedPlacementPackets += 1;
        return null;
      }

      final sequence = data.getUint64(12, Endian.little);
      final windowId = data.getUint64(20, Endian.little);
      final monitorId = data.getInt64(28, Endian.little);
      final workspaceId = data.getInt64(36, Endian.little);
      final rawPhase = data.getUint8(44);
      final rawChange = data.getUint8(45);
      final x = data.getFloat64(48, Endian.little);
      final y = data.getFloat64(56, Endian.little);
      final width = data.getFloat64(64, Endian.little);
      final height = data.getFloat64(72, Endian.little);
      if (sequence <= _lastPlacementSequence ||
          windowId <= 0 ||
          monitorId < 0 ||
          workspaceId == -1 ||
          rawPhase > 2 ||
          rawChange > 2 ||
          !x.isFinite ||
          !y.isFinite ||
          !width.isFinite ||
          !height.isFinite ||
          width < 1.0 ||
          height < 1.0) {
        rejectedPlacementPackets += 1;
        return null;
      }
      _lastPlacementSequence = sequence;
      return LarksWindowPlacementEvent(
        sequence: sequence,
        windowId: windowId,
        contentRect: Rect.fromLTWH(x, y, width, height),
        monitorId: monitorId,
        workspaceId: workspaceId,
        phase: LarksWindowPlacementPhase.values[rawPhase],
        change: LarksWindowPlacementChange.values[rawChange],
      );
    } on Object {
      rejectedPlacementPackets += 1;
      return null;
    }
  }

  LarksDragIconUpdate? decodeDragIcon(ByteData? data) {
    if (data == null || data.lengthInBytes != _dragIconPacketBytes) {
      rejectedDragIconPackets += 1;
      return null;
    }

    try {
      if (!isLarksDragIconPacket(data) ||
          data.getUint16(4, Endian.little) != larksWireVersion ||
          data.getUint16(6, Endian.little) != 3 ||
          data.getUint32(8, Endian.little) != _dragIconPacketBytes ||
          data.getUint32(24, Endian.little) != 0 ||
          data.getUint32(60, Endian.little) != 0) {
        rejectedDragIconPackets += 1;
        return null;
      }

      final sequence = data.getUint64(12, Endian.little);
      final flags = data.getUint32(20, Endian.little);
      if (sequence <= _lastDragIconSequence || (flags & ~1) != 0) {
        rejectedDragIconPackets += 1;
        return null;
      }

      if ((flags & 1) == 0) {
        _lastDragIconSequence = sequence;
        return LarksDragIconUpdate(sequence: sequence, icon: null);
      }

      final surfaceId = data.getUint64(28, Endian.little);
      final textureId = data.getUint64(36, Endian.little);
      final width = data.getUint32(44, Endian.little);
      final height = data.getUint32(48, Endian.little);
      final transform = data.getUint32(52, Endian.little);
      final scale120 = data.getUint32(56, Endian.little);
      final offsetX = data.getFloat64(64, Endian.little);
      final offsetY = data.getFloat64(72, Endian.little);
      final surfaceWidth = data.getFloat64(80, Endian.little);
      final surfaceHeight = data.getFloat64(88, Endian.little);
      final sourceX = data.getFloat64(96, Endian.little);
      final sourceY = data.getFloat64(104, Endian.little);
      final sourceWidth = data.getFloat64(112, Endian.little);
      final sourceHeight = data.getFloat64(120, Endian.little);
      if (surfaceId <= 0 ||
          textureId <= 0 ||
          textureId > 0x7fffffffffffffff ||
          width <= 0 ||
          height <= 0 ||
          transform > 7 ||
          scale120 <= 0 ||
          !offsetX.isFinite ||
          !offsetY.isFinite ||
          !surfaceWidth.isFinite ||
          !surfaceHeight.isFinite ||
          !sourceX.isFinite ||
          !sourceY.isFinite ||
          !sourceWidth.isFinite ||
          !sourceHeight.isFinite ||
          surfaceWidth <= 0 ||
          surfaceHeight <= 0 ||
          sourceX < 0 ||
          sourceY < 0 ||
          sourceWidth <= 0 ||
          sourceHeight <= 0 ||
          sourceX + sourceWidth > width ||
          sourceY + sourceHeight > height) {
        rejectedDragIconPackets += 1;
        return null;
      }

      _lastDragIconSequence = sequence;
      final layer = LarksSurfaceLayer(
        surfaceId: surfaceId,
        parentSurfaceId: 0,
        popupRootSurfaceId: 0,
        role: LarksSurfaceRole.root,
        textureId: textureId,
        width: width,
        height: height,
        surfaceX: 0,
        surfaceY: 0,
        surfaceWidth: surfaceWidth,
        surfaceHeight: surfaceHeight,
        textureSourceX: sourceX,
        textureSourceY: sourceY,
        textureSourceWidth: sourceWidth,
        textureSourceHeight: sourceHeight,
        transform: transform,
        scale120: scale120,
        compositionOrder: 0,
      );
      return LarksDragIconUpdate(
        sequence: sequence,
        icon: LarksDragIcon(
          sequence: sequence,
          surfaceId: surfaceId,
          offset: Offset(offsetX, offsetY),
          size: Size(surfaceWidth, surfaceHeight),
          layer: layer,
        ),
      );
    } on Object {
      rejectedDragIconPackets += 1;
      return null;
    }
  }

  model.DesktopNotificationEvent? decodeNotificationEvent(
    generated.DesktopNotificationEvent event,
  ) {
    if (event.notificationId <= 0) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final kind = switch (event.kind) {
      generated.DesktopNotificationEventKind.Added =>
        model.DesktopNotificationEventKind.added,
      generated.DesktopNotificationEventKind.Replaced =>
        model.DesktopNotificationEventKind.replaced,
      generated.DesktopNotificationEventKind.Closed =>
        model.DesktopNotificationEventKind.closed,
    };
    if (kind == model.DesktopNotificationEventKind.closed) {
      if (event.closeReason < 1 || event.closeReason > 4) {
        rejectedStructuredMessages += 1;
        return null;
      }
      return model.DesktopNotificationEvent(
        kind: kind,
        notificationId: event.notificationId,
        closeReason: event.closeReason,
      );
    }

    final source = event.notification;
    if (source == null || source.id != event.notificationId) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final sender = source.sender ?? '';
    final appName = source.appName ?? '';
    final appIcon = source.appIcon ?? '';
    final summary = source.summary ?? '';
    final body = source.body ?? '';
    final category = source.category ?? '';
    final desktopEntry = source.desktopEntry ?? '';
    final imagePath = source.imagePath ?? '';
    final soundName = source.soundName ?? '';
    final soundFile = source.soundFile ?? '';
    final groupKey = source.groupKey ?? '';
    final channel = source.channel ?? '';
    final subText = source.subText ?? '';
    final appPackage = source.appPackage ?? '';
    final channelId = source.channelId ?? '';
    final callType = source.callType ?? '';
    final controls = source.controls ?? const <String>[];
    final sourceMessages =
        source.messages ?? const <generated.DesktopNotificationMessage>[];
    final sourceActions =
        source.actions ?? const <generated.DesktopNotificationAction>[];
    if (sender.length > larksWireMaxStringLength ||
        appName.length > larksWireMaxStringLength ||
        appIcon.length > larksWireMaxStringLength ||
        summary.length > larksWireMaxStringLength ||
        body.length > larksWireMaxStringLength ||
        category.length > larksWireMaxStringLength ||
        desktopEntry.length > larksWireMaxStringLength ||
        imagePath.length > larksWireMaxStringLength ||
        soundName.length > larksWireMaxStringLength ||
        soundFile.length > larksWireMaxStringLength ||
        groupKey.length > larksWireMaxStringLength ||
        channel.length > larksWireMaxStringLength ||
        subText.length > larksWireMaxStringLength ||
        appPackage.length > larksWireMaxStringLength ||
        channelId.length > larksWireMaxStringLength ||
        callType.length > larksWireMaxStringLength ||
        controls.length > 4 ||
        controls.any((control) => control.length > larksWireMaxStringLength) ||
        sourceActions.length > larksWireMaxNotificationActions ||
        sourceMessages.length > larksWireMaxNotificationMessages) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final actions = <model.DesktopNotificationAction>[];
    for (final action in sourceActions) {
      final key = action.key ?? '';
      final label = action.label ?? '';
      final intent = action.intent ?? '';
      final role = action.role ?? '';
      if (key.length > larksWireMaxStringLength ||
          label.length > larksWireMaxStringLength ||
          intent.length > larksWireMaxStringLength ||
          role.length > larksWireMaxStringLength) {
        rejectedStructuredMessages += 1;
        return null;
      }
      actions.add(
        model.DesktopNotificationAction(
          key: key,
          label: label,
          intent: intent,
          role: role,
        ),
      );
    }

    // A malformed image rejects the whole event.
    var malformed = false;
    model.DesktopNotificationImageData? decodeImage(
      generated.DesktopNotificationImageData? sourceImage,
    ) {
      if (sourceImage == null) return null;
      final data = sourceImage.data ?? const <int>[];
      final expectedChannels = sourceImage.hasAlpha ? 4 : 3;
      final requiredBytes = sourceImage.rowStride * sourceImage.height;
      if (sourceImage.width <= 0 ||
          sourceImage.height <= 0 ||
          sourceImage.width > 4096 ||
          sourceImage.height > 4096 ||
          sourceImage.bitsPerSample != 8 ||
          sourceImage.channels != expectedChannels ||
          sourceImage.rowStride < sourceImage.width * sourceImage.channels ||
          requiredBytes <= 0 ||
          requiredBytes > larksWireMaxNotificationImageBytes ||
          data.length != requiredBytes) {
        malformed = true;
        return null;
      }
      return model.DesktopNotificationImageData(
        width: sourceImage.width,
        height: sourceImage.height,
        rowStride: sourceImage.rowStride,
        hasAlpha: sourceImage.hasAlpha,
        bitsPerSample: sourceImage.bitsPerSample,
        channels: sourceImage.channels,
        data: Uint8List.fromList(data),
      );
    }

    final decodedSenderIcons = <String, model.DesktopNotificationImageData>{};
    final messages = <model.DesktopNotificationMessage>[];
    for (final message in sourceMessages) {
      final sender = message.sender ?? '';
      final text = message.text ?? '';
      if (sender.length > larksWireMaxStringLength ||
          text.length > larksWireMaxStringLength) {
        rejectedStructuredMessages += 1;
        return null;
      }
      model.DesktopNotificationImageData? senderIcon;
      if (message.senderIcon != null) {
        senderIcon = decodedSenderIcons[sender];
        if (senderIcon == null) {
          senderIcon = decodeImage(message.senderIcon);
          if (senderIcon != null && sender.isNotEmpty) {
            decodedSenderIcons[sender] = senderIcon;
          }
        }
      }
      messages.add(
        model.DesktopNotificationMessage(
          sender: sender,
          text: text,
          senderIcon: senderIcon,
        ),
      );
    }

    final image = decodeImage(source.imageData);
    final smallIcon = decodeImage(source.smallIcon);
    final largeIcon = decodeImage(source.largeIcon);
    if (malformed) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final replies = <model.DesktopNotificationReply>[
      for (final reply
          in source.replies ?? const <generated.DesktopNotificationReply>[])
        if ((reply.action ?? '').isNotEmpty)
          model.DesktopNotificationReply(
            action: reply.action!,
            label: reply.label ?? '',
            placeholder: reply.placeholder ?? '',
            choices: List<String>.unmodifiable(
              reply.choices ?? const <String>[],
            ),
            freeForm: reply.freeForm,
          ),
    ];

    return model.DesktopNotificationEvent(
      kind: kind,
      notificationId: event.notificationId,
      closeReason: 0,
      notification: model.DesktopNotification(
        id: source.id,
        sender: sender,
        appName: appName,
        appIcon: appIcon,
        summary: summary,
        body: body,
        actions: List<model.DesktopNotificationAction>.unmodifiable(actions),
        urgency: switch (source.urgency) {
          generated.DesktopNotificationUrgency.Low =>
            model.DesktopNotificationUrgency.low,
          generated.DesktopNotificationUrgency.Normal =>
            model.DesktopNotificationUrgency.normal,
          generated.DesktopNotificationUrgency.Critical =>
            model.DesktopNotificationUrgency.critical,
        },
        category: category,
        desktopEntry: desktopEntry,
        imagePath: imagePath,
        imageData: image,
        resident: source.resident,
        transient: source.transient,
        suppressSound: source.suppressSound,
        actionIcons: source.actionIcons,
        soundName: soundName,
        soundFile: soundFile,
        x: source.x,
        y: source.y,
        hasPosition: source.hasPosition,
        progress: source.progress,
        hasProgress: source.hasProgress,
        expireTimeoutMs: source.expireTimeoutMs,
        alert: source.alert,
        groupKey: groupKey,
        groupSummary: source.groupSummary,
        timeMs: source.timeMs,
        messages: List<model.DesktopNotificationMessage>.unmodifiable(messages),
        clearable: source.clearable,
        smallIcon: smallIcon,
        channel: channel,
        controls: List<String>.unmodifiable(controls),
        number: source.number < 0 ? 0 : source.number,
        subText: subText,
        appPackage: appPackage,
        channelId: channelId,
        chronometerMs: source.chronometerMs < 0 ? 0 : source.chronometerMs,
        countDown: source.countDown,
        callType: callType,
        groupConversation: source.groupConversation,
        largeIcon: largeIcon,
        text: source.text ?? '',
        bigText: source.bigText ?? '',
        titleBig: source.titleBig ?? '',
        summaryText: source.summaryText ?? '',
        lines: List<String>.unmodifiable(source.lines ?? const <String>[]),
        progressIndeterminate: source.progressIndeterminate,
        color: source.color,
        colorized: source.colorized,
        showWhen: source.showWhen,
        picturePath: source.picturePath ?? '',
        pictureCollapsed: source.pictureCollapsed,
        replies: List<model.DesktopNotificationReply>.unmodifiable(replies),
        replyHistory: List<String>.unmodifiable(
          source.replyHistory ?? const <String>[],
        ),
      ),
    );
  }

  List<LarksWindow>? decodeWindows(
    generated.WindowSnapshot snapshot, {
    int sequence = 0,
  }) {
    // An outstanding full-list response may arrive after a newer publication.
    // It must not roll back the base used by subsequent deltas.
    if (sequence > 0 && sequence < _lastWindowSequence) {
      return _publishedWindowList;
    }
    final source = snapshot.windows ?? const <generated.Window>[];
    final delta = snapshot.delta;
    final order = snapshot.windowOrder ?? const <int>[];
    if (order.length > larksWireMaxWindows) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final orderedIds = order.toSet();
    if ((delta && _publishedWindows == null) ||
        (delta &&
            (orderedIds.length != order.length ||
                order.any((id) => id <= 0))) ||
        (!delta && order.isNotEmpty)) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final restoredSource = snapshot.restoredWindowIds ?? const <int>[];
    final restoredWindowIds = <int>{};
    if (source.length > larksWireMaxWindows ||
        restoredSource.length > (delta ? order.length : source.length) ||
        restoredSource.any(
          (windowId) => windowId <= 0 || !restoredWindowIds.add(windowId),
        )) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final windows = <LarksWindow>[];
    final windowIds = <int>{};
    var surfaceCount = 0;
    for (final window in source) {
      final objectId = window.objectId;
      final surfaceId = window.surfaceId;
      final windowId = window.windowId;
      final width = window.width;
      final height = window.height;
      final title = window.title ?? '';
      final appId = window.appId ?? '';
      if (objectId <= 0 ||
          surfaceId <= 0 ||
          windowId <= 0 ||
          !windowIds.add(windowId) ||
          width <= 0 ||
          height <= 0 ||
          title.length > larksWireMaxStringLength ||
          appId.length > larksWireMaxStringLength) {
        rejectedStructuredMessages += 1;
        return null;
      }
      final sourceLayers = window.surfaces ?? const <generated.SurfaceLayer>[];
      final textureId = window.textureId;
      final contentKind = switch (window.contentKind) {
        generated.WindowContentKind.SurfaceTree =>
          LarksWindowContentKind.surfaceTree,
        generated.WindowContentKind.LocalFlutter =>
          LarksWindowContentKind.localFlutter,
        generated.WindowContentKind.LayerShellBackground =>
          LarksWindowContentKind.layerShellBackground,
        generated.WindowContentKind.LayerShellBottom =>
          LarksWindowContentKind.layerShellBottom,
        generated.WindowContentKind.LayerShellTop =>
          LarksWindowContentKind.layerShellTop,
        generated.WindowContentKind.LayerShellOverlay =>
          LarksWindowContentKind.layerShellOverlay,
        generated.WindowContentKind.PopupSurface =>
          LarksWindowContentKind.popupSurface,
      };
      if (contentKind == LarksWindowContentKind.localFlutter &&
          (textureId != 0 || sourceLayers.isNotEmpty)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      surfaceCount += sourceLayers.length;
      if (surfaceCount > larksWireMaxSurfaces) {
        rejectedStructuredMessages += 1;
        return null;
      }
      final surfaceIds = <int>{};
      final layers = <LarksSurfaceLayer>[];
      var lastCompositionOrder = -1;
      for (final sourceLayer in sourceLayers) {
        final layer = _decodeSurfaceLayer(sourceLayer);
        if (!_validSurfaceLayer(layer) ||
            !surfaceIds.add(layer.surfaceId) ||
            layer.compositionOrder < lastCompositionOrder) {
          rejectedStructuredMessages += 1;
          return null;
        }
        lastCompositionOrder = layer.compositionOrder;
        layers.add(layer);
      }
      final nativeClient = window.clientTexture;
      final clientTexture = nativeClient == null
          ? null
          : LarksClientTexture(
              textureId: nativeClient.textureId,
              width: nativeClient.width,
              height: nativeClient.height,
              sourceWidth: nativeClient.sourceWidth,
              sourceHeight: nativeClient.sourceHeight,
            );
      final transientParentId = window.transientParentId;
      final decoded = LarksWindow(
        objectId: objectId,
        objectKind: window.objectKind == generated.ObjectKind.Surface
            ? 'surface'
            : 'root_surface',
        surfaceId: surfaceId,
        windowId: windowId,
        textureId: textureId,
        title: title,
        appId: appId,
        width: width,
        height: height,
        surfaceX: window.surfaceX,
        surfaceY: window.surfaceY,
        surfaceWidth: window.surfaceWidth,
        surfaceHeight: window.surfaceHeight,
        textureSourceX: window.textureSourceX,
        textureSourceY: window.textureSourceY,
        textureSourceWidth: window.textureSourceWidth,
        textureSourceHeight: window.textureSourceHeight,
        geometryX: window.geometryX,
        geometryY: window.geometryY,
        geometryWidth: window.geometryWidth,
        geometryHeight: window.geometryHeight,
        monitorId: window.monitorId,
        workspaceId: window.workspaceId,
        transientParentObjectId: transientParentId == 0
            ? null
            : transientParentId,
        minimized: window.minimized,
        fullscreen: window.fullscreen,
        maximized: window.maximized,
        transform: window.transform,
        scale120: window.scale120,
        pinned: window.pinned,
        suppressAnimations: window.suppressAnimations,
        restoredAcrossFlutterRestart: restoredWindowIds.contains(windowId),
        serverSideDecorated: window.serverSideDecorated,
        opacity: window.opacity,
        statusColorArgb: window.hasStatusColor ? window.statusColorArgb : null,
        contentX: window.contentX,
        contentY: window.contentY,
        contentWidth: window.contentWidth,
        contentHeight: window.contentHeight,
        surfaceLayers: List<LarksSurfaceLayer>.unmodifiable(layers),
        clientTexture: clientTexture,
        contentKind: contentKind,
        opacityClass: switch (window.opacityClass) {
          generated.WindowOpacityClass.BorderAlphaOnly =>
            LarksWindowOpacityClass.borderAlphaOnly,
          generated.WindowOpacityClass.FullyOpaque =>
            LarksWindowOpacityClass.fullyOpaque,
          generated.WindowOpacityClass.ContentTranslucent =>
            LarksWindowOpacityClass.contentTranslucent,
        },
        pet: window.pet
            ? LarksPet(
                holds: window.petHolds,
                anchor: Offset(window.petAnchorX, window.petAnchorY),
                below: window.petBelow,
                dragged: window.petDragged,
                held: switch (LarksWindowHold.fromValue(window.heldHold)) {
                  final hold? when window.heldByWindowId != 0 => LarksPetHold(
                    windowId: window.heldByWindowId,
                    hold: hold,
                    share: window.heldShare,
                  ),
                  // A hold this shell does not know leaves the pet free.
                  _ => null,
                },
              )
            : null,
        keyboardInset: window.keyboardInset,
        hiddenBars: window.hiddenBars,
      );
      // FlatBuffers getters parse their field on each access. Validate the
      // materialized snapshot so geometry and layer fields are read only once.
      if (!_finiteWindow(decoded)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      windows.add(decoded);
    }
    if (delta && !orderedIds.containsAll(windowIds)) {
      rejectedStructuredMessages += 1;
      return null;
    }
    final changed = {for (final window in windows) window.windowId: window};
    final merged = <LarksWindow>[];
    for (final id in delta ? order : windows.map((window) => window.windowId)) {
      final next = changed[id] ?? _publishedWindows?[id];
      if (next == null ||
          next.restoredAcrossFlutterRestart != restoredWindowIds.contains(id)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      final previous = _publishedWindows?[id];
      merged.add(previous == next ? previous! : next);
    }
    if (!(delta ? orderedIds : windowIds).containsAll(restoredWindowIds) ||
        merged.fold<int>(
              0,
              (count, window) => count + window.surfaceLayers.length,
            ) >
            larksWireMaxSurfaces) {
      rejectedStructuredMessages += 1;
      return null;
    }
    // Commit only after validating the whole update. Unchanged windows (and
    // their layer lists) retain identity; omitted delta IDs are removed.
    _publishedWindows = {for (final window in merged) window.windowId: window};
    if (sequence > 0) _lastWindowSequence = sequence;
    return _publishedWindowList = List<LarksWindow>.unmodifiable(merged);
  }

  DisplayLayout? decodeDisplayLayout(generated.DisplayLayout layout) {
    final origin = layout.globalOrigin;
    final logicalSize = layout.logicalSize;
    final pixelSize = layout.pixelSize;
    final sourceOutputs = layout.outputs ?? const <generated.DisplayOutput>[];
    if (origin == null ||
        logicalSize == null ||
        pixelSize == null ||
        sourceOutputs.length > larksWireMaxWindows ||
        !origin.x.isFinite ||
        !origin.y.isFinite ||
        !logicalSize.width.isFinite ||
        !logicalSize.height.isFinite ||
        !pixelSize.width.isFinite ||
        !pixelSize.height.isFinite ||
        !layout.engineScale.isFinite ||
        logicalSize.width <= 0.0 ||
        logicalSize.height <= 0.0 ||
        pixelSize.width <= 0.0 ||
        pixelSize.height <= 0.0 ||
        layout.engineScale <= 0.0 ||
        !layout.systemBarThickness.isFinite ||
        layout.systemBarThickness < 0.0 ||
        !layout.maximizePadding.isFinite ||
        layout.maximizePadding < 0.0) {
      rejectedStructuredMessages += 1;
      return null;
    }

    final outputs = <DisplayOutput>[];
    final outputIds = <int>{};
    for (final output in sourceOutputs) {
      final rect = output.logicalRect;
      final outputPixels = output.pixelSize;
      final name = output.name ?? '';
      if (rect == null ||
          outputPixels == null ||
          name.length > larksWireMaxStringLength ||
          !rect.x.isFinite ||
          !rect.y.isFinite ||
          !rect.width.isFinite ||
          !rect.height.isFinite ||
          !outputPixels.width.isFinite ||
          !outputPixels.height.isFinite ||
          !output.scale.isFinite ||
          !output.refreshRate.isFinite ||
          rect.width <= 0.0 ||
          rect.height <= 0.0 ||
          outputPixels.width <= 0.0 ||
          outputPixels.height <= 0.0 ||
          output.scale <= 0.0 ||
          output.refreshRate <= 0.0 ||
          output.activeWorkspace < 1 ||
          output.activeWorkspace > 9 ||
          output.monitorId < 0 ||
          output.transform >= LarksOutputTransform.values.length ||
          !outputIds.add(output.monitorId)) {
        rejectedStructuredMessages += 1;
        return null;
      }
      outputs.add(
        DisplayOutput(
          monitorId: output.monitorId,
          name: name,
          logicalRect: Rect.fromLTWH(rect.x, rect.y, rect.width, rect.height),
          pixelSize: Size(outputPixels.width, outputPixels.height),
          scale: output.scale,
          refreshRate: output.refreshRate,
          activeWorkspace: output.activeWorkspace,
          transform: LarksOutputTransform.values[output.transform],
        ),
      );
    }

    final encodedMonitorIds = layout.systemBarMonitorIds;
    final systemBarMonitorIds =
        encodedMonitorIds == null || encodedMonitorIds.isEmpty
        ? layout.systemBarMonitorId < 0
              ? const <int>[]
              : <int>[layout.systemBarMonitorId]
        : List<int>.of(encodedMonitorIds);
    if (systemBarMonitorIds.length > outputs.length ||
        systemBarMonitorIds.any(
          (monitorId) => !outputIds.contains(monitorId),
        ) ||
        systemBarMonitorIds.toSet().length != systemBarMonitorIds.length) {
      rejectedStructuredMessages += 1;
      return null;
    }

    return DisplayLayout(
      epoch: layout.epoch,
      globalOrigin: Offset(origin.x, origin.y),
      logicalSize: Size(logicalSize.width, logicalSize.height),
      pixelSize: Size(pixelSize.width, pixelSize.height),
      engineScale: layout.engineScale,
      tickerMonitorId: layout.tickerMonitorId,
      systemBarMonitorId: layout.systemBarMonitorId,
      systemBarMonitorIds: List<int>.unmodifiable(systemBarMonitorIds),
      systemBarSide: switch (layout.systemBarSide) {
        generated.SystemBarSide.Right => SystemBarSide.right,
        generated.SystemBarSide.Top => SystemBarSide.top,
        generated.SystemBarSide.Bottom => SystemBarSide.bottom,
        generated.SystemBarSide.Hidden => SystemBarSide.hidden,
        generated.SystemBarSide.Left => SystemBarSide.left,
      },
      systemBarThickness: layout.systemBarThickness,
      maximizePadding: layout.maximizePadding,
      outputs: List<DisplayOutput>.unmodifiable(outputs),
    );
  }

  Uint8List _encodeEnvelope(
    generated.PayloadTypeId payloadType,
    fb.ObjectBuilder payload, {
    int requestId = 0,
  }) {
    final bytes = generated.EnvelopeObjectBuilder(
      protocolVersion: larksWireVersion,
      sequence: _takeSequence(),
      requestId: requestId,
      payloadType: payloadType,
      payload: payload,
    ).toBytes('DENW');
    if (bytes.length > larksWireMaxBytes) {
      throw StateError('Larks wire message exceeds 1 MiB');
    }
    return bytes;
  }

  int _takeSequence() {
    final sequence = _nextSequence;
    _nextSequence = sequence >= 0x7ffffffffffffffe ? 1 : sequence + 1;
    return sequence;
  }
}
