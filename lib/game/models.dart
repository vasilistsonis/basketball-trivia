/// The game's immutable value types.
///
/// Every model serialises with [toJson] to exactly the document the web app
/// stored (same keys, same key order, same shapes), so a saved match or a
/// cached question bank is the same JSON on both platforms. Colours stay
/// `#RRGGBB` strings; the UI converts them.
library;

enum CategoryId {
  geography('geography'),
  history('history'),
  logo('logo'),
  guessWhosMissing('guess-whos-missing'),
  guessThePlayer('guess-the-player');

  const CategoryId(this.id);

  /// The identifier stored in saved matches and in the question bank.
  final String id;

  static final Map<String, CategoryId> _byId = {
    for (final value in values) value.id: value,
  };

  /// The category with the given [id], or null for anything else.
  static CategoryId? fromId(Object? id) => _byId[id];
}

enum GamePhase {
  home('home'),
  teamSetup('team-setup'),
  playing('playing'),
  question('question'),
  gameOver('game-over');

  const GamePhase(this.id);

  final String id;

  static final Map<String, GamePhase> _byId = {
    for (final value in values) value.id: value,
  };

  static GamePhase? fromId(Object? id) => _byId[id];
}

enum PowerUpKind {
  doublePoints('double'),
  fiftyFifty('fifty-fifty');

  const PowerUpKind(this.id);

  final String id;

  static final Map<String, PowerUpKind> _byId = {
    for (final value in values) value.id: value,
  };

  static PowerUpKind? fromId(Object? id) => _byId[id];
}

/// One cell on the board: a category's question value and how many
/// questions the bank holds for it.
final class CategorySlot {
  const CategorySlot({
    required this.key,
    required this.points,
    required this.questionCount,
  });

  final String key;
  final int points;
  final int questionCount;

  CategorySlot copyWith({String? key, int? points, int? questionCount}) =>
      CategorySlot(
        key: key ?? this.key,
        points: points ?? this.points,
        questionCount: questionCount ?? this.questionCount,
      );

  Map<String, Object?> toJson() => {
    'key': key,
    'points': points,
    'questionCount': questionCount,
  };

  @override
  bool operator ==(Object other) =>
      other is CategorySlot &&
      other.key == key &&
      other.points == points &&
      other.questionCount == questionCount;

  @override
  int get hashCode => Object.hash(key, points, questionCount);

  @override
  String toString() => 'CategorySlot${toJson()}';
}

/// A board column: the category's presentation and its slots.
final class GameCategory {
  GameCategory({
    required this.id,
    required this.label,
    required this.icon,
    required this.description,
    required this.color,
    required List<CategorySlot> slots,
    required this.questionCount,
  }) : slots = List.unmodifiable(slots);

  final CategoryId id;
  final String label;
  final String icon;
  final String description;
  final String color;
  final List<CategorySlot> slots;
  final int questionCount;

  GameCategory copyWith({
    CategoryId? id,
    String? label,
    String? icon,
    String? description,
    String? color,
    List<CategorySlot>? slots,
    int? questionCount,
  }) => GameCategory(
    id: id ?? this.id,
    label: label ?? this.label,
    icon: icon ?? this.icon,
    description: description ?? this.description,
    color: color ?? this.color,
    slots: slots ?? this.slots,
    questionCount: questionCount ?? this.questionCount,
  );

  Map<String, Object?> toJson() => {
    'id': id.id,
    'label': label,
    'icon': icon,
    'description': description,
    'color': color,
    'slots': [for (final slot in slots) slot.toJson()],
    'questionCount': questionCount,
  };

  @override
  bool operator ==(Object other) =>
      other is GameCategory &&
      other.id == id &&
      other.label == label &&
      other.icon == icon &&
      other.description == description &&
      other.color == color &&
      _listEquals(other.slots, slots) &&
      other.questionCount == questionCount;

  @override
  int get hashCode => Object.hash(
    id,
    label,
    icon,
    description,
    color,
    Object.hashAll(slots),
    questionCount,
  );

