import 'package:larks_flutter_sdk/controls.dart';

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';

import 'package:larks_sdk/system.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/tokens.dart';

import 'status_icon_art.dart';
import 'network_traffic.dart';

/// iOS-style rounded battery capsule with a level fill, charge nub, and an
/// optional centered charging bolt.
class _BatteryCapsule extends StatelessWidget {
  const _BatteryCapsule({
    required this.level,
    required this.fill,
    required this.charging,
    required this.scale,
    required this.foreground,
  });

  final double level;
  final Color fill;
  final bool charging;
  final double scale;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    const width = 25.0;
    const height = 13.0;
    final outline = foreground.withValues(alpha: 0.48);
    return SizedBox(
      width: width * s,
      height: height * s,
      child: Stack(
        children: [
          Positioned.fill(
            right: 3.4 * s,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: outline, width: 1.3 * s),
                borderRadius: context.shellTheme.borderRadius(height * s / 2),
              ),
            ),
          ),
          Positioned(
            right: 0.4 * s,
            top: height * s / 2 - 2.3 * s,
            width: 1.8 * s,
            height: 4.6 * s,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: outline,
                borderRadius: context.shellTheme.borderRadius(0.9 * s),
              ),
            ),
          ),
          Positioned(
            left: 2.7 * s,
            top: 2.7 * s,
            bottom: 2.7 * s,
            width: (width - 2.7 - 4.8) * s * level,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fill,
                borderRadius: context.shellTheme.borderRadius(3.8 * s),
              ),
            ),
          ),
          if (charging)
            Positioned.fill(
              right: 3.4 * s,
              child: Center(
                child: ChargingBolt(
                  height: 9 * s,
                  color: ShellMediaColors.contrastLight,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Color _batteryFill(BatteryStatus status, Color foreground) {
  if (status.charging) {
    return ShellTelemetryColors.chargingVooc;
  }
  final capacity = status.capacity;
  if (capacity != null && capacity <= 15) {
    return ShellTelemetryColors.danger;
  }
  return foreground;
}

/// SystemUI's BatteryInteractor.isCritical: 20 % or less (CRITICAL_LEVEL),
/// shown red unless charging.
bool _batteryLow(BatteryStatus status) =>
    !status.charging && status.capacity != null && status.capacity! <= 20;

/// Battery percentage label beside a rounded level capsule.
class BatteryMark extends StatelessWidget {
  const BatteryMark({
    super.key,
    required this.status,
    this.scale = 1.0,
    this.textScale,
    this.color,
  });

  final BatteryStatus status;
  final double scale;
  final double? textScale;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final level = ((status.capacity ?? 64) / 100.0).clamp(0.0, 1.0);
    final foreground = color ?? context.shellColors.textPrimary;
    final low = _batteryLow(status);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          status.capacity == null
              ? context.l10n.batteryCapacityUnavailable
              : context.l10n.percentCompact(status.capacity!),
          style: TextStyle(
            color: low ? ShellTelemetryColors.danger : foreground,
            fontSize: 12.5 * (textScale ?? scale),
            height: 1,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
            decoration: TextDecoration.none,
          ),
        ),
        SizedBox(width: 4.5 * scale),
        _BatteryCapsule(
          level: level,
          fill: _batteryFill(status, foreground),
          charging: status.charging,
          scale: scale,
          foreground: foreground,
        ),
      ],
    );
  }
}

class BatteryIconMark extends StatelessWidget {
  const BatteryIconMark({
    super.key,
    required this.status,
    this.scale = 1.0,
    this.color,
  });

  final BatteryStatus status;
  final double scale;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final level = ((status.capacity ?? 64) / 100.0).clamp(0.0, 1.0);
    final foreground = color ?? context.shellColors.textPrimary;

    return _BatteryCapsule(
      level: level,
      fill: _batteryFill(status, foreground),
      charging: status.charging,
      scale: scale,
      foreground: foreground,
    );
  }
}

/// Four ascending pill bars.
class SignalGlyph extends StatelessWidget {
  const SignalGlyph({
    super.key,
    required this.active,
    this.strength = 0,
    this.scale = 1.0,
    this.color,
  });

