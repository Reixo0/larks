import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_sdk/system.dart' show BatteryStatus;
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellWallpaper;
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/tokens.dart' show ShellText;

import '../../core/motion/android_motion.dart' show androidDuration;
import '../../core/state/quick_settings.dart';
import '../theme/phone_scheme.dart' show PhoneSurfaceEffects, phoneSchemeOf;
import '../notifications/notification_media.dart' show NotificationAppIcon;
import 'dynamic_bar.dart';
import 'dynamic_bar_colors.dart';
import 'screen_aligned.dart';

// The Dynamic Bar on the lock screen (AxDynamicBarKeyguardChip, the
// owner's EvolutionX build): in place of the keyguard indication, a glass
// pill. With no event to show it is the battery chip: the charging line
// and, under it, the charging stats.

/// What the battery reports beyond its level, for the charging line
/// (KeyguardIndicationController's BatteryStatus).
@immutable
class KeyguardBatteryReadings {
  const KeyguardBatteryReadings({
    this.currentMicroAmps = 0,
    this.voltageMicroVolts = 0,
    this.tempDeciC = 0,
    this.timeToFullSeconds = 0,
    this.wireless = false,
  });

  /// Into the battery; 0 or less while it discharges.
  final int currentMicroAmps;
  final int voltageMicroVolts;
  final int tempDeciC;

  /// The firmware's estimate, 0 when it has none.
  final int timeToFullSeconds;

  /// A wireless charger is online.
  final bool wireless;

  @override
  bool operator ==(Object other) =>
      other is KeyguardBatteryReadings &&
      other.currentMicroAmps == currentMicroAmps &&
      other.voltageMicroVolts == voltageMicroVolts &&
      other.tempDeciC == tempDeciC &&
      other.timeToFullSeconds == timeToFullSeconds &&
      other.wireless == wireless;

  @override
  int get hashCode => Object.hash(
    currentMicroAmps,
    voltageMicroVolts,
    tempDeciC,
    timeToFullSeconds,
    wireless,
  );
}

