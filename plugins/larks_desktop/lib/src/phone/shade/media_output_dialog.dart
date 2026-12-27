import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart' show ShellPaletteStyle;
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';

import '../theme/phone_scheme.dart';
import '../volume/pixel_volume_panel.dart' show PixelPanelSlider;
import 'bluetooth_device_art.dart';
import 'quick_settings_dialogs.dart'
    show QsDialogClose, showQuickSettingsDialog;
import 'shade_launch.dart' show openPhoneSettingsFromShade;

// Android 16's output switcher (SystemUI media/dialog: MediaOutputDialog-
// Delegate, MediaOutputAdapter, media_output_dialog.xml), measured against
// the Android 17 emulator: the song (album art, title, artist) when media
// plays, "Connect Device", the output that plays with its volume slider,
// the others under "Speakers & Displays", and Done.

/// Where audio can play, as SettingsLib names it (PhoneMediaDevice,
/// BluetoothMediaDevice) with DeviceIconUtil's icon.
class MediaOutput {
  const MediaOutput({
    required this.sink,
    required this.name,
    required this.icon,
  });

  /// PipeWire's sink.
  final AudioOutputDevice sink;
  final String name;

  /// An SVG drawn white, tinted where it is used.
  final String icon;

  bool get active => sink.active;
}

/// The outputs that can play now, the playing one first.
List<MediaOutput> mediaOutputs(
  AudioDevicesState audio,
  BluetoothState bluetooth,
  AppLocalizations l10n,
) {
  final outputs = <MediaOutput>[
    for (final sink in audio.devices)
      if (sink.available) _outputFor(sink, bluetooth, l10n),
  ];
  return [
    ...outputs.where((o) => o.active),
    ...outputs.where((o) => !o.active),
  ];
}

/// The output that plays, or "This phone" while nothing is known.
MediaOutput? activeMediaOutput(
  AudioDevicesState audio,
  BluetoothState bluetooth,
  AppLocalizations l10n,
) {
  final sink = audio.activeDevice;
  return sink == null ? null : _outputFor(sink, bluetooth, l10n);
}

MediaOutput _outputFor(
  AudioOutputDevice sink,
  BluetoothState bluetooth,
  AppLocalizations l10n,
) {
  final name = sink.name;
  // `bluez_output.AA_BB_CC_DD_EE_FF.1`.
  if (name.startsWith('bluez_output.')) {
    final address = name.split('.')[1].replaceAll('_', ':');
    final device = bluetooth.devices
        .where((d) => d.address.toUpperCase() == address.toUpperCase())
        .firstOrNull;
    return MediaOutput(
      sink: sink,
      name: device == null || device.name.isEmpty
          ? sink.description
          : device.name,
      icon: btIconFor(device?.icon ?? 'audio-headphones'),
    );
  }
  final lower = name.toLowerCase();
  if (lower.contains('speaker')) {
    return MediaOutput(
      sink: sink,
      name: l10n.volumePanelThisPhone,
      icon: _icSmartphone,
    );
  }
  if (lower.contains('headphone') || lower.contains('headset')) {
    return MediaOutput(
      sink: sink,
      name: l10n.mediaOutputWiredHeadphone,
      icon: _icHeadphone,
    );
  }
  if (lower.contains('hdmi') || lower.contains('displayport')) {
    return MediaOutput(
      sink: sink,
      name: l10n.mediaOutputExternalDevice,
      icon: _icExternalDisplay,
    );
  }
  return MediaOutput(sink: sink, name: sink.description, icon: _icSpeaker);
}

/// The switcher's colours from the album art, as Android's media player
/// opens it (WallpaperColors.fromBitmap, then monet's tonal spot from the
/// scored seed); null without local art.
Future<ColorScheme?> mediaOutputArtScheme(
  String artUrl, {
  required bool dark,
}) async {
  final path = mediaArtPath(artUrl);
  if (path == null) return null;
  return pictureScheme(
    path,
    dark ? 'tonal-dark' : 'tonal-light',
    (seed) => phoneColorScheme(
      phoneDynamicScheme(Color(seed), ShellPaletteStyle.tonalSpot, dark: dark),
    ),
  );
}

