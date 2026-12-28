import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_desktop/src/core/state/reference_shell_profile.dart';
import 'package:larks_desktop/src/core/state/reference_shell_presentation.dart';

import 'package:larks_flutter_sdk/popups.dart';
import 'package:larks_flutter_sdk/surfaces.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/environment.dart';
import 'package:larks_flutter_sdk/input.dart';

import 'android_text_scaler.dart';
import '../desktop/desktop_input_layout_publisher.dart';
import '../dev/desktop_benchmark_binding.dart';
import '../desktop/desktop_pet_holds.dart';
import '../phone/scene/cutout_progress_ring.dart';
import '../phone/scene/display_cutout_layer.dart';
import '../phone/scene/mobile_system_overlay_layer.dart';
import '../phone/theme/phone_material.dart';
import 'output/phone_desk.dart';

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/theme.dart';
import 'package:larks_flutter_sdk/wallpaper.dart';

import 'output/input_layout_publisher.dart';
import '../phone/screenshot/mobile_screenshot_flash.dart';
import '../phone/clipboard/clipboard_overlay.dart';
import '../phone/launch/phone_button_actions.dart';
import '../phone/notifications/screen_flash.dart';
import '../phone/launch/screen_rotation_animation.dart';
import '../phone/lock/screen_power_animation.dart';
import 'session/power_session_surface.dart';
import '../phone/volume/pixel_volume_dialog.dart';
import 'bindings/low_battery_notification_binding.dart';
import 'bindings/rgb_lights_binding.dart';

import 'package:larks_flutter_sdk/rendering.dart';

import '../phone/keyboard/system_keyboard_layer.dart';
import 'input_deck/input_deck_layer.dart';
import '../phone/screenshot/screenshot_selection_layer.dart';

import 'package:larks_flutter_sdk/shell.dart';

import 'shell_runtime_bindings.dart';
import 'shell_secure_stage.dart';
import '../phone/lock/lock_screen_layer.dart';
import '../phone/lock/screen_saver.dart';
import '../phone/theme/phone_scheme.dart' show PhonePalette;

const _shellDragDevices = <PointerDeviceKind>{
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
  PointerDeviceKind.trackpad,
  PointerDeviceKind.mouse,
  PointerDeviceKind.unknown,
};

/// The reference plugin's root presentation assembly.
///
/// This plugin supplies mobile and desktop [LarksShellScene] trees. It
/// installs Larks's protocol lifecycle, theme, localization, cursor, input,
/// secure-session, overlay, software-keyboard, and screenshot infrastructure.
class LarksShell extends ConsumerWidget {
  const LarksShell({
    super.key,
    required this.mobile,
    required this.desktop,
    this.pairingSurfaceBuilder,
    this.onLocked,
    this.desktopWorkArea,
  });

