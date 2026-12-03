// Remote-bank behaviour beyond the web app's own tests: paging guards,
// limits, the request timeout and the refresh schedule.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers.dart';

const QuestionBankConfig config = (
  url: 'https://example.supabase.co',
  key: 'sb_publishable_test',
);

Map<String, Object?> row(int id, [String question = 'Which city?']) => {
  'id': id,
  'category': 'history',
  'slot_key': 'history-1',
  'points': 1,
  'question': '$question #$id',
  'option_a': 'Athens',
  'option_b': 'Paris',
  'option_c': 'Madrid',
  'option_d': 'Berlin',
  'correct_index': 2,
  'image_url': null,
};

http.Response page(List<Object?> rows, [String? contentRange]) => http.Response(
  jsonEncode(rows),
  200,
  headers: {'content-range': ?contentRange},
);

int offsetOf(http.Request request) =>
    int.parse(request.url.queryParameters['offset'] ?? '');

Matcher throwsBankError(String message) => throwsA(
  isA<QuestionBankException>().having(
    (error) => error.message,
    'message',
    message,
  ),
);

void main() {
  group('fetchRemoteQuestions', () {
    test(
      'requests public, counted, ordered pages of the questions table',
      () async {
        late http.Request seen;
        await fetchRemoteQuestions(
          config,
          MockClient((request) async {
            seen = request;
            return page([row(1)], '0-0/1');
          }),
        );
        expect(seen.method, 'GET');
        expect(seen.url.origin, 'https://example.supabase.co');
        expect(seen.url.path, '/rest/v1/questions');
        expect(seen.url.queryParameters, {
          'select': 'id,category,slot_key,points,question,option_a,option_b,option_c,option_d,correct_index,image_url',
          'order': 'id.asc',
          'limit': '1000',
          'offset': '0',
        });
        expect(seen.headers['apikey'], 'sb_publishable_test');
        expect(seen.headers['Authorization'], 'Bearer sb_publishable_test');
        expect(seen.headers['Prefer'], 'count=exact');
        expect(seen.headers['Range-Unit'], 'items');
        expect(seen.headers['Range'], '0-999');
      },
    );

    test(
      'a 416 after the first page ends the bank; on the first it fails',
      () async {
        final rows = [row(1), row(2), row(3)];
        final questions = await fetchRemoteQuestions(
          config,
          MockClient(
            (request) async =>
                offsetOf(request) == 0 ? page(rows) : http.Response('', 416),
          ),
        );
        expect(questions.map((question) => question.id), [1, 2, 3]);
        await expectLater(
          fetchRemoteQuestions(
            config,
            MockClient((request) async => http.Response('', 416)),
          ),
          throwsBankError('Question bank request failed (416)'),
        );
      },
    );

    test('a server that ignores the offset cannot loop forever', () async {
      await expectLater(
        fetchRemoteQuestions(
          config,
          MockClient((request) async => page([row(1), row(2)])),
        ),
        throwsBankError('Question bank pagination did not advance'),
      );
    });

    test('malformed pages are rejected', () async {
      await expectLater(
        fetchRemoteQuestions(
          config,
          MockClient((request) async => http.Response('{"rows":[]}', 200)),
        ),
        throwsBankError('Invalid question bank response'),
      );
      await expectLater(
        fetchRemoteQuestions(
          config,
          MockClient(
            (request) async =>
                page([for (var id = 1; id <= 1001; id += 1) row(id)]),
          ),
        ),
        throwsBankError('Invalid question bank response'),
      );
      await expectLater(
        fetchRemoteQuestions(
          config,
          MockClient((request) async => http.Response('<html>', 200)),
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test(
      'invalid rows are skipped and duplicate ids keep the latest row',
      () async {
        final questions = await fetchRemoteQuestions(
          config,
          MockClient(
            (request) async => page([
              row(1),
              {...row(2), 'correct_index': 9},
              row(1, 'Updated'),
            ], '0-2/3'),
          ),
        );
        expect(questions, hasLength(1));
        expect(questions.single.question, 'Updated #1');
      },
    );

    test('banks beyond the offline cache limit are refused', () async {
      await expectLater(
        fetchRemoteQuestions(
          config,
          MockClient((request) async => page([row(1)], '0-0/20001')),
        ),
        throwsBankError('Question bank exceeds the offline cache limit'),
      );
      var requests = 0;
      await expectLater(
        fetchRemoteQuestions(
          config,
          MockClient((request) async {
            requests += 1;
            final offset = offsetOf(request);
            return page([
              for (var id = offset + 1; id <= offset + 1000; id += 1) row(id),
            ]);
          }),
        ),
        throwsBankError('Question bank exceeds the offline cache limit'),
      );
      expect(requests, 20);
    });

    test('bodies are read as UTF-8 whatever the declared charset', () async {
      final questions = await fetchRemoteQuestions(
        config,
        MockClient(
          (request) async => http.Response.bytes(
            utf8.encode(jsonEncode([row(1, 'Žalgiris or Fenerbahçe?')])),
            200,
            headers: {
              'content-type': 'application/json; charset=iso-8859-1',
              'content-range': '0-0/1',
            },
          ),
        ),
      );
      expect(questions.single.question, 'Žalgiris or Fenerbahçe? #1');
    });
  });

  group('refresh schedule', () {
    late int now;
    late int requests;
    late MemoryGameStorage storage;

    QuestionBankClient client(
      Future<http.Response> Function(http.Request request) handler, {
      Duration requestTimeout = defaultRequestTimeout,
    }) => QuestionBankClient(
      url: config.url,
      key: config.key,
      storage: storage,
      clock: () => DateTime.fromMillisecondsSinceEpoch(now),
      random: FirstPickRandom(),
      requestTimeout: requestTimeout,
      httpClient: MockClient((request) {
        requests += 1;
        return handler(request);
      }),
    );

    setUp(() {
      now = 1800000000000;
      requests = 0;
      storage = MemoryGameStorage();
    });

    test('a hung request times out and is retried after a minute', () async {
      final bank = client(
        (request) => Completer<http.Response>().future,
        requestTimeout: const Duration(milliseconds: 20),
      );
      final categories = await bank.refreshCategories();
      expect(categories[1].slots[0].questionCount, 4);
      expect(requests, 1);
      now += retryInterval.inMilliseconds - 1;
      await bank.refreshCategories();
      expect(requests, 1);
      now += 1;
      await bank.refreshCategories();
      expect(requests, 2);
    });

    test('a good bank is kept for fifteen minutes', () async {
      final bank = client((request) async => page([row(7)], '0-0/1'));
      await bank.refreshCategories();
      expect(requests, 1);
      expect(bank.getCategories()[1].slots[0].questionCount, 1);
      now += refreshInterval.inMilliseconds - 1;
      await bank.refreshCategories();
      expect(requests, 1);
      now += 1;
      await bank.refreshCategories();
      expect(requests, 2);
    });

    test('the schedule starts from the age of the cache', () async {
      storage.setItem(
        questionCacheKey,
        jsonEncode({
          'version': 1,
          'savedAt': now - const Duration(minutes: 10).inMilliseconds,
          'questions': [parseQuestionRow(row(3))?.toJson()],
        }),
      );
      final bank = client((request) async => page([row(4)], '0-0/1'));
      expect((await bank.getQuestion('history-1')).id, 3);
      await settle();
      expect(requests, 0);
      now += const Duration(minutes: 5).inMilliseconds;
      await bank.refreshCategories();
      expect(requests, 1);
      expect((await bank.getQuestion('history-1')).id, 4);
    });

    test('a cache stamped in the future cannot postpone refreshes', () async {
      storage.setItem(
        questionCacheKey,
        jsonEncode({
          'version': 1,
          'savedAt': now + const Duration(days: 365).inMilliseconds,
          'questions': [parseQuestionRow(row(3))?.toJson()],
        }),
      );
      final bank = client((request) async => page([row(4)], '0-0/1'));
      now += refreshInterval.inMilliseconds;
      await bank.refreshCategories();
      expect(requests, 1);
    });

    test('caches of another version or shape are ignored', () async {
      for (final cache in [
        {
          'version': 2,
          'savedAt': now,
          'questions': [parseQuestionRow(row(3))?.toJson()],
        },
        {
          'version': 1,
          'savedAt': 'now',
          'questions': [parseQuestionRow(row(3))?.toJson()],
        },
        {'version': 1, 'savedAt': now, 'questions': <Object?>[]},
        {
          'version': 1,
          'savedAt': now,
          'questions': {'3': row(3)},
        },
      ]) {
        storage.setItem(questionCacheKey, jsonEncode(cache));
        final bank = QuestionBankClient(
          storage: storage,
          random: FirstPickRandom(),
        );
        expect((await bank.getQuestion('history-1')).id, lessThan(0));
      }
    });

    test('a full device keeps the new bank in memory', () async {
      final bank = QuestionBankClient(
        url: config.url,
        key: config.key,
        storage: BlockedStorage(),
        random: FirstPickRandom(),
        httpClient: MockClient((request) async => page([row(5)], '0-0/1')),
      );
      await bank.refreshCategories();
      expect((await bank.getQuestion('history-1')).id, 5);
    });
  });
}
