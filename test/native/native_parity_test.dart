/// The Dart and Swift halves of the native layer agree on names: every call
/// lib/native makes is one ios/Runner/Native handles, every sound and
/// haptic Dart asks for is one Swift knows, and every clip Swift loads is a
/// bundled asset. The channel tests mock Swift and the Swift tests
/// (ios/RunnerTests) never see Dart, so a rename on one side only would
/// otherwise go unnoticed until sounds or haptics fell silent on a device.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/native/haptics.dart';
import 'package:hoops_trivia/native/links.dart';
import 'package:hoops_trivia/native/native_bridge.dart';
import 'package:hoops_trivia/native/sfx.dart';
import 'package:hoops_trivia/native/share.dart';
import 'package:hoops_trivia/screens/info_sheet.dart';

import 'native_test_utils.dart';

String _swift(String file) =>
    File('ios/Runner/Native/$file').readAsStringSync();

/// The raw values of `enum <name>: String` in [source]: each case's explicit
/// raw value, or else its name.
Set<String> _rawValues(String source, String name) {
  final header = RegExp('enum $name: String\\b[^{]*\\{').firstMatch(source);
  if (header == null) fail('enum $name: String not found');
  final values = <String>{};
  for (final line in source.substring(header.end).split('\n')) {
    final text = line.trim();
    if (text.isEmpty || text.startsWith('//')) continue;
    if (!text.startsWith('case ')) break;
    for (final part in text.substring(5).split(',')) {
      final match = RegExp(r'^(\w+)(?:\s*=\s*"([^"]*)")?$')
          .firstMatch(part.trim());
      if (match == null) fail('Cannot read "$text" in enum $name');
      values.add(match.group(2) ?? match.group(1)!);
    }
  }
  if (values.isEmpty) fail('enum $name has no cases');
  return values;
}

/// The method names `HoopsNativePlugin.handle` switches on.
Set<String> _handledMethods(String plugin) {
  final start = plugin.indexOf('func handle(');
  if (start < 0) fail('HoopsNativePlugin.handle not found');
  final end = plugin.indexOf('default:', start);
  return {
    for (final match in RegExp(
      r'case "([^"]+)":',
    ).allMatches(plugin.substring(start, end)))
      match.group(1)!,
  };
}

String _staticString(String source, String name) {
  final match = RegExp('static let $name = "([^"]+)"').firstMatch(source);
  if (match == null) fail('static let $name not found');
  return match.group(1)!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final plugin = _swift('HoopsNativePlugin.swift');
  final soundEngine = _swift('SoundEngine.swift');

  /// Every call lib/native can make, made once.
  Future<List<MethodCall>> everyCall() async {
    simulateNativeLayer();
    final calls = mockNativeMethods(
      (call) async => switch (call.method) {
        'share' => 'shared',
        'openUrl' => true,
        _ => null,
      },
    );
    Haptics.select();
    Haptics.correct();
    Haptics.wrong();
    Haptics.finalBuzzer();
    Sfx.forTesting()
      ..init(storage: MemoryGameStorage(), reduceMotion: false)
      ..launch()
      ..open()
      ..correct()
      ..wrong()
      ..powerUp()
      ..finalBuzzer(tie: false)
      ..finalBuzzer(tie: true)
      ..setMuted(true);
    await shareResult(
      'Splash 12 — 9 Brick',
      origin: const Rect.fromLTWH(86, 1246, 860, 52),
    );
    await openUrl(privacyPolicyUrl);
    await pumpEventQueue();
    return calls;
  }

  Set<Object?> argumentsOf(List<MethodCall> calls, String method) => {
    for (final call in calls)
      if (call.method == method) call.arguments,
  };

  test('both sides use the same channels', () {
    expect(
      NativeBridge.methods.name,
      _staticString(plugin, 'methodChannelName'),
    );
    expect(
      NativeBridge.connectivity.name,
      _staticString(plugin, 'connectivityChannelName'),
    );
  });

  test('Swift handles every method Dart calls, and no other', () async {
    final calls = await everyCall();

    expect({for (final call in calls) call.method}, _handledMethods(plugin));
  });

  test('every haptic Dart asks for is a HapticFeedback.Kind', () async {
    final calls = await everyCall();

    expect(
      argumentsOf(calls, 'haptic'),
      _rawValues(_swift('HapticFeedback.swift'), 'Kind'),
    );
  });

  test('every sound Dart asks for is a SoundEngine.Effect', () async {
    final calls = await everyCall();

    expect(argumentsOf(calls, 'playSound'), _rawValues(soundEngine, 'Effect'));
  });

  test('Swift reads every share argument Dart sends', () async {
    final calls = await everyCall();
    final share = calls.singleWhere((call) => call.method == 'share');
    final arguments = share.arguments as Map<Object?, Object?>;
    final origin = arguments['origin']! as Map<Object?, Object?>;

    for (final key in [...arguments.keys, ...origin.keys]) {
      expect(plugin, contains('["$key"]'), reason: '$key is never read');
    }
  });

  test('every link Dart opens is one Swift accepts', () async {
    final calls = await everyCall();
    final links = argumentsOf(calls, 'openUrl');

    expect(links, isNotEmpty);
    for (final link in links) {
      final url = Uri.parse(link! as String);
      // HoopsNativePlugin.webURL: an absolute https URL with a host.
      expect(url.scheme, 'https', reason: '$link');
      expect(url.host, isNotEmpty, reason: '$link');
    }
  });

  test('Dart understands every share outcome Swift replies with', () async {
    simulateNativeLayer();
    for (final outcome in _rawValues(_swift('ShareSheet.swift'), 'Outcome')) {
      mockNativeMethods((_) async => outcome);
      expect(
        (await shareResult('Splash 12 — 9 Brick')).name,
        outcome,
        reason: 'Swift replies "$outcome"',
      );
    }
  });

  test('every clip Swift loads is a bundled asset, and every asset is '
      'used', () {
    final clips = {
      for (final match in RegExp(
        r'"(assets/sounds/[^"]+)"',
      ).allMatches(soundEngine))
        match.group(1)!,
    };
    final bundled = {
      for (final file in Directory('assets/sounds').listSync())
        // Hidden files (Finder's .DS_Store) are not sounds.
        if (file is File && !file.uri.pathSegments.last.startsWith('.'))
          'assets/sounds/${file.uri.pathSegments.last}',
    };

    expect(clips, isNotEmpty);
    expect(clips, bundled);
    expect(
      File('pubspec.yaml').readAsLinesSync().map((line) => line.trim()),
      contains('- assets/sounds/'),
    );
  });
}
