/// Shared fixtures for the game-core tests, mirroring the helpers at the top
/// of the web app's `tests/game.test.ts`.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/bundled_questions.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';

/// The open question, failing the test when there is none.
Question openQuestionOf(GameState state) =>
    state.currentQuestion ?? fail('No question is open (${state.phase})');

GameState startGame([String id = 'test-match']) {
  var state = gameReducer(
    createInitialState(bankCategories()),
    const StartSetup(),
  );
  state = gameReducer(
    state,
    const SetTeams([
      Team(name: 'The Aces', color: '#E85D1E', score: 100),
      Team(name: 'The Guards', color: '#3B4D8A', score: 100),
    ]),
  );
  return gameReducer(state, StartGame(gameId: id));
}

/// The first bundled question for [slotKey], as a match stores it.
Question bundledQuestionFor(String slotKey) => bundledQuestions
    .firstWhere((entry) => entry.slotKey == slotKey)
    .toQuestion();

GameState openQuestion(GameState state, [String slotKey = 'geography-3']) =>
    gameReducer(
      state,
      SetQuestion(
        slotKey: slotKey,
        question: bundledQuestionFor(slotKey),
        gameId: state.gameId,
      ),
    );

GameState correctAnswer(GameState state) => gameReducer(
  gameReducer(state, SelectAnswer(openQuestionOf(state).correctIndex)),
  const RevealAnswer(),
);

/// Saves [state] as JSON text, reads it back, and checks nothing changed.
GameState roundTrip(GameState state) {
  final saved = createSavedGame(state, DateTime.utc(2026, 9, 10));
  final restored = parseSavedGame(jsonEncode(saved?.toJson()));
  expect(
    restored,
    isNotNull,
    reason:
        'Snapshot must validate during ${state.phase.id}, '
        'revealed=${state.answerRevealed}',
  );
  expect(restored?.state, state);
  return restored?.state ?? state;
}

List<Map<String, Object?>> categoriesJson(List<GameCategory> categories) => [
  for (final category in categories) category.toJson(),
];

/// Lets pending microtasks (and zero-length timers) run.
Future<void> settle() => Future<void>.delayed(Duration.zero);

/// Always picks the first candidate, like `random: () => 0` in the web tests.
final class FirstPickRandom implements Random {
  @override
  int nextInt(int max) => 0;

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}

/// Storage whose every operation fails, like a blocked `localStorage`.
final class BlockedStorage implements GameStorage {
  @override
  String? getItem(String key) => throw const FileSystemException('Blocked');

  @override
  void setItem(String key, String value) =>
      throw const FileSystemException('Quota exceeded');

  @override
  void removeItem(String key) => throw const FileSystemException('Blocked');
}
