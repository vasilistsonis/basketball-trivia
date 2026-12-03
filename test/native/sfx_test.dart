import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/native/sfx.dart';

import 'native_test_utils.dart';

/// Storage whose writes always fail, like a full disk.
final class _ReadOnlyStorage extends MemoryGameStorage {
  @override
  void setItem(String key, String value) =>
      throw const FileSystemException('No space left on device');
}

List<String?> _sounds(List<MethodCall> calls) => [
  for (final call in calls)
    if (call.method == 'playSound') call.arguments as String?,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('mute preference', () {
    test('Reduce Motion decides when there is no stored choice', () {
      final quiet = Sfx.forTesting()
        ..init(storage: MemoryGameStorage(), reduceMotion: true);
      final loud = Sfx.forTesting()
        ..init(storage: MemoryGameStorage(), reduceMotion: false);

      expect(quiet.isMuted, isTrue);
      expect(loud.isMuted, isFalse);
    });

    test('an explicit choice wins over Reduce Motion', () {
      final muted = Sfx.forTesting()
        ..init(
          storage: MemoryGameStorage({'ht-muted': '1'}),
          reduceMotion: false,
        );
      final unmuted = Sfx.forTesting()
        ..init(
          storage: MemoryGameStorage({'ht-muted': '0'}),
          reduceMotion: true,
        );

      expect(muted.isMuted, isTrue);
      expect(unmuted.isMuted, isFalse);
    });

    test('setMuted stores the choice and notifies listeners', () {
      final storage = MemoryGameStorage();
      final sfx = Sfx.forTesting()..init(storage: storage, reduceMotion: false);
      final heard = <bool>[];
      sfx.muted.addListener(() => heard.add(sfx.muted.value));

      sfx.setMuted(true);
      expect(storage.getItem('ht-muted'), '1');
      sfx.toggleMuted();
      expect(storage.getItem('ht-muted'), '0');

      expect(heard, [true, false]);
      expect(sfx.isMuted, isFalse);
    });

    test('a failed write keeps the choice for the session', () {
      final sfx = Sfx.forTesting()
        ..init(storage: _ReadOnlyStorage(), reduceMotion: false);

      sfx.setMuted(true);

      expect(sfx.isMuted, isTrue);
    });
  });

  group('with the native sound engine', () {
    late List<MethodCall> calls;
    late Sfx sfx;

    setUp(() {
      simulateNativeLayer();
      calls = mockNativeMethods();
      sfx = Sfx.forTesting()
        ..init(storage: MemoryGameStorage(), reduceMotion: false);
    });

    test('each moment plays its effect', () async {
      sfx
        ..open()
        ..correct()
        ..wrong()
        ..powerUp()
        ..finalBuzzer(tie: false)
        ..finalBuzzer(tie: true);
      await pumpEventQueue();

      expect(_sounds(calls), [
        'open',
        'correct',
        'wrong',
        'powerUp',
        'final',
        'finalTie',
      ]);
    });

    test('the launch sound plays once per session', () async {
      sfx
        ..launch()
        ..launch();
      await pumpEventQueue();

      expect(_sounds(calls), ['intro']);
    });

    test('a launch while muted uses up the intro', () async {
      sfx
        ..setMuted(true)
        ..launch()
        ..setMuted(false)
        ..launch();
      await pumpEventQueue();

      expect(_sounds(calls), isEmpty);
    });

    test('muting stops what is playing and silences what follows', () async {
      sfx
        ..setMuted(true)
        ..open()
        ..correct();
      await pumpEventQueue();

      expect([for (final call in calls) call.method], ['stopSounds']);
    });

    test('unmuting sends nothing', () async {
      sfx
        ..setMuted(true)
        ..setMuted(false);
      await pumpEventQueue();

      expect([for (final call in calls) call.method], ['stopSounds']);
    });
  });

  test('without the native layer every call is a no-op', () async {
    simulateNoNativeLayer();
    final calls = mockNativeMethods();
    final sfx = Sfx.forTesting()
      ..init(storage: MemoryGameStorage(), reduceMotion: false);

    sfx
      ..launch()
      ..open()
      ..correct()
      ..setMuted(true);
    await pumpEventQueue();

    expect(calls, isEmpty);
    expect(sfx.isMuted, isTrue);
  });
}
