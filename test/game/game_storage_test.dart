// Where the app's files go: the saved match and the sound setting in
// Application Support, which iOS backs up, and the downloaded question bank
// in Caches, which it does not.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/saved_game.dart';
import 'package:hoops_trivia/native/sfx.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers.dart';

/// A fresh, empty directory, deleted after the test.
Directory tempDirectory(String name) {
  final directory = Directory.systemTemp.createTempSync('hoops-$name-');
  addTearDown(() => directory.deleteSync(recursive: true));
  return directory;
}

/// The names of the files in [directory].
Set<String> filesIn(Directory directory) => {
  for (final entry in directory.listSync())
    if (entry is File) entry.uri.pathSegments.last,
};

/// One page of the online bank: a single Geography question.
http.Client onlineBank() => MockClient(
  (request) async => http.Response(
    jsonEncode([
      {
        'id': 7,
        'category': 'geography',
        'slot_key': 'geography-1',
        'points': 1,
        'question': 'Which city hosts the home court?',
        'option_a': 'Athens',
        'option_b': 'Paris',
        'option_c': 'Madrid',
        'option_d': 'Berlin',
        'correct_index': 0,
        'image_url': null,
      },
    ]),
    200,
    headers: {'content-type': 'application/json', 'content-range': '0-0/1'},
  ),
);

QuestionBankClient bankOver(GameStorage storage) => QuestionBankClient(
  url: 'https://example.supabase.co',
  key: 'sb_publishable_test',
  storage: storage,
  httpClient: onlineBank(),
  random: FirstPickRandom(),
);

Never unavailable() =>
    throw const FileSystemException('No such directory on this platform');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('openAppStorage', () {
    test('keeps the game in Application Support and the question cache in '
        'Caches', () async {
      final support = tempDirectory('support');
      final caches = tempDirectory('caches');

      final storage = await openAppStorage(
        supportDirectory: () async => support,
        cacheDirectory: () async => caches,
      );

      expect(
        storage.game,
        isA<FileGameStorage>().having(
          (storage) => storage.directory.path,
          'directory',
          support.path,
        ),
      );
      expect(
        storage.questionCache,
        isA<FileGameStorage>().having(
          (storage) => storage.directory.path,
          'directory',
          caches.path,
        ),
      );
    });

    test('the bank caches its download in Caches; the saved match and the '
        'sound setting stay in Application Support', () async {
      final support = tempDirectory('support');
      final caches = tempDirectory('caches');
      final storage = await openAppStorage(
        supportDirectory: () async => support,
        cacheDirectory: () async => caches,
      );

      await bankOver(storage.questionCache).refreshCategories();
      expect(
        writeSavedGame(
          storage.game,
          createSavedGame(startGame(), DateTime.utc(2026, 12, 4))!,
        ),
        isTrue,
      );
      Sfx.forTesting()
        ..init(storage: storage.game, reduceMotion: false)
        ..setMuted(true);

      expect(filesIn(caches), {'hoops-trivia_questions_v1.json'});
      expect(filesIn(support), {'hoops-trivia_match_v1.json', 'ht-muted.json'});
    });

    test(
      'a cache iOS cleared is a cold start from the built-in questions',
      () async {
        final support = tempDirectory('support');
        final caches = tempDirectory('caches');
        final storage = await openAppStorage(
          supportDirectory: () async => support,
          cacheDirectory: () async => caches,
        );
        await bankOver(storage.questionCache).refreshCategories();
        expect(
          (await bankOver(storage.questionCache).getQuestion('geography-1')).id,
          7,
        );

        for (final file in caches.listSync()) {
          file.deleteSync();
        }

        final relaunched = QuestionBankClient(
          storage: storage.questionCache,
          random: FirstPickRandom(),
        );
        expect((await relaunched.getQuestion('geography-1')).id, lessThan(0));
      },
    );

    test('without a cache directory the question cache stays in memory, '
        'never in Application Support', () async {
      final support = tempDirectory('support');

      final storage = await openAppStorage(
        supportDirectory: () async => support,
        cacheDirectory: unavailable,
      );
      await bankOver(storage.questionCache).refreshCategories();

      expect(storage.game, isA<FileGameStorage>());
      expect(storage.questionCache, isA<MemoryGameStorage>());
      expect(storage.questionCache.getItem(questionCacheKey), isNotNull);
      expect(filesIn(support), isEmpty);
    });

    test('without Application Support the game forgets between launches, '
        'and the cache still goes to Caches', () async {
      final caches = tempDirectory('caches');

      final storage = await openAppStorage(
        supportDirectory: unavailable,
        cacheDirectory: () async => caches,
      );

      expect(storage.game, isA<MemoryGameStorage>());
      expect(
        storage.questionCache,
        isA<FileGameStorage>().having(
          (storage) => storage.directory.path,
          'directory',
          caches.path,
        ),
      );
    });

    test('without either, two separate stores in memory', () async {
      final storage = await openAppStorage(
        supportDirectory: unavailable,
        cacheDirectory: unavailable,
      );

      expect(storage.game, isA<MemoryGameStorage>());
      expect(storage.questionCache, isA<MemoryGameStorage>());
      expect(storage.game, isNot(same(storage.questionCache)));
    });
  });
}
