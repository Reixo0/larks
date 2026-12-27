import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/rendering.dart' show AppIconImage;
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/tokens.dart' show ShellText;

import '../../core/motion/android_motion.dart'
    show AndroidInterpolators, androidDuration;
import '../../core/state/reference_shell_controller.dart';
import '../../core/state/reference_shell_metrics.dart';
import '../../launcher/home_icon_locator.dart' show launcherAppIdentity;
import '../notifications/notification_banner.dart' show PixelNotificationCard;
import '../notifications/notification_media.dart'
    show NotificationAppIcon, NotificationArtwork;
import '../notifications/notification_open.dart'
    show openDesktopEntry, openNotification;
import '../theme/phone_scheme.dart';
import 'dynamic_bar.dart';
import 'dynamic_bar_colors.dart';
import 'pixel_media_card.dart' show MediaActionIcon, WaveformSeekBar;
import 'quick_settings_panel.dart' show PixelShadeViewport;

// EvolutionX's Dynamic Bar overlay as the owner's build has it (2026-09-11
// design, AxDynamicBarExpandedPanel): below the status bar, the expanded
// panel while the chip is open, else the alert card of a new notification.
// Laid out in Android's dp.

/// ExpandedMaxWidth and the 12 dp sides (SpaceLg).
const double _maxWidth = 420;
const double _side = 12;

/// ShapeCard.
const double _cardRadius = 28;

/// The Material 3 type scale in Google Sans, SystemUI's face.
TextStyle _type(
  double size,
  double line,
  int weight,
  Color color, {
  double tracking = 0,
}) => ShellText.base.copyWith(
  fontFamily: ShellText.clockFontFamily,
  fontSize: size,
  fontVariations: [
    FontVariation('wght', weight.toDouble()),
    FontVariation('opsz', size),
  ],
  height: line / size,
  letterSpacing: tracking,
  fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(0, 8)],
  color: color,
);

TextStyle _titleMedium(Color c) => _type(16, 24, 500, c, tracking: 0.15);
TextStyle _titleSmall(Color c, {int weight = 500}) =>
    _type(14, 20, weight, c, tracking: 0.1);
TextStyle _bodyMedium(Color c, {int weight = 400}) =>
    _type(14, 20, weight, c, tracking: 0.25);
TextStyle _bodySmall(Color c) => _type(12, 16, 400, c, tracking: 0.4);
TextStyle _labelLarge(Color c) => _type(14, 20, 500, c, tracking: 0.1);
TextStyle _labelMedium(Color c) => _type(12, 16, 500, c, tracking: 0.5);
TextStyle _labelSmall(Color c) => _type(11, 16, 500, c, tracking: 0.5);

/// A show/hide animation on tweens (FastOutSlowIn): the fade and the scale
/// have their own durations in and out.
class _Visibility {
  _Visibility(
    TickerProvider vsync, {
    required this.fadeIn,
    required this.scaleIn,
    required this.fadeOut,
    required this.scaleOut,
  }) : fade = AnimationController(vsync: vsync),
       scale = AnimationController(vsync: vsync);

  final Duration fadeIn, scaleIn, fadeOut, scaleOut;
  final AnimationController fade;
  final AnimationController scale;

  bool get hidden => fade.value <= 0.001 && !fade.isAnimating;

  void show(bool on) {
    const curve = Cubic(0.4, 0, 0.2, 1);
    unawaited(
      fade.animateTo(on ? 1 : 0, duration: on ? fadeIn : fadeOut, curve: curve),
    );
    unawaited(
      scale.animateTo(
        on ? 1 : 0,
        duration: on ? scaleIn : scaleOut,
        curve: curve,
      ),
    );
  }

  void dispose() {
    fade.dispose();
    scale.dispose();
  }
}

/// The overlay: panel or alert card, placed in the phone's overlays.
class DynamicBarOverlay extends ConsumerStatefulWidget {
  const DynamicBarOverlay({super.key});

  @override
  ConsumerState<DynamicBarOverlay> createState() => _DynamicBarOverlayState();
}

