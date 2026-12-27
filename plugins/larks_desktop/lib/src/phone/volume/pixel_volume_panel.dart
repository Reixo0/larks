import 'dart:async';

import '../shade/slider_haptics.dart';

import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart' show PhoneRingerMode;
import 'package:larks_flutter_sdk/state.dart'
    show appAudioProvider, audioDevicesProvider, bluetoothProvider;
import 'package:larks_flutter_sdk/system_services.dart';

import 'package:flutter_svg/flutter_svg.dart';

import '../../core/android_text_scaler.dart' show atDefaultDisplaySize;
import '../../core/motion/android_motion.dart';
import '../shade/media_output_dialog.dart';
import '../shade/pixel_media_card.dart' show mediaCardProvider;
import '../shade/quick_settings_dialogs.dart' show QsDialogFrame;

/// Android 16/17's volume panel (SystemUI `volume/panel`, VolumePanelRoot),
/// opened from the volume dialog's settings button: a bottom sheet with where
/// audio plays, one labelled slider per kind of sound and a Settings / Done
/// bar. Live Caption is left out (the owner's choice).
///
/// In landscape on a phone (VolumePanelComposeScope: not portrait, not large
/// screen) it is HorizontalVolumePanelContent: the sliders in a left column
/// and where audio plays in a right one, each scrolling on its own, at most
/// 212 dp tall, 4 dp over the bottom bar. The sheet keeps 48 dp from either
/// side and is at most 800 dp wide (SystemUIDialogFactoryExt
/// bottomSheetPaddings, VolumeNavigator maxWidth).
class PixelVolumePanel extends ConsumerStatefulWidget {
  const PixelVolumePanel({
    required this.open,
    required this.roles,
    required this.ringer,
    required this.scheme,
    required this.onClose,
    required this.onSettings,
    required this.onRinger,
    required this.onConnectDevice,
    super.key,
  });

  final bool open;
  final List<AudioRoleLevel> roles;
  final PhoneRingerMode ringer;
  final ColorScheme scheme;
  final VoidCallback onClose;
  final VoidCallback onSettings;
  final ValueChanged<PhoneRingerMode> onRinger;

  /// The output switcher's "Connect Device": Bluetooth in Phone Settings.
  final VoidCallback onConnectDevice;

  @override
  ConsumerState<PixelVolumePanel> createState() => _PixelVolumePanelState();
}

/// The phone's order (AOSP VolumeSlidersComponent): media, call, ring,
/// notification, alarm.
const List<AudioRole> _order = <AudioRole>[
  AudioRole.media,
  AudioRole.call,
  AudioRole.ringtone,
  AudioRole.notification,
  AudioRole.alarm,
];

/// VolumePanelState: landscape uses the side-by-side layouts unless the
/// screen is large (smallest width 600 dp and up).
bool _phoneLandscape(Size view) =>
    view.width > view.height && atDefaultDisplaySize(view.shortestSide) < 600;

/// The volume bottom sheets' place (SystemUIDialogFactoryExt.createBottomSheet
/// with VolumeNavigator's maxWidth): centred at the bottom, at most 800 dp
/// wide, clear of the side insets, plus 48 dp a side in landscape.
Widget _bottomSheetPlace({
  required BuildContext context,
  required double slide,
  required Widget child,
}) {
  final view = MediaQuery.sizeOf(context);
  final insets = MediaQuery.viewPaddingOf(context);
  final side = _phoneLandscape(view) ? 48.0 : 0.0;
  return Positioned(
    left: insets.left + side,
    right: insets.right + side,
    bottom: 0,
    child: Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: FractionalTranslation(
          translation: Offset(0, 1 - slide),
          child: child,
        ),
      ),
    ),
  );
}

