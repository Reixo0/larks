import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart'
    show AnimatedIcon, AnimatedIcons, ColorScheme, Icons;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_flutter_sdk/rendering.dart' show AppIconImage;
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:larks_flutter_sdk/state.dart'
    show audioDevicesProvider, bluetoothProvider;
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/tokens.dart' show ShellText;
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/motion/android_motion.dart' show androidDuration;
import '../../core/state/reference_shell_controller.dart';
import '../state/unlock_then.dart';
import '../theme/phone_scheme.dart';
import 'media_output_dialog.dart';
import '../notifications/notification_media.dart';
import '../notifications/notification_open.dart';

/// What the shade's media player shows: the current player, or Android's
/// resume player after a resumable app's player went away (AOSP
/// MediaDataProcessor.convertToResumePlayer: only a play button, kept in the
/// full quick settings for [MediaCardNotifier.resumeFor], remembered across
/// restarts as MediaResumeListener does), and whether the quick tiles and
/// the lock screen show it (AOSP `active`: while it plays and for ten
/// minutes after a pause; never a resume player).
@immutable
class MediaCardState {
  const MediaCardState({
    required this.playback,
    required this.live,
    required this.active,
  });

  final MprisPlaybackState playback;

  /// The player still exists; false for a resume player.
  final bool live;
  final bool active;
}

final mediaCardProvider = NotifierProvider<MediaCardNotifier, MediaCardState?>(
  MediaCardNotifier.new,
);

class MediaCardNotifier extends Notifier<MediaCardState?> {
  /// AOSP PAUSED_MEDIA_TIMEOUT.
  static const Duration inactiveAfter = Duration(minutes: 10);

  /// AOSP RESUME_MEDIA_TIMEOUT.
  static const Duration resumeFor = Duration(days: 2);

  Timer? _timer;
  Timer? _expiry;

  /// What the saved resume player last held, so it is written only when
  /// the song changes.
  String _saved = '';

  @override
  MediaCardState? build() {
    ref.onDispose(() {
      _timer?.cancel();
      _expiry?.cancel();
    });
    ref.listen<AsyncValue<MprisPlaybackState>>(
      mediaPlaybackProvider,
      (_, next) => _update(next.value),
    );
    final playback = ref.read(mediaPlaybackProvider).value;
    if (playback == null || !playback.available) return _loadResume();
    _remember(playback);
    return MediaCardState(
      playback: playback,
      live: true,
      active: playback.playing,
    );
  }

  void _update(MprisPlaybackState? playback) {
    final previous = state;
    if (playback == null || !playback.available) {
      _timer?.cancel();
      _timer = null;
      if (previous == null || !previous.live) return;
      // AOSP handlePossibleRemoval: a resumable app's player becomes a
      // resume player; any other is removed.
      if (previous.playback.resumable &&
          previous.playback.androidPackage.isNotEmpty) {
        state = _resumeCard(previous.playback);
        _expireAt(DateTime.now().add(resumeFor));
      } else {
        state = null;
      }
      return;
    }
    _expiry?.cancel();
    _expiry = null;
    var active = previous?.live == true && previous!.active;
    if (playback.playing) {
      _timer?.cancel();
      _timer = null;
      active = true;
    } else if (active && _timer == null) {
      _timer = Timer(inactiveAfter, () {
        _timer = null;
        final current = state;
        if (current == null) return;
        state = MediaCardState(
          playback: current.playback,
          live: current.live,
          active: false,
        );
      });
    }
    _remember(playback);
    state = MediaCardState(playback: playback, live: true, active: active);
  }

  MediaCardState _resumeCard(MprisPlaybackState playback) => MediaCardState(
    playback: playback.copyWith(
      status: MprisPlaybackStatus.paused,
      position: Duration.zero,
      actions: const <MprisCustomAction>[],
    ),
    live: false,
    active: false,
  );

  void _expireAt(DateTime at) {
    _expiry?.cancel();
    final left = at.difference(DateTime.now());
    if (left <= Duration.zero) {
      _forget();
      return;
    }
    _expiry = Timer(left, _forget);
  }

  void _forget() {
    _expiry?.cancel();
    _expiry = null;
    if (state?.live == false) state = null;
    _saved = '';
    try {
      final file = _resumeFile();
      if (file != null && file.existsSync()) file.deleteSync();
    } on Object {
      // Nothing to forget.
    }
  }

  /// AOSP's long press → Hide on a resume player.
  void dismiss() {
    if (state?.live == false) _forget();
  }

  /// The X of the desktop's card: stops the player, and leaves no resume
  /// player behind.
  void close() {
    if (state?.live == false) return _forget();
    _timer?.cancel();
    _timer = null;
    state = null;
    _forget();
    unawaited(ref.read(mediaPlayerServiceProvider).dismiss());
  }

  /// Plays a resume player's app again; a player that is not Android's
  /// opens its app instead.
  void resume() {
    final playback = state?.playback;
    if (playback == null || state!.live) return;
    unawaited(
      ref.read(mediaPlayerServiceProvider).resume(playback.androidPackage),
    );
  }

  // ---- The resume player across restarts (MediaResumeListener). ----