  final LarksShellScene mobile;
  final LarksShellScene desktop;
  final LarksPairingSurfaceBuilder? pairingSurfaceBuilder;
  final LarksShellEffect? onLocked;
  final ShellWorkArea? desktopWorkArea;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(referenceShellProfileProvider);
    final displayLayout = ref.watch(displayLayoutProvider);
    // A phone with a monitor keeps the mobile shell on its panel and runs the
    // desktop shell on the monitor. Several outputs without a built-in panel
    // run the desktop shell on all of them.
    final split = ref.watch(phoneDeskProvider);
    final forceDesktop =
        split == null && (displayLayout?.outputs.length ?? 0) > 1;
    final effectiveProfile = forceDesktop
        ? ReferenceShellProfile.desktop
        : profile;
    final selectedPresentation = ref.watch(referenceShellPresentationProvider);
    final effectivePresentation = forceDesktop
        ? ReferenceShellProfile.desktop
        : selectedPresentation;
    final presentation = ref.watch(
      shellSettingsProvider.select(
        (settings) => (
          appearance: settings.appearance,
          blurStrength: settings.home.blurStrength,
          windowBlurs: settings.home.windowBlurs,
          animationDurationScale: settings.animations.durationScale,
          locale: settings.localization.localeOverride,
          twentyFourHourClock: settings.localization.twentyFourHourClock,
        ),
      ),
    );
    final appearance = presentation.appearance;
    final startupCursorThemeId = ref
        .watch(startupEnvironmentProvider)['LARKS_CURSOR_THEME']
        ?.trim();
    final cursorTheme = resolveShellCursorTheme(
      ref.watch(availableShellCursorThemesProvider),
      startupCursorThemeId?.isNotEmpty == true
          ? startupCursorThemeId!
          : appearance.cursorThemeId,
    );
    final accent = ref.watch(
      shellAccentProvider.select((accent) => accent.color),
    );
    final light = appearance.transparencyMode == ShellTransparencyMode.glass
        ? appearance.glass.appearance == ShellGlassAppearance.light
        : appearance.colorSchemePreference.effectiveBrightness ==
              Brightness.light;
    final colors = light ? ShellColorScheme.light : ShellColorScheme.dark;
    final desktopTheme = ShellThemeData(
      colors: colors,
      accent: accent,
      fontFamily: appearance.fontFamily,
      cornerRadiusScale: appearance.cornerRadiusScale,
      panelOpacity: appearance.panelOpacity,
      cardOpacity: appearance.cardOpacity,
      transparencyMode: appearance.transparencyMode,
      backdropBlurLevel: appearance.backdropBlurLevel,
      backdropBlurOpacityThreshold: appearance.backdropBlurOpacityThreshold,
      glass: appearance.glass,
      focusedWindowBorderEnabled: appearance.focusedWindowBorderEnabled,
      focusedWindowOpacity: appearance.focusedWindowOpacity,
      unfocusedWindowOpacity: appearance.unfocusedWindowOpacity,
    );
    // The phone draws Android's material; a monitor beside it keeps the
    // appearance's (phone_material.dart).
    final theme = effectivePresentation == ReferenceShellProfile.mobile
        ? phoneShellTheme(
            desktopTheme,
            appearance.colorSchemePreference.effectiveBrightness,
            windowBlurs: presentation.windowBlurs,
            strength: presentation.blurStrength,
          )
        : desktopTheme;
    final bridge = ref.watch(larksBridgeProvider);
    final hideCursor = ref.watch(
      screenshotSelectionProvider.select(
        (session) => session?.hidesCursor ?? false,
      ),
    );
    final scene = effectivePresentation == ReferenceShellProfile.mobile
        ? _PhoneDeskScene(
            split: split,
            policyProfile: effectiveProfile,
            deskTheme: desktopTheme,
            mobile: mobile,
            desktop: desktop,
          )
        : _ProfileScene(
            profile: effectivePresentation,
            policyProfile: effectiveProfile,
            scene: desktop,
          );
    final fingerprint = ref.watch(fingerprintSceneProvider);
    final locked = ref.watch(
      referenceShellProvider.select((state) => state.locked),
    );
    final content = FingerprintStage(
      scene: fingerprint,
      locked: locked,
      onLaidOut: ref.read(fingerprintSceneProvider.notifier).laidOut,
      child: ShellCursorHost(
        theme:
            effectivePresentation == ReferenceShellProfile.desktop ||
                split != null
            ? cursorTheme
            : ShellCursorThemes.bibataModernIce,
        platformCursorShapes: bridge.cursorShapes,
        platformCursorStates: bridge.cursorStates,
        platformCursorPositions: bridge.cursorPositions,
        platformDragIcons: bridge.dragIcons,
        hideCursor: hideCursor,
        displayLayout: displayLayout,
        cursorSize: appearance.cursorSize,
        onCursorStatePresented: bridge.acknowledgeCursorPresented,
        benchmarkSocket: ref.watch(
          startupEnvironmentProvider,
        )['LARKS_CURSOR_BENCHMARK_SOCKET'],
        child: ShellOverlayHost(child: scene),
      ),
    );