  final bool active;
  final int strength;
  final double scale;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? context.shellColors.textPrimary;
    final bars = active ? (strength.clamp(0, 100) / 25).ceil() : 0;
    return SizedBox(
      width: 20 * scale,
      height: 11 * scale,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++) ...[
            Container(
              width: 3.2 * scale,
              height: (4.4 + i * 2.2) * scale,
              decoration: BoxDecoration(
                color: i < bars
                    ? foreground
                    : foreground.withValues(alpha: 0.28),
                borderRadius: context.shellTheme.borderRadius(1.6 * scale),
              ),
            ),
            if (i != 3) SizedBox(width: 2.4 * scale),
          ],
        ],
      ),
    );
  }
}

/// Logical pixels per Android dp for the status cluster in the shade
/// header, which is drawn in the shade's dp: Android's own size, as in the
/// status bar.
const double phoneStatusIconScale = 1.0;

/// Android's status icons (StatusIconContainer and BatteryMeterView), as
/// EvolutionX shows them on this phone, in config_statusBarIcons' order:
/// the system icons (alarm, rotation lock, Bluetooth, ringer, Do Not
/// Disturb), the mobile bars, Wi-Fi and the battery with its percentage;
/// the status bar tuner hides any of them. [scale] is logical pixels per
/// Android dp; sizes and gaps were measured from EvolutionX screenshots
/// (1 dp = 2.925 px) and match AOSP's 15 dp icons and 14 sp text.
class StatusCluster extends ConsumerWidget {
  const StatusCluster({
    super.key,
    required this.battery,
    this.color,
    this.scale = 1,
    this.bounded = false,
  });

  final BatteryStatus battery;
  final Color? color;
  final double scale;

  /// The row has a width to keep to, beside a cutout: system icons that do
  /// not fit are left out from the front, as StatusIconContainer does.
  final bool bounded;

  /// How many of the last [widths] fit in [room].
  static int fitting(List<double> widths, double room) {
    var used = 0.0;
    var count = 0;
    for (final width in widths.reversed) {
      used += width;
      if (used > room) break;
      count++;
    }
    return count;
  }

  /// From the end of the last system icon's slot to the signal bars:
  /// measured 11.3 dp from the vibrate glyph, whose slot ends 3.6 dp after
  /// it.
  static const double _beforeSignal = 7.7;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scale;
    final foreground = color ?? context.shellColors.textPrimary;
    final tuner = ref.watch(
      shellSettingsProvider.select((settings) => settings.statusBar),
    );
    final ringer = ref.watch(
      shellSettingsProvider.select((settings) => settings.sound.ringerMode),
    );
    final alarm = ref.watch(nextAlarmProvider).value;
    final rotationLocked = ref.watch(
      rotationLockProvider.select((state) => state.locked),
    );
    final doNotDisturb = ref.watch(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
    );
    final bluetooth = ref.watch(
      bluetoothProvider.select((state) => _bluetoothIcon(state, tuner)),
    );
    final hotspot = ref.watch(
      networkConnectivityProvider.select(
        (state) => state.snapshot.hotspotActive,
      ),
    );
    final vpn = ref.watch(
      networkConnectivityProvider.select((state) => state.snapshot.vpnActive),
    );
    // Android hides the mobile icon in airplane mode and shows the plane in
    // its own slot after it (config_statusBarIcons).
    final airplane = ref.watch(
      mobileNetworkProvider.select((value) => value.value?.airplane ?? false),
    );
    final icons = <StatusIconArt>[
      if (hotspot && tuner.shows(StatusIcon.hotspot)) hotspotArt,
      if (alarm != null && tuner.shows(StatusIcon.alarmClock)) alarmArt,
      if (rotationLocked && tuner.shows(StatusIcon.rotate)) rotatePortraitArt,
      ?bluetooth,
      if (ringer == PhoneRingerMode.silent && tuner.shows(StatusIcon.mute))
        ringerSilentArt,
      if (ringer == PhoneRingerMode.vibrate && tuner.shows(StatusIcon.volume))
        ringerVibrateArt,
      if (doNotDisturb && tuner.shows(StatusIcon.zen)) dndArt,
      if (vpn && tuner.shows(StatusIcon.vpn)) vpnIcArt,
    ];
    // config_statusBarIcons: network_traffic is the last system slot
    // before the mobile one.
    final traffic =
        tuner.networkTraffic &&
        networkTrafficShown(tuner, ref.watch(networkTrafficProvider));
    Widget row(List<StatusIconArt> icons) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final art in icons)
          SystemStatusIcon(art, color: foreground, scale: s),
      ],
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (bounded)
          Flexible(
            child: LayoutBuilder(
              builder: (context, box) => row(
                icons.sublist(
                  icons.length -
                      fitting([
                        for (final art in icons) art.width * s,
                      ], box.maxWidth),
                ),
              ),
            ),
          )
        else
          row(icons),
        if (traffic) NetworkTrafficMonitor(color: foreground, scale: s),
        if (icons.isNotEmpty || traffic) SizedBox(width: _beforeSignal * s),
        MobileConnectivityMarks(
          color: color,
          scale: s,
          showMobile: tuner.shows(StatusIcon.mobile) && !airplane,
          showWifi: tuner.shows(StatusIcon.wifi),
        ),
        if (airplane && tuner.shows(StatusIcon.airplane))
          SystemStatusIcon(airplaneModeArt, color: foreground, scale: s),
        if (tuner.shows(StatusIcon.battery)) ...[
          SizedBox(width: 6.5 * s),
          StatusBattery(
            status: battery,
            scale: s,
            color: color,
            style: tuner.batteryStyle,
            percent: tuner.batteryPercent,
          ),
        ],
      ],
    );
  }
}

