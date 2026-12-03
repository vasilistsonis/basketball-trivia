/// Renders the game's synthesized sound effects into WAV files.
///
/// The web app synthesized its effects live with the Web Audio API
/// (src/sound.ts). The native app plays clips instead, so this tool ports
/// that synthesizer (band-limited oscillators, band-passed noise and the
/// master compressor) to plain Dart and renders each effect offline as
/// 44.1 kHz, 16-bit mono PCM:
///
///     dart run tool/render_sfx.dart [output directory]
///
/// The output directory defaults to assets/sounds. Noise is seeded, so
/// every run produces identical files.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const int sampleRate = 44100;

/// The oscillator shapes of Web Audio's `OscillatorType`.
enum Waveform { sine, triangle, square, sawtooth }

/// A frequency wobble: an LFO of [rate] Hz swinging the pitch by [depth] Hz.
typedef Vibrato = ({double rate, double depth});

/// One sound source in an effect, timed in seconds from the effect's start.
sealed class Voice {
  const Voice({required this.start, required this.dur, required this.vol});

  final double start;
  final double dur;
  final double vol;

  /// When the voice falls silent, in seconds from the effect's start.
  double get end;
}

/// An oscillator through an envelope: `tone()` in sound.ts.
final class Tone extends Voice {
  const Tone({
    required this.freq,
    this.to,
    this.type = Waveform.sine,
    super.start = 0,
    required super.dur,
    super.vol = 0.3,
    this.attack = 0.005,
    this.vibrato,
  });

  final double freq;

  /// The glide target, reached exponentially at the end of [dur].
  final double? to;
  final Waveform type;
  final double attack;
  final Vibrato? vibrato;

  /// The oscillator runs 20 ms past its envelope.
  @override
  double get end => start + dur + 0.02;

  /// Instantaneous frequency [t] seconds into the tone.
  double frequencyAt(double t) {
    final base = switch (to) {
      final target? when t < dur => freq * math.pow(target / freq, t / dur),
      final target? => target,
      null => freq,
    };
    final wobble = switch (vibrato) {
      (:final rate, :final depth)? when t < dur =>
        depth * math.sin(2 * math.pi * rate * t),
      _ => 0.0,
    };
    return base + wobble;
  }

  double gainAt(double t) => _envelope(t, peakAt: attack, peak: vol, end: dur);
}

/// White noise through a band-pass filter whose centre glides from [from]
/// to [to] Hz: `noise()` in sound.ts.
final class Noise extends Voice {
  const Noise({
    super.start = 0,
    required super.dur,
    super.vol = 0.3,
    required this.from,
    required this.to,
  });

  final double from;
  final double to;

  @override
  double get end => start + dur;

  double centreAt(double t) => from * math.pow(to / from, t / dur);

  /// The noise swells over the first 30% of its length, then fades.
  double gainAt(double t) =>
      _envelope(t, peakAt: dur * 0.3, peak: vol, end: dur);
}

/// One rendered effect and the file it is written to.
final class SoundEffect {
  const SoundEffect(this.fileName, this.voices);

  final String fileName;
  final List<Voice> voices;

  /// Length of the rendered clip, in seconds.
  double get duration => voices.map((voice) => voice.end).reduce(math.max);
}

const _note = (g4: 392.0, c5: 523.25, e5: 659.25, g5: 783.99, c6: 1046.5);

/// Every synthesized effect, as `sfx` in sound.ts defines it. The recorded
/// clips (intro.m4a, swish.m4a) are mixed in by the native sound engine.
final List<SoundEffect> soundEffects = [
  // Question sheet slides in.
  const SoundEffect('open.wav', [
    Noise(dur: 0.25, vol: 0.3, from: 400, to: 3000),
    Tone(freq: 330, to: 660, dur: 0.18, vol: 0.3, type: .triangle),
  ]),
  // Correct answer: the rising arpeggio, which starts 0.14 s in so the net
  // swish played with it lands first.
  SoundEffect('correct.wav', [
    for (final (i, freq) in [_note.c5, _note.e5, _note.g5, _note.c6].indexed)
      Tone(
        freq: freq,
        start: 0.14 + i * 0.08,
        dur: i == 3 ? 0.45 : 0.16,
        vol: 0.35,
        type: .triangle,
      ),
  ]),
  // The swish to play with the arpeggio if the recorded one is missing.
  const SoundEffect('swish_fallback.wav', [
    Noise(dur: 0.22, vol: 0.45, from: 5000, to: 1500),
  ]),
  // Wrong answer: a soft falling two-note "miss", informative rather than
  // punishing.
  const SoundEffect('wrong.wav', [
    Tone(
      freq: 392,
      to: 370,
      dur: 0.18,
      vol: 0.4,
      type: .triangle,
      attack: 0.01,
    ),
    Tone(
      freq: 311,
      to: 277,
      start: 0.16,
      dur: 0.38,
      vol: 0.4,
      type: .triangle,
      attack: 0.01,
    ),
  ]),
  // Power-up activated: a rising zap.
  const SoundEffect('power_up.wav', [
    Tone(
      freq: 400,
      to: 1600,
      dur: 0.28,
      vol: 0.4,
      vibrato: (rate: 18, depth: 60),
    ),
    Tone(
      freq: 800,
      to: 3200,
      start: 0.05,
      dur: 0.22,
      vol: 0.15,
      type: .triangle,
    ),
  ]),
  // Final buzzer, then a fanfare, or a flat resolve for a tie.
  SoundEffect('final.wav', _finalBuzzer(tie: false)),
  SoundEffect('final_tie.wav', _finalBuzzer(tie: true)),
];

