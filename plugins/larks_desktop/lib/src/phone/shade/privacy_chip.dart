import 'dart:async' show Timer;
import 'dart:io' as io show pid;
import 'dart:io' show Directory, File, Link, Process;
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../core/motion/android_motion.dart';
import '../theme/phone_scheme.dart';
import 'quick_settings_dialogs.dart';
import 'shade_expansion.dart';
import 'shade_launch.dart' show openPhoneSettingsFromShade;

// Android's privacy indicator: OngoingPrivacyChip in the status bar (a
// system event that shrinks to the privacy dot), the dot itself
// (ScreenDecorations' system_animation_ongoing_dot) and the shade header's
// chip. Sizes and timings are SystemUI's (dimens ongoing_appops_chip_*,
// SystemEventChipAnimationControllerImpl, StatusBarSystemEventDefaultAnimator,
// SystemStatusAnimationSchedulerImpl); colours were measured on EvolutionX.
// The icon shapes are Material Symbols as SystemUI ships them
// (ic_privacy_camera, ic_privacy_mic, ic_privacy_location; Apache 2.0).

/// A sensor the privacy indicator reports, in PrivacyType's order.
enum PrivacyKind { camera, microphone, location }

String _svg(String path) =>
    '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
    'viewBox="0 0 960 960"><path d="$path" fill="#ffffff"/></svg>';

final Map<PrivacyKind, String> _art = {
  PrivacyKind.camera: _svg(
    'M160,800Q127,800 103.5,776.5Q80,753 80,720L80,240Q80,207 103.5,183.5'
    'Q127,160 160,160L640,160Q673,160 696.5,183.5Q720,207 720,240L720,420'
    'L846,294Q856,284 868,289Q880,294 880,308L880,652Q880,666 868,671'
    'Q856,676 846,666L720,540L720,720Q720,753 696.5,776.5Q673,800 640,800'
    'L160,800Z',
  ),
  PrivacyKind.microphone: _svg(
    'M480,560Q430,560 395,525Q360,490 360,440L360,200Q360,150 395,115'
    'Q430,80 480,80Q530,80 565,115Q600,150 600,200L600,440Q600,490 565,525'
    'Q530,560 480,560ZM440,800L440,717Q348,704 282.5,639Q217,574 203,481'
    'Q201,464 212,452Q223,440 240,440Q257,440 268.5,451.5Q280,463 284,480'
    'Q298,550 353.5,595Q409,640 480,640Q552,640 607,594.5Q662,549 676,480'
    'Q680,463 691.5,451.5Q703,440 720,440Q737,440 748,452Q759,464 757,481'
    'Q743,572 678,638Q613,704 520,717L520,800Q520,817 508.5,828.5'
    'Q497,840 480,840Q463,840 451.5,828.5Q440,817 440,800Z',
  ),
  PrivacyKind.location: _svg(
    'M480,880Q466,880 456,872Q446,864 441,851Q422,795 393.5,746'
    'Q365,697 314,631Q263,565 231.5,505Q200,445 200,360Q200,243 281.5,161.5'
    'Q363,80 480,80Q597,80 678.5,161.5Q760,243 760,360Q760,451 725.5,511.5'
    'Q691,572 646,631Q592,703 564.5,750.5Q537,798 519,851Q514,865 503.5,872.5'
    'Q493,880 480,880ZM480,460Q522,460 551,431Q580,402 580,360'
    'Q580,318 551,289Q522,260 480,260Q438,260 409,289Q380,318 380,360'
    'Q380,402 409,431Q438,460 480,460Z',
  ),
};

/// privacy_chip_background and privacy_chip_location_only_background.
const Color _green = Color(0xFF3DDC84);
const Color _blue = Color(0xFF4E8FF8);

/// The status bar chip's icons (colorPrimary of its theme, measured).
const Color _onStatusChip = Color(0xFF171C1F);