  @override
  String toString() => 'GameCategory${toJson()}';
}

/// A question as it is shown and saved during a match.
final class Question {
  Question({
    required this.id,
    required this.category,
    required this.points,
    required this.question,
    required List<String> options,
    required this.correctIndex,
    this.imageUrl,
  }) : options = List.unmodifiable(options);

  /// Bank ids as strings: negative for the bundled bank, positive for
  /// Supabase rows.
  final String id;
  final CategoryId category;
  final int points;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String? imageUrl;

  Question copyWith({
    String? id,
    CategoryId? category,
    int? points,
    String? question,
    List<String>? options,
    int? correctIndex,
    String? Function()? imageUrl,
  }) => Question(
    id: id ?? this.id,
    category: category ?? this.category,
    points: points ?? this.points,
    question: question ?? this.question,
    options: options ?? this.options,
    correctIndex: correctIndex ?? this.correctIndex,
    imageUrl: imageUrl == null ? this.imageUrl : imageUrl(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'category': category.id,
    'points': points,
    'question': question,
    'options': [...options],
    'correctIndex': correctIndex,
    'imageUrl': ?imageUrl,
  };

  @override
  bool operator ==(Object other) =>
      other is Question &&
      other.id == id &&
      other.category == category &&
      other.points == points &&
      other.question == question &&
      _listEquals(other.options, options) &&
      other.correctIndex == correctIndex &&
      other.imageUrl == imageUrl;

  @override
  int get hashCode => Object.hash(
    id,
    category,
    points,
    question,
    Object.hashAll(options),
    correctIndex,
    imageUrl,
  );

  @override
  String toString() => 'Question${toJson()}';
}

final class Team {
  const Team({required this.name, required this.color, required this.score});

  final String name;
  final String color;
  final int score;

  Team copyWith({String? name, String? color, int? score}) => Team(
    name: name ?? this.name,
    color: color ?? this.color,
    score: score ?? this.score,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'color': color,
    'score': score,
  };

  @override
  bool operator ==(Object other) =>
      other is Team &&
      other.name == name &&
      other.color == color &&
      other.score == score;

  @override
  int get hashCode => Object.hash(name, color, score);

  @override
  String toString() => 'Team${toJson()}';
}

/// The locked-in result of one board slot.
final class AnsweredSlot {
  const AnsweredSlot({
    required this.slotKey,
    required this.answeredByTeam,
    required this.correct,
    required this.questionId,
    required this.selectedIndex,
    required this.correctIndex,
    required this.pointsAwarded,
    required this.powerUp,
  });

  final String slotKey;

  /// 0 or 1.
  final int answeredByTeam;
  final bool correct;
  final String questionId;
  final int selectedIndex;
  final int correctIndex;
  final int pointsAwarded;
  final PowerUpKind? powerUp;

  AnsweredSlot copyWith({
    String? slotKey,
    int? answeredByTeam,
    bool? correct,
    String? questionId,
    int? selectedIndex,
    int? correctIndex,
    int? pointsAwarded,
    PowerUpKind? Function()? powerUp,
  }) => AnsweredSlot(
    slotKey: slotKey ?? this.slotKey,
    answeredByTeam: answeredByTeam ?? this.answeredByTeam,
    correct: correct ?? this.correct,
    questionId: questionId ?? this.questionId,
    selectedIndex: selectedIndex ?? this.selectedIndex,
    correctIndex: correctIndex ?? this.correctIndex,
    pointsAwarded: pointsAwarded ?? this.pointsAwarded,
    powerUp: powerUp == null ? this.powerUp : powerUp(),
  );

  Map<String, Object?> toJson() => {
    'slotKey': slotKey,
    'answeredByTeam': answeredByTeam,
    'correct': correct,
    'questionId': questionId,
    'selectedIndex': selectedIndex,
    'correctIndex': correctIndex,
    'pointsAwarded': pointsAwarded,
    'powerUp': powerUp?.id,
  };

