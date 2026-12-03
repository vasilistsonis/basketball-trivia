/// Saving and restoring a match in progress.
library;

import 'dart:convert';

import 'catalog.dart';
import 'game_storage.dart';
import 'models.dart';
import 'reducer.dart';

const String savedGameKey = 'hoops-trivia:match:v1';

/// Shown while snapshots cannot be written.
const String storageWarningMessage =
    'Your device could not save this match. Keep the app open to finish playing.';

/// Shown when a saved match could not be removed from the device.
const String discardWarningMessage =
    'Your device could not clear this saved match. Please try again.';

const int _maxSavedGameLength = 256000;

/// Reject invalid snapshots as a whole instead of guessing at scores or turns.
///
/// [value] is a decoded JSON document. Returns the snapshot rebuilt from our
/// schema's fields only, or null when anything is malformed or inconsistent:
/// totals, turn parity, power-up usage, seen questions and the open question
/// must all agree with the answered slots.
SavedGame? validateSavedGame(Object? value) {
  if (value is! Map<String, Object?> || value['version'] != SavedGame.version) {
    return null;
  }
  final savedAt = value['savedAt'];
  final state = value['state'];
  // Both apps only ever write ISO-8601 (`toISOString()`), which is all this
  // accepts; the web app's `Date.parse` also read other date formats.
  if (savedAt is! String ||
      DateTime.tryParse(savedAt) == null ||
      state is! Map<String, Object?>) {
    return null;
  }

  final phase = GamePhase.fromId(state['phase']);
  final gameId = state['gameId'];
  final categories = parseCategories(state['categories']);
  final teams = _parsePair(state['teams'], _parseTeam);
  final powerUps = _parsePair(state['powerUps'], _parsePowerUps);
  final currentTeamIndex = state['currentTeamIndex'];
  final answeredSlots = state['answeredSlots'];
  final answerRevealed = state['answerRevealed'];
  final activeDouble = state['activeDouble'];
  final eliminated = _parseList(state['fiftyFiftyEliminated'], asIndex);
  final selected = asIndex(state['selectedAnswerIndex']);
  final seenQuestionIds = _parseList(
    state['seenQuestionIds'],
    (id) => id is String && isNonEmptyString(id, 100) ? id : null,
  );
  if (phase == null ||
      phase == GamePhase.home ||
      phase == GamePhase.teamSetup ||
      gameId is! String ||
      !isNonEmptyString(gameId, 100) ||
      categories == null ||
      teams == null ||
      powerUps == null ||
      (currentTeamIndex != 0 && currentTeamIndex != 1) ||
      answeredSlots is! Map<String, Object?> ||
      answerRevealed is! bool ||
      activeDouble is! bool ||
      eliminated == null ||
      (eliminated.isNotEmpty && eliminated.length != 2) ||
      eliminated.toSet().length != eliminated.length ||
      (activeDouble && eliminated.isNotEmpty) ||
      (!_isJsonNull(state, 'selectedAnswerIndex') && selected == null) ||
      seenQuestionIds == null ||
      seenQuestionIds.toSet().length != seenQuestionIds.length) {
    return null;
  }
  final turn = currentTeamIndex == 0 ? 0 : 1;

  final totalSlots = categories.fold(
    0,
    (sum, category) => sum + category.slots.length,
  );
  final answers = answeredSlots.entries.toList();
  if (state['totalSlots'] != totalSlots ||
      answers.length > totalSlots ||
      seenQuestionIds.length > totalSlots) {
    return null;
  }

  final scores = [0, 0];
  final usedDouble = [0, 0];
  final usedFifty = [0, 0];
  final restoredAnswers = <String, AnsweredSlot>{};
  for (final (index, MapEntry(:key, value: answer)) in answers.indexed) {
    final slot = findSlot(key);
    if (slot == null || answer is! Map<String, Object?>) return null;
    final correct = answer['correct'];
    final questionId = answer['questionId'];
    final selectedIndex = asIndex(answer['selectedIndex']);
    final correctIndex = asIndex(answer['correctIndex']);
    final powerUp = PowerUpKind.fromId(answer['powerUp']);
    if (answer['slotKey'] != key ||
        answer['answeredByTeam'] != index % 2 ||
        correct is! bool ||
        questionId is! String ||
        !isNonEmptyString(questionId, 100) ||
        !seenQuestionIds.contains(questionId) ||
        selectedIndex == null ||
        correctIndex == null ||
        correct != (selectedIndex == correctIndex) ||
        (!_isJsonNull(answer, 'powerUp') && powerUp == null)) {
      return null;
    }
    final expectedPoints = !correct
        ? 0
        : switch (powerUp) {
            PowerUpKind.doublePoints => slot.points * 2,
            PowerUpKind.fiftyFifty => (slot.points / 2).ceil(),
            null => slot.points,
          };
    if (answer['pointsAwarded'] != expectedPoints) return null;
    final team = index % 2;
    scores[team] += expectedPoints;
    if (powerUp == PowerUpKind.doublePoints) usedDouble[team] += 1;
    if (powerUp == PowerUpKind.fiftyFifty) usedFifty[team] += 1;
    restoredAnswers[key] = AnsweredSlot(
      slotKey: key,
      answeredByTeam: team,
      correct: correct,
      questionId: questionId,
      selectedIndex: selectedIndex,
      correctIndex: correctIndex,
      pointsAwarded: expectedPoints,
      powerUp: powerUp,
    );
  }
  if (scores[0] != teams[0].score || scores[1] != teams[1].score) return null;

  // `remainder`, not `%`: like JavaScript, a revealed question with no
  // answers yields -1 and never matches a team.
  final expectedTurn = (answers.length - (answerRevealed ? 1 : 0)).remainder(2);
  if (turn != expectedTurn) return null;

  Question? currentQuestion;
  String? currentSlotKey;
  if (phase == GamePhase.question) {
    final question = parseQuestion(state['currentQuestion']);
    final slotKey = state['currentSlotKey'];
    if (question == null || slotKey is! String) return null;
    final slot = findSlot(slotKey);
    if (slot == null ||
        question.category != slot.category ||
        question.points != slot.points ||
        !seenQuestionIds.contains(question.id) ||
        eliminated.contains(question.correctIndex) ||
        (selected != null && eliminated.contains(selected))) {
      return null;
    }
    final answer = restoredAnswers[slotKey];
    if (answerRevealed) {
      final powerUpInPlay = activeDouble
          ? PowerUpKind.doublePoints
          : eliminated.isNotEmpty
          ? PowerUpKind.fiftyFifty
          : null;
      if (answer == null ||
          answer.questionId != question.id ||
          answer.selectedIndex != selected ||
          answer.correctIndex != question.correctIndex ||
          answer.answeredByTeam != turn ||
          answer.powerUp != powerUpInPlay) {
        return null;
      }
    } else {
      if (answer != null || answers.length == totalSlots) return null;
      if (activeDouble) usedDouble[turn] += 1;
      if (eliminated.isNotEmpty) usedFifty[turn] += 1;
    }
    currentQuestion = question;
    currentSlotKey = slotKey;
  } else if (!_isJsonNull(state, 'currentQuestion') ||
      !_isJsonNull(state, 'currentSlotKey') ||
      answerRevealed ||
      selected != null ||
      activeDouble ||
      eliminated.isNotEmpty ||
      (phase == GamePhase.gameOver
          ? answers.length != totalSlots
          : answers.length >= totalSlots)) {
    return null;
  }

  final expectedSeenCount =
      answers.length + (phase == GamePhase.question && !answerRevealed ? 1 : 0);
  final answeredQuestionIds = {
    for (final answer in restoredAnswers.values) answer.questionId,
  };
  if (seenQuestionIds.length != expectedSeenCount ||
      answeredQuestionIds.length != answers.length ||
      [0, 1].any(
        (team) =>
            usedDouble[team] > 1 ||
            usedFifty[team] > 1 ||
            powerUps[team].usedDouble != (usedDouble[team] == 1) ||
            powerUps[team].usedFiftyFifty != (usedFifty[team] == 1),
      )) {
    return null;
  }

  // Reconstruct only our schema's fields, never arbitrary properties from
  // storage.
  return SavedGame(
    savedAt: savedAt,
    state: GameState(
      phase: phase,
      categories: categories,
      gameId: gameId,
      teams: teams,
      currentTeamIndex: turn,
      answeredSlots: restoredAnswers,
      currentQuestion: currentQuestion,
      currentSlotKey: currentSlotKey,
      totalSlots: totalSlots,
      powerUps: powerUps,
      activeDouble: activeDouble,
      fiftyFiftyEliminated: eliminated,
      selectedAnswerIndex: selected,
      answerRevealed: answerRevealed,
      seenQuestionIds: seenQuestionIds,
    ),
  );
}

