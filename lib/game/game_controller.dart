/// The match controller: owns the game state, persists it, and fetches
/// questions.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'catalog.dart';
import 'game_storage.dart';
import 'models.dart';
import 'question_bank.dart';
import 'reducer.dart';
import 'saved_game.dart';

/// Shown on the board when a question could not be fetched.
const String questionErrorMessage =
    'That question could not be opened. Tap the slot to try again.';

/// A random (version 4) UUID, from a cryptographically secure generator
/// unless [random] is given.
String randomUuidV4([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = [
    for (var index = 0; index < 16; index += 1) source.nextInt(256),
  ];
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')]
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// Runs a match: every change goes through [dispatch], which reduces the
/// action, saves the result and then notifies listeners.
///
/// Saved matches are offered on the home screen ([savedGame], [resumeGame]),
/// never resumed automatically.
class GameController extends ChangeNotifier {
  GameController({
    required QuestionBankClient bank,
    GameStorage? storage,
    String Function()? newGameId,
    Random? random,
  }) : _bank = bank,
       _storage = storage,
       _newGameId = newGameId ?? randomUuidV4,
       _random = random ?? Random(),
       _state = createInitialState(bank.getCategories()),
       _savedGame = readSavedGame(storage);

  final QuestionBankClient _bank;
  final GameStorage? _storage;
  final String Function() _newGameId;
  final Random _random;

  GameState _state;
  SavedGame? _savedGame;
  String? _storageWarning;
  bool _loading = false;
  String? _error;

  /// Bumped to invalidate question requests in flight.
  int _questionRequest = 0;
  bool _questionPending = false;
  Future<void>? _categoryRequest;
  bool _disposed = false;

  GameState get state => _state;

  /// Whether a question is being fetched.
  bool get loading => _loading;

  /// A user-facing error from the last question request.
  String? get error => _error;

  /// The latest snapshot of a saveable match, offered on the home screen.
  SavedGame? get savedGame => _savedGame;

  /// Set while the device cannot save or clear the match.
  String? get storageWarning => _storageWarning;

  void dispatch(GameAction incoming) {
    if (_disposed) return;
    final current = _state;
    final action = _prepare(incoming, current);
    if (action == null) return;
    final next = gameReducer(current, action);
    if (identical(next, current)) return;
    if (action case GoHome() || StartSetup() || StartGame() || ResumeGame()) {
      // Invalidate in-flight callbacks immediately, before the next frame.
      _questionRequest += 1;
      _questionPending = false;
      _loading = false;
      _error = null;
    }
    if (canSaveGame(current) && !canSaveGame(next)) _persist(current);
    // Save the reveal and award together before the UI can show the correct
    // answer. Backgrounding, relaunching, and duplicate taps cannot award
    // twice.
    if (canSaveGame(next)) _persist(next);
    _state = next;
    notifyListeners();
  }

  /// Fills in what the public actions leave to the controller: a fresh match
  /// id, random 50/50 choices, and a re-validated snapshot to resume. Null
  /// drops the action.
  GameAction? _prepare(GameAction action, GameState current) => switch ((
    action,
    current.currentQuestion,
  )) {
    (StartGame(), _) => StartGame(gameId: _newGameId()),
    (UseFiftyFifty(eliminated: null, :final questionId), final question?) =>
      UseFiftyFifty(
        eliminated: pickFiftyFiftyEliminations(question.correctIndex, _random),
        questionId: questionId,
      ),
    (ResumeGame(:final state), _) => switch (validateSavedGame({
      'version': SavedGame.version,
      'savedAt': DateTime.now().toUtc().toIso8601String(),
      'state': state.toJson(),
    })) {
      final checked? => ResumeGame(checked.state),
      null => null,
    },
    _ => action,
  };

  /// Writes a snapshot of [state] when it is a saveable match.
  bool _persist(GameState state) {
    final snapshot = createSavedGame(state);
    if (snapshot == null) return false;
    _savedGame = snapshot;
    _storageWarning = writeSavedGame(_storage, snapshot)
        ? null
        : storageWarningMessage;
    return true;
  }

  /// Saves the current match now; call it when the app goes to the
  /// background.
  void saveNow() {
    if (!_disposed && _persist(_state)) notifyListeners();
  }

  /// Refreshes the board from the question bank. Single-flight, and never
  /// blocks play: the cached or bundled board is already in place.
  Future<void> loadCategories() => _categoryRequest ??= _loadCategories();

  Future<void> _loadCategories() async {
    try {
      final categories = await _bank.refreshCategories();
      if (!_disposed) dispatch(SetCategories(categories));
    } finally {
      _categoryRequest = null;
    }
  }

  /// Opens a question for [slotKey]. Ignored while another question is
  /// loading, and its result is dropped if the match changed meanwhile.
  Future<void> selectSlot(String slotKey) async {
    final before = _state;
    final gameId = before.gameId;
    if (_questionPending ||
        before.phase != GamePhase.playing ||
        gameId == null ||
        gameId.isEmpty ||
        before.answeredSlots.containsKey(slotKey) ||
        !before.categories.any(
          (category) => category.slots.any((slot) => slot.key == slotKey),
        )) {
      return;
    }
    _questionPending = true;
    final requestId = ++_questionRequest;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final entry = await _bank.getQuestion(slotKey, [
        // Bank ids are integers; anything else cannot be excluded.
        for (final id in before.seenQuestionIds)
          ?asSafeInteger(num.tryParse(id)),
      ]);
      if (_disposed ||
          requestId != _questionRequest ||
          _state.gameId != gameId) {
        return;
      }
      dispatch(
        SetQuestion(
          gameId: gameId,
          slotKey: slotKey,
          question: entry.toQuestion(),
        ),
      );
    } on Exception {
      if (!_disposed && requestId == _questionRequest) {
        _error = questionErrorMessage;
      }
    } finally {
      if (!_disposed && requestId == _questionRequest) {
        _questionPending = false;
        _loading = false;
        notifyListeners();
      }
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  /// Resumes the saved match from the home screen.
  void resumeGame() {
    final snapshot = _savedGame;
    if (snapshot != null && _state.phase == GamePhase.home) {
      dispatch(ResumeGame(snapshot.state));
    }
  }

  /// Forgets the saved match, from the home screen.
  void discardSavedGame() {
    if (_disposed || _state.phase != GamePhase.home) return;
    final storage = _storage;
    if (storage != null && !removeSavedGame(storage)) {
      _storageWarning = discardWarningMessage;
    } else {
      _savedGame = null;
      _storageWarning = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _questionRequest += 1;
    _questionPending = false;
    super.dispose();
  }
}