/// PhoneStatusBarPolicy.updateBluetooth: a connected device's icon, with
/// its battery in tenths when it reports one and Bluetooth battery status
/// is on (EvolutionX); null while nothing is connected.
StatusIconArt? _bluetoothIcon(
  BluetoothState state,
  ShellStatusBarSettings tuner,
) {
  if (!state.powered || !tuner.shows(StatusIcon.bluetooth)) return null;
  int? level;
  var connected = false;
  for (final device in state.devices) {
    if (!device.connected) continue;
    connected = true;
    final battery = device.battery;
    if (battery != null) level = math.max(level ?? 0, battery);
  }
  if (!connected) return null;
  if (!tuner.bluetoothBattery || level == null || level < 10) {
    return dataBluetoothConnectedArt;
  }
  return bluetoothBatteryArt[level >= 100 ? 9 : level ~/ 10 - 1];
}

/// One of SystemUI's system icons (StatusBarIconView): a slot as wide as
/// the drawable, the drawable scaled about its middle to 15 dp tall
/// (status_bar_system_icon_size), tinted.
class SystemStatusIcon extends StatelessWidget {
  const SystemStatusIcon(
    this.art, {
    super.key,
    required this.color,
    this.scale = 1,
  });

  final StatusIconArt art;
  final Color color;
  final double scale;

  static const double _height = 15;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: art.width * scale,
    height: _height * scale,
    child: OverflowBox(
      maxWidth: double.infinity,
      child: SvgPicture.string(
        art.svg,
        width: art.width * _height / art.height * scale,
        height: _height * scale,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      ),
    ),
  );
}

/// The charging bolt: SystemUI's BatteryGlyph.Bolt, an 8 x 9 rounded bolt,
/// drawn [height] tall.
class ChargingBolt extends StatelessWidget {
  const ChargingBolt({super.key, required this.height, required this.color});

  final double height;
  final Color color;

