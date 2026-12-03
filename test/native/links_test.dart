import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/native/links.dart';

import 'native_test_utils.dart';

const _url = 'https://hoopstrivia.com/privacy.html';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('with the native layer', () {
    setUp(simulateNativeLayer);

    test('sends the URL and reports that it opened', () async {
      final calls = mockNativeMethods((_) async => true);

      expect(await openUrl(_url), isTrue);
      expect(calls.single.method, 'openUrl');
      expect(calls.single.arguments, _url);
    });

    test('reports a link iOS did not open', () async {
      mockNativeMethods((_) async => false);

      expect(await openUrl(_url), isFalse);
    });

    test('a refused URL is false, not an error', () async {
      mockNativeMethods(
        (call) async => throw PlatformException(
          code: 'invalid-arguments',
          message: 'Invalid arguments for openUrl',
          details: call.arguments,
        ),
      );

      expect(await openUrl('javascript:alert(1)'), isFalse);
    });

    test('an unregistered plugin is false, not an error', () async {
      mockNativeMethods((_) async => throw MissingPluginException());

      expect(await openUrl(_url), isFalse);
    });

    test('no reply is false', () async {
      mockNativeMethods();

      expect(await openUrl(_url), isFalse);
    });
  });

  group('without the native layer', () {
    setUp(simulateNoNativeLayer);

    test('sends nothing and reports false', () async {
      final calls = mockNativeMethods((_) async => true);

      expect(await openUrl(_url), isFalse);
      expect(calls, isEmpty);
    });
  });
}