class _PixelVolumePanelState extends ConsumerState<PixelVolumePanel>
    with SingleTickerProviderStateMixin {
  /// The output switcher, grown out of the "Plays on" row; drawn here
  /// since the volume layer is above the shell's popups.
  final GlobalKey _outputRow = GlobalKey();
  Rect? _switcher;

  void _openSwitcher() {
    final box = _outputRow.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    setState(() => _switcher = box.localToGlobal(Offset.zero) & box.size);
  }

  // A sheet dialog's window animation: in with emphasized deceleration, out
  // with emphasized acceleration (M3 bottom sheet), at the phone's 0.75.
  late final AnimationController _sheet = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (400 * androidAnimatorScale).round()),
    reverseDuration: Duration(
      milliseconds: (200 * androidAnimatorScale).round(),
    ),
  );
  bool _mounted = false;

  /// Levels the fingers set, until the system reports them back.
  final Map<AudioRole, double> _held = <AudioRole, double>{};

  @override
  void initState() {
    super.initState();
    _sheet.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() => _mounted = false);
      }
    });
    if (widget.open) _show();
  }

  @override
  void didUpdateWidget(PixelVolumePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open && !oldWidget.open) _show();
    if (!widget.open && oldWidget.open) _sheet.reverse();
  }

  void _show() {
    setState(() {
      _mounted = true;
      _expanded = false;
    });
    ref.read(audioServiceProvider).requestOutputDevices();
    _sheet.forward();
  }

  bool _expanded = false;

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_mounted) return const SizedBox.shrink();
    final scheme = widget.scheme;
    final l10n = context.l10n;
    final padding = MediaQuery.viewPaddingOf(context);
    final active = activeMediaOutput(
      ref.watch(audioDevicesProvider),
      ref.watch(bluetoothProvider),
      l10n,
    );
    final playback = ref.watch(mediaPlaybackProvider).value;
    final isPlaying =
        playback != null && playback.available && playback.playing;
    final playingApp = isPlaying ? playback.identity.trim() : '';
    final levels = {for (final role in widget.roles) role.role: role};
    final roles = [
      for (final role in _order)
        if (levels.containsKey(role)) levels[role]!,
    ];
    final expandable =
        isPlaying && levels.containsKey(AudioRole.media) && roles.length > 1;
    final collapsedMediaOnly = expandable && !_expanded;
    final shownRoles = collapsedMediaOnly ? [levels[AudioRole.media]!] : roles;
    final landscape = _phoneLandscape(MediaQuery.sizeOf(context));

    // MediaOutputComponent: where audio plays; a tap opens the output
    // switcher.
    final output = GestureDetector(
      key: _outputRow,
      behavior: HitTestBehavior.opaque,
      onTap: _openSwitcher,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  playingApp.isNotEmpty
                      ? 'Playing $playingApp on'
                      : l10n.volumePanelPlaysOn,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  active?.name ?? l10n.volumePanelThisPhone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    height: 24 / 18,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 56,
            height: 56,
            child: Center(
              child: active == null
                  ? Icon(
                      Icons.smartphone_outlined,
                      size: 24,
                      color: scheme.primary,
                    )
                  : SvgPicture.string(
                      active.icon,
                      width: 24,
                      height: 24,
                      colorFilter: ColorFilter.mode(
                        scheme.primary,
                        BlendMode.srcIn,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );

    final sliders = [
      for (final (i, role) in shownRoles.indexed) ...[
        if (i > 0) const SizedBox(height: 4),
        Text(
          _label(context, role.role),
          style: TextStyle(
            fontSize: 16,
            height: 24 / 16,
            fontWeight: FontWeight.w500,
            color: scheme.onSurface,
          ),
        ),
        if (expandable && i == 0)
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: _slider(role, inScrollable: landscape),
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                button: true,
                expanded: _expanded,
                label: l10n.volumeRolesShow,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: AnimatedRotation(
                        turns: _expanded ? 0.5 : 0.0,
                        duration: androidDuration(200),
                        curve: AndroidInterpolators.emphasizedDecelerate,
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 24,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        else
          SizedBox(height: 52, child: _slider(role, inScrollable: landscape)),
      ],
    ];

    // BottomBarComponent: outlined Settings, filled Done.
    final bottomBar = SizedBox(
      height: 48,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _PillButton(
            label: l10n.volumePanelSettings,
            filled: false,
            scheme: scheme,
            onTap: widget.onSettings,
          ),
          _PillButton(
            label: l10n.volumePanelDone,
            filled: true,
            scheme: scheme,
            onTap: widget.onClose,
          ),
        ],
      ),
    );

    final content = landscape
        // HorizontalVolumePanelContent, 212 dp at most, 4 dp over the bar.
        ? <Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 212),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: sliders,
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(child: SingleChildScrollView(child: output)),
                ],
              ),
            ),
            const SizedBox(height: 4),
            bottomBar,
          ]
        : <Widget>[
            output,
            const SizedBox(height: 20),
            AnimatedSize(
              duration: androidDuration(220),
              curve: AndroidInterpolators.emphasizedDecelerate,
              alignment: Alignment.topCenter,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: sliders,
              ),
            ),
            const SizedBox(height: 24),
            bottomBar,
          ];

    final sheet = Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(24, 24, 24, 20 + padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: content,
      ),
    );

    return AnimatedBuilder(
      animation: _sheet,
      builder: (context, child) {
        final forward = _sheet.status != AnimationStatus.reverse;
        final t = forward
            ? AndroidInterpolators.emphasizedDecelerate.transform(_sheet.value)
            : AndroidInterpolators.emphasizedAccelerate.transform(_sheet.value);
        return Stack(
          fit: StackFit.expand,
          children: [
            // The dialog's dim behind the sheet; a tap there closes it.
            Positioned.fill(
              child: ShellInputRegion(
                debugLabel: 'Volume panel scrim',
                active: widget.open,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onClose,
                  child: ColoredBox(
                    color: const Color(0xFF000000).withValues(alpha: 0.32 * t),
                  ),
                ),
              ),
            ),
            _bottomSheetPlace(
              context: context,
              slide: t,
              child: ShellInputRegion(
                debugLabel: 'Volume panel',
                active: widget.open,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: child,
                ),
              ),
            ),
            if (_switcher case final origin?)
              Positioned.fill(
                child: ShellInputRegion(
                  debugLabel: 'Output switcher',
                  active: true,
                  child: QsDialogFrame(
                    origin: origin,
                    surfaceColor: widget.scheme.surfaceContainer,
                    radius: MediaOutputDialog.radius,
                    onClosed: () {
                      if (mounted) setState(() => _switcher = null);
                    },
                    // From the volume panel the switcher keeps the
                    // system's colours (useSystemColors).
                    builder: (close) => MediaOutputDialog(
                      close: close,
                      scheme: widget.scheme,
                      playback: ref.read(mediaCardProvider)?.playback,
                      onConnectDevice: () {
                        close.now();
                        widget.onConnectDevice();
                      },
                    ),
                  ),
                ),
              ),
          ],
        );
      },
      child: sheet,
    );
  }

  /// Android's ringer mode on the sliders: in vibrate or mute the ring
  /// slider sits at zero with the mode's icon and the notification slider
  /// at zero, disabled. Raising the ring slider rings again; taking it to
  /// zero vibrates.
  Widget _slider(AudioRoleLevel role, {required bool inScrollable}) {
    final ringer = widget.ringer;
    final quiet = ringer != PhoneRingerMode.normal;
    final ring = role.role == AudioRole.ringtone;
    final notification = role.role == AudioRole.notification;
    final held = _held[role.role];
    final level = role.muted ? 0.0 : role.level;
    final value = held ?? ((ring || notification) && quiet ? 0.0 : level);
    final icon = ring && ringer == PhoneRingerMode.vibrate
        ? Icons.vibration_rounded
        : (ring || notification) && (quiet || value <= 0)
        ? Icons.notifications_off_outlined
        : _icon(role.role);
    return PixelPanelSlider(
      value: value,
      icon: icon,
      scheme: widget.scheme,
      enabled: !(notification && quiet),
      inScrollable: inScrollable,
      onChanged: (level) {
        setState(() => _held[role.role] = level);
        if (ring && quiet && level > 0) widget.onRinger(PhoneRingerMode.normal);
        if (level > 0 || !ring) {
          ref
              .read(audioServiceProvider)
              .applyRole(role.role, (level * 100).round());
        }
      },
      onEnd: () {
        final last = _held[role.role];
        if (ring && last != null && last <= 0) {
          widget.onRinger(PhoneRingerMode.vibrate);
        }
        Timer(const Duration(milliseconds: 300), () {
          if (mounted) setState(() => _held.remove(role.role));
        });
      },
    );
  }

  static IconData _icon(AudioRole role) => switch (role) {
    AudioRole.media => Icons.music_note_outlined,
    AudioRole.call => Icons.call_outlined,
    AudioRole.ringtone => Icons.ring_volume_outlined,
    AudioRole.notification => Icons.notifications_none_outlined,
    AudioRole.alarm => Icons.alarm_outlined,
  };

  static String _label(BuildContext context, AudioRole role) {
    final l10n = context.l10n;
    return switch (role) {
      AudioRole.media => l10n.volumePanelMedia,
      AudioRole.call => l10n.volumePanelCall,
      AudioRole.ringtone => l10n.volumePanelRing,
      AudioRole.notification => l10n.volumePanelNotification,
      AudioRole.alarm => l10n.volumePanelAlarm,
    };
  }
}

