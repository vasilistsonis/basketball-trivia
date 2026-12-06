import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/bundled_questions.dart';
import 'package:hoops_trivia/game/catalog.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';

import 'helpers.dart';

Map<String, Object?> questionJson([
  Map<String, Object?> overrides = const {},
]) => {
  'id': '12',
  'category': 'history',
  'points': 2,
  'question': 'Which team won the 2011 NBA title?',
  'options': [
    'Dallas Mavericks',
    'Miami Heat',
    'Chicago Bulls',
    'Boston Celtics',
  ],
  'correctIndex': 0,
  ...overrides,
};

String jwt(Map<String, Object?> payload) {
  final encoded = base64Url
      .encode(utf8.encode(jsonEncode(payload)))
      .replaceAll('=', '');
  return 'header.$encoded.signature';
}

void main() {
  group('models', () {
    test('identifiers map to and from the legacy strings', () {
      expect(
        CategoryId.fromId('guess-whos-missing'),
        CategoryId.guessWhosMissing,
      );
      expect(CategoryId.guessThePlayer.id, 'guess-the-player');
      expect(CategoryId.fromId('missing'), isNull);
      expect(CategoryId.fromId(null), isNull);
      expect(GamePhase.fromId('team-setup'), GamePhase.teamSetup);
      expect(GamePhase.gameOver.id, 'game-over');
      expect(PowerUpKind.fromId('double'), PowerUpKind.doublePoints);
      expect(PowerUpKind.fromId('fifty-fifty'), PowerUpKind.fiftyFifty);
      expect(PowerUpKind.fromId(2), isNull);
    });

    test('copyWith keeps or replaces fields and can clear nullable ones', () {
      final state = openQuestion(startGame());
      expect(state.copyWith(), state);
      expect(state.copyWith(), isNot(same(state)));
      final cleared = state.copyWith(
        gameId: () => null,
        currentQuestion: () => null,
        currentSlotKey: () => null,
        selectedAnswerIndex: () => null,
      );
      expect(cleared.gameId, isNull);
      expect(cleared.currentQuestion, isNull);
      expect(cleared.currentSlotKey, isNull);
      expect(cleared.phase, GamePhase.question);
      final question = openQuestionOf(state)
          .copyWith(imageUrl: () => 'https://example.com/a.png');
      expect(question.imageUrl, 'https://example.com/a.png');
      expect(question.copyWith(imageUrl: () => null).imageUrl, isNull);
      const answered = AnsweredSlot(
        slotKey: 'logo-1',
        answeredByTeam: 1,
        correct: true,
        questionId: '-25',
        selectedIndex: 0,
        correctIndex: 0,
        pointsAwarded: 2,
        powerUp: PowerUpKind.doublePoints,
      );
      expect(answered.copyWith(powerUp: () => null).powerUp, isNull);
      expect(answered.copyWith(pointsAwarded: 1).pointsAwarded, 1);
    });

    test('equality is deep, and answer order is part of a match', () {
      final first = correctAnswer(openQuestion(startGame()));
      final second = correctAnswer(openQuestion(startGame()));
      expect(first, second);
      expect(first.hashCode, second.hashCode);
      final answers = first.answeredSlots;
      const extra = AnsweredSlot(
        slotKey: 'logo-1',
        answeredByTeam: 1,
        correct: false,
        questionId: '-25',
        selectedIndex: 1,
        correctIndex: 0,
        pointsAwarded: 0,
        powerUp: null,
      );
      final forward = first.copyWith(
        answeredSlots: {...answers, 'logo-1': extra},
      );
      final backward = first.copyWith(
        answeredSlots: {'logo-1': extra, ...answers},
      );
      expect(forward, isNot(backward));
      expect(forward.answeredSlots.keys, ['geography-3', 'logo-1']);
    });

    test('collections are read-only', () {
      final state = openQuestion(startGame());
      expect(() => state.teams.add(defaultTeams[0]), throwsUnsupportedError);
      expect(() => state.answeredSlots.clear(), throwsUnsupportedError);
      expect(() => state.seenQuestionIds.add('1'), throwsUnsupportedError);
      expect(
        () => openQuestionOf(state).options.add('Fifth'),
        throwsUnsupportedError,
      );
      expect(
        () => state.categories[0].slots.removeLast(),
        throwsUnsupportedError,
      );
    });

    test('a bank entry becomes a match question with a string id', () {
      final entry = bundledQuestions[8];
      final question = entry.toQuestion();
      expect(question.id, '-9');
      expect(question.category, CategoryId.geography);
      expect(question.points, 3);
      expect(question.options, entry.options);
      expect(entry.hasImage, false);
      expect(
        entry.copyWith(imageUrl: () => 'https://example.com/a.png').hasImage,
        true,
      );
    });

    test('the bundled bank keeps its order, ids and typography', () {
      expect(bundledQuestions.first.id, -1);
      expect(bundledQuestions.last.id, -56);
      expect(
        bundledQuestions[9].question,
        'Fenerbahçe’s Ülker Sports Arena is in which Istanbul district?',
      );
      expect(bundledQuestions[35].options[2], 'Jonas Valančiūnas');
      expect(
        {for (final question in bundledQuestions) question.slotKey},
        {for (final slot in slotDefinitions) slot.key},
      );
    });
  });

  group('catalog', () {
    test('the board has five categories and fourteen slots in order', () {
      expect(
        categoryDefinitions.map((definition) => definition.id),
        CategoryId.values,
      );
      expect(slotDefinitions.map((slot) => slot.key), [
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
      expect(findSlot('missing-2')?.category, CategoryId.guessWhosMissing);
      expect(findSlot('missing-2')?.points, 2);
      expect(findSlot('logo-3'), isNull);
    });

    test('categoriesFromCounts fills missing slots with zero', () {
      final categories = categoriesFromCounts({'logo-2': 7, 'history-1': 2});
      expect(categories[1].slots[0].questionCount, 2);
      expect(categories[1].questionCount, 2);
      expect(categories[2].slots.map((slot) => slot.questionCount), [0, 7]);
      expect(categories[2].label, 'Logo');
      expect(categories[3].label, "Who's Missing?");
      expect(isCategories(categoriesJson(categories)), false);
    });

    test('string, integer and index checks follow JavaScript semantics', () {
      expect(isNonEmptyString('ok'), true);
      expect(isNonEmptyString('  '), false);
      expect(isNonEmptyString('x' * 501), false);
      expect(isNonEmptyString('x' * 30, 30), true);
      expect(isNonEmptyString(3), false);
      expect(isSafeInteger(3), true);
      expect(isSafeInteger(3.0), true);
      expect(isSafeInteger(3.5), false);
      expect(isSafeInteger(9007199254740991), true);
      expect(isSafeInteger(9007199254740992), false);
      expect(isSafeInteger(double.infinity), false);
      expect(isSafeInteger('3'), false);
      expect(isIndex(0), true);
      expect(isIndex(3.0), true);
      expect(isIndex(4), false);
      expect(isIndex(-1), false);
      expect(isIndex(null), false);
      expect(isRecord({'a': 1}), true);
      expect(isRecord([1]), false);
      expect(isRecord(null), false);
      expect(isCategoryId('logo'), true);
      expect(isCategoryId('Logo'), false);
    });

    test('image URLs must be https without credentials', () {
      expect(isImageUrl('https://cdn.example.com/a.png'), true);
      expect(isImageUrl('HTTPS://cdn.example.com/a.png'), true);
      expect(isImageUrl('http://cdn.example.com/a.png'), false);
      expect(isImageUrl('https://user@cdn.example.com/a.png'), false);
      expect(isImageUrl('https://user:secret@cdn.example.com/a.png'), false);
      expect(isImageUrl('https://:secret@cdn.example.com/a.png'), false);
      expect(isImageUrl('javascript:alert(1)'), false);
      expect(isImageUrl('data:image/png;base64,AAAA'), false);
      expect(isImageUrl('https://'), false);
      // Read like the browser's URL parser: outer whitespace is ignored...
      expect(isImageUrl(' https://cdn.example.com/a.png\n'), true);
      // ...but a space inside the host or an impossible port is not.
      expect(isImageUrl('https://cdn.exa mple.com/a.png'), false);
      expect(isImageUrl('https://cdn.example.com:70000/a.png'), false);
      expect(isImageUrl('https://cdn.example.com/${'a' * 2040}'), false);
      expect(isImageUrl(null), false);
    });

    test('questions need four distinct options and in-range fields', () {
      expect(isQuestion(questionJson()), true);
      expect(isQuestion(questionJson({'points': 2.0})), true);
      expect(
        isQuestion(questionJson({'imageUrl': 'https://example.com/a.png'})),
        true,
      );
      expect(isQuestion(questionJson({'imageUrl': null})), false);
      expect(isQuestion(questionJson({'imageUrl': ''})), false);
      expect(
        isQuestion(
          questionJson({
            'options': ['Dallas', ' dallas ', 'Miami', 'Boston'],
          }),
        ),
        false,
      );
      expect(
        isQuestion(
          questionJson({
            'options': ['A', 'B', 'C'],
          }),
        ),
        false,
      );
      expect(
        isQuestion(
          questionJson({
            'options': ['A', 'B', 'C', 4],
          }),
        ),
        false,
      );
      expect(
        isQuestion(
          questionJson({
            'options': ['A', 'B', 'C', 'x' * 501],
          }),
        ),
        false,
      );
      expect(isQuestion(questionJson({'points': 4})), false);
      expect(isQuestion(questionJson({'points': 0})), false);
      expect(isQuestion(questionJson({'correctIndex': 4})), false);
      expect(isQuestion(questionJson({'category': 'trivia'})), false);
      expect(isQuestion(questionJson({'id': ''})), false);
      expect(isQuestion(questionJson({'id': 12})), false);
      expect(isQuestion(questionJson({'id': 'x' * 101})), false);
      expect(isQuestion(questionJson({'question': 'x' * 4001})), false);
      expect(isQuestion({...questionJson()}..remove('correctIndex')), false);
      expect(isQuestion([questionJson()]), false);
    });

    test('boards must match the fixed layout with playable counts', () {
      List<Map<String, Object?>> board() => categoriesJson(bankCategories());
      expect(isCategories(board()), true);
      expect(isCategories(board().sublist(1)), false);
      expect(isCategories(board().reversed.toList()), false);
      expect(
        isCategories(board()..[0] = {...board()[0], 'color': '#3b4d8a'}),
        true,
      );
      expect(
        isCategories(board()..[0] = {...board()[0], 'color': 'navy'}),
        false,
      );
      expect(
        isCategories(board()..[0] = {...board()[0], 'questionCount': 13}),
        false,
      );
      expect(isCategories(board()..[0] = {...board()[0], 'label': ' '}), false);
      expect(
        isCategories(board()..[0] = {...board()[0], 'icon': 'x' * 21}),
        false,
      );
      final zeroSlot = categoriesFromCounts({
        for (final slot in slotDefinitions) slot.key: 1,
      })..[0] = categoriesFromCounts({})[0];
      expect(isCategories(categoriesJson(zeroSlot)), false);
      expect(
        isCategories(
          categoriesJson(
            categoriesFromCounts({
              for (final slot in slotDefinitions) slot.key: 100001,
            }),
          ),
        ),
        false,
      );
      expect(parseCategories(board()), bankCategories());
    });
  });

  group('question bank configuration', () {
    test('publishable keys and anon JWTs are accepted for an https origin', () {
      expect(
        publicConfig(
          'https://Example.supabase.co/rest/v1/',
          'sb_publishable_x',
        ),
        (url: 'https://example.supabase.co', key: 'sb_publishable_x'),
      );
      expect(
        publicConfig(
          ' https://example.supabase.co \n',
          'sb_publishable_x',
        )?.url,
        'https://example.supabase.co',
      );
      final anon = jwt({'role': 'anon', 'ref': 'Žal'});
      expect(publicConfig('https://example.supabase.co', anon)?.key, anon);
    });

    test('anything unsafe or missing falls back to the bundled bank', () {
      expect(publicConfig(null, 'sb_publishable_x'), isNull);
      expect(publicConfig('https://example.supabase.co', ''), isNull);
      expect(
        publicConfig('http://example.supabase.co', 'sb_publishable_x'),
        isNull,
      );
      expect(
        publicConfig('https://user:pw@example.supabase.co', 'sb_publishable_x'),
        isNull,
      );
      expect(publicConfig('not a url', 'sb_publishable_x'), isNull);
      expect(
        publicConfig('https://example.supabase.co', 'sb_secret_x'),
        isNull,
      );
      expect(
        publicConfig(
          'https://example.supabase.co',
          jwt({'role': 'service_role'}),
        ),
        isNull,
      );
      expect(publicConfig('https://example.supabase.co', jwt({})), isNull);
      expect(publicConfig('https://example.supabase.co', 'a.%%%.c'), isNull);
      expect(publicConfig('https://example.supabase.co', 'a.bnVsbA.c'), isNull);
    });
  });

  group('reducer helpers', () {
    test('effective points double, halve rounding up, or stay', () {
      final state = openQuestion(startGame(), 'history-3');
      expect(effectivePoints(state), 3);
      expect(effectivePoints(gameReducer(state, const UseDouble())), 6);
      expect(effectivePoints(gameReducer(state, const UseFiftyFifty())), 2);
      expect(effectivePoints(startGame()), 0);
    });

    test('fifty-fifty picks two distinct wrong options', () {
      for (var seed = 0; seed < 50; seed += 1) {
        for (var correct = 0; correct < 4; correct += 1) {
          final picked = pickFiftyFiftyEliminations(correct, Random(seed));
          expect(picked, hasLength(2));
          expect(picked.toSet(), hasLength(2));
          expect(picked, isNot(contains(correct)));
          expect(picked.every((index) => index >= 0 && index < 4), true);
        }
      }
      final seen = {
        for (var seed = 0; seed < 200; seed += 1)
          pickFiftyFiftyEliminations(0, Random(seed)).join(','),
      };
      expect(seen.length, 6);
    });

    test('team names are trimmed, clipped and defaulted; colours checked', () {
      var state = gameReducer(
        createInitialState(bankCategories()),
        const StartSetup(),
      );
      state = gameReducer(
        state,
        SetTeams([
          Team(name: '   ', color: 'orange', score: 50),
          Team(name: '${'x' * 40} ', color: '#abcdef', score: 3),
        ]),
      );
      expect(state.teams, [
        const Team(name: 'Team 1', color: '#E85D1E', score: 0),
        Team(name: 'x' * 30, color: '#abcdef', score: 0),
      ]);
      expect(
        gameReducer(
          state,
          const SetTeams([Team(name: 'A', color: '#000000', score: 0)]),
        ),
        same(state),
      );
      expect(gameReducer(state, const StartGame()), same(state));
      expect(gameReducer(state, const StartGame(gameId: '')), same(state));
    });

    test('saves are stamped like toISOString()', () {
      final state = startGame();
      expect(
        createSavedGame(
          state,
          DateTime.utc(2026, 9, 10, 18, 45, 12, 345, 678),
        )?.savedAt,
        '2026-09-10T18:45:12.345Z',
      );
      final local = DateTime(2026, 1, 2, 3, 4, 5);
      expect(
        createSavedGame(state, local)?.savedAt,
        local.toUtc().toIso8601String(),
      );
      expect(createSavedGame(state)?.savedAt, endsWith('Z'));
    });

    test('snapshots missing a key are rejected like undefined values', () {
      final saved = createSavedGame(startGame());
      if (saved == null) fail('The snapshot must be saveable');
      for (final key in [
        'selectedAnswerIndex',
        'currentQuestion',
        'currentSlotKey',
      ]) {
        final state = saved.state.toJson()..remove(key);
        expect(
          validateSavedGame({
            'version': 1,
            'savedAt': saved.savedAt,
            'state': state,
          }),
          isNull,
          reason: key,
        );
      }
      expect(validateSavedGame(saved.toJson()), saved);
    });
  });
}
