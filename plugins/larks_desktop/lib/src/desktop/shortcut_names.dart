import 'package:flutter/material.dart';

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';

String settingsShortcutDisplay(BuildContext context, String shortcut) {
  final gesture = switch (shortcut) {
    'ThreeFingerSwipeUp' =>
      context.l10n.settingsShortcutGestureThreeFingerSwipeUp,
    'ThreeFingerSwipeLeft' =>
      context.l10n.settingsShortcutGestureThreeFingerSwipeLeft,
    'ThreeFingerSwipeRight' =>
      context.l10n.settingsShortcutGestureThreeFingerSwipeRight,
    'FourFingerSwipeLeft' =>
      context.l10n.settingsShortcutGestureFourFingerSwipeLeft,
    'FourFingerSwipeRight' =>
      context.l10n.settingsShortcutGestureFourFingerSwipeRight,
    'FourFingerSwipeUp' =>
      context.l10n.settingsShortcutGestureFourFingerSwipeUp,
    'FourFingerSwipeDown' =>
      context.l10n.settingsShortcutGestureFourFingerSwipeDown,
    _ => null,
  };
  if (gesture != null) return gesture.toUpperCase();
  return shortcut
      .split('+')
      .map((part) {
        return switch (part) {
          'Super' || 'Ctrl' || 'Alt' || 'Shift' => part.toUpperCase(),
          _ => part,
        };
      })
      .join(' + ');
}

String _nativeShortcutActionLabel(
  BuildContext context,
  LarksShortcutAction action,
) {
  final l10n = context.l10n;
  final workspace = action.workspaceNumber;
  if (workspace != null) {
    return action.movesWindowToWorkspace
        ? l10n.settingsShortcutActionMoveToWorkspace(workspace)
        : l10n.settingsShortcutActionSwitchWorkspace(workspace);
  }
  return switch (action) {
    LarksShortcutAction.shutdown => l10n.settingsShortcutActionShutdown,
    LarksShortcutAction.openApplications =>
      l10n.settingsShortcutActionOpenApplications,
    LarksShortcutAction.openDashboard =>
      l10n.settingsShortcutActionOpenDashboard,
    LarksShortcutAction.openOverview => l10n.settingsShortcutActionOpenOverview,
    LarksShortcutAction.resizeGrowWidth =>
      l10n.settingsShortcutActionResizeGrowWidth,
    LarksShortcutAction.resizeShrinkWidth =>
      l10n.settingsShortcutActionResizeShrinkWidth,
    LarksShortcutAction.resizeGrowHeight =>
      l10n.settingsShortcutActionResizeGrowHeight,
    LarksShortcutAction.resizeShrinkHeight =>
      l10n.settingsShortcutActionResizeShrinkHeight,
    LarksShortcutAction.resetWindowHeight =>
      l10n.settingsShortcutActionResetWindowHeight,
    LarksShortcutAction.resetWindowWidth =>
      l10n.settingsShortcutActionResetWindowWidth,
    LarksShortcutAction.toggleVerticalMaximize =>
      l10n.settingsShortcutActionToggleVerticalMaximize,
    LarksShortcutAction.windowSwitcher =>
      l10n.settingsShortcutActionWindowSwitcher,
    LarksShortcutAction.openClipboard =>
      l10n.settingsShortcutActionOpenClipboard,
    LarksShortcutAction.captureRegion =>
      l10n.settingsShortcutActionCaptureRegion,
    LarksShortcutAction.closeWindow => l10n.settingsShortcutActionCloseWindow,
    LarksShortcutAction.minimizeWindow =>
      l10n.settingsShortcutActionMinimizeWindow,
    LarksShortcutAction.minimizeAllWindows =>
      l10n.settingsShortcutActionMinimizeAllWindows,
    LarksShortcutAction.toggleMaximize =>
      l10n.settingsShortcutActionToggleMaximize,
    LarksShortcutAction.toggleFullscreen =>
      l10n.settingsShortcutActionToggleFullscreen,
    LarksShortcutAction.toggleWindowAlwaysOnTop =>
      l10n.settingsShortcutActionToggleWindowAlwaysOnTop,
    LarksShortcutAction.releasePointer =>
      l10n.settingsShortcutActionReleasePointer,
    LarksShortcutAction.lockScreen => l10n.settingsShortcutActionLockScreen,
    LarksShortcutAction.volumeUp => l10n.settingsShortcutActionVolumeUp,
    LarksShortcutAction.volumeDown => l10n.settingsShortcutActionVolumeDown,
    LarksShortcutAction.volumeMute => l10n.settingsShortcutActionVolumeMute,
    LarksShortcutAction.brightnessUp => l10n.settingsShortcutActionBrightnessUp,
    LarksShortcutAction.brightnessDown =>
      l10n.settingsShortcutActionBrightnessDown,
    LarksShortcutAction.nextKeyboardLayout =>
      l10n.settingsShortcutActionNextKeyboardLayout,
    LarksShortcutAction.previousKeyboardLayout =>
      l10n.settingsShortcutActionPreviousKeyboardLayout,
    LarksShortcutAction.openSettings => l10n.settingsShortcutActionOpenSettings,
    LarksShortcutAction.focusLeft => l10n.settingsShortcutActionFocusLeft,
    LarksShortcutAction.focusRight => l10n.settingsShortcutActionFocusRight,
    LarksShortcutAction.focusUp => l10n.settingsShortcutActionFocusUp,
    LarksShortcutAction.focusDown => l10n.settingsShortcutActionFocusDown,
    LarksShortcutAction.previousWorkspace =>
      l10n.settingsShortcutActionPreviousWorkspace,
    LarksShortcutAction.nextWorkspace =>
      l10n.settingsShortcutActionNextWorkspace,
    LarksShortcutAction.moveToPreviousWorkspace =>
      l10n.settingsShortcutActionMoveToPreviousWorkspace,
    LarksShortcutAction.moveToNextWorkspace =>
      l10n.settingsShortcutActionMoveToNextWorkspace,
    _ => throw StateError('unhandled numbered workspace shortcut'),
  };
}