/// The battery's readings every 2 s while something shows them.
final keyguardBatteryReadingsProvider =
    StreamProvider.autoDispose<KeyguardBatteryReadings>((ref) async* {
      KeyguardBatteryReadings? last;
      while (true) {
        final next = await _readBattery();
        if (next != last) yield next;
        last = next;
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    });

Future<KeyguardBatteryReadings> _readBattery() async {
  Future<String?> read(String path) async {
    try {
      return (await File(path).readAsString()).trim();
    } on Object {
      return null;
    }
  }

  var current = 0, voltage = 0, temp = 0, toFull = 0;
  var wireless = false;
  try {
    await for (final entry in Directory('/sys/class/power_supply').list()) {
      final path = entry.path;
      switch (await read('$path/type')) {
        case 'Battery':
          if (await read('$path/present') == '0') continue;
          current = int.tryParse(await read('$path/current_now') ?? '') ?? 0;
          voltage = int.tryParse(await read('$path/voltage_now') ?? '') ?? 0;
          temp = int.tryParse(await read('$path/temp') ?? '') ?? 0;
          toFull =
              int.tryParse(await read('$path/time_to_full_avg') ?? '') ??
              int.tryParse(await read('$path/time_to_full_now') ?? '') ??
              0;
        case 'Wireless':
          if (await read('$path/online') == '1') wireless = true;
      }
    }
  } on Object {
    // No power supplies: nothing to add.
  }
  return KeyguardBatteryReadings(
    currentMicroAmps: current,
    voltageMicroVolts: voltage,
    tempDeciC: temp,
    timeToFullSeconds: toFull,
    wireless: wireless,
  );
}

/// The keyguard's power indication (computePowerChargingStringIndication):
/// the charging line, then with [chargingStats] the battery's current,
/// power, voltage and temperature ("1.6A · 6.7W · 4.1V · 34.0°C"), or
/// empty while not plugged in.
List<String> keyguardChargingLines(
  AppLocalizations l10n, {
  required BatteryStatus battery,
  required ShellPowerStatus power,
  required KeyguardBatteryReadings readings,
  required bool chargingStats,
}) {
  final percent = battery.capacity;
  if (percent == null) return const [];
  if (!battery.charging) {
    // keyguard_charged while plugged in and full.
    return power.state == 'idle' && percent >= 100
        ? [l10n.lockIndicationCharged]
        : const [];
  }
  final seconds = readings.timeToFullSeconds;
  final String line;
  if (seconds > 0) {
    final time = shortChargeDuration(l10n, seconds);
    line = readings.wireless
        ? l10n.lockIndicationChargingWirelesslyTime(percent, time)
        : power.fastCharge
        ? l10n.lockIndicationChargingRapidlyTime(percent, time)
        : l10n.lockIndicationChargingTime(percent, time);
  } else {
    line = readings.wireless
        ? l10n.lockIndicationChargingWirelessly(percent)
        : power.fastCharge
        ? l10n.lockIndicationChargingRapidly(percent)
        : l10n.lockIndicationCharging(percent);
  }
  if (!chargingStats) return [line];
  // config_currentInfoDivider 1: the readings are in micro units.
  final current = readings.currentMicroAmps;
  final details = <String>[
    if (current >= 1000000)
      '${(current / 1000000).toStringAsFixed(1)}A'
    else if (current > 0)
      '${(current / 1000).toStringAsFixed(0)}mA',
    if (current > 0 && readings.voltageMicroVolts > 0)
      '${(current / 1e6 * readings.voltageMicroVolts / 1e6).toStringAsFixed(1)}W',
    if (readings.voltageMicroVolts > 0)
      '${(readings.voltageMicroVolts / 1e6).toStringAsFixed(1)}V',
    if (readings.tempDeciC > 0)
      '${(readings.tempDeciC / 10).toStringAsFixed(1)}°C',
  ];
  return [line, if (details.isNotEmpty) details.join(' · ')];
}

/// Formatter.formatShortElapsedTimeRoundingUpToMinutes.
String shortChargeDuration(AppLocalizations l10n, int seconds) {
  final minutes = (seconds / 60).ceil();
  final hours = minutes ~/ 60, rest = minutes % 60;
  if (hours == 0) return l10n.durationShortMinutes(minutes);
  if (rest == 0) return l10n.durationShortHours(hours);
  return l10n.durationShortHoursMinutes(hours, rest);
}

/// The lock screen's charging lines, for the chip and the plain indication.
List<String> watchKeyguardChargingLines(BuildContext context, WidgetRef ref) {
  final battery = ref.watch(batteryProvider);
  final readings =
      ref.watch(keyguardBatteryReadingsProvider).value ??
      const KeyguardBatteryReadings();
  return keyguardChargingLines(
    context.l10n,
    battery: battery,
    power: ref.watch(effectivePowerStatusProvider),
    readings: readings,
    chargingStats: ref.watch(
      shellSettingsProvider.select((s) => s.lockScreen.chargingStats),
    ),
  );
}

/// KeyguardBatteryChip: the battery on the glass pill. Charging: the
/// pulsing bolt, the charging line and the stats under it; otherwise (with
/// Battery info on lock screen set to Always) the battery's outline, its
/// level and Charging, Saver or nothing.
class KeyguardBatteryChip extends ConsumerWidget {
  const KeyguardBatteryChip({super.key, required this.dp});

  /// Logical pixels per Android dp.
  final double dp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(
      shellSettingsProvider.select(
        (s) => s.statusBar.dynamicBarKeyguardBattery,
      ),
    );
    final battery = ref.watch(batteryProvider);
    if (mode <= 0 || (mode == 1 && !battery.charging)) {
      return const SizedBox.shrink();
    }
    final powerSave =
        ref.watch(quickSettingsProvider.select((s) => s.profile)) ==
        PowerProfile.powerSave;
    final scheme = phoneSchemeOf(context);
    final accent = battery.charging
        ? const Color(0xFF66BB6A)
        : powerSave
        ? const Color(0xFFFFA726)
        : scheme.surfaceContainerHighest;
    final content = dynamicBarContentOn(accent);
    final lines = battery.charging
        ? watchKeyguardChargingLines(context, ref)
        : const <String>[];
    final twoLines = battery.charging && lines.length >= 2;

    final Widget label;
    if (battery.charging) {
      label = twoLines
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _line(lines[0], _pill(content)),
                _line(
                  lines[1],
                  _pill(content.withValues(alpha: 0.7), size: 10),
                ),
              ],
            )
          : _line(
              lines.isEmpty ? '${battery.capacity ?? 0}%' : lines.first,
              _pill(content.withValues(alpha: 0.7)),
            );
    } else {
      final l10n = context.l10n;
      final small = _small(content.withValues(alpha: 0.7));
      final dim = _small(content.withValues(alpha: 0.5));
      label = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 130 * dp),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${battery.capacity ?? 0}%',
                style: _pill(content),
              ),
              if (powerSave) ...[
                TextSpan(text: ' · ', style: dim),
                TextSpan(text: l10n.dynamicBarSaver, style: small),
              ],
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.clip,
          softWrap: false,
        ),
      );
    }

    return _GlassPill(
      dp: dp,
      // Wider than Android's 180 dp (owner): the 'Full in' time fits.
      maxWidth: 300,
      height: twoLines ? 48 : 36,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // BatteryIconSize: the chip's 36 dp less 16, 20 dp; the battery
          // 1.6 times as wide.
          SizedBox(
            width: (battery.charging ? 20 : 32) * dp,
            height: 20 * dp,
            child: battery.charging
                ? _ChargingBolt(color: content)
                : _BatteryOutline(level: battery.capacity ?? 0, color: content),
          ),
          SizedBox(width: 4 * dp),
          Flexible(child: label),
        ],
      ),
    );
  }

  Widget _line(String text, TextStyle style) => Text(
    text,
    style: style,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    softWrap: false,
  );

  /// PillPrimary: labelSmall (11 sp) semi-bold.
  TextStyle _pill(Color color, {double size = 11}) => ShellText.base.copyWith(
    fontFamily: ShellText.clockFontFamily,
    fontSize: size * dp,
    height: 16 / 11,
    letterSpacing: 0.5 * dp,
    color: color,
    fontVariations: const [
      FontVariation('wght', 600),
      FontVariation('ROND', 100),
    ],
  );

  /// labelSmall.
  TextStyle _small(Color color) => ShellText.base.copyWith(
    fontFamily: ShellText.clockFontFamily,
    fontSize: 11 * dp,
    height: 16 / 11,
    letterSpacing: 0.5 * dp,
    color: color,
    fontVariations: const [FontVariation('wght', 500)],
  );
}