class _DynamicBarOverlayState extends ConsumerState<DynamicBarOverlay>
    with TickerProviderStateMixin {
  // AxDynamicBarExpandedPanel: the panel fades in over 250 ms while it
  // grows from 0.4 over 350 ms (out: 200 and 250 ms); the alert card over
  // 300 ms (out 250 ms), both about the top centre.
  late final _Visibility _panel = _Visibility(
    this,
    fadeIn: androidDuration(250),
    scaleIn: androidDuration(350),
    fadeOut: androidDuration(200),
    scaleOut: androidDuration(250),
  );
  late final _Visibility _alert = _Visibility(
    this,
    fadeIn: androidDuration(300),
    scaleIn: androidDuration(300),
    fadeOut: androidDuration(250),
    scaleOut: androidDuration(250),
  );
  StreamSubscription<Object?>? _shellActions;

  /// The panel's and the alert card's last state, kept while they leave.
  List<DynamicBarEvent> _lastPanel = const [];
  DesktopNotification? _lastAlert;

  double _top = 0;
  double _scale = 1;

  @override
  void initState() {
    super.initState();
    // FLAG_WATCH_OUTSIDE_TOUCH: a touch outside closes the panel and still
    // reaches what it touched.
    _shellActions = ref.read(larksBridgeProvider).shellActions.listen((event) {
      if (event.action == LarksShellAction.clientPointerPressed) {
        ref.read(dynamicBarProvider.notifier).collapse();
      }
    });
    GestureBinding.instance.pointerRouter.addGlobalRoute(_globalPointer);
    _panel.fade.addListener(_repaintIfLeft);
    _alert.fade.addListener(_repaintIfLeft);
    ref.listenManual(
      dynamicBarProvider.select((s) => s.expanded && !s.locked),
      (_, expanded) => _panel.show(expanded),
    );
    ref.listenManual(
      dynamicBarProvider.select(
        (s) => !s.expanded && !s.locked && s.alert != null,
      ),
      (_, shown) => _alert.show(shown),
    );
  }

  void _repaintIfLeft() {
    if ((_panel.hidden && _lastPanel.isNotEmpty) ||
        (_alert.hidden && _lastAlert != null)) {
      setState(() {});
    }
  }

  void _globalPointer(PointerEvent event) {
    if (event is! PointerDownEvent) return;
    if (!ref.read(dynamicBarProvider).expanded) return;
    // The status bar (the chip toggles the panel itself).
    if (event.position.dy < _top * _scale) return;
    // The panel's own Listener saw it first (hit-test order): a touch on
    // the panel, wherever its scaled cards sit.
    if (_onPanel.remove(event.pointer)) return;
    ref.read(dynamicBarProvider.notifier).collapse();
  }

  /// Touches that landed on the panel.
  final Set<int> _onPanel = {};

  @override
  void dispose() {
    unawaited(_shellActions?.cancel());
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_globalPointer);
    _panel.dispose();
    _alert.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dynamicBarProvider);
    final compact = ref.watch(
      shellSettingsProvider.select(
        (s) => s.statusBar.dynamicBarCompactNotifications,
      ),
    );
    final expanded = state.expanded && !state.locked;
    final alert = !expanded && !state.locked ? state.alert : null;
    if (expanded) _lastPanel = state.panel;
    if (alert != null) _lastAlert = alert;
    if (_panel.hidden && !expanded) _lastPanel = const [];
    if (_alert.hidden && alert == null) _lastAlert = null;
    if (_lastPanel.isEmpty && _lastAlert == null) {
      return const SizedBox.shrink();
    }
    return PixelShadeViewport(
      child: Builder(
        builder: (context) {
          final padding = MediaQuery.viewPaddingOf(context);
          _scale = PixelShadeViewport.scaleOf(context);
          // The overlay starts under the status bar.
          _top =
              padding.top +
              ReferenceShellMetrics.statusBarHeight(
                    MediaQuery.sizeOf(context),
                  ) /
                  _scale;
          final scheme = phoneSchemeOf(context);
          return Stack(
            fit: StackFit.expand,
            children: [
              if (_lastPanel.isNotEmpty)
                Positioned.fill(
                  child: ShellInputRegion(
                    debugLabel: 'Dynamic Bar outside',
                    active: expanded,
                    pointerPolicy: ShellPointerPolicy.none,
                    observeClientPointerPresses: true,
                    child: const SizedBox.shrink(),
                  ),
                ),
              if (_lastPanel.isNotEmpty)
                _Appear(
                  visibility: _panel,
                  top: _top,
                  label: 'Dynamic Bar panel',
                  active: expanded,
                  child: Listener(
                    onPointerDown: (event) => _onPanel.add(event.pointer),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      // A tap on a card's own surface closes the panel.
                      onTap: () =>
                          ref.read(dynamicBarProvider.notifier).collapse(),
                      child: IgnorePointer(
                        ignoring: !expanded,
                        child: _Panel(events: _lastPanel, scheme: scheme),
                      ),
                    ),
                  ),
                ),
              if (_lastAlert case final shownAlert?)
                _Appear(
                  visibility: _alert,
                  top: _top,
                  label: 'Dynamic Bar alert',
                  active: alert != null,
                  child: IgnorePointer(
                    ignoring: alert == null,
                    child: _AlertCard(
                      key: ValueKey(shownAlert.id),
                      notification: shownAlert,
                      compact: compact,
                      scheme: scheme,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The panel or card under the status bar, fading in while it grows from
/// 0.4 about its top centre. Its touch area is declared outside the motion
/// (where it rests), so it is published once, not at the first frame's
/// size.
class _Appear extends StatelessWidget {
  const _Appear({
    required this.visibility,
    required this.top,
    required this.label,
    required this.active,
    required this.child,
  });

  final _Visibility visibility;
  final double top;
  final String label;
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: ShellInputRegion(
            debugLabel: label,
            active: active,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _side),
              child: AnimatedBuilder(
                animation: Listenable.merge([
                  visibility.scale,
                  visibility.fade,
                ]),
                child: child,
                builder: (context, child) => Opacity(
                  opacity: visibility.fade.value.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: 0.4 + 0.6 * visibility.scale.value,
                    alignment: Alignment.topCenter,
                    child: child,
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

/// ExpandedIslandContent: the events other than notifications, the chip's
/// first, each on its own card 8 dp apart.
class _Panel extends ConsumerWidget {
  const _Panel({required this.events, required this.scheme});

  final List<DynamicBarEvent> events;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(dynamicBarProvider.notifier);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, event) in events.indexed)
          Padding(
            key: ValueKey(event.id),
            padding: EdgeInsets.only(top: index == 0 ? 2 : 8),
            child: _SwipeAway(
              onDismiss: () => controller.dismiss(event),
              child: event.type == DynamicBarEventType.media
                  ? _MediaCard(event: event, scheme: scheme)
                  : _IslandCard(
                      scheme: scheme,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: _eventContent(event, ref),
                      ),
                    ),
            ),
          ),
      ],
    );
  }

  Widget _eventContent(DynamicBarEvent event, WidgetRef ref) =>
      _islandEventContent(
        event,
        ref,
        scheme,
        onOpen: () {
          ref.read(dynamicBarProvider.notifier).collapse();
          openNotification(ref, event.notification!.id);
        },
      );
}

/// ExpandedEventContent: an event's card body, in the panel and on the lock
/// screen.
Widget _islandEventContent(
  DynamicBarEvent event,
  WidgetRef ref,
  ColorScheme scheme, {
  required VoidCallback onOpen,
}) => switch (event.type) {
  DynamicBarEventType.charging => _ChargingCard(scheme: scheme),
  DynamicBarEventType.ringer => _RingerCard(scheme: scheme),
  DynamicBarEventType.bluetooth => _BluetoothCard(scheme: scheme),
  DynamicBarEventType.torch => _TorchCard(event: event, scheme: scheme),
  DynamicBarEventType.hotspot => _HotspotCard(scheme: scheme),
  DynamicBarEventType.vpn => _VpnCard(scheme: scheme),
  DynamicBarEventType.timer || DynamicBarEventType.stopwatch => _TimerCard(
    event: event,
    scheme: scheme,
    onOpen: onOpen,
  ),
  DynamicBarEventType.audioRecording => _RecordingCard(
    event: event,
    scheme: scheme,
    onOpen: onOpen,
  ),
  DynamicBarEventType.call => _CallCard(
    event: event,
    scheme: scheme,
    onOpen: onOpen,
  ),
  DynamicBarEventType.alarm => _AlarmCard(
    event: event,
    scheme: scheme,
    onOpen: onOpen,
  ),
  DynamicBarEventType.clipboard => _ClipboardCard(event: event, scheme: scheme),
  DynamicBarEventType.appSwitch => _AppSwitchCard(scheme: scheme),
  DynamicBarEventType.promoted when event.notification != null =>
    // SbnContentView: the notification as the shade draws it.
    PixelNotificationCard(
      notification: event.notification!,
      embedded: true,
      island: true,
      onOpen: onOpen,
      onAction: (key) => ref
          .read(desktopNotificationsProvider.notifier)
          .invokeAction(event.notification!.id, key),
    ),
  _ => _CardLayout(
    accent: event.accent,
    scheme: scheme,
    icon: Icon(event.icon, size: 28, color: event.accent),
    title: [
      Text(
        event.label.isNotEmpty ? event.label : event.text,
        style: _titleMedium(scheme.onSurface),
      ),
      if (event.clock case final clock?)
        DynamicBarClockText(
          clock: clock,
          style: _titleMedium(scheme.onSurfaceVariant)
              .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
    ],
  ),
};

/// KeyguardGenericPanel: the lock screen chip's card, in dp. The event's
/// card body on KeyguardPanelSurface (surfaceBright, the 1 dp edge, 32 dp
/// corners, 20 dp in and 20 dp from the screen's sides, at most 420 dp),
/// then a full-width Dismiss pill (ExpressivePillButton) in the event's
/// colour, 16 dp below.
class DynamicBarKeyguardCard extends ConsumerWidget {
  const DynamicBarKeyguardCard({super.key, required this.event});

  final DynamicBarEvent event;

  static const double _radius = 32;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = phoneSchemeOf(context);
    final controller = ref.read(dynamicBarProvider.notifier);
    // buildColorScheme: in the light theme a light colour is darkened.
    final raw = dynamicBarAccent(ref, event, chip: false);
    final accent =
        scheme.brightness == Brightness.light && raw.computeLuminance() > 0.5
        ? dynamicBarDarken(raw, 0.55)
        : raw;
    final onAccent = dynamicBarContentOn(accent);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          // The card takes its own taps: only a tap beside it closes it.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: ClipRRect(
              borderRadius: BorderRadius.circular(_radius),
              child: CustomPaint(
                foregroundPainter: _EdgePainter(
                  scheme.outlineVariant,
                  radius: _radius,
                ),
                child: ColoredBox(
                  color: scheme.surfaceBright,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _islandEventContent(
                          event,
                          ref,
                          scheme,
                          onOpen: () {
                            controller.collapseKeyguard();
                            openNotification(ref, event.notification!.id);
                          },
                        ),
                        const SizedBox(height: 16),
                        _PillButton(
                          label: context.l10n.actionDismiss,
                          color: accent,
                          content: onAccent,
                          onTap: () {
                            controller.collapseKeyguard();
                            controller.dismiss(event);
                          },
                        ),
                      ],
                    ),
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

/// ExpressivePillButton: 48 dp tall, 24 dp in, a 1.2 dp edge of the text
/// colour at 0.12, labelLarge.
class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.color,
    required this.content,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Color content;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: ShapeDecoration(
          color: color,
          shape: StadiumBorder(
            side: BorderSide(
              width: 1.2,
              color: content.withValues(alpha: 0.12),
            ),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: _labelLarge(content),
        ),
      ),
    );
  }
}

/// PrimaryCard's surface: surfaceBright with a 1 dp outline-variant edge
/// fading from 0.4 at the top to 0.08 at the bottom, 28 dp corners.
class _IslandCard extends StatelessWidget {
  const _IslandCard({required this.scheme, required this.child});

  final ColorScheme scheme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(_cardRadius),
      child: CustomPaint(
        foregroundPainter: _EdgePainter(scheme.outlineVariant),
        child: ColoredBox(color: scheme.surfaceBright, child: child),
      ),
    );
  }
}

/// CardBorderBrush: the card's 1 dp edge.
class _EdgePainter extends CustomPainter {
  const _EdgePainter(this.color, {this.radius = _cardRadius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius - 0.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.4), color.withValues(alpha: 0.08)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.color != color || old.radius != radius;
}

/// ExpandedCardLayout: a header on a faint wash of the accent (24 dp
/// corners, 12 dp in) with the icon in a 44 dp circle, the title lines and
/// an optional trailing control; any actions 12 dp below.
class _CardLayout extends StatelessWidget {
  const _CardLayout({
    required this.accent,
    required this.scheme,
    required this.icon,
    required this.title,
    this.trailing,
    this.actions,
  });

  final Color accent;
  final ColorScheme scheme;
  final Widget icon;
  final List<Widget> title;
  final Widget? trailing;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: icon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (i, line) in title.indexed) ...[
                      if (i > 0) const SizedBox(height: 4),
                      line,
                    ],
                  ],
                ),
              ),
              if (trailing case final trailing?) ...[
                const SizedBox(width: 12),
                trailing,
              ],
            ],
          ),
        ),
        if (actions case final actions?) ...[
          const SizedBox(height: 12),
          actions,
        ],
      ],
    );
  }
}

