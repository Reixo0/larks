import 'package:larks_flutter_sdk/system_services.dart' show Haptic;
import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_desktop/src/core/state/reference_shell_state.dart';
import 'package:larks_desktop/src/core/state/reference_shell_metrics.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart'
    show MobileNetworkSnapshot, MobileSimPresence, mobileNetworkProvider;
import 'package:larks_flutter_sdk/shell_color_scheme.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/tokens.dart';

import '../game/game_pad_area.dart';
import '../../core/output/phone_desk.dart'
    show ShellPart, sceneDisplayLayoutProvider;
import '../../launcher/launcher_profile.dart' show homeDarkTextProvider;
import '../notifications/notification_media.dart'
    show NotificationAppIcon, NotificationSmallIcon;
import 'shade_drag_detector.dart';
import 'shade_expansion.dart';
import 'shade_expansion_motion.dart';
import 'quick_settings_panel.dart' show PixelShadeViewport;
import 'status_glyphs.dart';
import 'battery_bar.dart';
import 'clock_chip.dart';
import 'dynamic_bar.dart';
import 'status_bar_lyrics.dart';
import 'privacy_chip.dart';
import 'status_logo.dart';

/// EvolutionX's status bar settings (Settings > Evolver > Status bar).
final statusBarSettingsProvider = Provider<ShellStatusBarSettings>(
  (ref) => ref.watch(shellSettingsProvider.select((s) => s.statusBar)),
);

/// The status row's geometry. Android centres the clock and icons in the
/// bar, whose height the display cutout setting decides, and keeps them out
/// of the cutout (StatusBarContentInsetsProvider). The row's
/// sides are EvolutionX's: its padding (status_bar_padding_start and end,
/// the icons' own end padding and the screen's corner inset, measured as
/// [_baseStart] and [_baseEnd]) plus the user's extra padding
/// (statusbar_extra_padding_*, PhoneStatusBarView.updatePaddings).
/// Larks's drag strip below stays as it was.
class _StatusGeometry {
  _StatusGeometry.of(BuildContext context, [this.settings])
    : topPadding = MediaQuery.paddingOf(context).top,
      dp = PixelShadeViewport.scaleFor(MediaQuery.sizeOf(context)),
      size = MediaQuery.sizeOf(context),
      rtl = Directionality.of(context) == TextDirection.rtl;

  final Size size;
  final bool rtl;
  final double topPadding;
  final ShellStatusBarSettings? settings;

  /// Logical pixels per Android dp.
  final double dp;

  /// The drag strip, in dp. These keep the size it had when it was laid out
  /// in the old 406 2/3-unit reference width (40 and 18 units there).
  static const double _dragTop = 40.89;
  static const double _dragHeight = 18.40;

  double get expandedTop => math.max(_dragTop * dp, topPadding);
  double get expandedHeight => _dragHeight * dp;
  double get hitHeight => math.max(
    topPadding + ReferenceShellMetrics.statusBarHeight(size),
    expandedTop + expandedHeight,
  );

  /// The bar's height in dp.
  double get _bar => ReferenceShellMetrics.statusBarDp(size);

  bool get _landscape => size.width > size.height;

  /// What the cutout takes of the bar's start, end and middle, in dp.
  double get cutStart => _ends.$1;
  double get cutEnd => _ends.$2;
  double get gap =>
      _landscape ? 0 : ReferenceShellMetrics.cutout.gap.toDouble();
  (double, double) get _ends {
    if (_landscape) return (0, 0);
    final (left, right) = ReferenceShellMetrics.cutout.ends;
    return rtl
        ? (right.toDouble(), left.toDouble())
        : (left.toDouble(), right.toDouble());
  }

  /// How wide either side of a cutout in the middle is, from [inset] on;
  /// null without one.
  double? sideWidth(double inset) =>
      gap == 0 ? null : math.max(0, size.width / 2 - (gap / 2 + inset) * dp);

  static const double _side = 20;

  /// The row's sides with no extra padding, in dp: measured on EvolutionX
  /// with the owner's +10 and -8 dp, as 16 and 20 dp to the clock's and the
  /// percentage's boxes.
  static const double _baseStart = 6;
  static const double _baseEnd = 28;

  /// The bar itself, as tall as the status bar inset apps get.
  double get height => topPadding + _bar * dp;

  /// Beside a cutout in the middle a row has only so much room, which
  /// [child] then keeps to.
  Widget _flexible(Widget child) => gap > 0 ? Flexible(child: child) : child;