    return ShellRuntimeBindings(
      mobilePresentation: effectivePresentation == ReferenceShellProfile.mobile,
      deskBeside: split != null,
      workArea:
          effectivePresentation == ReferenceShellProfile.desktop ||
              split != null
          ? desktopWorkArea
          : null,
      pairingSurfaceBuilder: pairingSurfaceBuilder,
      onLocked: onLocked,
      child: AnimatedShellTheme(
        data: theme,
        duration: Duration(
          milliseconds: (200 * presentation.animationDurationScale).round(),
        ),
        child: PhonePalette(
          style: appearance.paletteStyle,
          contrast: appearance.paletteContrast,
          fidelity: appearance.paletteFidelity,
          tuning: appearance.paletteTuning,
          child: LarksLocalizationScope(
            locale: presentation.locale,
            twentyFourHourClock: presentation.twentyFourHourClock,
            child: LowBatteryNotificationBinding(
              child: RgbLightsBinding(
                child: _ShellEnvironment(
                  profile: effectivePresentation,
                  child: DesktopBenchmarkBinding(child: content),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mobile presentation: the mobile shell on the phone's panel and, while
/// a monitor is plugged in, the desktop shell on the monitor beneath it. The
/// phone's part keeps its place in the tree, so plugging a monitor in or out
/// leaves the phone's state alone.
class _PhoneDeskScene extends ConsumerWidget {
  const _PhoneDeskScene({
    required this.split,
    required this.policyProfile,
    required this.deskTheme,
    required this.mobile,
    required this.desktop,
  });

  final PhoneDeskLayout? split;
  final ReferenceShellProfile policyProfile;

  /// The appearance's theme: the one above this is the phone's.
  final ShellThemeData deskTheme;
  final LarksShellScene mobile;
  final LarksShellScene desktop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final split = this.split;
    final active = ref.read(activeShellPartProvider.notifier);
    final monitorCornerRadiusScale = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.appearance.monitorCornerRadiusScale,
      ),
    );
    Widget part(ShellPart part, Widget child) => Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => active.note(part),
      child: ShellPartScope(part: part, child: child),
    );
    final phoneRect = split?.phoneRect;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (split != null)
          KeyedSubtree(
            key: const ValueKey(ShellPart.desk),
            child: part(
              ShellPart.desk,
              // The desk keeps its own corners; the phone's are tuned for the
              // mobile shell.
              ShellTheme(
                data: deskTheme.copyWith(
                  cornerRadiusScale: monitorCornerRadiusScale,
                ),
                child: _ProfileScene(
                  profile: ReferenceShellProfile.desktop,
                  policyProfile: policyProfile,
                  scene: desktop,
                  besidePhone: true,
                ),
              ),
            ),
          ),
        Positioned.fromRect(
          key: const ValueKey(ShellPart.phone),
          rect: phoneRect ?? Offset.zero & MediaQuery.sizeOf(context),
          // Beside a desk, what the phone draws past its edges (recents
          // cards, apps sliding in and out) must not land on the desk.
          child: ClipRect(
            clipBehavior: split == null ? Clip.none : Clip.hardEdge,
            child: part(
              split == null ? ShellPart.whole : ShellPart.phone,
              // Nor does its input: a full-scene capture on the phone, such
              // as its dark always-on picture, leaves the desk its pointer.
              ShellInputClip(
                bounds: phoneRect,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: phoneRect?.size ?? MediaQuery.sizeOf(context),
                  ),
                  child: _ProfileScene(
                    profile: ReferenceShellProfile.mobile,
                    policyProfile: policyProfile,
                    scene: mobile,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileScene extends StatelessWidget {
  const _ProfileScene({
    required this.profile,
    required this.policyProfile,
    required this.scene,
    this.besidePhone = false,
  });

  final ReferenceShellProfile profile;
  final ReferenceShellProfile policyProfile;
  final LarksShellScene scene;

  /// The desktop shell runs on a monitor beside the phone, which owns the
  /// software keyboard.
  final bool besidePhone;

  @override
  Widget build(BuildContext context) {
    return switch (profile) {
      ReferenceShellProfile.mobile => DisplayCutoutHost(
        child: InputLayoutPublisher(
          // Android's screen rotation turns everything on the phone.
          child: ScreenRotationAnimation(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ScreenPowerAnimation(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ShellPopupHost(
                        // The shade's dialogs open over it.
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ShellSecureStage(
                              useConfiguredLockAnimation:
                                  policyProfile ==
                                  ReferenceShellProfile.desktop,
                              scene: Stack(
                                fit: StackFit.expand,
                                children: [scene.content, ...scene.overlays],
                              ),
                              chrome: scene.chrome,
                            ),
                            // An app's keyboard, under the shade.
                            const SystemKeyboardSlot(underShade: true),
                            ?scene.overLock,
                          ],
                        ),
                      ),
                      const MobileSystemOverlayLayer(),
                      // A shell editor's keyboard, over everything.
                      const SystemKeyboardSlot(underShade: false),
                      // Over everything on the phone, like the lock screen it comes
                      // from.
                      const UnlockedAmbientDisplay(),
                      const ScreenSaverLayer(),
                      // Volume shows over the lock screen too, as on any phone.
                      const PixelVolumeDialog(),
                      // Android's clipboard overlay, in the screenshot window layer.
                      const ClipboardOverlay(),
                      // Above everything, the lock screen included.
                      const ScreenshotSelectionLayer(crops: true),
                      const MobileScreenshotFlash(),
                      const PowerMenuShortcut(),
                      const PhoneButtonActions(),
                      const ScreenFlashLayer(),
                    ],
                  ),
                ),
                const FingerprintUnlockRipple(),
                const DisplayCutoutLayer(),
                const CutoutProgressRing(),
              ],
            ),
          ),
        ),
      ),
      ReferenceShellProfile.desktop => DesktopInputLayoutPublisher(
        // The startup profile controls automatic pop-up, not access to the
        // manual edge gesture. Desktop-first touch devices need it too.
        softwareKeyboardEnabled: !besidePhone,
        child: DesktopPetHoldPublisher(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ShellSecureStage(
                useConfiguredLockAnimation:
                    policyProfile == ReferenceShellProfile.desktop,
                scene: Stack(
                  fit: StackFit.expand,
                  children: [
                    ShellPopupHost(
                      // Keep desktop feature popups inside the scene's paint plane.
                      // The screenshot selection layer remains above this overlay,
                      // so its frozen texture includes open menus while its controls
                      // paint and receive input above them.
                      child: ShellOverlayHost(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [scene.content, ...scene.overlays],
                        ),
                      ),
                    ),
                    const InputDeckLayer(),
                    const ScreenshotSelectionLayer(),
                  ],
                ),
              ),
              if (!besidePhone) const SystemKeyboardLayer(),
            ],
          ),
        ),
      ),
    };
  }
}

class _ShellEnvironment extends ConsumerWidget {
  const _ShellEnvironment({required this.profile, required this.child});

