// A match saved by the web app must open in the native app, and the native
// app must write the very same documents.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers.dart';
import 'legacy_documents.dart';

const String legacyGameId = '3f2b8c1e-9a4d-4e6f-8b7a-1c2d3e4f5a6b';

GameState beginLegacyMatch() {
  final setup = gameReducer(
    createInitialState(bankCategories()),
    const StartSetup(),
  );
  return gameReducer(
    gameReducer(
      setup,
      const SetTeams([
        Team(name: '  The Aces  ', color: '#E85D1E', score: 0),
        Team(name: 'Court Kings', color: '#10523A', score: 0),
      ]),
    ),
    const StartGame(gameId: legacyGameId),
  );
}

/// The script behind [legacyMidQuestionDocument].
GameState playMidQuestion() {
  var state = openQuestion(beginLegacyMatch(), 'geography-3');
  state = gameReducer(state, const UseDouble());
  state = correctAnswer(state);
  state = gameReducer(state, const ContinueQuestion());
  state = openQuestion(state, 'history-3');
  final correct = openQuestionOf(state).correctIndex;
  final wrong = [
    for (var index = 0; index < 4; index += 1)
      if (index != correct) index,
  ];
  state = gameReducer(state, UseFiftyFifty(eliminated: [wrong[2], wrong[0]]));
  return gameReducer(state, SelectAnswer(correct));
}

/// The script behind [legacyGameOverDocument].
GameState playToGameOver() {
  var state = beginLegacyMatch();
  final slots = [for (final category in state.categories) ...category.slots];
  for (final (index, slot) in slots.indexed) {
    state = openQuestion(state, slot.key);
    final correct = openQuestionOf(state).correctIndex;
    var pick = index % 3 == 2 ? (correct + 1) % 4 : correct;
    if (index == 0) state = gameReducer(state, const UseDouble());
    if (index == 1) state = gameReducer(state, const UseFiftyFifty());
    if (index == 4) {
      state = gameReducer(state, const UseFiftyFifty());
      pick = correct;
    }
    if (index == 5) {
      state = gameReducer(state, const UseDouble());
      pick = (correct + 2) % 4;
    }
    if (state.fiftyFiftyEliminated.contains(pick)) pick = correct;
    state = gameReducer(state, SelectAnswer(pick));
    state = gameReducer(state, const RevealAnswer());
    state = gameReducer(state, const ContinueQuestion());
  }
  return state;
}

/// The `questions` rows behind [legacyQuestionCacheDocument].
const List<Map<String, Object?>> legacyRows = [
  {
    'id': 101,
    'category': 'geography',
    'slot_key': 'geography-2',
    'points': 2,
    'question': 'Which Lithuanian club plays at Žalgirio Arena?',
    'option_a': 'Rytas',
    'option_b': 'Žalgiris',
    'option_c': 'Neptūnas',
    'option_d': 'Lietkabelis',
    'correct_index': 1,
    'image_url': null,
  },
  {
    'id': 102,
    'category': 'logo',
    'slot_key': 'logo-1',
    'points': 1,
    'question': 'Whose crest is this?',
    'option_a': 'Olympiacos',
    'option_b': 'Panathinaikos',
    'option_c': 'AEK',
    'option_d': 'PAOK',
    'correct_index': 0,
    'image_url': 'https://cdn.example.com/crests/olympiacos.png',
  },
  {
    'id': 103,
    'category': 'guess-the-player',
    'slot_key': 'player-3',
    'points': 3,
    'question':
        'Serbian guard, “Teo”, EuroLeague champion with Olympiacos and CSKA.',
    'option_a': 'Miloš Teodosić',
    'option_b': 'Vasilije Micić',
    'option_c': 'Nemanja Nedović',
    'option_d': 'Stefan Jović',
    'correct_index': 0,
    'image_url': '',
  },
];

