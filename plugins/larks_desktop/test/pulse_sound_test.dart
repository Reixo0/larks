import 'dart:math' as math;
import 'dart:typed_data';

import 'package:larks_desktop/src/core/pulse_sound.dart';
import 'package:test/test.dart';

Uint8List tone(double bin, {double loud = 0.5, int samples = 1024}) {
  final data = ByteData(samples * 2);
  for (var i = 0; i < samples; i++) {
    final value = math.sin(2 * math.pi * bin * i / 1024) * loud * 32767;
    data.setInt16(i * 2, value.round(), Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  test('a tone stands out at its own bar', () {
    final sound = PulseSound()..add(tone(5));
    final bars = sound.bars(sound.spectrum(32), height: 1);
    expect(bars, hasLength(32));
    expect(bars.indexOf(bars.reduce(math.max)), 4);
    expect(bars[4], greaterThan(500));
    expect(bars[20], 0);
  });

  test('quiet music is as tall as loud music, silence is flat', () {
    final loud = PulseSound()..add(tone(5, loud: 0.9));
    final quiet = PulseSound()..add(tone(5, loud: 0.02));
    expect(
      quiet.bars(quiet.spectrum(8), height: 1)[4],
      closeTo(loud.bars(loud.spectrum(8), height: 1)[4], 40),
    );
    final silent = PulseSound()..add(Uint8List(4096));
    expect(silent.bars(silent.spectrum(8), height: 1), everyElement(0));
    expect(silent.swings(8, height: 1), everyElement(0));
  });

  test('samples cut in half between two reads stay whole', () {
    final bytes = tone(5);
    final whole = PulseSound()..add(bytes);
    final cut = PulseSound()
      ..add(bytes.sublist(0, 333))
      ..add(bytes.sublist(333));
    expect(cut.spectrum(16), whole.spectrum(16));
  });

  test('height scales the bars, and two readings are evened out', () {
    final sound = PulseSound()..add(tone(5));
    final spectrum = sound.spectrum(8);
    final full = sound.bars(spectrum, height: 1)[4];
    expect(sound.bars(spectrum, height: 0.5)[4], full / 2);
    expect(
      sound.bars(List<double>.filled(8, 0), height: 1)[4],
      closeTo(full / 2, 20),
    );
  });

  test('the bass ticks on a jump, then rests', () {
    final bass = PulseBass();
    const low = <double>[20, 20, 20, 20, 20, 20, 20, 20];
    const high = <double>[90, 90, 90, 90, 90, 90, 90, 90];
    Duration at(int ms) => Duration(milliseconds: ms);
    expect(bass.jumps(low, at(0)), isFalse);
    expect(bass.jumps(low, at(50)), isFalse);
    expect(bass.jumps(high, at(100)), isTrue);
    expect(bass.jumps(high, at(150)), isFalse);
  });
}