  static const String _svg =
      '<svg xmlns="http://www.w3.org/2000/svg" width="8" height="9" '
      'viewBox="0 0 8 9"><path fill="#ffffff" d="M7.672,3.375L4.302,3.375'
      'L5.038,0.563C5.113,0.281 4.91,0 4.633,0C4.515,0 4.398,0.056 4.324,0.146'
      'L0.09,5.051C-0.102,5.276 0.047,5.625 0.335,5.625L3.705,5.625L2.969,8.438'
      'C2.895,8.719 3.097,9 3.374,9C3.492,9 3.609,8.944 3.684,8.854L7.917,3.949'
      'C8.109,3.724 7.96,3.375 7.672,3.375Z"/></svg>';

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    _svg,
    width: height * 8 / 9,
    height: height,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// Four rounded bars rising left to right, the unreached ones dimmed, as
/// Android 17 draws the mobile signal. Measured: 2.74 dp bars 2.05 dp apart,
/// 5.1 to 12 dp tall.
class SignalBars extends StatelessWidget {
  const SignalBars({
    super.key,
    required this.bars,
    required this.color,
    this.scale = 1,
    this.error = false,
  });

  final int bars;
  final Color color;
  final double scale;

  /// No service: Android's ic_mobile_N_4_bar_error, the bars with a circle
  /// cut from the bottom right corner and an exclamation mark in it.
  final bool error;

  static const double width = 4 * _bar + 3 * _gap;
  static const double height = 11.97;
  static const double _bar = 2.735;
  static const double _gap = 2.05;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width * scale, height * scale),
    painter: _SignalBarsPainter(bars, color, error: error),
  );
}

class _SignalBarsPainter extends CustomPainter {
  const _SignalBarsPainter(this.bars, this.color, {this.error = false});

  final int bars;
  final Color color;
  final bool error;

  static const List<double> _heights = <double>[5.13, 7.52, 9.91, 11.97];

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.height / SignalBars.height;
    final bar = SignalBars._bar * u;
    // Android's drawable is a 16 x 12 viewport drawn 17 x 12 dp.
    final vx = size.width / 16;
    final vy = size.height / 12;
    if (error) canvas.saveLayer(Offset.zero & size, Paint());
    for (var i = 0; i < 4; i++) {
      final left = i * (SignalBars._bar + SignalBars._gap) * u;
      canvas.drawRRect(
        RRect.fromLTRBR(
          left,
          size.height - _heights[i] * u,
          left + bar,
          size.height,
          Radius.circular(bar / 2),
        ),
        Paint()..color = i < bars ? color : color.withValues(alpha: 0.45),
      );
    }
    if (!error) return;
    // The cut: a 5 unit circle around (15, 8.5); then the mark, a 1.5 unit
    // stroke from y 5 to 9.5 and a dot at y 11.25.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(15 * vx, 8.5 * vy),
        width: 10 * vx,
        height: 10 * vy,
      ),
      Paint()..blendMode = BlendMode.clear,
    );
    canvas.restore();
    final mark = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromLTRBR(
        14.249 * vx,
        5 * vy,
        15.749 * vx,
        9.5 * vy,
        Radius.circular(0.75 * vx),
      ),
      mark,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(15 * vx, 11.25 * vy),
        width: 1.5 * vx,
        height: 1.5 * vy,
      ),
      mark,
    );
  }

  @override
  bool shouldRepaint(_SignalBarsPainter oldDelegate) =>
      oldDelegate.bars != bars ||
      oldDelegate.color != color ||
      oldDelegate.error != error;
}

/// The battery and its percentage in EvolutionX's battery style and
/// percentage setting (UnifiedBattery.kt, BatteryWithPercent).
///
/// The circle (measured on this phone): a 13 dp ring, 2 dp thick, filled
/// clockwise from the top over a dimmed track; green with a bolt inside
/// while charging, red at 20 % or less; the dotted circle dashes the level
/// 3 px on, 2 px off; inside, the level is 6 sp bold text. The icon is
/// Android 16's unified battery: a 24 x 13 dp body with 4 dp corners, the
/// level clipped from its start, the percentage inside in bold, a
/// 1.5 x 6 dp cap 1 dp after it. The text style is the percentage alone.
/// Next to the icon the percentage is 14 sp regular text 4.8 dp after it.
class StatusBattery extends StatelessWidget {
  const StatusBattery({
    super.key,
    required this.status,
    this.scale = 1,
    this.color,
    this.style = StatusBatteryStyle.circle,
    this.percent = StatusBatteryPercent.nextTo,
  });