/// StatusChip: an upper-case label on a faint pill of its colour.
class _StatusChip extends StatelessWidget {
  const _StatusChip(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(text.toUpperCase(), style: _labelSmall(color)),
    );
  }
}

/// A round button of [size] dp; a tap squishes it (squishAnimation).
class _RoundButton extends StatefulWidget {
  const _RoundButton({
    required this.icon,
    required this.tint,
    required this.background,
    required this.onTap,
    this.size = 36,
    this.iconSize = 20,
    this.child,
  });

  final IconData? icon;
  final Color tint;
  final Color background;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;

  /// Drawn in place of [icon].
  final Widget? child;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton>
    with SingleTickerProviderStateMixin {
  /// squishAnimation: 1.066 wide at 120 ms, back by 400 ms.
  late final AnimationController _squish = AnimationController(
    vsync: this,
    duration: androidDuration(400),
  );

  @override
  void dispose() {
    _squish.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap == null
          ? null
          : () {
              unawaited(_squish.forward(from: 0));
              widget.onTap!();
            },
      child: AnimatedBuilder(
        animation: _squish,
        builder: (context, child) {
          // Keyframes: 1 -> 0.95 at 120 ms -> 0.97 at 260 ms -> 1 at 400 ms.
          final t = _squish.value * 400;
          final double scale;
          if (t < 120) {
            scale = 1.0 - 0.05 * Curves.fastOutSlowIn.transform(t / 120);
          } else if (t < 260) {
            scale =
                0.95 + 0.02 * Curves.fastOutSlowIn.transform((t - 120) / 140);
          } else {
            scale =
                0.97 + 0.03 * Curves.fastOutSlowIn.transform((t - 260) / 140);
          }
          return Transform.scale(scale: scale, child: child);
        },
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.background,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child:
              widget.child ??
              Icon(widget.icon, size: widget.iconSize, color: widget.tint),
        ),
      ),
    );
  }
}

/// TorchExpanded: Flashlight, ON, and the off button.
class _TorchCard extends ConsumerWidget {
  const _TorchCard({required this.event, required this.scheme});

  final DynamicBarEvent event;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const accent = dynamicBarYellow;
    return _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: const Icon(Icons.flashlight_on, size: 28, color: accent),
      title: [
        Text('Flashlight', style: _titleMedium(scheme.onSurface)),
        const _StatusChip('ON', accent),
      ],
      trailing: _RoundButton(
        icon: Icons.flashlight_off,
        tint: dynamicBarRed,
        background: dynamicBarRed.withValues(alpha: 0.15),
        size: 48,
        iconSize: 22,
        onTap: () => ref.read(dynamicBarProvider.notifier).dismiss(event),
      ),
    );
  }
}

/// RingerModeExpanded: Sound Mode with the three modes to pick from.
class _RingerCard extends ConsumerWidget {
  const _RingerCard({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(
      shellSettingsProvider.select((s) => s.sound.ringerMode),
    );
    final (icon, label, accent) = switch (mode) {
      PhoneRingerMode.silent => (Icons.volume_off, 'Silent', dynamicBarRed),
      PhoneRingerMode.vibrate => (Icons.vibration, 'Vibrate', dynamicBarOrange),
      PhoneRingerMode.normal => (Icons.volume_up, 'Ring', dynamicBarBlue),
    };
    Widget choice(PhoneRingerMode value, IconData icon, String label, Color c) {
      return Expanded(
        child: _RingerChoice(
          selected: value == mode,
          icon: icon,
          label: label,
          accent: c,
          scheme: scheme,
          onTap: () =>
              ref.read(shellSettingsProvider.notifier).setRingerMode(value),
        ),
      );
    }

    return _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: Icon(icon, size: 22, color: accent),
      title: [
        Text('Sound Mode', style: _titleMedium(scheme.onSurface)),
        _StatusChip(label, accent),
      ],
      actions: Row(
        children: [
          choice(
            PhoneRingerMode.normal,
            Icons.volume_up,
            'Ring',
            dynamicBarBlue,
          ),
          const SizedBox(width: 12),
          choice(
            PhoneRingerMode.vibrate,
            Icons.vibration,
            'Vibrate',
            dynamicBarOrange,
          ),
          const SizedBox(width: 12),
          choice(
            PhoneRingerMode.silent,
            Icons.volume_off,
            'Silent',
            dynamicBarRed,
          ),
        ],
      ),
    );
  }
}

