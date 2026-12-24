import 'dart:math' as math;

// EvolutionX's Cutout progress ring without its drawing: what the downloads'
// notifications add up to and how its animations run. After
// DownloadStateTracker, CutoutRingView and OverlayAnimationHelper in
// Evolution-X/frameworks_base (The LineageOS and Evolution X Projects,
// Apache-2.0). Times are in milliseconds, on any clock that only goes up.

/// One notification that shows how far something has come.
class CutoutRingItem {
  const CutoutRingItem({
    required this.id,
    required this.app,
    required this.progress,
    required this.label,
  });

  final int id;
  final String app;

  /// 0 to 100.
  final int progress;
  final String label;
}

enum CutoutRingPhase {
  /// No download.
  idle,
  running,

  /// Done, but not shown for long enough yet.
  waiting,
  finishing,
  error,
}

class _Download {
  _Download(this.app, this.label, this.progress, this.updatedAt);

  final String app;
  String label;
  int progress;
  int updatedAt;
}

/// The downloads as one ring.
class CutoutRingDownloads {
  static const int _staleMs = 5 * 60 * 1000;
  static const int _burnInMs = 10 * 1000;

  /// A download the user removed this far in ends as an error.
  static const int _errorFrom = 5;

  final Map<int, _Download> _active = {};

  /// Notifications that stay after reaching 100.
  final Set<int> _done = {};
  bool _seeded = false;

  int _progress = 0;
  int _count = 0;
  String? _label;
  int? _startedAt;
  int _progressAt = 0;
  int _phaseAt = 0;
  CutoutRingPhase _phase = CutoutRingPhase.idle;

  CutoutRingPhase get phase => _phase;

  /// How many downloads run.
  int get count => _count;

  /// The furthest download's name.
  String? get label => _label;

  /// The running downloads' mean, full once one is done.
  int get progress => switch (_phase) {
    CutoutRingPhase.waiting || CutoutRingPhase.finishing => 100,
    _ => _progress,
  };

  /// Since the finish or the error began.
  int elapsed(int now) => now - _phaseAt;

  /// Whether a ring is drawn. One that has not moved for a while goes, to
  /// spare the screen.
  bool shows(int now) => switch (_phase) {
    CutoutRingPhase.idle => false,
    CutoutRingPhase.running => _progress > 0 && now - _progressAt < _burnInMs,
    _ => true,
  };

  /// [items] are all there are now; [dismissed] the ones the user removed.
  void update(
    Iterable<CutoutRingItem> items, {
    required Set<int> dismissed,
    required int now,
    required int minimumMs,
  }) {
    var complete = false, error = false, moved = false;
    final present = <int>{};
    for (final item in items) {
      present.add(item.id);
      final known = _active[item.id];
      if (item.progress >= 100) {
        _active.remove(item.id);
        // One that was already over when the ring came on is no news.
        if (_done.add(item.id) && _seeded) complete = true;
        continue;
      }
      _done.remove(item.id);
      if (known == null) {
        _active[item.id] = _Download(item.app, item.label, item.progress, now);
        moved = true;
      } else {
        known.label = item.label;
        if (known.progress != item.progress) {
          known
            ..progress = item.progress
            ..updatedAt = now;
          moved = true;
        }
      }
    }
    _done.removeWhere((id) => !present.contains(id));
    _active.removeWhere((id, download) {
      if (present.contains(id)) return false;
      if (!dismissed.contains(id)) {
        // Its app took it back.
        complete = true;
      } else if (download.progress >= _errorFrom) {
        error = true;
      }
      return true;
    });
    _seeded = true;
    _addUp(now);

    if (complete) {
      final started = _startedAt ??= now;
      final due = math.max(now, started + minimumMs);
      _phase = due > now ? CutoutRingPhase.waiting : CutoutRingPhase.finishing;
      _phaseAt = due;
    } else if (error &&
        _phase != CutoutRingPhase.waiting &&
        _phase != CutoutRingPhase.finishing) {
      _phase = CutoutRingPhase.error;
      _phaseAt = now;
    } else if (moved || _phase == CutoutRingPhase.running) {
      if (moved) _progressAt = now;
      // A download that moves on ends another's finish, not an error.
      if (_phase != CutoutRingPhase.error &&
          (_progress > 0 ||
              _phase == CutoutRingPhase.running ||
              _phase == CutoutRingPhase.idle)) {
        _settle(now);
      }
    }
  }

  void _addUp(int now) {
    // One that stopped long ago does not hold back its app's newer ones.
    final counted = [
      for (final download in _active.values)
        if (now - download.updatedAt <= _staleMs ||
            !_active.values.any(
              (other) =>
                  other.app == download.app &&
                  other.updatedAt > download.updatedAt,
            ))
          download,
    ];
    _count = counted.length;
    if (counted.isEmpty) {
      _progress = 0;
      _label = null;
      return;
    }
    _progress =
        counted.fold(0, (sum, download) => sum + download.progress) ~/
        counted.length;
    final best = counted.reduce((a, b) => b.progress > a.progress ? b : a);
    _label = best.label.isEmpty || best.label.toLowerCase().contains('untitled')
        ? null
        : best.label;
  }

  void _settle(int now) {
    if (_active.isEmpty) {
      _phase = CutoutRingPhase.idle;
      _startedAt = null;
    } else {
      _phase = CutoutRingPhase.running;
      // It counts from when there was something to see.
      if (_progress > 0) _startedAt ??= now;
    }
  }

