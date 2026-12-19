import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/tokens.dart' show ShellText;

/// A single synced LRC lyric line.
typedef _LyricLine = ({int ms, String text});

/// EvolutionX's Status bar lyrics (LyricsFetcher + LyricTextView): fetches
/// synced LRC lyrics from lrclib.net for the active MPRIS track and shows the
/// current line in the status bar while playing.
class StatusBarLyrics extends ConsumerStatefulWidget {
  const StatusBarLyrics({
    super.key,
    required this.color,
    required this.dp,
    this.gap = 6,
  });

  final Color color;
  final double dp;
  final double gap;

  @override
  ConsumerState<StatusBarLyrics> createState() => _StatusBarLyricsState();
}

class _StatusBarLyricsState extends ConsumerState<StatusBarLyrics> {
  static final RegExp _lrcLine = RegExp(
    r'^\[(\d+):(\d+)(?:[.:](\d+))?\](.*)$',
  );
  static final RegExp _paren = RegExp(
    r'\s*[\(\[][^\)\]]*(?:feat|remaster|live|video|version|edit|acoustic|single|studio|mono|stereo|re-recorded)[^\)\]]*[\)\]]',
    caseSensitive: false,
  );
  static final RegExp _feat = RegExp(
    r'\s+\b(?:feat\.?|featuring|ft\.?|with)\b.*',
    caseSensitive: false,
  );

  final Map<String, List<_LyricLine>> _cache = {};
  String _trackKey = '';
  int _generation = 0;
  List<_LyricLine> _lines = const [];
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _clean(String value) =>
      value.replaceAll(_paren, '').replaceAll(_feat, '').trim();

  static List<_LyricLine> _parseLrc(String lrc) {
    final out = <_LyricLine>[];
    for (final raw in lrc.split('\n')) {
      final m = _lrcLine.firstMatch(raw.trim());
      if (m == null) continue;
      final mins = int.tryParse(m.group(1) ?? '') ?? 0;
      final secs = int.tryParse(m.group(2) ?? '') ?? 0;
      final frac = m.group(3) ?? '';
      final subMs = frac.isEmpty
          ? 0
          : frac.length == 2
          ? (int.tryParse(frac) ?? 0) * 10
          : int.tryParse(frac.padRight(3, '0').substring(0, 3)) ?? 0;
      final text = (m.group(4) ?? '').trim();
      if (text.isEmpty) continue;
      out.add((ms: (mins * 60 + secs) * 1000 + subMs, text: text));
    }
    out.sort((a, b) => a.ms.compareTo(b.ms));
    return out;
  }

  Future<void> _fetch(String key, String artist, String title, int gen) async {
    if (_cache.containsKey(key)) {
      if (mounted && gen == _generation) {
        setState(() => _lines = _cache[key]!);
      }
      return;
    }
    final cleanTitle = _clean(title);
    final cleanArtist = _clean(artist);
    final query = cleanArtist.isEmpty ? cleanTitle : '$cleanArtist $cleanTitle';
    if (query.isEmpty) return;

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.https('lrclib.net', '/api/search', {'q': query});
      final req = await client.getUrl(uri);
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'Larks-StatusBarLyrics/1.0',
      );
      final resp = await req.close().timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) {
        _cache[key] = const [];
        return;
      }
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      List<_LyricLine> parsed = const [];
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final synced = item['syncedLyrics'];
            if (synced is String && synced.trim().isNotEmpty) {
              parsed = _parseLrc(synced);
              if (parsed.isNotEmpty) break;
            }
          }
        }
      }
      _cache[key] = parsed;
      if (mounted && gen == _generation) {
        setState(() => _lines = parsed);
      }
    } on Object {
      // Network offline or transient error: leave uncached so next track/play
      // can retry without blocking the status bar.
    } finally {
      client.close(force: true);
    }
  }

  String _lineAt(int positionMs) {
    if (_lines.isEmpty) return '';
    String current = '';
    for (final line in _lines) {
      if (line.ms <= positionMs) {
        current = line.text;
      } else {
        break;
      }
    }
    return current;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(
      shellSettingsProvider.select((s) => s.statusBar.lyrics),
    );
    if (!enabled) {
      _tick?.cancel();
      _tick = null;
      return const SizedBox.shrink();
    }

    final media = ref.watch(mediaPlaybackProvider).value;
    final playing =
        media != null &&
        media.available &&
        media.playing &&
        media.title.isNotEmpty;
    if (!playing) {
      _tick?.cancel();
      _tick = null;
      return const SizedBox.shrink();
    }

    final key = '${media.artistLabel}|${media.title}';
    if (key != _trackKey) {
      _trackKey = key;
      _generation++;
      _lines = _cache[key] ?? const [];
      if (!_cache.containsKey(key)) {
        unawaited(_fetch(key, media.artistLabel, media.title, _generation));
      }
    }

    if (_lines.isNotEmpty && _tick == null) {
      _tick = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => setState(() {}),
      );
    } else if (_lines.isEmpty && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }

    final text = _lineAt(media.positionAt(DateTime.now()).inMilliseconds);
    if (text.isEmpty) return const SizedBox.shrink();

    final dp = widget.dp;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: widget.gap * dp),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 148 * dp),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.music_note, size: 12 * dp, color: widget.color),
            SizedBox(width: 3 * dp),
            Flexible(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  text,
                  key: ValueKey(text),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  textScaler: TextScaler.noScaling,
                  style: ShellText.base.copyWith(
                    fontFamily: ShellText.clockFontFamily,
                    fontSize: 12.5 * dp,
                    fontVariations: const [FontVariation('opsz', 12.5)],
                    fontWeight: FontWeight.w500,
                    color: widget.color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