  final BatteryStatus status;
  final double scale;
  final Color? color;
  final StatusBatteryStyle style;
  final StatusBatteryPercent percent;

  static const Color charging = Color(0xff18cc47);

  /// BatteryColors' error fill.
  static const Color error = Color(0xffff0e01);

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final foreground = color ?? context.shellColors.textPrimary;
    final capacity = status.capacity;
    final level = ((capacity ?? 0) / 100.0).clamp(0.0, 1.0);
    final low = _batteryLow(status);
    final inside = percent == StatusBatteryPercent.inside && capacity != null;
    final Widget? icon = switch (style) {
      StatusBatteryStyle.text => null,
      StatusBatteryStyle.circle ||
      StatusBatteryStyle.dottedCircle => SizedBox.square(
        dimension: 13 * s,
        child: CustomPaint(
          painter: _BatteryRingPainter(
            level: level,
            arc: status.charging
                ? charging
                : low
                ? ShellTelemetryColors.danger
                : foreground,
            track: foreground.withValues(alpha: 0.45),
            stroke: 2.05 * s,
            // 3 px on and 2 px off, in dp at this phone's 2.925 px per dp.
            dash: style == StatusBatteryStyle.dottedCircle
                ? (3 / 2.925 * s, 2 / 2.925 * s)
                : null,
          ),
          child: status.charging
              // EvolutionX's CircleBatteryBody: the bolt fitted inside the
              // ring, inset twice the 2 dp stroke (5 dp tall).
              ? Center(
                  child: ChargingBolt(height: 5 * s, color: foreground),
                )
              : inside && capacity < 100
              ? Center(
                  child: Text(
                    '$capacity',
                    maxLines: 1,
                    softWrap: false,
                    textScaler: TextScaler.noScaling,
                    style: ShellText.base.copyWith(
                      color: foreground,
                      fontSize: 6 * s,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                      decoration: TextDecoration.none,
                    ),
                  ),
                )
              : null,
        ),
      ),
      StatusBatteryStyle.icon => _UnifiedBattery(
        level: level,
        capacity: inside ? capacity : null,
        charging: status.charging,
        low: low,
        foreground: foreground,
        scale: s,
      ),
    };
    final showText = icon == null || percent == StatusBatteryPercent.nextTo;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?icon,
        if (icon != null && showText) SizedBox(width: 4.8 * s),
        if (showText)
          Transform.translate(
            offset: Offset(0, statusTextDrop * statusTextSize * s),
            child: Text(
              capacity == null
                  ? context.l10n.batteryCapacityUnavailable
                  : context.l10n.percentCompact(capacity),
              maxLines: 1,
              softWrap: false,
              textScaler: TextScaler.noScaling,
              style: ShellText.base.copyWith(
                color: foreground,
                fontSize: statusTextSize * s,
                height: 1,
                fontWeight: FontWeight.w400,
                letterSpacing: 0,
                decoration: TextDecoration.none,
              ),
            ),
          ),
      ],
    );
  }
}

/// Android 16's unified battery (BatteryFrame, BatteryColors): light icons
/// over dark content use the dark theme's colours, dark icons the light
/// theme's.
class _UnifiedBattery extends StatelessWidget {
  const _UnifiedBattery({
    required this.level,
    required this.capacity,
    required this.charging,
    required this.low,
    required this.foreground,
    required this.scale,
  });

  final double level;