/// The shade header's chip: icons on the green and the blue, and its pill.
const Color _onGreen = Color(0xFF00522B);
const Color _onBlue = Color(0xFF001945);
const Color _headerPill = Color(0xFF10161A);

/// The sensors in use that the status bar tuner shows, in PrivacyType's order.
List<PrivacyKind> privacyKinds(PrivacyUsage usage, ShellStatusBarSettings s) {
  final media = s.shows(StatusIcon.cameraPrivacy);
  return [
    if (media && usage.camera) PrivacyKind.camera,
    if (media && usage.microphone) PrivacyKind.microphone,
    if (s.shows(StatusIcon.locationPrivacy) && usage.location)
      PrivacyKind.location,
  ];
}

/// [privacyKinds] of what is in use now.
final privacyKindsProvider = Provider<List<PrivacyKind>>((ref) {
  final usage = ref.watch(privacyUsageProvider);
  final settings = ref.watch(shellSettingsProvider.select((s) => s.statusBar));
  return privacyKinds(usage, settings);
});

String _description(BuildContext context, PrivacyUsage usage) {
  final l10n = context.l10n;
  String label(String text, List<String> apps) =>
      apps.isEmpty ? text : '$text: ${apps.join(', ')}';
  return [
    if (usage.camera) label(l10n.privacyCameraInUse, usage.cameraApps),
    if (usage.microphone)
      label(l10n.privacyMicrophoneInUse, usage.microphoneApps),
    if (usage.location) label(l10n.privacyLocationInUse, usage.locationApps),
  ].join('. ');
}

Widget _icon(PrivacyKind kind, double size, Color color) => SvgPicture.string(
  _art[kind]!,
  width: size,
  height: size,
  colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
);

