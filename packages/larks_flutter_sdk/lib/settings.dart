/// Public Larks settings APIs.
library;

export 'src/settings/input_deck_settings.dart' show InputDeckSettings;

export 'src/settings/color_format.dart'
    show formatOpaqueColorHex, opaqueColorRgb, parseOpaqueColorHex;
export 'src/settings/fingerprint/fingerprint_service.dart'
    show
        FingerprintSettingsSession,
        fingerprintDeviceProvider,
        fingerprintNames,
        fingerprintSessionProvider;
export 'src/settings/lock_pin/lock_pin_service.dart'
    show
        LockPinOutcome,
        LockPinService,
        isValidLockPin,
        lockPinLengthProvider,
        lockPinMaxLength,
        lockPinMinLength,
        lockPinServiceProvider;
export 'src/settings/permissions/app_permissions.dart'
    show
        AppPermission,
        AppPermissionAnswer,
        AppPermissionAnswers,
        AppPermissionsService,
        appPermissionsProvider,
        appPermissionsServiceProvider;
export 'src/settings/monitor_arrangement.dart'
    show
        MonitorArrangementGeometry,
        arrangeMonitorLikeNwgDisplays,
        centerMonitorCanvasPan,
        larksMaxOutputCoordinate,
        larksMinMonitorViewScale,
        larksMonitorWorkspaceSize,
        fitMonitorCanvasScale,
        nwgDisplaysMaxViewScale,
        nwgDisplaysMinViewScale,
        nwgDisplaysScaledSnapThreshold,
        nwgDisplaysSnapThreshold,
        nwgDisplaysViewScale,
        panMonitorCanvasForZoom;
export 'src/settings/settings_controller.dart'
    show
        ShellSettingsController,
        ShellSettingsSyncPhase,
        ShellSettingsSyncStatus,
        ShellSettingsSyncStatusController,
        settingsStoreProvider,
        shellSettingsProvider,
        shellSettingsSyncStatusProvider;
export 'src/settings/settings_store.dart'
    show
        LarksSettingsDocumentTransport,
        NativeSettingsStore,
        SettingsDocumentTransport,
        SettingsDocumentUpdateSource,
        SettingsStore;
export 'src/settings/day_schedule.dart'
    show DaySchedule, DayScheduleMode, DayWindow, GeoPlace;
export 'src/settings/display_cutout.dart' show DisplayCutout;
export 'src/settings/accessibility_settings.dart'
    show ColorCorrection, ScreenMixing, ShellAccessibilitySettings;
export 'src/settings/palette_tuning.dart' show ShellPaletteTuning;
export 'src/settings/weather_settings.dart'
    show ShellWeatherSettings, WeatherPlace;
export 'src/settings/display_settings.dart'
    show ScreenSaverKind, ShellDisplaySettings;
export 'src/settings/power_menu_settings.dart'
    show PowerMenuAction, PowerMenuLayout, PowerMenuSettings, PowerMenuTile;
export 'src/settings/shell_settings.dart'
    show
        HomeOption,
        ClipboardTrayEdge,
        PhoneRingerMode,
        DesktopColorSchemePreference,
        DesktopWindowLayout,
        MinimizedWindowPlacement,
        ScrollingLayoutWheelUpDirection,
        ShellAccentSource,
        ScreenOffAnimation,
        ShellAnimationSettings,
        ShellAppearanceSettings,
        ShellApplicationEnvironmentSettings,
        ShellLayoutSettings,
        ShellLocalePreference,
        ShellLocalizationSettings,
        ShellDrawerSettings,
        ShellFolderSettings,
        ShellHomeLayoutSettings,
        HomeGesture,
        ShellHomeSettings,
        ShellLockScreenSettings,
        ShellStatusBarSettings,
        ShellQuickSettingsSettings,
        QsBrightnessSliderShape,
        QsBrightnessSliderShown,
        QsHeaderClockStyle,
        QsPanelStyle,
        QsSliderMode,
        QsSliderPosition,
        QsTileAnimation,
        QsTileIconShape,
        QsTileShape,
        BatteryBarStyle,
        DynamicBarEventType,
        NetworkTrafficMode,
        QuickPulldown,
        StatusAmPm,
        StatusBatteryPercent,
        StatusBatteryStyle,
        StatusCarrierLabel,
        StatusIcon,
        StatusClockPosition,
        StatusDateDisplay,
        StatusDateStyle,
        ShellOverlaySettings,
        ShellPaletteStyle,
        ShellOverlaySurface,
        ShellGesturesSettings,
        ShellPowerSettings,
        ShellSettings,
        WorkspaceSwitchingOrientation,
        applicationEnvironmentMaximumDesktopFileIdBytes,
        applicationEnvironmentMaximumNameBytes,
        applicationEnvironmentMaximumValueBytes,
        clipboardTrayDefaultExtent,
        clipboardTrayMaximumExtent,
        clipboardTrayMinimumExtent,
        defaultWorkspaceCount,
        larksDefaultBrightness,
        isValidApplicationEnvironmentDesktopFileId,
        isValidApplicationEnvironmentVariableName,
        launcherOverlayMinimumHeight,
        maximumWorkspaceCount,
        minimumWorkspaceCount,
        scrollingLayoutWheelSpeedDefault,
        scrollingLayoutWheelSpeedMaximum,
        scrollingLayoutWheelSpeedMinimum;
export 'src/settings/lights/rgb_lights.dart'
    show
        RgbLightEffect,
        RgbLightEvent,
        RgbLightSetting,
        RgbLights,
        RgbLightsSettings,
        rgbLightsProvider;
export 'src/settings/lights/rgb_light_signals.dart'
    show RgbLightSignals, rgbLightSignalsProvider;
export 'src/settings/rotation_lock.dart'
    show RotationLockController, RotationLockState, rotationLockProvider;