  /// The percentage drawn inside, or null.
  final int? capacity;
  final bool charging;
  final bool low;
  final Color foreground;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final dark = foreground.computeLuminance() > 0.5;
    final base = dark ? const Color(0xffffffff) : const Color(0xff000000);
    final fill = charging
        ? StatusBattery.charging
        : low
        ? StatusBattery.error
        : base;
    final glyphs = capacity != null;
    final full = level >= 1;
    // backgroundOnly, or backgroundWithGlyph behind a glyph.
    final background = base.withValues(
      alpha: glyphs ? 0.55 : (dark ? 0.45 : 0.20),
    );
    // The default light theme draws white digits on its black fill.
    final glyph = !dark && !charging && !low
        ? const Color(0xffffffff).withValues(alpha: 0.9)
        : const Color(0xff000000).withValues(alpha: 0.75);
    return SizedBox(
      width: (24 + 1 + 1.5) * s,
      height: 13 * s,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            width: 24 * s,
            height: 13 * s,
            child: CustomPaint(
              painter: _UnifiedBodyPainter(
                level: level,
                fill: fill,
                background: full ? fill : background,
                cap: full ? fill : background,
                capGap: 1 * s,
              ),
            ),
          ),
          if (capacity != null || charging)
            Positioned(
              left: 0,
              top: 0,
              width: 24 * s,
              height: 13 * s,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (capacity != null)
                      Text(
                        '$capacity',
                        maxLines: 1,
                        softWrap: false,
                        textScaler: TextScaler.noScaling,
                        style: ShellText.base.copyWith(
                          color: glyph,
                          fontSize: 11 * s,
                          height: 1,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    // Android 16's glyphs: the bolt at its 8 x 9 dp, 0.8 dp
                    // after the level (UnifiedBattery's
                    // INTER_GLYPH_PADDING_PX).
                    if (capacity != null && charging) SizedBox(width: 0.8 * s),
                    if (charging) ChargingBolt(height: 9 * s, color: glyph),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _UnifiedBodyPainter extends CustomPainter {
  const _UnifiedBodyPainter({
    required this.level,
    required this.fill,
    required this.background,
    required this.cap,
    required this.capGap,
  });

  final double level;
  final Color fill;
  final Color background;
  final Color cap;
  final double capGap;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.height / 13;
    final body = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(4 * unit),
    );
    canvas.drawRRect(body, Paint()..color = background);
    if (level > 0 && level < 1) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, size.width * level, size.height));
      canvas.drawRRect(body, Paint()..color = fill);
      canvas.restore();
    }
    // BatteryFrame.capPathSpec: 1.5 x 6.03, rounded on its outer side.
    final capHeight = 6.03 * unit;
    final capRect = Rect.fromLTWH(
      size.width + capGap,
      (size.height - capHeight) / 2,
      1.5 * unit,
      capHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        capRect,
        topRight: Radius.circular(1.17 * unit),
        bottomRight: Radius.circular(1.17 * unit),
      ),
      Paint()..color = cap,
    );
  }

  @override
  bool shouldRepaint(_UnifiedBodyPainter oldDelegate) =>
      oldDelegate.level != level ||
      oldDelegate.fill != fill ||
      oldDelegate.background != background ||
      oldDelegate.cap != cap ||
      oldDelegate.capGap != capGap;
}

/// The status bar's text (clock, battery percentage) in dp: Android's 14 sp,
/// whose digits come out 31 px tall in Roboto Flex as in Google Sans on
/// EvolutionX.
const double statusTextSize = 14;

/// Roboto Flex's digits sit higher in a one-line box than Google Sans's:
/// this moves them onto the icons' centre, as on EvolutionX (in em).
const double statusTextDrop = 0.075;

class _BatteryRingPainter extends CustomPainter {
  const _BatteryRingPainter({
    required this.level,
    required this.arc,
    required this.track,
    required this.stroke,
    this.dash,
  });

  final double level;
  final Color arc;
  final Color track;
  final double stroke;

