// Port of the web app's tests/question-bank.test.ts: every case, same names,
// same assertions.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/bundled_questions.dart';
import 'package:hoops_trivia/game/catalog.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers.dart';

const QuestionBankConfig config = (
  url: 'https://example.supabase.co',
  key: 'sb_publishable_test',
);

Map<String, Object?> questionRow(int id) => {
  'id': id,
  'category': 'geography',
  'slot_key': 'geography-1',
  'points': 1,
  'question': 'Which city is the answer to question $id?',
  'option_a': 'Athens',
  'option_b': 'Paris',
  'option_c': 'Madrid',
  'option_d': 'Berlin',
  'correct_index': 0,
  'image_url': null,
};

http.Response response(List<Object?> rows, [String? contentRange]) =>
    http.Response(
      jsonEncode(rows),
      200,
      headers: {
        'content-type': 'application/json',
        'content-range': ?contentRange,
      },
    );

QuestionBankClient configuredClient({
  GameStorage? storage,
  http.Client? httpClient,
  DateTime Function()? clock,
  bool Function()? isOnline,
}) => QuestionBankClient(
  url: config.url,
  key: config.key,
  storage: storage,
  httpClient: httpClient,
  clock: clock,
  random: FirstPickRandom(),
  isOnline: isOnline,
);

DateTime at(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);