/// M3 button, 40 dp tall: outlined (Settings) or filled primary (Done).
class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.filled,
    required this.scheme,
    required this.onTap,
  });

  final String label;
  final bool filled;
  final ColorScheme scheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? scheme.primary : null,
          borderRadius: BorderRadius.circular(20),
          border: filled ? null : Border.all(color: scheme.outline),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w500,
            color: filled ? scheme.onPrimary : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// The panel's horizontal slider (VolumeSlider in volume/panel): track
/// 40 dp, 12 dp outer and 2 dp inner corners, 6 dp gaps around a 4 x 52 dp
/// thumb, the role's 24 dp icon at the end of the empty part or, when that
/// is too short, just left of the thumb. Inactive parts surfaceContainerHigh.
/// The output switcher's is the same Material slider smaller ([track] 32,
/// [gap] 4, [thumbHeight] 44) in its own colours.
class PixelPanelSlider extends StatefulWidget {
  const PixelPanelSlider({
    super.key,
    required this.value,
    required this.scheme,
    required this.onChanged,
    required this.onEnd,
    this.icon,
    this.iconBuilder,
    this.enabled = true,
    this.inScrollable = false,
    this.track = 40,
    this.gap = 6,
    this.thumbHeight = 52,
    this.inactiveColor,
    this.iconColor,
    this.activeIconColor,
  });