class _RingerChoice extends StatelessWidget {
  const _RingerChoice({
    required this.selected,
    required this.icon,
    required this.label,
    required this.accent,
    required this.scheme,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final Color accent;
  final ColorScheme scheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final background = selected
        ? accent.withValues(alpha: 0.16)
        : scheme.onSurface.withValues(alpha: 0.1);
    final tint = selected ? accent : scheme.onSurfaceVariant;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: androidDuration(150),
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: tint),
            const SizedBox(height: 8),
            Text(label, style: _labelMedium(tint)),
          ],
        ),
      ),
    );
  }
}

/// BluetoothExpanded: the device, Connected and its battery, a pulsing dot,
/// and Disconnect across the card.
class _BluetoothCard extends ConsumerWidget {
  const _BluetoothCard({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(bluetoothProvider);
    final device = state.devices.where((d) => d.connected).lastOrNull;
    const accent = dynamicBarBlue;
    final battery = device?.battery;
    return _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: const Icon(Icons.bluetooth, size: 28, color: accent),
      title: [
        Text(
          device == null || device.name.isEmpty
              ? 'Bluetooth device'
              : device.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _titleMedium(scheme.onSurface),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            const _StatusChip('Connected', accent),
            if (battery != null)
              _StatusChip(
                '$battery%',
                battery > 20 ? dynamicBarGreen : dynamicBarRed,
              ),
          ],
        ),
      ],
      trailing: const _PulsingDot(color: accent),
      actions: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: device == null
            ? null
            : () => unawaited(
                ref.read(bluetoothProvider.notifier).toggleConnection(device),
              ),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: scheme.onErrorContainer.withValues(alpha: 0.12),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.bluetooth_disabled,
                size: 20,
                color: scheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Text('Disconnect', style: _labelLarge(scheme.onErrorContainer)),
            ],
          ),
        ),
      ),
    );
  }
}

/// PulsingDot: 8 dp, fading to 0.3 and back every 600 ms.
class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});

  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: androidDuration(600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = Curves.fastOutSlowIn.transform(_pulse.value);
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: 1 - 0.7 * t),
            shape: BoxShape.circle,
          ),
        );
      },
    );
  }
}

/// ChargingExpanded: Charging and the level.
class _ChargingCard extends ConsumerWidget {
  const _ChargingCard({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = ref.watch(batteryProvider).capacity ?? 0;
    return _CardLayout(
      accent: dynamicBarGreen,
      scheme: scheme,
      icon: const Icon(
        Icons.battery_charging_full,
        size: 30,
        color: dynamicBarGreen,
      ),
      title: [
        Text('Charging', style: _titleMedium(scheme.onSurface)),
        _StatusChip('$level%', dynamicBarGreen),
      ],
    );
  }
}

/// HotspotExpanded: OrangeAccent header, client count & SSID chips, pulsing dot.
class _HotspotCard extends ConsumerWidget {
  const _HotspotCard({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      networkConnectivityProvider.select((s) => s.snapshot),
    );
    const accent = dynamicBarOrange;
    final count = snap.hotspotClientCount;
    final status = count == 0
        ? 'Active'
        : (count == 1 ? '1 device' : '$count devices');
    final ssid = snap.hotspotSsid;
    return _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: const Icon(Icons.wifi_tethering, size: 28, color: accent),
      title: [
        Text('Hotspot', style: _titleMedium(scheme.onSurface)),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _StatusChip(status, accent),
            if (ssid != null && ssid.isNotEmpty)
              _StatusChip(ssid, dynamicBarTeal),
          ],
        ),
      ],
      trailing: const _PulsingDot(color: accent),
    );
  }
}

/// VpnExpanded: IndigoAccent header, Connected + profile chips, pulsing dot.
class _VpnCard extends ConsumerWidget {
  const _VpnCard({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vpnName = ref.watch(
      networkConnectivityProvider.select((s) => s.snapshot.activeVpnName),
    );
    const accent = dynamicBarIndigo;
    return _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: const Icon(Icons.vpn_key, size: 26, color: accent),
      title: [
        Text('VPN', style: _titleMedium(scheme.onSurface)),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            const _StatusChip('Connected', accent),
            if (vpnName != null && vpnName.isNotEmpty)
              _StatusChip(vpnName, dynamicBarBlue),
          ],
        ),
      ],
      trailing: const _PulsingDot(color: accent),
    );
  }
}

/// ActionChip button used by expanded cards (40 dp tall pill, tinted wash).
class _ActionChipButton extends StatelessWidget {
  const _ActionChipButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: _labelMedium(color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders up to 3 notification action buttons as a row of action chips.
Widget? _notificationActionsRow(
  WidgetRef ref,
  DesktopNotification? notification,
  Color defaultAccent, {
  bool isCall = false,
}) {
  if (notification == null) return null;
  final actions = [
    for (final a in notification.actions)
      if (a.key != 'default' && a.label.trim().isNotEmpty) a,
  ].take(3).toList();
  if (actions.isEmpty) return null;

  (IconData, Color) styleFor(DesktopNotificationAction action) {
    final lower = '${action.label} ${action.intent}'.toLowerCase();
    if (lower.contains('decline') ||
        lower.contains('hang') ||
        lower.contains('end') ||
        lower.contains('stop') ||
        lower.contains('delete') ||
        lower.contains('dismiss')) {
      return (isCall ? Icons.call_end : Icons.stop, dynamicBarRed);
    }
    if (lower.contains('answer') || lower.contains('accept')) {
      return (Icons.call, dynamicBarGreen);
    }
    if (lower.contains('pause')) return (Icons.pause, defaultAccent);
    if (lower.contains('resume') || lower.contains('start')) {
      return (Icons.play_arrow, dynamicBarGreen);
    }
    if (lower.contains('+1') || lower.contains('add')) {
      return (Icons.more_time, defaultAccent);
    }
    if (lower.contains('reset')) return (Icons.refresh, defaultAccent);
    if (lower.contains('lap')) return (Icons.flag, defaultAccent);
    if (lower.contains('snooze')) return (Icons.snooze, defaultAccent);
    if (lower.contains('mute')) return (Icons.mic_off, defaultAccent);
    if (lower.contains('speaker')) return (Icons.volume_up, defaultAccent);
    return (Icons.bolt, defaultAccent);
  }

  return Row(
    children: [
      for (final (i, action) in actions.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: Builder(
            builder: (_) {
              final (icon, color) = styleFor(action);
              return _ActionChipButton(
                icon: icon,
                label: action.label,
                color: color,
                onTap: () => ref
                    .read(desktopNotificationsProvider.notifier)
                    .invokeAction(notification.id, action.key),
              );
            },
          ),
        ),
      ],
    ],
  );
}

/// TimerExpanded / StopwatchExpanded: icon, label + tabular live clock,
/// Running/Paused status chip, and notification action buttons.
class _TimerCard extends ConsumerWidget {
  const _TimerCard({
    required this.event,
    required this.scheme,
    required this.onOpen,
  });