  static Directory? _stateDir() {
    final env = Platform.environment;
    final home = env['HOME'];
    final base =
        env['XDG_STATE_HOME'] ?? (home == null ? null : '$home/.local/state');
    return base == null ? null : Directory('$base/larks/media-resume');
  }

  static File? _resumeFile() {
    final dir = _stateDir();
    return dir == null ? null : File('${dir.path}/player.json');
  }

  /// Saves a resumable player so it comes back as a resume player after a
  /// restart; its artwork is copied, since the player deletes its own.
  void _remember(MprisPlaybackState playback) {
    if (!playback.resumable || playback.androidPackage.isEmpty) return;
    final key = [
      playback.androidPackage,
      playback.title,
      playback.artistLabel,
      playback.artUrl,
    ].join('\n');
    if (key == _saved) return;
    _saved = key;
    unawaited(_write(playback));
  }

  Future<void> _write(MprisPlaybackState playback) async {
    try {
      final dir = _stateDir();
      if (dir == null) return;
      await dir.create(recursive: true);
      var art = '';
      final source = Uri.tryParse(playback.artUrl);
      if (source != null && source.scheme == 'file') {
        final from = File(source.toFilePath());
        if (await from.exists()) {
          // A new name per song: image caches never show an old one.
          final name = 'art-${DateTime.now().millisecondsSinceEpoch}.jpg';
          await from.copy('${dir.path}/$name');
          art = Uri.file('${dir.path}/$name').toString();
          await for (final old in dir.list()) {
            if (old is File &&
                old.path.contains('/art-') &&
                !old.path.endsWith(name)) {
              await old.delete();
            }
          }
        }
      }
      final json = jsonEncode(<String, Object>{
        'package': playback.androidPackage,
        'identity': playback.identity,
        'desktopEntry': playback.desktopEntry,
        'title': playback.title,
        'artists': playback.artists,
        'album': playback.album,
        'artUrl': art,
        'appIcon': base64Encode(playback.appIcon),
        'savedAt': DateTime.now().millisecondsSinceEpoch,
      });
      final file = File('${dir.path}/player.json.partial');
      await file.writeAsString(json, flush: true);
      await file.rename('${dir.path}/player.json');
    } on Object {
      // The resume player is a convenience; playing goes on without it.
    }
  }

  MediaCardState? _loadResume() {
    try {
      final file = _resumeFile();
      if (file == null || !file.existsSync()) return null;
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      final saved = DateTime.fromMillisecondsSinceEpoch(
        (json['savedAt'] as num?)?.toInt() ?? 0,
      );
      final until = saved.add(resumeFor);
      if (!until.isAfter(DateTime.now())) {
        file.deleteSync();
        return null;
      }
      final package = json['package'] as String? ?? '';
      if (package.isEmpty) return null;
      final playback = MprisPlaybackState(
        serviceName: 'org.mpris.MediaPlayer2.larksdroid_resume',
        identity: json['identity'] as String? ?? '',
        title: json['title'] as String? ?? '',
        artists: [
          for (final artist in json['artists'] as List? ?? const <Object>[])
            if (artist is String) artist,
        ],
        album: json['album'] as String? ?? '',
        artUrl: json['artUrl'] as String? ?? '',
        length: Duration.zero,
        position: Duration.zero,
        observedAt: DateTime.now(),
        status: MprisPlaybackStatus.paused,
        canGoNext: false,
        canGoPrevious: false,
        canPlay: true,
        canPause: false,
        desktopEntry: json['desktopEntry'] as String? ?? '',
        appIcon: base64Decode(json['appIcon'] as String? ?? ''),
        androidPackage: package,
        resumable: true,
      );
      _expiry = Timer(until.difference(DateTime.now()), _forget);
      return MediaCardState(playback: playback, live: false, active: false);
    } on Object {
      return null;
    }
  }
}

/// The media player of Android's quick settings (SystemUI MediaControlPanel /
/// `media_session_view`), measured from EvolutionX at 2.925 px/dp: 184 dp
/// tall, the album art under a scrim, colours from the art.
class PixelMediaCard extends ConsumerStatefulWidget {
  const PixelMediaCard({super.key});

  static const double height = 184;

  /// The gap above the card, under the tiles.
  static const double gap = 8;

  @override
  ConsumerState<PixelMediaCard> createState() => _PixelMediaCardState();
}

/// The card's colours: Android 17 `ColorScheme(art, light, CONTENT)`
/// (`SPEC_2026`); defaults come from the phone's Monet scheme
/// (`ColorSchemeTransition`: `system_on_surface_light`, `system_primary_dark`,
/// `system_on_primary_dark`).
class _MediaColors {
  const _MediaColors({
    required this.scrim,
    required this.button,
    required this.onButton,
  });

  factory _MediaColors.defaults(ColorScheme scheme) => _MediaColors(
    scrim: scheme.mediaBackgroundDefault,
    button: scheme.mediaPrimaryDefault,
    onButton: scheme.mediaOnPrimaryDefault,
  );

  final Color scrim;
  final Color button;
  final Color onButton;
}

