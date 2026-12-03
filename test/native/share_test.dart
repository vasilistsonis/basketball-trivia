import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/native/share.dart';

import 'native_test_utils.dart';

const _text = 'Hoops Trivia · Final score\nSplash 12 — 9 Brick';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('with the native share sheet', () {
    setUp(simulateNativeLayer);

    test('a completed activity is shared', () async {
      final calls = mockNativeMethods((_) async => 'shared');

      expect(await shareResult(_text), ShareOutcome.shared);
      expect(calls.single.method, 'share');
      expect(calls.single.arguments, {
        'text': _text,
        'subject': 'Hoops Trivia · Final score',
      });
    });

    test('a dismissed sheet is cancelled', () async {
      mockNativeMethods((_) async => 'cancelled');

      expect(await shareResult(_text), ShareOutcome.cancelled);
    });

    test('the popover origin is sent in logical pixels', () async {
      final calls = mockNativeMethods((_) async => 'shared');

      await shareResult(_text, origin: const Rect.fromLTWH(10, 20, 300, 44));

      expect((calls.single.arguments as Map<Object?, Object?>)['origin'], {
        'x': 10.0,
        'y': 20.0,
        'width': 300.0,
        'height': 44.0,
      });
    });

    test('a native failure is a ShareUnavailableException', () async {
      mockNativeMethods(
        (_) async => throw PlatformException(
          code: 'share-failed',
          message: 'No activities',
        ),
      );

      await expectLater(
        shareResult(_text),
        throwsA(
          isA<ShareUnavailableException>().having(
            (error) => error.message,
            'message',
            'No activities',
          ),
        ),
      );
    });

    test('an unexpected reply is a ShareUnavailableException', () async {
      mockNativeMethods((_) async => 'maybe');

      await expectLater(
        shareResult(_text),
        throwsA(isA<ShareUnavailableException>()),
      );
    });

    test('an unregistered plugin falls back to the clipboard', () async {
      mockNativeMethods((_) async => throw MissingPluginException());
      final copied = mockClipboard();

      expect(await shareResult(_text), ShareOutcome.copied);
      expect(copied, [_text]);
    });
  });

  group('without the native layer', () {
    setUp(simulateNoNativeLayer);

    test('the text is copied to the clipboard', () async {
      final calls = mockNativeMethods();
      final copied = mockClipboard();

      expect(await shareResult(_text), ShareOutcome.copied);
      expect(copied, [_text]);
      expect(calls, isEmpty);
    });

    test('a clipboard failure is a ShareUnavailableException', () async {
      mockClipboard(fail: true);

      await expectLater(
        shareResult(_text),
        throwsA(isA<ShareUnavailableException>()),
      );
    });
  });
}