  @override
  bool operator ==(Object other) =>
      other is AnsweredSlot &&
      other.slotKey == slotKey &&
      other.answeredByTeam == answeredByTeam &&
      other.correct == correct &&
      other.questionId == questionId &&
      other.selectedIndex == selectedIndex &&
      other.correctIndex == correctIndex &&
      other.pointsAwarded == pointsAwarded &&
      other.powerUp == powerUp;

  @override
  int get hashCode => Object.hash(
    slotKey,
    answeredByTeam,
    correct,
    questionId,
    selectedIndex,
    correctIndex,
    pointsAwarded,
    powerUp,
  );

  @override
  String toString() => 'AnsweredSlot${toJson()}';
}

/// Per-team one-time-use power-ups (one of each per game).
final class PowerUps {
  const PowerUps({this.usedDouble = false, this.usedFiftyFifty = false});

  final bool usedDouble;
  final bool usedFiftyFifty;

  PowerUps copyWith({bool? usedDouble, bool? usedFiftyFifty}) => PowerUps(
    usedDouble: usedDouble ?? this.usedDouble,
    usedFiftyFifty: usedFiftyFifty ?? this.usedFiftyFifty,
  );

  Map<String, Object?> toJson() => {
    'usedDouble': usedDouble,
    'usedFiftyFifty': usedFiftyFifty,
  };

  @override
  bool operator ==(Object other) =>
      other is PowerUps &&
      other.usedDouble == usedDouble &&
      other.usedFiftyFifty == usedFiftyFifty;

  @override
  int get hashCode => Object.hash(usedDouble, usedFiftyFifty);

  @override
  String toString() => 'PowerUps${toJson()}';
}

/// The teams a new app session starts with.
const List<Team> defaultTeams = [
  Team(name: 'Team 1', color: '#E85D1E', score: 0),
  Team(name: 'Team 2', color: '#3B4D8A', score: 0),
];

/// The whole match. The defaults are the home screen's initial state.
final class GameState {
  GameState({
    this.phase = GamePhase.home,
    List<GameCategory> categories = const [],
    this.gameId,
    List<Team> teams = defaultTeams,
    this.currentTeamIndex = 0,
    Map<String, AnsweredSlot> answeredSlots = const {},
    this.currentQuestion,
    this.currentSlotKey,
    this.totalSlots = 0,
    List<PowerUps> powerUps = const [PowerUps(), PowerUps()],
    this.activeDouble = false,
    List<int> fiftyFiftyEliminated = const [],
    this.selectedAnswerIndex,
    this.answerRevealed = false,
    List<String> seenQuestionIds = const [],
  }) : categories = List.unmodifiable(categories),
       teams = List.unmodifiable(teams),
       answeredSlots = Map.unmodifiable(answeredSlots),
       powerUps = List.unmodifiable(powerUps),
       fiftyFiftyEliminated = List.unmodifiable(fiftyFiftyEliminated),
       seenQuestionIds = List.unmodifiable(seenQuestionIds);

  final GamePhase phase;
  final List<GameCategory> categories;

  /// Identifies this match so a late request cannot open a question in a new
  /// match.
  final String? gameId;

  /// Always two teams.
  final List<Team> teams;

  /// 0 or 1.
  final int currentTeamIndex;

  /// Keyed by slot key, in the order the slots were answered: saved-match
  /// validation checks turn parity against this order.
  final Map<String, AnsweredSlot> answeredSlots;
  final Question? currentQuestion;
  final String? currentSlotKey;
  final int totalSlots;

  /// Power-up usage tracking per team.
  final List<PowerUps> powerUps;

  /// Whether the 2× multiplier is active for the current question.
  final bool activeDouble;

  /// Indices of options eliminated by 50/50 for the current question.
  final List<int> fiftyFiftyEliminated;

  /// Selection and reveal are saved with the match, before rendering the
  /// answer.
  final int? selectedAnswerIndex;
  final bool answerRevealed;
  final List<String> seenQuestionIds;

