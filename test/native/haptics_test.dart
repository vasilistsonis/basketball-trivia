import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/native/haptics.dart';

import 'native_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each moment asks Swift for its own feedback', () async {
    simulateNativeLayer();
    final calls = mockNativeMethods();

    Haptics.select();
    Haptics.correct();
    Haptics.wrong();
    Haptics.finalBuzzer();
    await pumpEventQueue();

    expect(
      [for (final call in calls) (call.method, call.arguments)],
      [
        ('haptic', 'select'),
        ('haptic', 'correct'),
        ('haptic', 'wrong'),
        ('haptic', 'final'),
      ],
    );
  });

  test('a failing platform call never reaches the caller', () async {
    simulateNativeLayer();
    mockNativeMethods((_) async => throw PlatformException(code: 'nope'));

    Haptics.select();
    await pumpEventQueue();
  });

  test('without the native layer nothing is sent', () async {
    simulateNoNativeLayer();
    final calls = mockNativeMethods();

    Haptics.select();
    Haptics.finalBuzzer();
    await pumpEventQueue();

    expect(calls, isEmpty);
  });
}