  final double value;
  final IconData? icon;

  /// Draws the end icon in the colour given, in place of [icon].
  final Widget Function(Color color)? iconBuilder;
  final ColorScheme scheme;
  final bool enabled;

  /// Inside a scrolling list: a press doesn't move the thumb until the
  /// finger goes sideways (or lifts as a tap), so a vertical swipe scrolls
  /// the list, as Compose's Slider waits for its drag in a scrolling column.
  final bool inScrollable;
  final ValueChanged<double> onChanged;
  final VoidCallback onEnd;
  final double track;
  final double gap;
  final double thumbHeight;

  /// The empty part; surfaceContainerHigh when null.
  final Color? inactiveColor;

  /// The icon on the empty part; onSurfaceVariant when null.
  final Color? iconColor;

  /// The icon on the filled part; surfaceContainerHigh when null.
  final Color? activeIconColor;

  @override
  State<PixelPanelSlider> createState() => _PanelSliderState();
}

class _PanelSliderState extends State<PixelPanelSlider>
    with SingleTickerProviderStateMixin {
  static final SpringDescription _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 1500 / (androidAnimatorScale * androidAnimatorScale),
    ratio: 1,
  );

  static const double _thumbWidth = 4;

  /// The icon's square: its centre 20 dp from the end at either size.
  static const double _iconSquare = 40;

  late final AnimationController _shown = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
    value: widget.value,
  );
  int? _pointer;

  /// A sideways drag in [PixelPanelSlider.inScrollable] mode is under way.
  bool _dragging = false;

  /// Android's volume slider: a tick per volume step (15, STREAM_MUSIC's
  /// default) and at either end.
  // VolumeHapticsConfigsProvider's continuous configs: EvolutionX's volume
  // slider hums while dragged (vibrator history), no tick per step.
  final SliderHaptics _haptics = SliderHaptics(
    deltaProgress: 0.02,
    lowerBookend: 0.01,
    upperBookend: 0.99,
  );

  @override
  void didUpdateWidget(PixelPanelSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pointer == null && !_dragging && oldWidget.value != widget.value) {
      _shown.play(
        SpringSimulation(_spring, _shown.value, widget.value, _shown.velocity),
      );
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  void _set(double x) {
    final width = context.size?.width ?? 1;
    final value = ((x - _thumbWidth / 2) / (width - _thumbWidth)).clamp(
      0.0,
      1.0,
    );
    _shown.value = value;
    _haptics.update(value);
    widget.onChanged(value);
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _haptics.end();
    setState(() => _pointer = null);
    widget.onEnd();
  }

  void _dragStart(double x) {
    if (!widget.enabled) return;
    setState(() => _dragging = true);
    _shown.stop();
    _set(x);
  }

  void _dragEnd() {
    if (!_dragging) return;
    _haptics.end();
    setState(() => _dragging = false);
    widget.onEnd();
  }

  @override
  Widget build(BuildContext context) {
    final track = _track(context);
    if (widget.inScrollable) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The thumb starts from where the finger went down, not from where
        // the drag was recognised.
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (details) =>
            _dragStart(details.localPosition.dx),
        onHorizontalDragUpdate: (details) {
          if (_dragging) _set(details.localPosition.dx);
        },
        onHorizontalDragEnd: (_) => _dragEnd(),
        onHorizontalDragCancel: _dragEnd,
        onTapUp: (details) {
          _dragStart(details.localPosition.dx);
          _dragEnd();
        },
        child: track,
      );
    }
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (_pointer != null || !widget.enabled) return;
        setState(() => _pointer = event.pointer);
        _shown.stop();
        _set(event.localPosition.dx);
      },
      onPointerMove: (event) {
        if (event.pointer == _pointer) _set(event.localPosition.dx);
      },
      onPointerUp: _up,
      onPointerCancel: _up,
      child: track,
    );
  }

  Widget _track(BuildContext context) {
    final scheme = widget.scheme;
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _shown,
        builder: (context, _) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final value = _shown.value.clamp(0.0, 1.0);
          final thumbX = value * (w - _thumbWidth) + _thumbWidth / 2;
          // TrackMeasurePolicy: at the end of the empty part while it has
          // room for the icon's square, else just left of the thumb.
          final gap = widget.gap;
          final onInactive = w - (thumbX + gap) > _iconSquare;
          final iconLeft = onInactive
              ? w - _iconSquare
              : thumbX - gap - _iconSquare;
          final iconColor =
              (onInactive
                      ? widget.iconColor ?? scheme.onSurfaceVariant
                      : widget.activeIconColor ?? scheme.surfaceContainerHigh)
                  .withValues(alpha: widget.enabled ? 1 : 0.38);
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _PanelSliderPainter(
                    thumbX: thumbX,
                    scheme: scheme,
                    track: widget.track,
                    gap: gap,
                    thumbHeight: widget.thumbHeight,
                    inactive:
                        widget.inactiveColor ?? scheme.surfaceContainerHigh,
                  ),
                ),
              ),
              Positioned(
                left: math.max(0, iconLeft),
                top: (h - _iconSquare) / 2,
                width: _iconSquare,
                height: _iconSquare,
                child: Center(
                  child:
                      widget.iconBuilder?.call(iconColor) ??
                      Icon(widget.icon, size: 24, color: iconColor),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PanelSliderPainter extends CustomPainter {
  _PanelSliderPainter({
    required this.thumbX,
    required this.scheme,
    required this.track,
    required this.gap,
    required this.thumbHeight,
    required this.inactive,
  });

  final double thumbX;
  final ColorScheme scheme;
  final double track;
  final double gap;
  final double thumbHeight;
  final Color inactive;

  @override
  void paint(Canvas canvas, Size size) {
    const outer = Radius.circular(12);
    const inner = Radius.circular(2);
    final top = (size.height - track) / 2;
    final bottom = top + track;
    final activeRight = thumbX - 2 - gap;
    final inactiveLeft = thumbX + 2 + gap;
    if (activeRight > 0) {
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          0,
          top,
          activeRight,
          bottom,
          topLeft: outer,
          bottomLeft: outer,
          topRight: inner,
          bottomRight: inner,
        ),
        Paint()..color = scheme.primary,
      );
    }
    if (inactiveLeft < size.width) {
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          inactiveLeft,
          top,
          size.width,
          bottom,
          topLeft: inner,
          bottomLeft: inner,
          topRight: outer,
          bottomRight: outer,
        ),
        Paint()..color = inactive,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(thumbX, size.height / 2),
          width: 4,
          height: thumbHeight,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = scheme.primary,
    );
  }

  @override
  bool shouldRepaint(_PanelSliderPainter old) =>
      old.thumbX != thumbX ||
      old.scheme != scheme ||
      old.inactive != inactive ||
      old.track != track;
}