void main() {
  test('the bundled starter bank has 56 valid questions covering all original slots without image dependencies', () {
    expect(bundledQuestions.length, 56);
    expect({for (final question in bundledQuestions) question.id}.length, 56);
    expect(slotDefinitions.length, 14);
    for (final question in bundledQuestions) {
      expect(question.id, lessThan(0));
      expect(isQuestion(question.toQuestion().toJson()), true);
      expect(question.imageUrl, isNull);
    }
    for (final slot in slotDefinitions) {
      expect(
        bundledQuestions.where((question) => question.slotKey == slot.key),
        hasLength(4),
      );
    }
    expect(isCategories(categoriesJson(bankCategories())), true);
  });

  test('a first launch without network or configuration can immediately play every slot', () async {
    var requests = 0;
    final client = QuestionBankClient(
      httpClient: MockClient((request) async {
        requests += 1;
        throw http.ClientException('No network');
      }),
      random: FirstPickRandom(),
    );
    final categories = await client.refreshCategories();
    expect(categories.length, 5);
    for (final slot in slotDefinitions) {
      final question = await client.getQuestion(slot.key);
      expect(question.slotKey, slot.key);
      expect(question.id, lessThan(0));
    }
    await settle();
    expect(requests, 0);
  });

  test('invalid answer indexes, mismatched slots, missing options and unsafe image URLs are rejected', () {
    final row = questionRow(1);
    expect(parseQuestionRow(row), isNotNull);
    expect(parseQuestionRow({...row, 'correct_index': 4}), isNull);
    expect(parseQuestionRow({...row, 'points': 3}), isNull);
    expect(parseQuestionRow({...row, 'category': 'history'}), isNull);
    expect(parseQuestionRow({...row, 'option_a': ''}), isNull);
    expect(parseQuestionRow({...row, 'option_b': 'Athens'}), isNull);
    expect(parseQuestionRow({...row, 'id': '1'}), isNull);
    expect(parseQuestionRow({...row, 'id': -1}), isNull);
    expect(
      parseQuestionRow({...row, 'image_url': 'javascript:alert(1)'}),
      isNull,
    );
    expect(
      parseQuestionRow({...row, 'image_url': 'http://example.com/image.png'}),
      isNull,
    );
    expect(parseQuestionRow({...row, 'slot_key': 'unknown-1'}), isNull);
    expect(parseQuestionRow(null), isNull);
  });

  test('remote pagination reads beyond 1000 rows and reports complete validated counts', () async {
    final rows = [
      for (var index = 0; index < 1205; index += 1) questionRow(index + 1),
    ];
    final offsets = <int>[];
    final client = MockClient((request) async {
      final offset = int.parse(request.url.queryParameters['offset'] ?? '');
      offsets.add(offset);
      expect(request.url.queryParameters['order'], 'id.asc');
      expect(request.headers['Prefer'], 'count=exact');
      expect(request.headers['Range'], '$offset-${offset + 999}');
      return response(
        rows.sublist(offset, min(offset + 1000, rows.length)),
        '$offset-${min(offset + 999, rows.length - 1)}/${rows.length}',
      );
    });
    final questions = await fetchRemoteQuestions(config, client);
    expect(questions.length, 1205);
    expect(offsets, [0, 1000]);
    expect(bankCategories(questions)[0].slots[0].questionCount, 1205);
    expect(bankCategories(questions)[1].questionCount, 12);
  });

  test(
    'a lower server page cap without a count header does not truncate the bank',
    () async {
      final rows = [
        for (var index = 0; index < 5; index += 1) questionRow(index + 1),
      ];
      final offsets = <int>[];
      final client = MockClient((request) async {
        final offset = int.parse(request.url.queryParameters['offset'] ?? '');
        offsets.add(offset);
        return response(rows.sublist(offset, min(offset + 2, rows.length)));
      });
      expect((await fetchRemoteQuestions(config, client)).length, 5);
      expect(offsets, [0, 2, 4, 5]);
    },
  );

  test('duplicate background refreshes coalesce and do not delay a playable question', () async {
    final pending = Completer<http.Response>();
    var requests = 0;
    final storage = MemoryGameStorage();
    final client = configuredClient(
      storage: storage,
      httpClient: MockClient((request) {
        requests += 1;
        return pending.future;
      }),
    );
    final firstRefresh = client.refreshCategories();
    final secondRefresh = client.refreshCategories();
    expect(firstRefresh, same(secondRefresh));
    expect((await client.getQuestion('geography-1')).id, lessThan(0));
    await settle();
    expect(requests, 1);
    pending.complete(response([questionRow(1)], '0-0/1'));
    final categories = await firstRefresh;
    expect(categories[0].slots[0].questionCount, 1);
    expect((await client.getQuestion('geography-1')).id, 1);
    expect(storage.getItem(questionCacheKey), isNotNull);

    final offlineClient = configuredClient(
      storage: storage,
      isOnline: () => false,
      httpClient: MockClient(
        (request) async => throw StateError('Should not request offline'),
      ),
    );
    expect((await offlineClient.getQuestion('geography-1')).id, 1);
    expect((await offlineClient.getQuestion('history-1')).id, lessThan(0));
  });

  test(
    'failed refreshes retain previous validated cached questions and back off',
    () async {
      final storage = MemoryGameStorage();
      storage.setItem(
        questionCacheKey,
        jsonEncode({
          'version': 1,
          'savedAt': 1,
          'questions': [parseQuestionRow(questionRow(77))?.toJson()],
        }),
      );
      var requests = 0;
      final client = configuredClient(
        storage: storage,
        clock: () => at(2000000),
        httpClient: MockClient((request) async {
          requests += 1;
          throw http.ClientException('Offline');
        }),
      );
      await client.refreshCategories();
      await client.refreshCategories();
      expect((await client.getQuestion('geography-1')).id, 77);
      await settle();
      expect(requests, 1);
    },
  );

  test('image-only remote slots and corrupt cache rows always fall back to answerable text clues', () async {
    final storage = MemoryGameStorage();
    storage.setItem(
      questionCacheKey,
      jsonEncode({
        'version': 1,
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'questions': [
          parseQuestionRow({
            ...questionRow(7),
            'image_url': 'https://example.com/missing.png',
          })?.toJson(),
          {...?parseQuestionRow(questionRow(8))?.toJson(), 'correctIndex': 100},
        ],
      }),
    );
    final client = configuredClient(storage: storage, isOnline: () => false);
    expect(client.getCategories()[0].slots[0].questionCount, 4);
    final question = await client.getQuestion('geography-1');
    expect(question.id, lessThan(0));
    expect(question.imageUrl, isNull);
    storage.setItem(questionCacheKey, '{broken');
    final corrupted = QuestionBankClient(storage: storage);
    expect((await corrupted.getQuestion('player-3')).id, lessThan(0));
  });

  test(
    'a failed later page never replaces a good cache with a partial new bank',
    () async {
      final storage = MemoryGameStorage();
      storage.setItem(
        questionCacheKey,
        jsonEncode({
          'version': 1,
          'savedAt': 1,
          'questions': [parseQuestionRow(questionRow(88))?.toJson()],
        }),
      );
      var requests = 0;
      final client = configuredClient(
        storage: storage,
        clock: () => at(2000000),
        httpClient: MockClient((request) async {
          requests += 1;
          return requests == 1
              ? response([questionRow(90)], '0-0/2')
              : http.Response('', 503);
        }),
      );
      await client.refreshCategories();
      expect(requests, 2);
      expect((await client.getQuestion('geography-1')).id, 88);
    },
  );

  test('excluded questions are avoided where alternatives exist and all-seen slots remain playable', () async {
    final client = QuestionBankClient(random: FirstPickRandom());
    final first = await client.getQuestion('geography-1');
    final second = await client.getQuestion('geography-1', [first.id]);
    expect(second.id, isNot(first.id));
    final all = [
      for (final question in bundledQuestions)
        if (question.slotKey == 'geography-1') question.id,
    ];
    expect((await client.getQuestion('geography-1', all)).id, lessThan(0));
    await expectLater(
      client.getQuestion('missing-slot'),
      throwsA(isA<QuestionBankException>()),
    );
  });

  test('secret keys are not used by the app and unavailable storage never blocks offline play', () async {
    var requests = 0;
    final httpClient = MockClient((request) async {
      requests += 1;
      throw StateError('Must not run');
    });
    final secretClient = QuestionBankClient(
      url: config.url,
      key: 'sb_secret_should_not_ship',
      httpClient: httpClient,
    );
    await secretClient.refreshCategories();
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'role': 'service_role'})))
        .replaceAll('=', '');
    final privilegedClient = QuestionBankClient(
      url: config.url,
      key: 'header.$payload.signature',
      httpClient: httpClient,
    );
    await privilegedClient.refreshCategories();
    await settle();
    expect(requests, 0);
    final client = QuestionBankClient(storage: BlockedStorage());
    expect((await client.getQuestion('history-2')).id, lessThan(0));
  });
}
