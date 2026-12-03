import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/bundled_questions.dart';
import 'package:hoops_trivia/game/catalog.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers.dart';

/// A bank whose questions arrive only when the test completes them.
final class ControlledBank extends QuestionBankClient {
  ControlledBank() : super(random: FirstPickRandom());

  final List<({String slotKey, Completer<QuestionBankEntry> response})>
  requests = [];

  @override
  Future<QuestionBankEntry> getQuestion(
    String slotKey, [
    List<int> excludeIds = const [],
  ]) {
    final response = Completer<QuestionBankEntry>();
    requests.add((slotKey: slotKey, response: response));
    return response.future;
  }

  void answer(int request, String slotKey) =>
      requests[request].response.complete(
        bundledQuestions.firstWhere((entry) => entry.slotKey == slotKey),
      );
}

/// Memory storage that can be made to fail, like a full disk.
final class FlakyStorage implements GameStorage {
  final MemoryGameStorage memory = MemoryGameStorage();
  bool failing = false;

  @override
  String? getItem(String key) => memory.getItem(key);

  @override
  void setItem(String key, String value) {
    if (failing) throw const FileSystemException('No space left on device');
    memory.setItem(key, value);
  }

  @override
  void removeItem(String key) {
    if (failing) throw const FileSystemException('Read-only file system');
    memory.removeItem(key);
  }
}

GameController newController({
  GameStorage? storage,
  QuestionBankClient? bank,
  Random? random,
}) {
  var matches = 0;
  final controller = GameController(
    bank: bank ?? QuestionBankClient(random: FirstPickRandom()),
    storage: storage ?? MemoryGameStorage(),
    newGameId: () => 'match-${matches += 1}',
    random: random,
  );
  addTearDown(controller.dispose);
  return controller;
}

void startMatch(GameController controller) {
  controller
    ..dispatch(const StartSetup())
    ..dispatch(
      const SetTeams([
        Team(name: 'The Aces', color: '#E85D1E', score: 0),
        Team(name: 'Court Kings', color: '#10523A', score: 0),
      ]),
    )
    ..dispatch(const StartGame());
}