class _PixelMediaCardState extends ConsumerState<PixelMediaCard>
    with SingleTickerProviderStateMixin {
  // A ticker, not a timer: it stops while the shade is closed (TickerMode).
  late final Ticker _tick = createTicker(_onTick);
  Duration _shown = Duration.zero;
  String _artUrl = '';
  ImageProvider? _art;
  _MediaColors? _colors;

  /// A seek drag in progress, as a fraction of the track.
  double? _seeking;

  final _cardKey = GlobalKey();
  final _ripples = GlobalKey<_CardRipplesState>();

  /// AOSP plays a touch ripple from every button the user taps.
  void _rippleFrom(BuildContext button) {
    final box = button.findRenderObject();
    final card = _cardKey.currentContext?.findRenderObject();
    if (box is! RenderBox || card is! RenderBox) return;
    final centre = box.localToGlobal(box.size.center(Offset.zero));
    _ripples.currentState?.play(card.globalToLocal(centre));
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  void _follow(MprisPlaybackState playback) {
    if (playback.artUrl != _artUrl) {
      _artUrl = playback.artUrl;
      _art = _imageFor(_artUrl);
      _colors = null;
      if (_art != null) unawaited(_loadColors(_artUrl));
    }
    // The position moves while it plays.
    final ticking = playback.playing && playback.length > Duration.zero;
    if (ticking && !_tick.isActive) {
      _shown = Duration.zero;
      _tick.start();
    } else if (!ticking && _tick.isActive) {
      _tick.stop();
    }
  }

  void _onTick(Duration elapsed) {
    if (elapsed - _shown < const Duration(milliseconds: 250)) return;
    _shown = elapsed;
    if (_seeking == null) setState(() {});
  }

  static ImageProvider? _imageFor(String url) {
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    if (uri.scheme == 'file') return FileImage(File(uri.toFilePath()));
    if (uri.scheme.isEmpty && url.startsWith('/')) return FileImage(File(url));
    // Remote art is not fetched from the shell.
    return null;
  }

  Future<void> _loadColors(String url) async {
    final scheme = await phoneMediaArtColorScheme(url);
    if (!mounted || url != _artUrl || scheme == null) return;
    setState(() {
      _colors = _MediaColors(
        scrim: scheme.onSurface,
        button: scheme.primaryFixed,
        onButton: scheme.onPrimaryFixed,
      );
    });
  }

  void _open() {
    final entry = ref.read(mediaCardProvider)?.playback.desktopEntry ?? '';
    if (entry.isEmpty) return;
    // Over the lock screen the app opens after the unlock.
    ref.read(unlockThenProvider.notifier).run(() {
      ref.read(referenceShellProvider.notifier).closeQuickSettings();
      openDesktopEntry(ref, entry);
    });
  }

  @override
  Widget build(BuildContext context) {
    final card = ref.watch(mediaCardProvider);
    final live = card?.live ?? false;
    final playback = card?.playback ?? MprisPlaybackState.unavailable();
    final mediaWaveform = ref.watch(
      shellSettingsProvider.select((s) => s.quickSettings.mediaWaveform),
    );
    final mediaSquiggle = ref.watch(
      shellSettingsProvider.select((s) => s.quickSettings.mediaSquiggle),
    );
    final compactMedia = ref.watch(
      shellSettingsProvider.select((s) => s.quickSettings.compactMedia),
    );
    _follow(playback);
    final service = ref.read(mediaPlayerServiceProvider);
    final colors = _colors ?? _MediaColors.defaults(phoneSchemeOf(context));
    final length = playback.length;
    final position = playback.positionAt(DateTime.now());
    // A resume player's seek bar is empty (SeekBarViewModel.clearController).
    final fraction = !live
        ? 0.0
        : _seeking ??
              (length > Duration.zero
                  ? (position.inMicroseconds / length.inMicroseconds).clamp(
                      0.0,
                      1.0,
                    )
                  : 0.0);

    // AOSP fills a missing previous or next with the app's own buttons,
    // then the two custom slots.
    final customs = live
        ? List<MprisCustomAction>.of(playback.actions)
        : <MprisCustomAction>[];
    Widget custom() {
      if (customs.isEmpty) return const SizedBox(width: 48, height: 48);
      final action = customs.removeAt(0);
      return _MediaButton(
        tooltip: action.label,
        ripple: _rippleFrom,
        onTap: () => unawaited(service.invokeAction(action.id)),
        child: MediaActionIcon(pixels: action.icon),
      );
    }

    final previous = live && playback.canGoPrevious
        ? _MediaButton(
            tooltip: 'Previous',
            ripple: _rippleFrom,
            onTap: () => unawaited(service.previous()),
            child: const Icon(
              Icons.skip_previous_rounded,
              size: 24,
              color: Color(0xFFFFFFFF),
            ),
          )
        : custom();
    final next = live && playback.canGoNext
        ? _MediaButton(
            tooltip: 'Next',
            ripple: _rippleFrom,
            onTap: () => unawaited(service.next()),
            child: const Icon(
              Icons.skip_next_rounded,
              size: 24,
              color: Color(0xFFFFFFFF),
            ),
          )
        : custom();
    final slot3 = custom();
    final slot4 = custom();

    final art = _art;
    return HoldDetector(
      behavior: HitTestBehavior.opaque,
      onTap: playback.desktopEntry.isEmpty ? null : _open,
      onLongPress: live ? null : ref.read(mediaCardProvider.notifier).dismiss,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          key: _cardKey,
          height: compactMedia ? 112 : PixelMediaCard.height,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // AOSP cross-fades a new artwork (TransitionDrawable, 333 ms).
              AnimatedSwitcher(
                duration: androidDuration(333),
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: <Widget>[...previous, ?current],
                ),
                child: art == null
                    ? const SizedBox.expand(key: ValueKey<String>(''))
                    : Image(
                        key: ValueKey<String>(_artUrl),
                        image: art,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
              ),
              // AOSP: a radial scrim of the scheme's onSurface over the art.
              AnimatedContainer(
                duration: androidDuration(333),
                decoration: BoxDecoration(
                  color: art == null ? colors.scrim : null,
                  gradient: art == null
                      ? null
                      : RadialGradient(
                          radius: 1.1,
                          colors: <Color>[
                            colors.scrim.withValues(alpha: 0.65),
                            colors.scrim.withValues(alpha: 0.75),
                          ],
                        ),
                ),
              ),
              _CardRipples(key: _ripples, color: colors.button),
              Positioned(
                left: 16,
                top: 16,
                width: 24,
                height: 24,
                child: _PlayerIcon(playback: playback, colors: colors),
              ),
              Positioned(
                right: 16,
                top: 15,
                height: 23,
                // AOSP disables the output switcher of a resume player.
                child: IgnorePointer(
                  ignoring: !live,
                  child: Opacity(
                    opacity: live ? 1 : 0.38,
                    child: _OutputChip(colors: colors, playback: playback),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16 + 23 + 58,
                top: compactMedia ? 52 : 78,
                child: _SongText(
                  title: playback.title,
                  artist: playback.artistLabel,
                ),
              ),
              Positioned(
                right: 23,
                top: compactMedia ? 50 : 75,
                width: 58,
                height: 40,
                child: Builder(
                  builder: (pill) => _PlayPill(
                    playing: playback.playing,
                    colors: colors,
                    // A resume player plays its app again (AOSP's resume
                    // action); without an Android app behind it, it opens.
                    onTap: live
                        ? () {
                            _rippleFrom(pill);
                            unawaited(service.playPause());
                          }
                        : playback.androidPackage.isNotEmpty
                        ? () {
                            _rippleFrom(pill);
                            ref.read(mediaCardProvider.notifier).resume();
                          }
                        : playback.desktopEntry.isEmpty
                        ? () {}
                        : _open,
                  ),
                ),
              ),
              if (!compactMedia)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 48,
                  child: Row(
                    children: <Widget>[
                      previous,
                      const SizedBox(width: 15),
                      // A resume player has no seek bar.
                      if (!live)
                        const Spacer()
                      else
                        Expanded(
                          child: WaveformSeekBar(
                            fraction: fraction,
                            enabled:
                                live &&
                                playback.canSeek &&
                                length > Duration.zero,
                            playing: live && playback.playing,
                            waveform: mediaWaveform,
                            squiggle: mediaSquiggle,
                            color: colors.button,
                            onChanged: (value) =>
                                setState(() => _seeking = value),
                            onEnd: (value) {
                              setState(() => _seeking = null);
                              unawaited(
                                service.seekTo(
                                  Duration(
                                    microseconds:
                                        (length.inMicroseconds * value).round(),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      const SizedBox(width: 16),
                      next,
                      slot3,
                      slot4,
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The player's app icon: Android shows the app's small icon (white on
/// clear) tinted with the player's colour; without one, the desktop entry's.
class _PlayerIcon extends ConsumerWidget {
  const _PlayerIcon({required this.playback, required this.colors});

  final MprisPlaybackState playback;
  final _MediaColors colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (playback.appIcon.isNotEmpty) {
      return MediaActionIcon(
        pixels: playback.appIcon,
        color: colors.button,
        size: 24,
      );
    }
    if (playback.desktopEntry.isEmpty && playback.identity.isEmpty) {
      return const SizedBox.shrink();
    }
    final path = ref.watch(
      notificationIconPathProvider(
        NotificationIconRequest(
          appIcon: '',
          desktopEntry: playback.desktopEntry,
          appName: playback.identity,
        ),
      ),
    );
    return AppIconImage(iconPath: path.value);
  }
}

/// The output switcher's chip: where audio plays (its icon and name); a
/// tap opens the switcher in the art's colours.
class _OutputChip extends ConsumerWidget {
  const _OutputChip({required this.colors, required this.playback});

  final _MediaColors colors;
  final MprisPlaybackState playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final output = activeMediaOutput(
      ref.watch(audioDevicesProvider),
      ref.watch(bluetoothProvider),
      l10n,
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
          dark: phoneSchemeOf(context).brightness == Brightness.dark,
        );
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.button,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (output == null)
                Icon(
                  Icons.phone_android_rounded,
                  size: 14,
                  color: colors.onButton,
                )
              else
                SvgPicture.string(
                  output.icon,
                  width: 14,
                  height: 14,
                  colorFilter: ColorFilter.mode(
                    colors.onButton,
                    BlendMode.srcIn,
                  ),
                ),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(
                  output?.name ?? l10n.volumePanelThisPhone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: ShellText.clockFontFamily,
                    fontSize: 12,
                    fontVariations: const [FontVariation('opsz', 12)],
                    fontWeight: FontWeight.w500,
                    color: colors.onButton,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Android's accelerate-decelerate interpolator (an animator's default).
double _accelerateDecelerate(double t) =>
    math.cos((t.clamp(0.0, 1.0) + 1) * math.pi) / 2 + 0.5;

/// Play/pause: a pill while paused, a rounded square while playing. On a
/// change AOSP's button containers (ic_media_play_button_container and
/// ic_media_pause_button_container) swell by a ninth over 167 ms and settle
/// over 333 ms while the corners morph; the icon morphs between play and
/// pause over 333 ms (ic_media_play_button).
class _PlayPill extends StatefulWidget {
  const _PlayPill({
    required this.playing,
    required this.colors,
    required this.onTap,
  });

  final bool playing;
  final _MediaColors colors;
  final VoidCallback onTap;

  @override
  State<_PlayPill> createState() => _PlayPillState();
}

class _PlayPillState extends State<_PlayPill> with TickerProviderStateMixin {
  static const _swell = 1.17758 / 1.05905;
  static const double _pill = 20;
  static const double _square = 14;

  late final AnimationController _container = AnimationController(
    vsync: this,
    duration: androidDuration(500),
    value: 1,
  );
  late final AnimationController _icon = AnimationController(
    vsync: this,
    duration: androidDuration(333),
    value: widget.playing ? 1 : 0,
  );

  @override
  void didUpdateWidget(_PlayPill old) {
    super.didUpdateWidget(old);
    if (old.playing == widget.playing) return;
    _container.forward(from: 0);
    _icon.animateTo(widget.playing ? 1 : 0, curve: const Cubic(0.433, 0, 0, 1));
  }

  @override
  void dispose() {
    _container.dispose();
    _icon.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playing = widget.playing;
    return Semantics(
      button: true,
      label: playing ? 'Pause' : 'Play',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _container,
          builder: (context, icon) {
            final ms = _container.value * 500;
            final scale = ms < 167
                ? 1 +
                      (_swell - 1) *
                          const Cubic(0.226, 0, 0.667, 1).transform(ms / 167)
                : _swell +
                      (1 - _swell) *
                          const Cubic(
                            0.213,
                            0,
                            0.248,
                            1,
                          ).transform((ms - 167) / 333);
            // The corners morph after a short hold: 167 ms into a pause
            // button, 133 ms into a play button.
            final start = playing ? 167.0 : 133.0;
            final shape =
                (playing
                        ? const Cubic(0.493, 0, 0, 1)
                        : const Cubic(0.473, 0, 0.065, 1))
                    .transform(((ms - start) / (500 - start)).clamp(0.0, 1.0));
            final from = playing ? _pill : _square;
            final to = playing ? _square : _pill;
            return Transform.scale(
              scale: scale,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.colors.button,
                  borderRadius: BorderRadius.circular(
                    from + (to - from) * shape,
                  ),
                ),
                child: icon,
              ),
            );
          },
          child: Center(
            child: AnimatedIcon(
              icon: AnimatedIcons.play_pause,
              progress: _icon,
              size: 24,
              color: widget.colors.onButton,
            ),
          ),
        ),
      ),
    );
  }
}

/// The title and artist. A new song slides them as AOSP's metadata
/// animations do: out 32 dp to the left (167 ms, fading over its second
/// half), then in from 32 dp to the right (600 ms, fading in over 167 ms).
class _SongText extends StatefulWidget {
  const _SongText({required this.title, required this.artist});

  final String title;
  final String artist;

  @override
  State<_SongText> createState() => _SongTextState();
}

class _SongTextState extends State<_SongText>
    with SingleTickerProviderStateMixin {
  static const double _exit = 167;
  static const double _enter = 600;

  late final AnimationController _change = AnimationController(
    vsync: this,
    duration: androidDuration((_exit + _enter).round()),
    value: 1,
  )..addListener(_swapWhenOut);
  late String _title = widget.title;
  late String _artist = widget.artist;

  @override
  void didUpdateWidget(_SongText old) {
    super.didUpdateWidget(old);
    if (widget.title == _title && widget.artist == _artist) return;
    // A change while sliding out only swaps the text it will show.
    if (_change.isAnimating && _change.value * (_exit + _enter) < _exit) {
      return;
    }
    _change.forward(from: 0);
  }

  void _swapWhenOut() {
    if (_change.value * (_exit + _enter) < _exit) return;
    if (widget.title == _title && widget.artist == _artist) return;
    setState(() {
      _title = widget.title;
      _artist = widget.artist;
    });
  }

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          _title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: ShellText.clockFontFamily,
            fontSize: 16,
            fontVariations: [FontVariation('opsz', 16)],
            height: 1.5,
            fontWeight: FontWeight.w500,
            color: Color(0xFFFFFFFF),
          ),
        ),
        Text(
          _artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: ShellText.clockFontFamily,
            fontSize: 14,
            fontVariations: [FontVariation('opsz', 14)],
            height: 1.43,
            color: Color(0xFFFFFFFF),
          ),
        ),
      ],
    );
    return AnimatedBuilder(
      animation: _change,
      child: text,
      builder: (context, child) {
        final ms = _change.value * (_exit + _enter);
        double dx;
        double alpha;
        if (ms < _exit) {
          dx = -32 * _accelerateDecelerate(ms / _exit);
          alpha = 1 - ((ms - _exit / 2) / (_exit / 2)).clamp(0.0, 1.0);
        } else {
          final t = ms - _exit;
          dx = 32 * (1 - _accelerateDecelerate(t / _enter));
          alpha = _accelerateDecelerate(t / _exit);
        }
        return Opacity(
          opacity: alpha,
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        );
      },
    );
  }
}

class _MediaButton extends StatelessWidget {
  const _MediaButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.ripple,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  /// Plays the card's ripple from this button.
  final void Function(BuildContext button)? ripple;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          ripple?.call(context);
          onTap();
        },
        child: SizedBox(width: 48, height: 48, child: Center(child: child)),
      ),
    );
  }
}

/// Android's media touch ripple: a circle growing from the tapped button to
/// the card's width, 1.5 s, at most 10 at once. It is a fill that fades over
/// the first 60 % and a soft ring at its edge that lasts, in the button
/// colour at 100/255. Checked against EvolutionX's recording.
class _CardRipples extends StatefulWidget {
  const _CardRipples({super.key, required this.color});

  final Color color;

  @override
  State<_CardRipples> createState() => _CardRipplesState();
}

class _CardRipplesState extends State<_CardRipples>
    with TickerProviderStateMixin {
  final _ripples = <({Offset centre, AnimationController time})>[];

  void play(Offset centre) {
    if (_ripples.length >= 10) return;
    final time = AnimationController(
      vsync: this,
      duration: androidDuration(1500),
    );
    final ripple = (centre: centre, time: time);
    setState(() => _ripples.add(ripple));
    time.forward().whenComplete(() {
      time.dispose();
      if (mounted) setState(() => _ripples.remove(ripple));
    });
  }

  @override
  void dispose() {
    for (final ripple in _ripples) {
      ripple.time.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ripples.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _RipplePainter(
          ripples: List.of(_ripples),
          color: widget.color,
          repaint: Listenable.merge(<Listenable>[
            for (final ripple in _ripples) ripple.time,
          ]),
        ),
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  _RipplePainter({
    required this.ripples,
    required this.color,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final List<({Offset centre, AnimationController time})> ripples;
  final Color color;

  static const double _opacity = 100 / 255;

  /// The gradient's samples: the edges are wide and smooth.
  static const int _stops = 32;

  /// 0 to 1 as [value] goes from [start] to [end].
  static double _part(double start, double end, double value) =>
      ((value - start) / (end - start)).clamp(0.0, 1.0);

  /// 1 inside a soft edge of width 2 x [half] around 0, 0 outside.
  static double _inside(double distance, double half) {
    final t = _part(-half, half, distance);
    return 1 - t * t * (3 - 2 * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final ripple in ripples) {
      // Android runs the animator's accelerate-decelerate first, then its
      // standard curve for the size; the fades follow the first alone.
      final raw = _accelerateDecelerate(ripple.time.value);
      final grown = const Cubic(0.2, 0, 0, 1).transform(raw);
      final radius = size.width * grown;
      if (radius < 0.5) continue;
      final half = ui.lerpDouble(1.25, 0.5, grown)! / 2;
      final fill = 1 - _part(0, 0.6, raw);
      final ring = math.min(_part(0, 0.1, raw), 1 - _part(0.3, 1, raw));
      if (fill <= 0 && ring <= 0) continue;
      final outer = radius * 1.25;
      final reach = outer * (1 + half);
      final colors = <Color>[];
      final stops = <double>[];
      for (var i = 0; i <= _stops; i++) {
        final at = i / _stops;
        final toOuter = (at * reach - outer) / outer;
        final toInner = (at * reach - radius) / radius;
        final alpha = math.max(
          _inside(toOuter, half) * fill,
          _inside(math.max(toOuter, -toInner), half) * ring,
        );
        colors.add(color.withValues(alpha: alpha * _opacity));
        stops.add(at);
      }
      paint.shader = RadialGradient(
        colors: colors,
        stops: stops,
      ).createShader(Rect.fromCircle(center: ripple.centre, radius: reach));
      canvas.drawCircle(ripple.centre, reach, paint);
    }
  }

  @override
  bool shouldRepaint(_RipplePainter old) => true;
}

/// An app's icon from LarksDroid: square RGBA at 2 px per dp (its own
/// size), drawn in one colour (white for the app's buttons).
class MediaActionIcon extends StatefulWidget {
  const MediaActionIcon({
    super.key,
    required this.pixels,
    this.color = const Color(0xFFFFFFFF),
    this.size,
  });

  final List<int> pixels;
  final Color color;

  /// A fixed size in dp; by default the icon's own (its side / 2).
  final double? size;

  @override
  State<MediaActionIcon> createState() => _MediaActionIconState();
}

class _MediaActionIconState extends State<MediaActionIcon> {
  ui.Image? _image;

  int get _side {
    final pixels = widget.pixels.length ~/ 4;
    final side = math.sqrt(pixels).round();
    return side * side == pixels && widget.pixels.length % 4 == 0 ? side : 0;
  }

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(MediaActionIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.pixels, widget.pixels)) _decode();
  }

  void _decode() {
    final pixels = widget.pixels;
    final side = _side;
    if (side == 0) {
      _swap(null);
      return;
    }
    ui.decodeImageFromPixels(
      pixels is Uint8List ? pixels : Uint8List.fromList(pixels),
      side,
      side,
      ui.PixelFormat.rgba8888,
      (image) {
        if (!mounted || !identical(pixels, widget.pixels)) {
          image.dispose();
          return;
        }
        _swap(image);
      },
    );
  }

  void _swap(ui.Image? image) {
    final old = _image;
    if (mounted) setState(() => _image = image);
    old?.dispose();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final size = widget.size ?? (_side == 0 ? 24.0 : _side / 2);
    if (image == null) return SizedBox(width: size, height: size);
    return ColorFiltered(
      colorFilter: ColorFilter.mode(widget.color, BlendMode.srcIn),
      child: RawImage(
        image: image,
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

/// The seek bar, AOSP's SquigglyProgress: while playing, the played part is
/// a moving wave whose height grows in (800 ms after 60 ms, emphasized
/// decelerate) and settles flat on pause (550 ms); the rest is the track at
/// 30 %; a white thumb. The wave's size is AOSP's (20 dp wavelength, 1.5 dp
/// amplitude, 8 dp/s) scaled to the 6 dp track measured on EvolutionX.
class WaveformSeekBar extends StatefulWidget {
  const WaveformSeekBar({
    super.key,
    required this.fraction,
    required this.enabled,
    required this.playing,
    this.waveform = true,
    this.squiggle = true,
    required this.color,
    this.thumbColor = const Color(0xFFFFFFFF),
    this.height = 48,
    required this.onChanged,
    required this.onEnd,
  });

  final double fraction;
  final bool enabled;
  final bool playing;
  final bool waveform;
  final bool squiggle;

  /// The wave and track colour (the track at 30 %).
  final Color color;
  final Color thumbColor;

  /// The touch area's height; the bar is centred in it.
  final double height;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onEnd;

  @override
  State<WaveformSeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<WaveformSeekBar>
    with SingleTickerProviderStateMixin {
  /// EvolutionX's WaveformSeekBar: a full turn of the wave every 3.5 s,
  /// its height eased in or out over 300 ms when playback starts or stops.
  static final _turn = androidDuration(3500);
  static final _fade = androidDuration(300);

  late final Ticker _ticker = createTicker(_onTick);
  Duration _now = Duration.zero;
  Duration _last = Duration.zero;
  double _phase = 0;
  double _height = 0;
  double _heightFrom = 0;
  double _heightTo = 0;
  Duration _heightStart = Duration.zero;
  double _drag = 0;

  bool get _animated => widget.playing && (widget.waveform || widget.squiggle);

  @override
  void initState() {
    super.initState();
    _height = _heightFrom = _heightTo = _animated ? 1 : 0;
    if (_animated) _ticker.start();
  }

  @override
  void didUpdateWidget(WaveformSeekBar old) {
    super.didUpdateWidget(old);
    final wasAnimated = old.playing && (old.waveform || old.squiggle);
    if (wasAnimated == _animated) return;
    _heightFrom = _height;
    _heightTo = _animated ? 1 : 0;
    if (!_ticker.isActive) {
      _now = _last = Duration.zero;
      _ticker.start();
    }
    _heightStart = _now;
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / _turn.inMicroseconds;
    _last = _now = elapsed;
    if (_animated) _phase = (_phase + dt * 2 * math.pi) % (2 * math.pi);
    final t = ((elapsed - _heightStart).inMicroseconds / _fade.inMicroseconds)
        .clamp(0.0, 1.0);
    // ValueAnimator's default interpolator: accelerate-decelerate.
    final eased = (math.cos((t + 1) * math.pi) / 2) + 0.5;
    _height = _heightFrom + (_heightTo - _heightFrom) * eased;
    setState(() {});
    if (!_animated && t >= 1) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(1.0, constraints.maxWidth);
        double at(Offset local) => (local.dx / width).clamp(0.0, 1.0);
        final enabled = widget.enabled;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          onHorizontalDragStart: enabled
              ? (details) => widget.onChanged(_drag = at(details.localPosition))
              : null,
          onHorizontalDragUpdate: enabled
              ? (details) => widget.onChanged(_drag = at(details.localPosition))
              : null,
          onHorizontalDragEnd: enabled ? (_) => widget.onEnd(_drag) : null,
          onHorizontalDragCancel: enabled ? () => widget.onEnd(_drag) : null,
          child: CustomPaint(
            size: Size(width, widget.height),
            painter: _SeekPainter(
              fraction: widget.fraction,
              color: widget.color,
              thumbColor: widget.thumbColor,
              thumb: enabled,
              waveform: widget.waveform,
              phase: _phase,
              height: _height,
            ),
          ),
        );
      },
    );
  }
}

/// EvolutionX's WaveformSeekBar, in dp: a 6 dp track in the media colour at
/// 30 %; the played part in the colour with its top edge raised by a sine
/// wave (80 dp long, up to 12 dp high) that tapers to the track over 0.4 of
/// a wave at both ends; a white 8 dp thumb with a soft shadow.
class _SeekPainter extends CustomPainter {
  const _SeekPainter({
    required this.fraction,
    required this.color,
    required this.thumb,
    this.thumbColor = const Color(0xFFFFFFFF),
    this.waveform = true,
    required this.phase,
    required this.height,
  });

  final double fraction;
  final Color color;
  final bool thumb;
  final Color thumbColor;
  final bool waveform;
  final double phase;

  /// The wave's height, 0 (flat, paused) to 1 (playing).
  final double height;

  static const double _track = 6;
  static const double _corner = 8;
  static const double _waveHeight = 12;
  static const double _waveLength = 80;
  static const double _thumb = 8;

  /// The wave's top edge over [x], from [start] to the played end [end].
  double _waveY(double x, double start, double end, double top, double amp) {
    final span = end - start;
    if (span <= 0) return top;
    final from = x - start;
    final wave = (math.sin(from / _waveLength * 2 * math.pi + phase) + 1) / 2;
    const ramp = _waveLength * 0.4;
    double taper;
    if (span < ramp * 2) {
      final t = from / span;
      taper = 4 * t * (1 - t);
    } else if (from < ramp) {
      final t = from / ramp;
      taper = t * t * (3 - 2 * t);
    } else if (end - x < ramp) {
      final t = (end - x) / ramp;
      taper = t * t * (3 - 2 * t);
    } else {
      taper = 1;
    }
    return top - wave * _waveHeight * taper.clamp(0.0, 1.0) * height * amp;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.height / 2;
    final top = centre - _track / 2;
    final bottom = centre + _track / 2;
    final width = size.width;
    final x = width * fraction;
    canvas.drawRRect(
      RRect.fromLTRBR(0, top, width, bottom, const Radius.circular(_corner)),
      Paint()..color = color.withAlpha(77),
    );
    final played = Paint()..color = color;
    if (x > 0 && height > 0.01 && !waveform) {
      // Classic AOSP squiggle progress line when waveform is disabled.
      const waveLen = 20.0;
      const amp = 2.5;
      final squiggle = Path();
      final steps = math.max(1, (x / 2).ceil());
      for (var i = 0; i <= steps; i++) {
        final px = (i / steps) * x;
        final fade = ((x - px) / 12).clamp(0.0, 1.0);
        final py =
            centre +
            math.sin(px / waveLen * 2 * math.pi + phase) * amp * height * fade;
        if (i == 0) {
          squiggle.moveTo(px, py);
        } else {
          squiggle.lineTo(px, py);
        }
      }
      canvas.drawPath(
        squiggle,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    } else if (x > 0 && height > 0.01) {
      // Short progress keeps a lower wave (0.3 to 1 over 0.8 of a wave).
      final amp =
          (math.sqrt((x / (_waveLength * 0.8)).clamp(0.0, 1.0)) * 0.7 + 0.3)
              .clamp(0.3, 1.0);
      final r = math.min(_track / 2, _corner);
      final start = r;
      final path = Path()
        ..moveTo(start, bottom)
        ..arcTo(
          Rect.fromLTRB(0, top, r * 2, bottom),
          math.pi / 2,
          math.pi / 2,
          false,
        )
        ..quadraticBezierTo(0, top, start, _waveY(start, start, x, top, amp));
      if (x > start) {
        // Points every 2 dp, joined by a Catmull-Rom spline.
        final points = <Offset>[
          for (var px = start; px <= x; px += 2)
            Offset(px, _waveY(px, start, x, top, amp)),
        ];
        if (points.isEmpty || points.last.dx < x) {
          points.add(Offset(x, _waveY(x, start, x, top, amp)));
        }
        if (points.length < 2) {
          path.lineTo(x, top);
        } else {
          for (var i = 0; i < points.length - 1; i++) {
            final p0 = points[i > 0 ? i - 1 : i];
            final p1 = points[i];
            final p2 = points[i + 1];
            final p3 = points[i + 2 < points.length ? i + 2 : i + 1];
            path.cubicTo(
              p1.dx + (p2.dx - p0.dx) * 0.5 / 3,
              p1.dy + (p2.dy - p0.dy) * 0.5 / 3,
              p2.dx - (p3.dx - p1.dx) * 0.5 / 3,
              p2.dy - (p3.dy - p1.dy) * 0.5 / 3,
              p2.dx,
              p2.dy,
            );
          }
        }
      }
      path
        ..lineTo(x, top)
        ..lineTo(x, bottom)
        ..close();
      canvas.drawPath(path, played);
    } else if (x > 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(0, top, x, bottom, const Radius.circular(_corner)),
        played,
      );
    }
    if (thumb) {
      canvas.drawCircle(
        Offset(x, centre + 2),
        _thumb,
        Paint()..color = const Color(0x3C000000),
      );
      canvas.drawShadow(
        Path()
          ..addOval(Rect.fromCircle(center: Offset(x, centre), radius: _thumb)),
        const Color(0x50000000),
        2,
        false,
      );
      canvas.drawCircle(Offset(x, centre), _thumb, Paint()..color = thumbColor);
    }
  }

  @override
  bool shouldRepaint(_SeekPainter old) =>
      old.fraction != fraction ||
      old.color != color ||
      old.thumbColor != thumbColor ||
      old.thumb != thumb ||
      old.waveform != waveform ||
      old.phase != phase ||
      old.height != height;
}