  /// The level's dashes, on and off, or null for a solid arc.
  final (double, double)? dash;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawOval(rect, paint..color = track);
    if (level > 0) {
      final dash = this.dash;
      if (dash == null) {
        canvas.drawArc(
          rect,
          -math.pi / 2,
          2 * math.pi * level,
          false,
          paint..color = arc,
        );
      } else {
        final path = Path()..addArc(rect, -math.pi / 2, 2 * math.pi * level);
        for (final metric in path.computeMetrics()) {
          for (var at = 0.0; at < metric.length; at += dash.$1 + dash.$2) {
            canvas.drawPath(
              metric.extractPath(at, math.min(at + dash.$1, metric.length)),
              paint..color = arc,
            );
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BatteryRingPainter oldDelegate) =>
      oldDelegate.level != level ||
      oldDelegate.arc != arc ||
      oldDelegate.track != track ||
      oldDelegate.stroke != stroke ||
      oldDelegate.dash != dash;
}

class MobileConnectivityMarks extends ConsumerWidget {
  const MobileConnectivityMarks({
    super.key,
    this.color,
    this.scale = 1,
    this.showMobile = true,
    this.showWifi = true,
  });
  final Color? color;
  final double scale;

  /// The tuner's mobile and Wi-Fi switches.
  final bool showMobile;
  final bool showWifi;

  // The owner's EvolutionX status_bar_mobile_signal_group_inner: the network
  // type is a small glyph (status_bar_mobile_type_glyph_size) at the top
  // start of the signal's frame, whose bars sit
  // status_bar_mobile_type_overhang in from that start; the type container
  // shown with it adds its margins (2.5 sp + 1 sp) before the group.
  static const double _typeGlyph = 6.5;
  static const double _typeOverhang = 4;
  static const double _typeContainer = 2.5 + 1;

  /// The glyph for LarksPhone's technology: 4G as LTE unless the tuner's
  /// "4G icon" is on (MobileMappings), 2G as EDGE.
  static StatusIconArt? _typeArt(String technology, bool fourG) =>
      switch (technology) {
        '5G' => networkType5gArt,
        '4G' => fourG ? networkType4gArt : networkTypeLteArt,
        '3G' => networkType3gArt,
        '2G' => networkTypeEArt,
        _ => null,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected = ref
        .watch(networkConnectivityProvider)
        .snapshot
        .connectedNetwork;
    final wifi = showWifi ? connected : null;
    final discovery = ref.watch(mobileNetworkProvider);
    final lastMobile = discovery.value ?? const MobileNetworkSnapshot();
    final mobile = discovery.isLoading || discovery.hasError
        ? lastMobile.unavailable()
        : lastMobile;
    final foreground = color ?? context.shellColors.textPrimary;
    // The bars show the network's signal whenever the SIM is registered, with
    // or without mobile data; the technology shows while data runs over it
    // and no Wi-Fi is connected, and the Wi-Fi icon only while one is, as on
    // Android.
    final signal =
        mobile.simPresence == MobileSimPresence.present &&
        mobile.registered &&
        !mobile.locked;
    final s = scale;
    final technology =
        connected == null &&
        mobile.cellularWorking &&
        mobile.technology.isNotEmpty;
    final fourG = ref.watch(
      shellSettingsProvider.select(
        (settings) => settings.statusBar.shows(StatusIcon.fourG),
      ),
    );
    final typeArt = technology ? _typeArt(mobile.technology, fourG) : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Hide only a confirmed absent SIM. Discovery/loading failure remains
        // visible as unavailable; modem and WWAN policy are not SIM presence.
        // Android puts the network type before the bars.
        if (showMobile && mobile.showCellular) ...[
          Semantics(
            label: mobile.cellularWorking
                ? context.l10n.mobileConnected
                : mobile.simPresence == MobileSimPresence.unknown ||
                      !mobile.managerAvailable
                ? context.l10n.mobileUnavailable
                : context.l10n.mobileDisconnected,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (typeArt != null) SizedBox(width: _typeContainer * s),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SignalBars(
                      bars: signal
                          ? (mobile.strength.clamp(0, 100) / 25).ceil()
                          : 0,
                      color: foreground,
                      scale: s,
                      error: !signal,
                    ),
                    if (typeArt != null)
                      Positioned(
                        left: -_typeOverhang * s,
                        top: 0,
                        child: SvgPicture.string(
                          typeArt.svg,
                          width:
                              typeArt.width * _typeGlyph / typeArt.height * s,
                          height: _typeGlyph * s,
                          colorFilter: ColorFilter.mode(
                            foreground,
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (wifi != null) SizedBox(width: 6.5 * s),
        ],
        // Material's wifi glyph is 22/24 of its box: 16.8 dp wide, as
        // measured on EvolutionX.
        if (wifi != null)
          WifiStatusIcon(
            active: true,
            strength: wifi.strength,
            size: 18.3 * s,
            color: color,
          ),
      ],
    );
  }
}