List<Voice> _finalBuzzer({required bool tie}) {
  final notes = tie
      ? [_note.g4, _note.c5, _note.g4]
      : [_note.g4, _note.c5, _note.e5, _note.g5, _note.c6];
  return [
    const Tone(freq: 220, dur: 0.7, vol: 0.4, type: .square, attack: 0.01),
    const Tone(freq: 223, dur: 0.7, vol: 0.3, type: .sawtooth, attack: 0.01),
    for (final (i, freq) in notes.indexed) ...[
      Tone(
        freq: freq,
        start: 0.85 + i * 0.12,
        dur: i == notes.length - 1 ? 0.9 : 0.2,
        vol: 0.5,
        type: .triangle,
      ),
      // The winning fanfare lands on an octave.
      if (i == notes.length - 1 && !tie)
        Tone(
          freq: freq / 2,
          start: 0.85 + i * 0.12,
          dur: 0.9,
          vol: 0.3,
          type: .triangle,
        ),
    ],
  ];
}

/// Renders [effect] to samples in -1..1, through the master compressor.
Float64List renderEffect(SoundEffect effect, {int seed = 0x5EED}) {
  final samples = Float64List(_frames(effect.duration));
  final random = _XorShift32(seed);
  for (final voice in effect.voices) {
    switch (voice) {
      case Tone():
        _renderTone(voice, samples);
      case Noise():
        _renderNoise(voice, samples, random);
    }
  }
  _compress(samples);
  return samples;
}

/// Encodes [samples] as a 16-bit mono PCM WAV file.
Uint8List encodeWav(Float64List samples) {
  const headerSize = 44;
  final dataSize = samples.length * 2;
  final bytes = ByteData(headerSize + dataSize);
  void ascii(int offset, String text) {
    for (final (i, unit) in text.codeUnits.indexed) {
      bytes.setUint8(offset + i, unit);
    }
  }

  ascii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataSize, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  bytes
    ..setUint32(16, 16, Endian.little) // fmt chunk size
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * 2, Endian.little) // byte rate
    ..setUint16(32, 2, Endian.little) // block align
    ..setUint16(34, 16, Endian.little); // bits per sample
  ascii(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);
  for (final (i, sample) in samples.indexed) {
    final value = (sample * 32767).round().clamp(-32768, 32767);
    bytes.setInt16(headerSize + i * 2, value, Endian.little);
  }
  return bytes.buffer.asUint8List();
}

void main(List<String> arguments) {
  if (arguments.length > 1) {
    stderr.writeln('Usage: dart run tool/render_sfx.dart [output directory]');
    exitCode = 64;
    return;
  }
  final directory = Directory(
    arguments.isEmpty ? 'assets/sounds' : arguments.single,
  );
  if (!directory.existsSync()) {
    stderr.writeln(
      '${directory.path} does not exist: run from the project root or pass '
      'an output directory.',
    );
    exitCode = 66;
    return;
  }
  for (final effect in soundEffects) {
    final file = File('${directory.path}/${effect.fileName}')
      ..writeAsBytesSync(encodeWav(renderEffect(effect)));
    stdout.writeln('${file.path}  ${effect.duration.toStringAsFixed(2)} s');
  }
}

// ── Synthesis ──

/// The floor of every envelope: an exponential ramp cannot start or end at
/// zero, so sound.ts ramps from and to 0.0001 (-80 dB).
const double _floor = 0.0001;

const double _nyquist = sampleRate / 2;

/// Peak of a band-limited square or sawtooth: the Gibbs overshoot,
/// 2·Si(π)/π. Web Audio normalizes its oscillators to a peak of 1.
const double _gibbsPeak = 1.1789797444721672;

int _frames(double seconds) => (seconds * sampleRate).round();

double _expRamp(double from, double to, double progress) =>
    from * math.pow(to / from, progress);

/// `exponentialRampToValueAtTime` from the floor up to [peak] at [peakAt],
/// then back down to the floor at [end], where it holds.
double _envelope(
  double t, {
  required double peakAt,
  required double peak,
  required double end,
}) {
  if (t <= peakAt) return _expRamp(_floor, peak, t / peakAt);
  if (t <= end) return _expRamp(peak, _floor, (t - peakAt) / (end - peakAt));
  return _floor;
}

void _renderTone(Tone tone, Float64List out) {
  final first = _frames(tone.start);
  final length = math.min(_frames(tone.end - tone.start), out.length - first);
  var phase = 0.0; // in cycles
  for (var k = 0; k < length; k++) {
    final t = k / sampleRate;
    final frequency = tone.frequencyAt(t);
    out[first + k] += _oscillator(tone.type, phase, frequency) * tone.gainAt(t);
    phase = (phase + frequency / sampleRate) % 1.0;
  }
}

