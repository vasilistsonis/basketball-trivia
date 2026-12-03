/// Pure game transitions. Randomness and persistence live in the
/// `GameController`.
library;

import 'dart:math';

import 'catalog.dart';
import 'models.dart';

/// Everything that can happen in a match. The optional `questionId` and
/// `gameId` guards reject actions that were meant for a question or a match
/// that is no longer on screen.
sealed class GameAction {
  const GameAction();
}

final class SetCategories extends GameAction {
  const SetCategories(this.categories);

  final List<GameCategory> categories;
}

final class StartSetup extends GameAction {
  const StartSetup();
}

final class SetTeams extends GameAction {
  const SetTeams(this.teams);

  final List<Team> teams;
}

final class StartGame extends GameAction {
  const StartGame({this.gameId});

  /// Assigned by the controller; a match never starts without one.
  final String? gameId;
}

final class SetQuestion extends GameAction {
  const SetQuestion({
    required this.question,
    required this.slotKey,
    this.gameId,
  });

  final Question question;
  final String slotKey;
  final String? gameId;
}

final class SelectAnswer extends GameAction {
  const SelectAnswer(this.selectedIndex, {this.questionId});

  final int selectedIndex;
  final String? questionId;
}

final class RevealAnswer extends GameAction {
  const RevealAnswer({this.questionId});

  final String? questionId;
}

final class ContinueQuestion extends GameAction {
  const ContinueQuestion({this.questionId});

  final String? questionId;
}

/// Compatibility for callers that formerly confirmed and advanced at once.
final class AnswerQuestion extends GameAction {
  const AnswerQuestion(this.selectedIndex);

  final int selectedIndex;
}

final class CloseQuestion extends GameAction {
  const CloseQuestion();
}

final class GoHome extends GameAction {
  const GoHome();
}

final class ResumeGame extends GameAction {
  const ResumeGame(this.state);

  final GameState state;
}

final class UseDouble extends GameAction {
  const UseDouble({this.questionId});

  final String? questionId;
}

final class UseFiftyFifty extends GameAction {
  const UseFiftyFifty({this.eliminated, this.questionId});

  /// The two wrong options to hide. The controller picks them at random.
  final List<int>? eliminated;
  final String? questionId;
}

GameState createInitialState([List<GameCategory> categories = const []]) =>
    GameState(categories: categories);

bool canSaveGame(GameState state) =>
    (state.gameId?.isNotEmpty ?? false) &&
    switch (state.phase) {
      GamePhase.playing || GamePhase.question || GamePhase.gameOver => true,
      GamePhase.home || GamePhase.teamSetup => false,
    };

/// What the open question is worth right now: doubled by 2×, halved (rounded
/// up) by 50/50.
int effectivePoints(GameState state) {
  final points = state.currentQuestion?.points ?? 0;
  if (state.activeDouble) return points * 2;
  return state.fiftyFiftyEliminated.isNotEmpty ? (points / 2).ceil() : points;
}

/// Two distinct wrong options, chosen uniformly at random.
List<int> pickFiftyFiftyEliminations(int correctIndex, [Random? random]) {
  final rng = random ?? Random();
  final wrong = [
    for (var index = 0; index < 4; index += 1)
      if (index != correctIndex) index,
  ];
  for (var index = wrong.length - 1; index > 0; index -= 1) {
    final swap = rng.nextInt(index + 1);
    final held = wrong[index];
    wrong[index] = wrong[swap];
    wrong[swap] = held;
  }
  return wrong.sublist(0, 2);
}

/// Applies [action] to [state]. All transitions are pure. A rejected action
/// returns the identical [state] object, so callers can skip no-ops with
/// `identical`.
GameState gameReducer(GameState state, GameAction action) => switch (action) {
  SetCategories(:final categories) => _setCategories(state, categories),
  StartSetup() => _startSetup(state),
  SetTeams(:final teams) => _setTeams(state, teams),
  StartGame(:final gameId) => _startGame(state, gameId),
  SetQuestion() => _setQuestion(state, action),
  SelectAnswer(:final selectedIndex, :final questionId) => _selectAnswer(
    state,
    selectedIndex,
    questionId,
  ),
  UseDouble(:final questionId) => _useDouble(state, questionId),
  UseFiftyFifty(:final eliminated, :final questionId) => _useFiftyFifty(
    state,
    eliminated,
    questionId,
  ),
  RevealAnswer(:final questionId) => _revealAnswer(state, questionId),
  ContinueQuestion(:final questionId) => _finishQuestion(state, questionId),
  CloseQuestion() => _finishQuestion(state, null),
  AnswerQuestion(:final selectedIndex) => _answerQuestion(state, selectedIndex),
  ResumeGame(state: final saved) =>
    state.phase == GamePhase.home && canSaveGame(saved) ? saved : state,
  GoHome() => createInitialState(
    state.categories,
  ).copyWith(teams: _normalizeTeams(state.teams)),
};