String settingsShortcutTargetLabel(
  BuildContext context,
  LarksShortcutBinding binding,
) {
  return switch (binding.target) {
    LarksShortcutPluginActionTarget(:final id, :final descriptor) =>
      descriptor == null
          ? '$id · ${context.l10n.settingsShortcutProviderUnavailable}'
          : '${descriptor.label} · ${descriptor.provider}',
    LarksShortcutActionTarget(:final action) => settingsShortcutActionLabel(
      context,
      action,
    ),
    LarksShortcutSpawnTarget(:final command, :final desktopFileId) =>
      desktopFileId == null
          ? command.map(_displayCommandArgument).join(' ')
          : context.l10n.settingsShortcutApplicationTarget(desktopFileId),
    LarksShortcutSpawnShTarget(:final command) => command,
  };
}

IconData settingsShortcutTargetIcon(LarksShortcutBinding binding) {
  return switch (binding.target) {
    LarksShortcutPluginActionTarget() => Icons.extension_rounded,
    LarksShortcutActionTarget(:final action) => settingsShortcutActionIcon(
      action,
    ),
    LarksShortcutSpawnTarget(:final desktopFileId) =>
      desktopFileId == null ? Icons.terminal_rounded : Icons.apps_rounded,
    LarksShortcutSpawnShTarget() => Icons.code_rounded,
  };
}

String _displayCommandArgument(String argument) {
  if (argument.isNotEmpty && !argument.contains(RegExp(r'''[\s'"\\]'''))) {
    return argument;
  }
  return '"${argument.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
}

