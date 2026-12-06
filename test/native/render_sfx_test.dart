import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/render_sfx.dart' as render_sfx;

/// Each clip lasts until its last voice falls silent; a tone's oscillator
/// runs 20 ms past its envelope.
const _durations = {
  'open.wav': 0.25,
  'correct.wav': 0.85,
  'swish_fallback.wav': 0.22,
  'wrong.wav': 0.56,
  'power_up.wav': 0.30,
  'final.wav': 2.25,
  'final_tie.wav': 2.01,
};

String _ascii(Uint8List bytes, int offset) =>
    String.fromCharCodes(bytes.sublist(offset, offset + 4));

Int16List _pcm(Uint8List wav) {
  final data = ByteData.sublistView(wav, 44);
  return Int16List.fromList([
    for (var i = 0; i < data.lengthInBytes ~/ 2; i++)
      data.getInt16(i * 2, Endian.little),
  ]);
}

void main() {
  test('renders every synthesized effect', () {
    expect([
      for (final effect in render_sfx.soundEffects) effect.fileName,
    ], unorderedEquals(_durations.keys));
  });

  for (final effect in render_sfx.soundEffects) {
    group(effect.fileName, () {
      late Uint8List wav;

      setUpAll(() {
        wav = render_sfx.encodeWav(render_sfx.renderEffect(effect));
      });

      test('is a 44.1 kHz 16-bit mono PCM WAV', () {
        final header = ByteData.sublistView(wav);
        final dataSize = wav.length - 44;
        expect(_ascii(wav, 0), 'RIFF');
        expect(header.getUint32(4, Endian.little), 36 + dataSize);
        expect(_ascii(wav, 8), 'WAVE');
        expect(_ascii(wav, 12), 'fmt ');
        expect(header.getUint32(16, Endian.little), 16);
        expect(header.getUint16(20, Endian.little), 1); // PCM
        expect(header.getUint16(22, Endian.little), 1); // mono
        expect(header.getUint32(24, Endian.little), 44100);
        expect(header.getUint32(28, Endian.little), 88200);
        expect(header.getUint16(32, Endian.little), 2);
        expect(header.getUint16(34, Endian.little), 16);
        expect(_ascii(wav, 36), 'data');
        expect(header.getUint32(40, Endian.little), dataSize);
      });

      test('lasts as long as its voices', () {
        final frames = (wav.length - 44) ~/ 2;
        final expected = _durations[effect.fileName];
        expect(expected, isNotNull);
        expect(frames, ((expected ?? 0) * 44100).round());
      });

      test('is audible and never clips', () {
        final peak = _pcm(wav)
            .fold(0, (peak, s) => s.abs() > peak ? s.abs() : peak);
        expect(peak, lessThan(32767));
        expect(peak, greaterThan(32767 * 0.1));
      });

      test('renders identically every time', () {
        expect(render_sfx.encodeWav(render_sfx.renderEffect(effect)), wav);
      });

      test('matches the checked-in asset', () {
        final asset = File('assets/sounds/${effect.fileName}');
        expect(
          asset.readAsBytesSync(),
          wav,
          reason: 'Re-run `dart run tool/render_sfx.dart`.',
        );
      });
    });
  }

  test('the arpeggio leaves 0.14 s for the swish', () {
    final correct = render_sfx.soundEffects.singleWhere(
      (effect) => effect.fileName == 'correct.wav',
    );
    final samples = render_sfx.renderEffect(correct);
    final lead = (0.14 * 44100).round();

    expect(samples.sublist(0, lead).every((s) => s == 0), isTrue);
    expect(samples.sublist(lead, lead + 441).any((s) => s != 0), isTrue);
  });

  test('a different seed gives different noise', () {
    final open = render_sfx.soundEffects.first;
    expect(
      render_sfx.renderEffect(open, seed: 1),
      isNot(render_sfx.renderEffect(open, seed: 2)),
    );
  });

  test('the CLI writes every clip to the given directory', () {
    final directory = Directory.systemTemp.createTempSync('render_sfx');
    addTearDown(() => directory.deleteSync(recursive: true));

    render_sfx.main([directory.path]);

    expect(
      directory.listSync().map((file) => file.uri.pathSegments.last),
      unorderedEquals(_durations.keys),
    );
  });
}