  /// Moves on what time ends: the wait, the finish and the error. True when
  /// something changed.
  bool advance(int now, {required int finishMs, required int errorMs}) {
    final before = _phase;
    if (_phase == CutoutRingPhase.waiting && now >= _phaseAt) {
      _phase = CutoutRingPhase.finishing;
      _phaseAt = now;
    }
    if ((_phase == CutoutRingPhase.finishing && elapsed(now) >= finishMs) ||
        (_phase == CutoutRingPhase.error && elapsed(now) >= errorMs)) {
      _startedAt = null;
      _progressAt = now;
      _settle(now);
    }
    return _phase != before;
  }

  /// When something changes with nothing else happening, for one timer.
  int? nextChange(int now) => switch (_phase) {
    CutoutRingPhase.waiting => _phaseAt,
    CutoutRingPhase.running when shows(now) => _progressAt + _burnInMs,
    _ => null,
  };
}

/// Progress Easing: 0 linear, 1 accelerate, 2 decelerate, 3 ease in-out.
double cutoutEased(double v, int easing) => switch (easing) {
  1 => v * v,
  2 => 1 - (1 - v) * (1 - v),
  3 => v < 0.5 ? 2 * v * v : 1 - math.pow(2 - 2 * v, 2) / 2,
  _ => v,
};

/// Filename truncation: 0 cuts the middle, 1 the start, 2 the end.
String cutoutTruncated(String name, int length, int where) {
  final letters = name.runes.toList();
  if (letters.length <= length) return name;
  final kept = length - 1;
  String part(int from, int to) =>
      String.fromCharCodes(letters.sublist(from, to));
  return switch (where) {
    1 => '…${part(letters.length - kept, letters.length)}',
    2 => '${part(0, kept)}…',
    _ => () {
      final head = (kept + 1) ~/ 2;
      final tail = kept - head;
      return '${part(0, head)}…${part(letters.length - tail, letters.length)}';
    }(),
  };
}

/// One moment of the finish.
class CutoutFinishFrame {
  const CutoutFinishFrame({
    this.alpha = 1,
    this.scale = 1,
    this.flash = 1,
    this.segment = -1,
  });

  final double alpha;
  final double scale;

  /// How far the ring has the finish flash colour.
  final double flash;

  /// The segment that shines, with the one before it; -1 for none.
  final int segment;
}

/// The finish: an optional dip in brightness, then one of the styles
/// (0 pop, 1 segmented cascade, 2 snap, which is over at once).
class CutoutFinish {
  const CutoutFinish({
    required this.style,
    required this.holdMs,
    required this.exitMs,
    required this.pulse,
  });

  static const int segments = 12;
  static const double _popScale = 0.08 * 1.5;

  final int style;
  final int holdMs;
  final int exitMs;
  final bool pulse;

  int get _pulseMs => pulse ? 800 : 0;

  /// EvolutionX caps the two durations together.
  int get _styleMs => math.min(holdMs + exitMs, 800);
  int get durationMs => style == 2 ? 0 : _pulseMs + _styleMs;

  CutoutFinishFrame at(double ms) {
    if (ms < _pulseMs) {
      final t = ms < 400 ? ms / 400 : 2 - ms / 400;
      return CutoutFinishFrame(alpha: 1 - 0.3 * _easeInOut(t));
    }
    final time = ms - _pulseMs;
    final first = _styleMs * (style == 1 ? 0.6 : 0.4);
    final second = _styleMs - first;
    final t = first <= 0 ? 1.0 : (time / first).clamp(0.0, 1.0);
    final u = second <= 0 ? 1.0 : ((time - first) / second).clamp(0.0, 1.0);
    if (style == 1) {
      return time < first
          ? CutoutFinishFrame(flash: 0.6, segment: (t * (segments + 2)).floor())
          : CutoutFinishFrame(flash: 0.6, alpha: 1 - _easeInOut(u));
    }
    if (time < first) {
      return CutoutFinishFrame(scale: 1 + _popScale * _overshoot(t));
    }
    final out = _easeInOut(u);
    return CutoutFinishFrame(
      scale: 1 + _popScale * (1 - out * 0.5),
      alpha: 1 - out,
    );
  }

  static double _easeInOut(double t) => math.cos((t + 1) * math.pi) / 2 + 0.5;

  static double _overshoot(double t) {
    final v = t - 1;
    return v * v * (4 * v + 3) + 1;
  }
}

/// The error flashes twice.
const int cutoutErrorMs = 600;
double cutoutErrorAlpha(double ms) {
  final t = (ms / (cutoutErrorMs / 4)).clamp(0.0, 4.0);
  final part = t % 2;
  return part <= 1 ? part : 2 - part;
}

/// A battery ring's colour by its level.
int cutoutBatteryColor(double percent) => percent < 30
    ? 0xFFF44336
    : percent < 60
    ? 0xFFFF9800
    : 0xFF4CAF50;

/// How long a battery ring takes from one level to another.
int cutoutLevelMs(double from, double to) =>
    ((to - from).abs() * 12).clamp(200, 1200).toInt();

/// How much of the level the charging ring shows [t] into a pulse, 0 to 1.
/// It draws in from the whole level and back out to it. EvolutionX starts and
/// ends each pulse empty, so its ring jumps to and from the level that stands
/// between two.
double cutoutPulse(double t) => (1 + math.cos(2 * math.pi * t)) / 2;