void main() {
  test('a match gets a fresh id and is saved before listeners hear of it', () {
    final storage = MemoryGameStorage();
    final controller = newController(storage: storage);
    final heard = <GamePhase>[];
    controller.addListener(() {
      heard.add(controller.state.phase);
      if (canSaveGame(controller.state)) {
        expect(readSavedGame(storage)?.state, controller.state);
      }
    });
    startMatch(controller);
    expect(controller.state.gameId, 'match-1');
    expect(controller.state.phase, GamePhase.playing);
    expect(heard, [
      GamePhase.teamSetup,
      GamePhase.teamSetup,
      GamePhase.playing,
    ]);
    expect(controller.savedGame?.state, controller.state);
    expect(controller.storageWarning, isNull);
  });

  test('match ids default to random version 4 UUIDs', () {
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(randomUuidV4(), matches(pattern));
    expect(randomUuidV4(), isNot(randomUuidV4()));
    expect(randomUuidV4(Random(1)), randomUuidV4(Random(1)));
    final controller = GameController(
      bank: QuestionBankClient(),
      storage: MemoryGameStorage(),
    );
    addTearDown(controller.dispose);
    startMatch(controller);
    expect(controller.state.gameId, matches(pattern));
  });

  test('rejected actions change nothing and notify no one', () {
    final controller = newController();
    var notifications = 0;
    controller.addListener(() => notifications += 1);
    final before = controller.state;
    controller
      ..dispatch(const RevealAnswer())
      ..dispatch(const StartGame())
      ..dispatch(const UseFiftyFifty());
    expect(controller.state, same(before));
    expect(notifications, 0);
  });

  test(
    'answering all 14 slots ends the match and persists the final result',
    () async {
      final storage = MemoryGameStorage();
      final controller = newController(storage: storage);
      startMatch(controller);
      final expectedScores = [0, 0];
      for (final (index, slot) in slotDefinitions.indexed) {
        await controller.selectSlot(slot.key);
        expect(controller.state.phase, GamePhase.question, reason: slot.key);
        expect(controller.loading, false);
        final question = openQuestionOf(controller.state);
        expect(question.category, slot.category);
        controller
          ..dispatch(SelectAnswer(question.correctIndex))
          ..dispatch(const RevealAnswer())
          ..dispatch(const ContinueQuestion());
        expectedScores[index % 2] += slot.points;
      }
      final state = controller.state;
      expect(state.phase, GamePhase.gameOver);
      expect([for (final team in state.teams) team.score], expectedScores);
      expect(state.seenQuestionIds.toSet(), hasLength(14));
      expect(readSavedGame(storage)?.state, state);
      expect(controller.savedGame?.state, state);

      controller.dispatch(const GoHome());
      expect(controller.state.phase, GamePhase.home);
      expect(controller.savedGame?.state.phase, GamePhase.gameOver);
      expect(readSavedGame(storage)?.state, state);
    },
  );

  test('Save & Exit then resume restores the match exactly', () async {
    final storage = MemoryGameStorage();
    final controller = newController(storage: storage);
    startMatch(controller);
    await controller.selectSlot('history-2');
    final question = openQuestionOf(controller.state);
    controller
      ..dispatch(const UseDouble())
      ..dispatch(SelectAnswer((question.correctIndex + 1) % 4));
    final before = controller.state;

    controller.dispatch(const GoHome());
    expect(controller.state.phase, GamePhase.home);
    expect(controller.state.teams, [
      for (final team in before.teams) team.copyWith(score: 0),
    ]);
    expect(controller.savedGame?.state, before);
    expect(readSavedGame(storage)?.state, before);

    // A relaunch offers the match on Home and never resumes it by itself.
    final relaunched = newController(storage: storage);
    expect(relaunched.state.phase, GamePhase.home);
    expect(relaunched.savedGame?.state, before);
    relaunched.resumeGame();
    expect(relaunched.state, before);
    relaunched.dispatch(SelectAnswer(question.correctIndex));
    relaunched.dispatch(const RevealAnswer());
    expect(relaunched.state.teams[0].score, 4);
    expect(readSavedGame(storage)?.state, relaunched.state);

    controller.resumeGame();
    expect(controller.state, before);
    controller.resumeGame();
    expect(controller.state, before);
  });

  test('resumed snapshots are validated again', () {
    final controller = newController();
    final saved = createSavedGame(startGame());
    if (saved == null) fail('The snapshot must be saveable');
    final tampered = saved.state.copyWith(
      teams: [saved.state.teams[0].copyWith(score: 9), saved.state.teams[1]],
    );
    controller.dispatch(ResumeGame(tampered));
    expect(controller.state.phase, GamePhase.home);
    controller.dispatch(ResumeGame(saved.state));
    expect(controller.state, saved.state);
    expect(controller.state, isNot(same(saved.state)));
  });

  test('stale question responses after Go Home are ignored', () async {
    final bank = ControlledBank();
    final controller = newController(bank: bank);
    startMatch(controller);
    final stale = controller.selectSlot('geography-3');
    expect(controller.loading, true);
    controller.dispatch(const GoHome());
    expect(controller.loading, false);
    bank.answer(0, 'geography-3');
    await stale;
    expect(controller.state.phase, GamePhase.home);
    expect(controller.state.currentQuestion, isNull);
    expect(controller.error, isNull);

    // A late answer for the old match cannot open a question in the new one.
    startMatch(controller);
    final staleAgain = controller.selectSlot('geography-3');
    controller.dispatch(const GoHome());
    startMatch(controller);
    expect(controller.state.gameId, 'match-3');
    bank.answer(1, 'geography-3');
    await staleAgain;
    expect(controller.state.phase, GamePhase.playing);
    expect(controller.loading, false);

    final fresh = controller.selectSlot('geography-3');
    bank.answer(2, 'geography-3');
    await fresh;
    expect(controller.state.phase, GamePhase.question);
    expect(controller.state.currentSlotKey, 'geography-3');
  });

  test(
    'only one question request runs at a time, for playable slots',
    () async {
      final bank = ControlledBank();
      final controller = newController(bank: bank);
      await controller.selectSlot('geography-1');
      expect(bank.requests, isEmpty);
      startMatch(controller);
      final first = controller.selectSlot('geography-1');
      unawaited(controller.selectSlot('history-1'));
      expect(bank.requests.map((request) => request.slotKey), ['geography-1']);
      bank.answer(0, 'geography-1');
      await first;
      controller
        ..dispatch(SelectAnswer(openQuestionOf(controller.state).correctIndex))
        ..dispatch(const RevealAnswer())
        ..dispatch(const ContinueQuestion());
      await controller.selectSlot('geography-1');
      await controller.selectSlot('logo-3');
      expect(bank.requests, hasLength(1));
    },
  );

  test('a failed question request shows the retry error and the slot can be tapped again', () async {
    final bank = ControlledBank();
    final controller = newController(bank: bank);
    startMatch(controller);
    final failed = controller.selectSlot('logo-1');
    bank.requests[0].response.completeError(
      const QuestionBankException('Offline'),
    );
    await failed;
    expect(controller.error, questionErrorMessage);
    expect(controller.loading, false);
    expect(controller.state.phase, GamePhase.playing);

    final retry = controller.selectSlot('logo-1');
    expect(controller.error, isNull);
    bank.answer(1, 'logo-1');
    await retry;
    expect(controller.state.phase, GamePhase.question);

    controller.dispatch(const GoHome());
    await controller.selectSlot('logo-1');
    expect(controller.error, isNull);
    expect(bank.requests, hasLength(2));
  });

  test('clearError removes the message', () async {
    final bank = ControlledBank();
    final controller = newController(bank: bank);
    startMatch(controller);
    final failed = controller.selectSlot('logo-2');
    bank.requests[0].response.completeError(const QuestionBankException('x'));
    await failed;
    var notifications = 0;
    controller.addListener(() => notifications += 1);
    controller.clearError();
    expect(controller.error, isNull);
    controller.clearError();
    expect(notifications, 1);
  });

  test(
    'a device that cannot save shows the storage warning until a save succeeds',
    () async {
      final storage = FlakyStorage()..failing = true;
      final controller = newController(storage: storage);
      startMatch(controller);
      expect(controller.storageWarning, storageWarningMessage);
      expect(controller.savedGame?.state, controller.state);
      expect(storage.getItem(savedGameKey), isNull);

      storage.failing = false;
      await controller.selectSlot('geography-1');
      expect(controller.storageWarning, isNull);
      expect(readSavedGame(storage)?.state, controller.state);
    },
  );

  test('without any storage, every save warns', () {
    final controller = GameController(
      bank: QuestionBankClient(),
      newGameId: () => 'match',
    );
    addTearDown(controller.dispose);
    startMatch(controller);
    expect(controller.storageWarning, storageWarningMessage);
    expect(controller.savedGame, isNotNull);
  });

  test(
    'discarding forgets the saved match, or warns when the device cannot',
    () {
      final storage = FlakyStorage();
      final controller = newController(storage: storage);
      startMatch(controller);
      controller.discardSavedGame();
      expect(controller.savedGame, isNotNull, reason: 'Only from Home');

      controller.dispatch(const GoHome());
      storage.failing = true;
      controller.discardSavedGame();
      expect(controller.storageWarning, discardWarningMessage);
      expect(controller.savedGame, isNotNull);

      storage.failing = false;
      controller.discardSavedGame();
      expect(controller.storageWarning, isNull);
      expect(controller.savedGame, isNull);
      expect(storage.getItem(savedGameKey), isNull);
      expect(newController(storage: storage).savedGame, isNull);
    },
  );

  test(
    'saveNow writes the current match, for when the app is backgrounded',
    () {
      final storage = MemoryGameStorage();
      final controller = newController(storage: storage);
      var notifications = 0;
      controller.addListener(() => notifications += 1);
      controller.saveNow();
      expect(notifications, 0);
      expect(storage.getItem(savedGameKey), isNull);

      startMatch(controller);
      storage.removeItem(savedGameKey);
      controller.saveNow();
      expect(readSavedGame(storage)?.state, controller.state);
    },
  );

  test('fifty-fifty choices come from the controller randomness', () async {
    final controller = newController(random: Random(42));
    startMatch(controller);
    await controller.selectSlot('player-2');
    final correct = openQuestionOf(controller.state).correctIndex;
    controller.dispatch(const UseFiftyFifty());
    expect(
      controller.state.fiftyFiftyEliminated,
      pickFiftyFiftyEliminations(correct, Random(42)),
    );
    expect(controller.state.powerUps[0].usedFiftyFifty, true);
  });

  test(
    'loadCategories is single-flight and only changes the board off the court',
    () async {
      var requests = 0;
      final bank = QuestionBankClient(
        url: 'https://example.supabase.co',
        key: 'sb_publishable_test',
        random: FirstPickRandom(),
        httpClient: MockClient((request) async {
          requests += 1;
          return http.Response(
            jsonEncode([
              {
                'id': 5,
                'category': 'logo',
                'slot_key': 'logo-2',
                'points': 2,
                'question': 'Which club uses a shamrock?',
                'option_a': 'Panathinaikos',
                'option_b': 'Olympiacos',
                'option_c': 'Partizan',
                'option_d': 'Efes',
                'correct_index': 0,
                'image_url': null,
              },
            ]),
            200,
            headers: {'content-range': '0-0/1'},
          );
        }),
      );
      final controller = newController(bank: bank);
      final first = controller.loadCategories();
      expect(controller.loadCategories(), same(first));
      await first;
      expect(requests, 1);
      expect(controller.state.categories[2].slots[1].questionCount, 1);
      expect(controller.state.categories, bank.getCategories());
    },
  );

  test('dispose invalidates work in flight', () async {
    final bank = ControlledBank();
    final controller = GameController(
      bank: bank,
      storage: MemoryGameStorage(),
      newGameId: () => 'match',
    );
    startMatch(controller);
    final pending = controller.selectSlot('missing-1');
    final categories = controller.loadCategories();
    controller.dispose();
    bank.answer(0, 'missing-1');
    await pending;
    await categories;
    controller.dispatch(const GoHome());
    controller.saveNow();
    expect(controller.state.phase, GamePhase.playing);
  });
}