void main() {
  group('documents written by the web app', () {
    test('a mid-question save validates with every field intact', () {
      final saved = parseSavedGame(legacyMidQuestionDocument);
      if (saved == null) fail('The legacy document must validate');
      final state = saved.state;
      expect(saved.savedAt, '2026-09-10T18:45:12.345Z');
      expect(state.phase, GamePhase.question);
      expect(state.gameId, legacyGameId);
      expect(state.teams, const [
        Team(name: 'The Aces', color: '#E85D1E', score: 6),
        Team(name: 'Court Kings', color: '#10523A', score: 0),
      ]);
      expect(state.currentTeamIndex, 1);
      expect(state.answeredSlots.keys, ['geography-3']);
      expect(
        state.answeredSlots['geography-3'],
        const AnsweredSlot(
          slotKey: 'geography-3',
          answeredByTeam: 0,
          correct: true,
          questionId: '-9',
          selectedIndex: 1,
          correctIndex: 1,
          pointsAwarded: 6,
          powerUp: PowerUpKind.doublePoints,
        ),
      );
      expect(state.currentQuestion, bundledQuestionFor('history-3'));
      expect(state.currentSlotKey, 'history-3');
      expect(state.totalSlots, 14);
      expect(state.powerUps, const [
        PowerUps(usedDouble: true),
        PowerUps(usedFiftyFifty: true),
      ]);
      expect(state.activeDouble, false);
      expect(state.fiftyFiftyEliminated, [3, 1]);
      expect(state.selectedAnswerIndex, 0);
      expect(state.answerRevealed, false);
      expect(state.seenQuestionIds, ['-9', '-21']);
      expect(effectivePoints(state), 2);
    });

    test('a finished match validates and keeps its answer order', () {
      final saved = parseSavedGame(legacyGameOverDocument);
      if (saved == null) fail('The legacy document must validate');
      final state = saved.state;
      expect(state.phase, GamePhase.gameOver);
      expect([for (final team in state.teams) team.score], [9, 9]);
      expect(state.answeredSlots.keys.first, 'geography-1');
      expect(state.answeredSlots.keys.last, 'player-3');
      expect(state.seenQuestionIds, hasLength(14));
    });

    test('re-encoding a legacy save reproduces it byte for byte', () {
      for (final document in [
        legacyMidQuestionDocument,
        legacyGameOverDocument,
      ]) {
        expect(jsonEncode(parseSavedGame(document)?.toJson()), document);
      }
    });

    test('a legacy save resumes from the home screen', () {
      final saved = parseSavedGame(legacyMidQuestionDocument);
      if (saved == null) fail('The legacy document must validate');
      final resumed = gameReducer(
        createInitialState(bankCategories()),
        ResumeGame(saved.state),
      );
      expect(resumed, same(saved.state));
      final revealed = gameReducer(resumed, const RevealAnswer());
      expect(revealed.teams[1].score, 2);
    });
  });

  group('documents written by the native app', () {
    test('home and team-setup states serialise exactly like the web app', () {
      final home = createInitialState(bankCategories());
      expect(jsonEncode(home.toJson()), legacyHomeState);
      final setup = gameReducer(
        gameReducer(home, const StartSetup()),
        const SetTeams([
          Team(name: '  The Aces  ', color: '#E85D1E', score: 0),
          Team(name: 'Court Kings', color: '#10523A', score: 0),
        ]),
      );
      expect(jsonEncode(setup.toJson()), legacyTeamSetupState);
    });

    test('replaying the same matches in Dart writes the identical saves', () {
      final midQuestion = createSavedGame(
        playMidQuestion(),
        DateTime.utc(2026, 9, 10, 18, 45, 12, 345),
      );
      expect(jsonEncode(midQuestion?.toJson()), legacyMidQuestionDocument);
      final gameOver = createSavedGame(
        playToGameOver(),
        DateTime.utc(2026, 11, 28, 21, 3, 7, 9),
      );
      expect(jsonEncode(gameOver?.toJson()), legacyGameOverDocument);
    });

    test('every phase round-trips through JSON with the legacy keys', () {
      final legacyKeys = switch (jsonDecode(legacyHomeState)) {
        final Map<String, Object?> state => state.keys.toList(),
        _ => fail('The legacy home state must be an object'),
      };
      final home = createInitialState(bankCategories());
      final opened = gameReducer(
        openQuestion(startGame()),
        const UseFiftyFifty(),
      );
      final states = {
        'home': home,
        'team-setup': gameReducer(home, const StartSetup()),
        'playing': startGame(),
        'question': gameReducer(
          opened,
          SelectAnswer(openQuestionOf(opened).correctIndex),
        ),
        'question, revealed': correctAnswer(
          gameReducer(openQuestion(startGame()), const UseDouble()),
        ),
        'game-over': playToGameOver(),
      };
      for (final MapEntry(key: phase, value: state) in states.entries) {
        final json = state.toJson();
        expect(json.keys, legacyKeys, reason: phase);
        expect(jsonDecode(jsonEncode(json)), json, reason: phase);
        final saved = createSavedGame(state);
        if (canSaveGame(state)) {
          final restored = parseSavedGame(jsonEncode(saved?.toJson()));
          expect(restored, saved, reason: phase);
          expect(restored?.state, state, reason: phase);
        } else {
          expect(saved, isNull, reason: phase);
        }
      }
      expect(states.values.map((state) => state.phase).toSet(), {
        ...GamePhase.values,
      });
    });

    test(
      "the web app's question cache is read, served and rewritten identically",
      () async {
        final offline = QuestionBankClient(
          storage: MemoryGameStorage({
            questionCacheKey: legacyQuestionCacheDocument,
          }),
          random: FirstPickRandom(),
          isOnline: () => false,
        );
        final counts = {
          for (final category in offline.getCategories())
            for (final slot in category.slots) slot.key: slot.questionCount,
        };
        expect(counts['geography-1'], 4);
        expect(counts['geography-2'], 1);
        // Image clues are never served, so the bundled questions remain.
        expect(counts['logo-1'], 4);
        expect(counts['player-3'], 1);
        expect((await offline.getQuestion('geography-2')).id, 101);
        expect((await offline.getQuestion('logo-1')).id, lessThan(0));

        final storage = MemoryGameStorage();
        final online = QuestionBankClient(
          url: 'https://example.supabase.co',
          key: 'sb_publishable_test',
          storage: storage,
          clock: () => DateTime.fromMillisecondsSinceEpoch(1789123456789),
          httpClient: MockClient(
            (request) async => http.Response(
              jsonEncode(legacyRows),
              200,
              headers: {
                'content-type': 'application/json',
                'content-range': '0-2/3',
              },
            ),
          ),
        );
        await online.refreshCategories();
        expect(storage.getItem(questionCacheKey), legacyQuestionCacheDocument);
      },
    );
  });
}
