// The App Store screenshot sets in appstore/screenshots/. The app runs on
// iPhone and iPad (TARGETED_DEVICE_FAMILY 1,2), so App Store Connect needs a
// 6.9" iPhone set and a 13" iPad set before it accepts the build for review.
// Each set is the same six screens, in the order and with the captions that
// appstore/listing.md gives.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

const List<String> _screens = [
  '01-home.jpg',
  '02-setup.jpg',
  '03-board.jpg',
  '04-question.jpg',
  '05-bucket.jpg',
  '06-results.jpg',
];

typedef _Set = ({String name, String folder, int width, int height});

const List<_Set> _sets = [
  (
    name: 'iPhone 6.9"',
    folder: 'appstore/screenshots',
    width: 1320,
    height: 2868,
  ),
  (
    name: 'iPad 13"',
    folder: 'appstore/screenshots/ipad',
    width: 2064,
    height: 2752,
  ),
];

/// What App Store Connect checks in an upload: the pixel size, the number of
/// colour channels (3, so no alpha) and the colour profile, if one is
/// embedded. A JPEG without one is read as sRGB.
typedef _Jpeg = ({int width, int height, int channels, Uint8List? icc});

_Jpeg _readJpeg(File file) {
  final bytes = file.readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  if (data.getUint16(0) != 0xFFD8) fail('${file.path} is not a JPEG.');
  final icc = BytesBuilder();
  var offset = 2;
  while (offset + 4 <= bytes.length) {
    if (bytes[offset] != 0xFF) fail('${file.path}: bad marker at $offset.');
    final marker = bytes[offset + 1];
    if (marker == 0xD9 || marker == 0xDA) break;
    final length = data.getUint16(offset + 2);
    final segment = Uint8List.sublistView(
      bytes,
      offset + 4,
      offset + 2 + length,
    );
    const iccTag = 'ICC_PROFILE\u0000';
    if (marker == 0xE2 &&
        String.fromCharCodes(segment.take(iccTag.length)) == iccTag) {
      icc.add(segment.sublist(iccTag.length + 2));
    }
    final isFrame =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isFrame) {
      final frame = ByteData.sublistView(segment);
      return (
        height: frame.getUint16(1),
        width: frame.getUint16(3),
        channels: segment[5],
        icc: icc.isEmpty ? null : icc.takeBytes(),
      );
    }
    offset += 2 + length;
  }
  fail('${file.path} has no frame header.');
}

/// Whether [profile] is an sRGB profile: an RGB colour space whose
/// description names sRGB (ASCII in a v2 profile, UTF-16 in a v4 one).
bool _isSrgb(Uint8List profile) {
  if (String.fromCharCodes(profile.sublist(16, 20)) != 'RGB ') return false;
  final text = String.fromCharCodes(profile);
  return text.contains('sRGB') || text.contains('\u0000s\u0000R\u0000G\u0000B');
}

void main() {
  for (final set in _sets) {
    group('the ${set.name} set', () {
      test('holds the six screens and nothing else', () {
        final files = [
          for (final entry in Directory(set.folder).listSync())
            if (entry is File && !entry.uri.pathSegments.last.startsWith('.'))
              entry.uri.pathSegments.last,
        ]..sort();
        expect(files, _screens);
      });

      for (final screen in _screens) {
        test('$screen is a ${set.width}×${set.height} sRGB JPEG, no alpha', () {
          final jpeg = _readJpeg(File('${set.folder}/$screen'));
          expect((jpeg.width, jpeg.height), (set.width, set.height));
          expect(jpeg.channels, 3, reason: 'RGB only, no alpha channel');
          if (jpeg.icc case final profile?) {
            expect(_isSrgb(profile), isTrue, reason: 'not an sRGB profile');
          }
        });
      }
    });
  }

  test('listing.md names both sets and a caption for each screen', () {
    final listing = File('appstore/listing.md').readAsStringSync();
    for (final set in _sets) {
      expect(listing, contains('`${set.folder}/`'));
      expect(listing, contains('${set.width}×${set.height}'));
    }
    for (final screen in _screens) {
      expect(
        listing,
        matches(
          RegExp('^\\| ${RegExp.escape(screen)} \\| \\S', multiLine: true),
        ),
      );
    }
  });
}