  GameState copyWith({
    GamePhase? phase,
    List<GameCategory>? categories,
    String? Function()? gameId,
    List<Team>? teams,
    int? currentTeamIndex,
    Map<String, AnsweredSlot>? answeredSlots,
    Question? Function()? currentQuestion,
    String? Function()? currentSlotKey,
    int? totalSlots,
    List<PowerUps>? powerUps,
    bool? activeDouble,
    List<int>? fiftyFiftyEliminated,
    int? Function()? selectedAnswerIndex,
    bool? answerRevealed,
    List<String>? seenQuestionIds,
  }) => GameState(
    phase: phase ?? this.phase,
    categories: categories ?? this.categories,
    gameId: gameId == null ? this.gameId : gameId(),
    teams: teams ?? this.teams,
    currentTeamIndex: currentTeamIndex ?? this.currentTeamIndex,
    answeredSlots: answeredSlots ?? this.answeredSlots,
    currentQuestion: currentQuestion == null
        ? this.currentQuestion
        : currentQuestion(),
    currentSlotKey: currentSlotKey == null
        ? this.currentSlotKey
        : currentSlotKey(),
    totalSlots: totalSlots ?? this.totalSlots,
    powerUps: powerUps ?? this.powerUps,
    activeDouble: activeDouble ?? this.activeDouble,
    fiftyFiftyEliminated: fiftyFiftyEliminated ?? this.fiftyFiftyEliminated,
    selectedAnswerIndex: selectedAnswerIndex == null
        ? this.selectedAnswerIndex
        : selectedAnswerIndex(),
    answerRevealed: answerRevealed ?? this.answerRevealed,
    seenQuestionIds: seenQuestionIds ?? this.seenQuestionIds,
  );

  Map<String, Object?> toJson() => {
    'phase': phase.id,
    'categories': [for (final category in categories) category.toJson()],
    'gameId': gameId,
    'teams': [for (final team in teams) team.toJson()],
    'currentTeamIndex': currentTeamIndex,
    'answeredSlots': {
      for (final MapEntry(:key, :value) in answeredSlots.entries)
        key: value.toJson(),
    },
    'currentQuestion': currentQuestion?.toJson(),
    'currentSlotKey': currentSlotKey,
    'totalSlots': totalSlots,
    'powerUps': [for (final powerUp in powerUps) powerUp.toJson()],
    'activeDouble': activeDouble,
    'fiftyFiftyEliminated': [...fiftyFiftyEliminated],
    'selectedAnswerIndex': selectedAnswerIndex,
    'answerRevealed': answerRevealed,
    'seenQuestionIds': [...seenQuestionIds],
  };

  @override
  bool operator ==(Object other) =>
      other is GameState &&
      other.phase == phase &&
      _listEquals(other.categories, categories) &&
      other.gameId == gameId &&
      _listEquals(other.teams, teams) &&
      other.currentTeamIndex == currentTeamIndex &&
      _orderedMapEquals(other.answeredSlots, answeredSlots) &&
      other.currentQuestion == currentQuestion &&
      other.currentSlotKey == currentSlotKey &&
      other.totalSlots == totalSlots &&
      _listEquals(other.powerUps, powerUps) &&
      other.activeDouble == activeDouble &&
      _listEquals(other.fiftyFiftyEliminated, fiftyFiftyEliminated) &&
      other.selectedAnswerIndex == selectedAnswerIndex &&
      other.answerRevealed == answerRevealed &&
      _listEquals(other.seenQuestionIds, seenQuestionIds);

  @override
  int get hashCode => Object.hash(
    phase,
    Object.hashAll(categories),
    gameId,
    Object.hashAll(teams),
    currentTeamIndex,
    Object.hashAll([
      for (final MapEntry(:key, :value) in answeredSlots.entries)
        Object.hash(key, value),
    ]),
    currentQuestion,
    currentSlotKey,
    totalSlots,
    Object.hashAll(powerUps),
    activeDouble,
    Object.hashAll(fiftyFiftyEliminated),
    selectedAnswerIndex,
    answerRevealed,
    Object.hashAll(seenQuestionIds),
  );