  /// The status row, in screen coordinates. [homeShown]: the launcher is
  /// what shows, for the clock's auto-hide.
  List<Widget> foreground(Color color, {required bool homeShown}) {
    final settings = this.settings ?? const ShellStatusBarSettings();
    final top = topPadding + settings.paddingTop * dp;
    final height = _bar * dp;
    final clockShown =
        settings.shows(StatusIcon.clock) &&
        !(settings.clockAutoHide && homeShown);
    // A cutout in the middle sends the clock there to the left.
    final position =
        gap > 0 && settings.clockPosition == StatusClockPosition.center
        ? StatusClockPosition.left
        : settings.clockPosition;
    final startInset = _baseStart + settings.paddingStart + cutStart;
    final endInset = _baseEnd + settings.paddingEnd + cutEnd;
    // A clock chip takes the place of the clock's own padding.
    final chip = settings.clockChip != 0;
    final clock = clockShown
        ? _StatusClock(color: color, dp: dp, settings: settings)
        : null;
    final logo = settings.logo
        ? StatusLogo(settings: settings, color: color, dp: dp)
        : null;
    final leftLogo = settings.logoRight ? null : logo;
    final rightLogo = settings.logoRight ? logo : null;
    final leftClock = position == StatusClockPosition.left && clock != null;
    return [
      PositionedDirectional(
        top: top,
        height: height,
        start: startInset * dp,
        width: sideWidth(startInset),
        child: ClipRect(
          clipBehavior: gap > 0 ? Clip.hardEdge : Clip.none,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _StatusOperatorName(color: color, dp: dp),
              ?leftLogo,
              if (leftClock) clock,
              // The Dynamic Bar's chip, where AOSP's ongoing-activity chips
              // go (ongoing_activity_chip_margin_start 5 dp).
              StatusDynamicBar(
                dp: dp,
                gap: leftClock || leftLogo != null ? 5 : 0,
              ),
              StatusBarLyrics(
                color: color,
                dp: dp,
                gap: leftClock || leftLogo != null ? 6 : 0,
              ),
              _flexible(
                _StatusNotificationIcons(
                  bounded: gap > 0,
                  color: color,
                  dp: dp,
                  afterClock: leftClock || leftLogo != null,
                  // The clock's 2 sp end padding is inside the chip; the logo
                  // has its own.
                  clockGap: leftClock && !chip ? 6 : 4,
                ),
              ),
            ],
          ),
        ),
      ),
      if (position == StatusClockPosition.center && clock != null)
        Positioned(
          top: top,
          height: height,
          left: 0,
          right: 0,
          child: Center(child: clock),
        ),
      PositionedDirectional(
        top: top,
        height: height,
        end: endInset * dp,
        width: sideWidth(endInset),
        child: Align(
          widthFactor: 1,
          alignment: AlignmentDirectional.centerEnd,
          child: StatusPrivacyEvent(
            dp: dp,
            endInset: endInset * dp,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _flexible(
                  _StatusCluster(color: color, dp: dp, bounded: gap > 0),
                ),
                // clock_right: after the battery, 4 dp either side
                // (status_bar_clock_starting_padding, _end_padding).
                if (position == StatusClockPosition.right && clock != null)
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: chip ? 0 : 4 * dp,
                    ),
                    child: clock,
                  ),
                ?rightLogo,
              ],
            ),
          ),
        ),
      ),
    ];
  }
}

/// Android's KeyguardStatusBarView on the lock screen: the carrier on the
/// left and the status icons where the status bar has them, on the status
/// bar's row. The carrier starts at keyguard_carrier_text_margin (16 dp),
/// which the status bar's 16 dp content inset already covers, so 4 dp
/// before the status bar's clock would start; it is drawn in the status bar
/// clock's style (TextAppearance.StatusBar.Default at text_size_small_material,
/// 14 sp). The lock screen fades it ([opacity]).
class KeyguardStatusBar extends ConsumerWidget {
  const KeyguardStatusBar({super.key, required this.color});

  final Color color;