/// MusicPillBlurHost: what lies behind the lock screen's window, blurred,
/// under ax_blur_surface_light_expressive_tint. That is the wallpaper alone,
/// neither darkened nor under the cover art. Without window blurs the tint at
/// 0xCC instead. A 0.3 dp edge, white at 0.3 in the dark.
class _GlassPill extends ConsumerWidget {
  const _GlassPill({
    required this.dp,
    required this.height,
    required this.child,
    this.maxWidth = 180,
    this.padding,
  });

  final double dp;
  final double height;
  final Widget child;

  /// widthIn's maximum, in dp.
  final double maxWidth;

  /// Inside the edge; 8 dp either side by default.
  final EdgeInsetsGeometry? padding;

  /// Android's blur in the panel's pixels, measured on the phone.
  static const double _sigma = 16;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = phoneSchemeOf(context);
    final theme = ShellTheme.of(context);
    final dark = scheme.brightness == Brightness.dark;
    final tint = scheme.axBlurSurfaceTint;
    final blur = theme.backdropBlurEnabled;
    final shape = StadiumBorder(
      side: BorderSide(
        width: 0.3 * dp,
        color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
            .withValues(alpha: 0.3),
      ),
    );
    Widget body = Container(
      height: height * dp,
      constraints: BoxConstraints(minWidth: 48 * dp, maxWidth: maxWidth * dp),
      padding: padding ?? EdgeInsets.symmetric(horizontal: 8 * dp),
      decoration: ShapeDecoration(
        color: blur ? tint : tint.withValues(alpha: 0.8),
        shape: shape,
      ),
      child: child,
    );
    if (blur) {
      final sigma =
          _sigma * theme.blurStrength / MediaQuery.devicePixelRatioOf(context);
      final filter = ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.clamp,
      );
      final wallpaper = ref.watch(
        shellSettingsProvider.select((s) => s.lockScreen.useSystemWallpaper),
      );
      body = ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: wallpaper
            ? Stack(
                children: [
                  Positioned.fill(
                    child: ScreenAligned(
                      screen: MediaQuery.sizeOf(context),
                      child: ImageFiltered(
                        imageFilter: filter,
                        child: const ShellWallpaper(lock: true),
                      ),
                    ),
                  ),
                  body,
                ],
              )
            : BackdropFilter(filter: filter, child: body),
      );
    }
    return AnimatedSize(
      duration: androidDuration(350),
      curve: Curves.fastOutSlowIn,
      child: body,
    );
  }
}