/// EvolutionX's per-app volume panel (`APP_VOLUME_PANEL`), opened from the
/// volume dialog's App Volume button: an M3 bottom sheet with one labelled
/// slider per active PipeWire application stream.
class PixelAppVolumeSheet extends ConsumerStatefulWidget {
  const PixelAppVolumeSheet({
    required this.open,
    required this.scheme,
    required this.onClose,
    super.key,
  });

  final bool open;
  final ColorScheme scheme;
  final VoidCallback onClose;

  @override
  ConsumerState<PixelAppVolumeSheet> createState() =>
      _PixelAppVolumeSheetState();
}

class _PixelAppVolumeSheetState extends ConsumerState<PixelAppVolumeSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheet = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (400 * androidAnimatorScale).round()),
    reverseDuration: Duration(
      milliseconds: (200 * androidAnimatorScale).round(),
    ),
  );
  bool _mounted = false;
  final Map<int, double> _held = <int, double>{};

  @override
  void initState() {
    super.initState();
    _sheet.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() => _mounted = false);
      }
    });
    if (widget.open) _show();
  }

  @override
  void didUpdateWidget(PixelAppVolumeSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open && !oldWidget.open) _show();
    if (!widget.open && oldWidget.open) _sheet.reverse();
  }

  void _show() {
    setState(() => _mounted = true);
    ref.read(appAudioProvider.notifier).refresh();
    _sheet.forward();
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_mounted) return const SizedBox.shrink();
    final scheme = widget.scheme;
    final l10n = context.l10n;
    final padding = MediaQuery.viewPaddingOf(context);
    final appAudio = ref.watch(appAudioProvider);
    final streams = appAudio.streams;

    final sheet = Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(24, 24, 24, 20 + padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'App volume',
            style: TextStyle(
              fontSize: 20,
              height: 26 / 20,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          if (streams.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No apps playing audio',
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ConstrainedBox(
              // 340 dp, less in landscape so the sheet stays on screen:
              // title 26 + 16, bar 20 + 48, padding 24 + 20, the insets.
              constraints: BoxConstraints(
                maxHeight: math.max(
                  80.0,
                  math.min(
                    340.0,
                    MediaQuery.sizeOf(context).height -
                        padding.top -
                        padding.bottom -
                        (24 + 26 + 16 + 20 + 48 + 20),
                  ),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, stream) in streams.indexed) ...[
                      if (i > 0) const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              stream.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                height: 24 / 16,
                                fontWeight: FontWeight.w500,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${((_held[stream.id] ?? (stream.muted ? 0.0 : stream.level)) * 100).round()}%',
                            style: TextStyle(
                              fontSize: 13,
                              height: 18 / 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(
                        height: 52,
                        child: PixelPanelSlider(
                          value:
                              _held[stream.id] ??
                              (stream.muted ? 0.0 : stream.level),
                          icon:
                              (_held[stream.id] ??
                                      (stream.muted ? 0.0 : stream.level)) <=
                                  0
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          scheme: scheme,
                          enabled: true,
                          inScrollable: true,
                          onChanged: (value) {
                            setState(() => _held[stream.id] = value);
                            ref
                                .read(appAudioProvider.notifier)
                                .setVolume(stream.id, value);
                          },
                          onEnd: () {
                            final value = _held.remove(stream.id);
                            setState(() {});
                            if (value != null) {
                              ref
                                  .read(appAudioProvider.notifier)
                                  .commitVolume(stream.id, value);
                            }
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _PillButton(
                  label: l10n.volumePanelDone,
                  filled: true,
                  scheme: scheme,
                  onTap: widget.onClose,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return AnimatedBuilder(
      animation: _sheet,
      builder: (context, child) {
        final forward = _sheet.status != AnimationStatus.reverse;
        final t = forward
            ? AndroidInterpolators.emphasizedDecelerate.transform(_sheet.value)
            : AndroidInterpolators.emphasizedAccelerate.transform(_sheet.value);
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: ShellInputRegion(
                debugLabel: 'App volume scrim',
                active: widget.open,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onClose,
                  child: ColoredBox(
                    color: const Color(0xFF000000).withValues(alpha: 0.32 * t),
                  ),
                ),
              ),
            ),
            _bottomSheetPlace(
              context: context,
              slide: t,
              child: ShellInputRegion(
                debugLabel: 'App volume panel',
                active: widget.open,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: child,
                ),
              ),
            ),
          ],
        );
      },
      child: sheet,
    );
  }
}