  final ReferenceShellProfile profile;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Android's text size and bold text are the phone's.
    final (fontSize, bold) = profile == ReferenceShellProfile.mobile
        ? ref.watch(
            shellSettingsProvider.select(
              (s) => (s.display.fontSize, s.display.boldText),
            ),
          )
        : (100, false);
    final (removed, hold) = ref.watch(
      shellSettingsProvider.select(
        (s) =>
            (s.accessibility.removeAnimations, s.accessibility.touchHoldDelay),
      ),
    );
    LarksWidgetsBinding.animationsRemoved = removed;
    androidLongPress = Duration(milliseconds: hold);
    androidDisplaySize = profile == ReferenceShellProfile.mobile
        ? View.of(context).devicePixelRatio / 2
        : 1;
    final animatedTheme = context.shellTheme;
    final textInputPolicy = TapRegionSurface(
      child: ShellDefaultTextStyle(child: child),
    );
    return MediaQuery(
      data: MediaQueryData.fromView(View.of(context)).copyWith(
        platformBrightness: animatedTheme.brightness,
        textScaler: AndroidTextScaler(fontSize),
        boldText: bold,
        disableAnimations: removed,
      ),
      child: ScrollConfiguration(
        behavior: const _ShellScrollBehavior(),
        child: profile == ReferenceShellProfile.mobile
            ? MobileTextInputPolicy(child: textInputPolicy)
            : textInputPolicy,
      ),
    );
  }
}

class _ShellScrollBehavior extends ScrollBehavior {
  const _ShellScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => _shellDragDevices;
}