typedef _OpenQuestion = ({Question question, String slotKey});

/// The open question and its slot, provided [questionId] (when given) still
/// names it.
_OpenQuestion? _activeQuestion(GameState state, String? questionId) {
  if (state
      case GameState(
        phase: GamePhase.question,
        currentQuestion: final question?,
        currentSlotKey: final slotKey?,
      )
      when slotKey.isNotEmpty &&
          (questionId == null || question.id == questionId)) {
    return (question: question, slotKey: slotKey);
  }
  return null;
}

/// The open question while it can still be answered.
_OpenQuestion? _answerableQuestion(GameState state, String? questionId) =>
    switch (_activeQuestion(state, questionId)) {
      final open?
          when !state.answerRevealed &&
              !state.answeredSlots.containsKey(open.slotKey) =>
        open,
      _ => null,
    };

GameState _resetQuestion(GameState state) => state.copyWith(
  currentQuestion: () => null,
  currentSlotKey: () => null,
  activeDouble: false,
  fiftyFiftyEliminated: const [],
  selectedAnswerIndex: () => null,
  answerRevealed: false,
);

Team _normalizeTeam(Team team, int index) {
  final trimmed = team.name.trim();
  final name = trimmed.length > 30 ? trimmed.substring(0, 30) : trimmed;
  return Team(
    name: name.isEmpty ? 'Team ${index + 1}' : name,
    color: hexColorPattern.hasMatch(team.color)
        ? team.color
        : defaultTeams[index].color,
    score: 0,
  );
}

List<Team> _normalizeTeams(List<Team> teams) => [
  for (final (index, team) in teams.indexed) _normalizeTeam(team, index),
];

List<T> _replaceAt<T>(List<T> items, int index, T value) => [
  for (final (position, item) in items.indexed)
    position == index ? value : item,
];

int _boardSize(GameState state) =>
    state.categories.fold(0, (sum, category) => sum + category.slots.length);

GameState _setCategories(GameState state, List<GameCategory> categories) {
  // Freeze the board for the whole match, even if a bank refresh finishes
  // midgame.
  final editable =
      state.phase == GamePhase.home || state.phase == GamePhase.teamSetup;
  return editable &&
          isCategories([for (final category in categories) category.toJson()])
      ? state.copyWith(categories: categories)
      : state;
}

GameState _startSetup(GameState state) =>
    state.phase == GamePhase.home || state.phase == GamePhase.gameOver
    ? createInitialState(state.categories).copyWith(
        phase: GamePhase.teamSetup,
        teams: _normalizeTeams(state.teams),
      )
    : state;

GameState _setTeams(GameState state, List<Team> teams) =>
    state.phase == GamePhase.teamSetup && teams.length == 2
    ? state.copyWith(teams: _normalizeTeams(teams))
    : state;

GameState _startGame(GameState state, String? gameId) {
  final totalSlots = _boardSize(state);
  // The controller assigns a unique id before reducing this public action.
  if (state.phase != GamePhase.teamSetup ||
      totalSlots == 0 ||
      gameId == null ||
      gameId.isEmpty) {
    return state;
  }
  return createInitialState(state.categories).copyWith(
    phase: GamePhase.playing,
    gameId: () => gameId,
    totalSlots: totalSlots,
    teams: _normalizeTeams(state.teams),
  );
}

GameState _setQuestion(GameState state, SetQuestion action) {
  final SetQuestion(:question, :slotKey, :gameId) = action;
  final slot = findSlot(slotKey);
  if (state.phase != GamePhase.playing ||
      state.currentQuestion != null ||
      state.answeredSlots.containsKey(slotKey) ||
      (gameId != null && state.gameId != gameId) ||
      slot == null ||
      !isQuestion(question.toJson()) ||
      question.category != slot.category ||
      question.points != slot.points ||
      !state.categories.any(
        (category) => category.slots.any((item) => item.key == slotKey),
      )) {
    return state;
  }
  return _resetQuestion(state).copyWith(
    phase: GamePhase.question,
    currentQuestion: () => question,
    currentSlotKey: () => slotKey,
    seenQuestionIds: {...state.seenQuestionIds, question.id}.toList(),
  );
}

