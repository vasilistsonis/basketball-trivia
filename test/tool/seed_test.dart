import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../tool/seed.dart';
import '../../tool/seed_questions.dart';

SeedQuestion question({
  String category = 'geography',
  String slotKey = 'geography-1',
  int points = 1,
  String text = 'Which city?',
  (String, String, String, String) options = ('A', 'B', 'C', 'D'),
  int correctIndex = 0,
}) => SeedQuestion(
  category: category,
  slotKey: slotKey,
  points: points,
  question: text,
  options: options,
  correctIndex: correctIndex,
);

/// An unsigned JWT that carries only [role], shaped like Supabase's keys.
String jwt(String role) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'role': role})}.signature';
}

void main() {
  group('seed bank', () {
    test('every question passes the checks', () {
      expect(validateQuestions(seedQuestions), isEmpty);
    });

    test('holds the legacy seed, slot by slot', () {
      expect(seedQuestions, hasLength(136));
      expect(slotCounts(seedQuestions), {
        'geography-1': 12,
        'geography-2': 12,
        'geography-3': 12,
        'history-1': 12,
        'history-2': 12,
        'history-3': 12,
        'logo-1': 12,
        'logo-2': 12,
        'missing-1': 10,
        'missing-2': 10,
        'missing-3': 0,
        'player-1': 10,
        'player-2': 10,
        'player-3': 0,
      });
    });

    test('rows use the column names of supabase/schema.sql', () {
      expect(seedQuestions.first.toRow(), {
        'category': 'geography',
        'slot_key': 'geography-1',
        'points': 1,
        'question': 'In which city do the Lakers play their home games?',
        'option_a': 'New York',
        'option_b': 'Los Angeles',
        'option_c': 'Chicago',
        'option_d': 'Houston',
        'correct_index': 1,
      });
    });
  });

  group('board slots', () {
    test('five categories make fourteen slots, Logo stopping at 2', () {
      expect(boardSlots.map((slot) => slot.key), [
        'geography-1',
        'geography-2',
        'geography-3',
        'history-1',
        'history-2',
        'history-3',
        'logo-1',
        'logo-2',
        'missing-1',
        'missing-2',
        'missing-3',
        'player-1',
        'player-2',
        'player-3',
      ]);
      expect(boardSlots[9], (
        key: 'missing-2',
        category: 'guess-whos-missing',
        points: 2,
      ));
    });

    test('counts keep board order and list unknown slots last', () {
      final counts = slotCounts([
        question(slotKey: 'player-3'),
        question(slotKey: 'bonus-9'),
        question(slotKey: 'player-3'),
      ]);
      expect(counts['player-3'], 2);
      expect(counts.keys.last, 'bonus-9');
      expect(counts.values.where((count) => count > 0), [2, 1]);
    });
  });

  group('validateQuestions', () {
    test('accepts a well-formed question', () {
      expect(validateQuestions([question()]), isEmpty);
    });

    test('rejects slot, category and points that disagree', () {
      expect(validateQuestions([question(slotKey: 'geography-4')]), [
        contains('unknown slot key'),
      ]);
      expect(validateQuestions([question(category: 'history')]), [
        contains('worth 1, not history worth 1'),
      ]);
      expect(
        validateQuestions([
          question(
            category: 'guess-whos-missing',
            slotKey: 'missing-1',
            points: 2,
          ),
        ]),
        [contains('worth 1, not guess-whos-missing worth 2')],
      );
      expect(
        validateQuestions([
          question(category: 'logo', slotKey: 'logo-3', points: 3),
        ]),
        [contains('unknown slot key')],
      );
    });

    test('rejects blank and repeated options, case-insensitively', () {
      expect(validateQuestions([question(options: ('A', ' ', 'C', 'D'))]), [
        contains('an option is blank'),
      ]);
      expect(
        validateQuestions([
          question(options: ('Real Madrid', 'B', 'real madrid ', 'D')),
        ]),
        [contains('two options are the same')],
      );
      expect(
        validateQuestions([question(options: ('A', 'B', 'C', 'D' * 501))]),
        [contains('longer than 500')],
      );
    });

    test('rejects a blank question and an answer outside 0 to 3', () {
      expect(validateQuestions([question(text: '  ')]), [
        contains('question is blank'),
      ]);
      expect(validateQuestions([question(correctIndex: 4)]), [
        contains('0 to 3'),
      ]);
      expect(validateQuestions([question(correctIndex: -1)]), [
        contains('0 to 3'),
      ]);
    });

    test('rejects repeated question text, as the table is unique on it', () {
      final problems = validateQuestions([
        question(),
        question(slotKey: 'geography-2', points: 2),
      ]);
      expect(problems, [
        'Question 2 (geography-2): repeats the text of an earlier question',
      ]);
    });
  });

  group('parseEnv', () {
    test('reads keys and values, skipping blanks and comments', () {
      expect(
        parseEnv(
          '# Seeding\n'
          '\n'
          'SUPABASE_URL=https://ref.supabase.co\r\n'
          '  SPACED  =  value with spaces  \n'
          'EMPTY=\n'
          'NO_SEPARATOR\n'
          '=no key\n',
        ),
        {
          'SUPABASE_URL': 'https://ref.supabase.co',
          'SPACED': 'value with spaces',
          'EMPTY': '',
        },
      );
    });

    test('unwraps quotes and keeps everything inside them', () {
      expect(
        parseEnv(
          'DOUBLE="a # not a comment"\n'
          "SINGLE='it=s' # trailing comment\n"
          'UNTERMINATED="open\n',
        ),
        {
          'DOUBLE': 'a # not a comment',
          'SINGLE': 'it=s',
          'UNTERMINATED': '"open',
        },
      );
    });

    test('ends an unquoted value at a spaced # comment only', () {
      expect(parseEnv('URL=https://x.co/#frag  # note\nKEY=abc#def'), {
        'URL': 'https://x.co/#frag',
        'KEY': 'abc#def',
      });
    });

    test('the last definition of a key wins', () {
      expect(parseEnv('A=1\nA=2'), {'A': '2'});
    });
  });

  group('resolveTarget', () {
    final serviceKey = jwt('service_role');

    test('reads .env values and trims the trailing slash', () {
      final target = resolveTarget(
        environment: const {},
        dotenv: {
          'SUPABASE_URL': 'https://ref.supabase.co/',
          'SUPABASE_SERVICE_ROLE_KEY': serviceKey,
        },
      );
      expect(target, (url: 'https://ref.supabase.co', serviceKey: serviceKey));
    });

    test('real environment variables win unless empty', () {
      final target = resolveTarget(
        environment: {
          'SUPABASE_URL': 'https://env.supabase.co',
          'SUPABASE_SERVICE_ROLE_KEY': '',
        },
        dotenv: {
          'SUPABASE_URL': 'https://file.supabase.co',
          'SUPABASE_SERVICE_ROLE_KEY': 'sb_secret_file',
        },
      );
      expect(target, (
        url: 'https://env.supabase.co',
        serviceKey: 'sb_secret_file',
      ));
    });

    test('refuses to run without a service-role key', () {
      Matcher fails(String message) => throwsA(
        isA<SeedException>().having(
          (e) => e.message,
          'message',
          contains(message),
        ),
      );
      SeedTarget resolve(
        String? key, {
        String url = 'https://ref.supabase.co',
      }) => resolveTarget(
        environment: const {},
        dotenv: {'SUPABASE_URL': url, 'SUPABASE_SERVICE_ROLE_KEY': ?key},
      );

      expect(() => resolve(null), fails('Missing SUPABASE_SERVICE_ROLE_KEY'));
      expect(() => resolve(jwt('anon')), fails('not a service-role key'));
      expect(
        () => resolve('sb_publishable_abc'),
        fails('not a service-role key'),
      );
      expect(() => resolve('not-a-key'), fails('not a service-role key'));
      expect(() => resolve(serviceKey, url: ''), fails('Missing SUPABASE_URL'));
      expect(
        () => resolve(serviceKey, url: 'http://ref.supabase.co'),
        fails('must be an https:// URL'),
      );
      expect(
        resolve(serviceKey, url: 'http://127.0.0.1:54321').url,
        'http://127.0.0.1:54321',
      );
    });
  });

  group('replaceQuestions', () {
    const target = (
      url: 'https://ref.supabase.co',
      serviceKey: 'sb_secret_test',
    );
    final questions = [question(), question(text: 'Which arena?')];

    test('with force, deletes every row, then inserts the bank', () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response('', request.method == 'DELETE' ? 204 : 201);
      });

      await replaceQuestions(client, target, questions, force: true);

      expect(requests.map((r) => '${r.method} ${r.url}'), [
        'DELETE https://ref.supabase.co/rest/v1/questions?id=not.is.null',
        'POST https://ref.supabase.co/rest/v1/questions',
      ]);
      const auth = {
        'apikey': 'sb_secret_test',
        'Authorization': 'Bearer sb_secret_test',
        'Content-Type': 'application/json',
      };
      expect(requests[0].headers, auth);
      expect(requests[1].headers, {...auth, 'Prefer': 'return=minimal'});
      expect(jsonDecode(requests[1].body), [
        for (final q in questions) q.toRow(),
      ]);
    });

    test('stops at the first failed request and reports it', () async {
      final methods = <String>[];
      final client = MockClient((request) async {
        methods.add(request.method);
        return http.Response('{"message":"permission denied"}', 401);
      });

      await expectLater(
        replaceQuestions(client, target, questions, force: true),
        throwsA(
          isA<SeedException>().having(
            (e) => e.message,
            'message',
            'Supabase request failed (401): {"message":"permission denied"}',
          ),
        ),
      );
      expect(methods, ['DELETE']);
    });

    /// A table that answers the row count with [status] and [contentRange].
    MockClient table(
      List<http.Request> requests, {
      String? contentRange,
      int status = 200,
    }) => MockClient((request) async {
      requests.add(request);
      if (request.method != 'GET') {
        return http.Response('', request.method == 'DELETE' ? 204 : 201);
      }
      return http.Response(
        '[]',
        status,
        headers: {'content-range': ?contentRange},
      );
    });

    Matcher refusal(String text) => throwsA(
      isA<SeedException>().having((e) => e.message, 'message', contains(text)),
    );

    test('without force, seeds a table that has no rows', () async {
      final requests = <http.Request>[];

      await replaceQuestions(
        table(requests, contentRange: '*/0'),
        target,
        questions,
      );

      expect(requests.map((r) => r.method), ['GET', 'DELETE', 'POST']);
      expect(
        '${requests.first.url}',
        'https://ref.supabase.co/rest/v1/questions?select=id&limit=1',
      );
      expect(requests.first.headers['Prefer'], 'count=exact');
    });

    test('without force, refuses to touch a table that has rows', () async {
      final requests = <http.Request>[];

      await expectLater(
        replaceQuestions(
          table(requests, contentRange: '0-0/908', status: 206),
          target,
          questions,
        ),
        refusal('already holds 908 rows'),
      );
      expect(requests.map((r) => r.method), ['GET']);
    });

    test('without force, refuses when the rows cannot be counted', () async {
      for (final contentRange in [null, '0-0/*', 'nonsense']) {
        final requests = <http.Request>[];
        await expectLater(
          replaceQuestions(
            table(requests, contentRange: contentRange),
            target,
            questions,
          ),
          refusal('Could not count the rows'),
        );
        expect(requests.map((r) => r.method), ['GET']);
      }
      final requests = <http.Request>[];
      await expectLater(
        replaceQuestions(table(requests, status: 404), target, questions),
        refusal('Supabase request failed (404)'),
      );
      expect(requests.map((r) => r.method), ['GET']);
    });
  });
}