/// AnimatedChargingBoltIcon: the bolt, its alpha breathing 0.5 to 1 every
/// 800 ms.
class _ChargingBolt extends StatefulWidget {
  const _ChargingBolt({required this.color});

  final Color color;

  @override
  State<_ChargingBolt> createState() => _ChargingBoltState();
}

class _ChargingBoltState extends State<_ChargingBolt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: androidDuration(800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _glow,
    builder: (context, _) => CustomPaint(
      painter: _BoltPainter(
        widget.color.withValues(
          alpha: 0.5 + 0.5 * Curves.fastOutSlowIn.transform(_glow.value),
        ),
      ),
    ),
  );
}

class _BoltPainter extends CustomPainter {
  const _BoltPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w * 0.55, h * 0.05)
      ..lineTo(w * 0.25, h * 0.50)
      ..lineTo(w * 0.45, h * 0.50)
      ..lineTo(w * 0.40, h * 0.95)
      ..lineTo(w * 0.75, h * 0.42)
      ..lineTo(w * 0.55, h * 0.42)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BoltPainter old) => old.color != color;
}

/// AnimatedBatteryFillIcon: the battery's outline, 1.6 times as wide as
/// high, filled to its level.
class _BatteryOutline extends StatelessWidget {
  const _BatteryOutline({required this.level, required this.color});

  final int level;
  final Color color;

  @override
  Widget build(BuildContext context) => OverflowBox(
    maxWidth: double.infinity,
    alignment: AlignmentDirectional.centerStart,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        return TweenAnimationBuilder<double>(
          tween: Tween(end: (level / 100).clamp(0.0, 1.0)),
          duration: androidDuration(350),
          curve: Curves.fastOutSlowIn,
          builder: (context, fill, _) => CustomPaint(
            size: Size(h * 1.6, h),
            painter: _BatteryPainter(fill, color),
          ),
        );
      },
    ),
  );
}

class _BatteryPainter extends CustomPainter {
  const _BatteryPainter(this.fill, this.color);

  final double fill;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final corner = h * 0.18;
    final bodyW = w * 0.88, bodyH = h * 0.62;
    final bodyY = (h - bodyH) / 2;
    final nubW = w * 0.07, nubH = bodyH * 0.38;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(bodyW, bodyY + (bodyH - nubH) / 2, nubW, nubH),
        Radius.circular(nubW * 0.45),
      ),
      Paint()..color = color.withValues(alpha: 0.75),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, bodyY, bodyW, bodyH),
        Radius.circular(corner),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.09
        ..color = color.withValues(alpha: 0.35),
    );
    final inset = h * 0.05;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          inset,
          bodyY + inset,
          bodyW - inset * 2,
          bodyH - inset * 2,
        ),
        Radius.circular(math.max(corner - inset, 2)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.03
        ..color = color.withValues(alpha: 0.12),
    );
    if (fill <= 0) return;
    final pad = h * 0.10;
    final area = RRect.fromRectAndRadius(
      Rect.fromLTWH(pad, bodyY + pad, bodyW - pad * 2, bodyH - pad * 2),
      Radius.circular(math.max(corner - pad, 2)),
    );
    canvas
      ..save()
      ..clipRRect(area)
      ..drawRect(
        Rect.fromLTWH(area.left, area.top, area.width * fill, area.height),
        Paint()..color = color,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BatteryPainter old) =>
      old.fill != fill || old.color != color;
}

