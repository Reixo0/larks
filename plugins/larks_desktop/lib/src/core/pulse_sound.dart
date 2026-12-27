import 'dart:math' as math;
import 'dart:typed_data';

/// What EvolutionX's Pulse visualizer makes of the playing sound: one height
/// a bar, in pixels, as PulseEngine takes them from Android's Visualizer.
/// The Visualizer hands out 1024 samples in 8 bits, brought up to full
/// scale, and their spectrum with either part within 8 bits.
class PulseSound {
  static const int window = 1024;

  /// PulseEngine's fudgeFactor: pixels a decibel.
  static const double _pixels = 20;

  static final Float64List _cos = Float64List.fromList(<double>[
    for (var i = 0; i < window; i++) math.cos(2 * math.pi * i / window),
  ]);

  final Float64List _ring = Float64List(window);
  int _at = 0;
  int? _half;
  List<int> _before = const <int>[];

  /// Takes 16-bit little-endian mono samples, cut anywhere.
  void add(List<int> bytes) {
    for (final byte in bytes) {
      final low = _half;
      if (low == null) {
        _half = byte;
        continue;
      }
      _half = null;
      _ring[_at] = (low | byte << 8).toSigned(16) / 32768;
      _at = (_at + 1) % window;
    }
  }

  void reset() {
    _ring.fillRange(0, window, 0);
    _half = null;
    _before = const <int>[];
  }

  /// The window, oldest first, brought up to 8 bits' full scale; silence
  /// stays silent.
  Float64List _scaled() {
    var peak = 0.0;
    for (final sample in _ring) {
      peak = math.max(peak, sample.abs());
    }
    final gain = peak < 0.0005 ? 0.0 : 127 / peak;
    return Float64List.fromList(<double>[
      for (var i = 0; i < window; i++) _ring[(_at + i) % window] * gain,
    ]);
  }

  /// How loud each of the first [count] steps of the spectrum is, about
  /// 47 Hz each at 48 kHz, the steady part left out.
  List<double> spectrum(int count) {
    final samples = _scaled();
    return <double>[
      for (var bin = 1; bin <= count; bin++) _magnitude(samples, bin),
    ];
  }

  static double _magnitude(Float64List samples, int bin) {
    var re = 0.0;
    var im = 0.0;
    for (var i = 0; i < window; i++) {
      final turn = bin * i;
      re += samples[i] * _cos[turn % window];
      im += samples[i] * _cos[(turn + window ~/ 4) % window];
    }
    const scale = 4 * 2 / window;
    final a = _byte(re * scale);
    final b = _byte(im * scale);
    return math.sqrt(a * a + b * b);
  }

  /// Visualizer::doFft halves a part until it fits.
  static double _byte(double value) {
    var part = value.truncateToDouble();
    while (part.abs() > 127) {
      part = (part / 2).truncateToDouble();
    }
    return part;
  }

  /// PulseEngine.processFFT: decibels, evened out over two readings.
  List<double> bars(List<double> spectrum, {required double height}) {
    final now = <int>[
      for (final loud in spectrum)
        loud > 0 ? (20 * math.log(loud) / math.ln10).toInt() : 0,
    ];
    final before = _before.length == now.length ? _before : now;
    _before = now;
    return <double>[
      for (var i = 0; i < now.length; i++)
        (now[i] + before[i]) ~/ 2 * _pixels * height,
    ];
  }

  /// PulseEngine.processWaveform: how far the sound swings in each stretch.
  List<double> swings(int count, {required double height}) {
    final samples = _scaled();
    final each = window ~/ count;
    return <double>[
      for (var bar = 0; bar < count; bar++)
        samples
                .skip(bar * each)
                .take(each)
                .fold(0.0, (sum, sample) => sum + sample.abs()) /
            each *
            _pixels *
            height *
            0.6,
    ];
  }
}

/// PulseBassHaptics: a tick when the bass jumps.
class PulseBass {
  static const int bins = 8;
  static const Duration _rest = Duration(milliseconds: 220);

  double? _even;
  Duration? _last;

  bool jumps(List<double> spectrum, Duration now) {
    final mean = spectrum.take(bins).fold(0.0, (a, b) => a + b) / bins;
    final before = _even;
    _even = before == null ? mean : before * 0.88 + mean * 0.12;
    final last = _last;
    if (before == null || (last != null && now - last < _rest)) return false;
    if (mean <= before * 1.42 || mean <= 18) return false;
    _last = now;
    return true;
  }
}