GameState _selectAnswer(
  GameState state,
  int selectedIndex,
  String? questionId,
) =>
    _answerableQuestion(state, questionId) != null &&
        isIndex(selectedIndex) &&
        !state.fiftyFiftyEliminated.contains(selectedIndex)
    ? state.copyWith(selectedAnswerIndex: () => selectedIndex)
    : state;

GameState _useDouble(GameState state, String? questionId) {
  final team = state.currentTeamIndex;
  final powerUp = state.powerUps[team];
  if (_answerableQuestion(state, questionId) == null ||
      powerUp.usedDouble ||
      state.activeDouble ||
      state.fiftyFiftyEliminated.isNotEmpty) {
    return state;
  }
  return state.copyWith(
    powerUps: _replaceAt(
      state.powerUps,
      team,
      powerUp.copyWith(usedDouble: true),
    ),
    activeDouble: true,
  );
}

GameState _useFiftyFifty(
  GameState state,
  List<int>? requested,
  String? questionId,
) {
  final team = state.currentTeamIndex;
  final powerUp = state.powerUps[team];
  final open = _answerableQuestion(state, questionId);
  if (open == null ||
      powerUp.usedFiftyFifty ||
      state.activeDouble ||
      state.fiftyFiftyEliminated.isNotEmpty) {
    return state;
  }
  final correctIndex = open.question.correctIndex;
  // The controller supplies random choices. A deterministic fallback also
  // makes direct reducer use predictable, including replaying a stored
  // sequence of actions.
  final eliminated =
      requested ??
      [
        for (var index = 0; index < 4; index += 1)
          if (index != correctIndex) index,
      ].sublist(0, 2);
  if (eliminated.length != 2 ||
      eliminated.toSet().length != 2 ||
      eliminated.any((index) => !isIndex(index) || index == correctIndex)) {
    return state;
  }
  final selected = state.selectedAnswerIndex;
  return state.copyWith(
    powerUps: _replaceAt(
      state.powerUps,
      team,
      powerUp.copyWith(usedFiftyFifty: true),
    ),
    fiftyFiftyEliminated: eliminated,
    selectedAnswerIndex: () =>
        selected != null && eliminated.contains(selected) ? null : selected,
  );
}

GameState _revealAnswer(GameState state, String? questionId) {
  final open = _answerableQuestion(state, questionId);
  final selected = state.selectedAnswerIndex;
  if (open == null ||
      selected == null ||
      !isIndex(selected) ||
      state.fiftyFiftyEliminated.contains(selected)) {
    return state;
  }
  final (:question, :slotKey) = open;
  final team = state.currentTeamIndex;
  final correct = selected == question.correctIndex;
  final pointsAwarded = correct ? effectivePoints(state) : 0;
  final answered = AnsweredSlot(
    slotKey: slotKey,
    answeredByTeam: team,
    correct: correct,
    questionId: question.id,
    selectedIndex: selected,
    correctIndex: question.correctIndex,
    pointsAwarded: pointsAwarded,
    powerUp: state.activeDouble
        ? PowerUpKind.doublePoints
        : state.fiftyFiftyEliminated.isNotEmpty
        ? PowerUpKind.fiftyFifty
        : null,
  );
  final scorer = state.teams[team];
  // Scoring and locking the answer happen in one durable state transition.
  return state.copyWith(
    teams: _replaceAt(
      state.teams,
      team,
      scorer.copyWith(score: scorer.score + pointsAwarded),
    ),
    answerRevealed: true,
    answeredSlots: {...state.answeredSlots, slotKey: answered},
  );
}

/// Continue (or close) after the reveal: the turn passes, and the match ends
/// once every slot is answered.
GameState _finishQuestion(GameState state, String? questionId) {
  if (_activeQuestion(state, questionId) == null || !state.answerRevealed) {
    return state;
  }
  return _resetQuestion(state).copyWith(
    phase: state.answeredSlots.length == state.totalSlots
        ? GamePhase.gameOver
        : GamePhase.playing,
    currentTeamIndex: state.currentTeamIndex == 0 ? 1 : 0,
  );
}

GameState _answerQuestion(GameState state, int selectedIndex) {
  if (_activeQuestion(state, null) == null ||
      !isIndex(selectedIndex) ||
      state.fiftyFiftyEliminated.contains(selectedIndex) ||
      (state.answerRevealed && selectedIndex != state.selectedAnswerIndex)) {
    return state;
  }
  final selected = state.answerRevealed
      ? state
      : gameReducer(state, SelectAnswer(selectedIndex));
  final revealed = gameReducer(selected, const RevealAnswer());
  return gameReducer(revealed, const ContinueQuestion());
}