/// Opens the switcher from the media player's chip at [origin], in the
/// colours of [playback]'s art (MediaOutputDialogManager with the
/// package's token), the system's without art.
Future<void> showMediaOutputDialog(
  WidgetRef ref, {
  required Rect origin,
  required MprisPlaybackState playback,
  required bool dark,
}) async {
  final scheme = await mediaOutputArtScheme(playback.artUrl, dark: dark);
  showQuickSettingsDialog(
    ref,
    keyName: 'media-output',
    debugLabel: 'Output switcher',
    origin: origin,
    surfaceColor: scheme?.surfaceContainer,
    radius: MediaOutputDialog.radius,
    builder: (close) => Builder(
      builder: (context) => MediaOutputDialog(
        close: close,
        scheme: scheme ?? phoneSchemeOf(context),
        playback: playback,
        onConnectDevice: () {
          openPhoneSettingsFromShade(ref, 'bluetooth');
          close.now();
        },
      ),
    ),
  );
}

/// A local file for the art's URL; remote art is not fetched.
String? mediaArtPath(String url) {
  if (url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  if (uri.scheme == 'file') return uri.toFilePath();
  if (uri.scheme.isEmpty && url.startsWith('/')) return url;
  return null;
}

final _mediaRoleProvider = StreamProvider.autoDispose<List<AudioRoleLevel>>((
  ref,
) {
  final audio = ref.watch(audioServiceProvider);
  audio.requestRoles();
  return audio.roleStates;
});

/// The switcher's card. [scheme] is the album art's or the system's;
/// [playback] puts the song at the top (includePlaybackAndAppMetadata).
class MediaOutputDialog extends ConsumerStatefulWidget {
  const MediaOutputDialog({
    super.key,
    required this.close,
    required this.scheme,
    required this.onConnectDevice,
    this.playback,
  });

  final QsDialogClose close;
  final ColorScheme scheme;
  final MprisPlaybackState? playback;

  /// "Connect Device": Bluetooth pairing in Phone Settings.
  final VoidCallback onConnectDevice;

  /// media_output_dialog_corner_radius.
  static const double radius = 20;

  @override
  ConsumerState<MediaOutputDialog> createState() => _MediaOutputDialogState();
}

class _MediaOutputDialogState extends ConsumerState<MediaOutputDialog> {
  /// The output asked for, until the system reports it playing.
  String? _switching;

  /// The level the finger set, until the system reports it back.
  double? _held;
  Timer? _release;

  @override
  void initState() {
    super.initState();
    ref.read(audioServiceProvider).requestOutputDevices();
  }

  @override
  void dispose() {
    _release?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = widget.scheme;
    final audio = ref.watch(audioDevicesProvider);
    final bluetooth = ref.watch(bluetoothProvider);
    final outputs = mediaOutputs(audio, bluetooth, l10n);
    if (_switching != null &&
        outputs.any((o) => o.active && o.sink.name == _switching)) {
      _switching = null;
    }
    final roles = ref.watch(_mediaRoleProvider).value ?? const [];
    final media = roles.where((r) => r.role == AudioRole.media).firstOrNull;
    final selected = outputs.where((o) => o.active).toList();
    final others = outputs.where((o) => !o.active).toList();
    return DefaultTextStyle.merge(
      style: TextStyle(color: scheme.onSurface),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _header(scheme),
          // The quick access shelf: "Connect Device".
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _ConnectButton(
                scheme: scheme,
                label: l10n.mediaOutputConnectDevice,
                onTap: widget.onConnectDevice,
              ),
            ),
          ),
          Flexible(
            child: ConstrainedBox(
              // media_output_dialog_list_max_height.
              constraints: const BoxConstraints(maxHeight: 355),
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final output in selected)
                      _selectedRow(output, media, scheme),
                    if (others.isNotEmpty)
                      _GroupDivider(
                        title: l10n.mediaOutputSpeakersAndDisplays,
                        scheme: scheme,
                      ),
                    for (final output in others)
                      _OutputRow(
                        output: output,
                        scheme: scheme,
                        connecting: _switching == output.sink.name,
                        onTap: () {
                          setState(() => _switching = output.sink.name);
                          ref
                              .read(audioDevicesProvider.notifier)
                              .select(output.sink.name);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _DoneButton(
                scheme: scheme,
                label: l10n.quickSettingsDone,
                onTap: widget.close.call,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// media_metadata_section: 16 dp around the 72 dp art (16 dp corners),
  /// the title (16 sp) and artist (14 sp); only its padding without media.
  Widget _header(ColorScheme scheme) {
    final playback = widget.playback;
    if (playback == null) return const SizedBox(height: 32);
    final path = mediaArtPath(playback.artUrl);
    final artist = playback.artists.join(', ');
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: <Widget>[
          if (path != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(
                File(path),
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.square(dimension: 72),
              ),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  playback.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    height: 24 / 16,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface,
                  ),
                ),
                if (artist.isNotEmpty)
                  Text(
                    artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      color: scheme.onSurface,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The output that plays: its name (title medium, emphasized) in a 48 dp
  /// row and the volume slider under it, its icon at the slider's end.
  Widget _selectedRow(
    MediaOutput output,
    AudioRoleLevel? media,
    ColorScheme scheme,
  ) {
    final level = media == null ? 0.0 : (media.muted ? 0.0 : media.level);
    final value = _held ?? level;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                output.name,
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
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: SizedBox(
              height: 44,
              child: PixelPanelSlider(
                value: value,
                scheme: scheme,
                track: 32,
                gap: 4,
                thumbHeight: 44,
                inactiveColor: scheme.secondaryContainer,
                iconColor: scheme.onSurface,
                activeIconColor: scheme.onPrimary,
                enabled: media != null,
                iconBuilder: (color) => value <= 0
                    ? Icon(Icons.volume_off_outlined, size: 20, color: color)
                    : SvgPicture.string(
                        output.icon,
                        width: 20,
                        height: 20,
                        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                      ),
                onChanged: (level) {
                  _release?.cancel();
                  setState(() => _held = level);
                  ref
                      .read(audioServiceProvider)
                      .applyRole(AudioRole.media, (level * 100).round());
                },
                onEnd: () {
                  _release = Timer(const Duration(milliseconds: 300), () {
                    if (mounted) setState(() => _held = null);
                  });
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// media_output_list_item_group_divider: 40 dp, label large emphasized in
/// primary.
class _GroupDivider extends StatelessWidget {
  const _GroupDivider({required this.title, required this.scheme});

  final String title;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          title,
          style: TextStyle(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w600,
            color: scheme.primary,
          ),
        ),
      ),
    ),
  );
}

/// An output that does not play: its 24 dp icon in a 48 dp square, 4 dp,
/// its name (title small); a tap moves the audio there, a spinner while it
/// does.
class _OutputRow extends StatefulWidget {
  const _OutputRow({
    required this.output,
    required this.scheme,
    required this.connecting,
    required this.onTap,
  });

  final MediaOutput output;
  final ColorScheme scheme;
  final bool connecting;
  final VoidCallback onTap;

  @override
  State<_OutputRow> createState() => _OutputRowState();
}

class _OutputRowState extends State<_OutputRow> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = widget.scheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Semantics(
        button: true,
        label: widget.output.name,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: widget.connecting ? null : widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: _pressed
                  ? scheme.onSurface.withValues(alpha: 0.10)
                  : const Color(0x00000000),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: <Widget>[
                SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: SvgPicture.string(
                      widget.output.icon,
                      width: 24,
                      height: 24,
                      colorFilter: ColorFilter.mode(
                        scheme.onSurface,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    widget.output.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (widget.connecting) ...[
                  const SizedBox(width: 4),
                  SizedBox.square(
                    dimension: 48,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: _Spinner(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// progressBarStyleSmallTitle: an indeterminate ring.
class _Spinner extends StatefulWidget {
  const _Spinner({required this.color});

  final Color color;

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turn,
    child: CustomPaint(painter: _ArcPainter(widget.color)),
  );
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1.5);
    canvas.drawArc(
      rect,
      0,
      4.2,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.color != color;
}

/// MediaOutput.Dialog.QuickAccessButton: an outlined M3 button 32 dp tall,
/// 8 dp corners, the 18 dp "+" in primary, label large in onSurfaceVariant.
class _ConnectButton extends StatelessWidget {
  const _ConnectButton({
    required this.scheme,
    required this.label,
    required this.onTap,
  });

  final ColorScheme scheme;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsetsDirectional.only(start: 8, end: 12),
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.add_rounded, size: 18, color: scheme.primary),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Widget.Dialog.Button: filled primary, 36 dp.
class _DoneButton extends StatelessWidget {
  const _DoneButton({
    required this.scheme,
    required this.label,
    required this.onTap,
  });

  final ColorScheme scheme;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(18),
        ),
        // A Row keeps the pill as wide as its label.
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w500,
                color: scheme.onPrimary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// SettingsLib ic_smartphone.
const String _icSmartphone =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M17,1.01L7,1c-1.1,0 -2,0.9 -2,2v18c0,1.1 0.9, 2 2,2h10c1.1,0 2,-0.9 2,-2L19,3c0,-1.1 -0.9,-1.99 -2,-1.99zM17, 21L7,21v-1h10v1zM17,18L7,18L7,6h10v12zM7,4L7,3h10v1L7,4z"/></svg>';

/// SettingsLib ic_headphone.
const String _icHeadphone =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M19,15v3c0,0.55 -0.45,1 -1,1h-1v-4h2M7,15v4H6c-0.55, 0 -1,-0.45 -1,-1v-3h2m5,-13c-4.97,0 -9,4.03 -9,9v7c0,1.66 1.34,3 3,3h3v-8H5v-2c0, -3.87 3.13,-7 7,-7s7,3.13 7,7v2h-4v8h3c1.66,0 3,-1.34 3,-3v-7c0,-4.97 -4.03, -9 -9,-9z"/></svg>';

/// SettingsLib ic_external_display.
const String _icExternalDisplay =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M0,0.307h24v24h-24z"/><path fill="#fff" d="M8,21.307V19.307H10V17.307H4C3.45,17.307 2.975,17.115 2.575,16.732C2.192,16.332 2,15.857 2,15.307V5.307C2,4.757 2.192,4.29 2.575,3.907C2.975,3.507 3.45,3.307 4,3.307H20C20.55,3.307 21.017,3.507 21.4,3.907C21.8,4.29 22,4.757 22,5.307V15.307C22,15.857 21.8,16.332 21.4,16.732C21.017,17.115 20.55,17.307 20,17.307H14V19.307H16V21.307H8ZM4,15.307H20V5.307H4V15.307ZM4,15.307V5.307V15.307Z"/></svg>';

/// SettingsLib ic_media_speaker_device.
const String _icSpeaker =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M17,2L7,2c-1.1,0 -2,0.9 -2,2v16c0,1.1 0.9,1.99 2,1.99L17, 22c1.1,0 2,-0.9 2,-2L19,4c0,-1.1 -0.9,-2 -2,-2zM7,20L7,4h10v16L7,20zM12,9c1.1,0 2, -0.9 2,-2s-0.9,-2 -2,-2c-1.11,0 -2,0.9 -2,2s0.89,2 2,2zM12,11c-2.21,0 -4,1.79 -4, 4s1.79,4 4,4 4,-1.79 4,-4 -1.79,-4 -4,-4zM12,17c-1.1,0 -2,-0.9 -2,-2s0.9,-2 2,-2 2, 0.9 2,2 -0.9,2 -2,2z"/></svg>';
