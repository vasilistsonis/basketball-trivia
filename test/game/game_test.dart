// Port of the web app's tests/game.test.ts: every case, same names, same
// assertions.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';

import 'helpers.dart';

void main() {
  test(
    'a new match derives its 14 slots from the board and clears old scores',
    () {
      final state = startGame();
      expect(state.totalSlots, 14);
      expect([for (final team in state.teams) team.score], [0, 0]);
      expect(state.currentTeamIndex, 0);
      expect(state.phase, GamePhase.playing);
      roundTrip(state);
    },
  );

  test('reveal awards points exactly once and permanently locks the selected answer', () {
    final question = openQuestion(startGame());
    final selected = gameReducer(
      question,
      SelectAnswer(openQuestionOf(question).correctIndex),
    );
    final revealed = gameReducer(selected, const RevealAnswer());
    expect(revealed.phase, GamePhase.question);
    expect(revealed.teams[0].score, 3);
    expect(revealed.answeredSlots.length, 1);
    expect(revealed.currentTeamIndex, 0);
    final selectedIndex = revealed.selectedAnswerIndex ?? fail('No answer');
    for (final action in [
      const RevealAnswer(),
      SelectAnswer((selectedIndex + 1) % 4),
      const UseDouble(),
      const UseFiftyFifty(),
    ]) {
      expect(gameReducer(revealed, action), same(revealed));
    }
    final continued = gameReducer(revealed, const ContinueQuestion());
    expect(continued.currentTeamIndex, 1);
    expect(continued.phase, GamePhase.playing);
    expect(gameReducer(continued, const ContinueQuestion()), same(continued));
    expect(continued.teams[0].score, 3);
    roundTrip(continued);
  });

  test('a wrong answer consumes the slot, awards zero and advances to the other team', () {
    final state = openQuestion(startGame());
    final wrongIndex = (openQuestionOf(state).correctIndex + 1) % 4;
    final revealed = gameReducer(
      gameReducer(state, SelectAnswer(wrongIndex)),
      const RevealAnswer(),
    );
    expect(revealed.teams[0].score, 0);
    expect(revealed.answeredSlots['geography-3']?.correct, false);
    expect(gameReducer(revealed, const ContinueQuestion()).currentTeamIndex, 1);
    roundTrip(revealed);
  });

  test('double points and fifty-fifty are exclusive, once per team, with correct rounding', () {
    var state = gameReducer(openQuestion(startGame()), const UseDouble());
    expect(gameReducer(state, const UseFiftyFifty()), same(state));
    expect(gameReducer(state, const UseDouble()), same(state));
    state = correctAnswer(state);
    expect(state.teams[0].score, 6);
    roundTrip(state);
    state = gameReducer(state, const ContinueQuestion());
    state = gameReducer(
      openQuestion(state, 'history-3'),
      const UseFiftyFifty(),
    );
    expect(state.fiftyFiftyEliminated.length, 2);
    expect(
      state.fiftyFiftyEliminated,
      isNot(contains(openQuestionOf(state).correctIndex)),
    );
    expect(gameReducer(state, const UseDouble()), same(state));
    state = correctAnswer(state);
    expect(state.teams[1].score, 2);
    roundTrip(state);
    state = gameReducer(state, const ContinueQuestion());
    state = openQuestion(state, 'player-3');
    expect(gameReducer(state, const UseDouble()), same(state));
    expect(state.powerUps[1].usedDouble, false);
    state = gameReducer(state, const UseFiftyFifty());
    expect(state.fiftyFiftyEliminated.length, 2);
    roundTrip(state);
  });

  test('fifty-fifty clears an eliminated selection and rejects invalid eliminations', () {
    var state = openQuestion(startGame());
    final correctIndex = openQuestionOf(state).correctIndex;
    final wrong = [
      for (var index = 0; index < 4; index += 1)
        if (index != correctIndex) index,
    ];
    state = gameReducer(state, SelectAnswer(wrong[0]));
    expect(
      gameReducer(state, UseFiftyFifty(eliminated: [wrong[0], correctIndex])),
      same(state),
    );
    expect(
      gameReducer(state, UseFiftyFifty(eliminated: [wrong[0], wrong[0]])),
      same(state),
    );
    state = gameReducer(state, UseFiftyFifty(eliminated: wrong.sublist(0, 2)));
    expect(state.selectedAnswerIndex, isNull);
    expect(gameReducer(state, const RevealAnswer()), same(state));
    expect(gameReducer(state, SelectAnswer(wrong[0])), same(state));
    final validSelection = gameReducer(state, SelectAnswer(correctIndex));
    expect(
      gameReducer(validSelection, AnswerQuestion(wrong[0])),
      same(validSelection),
    );
    roundTrip(state);
  });

  test('reload preserves selection, consumed power-ups and revealed answers without double scoring', () {
    var state = openQuestion(startGame());
    state = gameReducer(state, const UseDouble());
    state = gameReducer(
      state,
      SelectAnswer(openQuestionOf(state).correctIndex),
    );
    state = roundTrip(state);
    expect(state.answerRevealed, false);
    expect(state.activeDouble, true);
    state = gameReducer(state, const RevealAnswer());
    state = roundTrip(state);
    expect(gameReducer(state, const RevealAnswer()), same(state));
    final resumed = gameReducer(
      createInitialState(bankCategories()),
      ResumeGame(state),
    );
    expect(resumed, state);
    expect(resumed.teams[0].score, 6);
    expect(resumed.answerRevealed, true);
    expect(createInitialState(bankCategories()).phase, GamePhase.home);
  });

  test('unanswered questions cannot be dismissed or rerolled and stale request results are ignored', () {
    final state = startGame('current-match');
    final opened = openQuestion(state);
    final question = openQuestionOf(opened);
    expect(
      gameReducer(
        state,
        SetQuestion(
          question: question,
          slotKey: 'geography-3',
          gameId: 'previous-match',
        ),
      ),
      same(state),
    );
    expect(
      gameReducer(
        opened,
        SetQuestion(
          question: question,
          slotKey: 'geography-3',
          gameId: state.gameId,
        ),
      ),
      same(opened),
    );
    expect(gameReducer(opened, const CloseQuestion()), same(opened));
    expect(gameReducer(opened, const ContinueQuestion()), same(opened));
    expect(
      gameReducer(
        opened,
        const SelectAnswer(0, questionId: 'previous-question'),
      ),
      same(opened),
    );
    expect(gameReducer(opened, const SelectAnswer(4)), same(opened));
    final home = gameReducer(opened, const GoHome());
    expect(
      gameReducer(
        home,
        SetQuestion(
          question: question,
          slotKey: 'geography-3',
          gameId: state.gameId,
        ),
      ),
      same(home),
    );
  });

  test('question category and points must match the selected slot and the board stays fixed midgame', () {
    final state = startGame();
    final question = openQuestionOf(openQuestion(state));
    expect(
      gameReducer(state, SetQuestion(question: question, slotKey: 'history-3')),
      same(state),
    );
    expect(
      gameReducer(
        state,
        SetQuestion(
          question: question.copyWith(points: 1),
          slotKey: 'geography-3',
        ),
      ),
      same(state),
    );
    expect(gameReducer(state, SetCategories(bankCategories())), same(state));
    expect(gameReducer(state, const UseDouble()), same(state));
    expect(gameReducer(state, const UseFiftyFifty()), same(state));
  });

  test(
    'all 14 slots finish with seven turns per team and durable final results',
    () {
      var state = startGame();
      final slots = [
        for (final category in state.categories) ...category.slots,
      ];
      final expectedScores = [0, 0];
      for (final (index, slot) in slots.indexed) {
        state = openQuestion(state, slot.key);
        roundTrip(state);
        state = correctAnswer(state);
        expectedScores[index % 2] += slot.points;
        roundTrip(state);
        expect(state.phase, GamePhase.question);
        state = gameReducer(state, const ContinueQuestion());
        roundTrip(state);
      }
      expect(state.phase, GamePhase.gameOver);
      expect([for (final team in state.teams) team.score], expectedScores);
      expect(
        [
          for (final team in [0, 1])
            state.answeredSlots.values
                .where((answer) => answer.answeredByTeam == team)
                .length,
        ],
        [7, 7],
      );
      expect(gameReducer(state, const AnswerQuestion(0)), same(state));
      expect(createSavedGame(state), isNotNull);
    },
  );

  test('the compatibility answer action advances once and cannot award a completed slot again', () {
    final state = openQuestion(startGame());
    final answered = gameReducer(
      state,
      AnswerQuestion(openQuestionOf(state).correctIndex),
    );
    expect(answered.phase, GamePhase.playing);
    expect(answered.teams[0].score, 3);
    expect(gameReducer(answered, const AnswerQuestion(1)), same(answered));
    expect(openQuestion(answered), same(answered));
  });

  test('malformed or inconsistent saved scores, phases, turns and question states are rejected', () {
    final valid = createSavedGame(
      correctAnswer(gameReducer(openQuestion(startGame()), const UseDouble())),
    );
    if (valid == null) fail('The snapshot must be saveable');
    void mutate(void Function(dynamic snapshot) change) {
      final dynamic snapshot = jsonDecode(jsonEncode(valid.toJson()));
      change(snapshot);
      expect(validateSavedGame(snapshot), isNull);
    }

    expect(validateSavedGame(jsonDecode(jsonEncode(valid.toJson()))), valid);
    mutate((snapshot) => snapshot['version'] = 2);
    mutate((snapshot) => snapshot['state']['teams'][0]['score'] = 999);
    mutate((snapshot) => snapshot['state']['totalSlots'] = 100);
    mutate((snapshot) => snapshot['state']['currentTeamIndex'] = 1);
    mutate((snapshot) => snapshot['state']['answerRevealed'] = false);
    mutate(
      (snapshot) => snapshot['state']['currentQuestion']['correctIndex'] = 4,
    );
    mutate(
      (snapshot) => snapshot['state']['selectedAnswerIndex'] =
          (snapshot['state']['selectedAnswerIndex'] + 1) % 4,
    );
    mutate(
      (snapshot) => snapshot['state']['currentQuestion']['imageUrl'] =
          'javascript:alert(1)',
    );
    mutate(
      (snapshot) =>
          snapshot['state']['answeredSlots']['geography-3']['pointsAwarded'] =
              3,
    );
    mutate(
      (snapshot) => snapshot['state']['powerUps'][0]['usedDouble'] = false,
    );
    mutate((snapshot) => snapshot['state']['seenQuestionIds'] = []);
    mutate(
      (snapshot) =>
          snapshot['state']['categories'][0]['slots'][0]['key'] = '__proto__',
    );
    expect(parseSavedGame('{broken'), isNull);
    expect(parseSavedGame(' ' * 256001), isNull);
    expect(
      validateSavedGame({
        'version': 1,
        'savedAt': 'invalid',
        'state': valid.state.toJson(),
      }),
      isNull,
    );
  });

  test('storage failures are contained and valid snapshots survive write/read/remove', () {
    final storage = MemoryGameStorage();
    final snapshot = createSavedGame(openQuestion(startGame()));
    if (snapshot == null) fail('The snapshot must be saveable');
    expect(writeSavedGame(storage, snapshot), true);
    expect(readSavedGame(storage), snapshot);
    expect(removeSavedGame(storage), true);
    expect(storage.values.containsKey(savedGameKey), false);
    expect(readSavedGame(storage), isNull);
    final blocked = BlockedStorage();
    expect(writeSavedGame(blocked, snapshot), false);
    expect(readSavedGame(blocked), isNull);
    expect(removeSavedGame(blocked), false);
    expect(writeSavedGame(null, snapshot), false);
    expect(createSavedGame(createInitialState(bankCategories())), isNull);
  });
}