  final DynamicBarEvent event;
  final ColorScheme scheme;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clock = event.clock;
    final paused = clock?.paused ?? false;
    final accent = event.accent;
    final card = _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: Icon(event.icon ?? Icons.timer, size: 26, color: accent),
      title: [
        Text(
          event.label.isNotEmpty ? event.label : 'Timer',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _titleMedium(scheme.onSurface),
        ),
        if (clock != null)
          DynamicBarClockText(
            clock: clock,
            style: _type(
              20,
              26,
              600,
              accent,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
      ],
      trailing: _StatusChip(
        paused ? 'Paused' : 'Running',
        paused ? dynamicBarPausedGray : accent,
      ),
      actions: _notificationActionsRow(ref, event.notification, accent),
    );
    if (event.notification == null) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: card,
    );
  }
}

/// AudioRecordingExpanded: mic/pause/saved icon, live elapsed timer, pulsing
/// dot while recording, and Pause/Resume/Stop action chips.
class _RecordingCard extends ConsumerWidget {
  const _RecordingCard({
    required this.event,
    required this.scheme,
    required this.onOpen,
  });

  final DynamicBarEvent event;
  final ColorScheme scheme;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clock = event.clock;
    final accent = event.accent;
    final active = clock != null && !clock.paused;
    final card = _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: Icon(event.icon ?? Icons.mic, size: 26, color: accent),
      title: [
        Text(
          event.label.isNotEmpty ? event.label : 'Recording',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _titleMedium(scheme.onSurface),
        ),
        if (clock != null)
          DynamicBarClockText(
            clock: clock,
            style: _type(
              18,
              24,
              600,
              accent,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          )
        else
          _StatusChip(event.text.isNotEmpty ? event.text : 'Saved', accent),
      ],
      trailing: active ? _PulsingDot(color: accent) : null,
      actions: _notificationActionsRow(ref, event.notification, accent),
    );
    if (event.notification == null) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: card,
    );
  }
}

/// Ongoing / incoming call expanded card with caller name, timer, pulsing dot,
/// and Answer/Decline/Hang up action chips.
class _CallCard extends ConsumerWidget {
  const _CallCard({
    required this.event,
    required this.scheme,
    required this.onOpen,
  });

  final DynamicBarEvent event;
  final ColorScheme scheme;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const accent = dynamicBarGreen;
    final clock = event.clock;
    final card = _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: const Icon(Icons.call, size: 26, color: accent),
      title: [
        Text(
          event.label.isNotEmpty ? event.label : 'Call',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _titleMedium(scheme.onSurface),
        ),
        if (clock != null)
          DynamicBarClockText(
            clock: clock,
            style: _type(
              16,
              22,
              600,
              accent,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          )
        else
          const _StatusChip('Incoming', accent),
      ],
      trailing: const _PulsingDot(color: accent),
      actions: _notificationActionsRow(
        ref,
        event.notification,
        accent,
        isCall: true,
      ),
    );
    if (event.notification == null) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: card,
    );
  }
}

/// AlarmExpanded: OrangeAccent header, Ringing/Alarm chip, Snooze/Dismiss.
class _AlarmCard extends ConsumerWidget {
  const _AlarmCard({
    required this.event,
    required this.scheme,
    required this.onOpen,
  });

  final DynamicBarEvent event;
  final ColorScheme scheme;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const accent = dynamicBarOrange;
    final ringing = event.notification?.category == 'alarm';
    final card = _CardLayout(
      accent: accent,
      scheme: scheme,
      icon: const Icon(Icons.alarm, size: 26, color: accent),
      title: [
        Text(
          event.label.isNotEmpty ? event.label : 'Alarm',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _titleMedium(scheme.onSurface),
        ),
        _StatusChip(ringing ? 'Ringing' : 'Alarm', accent),
      ],
      trailing: ringing ? const _PulsingDot(color: accent) : null,
      actions: _notificationActionsRow(ref, event.notification, accent),
    );
    if (event.notification == null) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: card,
    );
  }
}

/// ClipboardExpanded: IndigoAccent header, recent clipboard stash items (tap
/// to copy, x to remove), and Clear all + Dismiss chips.
class _ClipboardCard extends ConsumerWidget {
  const _ClipboardCard({required this.event, required this.scheme});