/// One sample of a band-limited [type] wave at [phase] (in cycles).
///
/// Like Web Audio's oscillators, the wave is the Fourier series of its shape
/// cut off below Nyquist, so high harmonics never alias.
double _oscillator(Waveform type, double phase, double frequency) {
  final x = 2 * math.pi * phase;
  if (type == Waveform.sine) return math.sin(x);
  final harmonics = math.max(1, (_nyquist / frequency).floor());
  // sin(n·x) by the recurrence sin((n+1)x) = 2·cos(x)·sin(nx) − sin((n−1)x).
  final twoCos = 2 * math.cos(x);
  var previous = 0.0;
  var current = math.sin(x);
  var sum = 0.0;
  for (var n = 1; n <= harmonics; n++) {
    sum += _harmonic(type, n) * current;
    final next = twoCos * current - previous;
    previous = current;
    current = next;
  }
  return switch (type) {
    Waveform.square || Waveform.sawtooth => sum / _gibbsPeak,
    Waveform.sine || Waveform.triangle => sum,
  };
}

/// The sine coefficient of harmonic [n], as the Web Audio spec defines the
/// built-in waveforms.
double _harmonic(Waveform type, int n) => switch (type) {
  Waveform.sine => n == 1 ? 1 : 0,
  Waveform.square => n.isOdd ? 4 / (n * math.pi) : 0,
  Waveform.sawtooth => (n.isOdd ? 2 : -2) / (n * math.pi),
  Waveform.triangle =>
    n.isOdd ? (n % 4 == 1 ? 8 : -8) / (math.pi * math.pi * n * n) : 0,
};

/// Seeded white noise through a Q = 1.2 band-pass biquad whose centre is
/// recomputed every sample as it glides, as Web Audio does for an automated
/// filter frequency.
void _renderNoise(Noise noise, Float64List out, _XorShift32 random) {
  const q = 1.2;
  final first = _frames(noise.start);
  final length = math.min(_frames(noise.dur), out.length - first);
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  for (var k = 0; k < length; k++) {
    final t = k / sampleRate;
    final x = random.nextDouble() * 2 - 1;
    // Band-pass coefficients from the Web Audio spec (b1 = 0).
    final w0 = 2 * math.pi * noise.centreAt(t) / sampleRate;
    final alpha = math.sin(w0) / (2 * q);
    final a0 = 1 + alpha;
    final y =
        (alpha * x - alpha * x2 + 2 * math.cos(w0) * y1 - (1 - alpha) * y2) /
        a0;
    x2 = x1;
    x1 = x;
    y2 = y1;
    y1 = y;
    out[first + k] += y * noise.gainAt(t);
  }
}

/// The master chain: unity gain into a DynamicsCompressorNode (threshold
/// -6 dB, knee 6 dB, ratio 8, attack 2 ms, release 150 ms), which keeps
/// layered sounds loud without clipping.
///
/// A peak detector feeds a soft-knee curve; the gain reduction is smoothed
/// with the attack and release times. As in browsers, the detector looks
/// 6 ms ahead so the attack lands before a transient, and the makeup gain
/// is (1 / gain of the curve at 0 dBFS)^0.6, as the Web Audio spec has it.
void _compress(Float64List samples) {
  final lookahead = _frames(0.006);
  final attack = math.exp(-1 / (0.002 * sampleRate));
  final release = math.exp(-1 / (0.15 * sampleRate));
  final makeup = -0.6 * _compressionCurve(0);
  final dry = Float64List.fromList(samples);
  var reduction = 0.0; // dB, never positive
  for (var i = 0; i < samples.length; i++) {
    final ahead = i + lookahead < dry.length ? dry[i + lookahead].abs() : 0.0;
    final level = 20 * math.log(math.max(ahead, 1e-9)) / math.ln10;
    final target = _compressionCurve(level) - level;
    final coefficient = target < reduction ? attack : release;
    reduction = target + coefficient * (reduction - target);
    samples[i] = dry[i] * math.pow(10, (reduction + makeup) / 20);
  }
}

/// The compressor's static curve, input level to output level in dB: unity
/// below the threshold, a quadratic knee over the 6 dB above it, then 8:1.
double _compressionCurve(double level) {
  const threshold = -6.0, knee = 6.0, ratio = 8.0;
  final over = level - threshold;
  if (over <= 0) return level;
  if (over <= knee) return level + (1 / ratio - 1) * over * over / (2 * knee);
  return threshold + knee / 2 * (1 + 1 / ratio) + (over - knee) / ratio;
}

/// Xorshift32: tiny and fully specified, so the noise is the same on every
/// machine and Dart version (dart:math's Random promises neither).
final class _XorShift32 {
  _XorShift32(int seed) : _state = math.max(1, seed & 0xFFFFFFFF);

  int _state;

  /// Uniform in [0, 1).
  double nextDouble() {
    var x = _state;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _state = x;
    return x / 4294967296;
  }
}
