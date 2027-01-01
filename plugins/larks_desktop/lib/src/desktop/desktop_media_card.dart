import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' show ColorScheme, Icons;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/state.dart'
    show audioDevicesProvider, bluetoothProvider;
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/tokens.dart' show ShellText;

import '../phone/notifications/notification_open.dart';
import '../phone/shade/media_output_dialog.dart';
import '../phone/shade/pixel_media_card.dart'
    show MediaActionIcon, mediaCardProvider;
import '../phone/theme/phone_scheme.dart';

/// The player over the taskbar's media chip, laid out as CapivaOS's: a card in
/// the cover's colours on the panel, everything in reach of a mouse.
class DesktopMediaCard extends ConsumerStatefulWidget {
  const DesktopMediaCard({
    super.key,
    required this.visible,
    required this.onDismiss,
    this.onGone,
    this.margin = 14,
  });

  static const Size size = Size(372, 291);

  /// The card without the panel around it.
  static const double height = 263;

  final bool visible;

  /// Closes what the card is in: its application comes forward.
  final VoidCallback onDismiss;

  /// The player ended, or was ended here.
  final VoidCallback? onGone;
  final double margin;

  @override
  ConsumerState<DesktopMediaCard> createState() => _DesktopMediaCardState();
}

class _DesktopMediaCardState extends ConsumerState<DesktopMediaCard> {
  Timer? _clock;
  String _artUrl = '';
  ImageProvider? _art;
  ColorScheme? _artScheme;
  double? _seeking;

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _follow(MprisPlaybackState playback) {
    if (playback.artUrl != _artUrl) {
      _artUrl = playback.artUrl;
      _artScheme = null;
      final uri = Uri.tryParse(_artUrl);
      // Remote art is not fetched from the shell.
      _art = uri != null && _artUrl.isNotEmpty && uri.scheme == 'file'
          ? FileImage(File(uri.toFilePath()))
          : _artUrl.startsWith('/')
          ? FileImage(File(_artUrl))
          : null;
      if (_art != null) unawaited(_loadColors(_artUrl));
    }
    final moving = widget.visible && playback.playing;
    if (moving && _clock == null) {
      _clock = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (_seeking == null) setState(() {});
      });
    } else if (!moving) {
      _clock?.cancel();
      _clock = null;
    }
  }

  Future<void> _loadColors(String url) async {
    final scheme = await phoneMediaArtColorScheme(url);
    if (mounted && url == _artUrl && scheme != null) {
      setState(() => _artScheme = scheme);
    }
  }

  static String _time(Duration time) {
    String two(int n) => n.toString().padLeft(2, '0');
    final hours = time.inHours;
    final rest = '${two(time.inMinutes % 60)}:${two(time.inSeconds % 60)}';
    return hours > 0 ? '$hours:$rest' : rest;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(mediaPlaybackProvider, (_, next) {
      if (widget.visible && !(next.value?.available ?? false)) {
        widget.onGone?.call();
      }
    });
    final playback =
        ref.watch(mediaPlaybackProvider).value ??
        MprisPlaybackState.unavailable();
    _follow(playback);
    final service = ref.read(mediaPlayerServiceProvider);
    final l10n = context.l10n;
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final dark = theme.brightness == Brightness.dark;
    final scheme = _artScheme ?? phoneSchemeOf(context);
    final ink = colors.textPrimary;
    final faint = colors.textSecondary;
    TextStyle text(double size, FontWeight weight, Color color) =>
        theme.text.base.copyWith(
          fontFamily: ShellText.clockFontFamily,
          fontSize: size,
          height: 1.2,
          fontWeight: weight,
          color: color,
        );

    final length = playback.length;
    final position = playback.positionAt(DateTime.now());
    final fraction =
        _seeking ??
        (length > Duration.zero
            ? (position.inMicroseconds / length.inMicroseconds).clamp(0.0, 1.0)
            : 0.0);

    // An Android player has its own buttons instead of MPRIS's shuffle and
    // repeat.
    final customs = List<MprisCustomAction>.of(playback.actions);
    Widget side({
      required String label,
      required IconData icon,
      required bool? on,
      required VoidCallback onTap,
    }) {
      if (on == null && customs.isNotEmpty) {
        final action = customs.removeAt(0);
        return _CardButton(
          label: action.label,
          onTap: () => unawaited(service.invokeAction(action.id)),
          child: MediaActionIcon(pixels: action.icon, color: ink, size: 20),
        );
      }
      return _CardButton(
        label: label,
        onTap: on == null ? null : onTap,
        child: Icon(
          icon,
          size: 22,
          color: on ?? false ? ink : ink.withValues(alpha: 0.3),
        ),
      );
    }

    final loop = playback.loopStatus;
    final shuffle = side(
      label: 'Shuffle',
      icon: Icons.shuffle,
      on: playback.shuffle,
      onTap: () => unawaited(service.setShuffle(!(playback.shuffle ?? false))),
    );
    final repeat = side(
      label: 'Repeat',
      icon: loop == 'Track' ? Icons.repeat_one : Icons.repeat,
      on: loop == null ? null : loop != 'None',
      onTap: () => unawaited(
        service.setLoopStatus(switch (loop) {
          'None' => 'Playlist',
          'Playlist' => 'Track',
          _ => 'None',
        }),
      ),
    );
    Widget skip(
      String label,
      IconData icon,
      bool enabled,
      Future<void> Function() act,
    ) => _CardButton(
      label: label,
      onTap: enabled ? () => unawaited(act()) : null,
      child: Icon(
        icon,
        size: 40,
        color: ink.withValues(alpha: enabled ? 1 : 0.3),
      ),
    );

    final still = MediaQuery.disableAnimationsOf(context);
    final fade = still ? Duration.zero : const Duration(milliseconds: 300);
    return Padding(
      padding: EdgeInsets.all(widget.margin),
      child: AnimatedContainer(
        duration: fade,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: ink.withValues(alpha: 0.08)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primaryFixedDim.withValues(alpha: dark ? 0.3 : 0.16),
              dark
                  ? scheme.tertiaryFixedDim.withValues(alpha: 0.15)
                  : scheme.tertiary.withValues(alpha: 0.2),
            ],
          ),
        ),
        child: Stack(
          children: [
            // CapivaOS's page mark; Larks shows one player at a time.
            Positioned(
              left: 15,
              top: 24,
              width: 18,
              height: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primaryFixed,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Positioned(
              right: 50,
              top: 15,
              height: 24,
              width: 200,
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  playback.identity,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text(12, FontWeight.w400, faint),
                ),
              ),
            ),
            Positioned(
              left: 299,
              top: 9,
              child: _CardButton(
                label: 'Close',
                spot: 22,
                onTap: () {
                  widget.onGone?.call();
                  ref.read(mediaCardProvider.notifier).close();
                },
                child: Icon(Icons.close, size: 16, color: faint),
              ),
            ),
            Positioned(
              left: 15,
              top: 51,
              width: 296,
              height: 101,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: playback.desktopEntry.isEmpty
                    ? null
                    : () {
                        widget.onDismiss();
                        openDesktopEntry(ref, playback.desktopEntry);
                      },
              ),
            ),
            Positioned(
              left: 15,
              top: 51,
              width: 96,
              height: 96,
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: ColoredBox(
                    color: scheme.primaryFixed,
                    child: AnimatedSwitcher(
                      duration: fade,
                      child: switch (_art) {
                        final art? => Image(
                          key: ValueKey(_artUrl),
                          image: art,
                          width: 96,
                          height: 96,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                        null => Center(
                          child: Icon(
                            Icons.music_note,
                            size: 40,
                            color: scheme.onPrimaryFixed,
                          ),
                        ),
                      },
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 127,
              top: 54,
              right: 15,
              child: IgnorePointer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playback.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text(18, FontWeight.w700, ink),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      playback.artistLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text(12, FontWeight.w400, faint),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 127,
              top: 112,
              height: 32,
              child: _Output(
                playback: playback,
                style: text(12, FontWeight.w500, ink),
                dark: dark,
              ),
            ),
            Positioned(
              left: 15,
              right: 15,
              top: 157,
              height: 24,
              child: _Progress(
                fraction: fraction,
                playing: widget.visible && playback.playing && !still,
                color: scheme.primaryFixed,
                track: ink.withValues(alpha: 0.12),
                onSeek: playback.canSeek && length > Duration.zero
                    ? (value) => setState(() => _seeking = value)
                    : null,
                onEnd: (value) {
                  setState(() => _seeking = null);
                  unawaited(service.seekTo(length * value));
                },
              ),
            ),
            Positioned(
              left: 15,
              right: 15,
              top: 177,
              child: IgnorePointer(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _time(_seeking == null ? position : length * fraction),
                      style: text(11, FontWeight.w400, faint),
                    ),
                    if (length > Duration.zero)
                      Text(
                        _time(length),
                        style: text(11, FontWeight.w400, faint),
                      ),
                  ],
                ),
              ),
            ),
            // Their middles are where CapivaOS has them.
            for (final (x, button) in [
              (33.0, shuffle),
              (
                94.0,
                skip(
                  l10n.mediaPrevious,
                  Icons.skip_previous_outlined,
                  playback.canGoPrevious,
                  service.previous,
                ),
              ),
              (
                248.0,
                skip(
                  l10n.mediaNext,
                  Icons.skip_next_outlined,
                  playback.canGoNext,
                  service.next,
                ),
              ),
              (309.0, repeat),
            ])
              Positioned(left: x - 24, top: 196, child: button),
            Positioned(
              left: 137,
              top: 194,
              width: 68,
              height: 52,
              child: Center(
                child: _PlayButton(
                  playing: playback.playing,
                  label: playback.playing ? l10n.mediaPause : l10n.mediaPlay,
                  color: scheme.primaryFixed,
                  ink: scheme.onPrimaryFixed,
                  onTap: () => unawaited(service.playPause()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A 48 px button whose round spot shows under the mouse.
class _CardButton extends StatefulWidget {
  const _CardButton({
    required this.label,
    required this.onTap,
    required this.child,
    this.spot = 36,
  });

  final String label;
  final VoidCallback? onTap;
  final Widget child;
  final double spot;

  @override
  State<_CardButton> createState() => _CardButtonState();
}

class _CardButtonState extends State<_CardButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onTap != null,
    label: widget.label,
    child: MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox.square(
          dimension: widget.spot + (widget.spot > 30 ? 12 : 14),
          child: Center(
            child: SizedBox.square(
              dimension: widget.spot,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.shellColors.textPrimary.withValues(
                    alpha: _hovered && widget.onTap != null ? 0.14 : 0,
                  ),
                ),
                child: OverflowBox(
                  maxWidth: 48,
                  maxHeight: 48,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A circle to play, a wider pill while playing.
class _PlayButton extends StatefulWidget {
  const _PlayButton({
    required this.playing,
    required this.label,
    required this.color,
    required this.ink,
    required this.onTap,
  });

  final bool playing;
  final String label;
  final Color color;
  final Color ink;
  final VoidCallback onTap;

  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    child: MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          width: widget.playing ? 68 : 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              widget.ink.withValues(alpha: _hovered ? 0.17 : 0),
              widget.color,
            ),
            borderRadius: BorderRadius.circular(widget.playing ? 20 : 26),
          ),
          child: Icon(
            widget.playing ? Icons.pause : Icons.play_arrow,
            size: 24,
            color: widget.ink,
          ),
        ),
      ),
    ),
  );
}

/// Where the sound goes; a click opens the list of outputs.
class _Output extends ConsumerWidget {
  const _Output({
    required this.playback,
    required this.style,
    required this.dark,
  });

  final MprisPlaybackState playback;
  final TextStyle style;
  final bool dark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final output = activeMediaOutput(
      ref.watch(audioDevicesProvider),
      ref.watch(bluetoothProvider),
      context.l10n,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) return;
        showMediaOutputDialog(
          ref,
          origin: box.localToGlobal(Offset.zero) & box.size,
          playback: playback,
          dark: dark,
        );
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: style.color!.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.volume_up, size: 14, color: style.color),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  output?.name ?? context.l10n.volumePanelThisPhone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The song so far as a wave that travels while it plays and lies flat when
/// it doesn't.
class _Progress extends StatefulWidget {
  const _Progress({
    required this.fraction,
    required this.playing,
    required this.color,
    required this.track,
    required this.onSeek,
    required this.onEnd,
  });

  final double fraction;
  final bool playing;
  final Color color;
  final Color track;
  final ValueChanged<double>? onSeek;
  final ValueChanged<double> onEnd;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _wave = ValueNotifier<({double phase, double height})>((
    phase: 0,
    height: 0,
  ));
  Duration _last = Duration.zero;
  double? _drag;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _ticker.start();
  }

  @override
  void didUpdateWidget(_Progress old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final height =
        (_wave.value.height + (widget.playing ? 1 : -1) * seconds * 4).clamp(
          0.0,
          1.0,
        );
    _wave.value = (phase: (_wave.value.phase + seconds) % 1, height: height);
    if (!widget.playing && height == 0) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _wave.dispose();
    super.dispose();
  }

  void _seek(Offset local, double width) {
    final value = (local.dx / width).clamp(0.0, 1.0);
    _drag = value;
    widget.onSeek!(value);
  }

  void _finish() {
    if (_drag case final value?) widget.onEnd(value);
    _drag = null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = math.max(1.0, box.maxWidth);
      final seekable = widget.onSeek != null;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: seekable
            ? (details) {
                _seek(details.localPosition, width);
                _finish();
              }
            : null,
        onHorizontalDragStart: seekable
            ? (details) => _seek(details.localPosition, width)
            : null,
        onHorizontalDragUpdate: seekable
            ? (details) => _seek(details.localPosition, width)
            : null,
        onHorizontalDragEnd: (_) => _finish(),
        onHorizontalDragCancel: _finish,
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size(width, box.maxHeight),
            painter: _WavePainter(
              wave: _wave,
              fraction: widget.fraction,
              color: widget.color,
              track: widget.track,
            ),
          ),
        ),
      );
    },
  );
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.wave,
    required this.fraction,
    required this.color,
    required this.track,
  }) : super(repaint: wave);

  final ValueNotifier<({double phase, double height})> wave;
  final double fraction;
  final Color color;
  final Color track;

  static const _length = 28.0;
  static const _swing = 3.5;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final end = size.width * fraction;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(math.min(end + 1.5, size.width - 1.5), middle),
      Offset(size.width - 1.5, middle),
      line..color = track,
    );
    if (end < 3) {
      canvas.drawCircle(Offset(1.5, middle), 1.5, Paint()..color = color);
      return;
    }
    double y(double x) {
      final ends = math.min(x, end - x) / 10;
      final swing = _swing * wave.value.height * ends.clamp(0.0, 1.0);
      return middle +
          math.sin((x / _length - wave.value.phase) * 2 * math.pi) * swing;
    }

    final path = Path()..moveTo(1.5, y(1.5));
    for (var x = 3.0; x < end - 1.5; x += 1.5) {
      path.lineTo(x, y(x));
    }
    path.lineTo(end - 1.5, y(end - 1.5));
    canvas.drawPath(path, line..color = color);
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}