SavedGame? parseSavedGame(String? raw) {
  if (raw == null || raw.isEmpty || raw.length > _maxSavedGameLength) {
    return null;
  }
  try {
    return validateSavedGame(jsonDecode(raw));
  } on FormatException {
    return null;
  }
}

SavedGame? readSavedGame(GameStorage? storage) {
  try {
    return parseSavedGame(storage?.getItem(savedGameKey));
  } on Exception {
    return null;
  }
}

/// A snapshot of [state] stamped with [now] (default: the current time), or
/// null when the state is not a match worth saving.
SavedGame? createSavedGame(GameState state, [DateTime? now]) {
  if (!canSaveGame(state)) return null;
  // Whole milliseconds in UTC, so the stamp reads exactly like JavaScript's
  // `toISOString()`: 2026-09-10T18:45:12.345Z.
  final stamp = DateTime.fromMillisecondsSinceEpoch(
    (now ?? DateTime.now()).millisecondsSinceEpoch,
    isUtc: true,
  );
  return SavedGame(savedAt: stamp.toIso8601String(), state: state);
}

/// Whether the snapshot reached [storage].
bool writeSavedGame(GameStorage? storage, SavedGame savedGame) {
  if (storage == null) return false;
  try {
    storage.setItem(savedGameKey, jsonEncode(savedGame.toJson()));
    return true;
  } on Exception {
    return false;
  }
}