  static const double _carrierStart = 16;
  static const double _iconAreaMargin = 16;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final geometry = _StatusGeometry.of(context);
    final dp = geometry.dp;
    final top = geometry.topPadding;
    final height = geometry._bar * dp;
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        PositionedDirectional(
          top: top,
          height: height,
          start: (_carrierStart + geometry.cutStart) * dp,
          end: (_StatusGeometry._side + geometry.cutEnd) * dp,
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _KeyguardCarrier(color: color, dp: dp),
                ),
              ),
              // status_icon_area's system_icons_super_container_margin_start.
              // A cutout in the middle: the icons keep to their half.
              if (geometry.gap > 0) ...[
                SizedBox(width: (geometry.gap + 4) * dp),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _StatusCluster(color: color, dp: dp, bounded: true),
                  ),
                ),
              ] else ...[
                SizedBox(width: _iconAreaMargin * dp),
                _StatusCluster(color: color, dp: dp),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The status bar's operator name (OperatorNameView), first on the left
/// while the carrier label shows in the status bar (EvolutionX's
/// lockscreen_show_carrier 2 or 3): EvolutionX's custom label, else the
/// network's name; at most 20 characters, 14 sp, 5 dp before what follows.
class _StatusOperatorName extends ConsumerWidget {
  const _StatusOperatorName({required this.color, required this.dp});

  final Color color;
  final double dp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (label, custom) = ref.watch(
      statusBarSettingsProvider.select(
        (s) => (s.carrierLabel, s.customCarrierLabel),
      ),
    );
    // The lock screen has its own carrier (KeyguardStatusBarView).
    final locked = ref.watch(
      referenceShellProvider.select((state) => state.lockLayerVisible),
    );
    if (locked ||
        (label != StatusCarrierLabel.statusBar &&
            label != StatusCarrierLabel.both)) {
      return const SizedBox.shrink();
    }
    var text = custom;
    if (text.isEmpty) {
      final network = ref.watch(mobileNetworkProvider).value;
      if (network != null && network.registered) text = network.operatorName;
    }
    if (text.isEmpty) return const SizedBox.shrink();
    final characters = text.characters;
    if (characters.length > 20) text = characters.take(20).toString();
    return Padding(
      padding: EdgeInsetsDirectional.only(end: 5 * dp),
      child: Center(
        widthFactor: 1,
        child: Transform.translate(
          offset: Offset(0, statusTextDrop * statusTextSize * dp),
          child: Text(
            text,
            maxLines: 1,
            softWrap: false,
            textScaler: TextScaler.noScaling,
            style: ShellText.statusClock.copyWith(
              color: color,
              fontSize: statusTextSize * dp,
              height: 1,
              // textAppearanceSmall: the regular weight.
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }
}

/// Android's CarrierText on the keyguard: the network's name, or why there
/// is none (showMissingSim).
class _KeyguardCarrier extends ConsumerWidget {
  const _KeyguardCarrier({required this.color, required this.dp});

  final Color color;
  final double dp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final (label, custom) = ref.watch(
      statusBarSettingsProvider.select(
        (s) => (s.carrierLabel, s.customCarrierLabel),
      ),
    );
    if (label != StatusCarrierLabel.lockScreen &&
        label != StatusCarrierLabel.both) {
      return const SizedBox.shrink();
    }
    final network = ref.watch(mobileNetworkProvider).value;
    // EvolutionX's custom label stands in for whatever the carrier text
    // would say.
    final text = custom.isNotEmpty
        ? custom
        : _carrierText(
            network,
            noSim: l10n.keyguardNoSim,
            locked: l10n.simLocked,
            noService: l10n.keyguardNoService,
          );
    if (text.isEmpty) return const SizedBox.shrink();
    return Transform.translate(
      offset: Offset(0, statusTextDrop * statusTextSize * dp),
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textScaler: TextScaler.noScaling,
        style: ShellText.statusClock.copyWith(
          color: color,
          fontSize: statusTextSize * dp,
          height: 1,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
      ),
    );
  }

  static String _carrierText(
    MobileNetworkSnapshot? network, {
    required String noSim,
    required String locked,
    required String noService,
  }) {
    // No modem (or none yet): Android shows no carrier either.
    if (network == null || network.modemPath == null) return '';
    if (network.simPresence == MobileSimPresence.absent) return noSim;
    if (network.locked) return locked;
    if (network.simPresence == MobileSimPresence.unknown) return '';
    if (network.registered && network.operatorName.isNotEmpty) {
      return network.operatorName;
    }
    return noService;
  }
}

/// The status foreground over the current app, or over the wallpaper on home.
Color _statusForeground(BuildContext context, WidgetRef ref) {
  final foreground = ref.watch(
    referenceShellProvider.select(
      (state) => (
        hasWindow: state.foregroundWindow != null,
        statusColorArgb: state.foregroundWindow?.statusColorArgb,
        appId: state.foregroundWindow?.appId,
      ),
    ),
  );
  final forceWhiteForeground = ref.watch(
    referenceShellProvider.select(
      (state) =>
          state.overviewVisible ||
          state.launchTransitionActive ||
          state.gesture == GestureDragPhase.up ||
          state.homeTransitionActive,
    ),
  );
  if (forceWhiteForeground) return ShellMediaColors.contrastLight;
  if (!foreground.hasWindow) {
    final darkOnWallpaper =
        ref.watch(homeDarkTextProvider) ||
        ref.watch(
          shellSettingsProvider.select(
            (settings) => settings.home.layout.darkStatusBar,
          ),
        );
    return darkOnWallpaper ? _iconsOverLight : _iconsOverDark;
  }
  if (foreground.statusColorArgb == null) {
    if (foreground.appId == 'org.larks.camera') {
      return _iconsOverDark;
    }
    return context.shellColors.background.computeLuminance() > 0.52
        ? _iconsOverLight
        : _iconsOverDark;
  }
  return _statusForegroundFor(context.shellColors, foreground.statusColorArgb);
}

/// The always-on top status bar. Dragging it down opens the quick-settings
/// shade. Time and battery are isolated into their own consumers so their
/// periodic updates never rebuild the drag surface.
///
/// As on Android it fades under the shade's scrim while the shade comes
/// down, and the shade's own header takes over the clock and icons. A
/// landscape view shows no bar, only its drag surface.
class ShadeStatusBar extends ConsumerStatefulWidget {
  const ShadeStatusBar({super.key, required this.expansion});

  /// The shade a pull on the bar opens.
  final ShadeExpansion expansion;

  @override
  ConsumerState<ShadeStatusBar> createState() => _ShadeStatusBarState();
}

class _ShadeStatusBarState extends ConsumerState<ShadeStatusBar> {
  /// Fingers on the bar: two pull the full quick settings at once.
  final Set<int> _pointers = <int>{};

  /// This strip's drag holds the shade.
  bool _owns = false;

  late final _StatusBarTaps _taps = _StatusBarTaps(onDoubleTap: _sleep);
  late final _StatusBarBrightness _brightness = _StatusBarBrightness(ref);

  @override
  void dispose() {
    _brightness.cancel();
    super.dispose();
  }

  /// EvolutionX's tap to sleep: only while nothing of the shade is out
  /// (NotificationPanelViewController.isSleepGestureAllowed).
  void _sleep() {
    if (!ref.read(statusBarSettingsProvider).tapToSleep) return;
    if (widget.expansion.panel.value > 0) return;
    ref.read(referenceShellProvider.notifier).blankDisplays();
  }

  @override
  Widget build(BuildContext context) {
    final expansion = widget.expansion;
    final bars = ref.watch(
      referenceShellProvider.select(
        (state) => (
          hidden: state.statusBarHidden,
          transient: state.systemBarsTransient,
        ),
      ),
    );
    // Transient bars sit on Android's semi-transparent scrim, light on dark.
    final foreground = bars.transient
        ? const Color(0xFFFFFFFF)
        : _statusForeground(context, ref);
    final progress = expansion.panel;
    final settings = ref.watch(statusBarSettingsProvider);
    final geometry = _StatusGeometry.of(context, settings);
    final homeShown = ref.watch(
      referenceShellProvider.select(
        (state) =>
            state.foregroundWindow == null &&
            !state.overviewVisible &&
            !state.lockLayerVisible,
      ),
    );
    // Lawnchair's Show status bar: off, home has none.
    final hiddenOnHome =
        homeShown &&
        !ref.watch(
          shellSettingsProvider.select(
            (settings) => settings.home.layout.statusBar,
          ),
        );
    final locked = ref.watch(
      referenceShellProvider.select((state) => state.lockLayerVisible),
    );
    // The lock screen draws its own status bar (Android's
    // KeyguardStatusBarView); this strip still pulls the shade over it.
    final shown =
        ReferenceShellMetrics.statusBarShown(MediaQuery.sizeOf(context)) &&
        !ref.watch(
          referenceShellProvider.select((state) => state.lockLayerVisible),
        );

    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: geometry.hitHeight,
      // Android: once the shade is open its header owns the top of the
      // screen; the strip only pulls it down. A drag already under way
      // keeps going (its pointer was routed when it went down).
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, strip) => IgnorePointer(
          ignoring: progress.value >= 0.99,
          child: BesideGamePad(child: strip!),
        ),
        child: Listener(
          onPointerDown: (event) {
            _pointers.add(event.pointer);
            expansion.touchDown(event.pointer);
            // Held there, the game's stats are moved.
            final onStats = gameStatsAt?.call(event.position) ?? false;
            if (!onStats) _taps.down(event);
            if (_pointers.length == 1 &&
                !onStats &&
                settings.brightnessControl &&
                (!locked || settings.brightnessControlLockscreen)) {
              _brightness.down(event, geometry.hitHeight, context);
            } else {
              _brightness.cancel();
            }
          },
          onPointerMove: (event) {
            _taps.move(event);
            _brightness.move(event, geometry.hitHeight);
          },
          onPointerUp: (event) {
            _pointers.remove(event.pointer);
            expansion.touchUp(event.pointer);
            _taps.up(event);
            _brightness.up();
          },
          onPointerCancel: (event) {
            _pointers.remove(event.pointer);
            expansion.touchUp(event.pointer);
            _taps.cancel();
            _brightness.cancel();
          },
          child: ShadeDragDetector(
            behavior: HitTestBehavior.opaque,
            onStart: (details) {
              // Over an app that hides the bar, the first swipe only shows
              // the bars (Android's transient bars); the next one pulls.
              final shell = ref.read(referenceShellProvider);
              if (shell.statusBarHidden) {
                ref.read(referenceShellProvider.notifier).revealSystemBars();
                _owns = false;
                return;
              }
              // A finger sliding the brightness keeps the shade shut.
              if (_brightness.active) {
                _owns = false;
                return;
              }
              // EvolutionX enable_lockscreen_quick_settings: block pulling
              // quick settings from the status bar while locked.
              if ((shell.locked || shell.lockLayerVisible) &&
                  !ref.read(shellSettingsProvider).quickSettings.lockPull) {
                _owns = false;
                return;
              }
              _owns = expansion.beginDrag(
                fromStatusBar: true,
                fingers: _pointers,
                barHeight: geometry.hitHeight,
                fullQs: _quickPulldown(
                  settings.quickPulldown,
                  details.globalPosition.dx,
                  MediaQuery.sizeOf(context).width,
                  Directionality.of(context),
                ),
              );
            },
            onUpdate: (details) {
              // Once the finger sets the brightness, the shade lets go.
              if (_owns && _brightness.active) {
                expansion.endDrag(0.0);
                _owns = false;
              }
              if (_owns) expansion.dragBy(details.delta.dy);
            },
            onEnd: (details) {
              if (_owns) expansion.endDrag(details.primaryVelocity ?? 0.0);
              _owns = false;
            },
            onCancel: () {
              if (_owns) expansion.endDrag(0.0);
              _owns = false;
            },
            // A clock or battery change repaints only the status bar; sharing a
            // picture with the rest of the chrome would damage everything down
            // to the home pill.
            // Android's status bar stays where it is and fades under the
            // shade's scrim as it comes down; the shade's own header takes
            // over the clock and icons.
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: Listenable.merge([progress, expansion.engaged]),
                builder: (context, row) {
                  // The icons leave as soon as the shade moves, on a short
                  // fade of their own (CollapsedStatusBarFragment).
                  final covered = math.max(
                    AospShadeInterpolation.scrimAlpha(progress.value),
                    expansion.engaged.value,
                  );
                  if (covered >= 1 || !shown) return const SizedBox.expand();
                  return Opacity(opacity: 1 - covered, child: row);
                },
                child: _SystemBarSlide(
                  hidden: bars.hidden || hiddenOnHome,
                  from: const Offset(0, -1),
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      if (bars.transient)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: geometry.height,
                          child: const ColoredBox(
                            color: systemBarTransientScrim,
                          ),
                        ),
                      ...geometry.foreground(foreground, homeShown: homeShown),
                      // PhoneStatusBarView's last child: the battery bar
                      // along its top.
                      if (settings.batteryBar)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          child: StatusBatteryBar(
                            battery: ref.watch(batteryProvider),
                            settings: settings,
                            dp: geometry.dp,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Android's semi-transparent system bar (system_bar_background_semi_transparent),
/// behind bars shown transiently over an app that hides them.
const Color systemBarTransientScrim = Color(0x66000000);

/// A system bar the app in front hides moves out past its edge, and back in
/// when an edge swipe shows it: InsetsController's bar animations, in over
/// 275 ms (SYSTEM_INSETS_INTERPOLATOR) and out over 340 ms (FAST_OUT_LINEAR_IN).
class _SystemBarSlide extends StatelessWidget {
  const _SystemBarSlide({
    required this.hidden,
    required this.from,
    required this.child,
  });

  final bool hidden;
  final Offset from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSlide(
    offset: hidden ? from : Offset.zero,
    duration: Duration(milliseconds: hidden ? 340 : 275),
    curve: hidden ? const Cubic(0.4, 0, 1, 1) : const Cubic(0.4, 0, 0.2, 1),
    child: child,
  );
}

/// Android's status bar clock: 14 sp medium in the icon colour
/// (TextAppearance.StatusBar.Clock); Roboto Flex at 600 has Google Sans
/// Medium's stroke. EvolutionX's clock options (Clock.getSmallTime): seconds,
/// the AM/PM marker normal, at 0.7 or gone, a period for the colon, bold,
/// and the date before or after the time, small (0.7) or normal, in its
/// format and case.
class _StatusClock extends ConsumerStatefulWidget {
  const _StatusClock({
    required this.color,
    required this.dp,
    required this.settings,
  });

  final Color color;
  final double dp;
  final ShellStatusBarSettings settings;

  @override
  ConsumerState<_StatusClock> createState() => _StatusClockState();
}

class _StatusClockState extends ConsumerState<_StatusClock> {
  /// Ticks each second while the clock shows seconds.
  Timer? _seconds;

  @override
  void initState() {
    super.initState();
    _syncSeconds();
  }

  @override
  void didUpdateWidget(_StatusClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSeconds();
  }

  void _syncSeconds() {
    if (widget.settings.clockSeconds) {
      _seconds ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      _seconds?.cancel();
      _seconds = null;
    }
  }

  @override
  void dispose() {
    _seconds?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final dp = widget.dp;
    final minute = ref.watch(clockProvider).value ?? DateTime.now();
    final now = settings.clockSeconds ? DateTime.now() : minute;
    final is24 = localizedClockIs24Hour(context);
    final locale = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final small = TextStyle(fontSize: 0.7 * statusTextSize * dp);

    // The time, Android's best pattern for the skeleton Hm, Hms, hm or hms.
    final pattern = settings.clockSeconds
        ? (is24 ? DateFormat.Hms(locale) : DateFormat.jms(locale))
        : (is24 ? DateFormat.Hm(locale) : DateFormat.jm(locale));
    var time = pattern.format(now);
    String? marker;
    if (!is24) {
      // The day half and the space before it, which the AM/PM style sizes
      // or drops.
      final half = DateFormat('a', locale).format(now);
      final at = time.lastIndexOf(half);
      if (at >= 0) {
        var start = at;
        while (start > 0 && time[start - 1].trim().isEmpty) {
          start--;
        }
        marker = time.substring(start, at + half.length);
        time = time.substring(0, start) + time.substring(at + half.length);
      }
    }
    if (settings.clockPeriodSeparator) {
      time = time.replaceAll(':', '.').replaceAll('：', '.');
    }
    final spans = <InlineSpan>[
      TextSpan(text: time),
      if (marker != null && settings.amPm != StatusAmPm.hidden)
        TextSpan(
          text: marker,
          style: settings.amPm == StatusAmPm.small ? small : null,
        ),
    ];

    if (settings.dateDisplay != StatusDateDisplay.none) {
      var date = _dateFormat(settings.dateFormat, locale).format(now);
      date = switch (settings.dateStyle) {
        StatusDateStyle.regular => date,
        StatusDateStyle.lowercase => date.toLowerCase(),
        StatusDateStyle.uppercase => date.toUpperCase(),
      };
      final dateSpan = TextSpan(
        text: date,
        style: settings.dateDisplay == StatusDateDisplay.small ? small : null,
      );
      if (settings.dateAfterTime) {
        spans.addAll([const TextSpan(text: ' '), dateSpan]);
      } else {
        spans.insertAll(0, [dateSpan, const TextSpan(text: ' ')]);
      }
    }

    final text = Transform.translate(
      offset: Offset(0, statusTextDrop * statusTextSize * dp),
      child: Text.rich(
        TextSpan(children: spans),
        maxLines: 1,
        softWrap: false,
        textScaler: TextScaler.noScaling,
        style: ShellText.statusClock.copyWith(
          color: clockChipTextColor(settings) ?? widget.color,
          fontSize: statusTextSize * dp,
          height: 1,
          // Typeface.BOLD adds 300 to the clock's medium weight.
          fontWeight: settings.clockBold ? FontWeight.w800 : FontWeight.w600,
          letterSpacing: 0,
        ),
      ),
    );
    if (settings.clockChip == 0) return text;
    return StatusClockChip(settings: settings, dp: dp, child: text);
  }

  static DateFormat _dateFormat(String pattern, String? locale) {
    try {
      return DateFormat(pattern, locale);
    } on Object {
      return DateFormat('EEE', locale);
    }
  }
}

class _StatusCluster extends ConsumerWidget {
  const _StatusCluster({
    required this.color,
    required this.dp,
    this.bounded = false,
  });

  final Color color;
  final double dp;
  final bool bounded;

  @override
  Widget build(BuildContext context, WidgetRef ref) => StatusCluster(
    battery: ref.watch(batteryProvider),
    color: color,
    scale: dp,
    bounded: bounded,
  );
}

/// Whether the system bars sit over light content, so they draw dark: the
/// status bar's rule, which the gesture handle shares (Android samples the
/// region under each; Larks knows the app's bar colour instead).
bool systemBarsOverLight(BuildContext context, WidgetRef ref) =>
    _statusForeground(context, ref).computeLuminance() < 0.5;

/// SystemUI's single-tone icon colours (DarkIconDispatcher):
/// light_mode_icon_color_single_tone over dark content,
/// dark_mode_icon_color_single_tone over light content.
const Color _iconsOverDark = Color(0xffffffff);
const Color _iconsOverLight = Color(0x99000000);

/// With no app window (home, the lock screen) the bar is over the
/// wallpaper and white, as Android's is unless the wallpaper asks for dark
/// text (no such hint in Larks yet).
Color _statusForegroundFor(ShellColorScheme colors, int? statusColorArgb) {
  if (statusColorArgb == null) {
    return _iconsOverDark;
  }

  final background = Color.alphaBlend(
    Color(statusColorArgb),
    colors.background,
  );
  return background.computeLuminance() > 0.52
      ? _iconsOverLight
      : _iconsOverDark;
}

/// The notification icons after the clock, as Android's status bar shows
/// them (NotificationIconContainer): an icon per notification in the
/// shade's order, alerting ones only (Android leaves silent notifications
/// out unless the tuner's low_priority is on), at most four
/// (max_notif_static_icons) and then a dot.
/// Sizes from AOSP: 22 sp slots holding 15 dp icons, 6 dp after the
/// clock (measured on EvolutionX), a 4 sp dot 3 sp after them.
class _StatusNotificationIcons extends ConsumerWidget {
  const _StatusNotificationIcons({
    required this.color,
    required this.dp,
    this.afterClock = true,
    this.clockGap = 6,
    this.bounded = false,
  });

  final Color color;
  final double dp;

  /// The clock is before the icons, which then start 6 dp after it.
  final bool afterClock;

  /// The gap after the clock in dp.
  final double clockGap;

  /// The row has a width to keep to, beside a cutout: fewer icons then come
  /// before the dot.
  final bool bounded;
  static const int _max = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = ref.watch(
      referenceShellProvider.select((state) => state.lockLayerVisible),
    );
    final state = ref.watch(desktopNotificationsProvider);
    final silentToo = ref.watch(
      statusBarSettingsProvider.select(
        (settings) => settings.shows(StatusIcon.lowPriority),
      ),
    );
    final colored = ref.watch(
      statusBarSettingsProvider.select((settings) => settings.coloredIcons),
    );
    final counts = ref.watch(
      statusBarSettingsProvider.select(
        (settings) => settings.notificationCount,
      ),
    );
    if (locked || state.lockPreview == NotificationPreviewMode.hidden) {
      return const SizedBox.shrink();
    }
    final shown = <DesktopNotification>[
      for (final group in state.groups)
        if (silentToo ||
            !group.members.every(
              (record) =>
                  record.notification.urgency == DesktopNotificationUrgency.low,
            ))
          (group.summary ?? group.members.first).notification,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    if (!bounded) return _icons(shown, _max, colored, counts);
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth / dp - (afterClock ? clockGap : 0);
        final all = math.min(shown.length, _max);
        final fits = all * 22 + (shown.length > _max ? 7 : 0) <= room
            ? all
            : ((room - 7) / 22).floor();
        return fits < 0
            ? const SizedBox.shrink()
            : _icons(shown, fits, colored, counts);
      },
    );
  }

  Widget _icons(
    List<DesktopNotification> shown,
    int most,
    bool colored,
    bool counts,
  ) {
    final overflow = shown.length > most;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: afterClock ? clockGap * dp : 0,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final notification in shown.take(most))
            SizedBox.square(
              dimension: 22 * dp,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Center(
                    child: SizedBox.square(
                      dimension: 15 * dp,
                      child: _StatusNotificationIcon(
                        notification: notification,
                        color: color,
                        colored: colored,
                      ),
                    ),
                  ),
                  if (counts && notification.number > 0)
                    // Android's icon view ends half the status bar's
                    // 27.7 dp below the icon's centre.
                    Positioned(
                      right: 0,
                      bottom: (11 - 27.7 / 2) * dp,
                      width: 18 * dp,
                      height: 18 * dp,
                      child: _NotificationCount(
                        number: notification.number,
                        dp: dp,
                      ),
                    ),
                ],
              ),
            ),
          if (overflow)
            Padding(
              padding: EdgeInsetsDirectional.only(start: 3 * dp),
              child: Container(
                width: 4 * dp,
                height: 4 * dp,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
        ],
      ),
    );
  }
}

/// One notification's status bar icon. Android draws the notification's
/// small icon, white on clear, tinted like the other status icons; until
/// the sender passes one, the app's own icon stands in.
///
/// statusbar_colored_icons (StatusBarIconView.mNewIconStyle): the app's
/// launcher icon instead, untinted.
class _StatusNotificationIcon extends StatelessWidget {
  const _StatusNotificationIcon({
    required this.notification,
    required this.color,
    this.colored = false,
  });

  final DesktopNotification notification;
  final Color color;
  final bool colored;

  @override
  Widget build(BuildContext context) {
    final small = notification.smallIcon;
    return small == null || colored
        ? ClipOval(child: NotificationAppIcon(notification: notification))
        : NotificationSmallIcon(image: small, color: color);
  }
}

/// statusbar_notif_count (StatusBarIconView.placeNumber): the sender's
/// count in AOSP's ic_notification_overlay (the xxhdpi 9-patch, 54 px =
/// 18 dp, unstretched up to three digits), its bottom-right corner on the
/// icon view's: Android's view is the status bar's height (27.7 dp) and
/// the icon sits in its middle. The number is 8 dp bold black, centred in
/// the patch's padding box (14 px left/top, 18 px right/bottom); past 999,
/// "\u221e".
class _NotificationCount extends StatelessWidget {
  const _NotificationCount({required this.number, required this.dp});

  final int number;
  final double dp;

  static final Uint8List _overlay = base64Decode(
    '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'
    'YQ/B/gEK2DLUNeh3cQAAAABJRU5ErkJggg==',
  );

  @override
  Widget build(BuildContext context) {
    final text = number > 999 ? '\u221e' : '$number';
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned.fill(
          child: Image.memory(
            _overlay,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        ),
        Positioned(
          left: 14 / 3 * dp,
          top: 14 / 3 * dp,
          right: 18 / 3 * dp,
          bottom: 18 / 3 * dp,
          child: OverflowBox(
            maxWidth: double.infinity,
            child: Center(
              child: Text(
                text,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: const Color(0xff000000),
                  fontSize: 8 * dp,
                  fontWeight: FontWeight.bold,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// qs_quick_pulldown (QuickSettingsControllerImpl): a pull from the
/// outer quarter on that side, or anywhere, opens the full quick settings.
bool _quickPulldown(
  QuickPulldown mode,
  double x,
  double width,
  TextDirection direction,
) {
  final region = width / 4;
  final rtl = direction == TextDirection.rtl;
  return switch (mode) {
    QuickPulldown.off => false,
    QuickPulldown.right => rtl ? x < region : width - region < x,
    QuickPulldown.left => rtl ? width - region < x : x < region,
    QuickPulldown.always => true,
  };
}

/// Two taps on the status bar, as Android's GestureDetector finds a double
/// tap: the second goes down within 40 to 300 ms of the first going up
/// (DOUBLE_TAP_MIN_TIME, DOUBLE_TAP_TIMEOUT), within the double-tap slop
/// (100 dp) of it, and neither moved past the touch slop (8 dp).
class _StatusBarTaps {
  _StatusBarTaps({required this.onDoubleTap});

  final VoidCallback onDoubleTap;

  static const Duration _minGap = Duration(milliseconds: 40);
  static const Duration _maxGap = Duration(milliseconds: 300);
  static const double _touchSlop = 8 * 2.925;
  static const double _doubleTapSlop = 100 * 2.925;

  int? _pointer;
  Offset? _down;
  bool _still = false;
  bool _second = false;
  Offset? _lastUp;
  Duration? _lastUpTime;

  void down(PointerDownEvent event) {
    if (_pointer != null) {
      cancel();
      return;
    }
    final lastUp = _lastUp;
    final lastUpTime = _lastUpTime;
    final gap = lastUpTime == null ? null : event.timeStamp - lastUpTime;
    _second =
        lastUp != null &&
        gap != null &&
        gap >= _minGap &&
        gap <= _maxGap &&
        (event.position - lastUp).distance <= _doubleTapSlop;
    _pointer = event.pointer;
    _down = event.position;
    _still = true;
  }

  void move(PointerMoveEvent event) {
    final down = _down;
    if (event.pointer != _pointer || down == null) return;
    if ((event.position - down).distance > _touchSlop) _still = false;
  }

  void up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (!_still) {
      _lastUp = null;
      _lastUpTime = null;
      return;
    }
    if (_second) {
      _lastUp = null;
      _lastUpTime = null;
      onDoubleTap();
      return;
    }
    _lastUp = event.position;
    _lastUpTime = event.timeStamp;
  }

  void cancel() {
    _pointer = null;
    _still = false;
    _lastUp = null;
    _lastUpTime = null;
  }
}

/// EvolutionX's status bar brightness control (CentralSurfacesImpl
/// .brightnessControl): a finger held still on the bar for 750 ms, or
/// moving sideways for more than 20 of its touch events, sets the
/// brightness from where it went down, by the share of the screen's width
/// it has moved since. A move down past the touch slop is a pull instead.
class _StatusBarBrightness {
  _StatusBarBrightness(this.ref);

  final WidgetRef ref;

  static const Duration _longPress = Duration(milliseconds: 750);
  static const int _lingerThreshold = 20;
  static const double _touchSlop = 8 * 2.925;

  Timer? _timer;
  int _linger = 0;
  Offset? _down;
  double _width = 1;
  double? _start;
  double _level = 0;
  DisplayOutput? _output;

  /// The finger sets the brightness now.
  bool get active => _linger > _lingerThreshold;

  void down(PointerDownEvent event, double barHeight, BuildContext context) {
    cancel();
    if (event.position.dy >= barHeight) return;
    _down = event.position;
    _width = MediaQuery.sizeOf(context).width;
    _output = ref
        .read(sceneDisplayLayoutProvider(ShellPart.of(context)))
        ?.mainOutput;
    _timer = Timer(_longPress, () {
      // NotificationPanelViewController: GESTURE_START, played as the
      // SWIPE_THRESHOLD_INDICATOR token.
      Haptic.click.play(scale: 0.7);
      _linger = _lingerThreshold + 1;
      _adjust(_down!.dx);
    });
  }

  void move(PointerMoveEvent event, double barHeight) {
    final down = _down;
    if (down == null) return;
    if (event.position.dy >= barHeight && !active) {
      _linger = 0;
      _timer?.cancel();
      return;
    }
    if (active) {
      _adjust(event.position.dx);
      return;
    }
    final dx = (event.position.dx - down.dx).abs();
    final dy = (event.position.dy - down.dy).abs();
    if (dy > dx && dy > _touchSlop) {
      _timer?.cancel();
      _linger = 0;
    } else if (dx > dy) {
      _linger++;
    }
    if (dx > _touchSlop || dy > _touchSlop) _timer?.cancel();
    if (active) _adjust(event.position.dx);
  }

  void _adjust(double x) {
    final output = _output;
    if (output == null) return;
    final controller = ref.read(displayBrightnessProvider.notifier);
    if (_start == null) {
      _start =
          ref.read(displayBrightnessProvider).levels[output.monitorId] ?? 0.72;
      _down = Offset(x, _down!.dy);
      _level = _start!;
      return;
    }
    _level = (_start! + (x - _down!.dx) / _width).clamp(0.01, 1.0);
    controller.setLevel(output, _level);
  }

  void up() {
    final output = _output;
    if (active && _start != null && output != null) {
      ref.read(displayBrightnessProvider.notifier).commitLevel(output, _level);
    }
    cancel();
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _linger = 0;
    _down = null;
    _start = null;
    _output = null;
  }
}