IconData _nativeShortcutActionIcon(LarksShortcutAction action) {
  if (action.workspaceNumber != null) {
    return action.movesWindowToWorkspace
        ? Icons.drive_file_move_outline
        : Icons.looks_one_outlined;
  }
  return switch (action) {
    LarksShortcutAction.shutdown => Icons.power_settings_new_rounded,
    LarksShortcutAction.openApplications => Icons.apps_rounded,
    LarksShortcutAction.openDashboard => Icons.dashboard_rounded,
    LarksShortcutAction.openOverview => Icons.view_quilt_outlined,
    LarksShortcutAction.resizeGrowWidth => Icons.swap_horiz_rounded,
    LarksShortcutAction.resizeShrinkWidth => Icons.swap_horiz_rounded,
    LarksShortcutAction.resizeGrowHeight => Icons.height_rounded,
    LarksShortcutAction.resizeShrinkHeight => Icons.height_rounded,
    LarksShortcutAction.resetWindowHeight => Icons.height_rounded,
    LarksShortcutAction.resetWindowWidth => Icons.swap_horiz_rounded,
    LarksShortcutAction.toggleVerticalMaximize => Icons.height_rounded,
    LarksShortcutAction.windowSwitcher => Icons.flip_to_front_rounded,
    LarksShortcutAction.openClipboard => Icons.content_paste_rounded,
    LarksShortcutAction.captureRegion => Icons.crop_free_rounded,
    LarksShortcutAction.closeWindow => Icons.close_rounded,
    LarksShortcutAction.minimizeWindow => Icons.minimize_rounded,
    LarksShortcutAction.minimizeAllWindows =>
      Icons.keyboard_double_arrow_down_rounded,
    LarksShortcutAction.toggleMaximize => Icons.crop_square_rounded,
    LarksShortcutAction.toggleFullscreen => Icons.fullscreen_rounded,
    LarksShortcutAction.toggleWindowAlwaysOnTop => Icons.push_pin_outlined,
    LarksShortcutAction.releasePointer => Icons.mouse_outlined,
    LarksShortcutAction.lockScreen => Icons.lock_outline_rounded,
    LarksShortcutAction.volumeUp => Icons.volume_up_rounded,
    LarksShortcutAction.volumeDown => Icons.volume_down_rounded,
    LarksShortcutAction.volumeMute => Icons.volume_off_rounded,
    LarksShortcutAction.brightnessUp => Icons.brightness_high_rounded,
    LarksShortcutAction.brightnessDown => Icons.brightness_low_rounded,
    LarksShortcutAction.nextKeyboardLayout =>
      Icons.keyboard_arrow_right_rounded,
    LarksShortcutAction.previousKeyboardLayout =>
      Icons.keyboard_arrow_left_rounded,
    LarksShortcutAction.openSettings => Icons.settings_rounded,
    LarksShortcutAction.focusLeft => Icons.keyboard_arrow_left_rounded,
    LarksShortcutAction.focusRight => Icons.keyboard_arrow_right_rounded,
    LarksShortcutAction.focusUp => Icons.keyboard_arrow_up_rounded,
    LarksShortcutAction.focusDown => Icons.keyboard_arrow_down_rounded,
    LarksShortcutAction.previousWorkspace => Icons.chevron_left_rounded,
    LarksShortcutAction.nextWorkspace => Icons.chevron_right_rounded,
    LarksShortcutAction.moveToPreviousWorkspace =>
      Icons.drive_file_move_outline,
    LarksShortcutAction.moveToNextWorkspace => Icons.drive_file_move_outline,
    _ => Icons.grid_4x4_rounded,
  };
}

String settingsShortcutInputCategoryLabel(
  BuildContext context,
  LarksShortcutInputCategory category,
) {
  final l10n = context.l10n;
  return switch (category) {
    LarksShortcutInputCategory.modifier =>
      l10n.settingsShortcutInputCategoryModifier,
    LarksShortcutInputCategory.navigation =>
      l10n.settingsShortcutInputCategoryNavigation,
    LarksShortcutInputCategory.editing =>
      l10n.settingsShortcutInputCategoryEditing,
    LarksShortcutInputCategory.punctuation =>
      l10n.settingsShortcutInputCategoryPunctuation,
    LarksShortcutInputCategory.function =>
      l10n.settingsShortcutInputCategoryFunction,
    LarksShortcutInputCategory.media => l10n.settingsShortcutInputCategoryMedia,
    LarksShortcutInputCategory.hardware =>
      l10n.settingsShortcutInputCategoryHardware,
    LarksShortcutInputCategory.special =>
      l10n.settingsShortcutInputCategorySpecial,
    LarksShortcutInputCategory.gesture =>
      l10n.settingsShortcutInputCategoryGesture,
  };
}

String settingsShortcutActionLabel(BuildContext context, Object action) =>
    switch (action) {
      LarksShortcutAction action => _nativeShortcutActionLabel(context, action),
      PluginActionDescriptor action => '${action.label} · ${action.provider}',
      _ => throw ArgumentError.value(action),
    };

IconData settingsShortcutActionIcon(Object action) => switch (action) {
  LarksShortcutAction action => _nativeShortcutActionIcon(action),
  PluginActionDescriptor() => Icons.extension_rounded,
  _ => throw ArgumentError.value(action),
};