/// AxDynamicBarKeyguardChip: the lock screen's chip. The Dynamic Bar's
/// event (media only with the music pill, which is off) on the glass pill,
/// else the battery chip. Swiping sideways cycles the events; a tap opens
/// the event's card (the flashlight, the ringer, Bluetooth, a download).
class KeyguardDynamicBarChip extends ConsumerWidget {
  const KeyguardDynamicBarChip({super.key, required this.dp});

  /// Logical pixels per Android dp.
  final double dp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dynamicBarProvider);
    final event = state.keyguardEvent;
    final Widget child = event == null
        ? KeyguardBatteryChip(key: const ValueKey('battery'), dp: dp)
        : _KeyguardEventChip(
            // contentKey: the event's kind.
            key: ValueKey(event.type),
            event: event,
            count: state.count,
            dp: dp,
          );
    final controller = ref.read(dynamicBarProvider.notifier);
    var dx = 0.0;
    return GestureDetector(
      onHorizontalDragStart: (_) => dx = 0,
      onHorizontalDragUpdate: (details) => dx += details.delta.dx,
      // Right: the previous event, left: the next.
      onHorizontalDragEnd: (_) => controller.cycle(dx > 0 ? -1 : 1),
      child: AnimatedSwitcher(
        // fadeIn + scaleIn 0.95 (defaultEffects/defaultSpatial), out
        // fadeOut + scaleOut 0.95 (fast).
        duration: androidDuration(350),
        reverseDuration: androidDuration(150),
        switchInCurve: Curves.fastOutSlowIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// KeyguardChipBody: on the glass pill (36 dp, 48 to 180 dp wide, 6 dp in
/// at the start and 8 at the end), the event's icon in the text colour, its
/// text, the dimmer detail after a dot, the flashlight's stop button and
/// the count of events; a download draws its progress along the bottom. A
/// tap opens the card with a squish.
class _KeyguardEventChip extends ConsumerStatefulWidget {
  const _KeyguardEventChip({
    super.key,
    required this.event,
    required this.count,
    required this.dp,
  });

  final DynamicBarEvent event;
  final int count;
  final double dp;

  @override
  ConsumerState<_KeyguardEventChip> createState() => _KeyguardEventChipState();
}

class _KeyguardEventChipState extends ConsumerState<_KeyguardEventChip>
    with SingleTickerProviderStateMixin {
  // squishAnimation: 400 ms; x 1.06 at 120 ms, 0.97 at 260; y 0.95, 1.03.
  late final AnimationController _squish = AnimationController(
    vsync: this,
    duration: androidDuration(400),
  );
  static final Animatable<double> _x = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: 1.06,
      ).chain(CurveTween(curve: Curves.fastOutSlowIn)),
      weight: 120,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.06, end: 0.97),
      weight: 140,
    ),
    TweenSequenceItem(tween: Tween<double>(begin: 0.97, end: 1), weight: 140),
  ]);
  static final Animatable<double> _y = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: 0.95,
      ).chain(CurveTween(curve: Curves.fastOutSlowIn)),
      weight: 120,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 0.95, end: 1.03),
      weight: 140,
    ),
    TweenSequenceItem(tween: Tween<double>(begin: 1.03, end: 1), weight: 140),
  ]);

  @override
  void dispose() {
    _squish.dispose();
    super.dispose();
  }

  void _tap() {
    final controller = ref.read(dynamicBarProvider.notifier);
    final wasExpanded = ref.read(dynamicBarProvider).keyguardExpanded;
    controller.toggleKeyguard();
    if (!wasExpanded) _squish.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final dp = widget.dp;
    final event = widget.event;
    final scheme = phoneSchemeOf(context);
    final dark = scheme.brightness == Brightness.dark;
    final content = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final accent = dynamicBarAccent(ref, event);
    final l10n = context.l10n;
    final notification = event.notification;

    final String text = switch (event.type) {
      DynamicBarEventType.torch => l10n.quickSettingsFlashlight,
      _ when event.label.isNotEmpty => event.label,
      DynamicBarEventType.promoted => notification?.appName ?? event.text,
      _ => event.text,
    };
    final detail = event.detail;

    final Widget icon;
    if (event.type == DynamicBarEventType.promoted && notification != null) {
      // StaticPillEventIcon: the app icon, 16 dp, 4 dp corners.
      icon = SizedBox.square(
        dimension: 16 * dp,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4 * dp),
          child: NotificationAppIcon(notification: notification),
        ),
      );
    } else {
      icon = Icon(
        event.icon ?? Icons.notifications,
        size: 14 * dp,
        color: content,
      );
    }

    final progress =
        notification != null &&
            notification.hasProgress &&
            event.type == DynamicBarEventType.promoted
        ? (notification.progress / 100).clamp(0.0, 1.0)
        : null;

    Widget row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        SizedBox(width: 4 * dp),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: _marquee(text, _pill(content), 110)),
              if (detail.isNotEmpty) ...[
                Text(
                  ' \u00b7 ',
                  textScaler: TextScaler.noScaling,
                  style: _small(content.withValues(alpha: 0.5)),
                ),
                _marquee(detail, _small(content.withValues(alpha: 0.7)), 60),
              ],
            ],
          ),
        ),
        // actionsFor: the flashlight's stop button.
        if (event.type == DynamicBarEventType.torch) ...[
          SizedBox(width: 4 * dp),
          SizedBox(width: 2 * dp),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => ref.read(dynamicBarProvider.notifier).dismiss(event),
            child: Container(
              width: 24 * dp,
              height: 24 * dp,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(Icons.stop, size: 14 * dp, color: content),
            ),
          ),
        ],
        if (widget.count > 1) ...[
          SizedBox(width: 4 * dp),
          Container(
            height: 18 * dp,
            constraints: BoxConstraints(minWidth: 18 * dp),
            padding: EdgeInsets.symmetric(horizontal: 2 * dp),
            decoration: BoxDecoration(
              color: Color.lerp(accent, content, 0.3),
              borderRadius: BorderRadius.circular(9 * dp),
            ),
            alignment: Alignment.center,
            child: Text(
              '${widget.count}',
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: _small(content).copyWith(fontSize: 8 * dp, height: 1),
            ),
          ),
        ],
      ],
    );

    Widget pill = _GlassPill(
      dp: dp,
      height: 36,
      padding: EdgeInsetsDirectional.only(start: 6 * dp, end: 8 * dp),
      child: row,
    );
    if (progress != null) {
      pill = CustomPaint(
        foregroundPainter: _ChipProgressPainter(
          progress: progress,
          track: Color.lerp(accent, content, 0.2)!,
          fill: Color.lerp(accent, content, 0.6)!,
          height: 2 * dp,
        ),
        child: pill,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: AnimatedBuilder(
        animation: _squish,
        builder: (context, child) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(
            _x.evaluate(_squish),
            _y.evaluate(_squish),
            1,
          ),
          child: child,
        ),
        child: pill,
      ),
    );
  }

  /// MarqueeText: one line, at most [max] dp, clipped.
  Widget _marquee(String text, TextStyle style, double max) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: max * widget.dp),
    child: Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      textScaler: TextScaler.noScaling,
      style: style,
    ),
  );

  /// PillPrimary: labelSmall (11 sp) semi-bold.
  TextStyle _pill(Color color) => ShellText.base.copyWith(
    fontFamily: ShellText.clockFontFamily,
    fontSize: 11 * widget.dp,
    height: 16 / 11,
    letterSpacing: 0.5 * widget.dp,
    color: color,
    fontVariations: const [
      FontVariation('wght', 600),
      FontVariation('ROND', 100),
    ],
  );

  /// labelSmall.
  TextStyle _small(Color color) => ShellText.base.copyWith(
    fontFamily: ShellText.clockFontFamily,
    fontSize: 11 * widget.dp,
    height: 16 / 11,
    letterSpacing: 0.5 * widget.dp,
    color: color,
    fontVariations: const [FontVariation('wght', 500)],
  );
}

/// The 2 dp progress line along the pill's bottom.
class _ChipProgressPainter extends CustomPainter {
  const _ChipProgressPainter({
    required this.progress,
    required this.track,
    required this.fill,
    required this.height,
  });

  final double progress;
  final Color track;
  final Color fill;
  final double height;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.height / 2),
      ),
    );
    final top = size.height - height;
    canvas.drawRect(
      Rect.fromLTWH(0, top, size.width, height),
      Paint()..color = track,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, top, size.width * progress, height),
      Paint()..color = fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChipProgressPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}