  final DynamicBarEvent event;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const accent = dynamicBarIndigo;
    final history = ref.watch(clipboardHistoryProvider);
    final entries = [...history.entries]
      ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    final shown = entries.take(4).toList();
    final isImage =
        shown.isNotEmpty &&
        shown.first.kind == ClipboardHistoryContentKind.image;
    final controller = ref.read(dynamicBarProvider.notifier);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const Icon(Icons.content_copy, size: 22, color: accent),
              const SizedBox(width: 12),
              Text(
                isImage ? 'Image copied' : 'Copied',
                style: _titleSmall(scheme.onSurface),
              ),
            ],
          ),
        ),
        if (shown.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final (i, entry) in shown.indexed) ...[
            if (i > 0) const SizedBox(height: 6),
            _ClipboardStashRow(
              entry: entry,
              scheme: scheme,
              onCopy: () {
                unawaited(
                  ref
                      .read(clipboardHistoryProvider.notifier)
                      .activate(entry.id),
                );
                controller.collapse();
              },
              onDelete: () => unawaited(
                ref.read(clipboardHistoryProvider.notifier).delete(entry.id),
              ),
            ),
          ],
        ] else if (event.label.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              event.label,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: _bodyMedium(scheme.onSurface),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            if (shown.isNotEmpty) ...[
              Expanded(
                child: _ActionChipButton(
                  icon: Icons.delete_sweep,
                  label: 'Clear all',
                  color: accent,
                  onTap: () {
                    unawaited(
                      ref.read(clipboardHistoryProvider.notifier).clear(),
                    );
                    controller.dismiss(event);
                  },
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: _ActionChipButton(
                icon: Icons.close,
                label: 'Dismiss',
                color: accent,
                onTap: () => controller.dismiss(event),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ClipboardStashRow extends StatelessWidget {
  const _ClipboardStashRow({
    required this.entry,
    required this.scheme,
    required this.onCopy,
    required this.onDelete,
  });

  final ClipboardHistoryEntry entry;
  final ColorScheme scheme;
  final VoidCallback onCopy;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isImage = entry.kind == ClipboardHistoryContentKind.image;
    final preview = isImage
        ? 'Image'
        : entry.preview.trim().replaceAll(RegExp(r'\s+'), ' ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onCopy,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(
              isImage ? Icons.image : Icons.notes,
              size: 18,
              color: dynamicBarIndigo,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                preview.isEmpty ? 'Copied item' : preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _bodyMedium(scheme.onSurface),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onDelete,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// AppHistoryExpanded: BlueAccent header + 4-column grid of open apps with
/// quick switch on tap and a red close badge on each tile.
class _AppSwitchCard extends ConsumerWidget {
  const _AppSwitchCard({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const accent = dynamicBarBlue;
    final windows = ref.watch(
      referenceShellProvider.select((s) => s.openAppWindows),
    );
    if (windows.isEmpty) {
      return _CardLayout(
        accent: accent,
        scheme: scheme,
        icon: const Icon(Icons.apps, size: 26, color: accent),
        title: [Text('Recent apps', style: _titleMedium(scheme.onSurface))],
      );
    }
    final recent = windows.reversed.take(8).toList();
    final rows = <List<LarksWindow>>[];
    for (var i = 0; i < recent.length; i += 4) {
      rows.add(recent.sublist(i, math.min(i + 4, recent.length)));
    }
    final shell = ref.read(referenceShellProvider.notifier);
    final bar = ref.read(dynamicBarProvider.notifier);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Recent apps', style: _titleSmall(scheme.onSurface)),
              _StatusChip('${windows.length}', accent),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final (rowIndex, row) in rows.indexed) ...[
          if (rowIndex > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var col = 0; col < 4; col++) ...[
                if (col > 0) const SizedBox(width: 8),
                Expanded(
                  child: col < row.length
                      ? _AppSwitchTile(
                          window: row[col],
                          scheme: scheme,
                          onOpen: () {
                            bar.collapse();
                            shell.openFromRecents(row[col]);
                          },
                          onClose: () => shell.dismissFromRecents(row[col]),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _AppSwitchTile extends ConsumerWidget {
  const _AppSwitchTile({
    required this.window,
    required this.scheme,
    required this.onOpen,
    required this.onClose,
  });

  final LarksWindow window;
  final ColorScheme scheme;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = ref.watch(
      localFlutterApplicationRegistryProvider,
    )[window.appId];
    String? name = local?.title;
    String? iconPath;
    IconData? icon = local?.icon;
    if (local == null) {
      final id = launcherAppIdentity(window.appId);
      final launcher = ref.watch(appLauncherProvider);
      final apps =
          ref.watch(homeGridControllerProvider).value?.known ??
          const <HomeGridItem>[];
      for (final item in apps) {
        final app = item.app;
        if (app == null) continue;
        if (launcher
            .expectedWindowAppIds(app)
            .any((c) => launcherAppIdentity(c) == id)) {
          name = app.name;
          iconPath = app.iconPath;
          break;
        }
      }
    }
    final label = name ?? localizedWindowTitle(context, window);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onOpen,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            decoration: BoxDecoration(
              color: dynamicBarBlue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: icon != null
                        ? Container(
                            color: scheme.surfaceContainerHighest,
                            alignment: Alignment.center,
                            child: Icon(
                              icon,
                              size: 24,
                              color: scheme.onSurface,
                            ),
                          )
                        : iconPath != null
                        ? AppIconImage(iconPath: iconPath)
                        : Container(
                            color: scheme.surfaceContainerHighest,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.apps,
                              size: 24,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: _labelSmall(scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: -4,
          right: -4,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: dynamicBarRed,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xE6FFFFFF), width: 1.5),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.close,
                size: 13,
                color: Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// MediaCard (owner's build): the album art blurred across the card under a
/// black gradient (0.4 at the top to solid at the bottom); 80 dp art, the
/// track in white, the artist in the media colour and the app's icon on
/// top; the waveform seek bar with times; then a custom action, previous,
/// play/pause (56 dp, in the media colour), next and the output button.
class _MediaCard extends ConsumerStatefulWidget {
  const _MediaCard({required this.event, required this.scheme});

  final DynamicBarEvent event;
  final ColorScheme scheme;

  @override
  ConsumerState<_MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends ConsumerState<_MediaCard> {
  Timer? _tick;
  double? _seeking;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _time(Duration d) {
    final s = math.max(0, d.inSeconds);
    return '${(s ~/ 60).toString().padLeft(2, '0')}:'
        '${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final media = ref.watch(mediaPlaybackProvider).value ?? widget.event.media!;
    final scheme = widget.scheme;
    // rememberMediaColors (dark theme): the media's colour as it is.
    final accent =
        ref.watch(dynamicBarMediaColorProvider(media.artUrl)).value ??
        dynamicBarPurple;
    final onAccent = dynamicBarContentOn(accent);
    final tonal = accent.withValues(alpha: 0.15);
    final service = ref.read(mediaPlayerServiceProvider);
    final playing = media.playing;
    if (playing && _tick == null) {
      _tick = Timer.periodic(androidDuration(250), (_) => setState(() {}));
    } else if (!playing) {
      _tick?.cancel();
      _tick = null;
    }
    final length = media.length;
    final position = media.positionAt(DateTime.now());
    final fraction =
        _seeking ??
        (length > Duration.zero
            ? (position.inMicroseconds / length.inMicroseconds).clamp(0.0, 1.0)
            : 0.0);
    final art = _artOf(media.artUrl);
    const white80 = Color(0xCCFFFFFF);
    final custom = media.actions.isEmpty ? null : media.actions.first;
    final end = media.actions.length > 1 ? media.actions[1] : null;
    void collapse() => ref.read(dynamicBarProvider.notifier).collapse();
    return ClipRRect(
      borderRadius: BorderRadius.circular(_cardRadius),
      child: CustomPaint(
        foregroundPainter: _EdgePainter(scheme.outlineVariant),
        child: ColoredBox(
          color: scheme.surfaceBright,
          child: Stack(
            children: [
              if (art != null)
                Positioned.fill(
                  child: ImageFiltered(
                    // Modifier.blur(40 dp): sigma about half the radius.
                    imageFilter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Image(
                      image: ResizeImage(
                        art,
                        width: 350,
                        allowUpscaling: false,
                      ),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, 0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1],
                      colors: [
                        Color(0x66000000),
                        Color(0x70000000),
                        Color(0x80000000),
                        Color(0x94000000),
                        Color(0xAD000000),
                        Color(0xCC000000),
                        Color(0xEB000000),
                        Color(0xFF000000),
                      ],
                    ),
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      collapse();
                      openDesktopEntry(ref, media.desktopEntry);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: art != null
                                ? Image(
                                    image: ResizeImage(
                                      art,
                                      width: 240,
                                      allowUpscaling: false,
                                    ),
                                    width: 80,
                                    height: 80,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                  )
                                : Container(
                                    width: 80,
                                    height: 80,
                                    color: accent.withValues(alpha: 0.1),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      Icons.music_note,
                                      size: 36,
                                      color: accent,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  media.title.isEmpty
                                      ? 'Now Playing'
                                      : media.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: _titleMedium(const Color(0xFFFFFFFF)),
                                ),
                                if (media.artistLabel.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    media.artistLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _bodyMedium(accent),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (media.appIcon.isNotEmpty) ...[
                            const SizedBox(width: 16),
                            MediaActionIcon(
                              pixels: media.appIcon,
                              color: scheme.onSurface,
                              size: 20,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (length > Duration.zero) ...[
                          Row(
                            children: [
                              Text(
                                _time(length * fraction),
                                style: _labelSmall(white80),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                // The seek bar keeps its drag from the
                                // card's swipe.
                                child: Listener(
                                  onPointerDown: (event) =>
                                      _SwipeAwayState.kept.add(event.pointer),
                                  child: WaveformSeekBar(
                                    fraction: fraction,
                                    enabled: media.canSeek,
                                    playing: playing && _seeking == null,
                                    color: accent,
                                    thumbColor: accent,
                                    height: 28,
                                    onChanged: (value) =>
                                        setState(() => _seeking = value),
                                    onEnd: (value) {
                                      setState(() => _seeking = null);
                                      unawaited(service.seekTo(length * value));
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(_time(length), style: _labelSmall(white80)),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            if (custom != null)
                              _RoundButton(
                                icon: null,
                                tint: accent,
                                background: tonal,
                                size: 44,
                                onTap: () =>
                                    unawaited(service.invokeAction(custom.id)),
                                child: MediaActionIcon(
                                  pixels: custom.icon,
                                  color: accent,
                                  size: 22,
                                ),
                              )
                            else
                              _RoundButton(
                                icon: Icons.shuffle,
                                tint: accent.withValues(alpha: 0.3),
                                background: tonal.withValues(
                                  alpha: tonal.a * 0.15,
                                ),
                                size: 44,
                                iconSize: 22,
                                onTap: null,
                              ),
                            _RoundButton(
                              icon: Icons.skip_previous,
                              tint: accent,
                              background: tonal,
                              size: 44,
                              iconSize: 22,
                              onTap: () => unawaited(service.previous()),
                            ),
                            _RoundButton(
                              icon: playing ? Icons.pause : Icons.play_arrow,
                              tint: onAccent,
                              background: accent,
                              size: 56,
                              iconSize: 26,
                              onTap: () => unawaited(service.playPause()),
                            ),
                            _RoundButton(
                              icon: Icons.skip_next,
                              tint: accent,
                              background: tonal,
                              size: 44,
                              iconSize: 22,
                              onTap: () => unawaited(service.next()),
                            ),
                            if (end != null)
                              _RoundButton(
                                icon: null,
                                tint: accent,
                                background: tonal,
                                size: 44,
                                onTap: () =>
                                    unawaited(service.invokeAction(end.id)),
                                child: MediaActionIcon(
                                  pixels: end.icon,
                                  color: accent,
                                  size: 22,
                                ),
                              )
                            else
                              _RoundButton(
                                icon: Icons.volume_up,
                                tint: accent,
                                background: tonal,
                                size: 44,
                                iconSize: 22,
                                // No output switcher in Larks yet.
                                onTap: collapse,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static ImageProvider? _artOf(String url) {
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    if (uri.scheme == 'file') return FileImage(File(uri.toFilePath()));
    if (uri.scheme.isEmpty && url.startsWith('/')) return FileImage(File(url));
    return null;
  }
}

/// MagneticSwipeToDismiss: a card follows the finger at half speed until
/// it has gone 72 dp, then freely; let go past half that, or flung at 500
/// dp/s, it leaves, else it springs back. Fades to half and shrinks 4 %
/// over four times that distance. [up] also lets it go up.
class _SwipeAway extends StatefulWidget {
  const _SwipeAway({
    required this.onDismiss,
    required this.child,
    this.up = false,
    this.onHold,
  });

  final VoidCallback onDismiss;
  final Widget child;
  final bool up;
  final ValueChanged<bool>? onHold;

  @override
  State<_SwipeAway> createState() => _SwipeAwayState();
}

class _SwipeAwayState extends State<_SwipeAway>
    with SingleTickerProviderStateMixin {
  static const double _detach = 72;
  static const double _flingSpeed = 500;

  late final AnimationController _settle = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
  )..addListener(_settled);
  Offset _offset = Offset.zero;
  int _axis = 0; // 1 sideways, 2 up
  bool _swiping = false;

  /// Touches that began on a control with its own drag (the seek bar).
  static final Set<int> kept = {};
  bool _detached = false;
  bool _gone = false;
  Offset _start = Offset.zero;
  double _velocity = 0;
  Duration? _lastTime;

  void _settled() => setState(() {
    _offset = _axis == 2 ? Offset(0, _settle.value) : Offset(_settle.value, 0);
  });

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    _settle.stop();
    widget.onHold?.call(true);
    _start = event.position;
    _offset = Offset.zero;
    _axis = kept.remove(event.pointer) ? -1 : 0;
    _detached = false;
    _velocity = 0;
    _lastTime = null;
  }

  void _move(PointerMoveEvent event) {
    final scale = PixelShadeViewport.scaleOf(context);
    final d = (event.position - _start) / scale;
    if (_axis == 0) {
      if (d.distance < 8) return;
      if (d.dx.abs() >= d.dy.abs()) {
        _axis = 1;
      } else if (widget.up && d.dy < 0) {
        _axis = 2;
      } else {
        _axis = -1;
      }
    }
    if (_axis <= 0) return;
    if (!_swiping) setState(() => _swiping = true);
    final delta = (_axis == 2 ? event.delta.dy : event.delta.dx) / scale;
    final time = event.timeStamp;
    if (_lastTime != null) {
      final dt = math.max(1, (time - _lastTime!).inMilliseconds) / 1000;
      _velocity = _velocity * 0.6 + (delta / dt) * 0.4;
    }
    _lastTime = time;
    final current = _axis == 2 ? _offset.dy : _offset.dx;
    double next;
    if (_detached) {
      next = current + delta;
    } else {
      final pulled = current + delta * 0.5;
      if (pulled.abs() >= _detach) {
        _detached = true;
        // MagneticSwipeToDismiss: HapticFeedbackType.LongPress.
        Haptic.heavyClick.play();
        next = current + delta;
      } else {
        next = pulled;
      }
    }
    setState(() => _offset = _axis == 2 ? Offset(0, next) : Offset(next, 0));
  }

  void _up(PointerEvent event) {
    widget.onHold?.call(false);
    _SwipeAwayState.kept.remove(event.pointer);
    if (_swiping) setState(() => _swiping = false);
    if (_axis <= 0) return;
    final off = _axis == 2 ? _offset.dy : _offset.dx;
    final size = context.size ?? Size.zero;
    final dismiss =
        _velocity.abs() >= _flingSpeed ||
        (_detached && off.abs() > _detach / 2);
    final target = !dismiss
        ? 0.0
        : _axis == 2
        ? -size.height * 1.5
        : (_velocity.abs() > 100 ? _velocity.sign : off.sign) *
              size.width *
              1.5;
    if (dismiss || _detached) Haptic.heavyClick.play();
    _settle.value = off;
    unawaited(
      _settle
          .play(
            SpringSimulation(
              dismiss
                  ? SpringDescription.withDampingRatio(
                      mass: 1,
                      stiffness: 300,
                      ratio: 1,
                    )
                  : SpringDescription.withDampingRatio(
                      mass: 1,
                      stiffness: 550,
                      ratio: 0.6,
                    ),
              off,
              target,
              _velocity,
            ),
          )
          .whenComplete(() {
            if (dismiss && mounted) {
              setState(() => _gone = true);
              widget.onDismiss();
            }
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    final progress =
        (math.max(_offset.dx.abs(), _offset.dy.abs()) / (_detach * 4)).clamp(
          0.0,
          1.0,
        );
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: Transform.translate(
        offset: _offset,
        child: Transform.scale(
          scale: 1 - progress * 0.04,
          child: Opacity(
            opacity: 1 - progress * 0.5,
            // A swipe under way takes the touch from the card's buttons.
            child: AbsorbPointer(absorbing: _swiping, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// NotificationAlertCard: a new notification under the status bar. With
/// Compact notifications it starts as one line (app icon, sender and a
/// preview, an expand button); otherwise as the card: app name, the
/// sender with its icon and text, and the app's actions with a dismiss
/// button. A tap opens it; a swipe sideways or up puts it away.
class _AlertCard extends ConsumerStatefulWidget {
  const _AlertCard({
    super.key,
    required this.notification,
    required this.compact,
    required this.scheme,
  });

  final DesktopNotification notification;
  final bool compact;
  final ColorScheme scheme;

  @override
  ConsumerState<_AlertCard> createState() => _AlertCardState();
}

enum _AlertScene { compact, collapsed, expanded }

class _AlertCardState extends ConsumerState<_AlertCard> {
  late _AlertScene _scene = widget.compact
      ? _AlertScene.compact
      : _AlertScene.expanded;

  DesktopNotification get _n => widget.notification;

  String? get _sender {
    final messages = _n.messages;
    return messages.isEmpty ? null : messages.last.sender;
  }

  String? get _title => _n.summary.isEmpty ? null : _n.summary;
  String? get _body => _n.body.isEmpty ? null : _n.body;

  void _dismiss() => ref.read(dynamicBarProvider.notifier).dismissAlert();

  void _open() {
    _dismiss();
    openNotification(ref, _n.id);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = widget.scheme;
    final accent = dynamicBarAccent(ref, null, alert: widget.notification);
    final Widget scene = switch (_scene) {
      _AlertScene.compact => _compact(scheme, accent),
      _ => _card(scheme, accent, expanded: _scene == _AlertScene.expanded),
    };
    return _SwipeAway(
      up: true,
      onDismiss: _dismiss,
      onHold: ref.read(dynamicBarProvider.notifier).holdAlert,
      child: _IslandCard(
        scheme: scheme,
        child: AnimatedSize(
          duration: androidDuration(300),
          curve: AndroidInterpolators.emphasizedDecelerate,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: androidDuration(200),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: KeyedSubtree(key: ValueKey(_scene), child: scene),
          ),
        ),
      ),
    );
  }

  Widget _appIcon(double size, double radius) => SizedBox.square(
    dimension: size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: NotificationAppIcon(notification: _n),
    ),
  );

  /// NotifAvatar: the sender's picture in a 40 dp circle with the app's
  /// icon as a 0.44 badge; without one, the app's icon (16 dp corners).
  Widget _avatar() {
    final picture = _n.imageData != null || _n.imagePath.isNotEmpty;
    if (!picture) return _appIcon(40, 16);
    return SizedBox.square(
      dimension: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipOval(child: NotificationArtwork(notification: _n, size: 40)),
          Positioned(
            right: -2,
            bottom: -2,
            child: SizedBox.square(
              dimension: 40 * 0.44,
              child: ClipOval(child: NotificationAppIcon(notification: _n)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _expandButton(IconData icon, Color accent, VoidCallback onTap) =>
      _RoundButton(
        icon: icon,
        tint: accent,
        background: accent.withValues(alpha: 0.16),
        iconSize: 18,
        onTap: onTap,
      );

  Widget _compact(ColorScheme scheme, Color accent) {
    final label = _sender ?? _title ?? _n.appName;
    final preview = _body ?? _title ?? '';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _scene = _AlertScene.expanded),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _appIcon(20, 12),
            const SizedBox(width: 6),
            // The sender, then the preview in what room is left, as one
            // line, so the expand button always ends the row.
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: label,
                      style: _titleSmall(scheme.onSurface, weight: 600),
                    ),
                    if (preview.isNotEmpty && preview != label)
                      TextSpan(
                        text: '  · $preview',
                        style: _bodySmall(scheme.onSurfaceVariant),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            _expandButton(
              Icons.expand_more,
              accent,
              () => setState(() => _scene = _AlertScene.expanded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(ColorScheme scheme, Color accent, {required bool expanded}) {
    final sender = _sender;
    final title = _title;
    final body = _body;
    final hasTitleAndBody = title != null && title != sender && body != null;
    final actions = _n.actions;
    final hasMore = actions.length > 2;
    final expandable = hasTitleAndBody || hasMore;
    final preview = body ?? title ?? '';
    final controller = ref.read(desktopNotificationsProvider.notifier);
    Widget? toggle;
    if (widget.compact) {
      toggle = _expandButton(
        Icons.expand_less,
        accent,
        () => setState(() => _scene = _AlertScene.compact),
      );
    } else if (expandable) {
      toggle = _expandButton(
        expanded ? Icons.expand_less : Icons.expand_more,
        accent,
        () => setState(
          () =>
              _scene = expanded ? _AlertScene.collapsed : _AlertScene.expanded,
        ),
      );
    }
    final text = <Widget>[
      Text(
        sender ?? _n.appName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _titleSmall(scheme.onSurface, weight: 600),
      ),
      if (expanded && hasTitleAndBody) ...[
        const SizedBox(height: 4),
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _bodyMedium(scheme.onSurface, weight: 500),
        ),
        const SizedBox(height: 4),
        Text(
          body,
          maxLines: 8,
          overflow: TextOverflow.ellipsis,
          style: _bodySmall(scheme.onSurfaceVariant),
        ),
      ] else if (preview.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(
          preview,
          maxLines: expanded ? 10 : 2,
          overflow: TextOverflow.ellipsis,
          style: _bodySmall(scheme.onSurfaceVariant),
        ),
      ],
    ];
    final shownActions = actions.take(expanded ? 3 : 2).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _appIcon(20, 12),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _n.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _labelMedium(accent),
                      ),
                    ),
                    ?toggle,
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _avatar(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: text,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Row(
              children: [
                for (final action in shownActions) ...[
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        controller.invokeAction(_n.id, action.key);
                        _dismiss();
                      },
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          action.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _labelLarge(accent),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                _RoundButton(
                  icon: Icons.close,
                  tint: accent,
                  background: accent.withValues(alpha: 0.16),
                  size: 48,
                  onTap: _dismiss,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