/// The shade header's privacy chip, which takes the status icons' place:
/// camera and microphone share one green capsule, location is a blue
/// circle 2 dp after it, all on a dark pill with a chevron. 24 dp items
/// (6 dp padding, 16 dp icons 4 dp apart) in a 32 dp pill, measured on
/// EvolutionX. [scale] is logical pixels per dp.
class HeaderPrivacyChip extends ConsumerWidget {
  const HeaderPrivacyChip({super.key, this.scale = 1});

  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kinds = ref.watch(privacyKindsProvider);
    if (kinds.isEmpty) return const SizedBox.shrink();
    final s = scale;
    final media = kinds.where((k) => k != PrivacyKind.location).toList();
    final location = kinds.contains(PrivacyKind.location);
    Widget item(List<PrivacyKind> icons, Color fill, Color tint) => Container(
      height: 24 * s,
      constraints: BoxConstraints(minWidth: 24 * s),
      padding: EdgeInsets.symmetric(horizontal: icons.length > 1 ? 6 * s : 0),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(12 * s),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < icons.length; i++) ...[
            if (i > 0) SizedBox(width: 4 * s),
            _icon(icons[i], 16 * s, tint),
          ],
        ],
      ),
    );
    return Semantics(
      button: true,
      label: _description(context, ref.watch(privacyUsageProvider)),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          if (box == null || !box.hasSize) return;
          showPrivacyDialog(ref, box.localToGlobal(Offset.zero) & box.size);
        },
        child: Container(
          height: 32 * s,
          padding: EdgeInsetsDirectional.only(start: 4 * s, end: 5 * s),
          decoration: BoxDecoration(
            color: _headerPill,
            borderRadius: BorderRadius.circular(16 * s),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (media.isNotEmpty) item(media, _green, _onGreen),
              if (media.isNotEmpty && location) SizedBox(width: 2 * s),
              if (location) item(const [PrivacyKind.location], _blue, _onBlue),
              SizedBox(width: 2 * s),
              Icon(
                Icons.chevron_right_rounded,
                size: 16 * s,
                color: const Color(0xFFE0E6EE),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// SystemStatusAnimationSchedulerKt's interpolators.
const Curve _xMoveOut = Cubic(0.33, 0, 0, 1);
const Curve _xMoveIn = Cubic(0, 0, 0, 1);
const Curve _widthToDot1 = Cubic(0.44, 0, 0.25, 1);
const Curve _widthToDot2 = Cubic(0.3, 0, 0.26, 1);
const Curve _heightToDot1 = Cubic(0.4, 0, 0.17, 1);
const Curve _heightToDot2 = Cubic(0.3, 0, 0, 1);
const Curve _moveToDot = Cubic(0, 0, 0.05, 1);

/// The status bar's privacy event around its right-hand icons ([child]):
/// when a sensor starts being used, the icons move 15 dp toward the start
/// and fade, the green chip grows in at the row's end, stays 3.5 s, then
/// shrinks into the privacy dot in the corner ([PrivacyDot]) while the icons
/// come back from 7 dp. [dp] is logical pixels per dp; [endInset] is how far
/// the row's end is from the screen's right edge, in logical pixels.
class StatusPrivacyEvent extends ConsumerStatefulWidget {
  const StatusPrivacyEvent({
    super.key,
    required this.child,
    required this.dp,
    required this.endInset,
  });

  final Widget child;
  final double dp;
  final double endInset;

  /// SystemStatusAnimationSchedulerImpl: the chip shows this long from the
  /// start of its event (a coroutine delay, not scaled by the animator
  /// duration scale).
  static const double holdMs = 3500;

  /// The dot's right edge from the screen's, in dp (6 dp dot centred 10 dp
  /// in, measured).
  static const double dotRight = 7;

  @override
  ConsumerState<StatusPrivacyEvent> createState() => _StatusPrivacyEventState();
}

/// The status bar's privacy event, kept outside the status row: the row is
/// rebuilt from scratch at times (the bars turning transient, the shade's
/// scrim covering it), and the event has to go on through that.
class PrivacyEventTimeline {
  PrivacyEventTimeline._();

  final Stopwatch _clock = Stopwatch()..start();
  Timer? _endTimer;
  double _startMs = 0;

  /// The chip is out: its event plays. The dot waits for it.
  final ValueNotifier<bool> showing = ValueNotifier(false);

  List<PrivacyKind> shown = const [];

  /// Where the chip starts leaving, in ms since the event started.
  double? exitAt;
  bool toDot = true;

  /// Android milliseconds scaled as the phone plays them.
  static double ms(double ms) => androidDuration(ms).inMicroseconds / 1000;

  double get elapsed => _clock.elapsedMicroseconds / 1000 - _startMs;

  double get _end => (exitAt ?? StatusPrivacyEvent.holdMs) + ms(500);

  void _scheduleEnd() {
    _endTimer?.cancel();
    final left = math.max(0.0, _end - elapsed);
    _endTimer = Timer(Duration(microseconds: (left * 1000).round()), () {
      showing.value = false;
    });
  }

  void _start(List<PrivacyKind> kinds) {
    shown = kinds;
    exitAt = null;
    toDot = true;
    _startMs = _clock.elapsedMicroseconds / 1000;
    showing.value = true;
    _scheduleEnd();
  }

  void onKinds(List<PrivacyKind>? previous, List<PrivacyKind> next) {
    final before = previous ?? const <PrivacyKind>[];
    final running = showing.value;
    if (next.any((kind) => !before.contains(kind))) {
      if (running && exitAt == null) {
        shown = next;
      } else {
        _start(next);
      }
    } else if (next.isEmpty && running && exitAt == null) {
      // Nothing in use any more: the chip leaves without a dot.
      exitAt = math.min(elapsed, StatusPrivacyEvent.holdMs);
      toDot = false;
      _scheduleEnd();
    } else if (running && next.isNotEmpty) {
      shown = next;
    }
  }

  void dispose() {
    _endTimer?.cancel();
    showing.dispose();
  }
}

/// The one privacy event timeline, alive while the privacy dot is mounted.
final privacyEventProvider = Provider<PrivacyEventTimeline>((ref) {
  final timeline = PrivacyEventTimeline._();
  ref.listen<List<PrivacyKind>>(privacyKindsProvider, timeline.onKinds);
  ref.onDispose(timeline.dispose);
  return timeline;
});

class _StatusPrivacyEventState extends ConsumerState<StatusPrivacyEvent>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => setState(() {}));
  PrivacyEventTimeline? _timeline;

  void _onShowing() {
    final on = _timeline!.showing.value;
    if (on && !_ticker.isActive) _ticker.start();
    if (!on && _ticker.isActive) _ticker.stop();
    setState(() {});
  }

  @override
  void dispose() {
    _timeline?.showing.removeListener(_onShowing);
    _ticker.dispose();
    super.dispose();
  }

  static double _ms(double ms) => PrivacyEventTimeline.ms(ms);

  double _seg(double t, double delay, double duration) {
    final d = _ms(duration);
    if (d <= 0) return t >= _ms(delay) ? 1 : 0;
    return ((t - _ms(delay)) / d).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final timeline = ref.watch(privacyEventProvider);
    if (!identical(timeline, _timeline)) {
      _timeline?.showing.removeListener(_onShowing);
      _timeline = timeline..showing.addListener(_onShowing);
      if (timeline.showing.value && !_ticker.isActive) _ticker.start();
    }
    final child = widget.child;
    if (!timeline.showing.value) return child;
    final shown = timeline.shown;
    final toDot = timeline.toDot;
    final dp = widget.dp;
    final t = timeline.elapsed;
    final exitAt = timeline.exitAt ?? StatusPrivacyEvent.holdMs;
    // The chip at full size: 10 dp margins, 16 dp icons 4 dp apart,
    // 56 to 76 dp wide, 24 dp tall.
    final n = shown.length;
    final full = (20 + 16 * n + 4 * math.max(0, n - 1))
        .clamp(56, 76)
        .toDouble();
    double iconsX;
    double iconsAlpha;
    double width;
    double height = 24;
    double shift = 0;
    double windowAlpha;
    double contentAlpha;
    if (t < exitAt) {
      iconsX = -15 * _xMoveOut.transform(_seg(t, 0, 383));
      iconsAlpha = 1 - _seg(t, 0, 133);
      windowAlpha = _seg(t, 117, 83);
      contentAlpha = _seg(t, 167, 167);
      width = lerpDouble(10, full, _xMoveIn.transform(_seg(t, 117, 383)))!;
    } else {
      final e = t - exitAt;
      iconsX = 7 * (1 - _xMoveIn.transform(_seg(e, 117, 383)));
      iconsAlpha = _seg(e, 183, 83);
      if (toDot) {
        final dot = 6.0;
        width = e < _ms(150)
            ? lerpDouble(full, 10, _widthToDot1.transform(_seg(e, 0, 150)))!
            : lerpDouble(10, dot, _widthToDot2.transform(_seg(e, 150, 333)))!;
        height = e < _ms(233)
            ? lerpDouble(24, 12, _heightToDot1.transform(_seg(e, 133, 100)))!
            : lerpDouble(12, dot, _heightToDot2.transform(_seg(e, 233, 250)))!;
        final travel = widget.endInset / dp - StatusPrivacyEvent.dotRight;
        shift = travel * _moveToDot.transform(_seg(e, 50, 183));
        windowAlpha = 1;
        contentAlpha = 1 - _seg(e, 0, 100);
      } else {
        width = lerpDouble(full, 10, _xMoveOut.transform(_seg(e, 0, 383)))!;
        windowAlpha = 1 - _seg(e, 100, 100);
        contentAlpha = 1 - _seg(e, 0, 83);
      }
    }
    final locationOnly = shown.every((k) => k == PrivacyKind.location);
    final chip = Opacity(
      opacity: windowAlpha,
      child: Container(
        width: width * dp,
        height: height * dp,
        decoration: BoxDecoration(
          color: locationOnly ? _blue : _green,
          borderRadius: BorderRadius.circular(28 * dp),
        ),
        clipBehavior: Clip.antiAlias,
        // Loose, so the icons keep their size and stay centred while
        // the chip is narrower or shorter than they are.
        child: OverflowBox(
          minWidth: 0,
          minHeight: 0,
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: Opacity(
            opacity: contentAlpha,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) SizedBox(width: 4 * dp),
                  _icon(shown[i], 16 * dp, _onStatusChip),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      alignment: AlignmentDirectional.centerEnd,
      children: [
        Transform.translate(
          offset: Offset(iconsX * dp, 0),
          child: Opacity(opacity: iconsAlpha, child: child),
        ),
        PositionedDirectional(
          end: -shift * dp,
          child: Semantics(
            label: _description(context, ref.read(privacyUsageProvider)),
            child: chip,
          ),
        ),
      ],
    );
  }
}

/// The privacy dot: 6 dp, green, in the top right corner while a sensor is
/// in use and the status bar's chip is not out; above apps that hide the
/// status bar too, as Android's ScreenDecorations. Hidden as the shade
/// opens, where the header's chip shows. [dp] is logical pixels per dp and
/// [centreY] the status row's centre in logical pixels.
class PrivacyDot extends ConsumerWidget {
  const PrivacyDot({
    super.key,
    required this.dp,
    required this.centreY,
    required this.expansion,
  });

  final double dp;
  final double centreY;
  final ShadeExpansion expansion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kinds = ref.watch(privacyKindsProvider);
    if (kinds.isEmpty) return const SizedBox.shrink();
    return Positioned(
      right: StatusPrivacyEvent.dotRight * dp,
      top: centreY - 3 * dp,
      width: 6 * dp,
      height: 6 * dp,
      child: IgnorePointer(
        child: ValueListenableBuilder<bool>(
          valueListenable: ref.watch(privacyEventProvider).showing,
          builder: (context, chip, _) => AnimatedBuilder(
            animation: expansion.panel,
            builder: (context, _) {
              final open = expansion.panel.value.clamp(0.0, 1.0);
              final alpha = chip ? 0.0 : 1 - open;
              if (alpha <= 0) return const SizedBox.shrink();
              return Opacity(
                opacity: alpha,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: _green,
                    shape: BoxShape.circle,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Android's privacy dialog (PrivacyDialogV2), from the shade header's chip:
/// "Microphone, camera and location", "Recent app use", a card per sensor in
/// use with the apps using it, and Done. Measured on EvolutionX: 80 dp cards
/// 8 dp apart with a 32 dp icon circle in the sensor's light colour, 16 and
/// 14 sp text. Larks keeps no access history, so there is no "recently used"
/// row and no "See recent access".
void showPrivacyDialog(WidgetRef ref, Rect origin) {
  showQuickSettingsDialog(
    ref,
    keyName: 'privacy-dialog',
    debugLabel: 'Privacy',
    origin: origin,
    builder: (close) => _PrivacyDialogContent(
      onDone: close.call,
      onManage: () {
        openPhoneSettingsFromShade(ref, 'privacy');
        close.now();
      },
    ),
  );
}

class _PrivacyDialogContent extends ConsumerWidget {
  const _PrivacyDialogContent({required this.onDone, required this.onManage});

  final VoidCallback onDone;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final usage = ref.watch(privacyUsageProvider);
    final rows = <(PrivacyKind, String, List<String>)>[
      if (usage.camera)
        (PrivacyKind.camera, l10n.privacyCamera, usage.cameraApps),
      if (usage.microphone)
        (PrivacyKind.microphone, l10n.privacyMicrophone, usage.microphoneApps),
      if (usage.location)
        (PrivacyKind.location, l10n.privacyLocation, usage.locationApps),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            children: [
              Text(
                l10n.privacyDialogTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 24,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.privacyDialogSubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final row in rows)
                  _PrivacyCard(
                    key: ValueKey(row.$1),
                    kind: row.$1,
                    title: row.$2,
                    apps: row.$3,
                    onManage: onManage,
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDone,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(color: scheme.outline),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    l10n.quickSettingsDone,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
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

/// One sensor's card in the privacy dialog (privacy_dialog_item_v2): the
/// header, which expands the card, and under it a full-width bordered
/// "Close this app" per app it can close and "Manage access". 80 dp header,
/// 28 dp corners and 8 dp between cards, as measured on EvolutionX.
class _PrivacyCard extends StatefulWidget {
  const _PrivacyCard({
    super.key,
    required this.kind,
    required this.title,
    required this.apps,
    required this.onManage,
  });

  final PrivacyKind kind;
  final String title;
  final List<String> apps;
  final VoidCallback onManage;

  @override
  State<_PrivacyCard> createState() => _PrivacyCardState();
}

class _PrivacyCardState extends State<_PrivacyCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final apps = widget.apps;
    Widget button(String label, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outline),
              borderRadius: BorderRadius.circular(28),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: scheme.primaryFixed,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
    final closable = _expanded
        ? [
            for (final app in apps)
              if (PrivacyAppCloser.canClose(app)) app,
          ]
        : const <String>[];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _expanded,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _expanded = !_expanded),
              child: SizedBox(
                height: 80,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.primaryFixed,
                          shape: BoxShape.circle,
                        ),
                        child: _icon(
                          widget.kind,
                          16,
                          scheme.onPrimaryFixedVariant,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              apps.isEmpty
                                  ? l10n.privacyInUse
                                  : l10n.privacyInUseBy(apps.join(', ')),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final app in closable)
                    button(
                      closable.length > 1
                          ? '${l10n.privacyCloseApp} ($app)'
                          : l10n.privacyCloseApp,
                      () => PrivacyAppCloser.close(app),
                    ),
                  button(l10n.privacyManageAccess, widget.onManage),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Closes an app the privacy watcher names, as Android's "Close this app"
/// force-stops it: SIGTERM to this user's processes running that program.
/// Only Linux apps: Android apps run in LarksDroid's container under other
/// ids (and its own service is left alone), and Larks' own processes and
/// the sound and camera services never count.
abstract final class PrivacyAppCloser {
  static const Set<String> _never = {
    'larksd',
    'larks-shell',
    'pipewire',
    'pipewire-pulse',
    'wireplumber',
    'braun',
    'braun-loopback',
    'systemd',
  };

  static List<int> _pids(String app) {
    if (_never.contains(app) || app.contains('/')) return const [];
    final me = io.pid;
    final out = <int>[];
    final Directory proc;
    try {
      proc = Directory('/proc');
    } on Object {
      return const [];
    }
    final uid = _uid();
    if (uid == null) return const [];
    for (final entry in proc.listSync(followLinks: false)) {
      final pid = int.tryParse(
        entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => ''),
      );
      if (pid == null || pid == me) continue;
      try {
        final status = File('/proc/$pid/status').readAsLinesSync();
        final line = status.firstWhere((l) => l.startsWith('Uid:'));
        if (line.split(RegExp(r'\s+'))[1] != '$uid') continue;
        final exe = Link('/proc/$pid/exe').targetSync();
        if (exe.split('/').last.replaceAll(' (deleted)', '') != app) continue;
        final cgroup = File('/proc/$pid/cgroup').readAsStringSync();
        if (cgroup.contains('larksdroid')) continue;
        out.add(pid);
      } on Object {
        continue;
      }
    }
    return out;
  }

  static int? _uid() {
    try {
      final line = File('/proc/self/status')
          .readAsLinesSync()
          .firstWhere((l) => l.startsWith('Uid:'));
      return int.tryParse(line.split(RegExp(r'\s+'))[1]);
    } on Object {
      return null;
    }
  }

  static bool canClose(String app) => _pids(app).isNotEmpty;

  static void close(String app) {
    for (final pid in _pids(app)) {
      Process.killPid(pid);
    }
  }
}