/// Whether the saved match is gone from [storage].
bool removeSavedGame(GameStorage? storage) {
  if (storage == null) return false;
  try {
    storage.removeItem(savedGameKey);
    return true;
  } on Exception {
    return false;
  }
}

/// JavaScript's `value[key] === null`: present and null. A missing key is
/// `undefined` there, and fails the comparison.
bool _isJsonNull(Map<String, Object?> json, String key) =>
    json.containsKey(key) && json[key] == null;

List<T>? _parseList<T extends Object>(
  Object? value,
  T? Function(Object?) parse,
) {
  if (value is! List<Object?>) return null;
  final items = <T>[];
  for (final item in value) {
    final parsed = parse(item);
    if (parsed == null) return null;
    items.add(parsed);
  }
  return items;
}

List<T>? _parsePair<T extends Object>(
  Object? value,
  T? Function(Object?) parse,
) => switch (_parseList(value, parse)) {
  final items? when items.length == 2 => items,
  _ => null,
};

Team? _parseTeam(Object? value) {
  if (value
      case {
        'name': final String name,
        'color': final String color,
        'score': final Object? score,
      }
      when isNonEmptyString(name, 30) && hexColorPattern.hasMatch(color)) {
    return switch (asSafeInteger(score)) {
      final points? when points >= 0 && points <= 100 => Team(
        name: name,
        color: color,
        score: points,
      ),
      _ => null,
    };
  }
  return null;
}

PowerUps? _parsePowerUps(Object? value) => switch (value) {
  {
    'usedDouble': final bool usedDouble,
    'usedFiftyFifty': final bool usedFiftyFifty,
  } =>
    PowerUps(usedDouble: usedDouble, usedFiftyFifty: usedFiftyFifty),
  _ => null,
};