  @override
  String toString() => 'GameState${toJson()}';
}

/// A question in the bank. Negative ids belong to the bundled bank; positive
/// ids come from Supabase.
final class QuestionBankEntry {
  QuestionBankEntry({
    required this.id,
    required this.slotKey,
    required this.category,
    required this.points,
    required this.question,
    required List<String> options,
    required this.correctIndex,
    this.imageUrl,
  }) : options = List.unmodifiable(options);

  final int id;
  final String slotKey;
  final CategoryId category;
  final int points;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String? imageUrl;

  /// Image clues are kept in the bank but never served (see
  /// `QuestionBankClient.getQuestion`).
  bool get hasImage => imageUrl?.isNotEmpty ?? false;

  /// The question as a match stores it: the bank id becomes a string and the
  /// slot key is dropped.
  Question toQuestion() => Question(
    id: '$id',
    category: category,
    points: points,
    question: question,
    options: options,
    correctIndex: correctIndex,
    imageUrl: imageUrl,
  );

  QuestionBankEntry copyWith({
    int? id,
    String? slotKey,
    CategoryId? category,
    int? points,
    String? question,
    List<String>? options,
    int? correctIndex,
    String? Function()? imageUrl,
  }) => QuestionBankEntry(
    id: id ?? this.id,
    slotKey: slotKey ?? this.slotKey,
    category: category ?? this.category,
    points: points ?? this.points,
    question: question ?? this.question,
    options: options ?? this.options,
    correctIndex: correctIndex ?? this.correctIndex,
    imageUrl: imageUrl == null ? this.imageUrl : imageUrl(),
  );

  /// The question-cache entry shape.
  Map<String, Object?> toJson() => {
    'id': id,
    'category': category.id,
    'points': points,
    'question': question,
    'options': [...options],
    'correctIndex': correctIndex,
    'imageUrl': ?imageUrl,
    'slotKey': slotKey,
  };

  @override
  bool operator ==(Object other) =>
      other is QuestionBankEntry &&
      other.id == id &&
      other.slotKey == slotKey &&
      other.category == category &&
      other.points == points &&
      other.question == question &&
      _listEquals(other.options, options) &&
      other.correctIndex == correctIndex &&
      other.imageUrl == imageUrl;

  @override
  int get hashCode => Object.hash(
    id,
    slotKey,
    category,
    points,
    question,
    Object.hashAll(options),
    correctIndex,
    imageUrl,
  );

  @override
  String toString() => 'QuestionBankEntry${toJson()}';
}

/// A persisted match snapshot.
final class SavedGame {
  const SavedGame({required this.savedAt, required this.state});

  /// The only document version the app reads and writes.
  static const int version = 1;

  /// ISO-8601 UTC timestamp, as written by JavaScript's `toISOString()`.
  final String savedAt;
  final GameState state;

  SavedGame copyWith({String? savedAt, GameState? state}) =>
      SavedGame(savedAt: savedAt ?? this.savedAt, state: state ?? this.state);

  Map<String, Object?> toJson() => {
    'version': version,
    'savedAt': savedAt,
    'state': state.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is SavedGame && other.savedAt == savedAt && other.state == state;

  @override
  int get hashCode => Object.hash(savedAt, state);

  @override
  String toString() => 'SavedGame${toJson()}';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var index = 0; index < a.length; index += 1) {
    if (a[index] != b[index]) return false;
  }
  return true;
}

/// Order matters: two matches that answered the same slots in a different
/// order had different turns.
bool _orderedMapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  final left = a.entries.iterator;
  final right = b.entries.iterator;
  while (left.moveNext() && right.moveNext()) {
    if (left.current.key != right.current.key ||
        left.current.value != right.current.value) {
      return false;
    }
  }
  return true;
}
