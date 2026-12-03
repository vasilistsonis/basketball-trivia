/// The fixed board layout and the validators that guard every piece of
/// content (remote rows, cached questions, saved matches) before it reaches
/// the game.
///
/// The validators take decoded JSON (`Object?`) and apply exactly the web
/// app's rules, so a document is accepted or rejected the same way on both
/// platforms.
library;

import 'models.dart';

final class CategoryDefinition {
  const CategoryDefinition({
    required this.id,
    required this.label,
    required this.icon,
    required this.description,
    required this.color,
    required this.prefix,
    required this.points,
  });

  final CategoryId id;
  final String label;
  final String icon;
  final String description;
  final String color;

  /// Slot keys are `'$prefix-$points'`.
  final String prefix;
  final List<int> points;
}

const List<CategoryDefinition> categoryDefinitions = [
  CategoryDefinition(
    id: CategoryId.geography,
    label: 'Geography',
    icon: '🌍',
    description: 'NBA & EuroLeague arenas, cities and courts',
    color: '#3B4D8A',
    prefix: 'geography',
    points: [1, 2, 3],
  ),
  CategoryDefinition(
    id: CategoryId.history,
    label: 'History',
    icon: '📜',
    description: 'Basketball champions, records and milestones',
    color: '#A4661B',
    prefix: 'history',
    points: [1, 2, 3],
  ),
  CategoryDefinition(
    id: CategoryId.logo,
    label: 'Logo',
    icon: '🎨',
    description: 'Team emblems, colors and visual clues',
    color: '#77508A',
    prefix: 'logo',
    points: [1, 2],
  ),
  CategoryDefinition(
    id: CategoryId.guessWhosMissing,
    label: "Who's Missing?",
    icon: '🔍',
    description: 'Complete an iconic basketball lineup',
    color: '#10523A',
    prefix: 'missing',
    points: [1, 2, 3],
  ),
  CategoryDefinition(
    id: CategoryId.guessThePlayer,
    label: 'Guess the Player',
    icon: '🃏',
    description: 'Name the player from his career clues',
    color: '#B5311A',
    prefix: 'player',
    points: [1, 2, 3],
  ),
];

final class SlotDefinition {
  const SlotDefinition({
    required this.key,
    required this.category,
    required this.points,
  });

  final String key;
  final CategoryId category;
  final int points;
}

/// The fourteen board slots, in board order.
final List<SlotDefinition> slotDefinitions = List.unmodifiable([
  for (final category in categoryDefinitions)
    for (final points in category.points)
      SlotDefinition(
        key: '${category.prefix}-$points',
        category: category.id,
        points: points,
      ),
]);

final Map<String, SlotDefinition> _slotsByKey = {
  for (final slot in slotDefinitions) slot.key: slot,
};

SlotDefinition? findSlot(String key) => _slotsByKey[key];

/// `#RRGGBB`, either case.
final RegExp hexColorPattern = RegExp(r'^#[\da-f]{6}$', caseSensitive: false);

const int _maxSafeInteger = 9007199254740991;

/// [value] as an int when it is what JavaScript calls a safe integer
/// (`Number.isSafeInteger`): integral, finite and within ±(2^53 − 1). JSON
/// has a single number type, so an integral double such as `3.0` counts.
int? asSafeInteger(Object? value) => switch (value) {
  final int number when number.abs() <= _maxSafeInteger => number,
  final double number
      when number.isFinite &&
          number == number.truncateToDouble() &&
          number.abs() <= _maxSafeInteger =>
    number.toInt(),
  _ => null,
};

bool isSafeInteger(Object? value) => asSafeInteger(value) != null;

bool isRecord(Object? value) => value is Map<String, Object?>;

bool isNonEmptyString(Object? value, [int maxLength = 500]) =>
    value is String && value.trim().isNotEmpty && value.length <= maxLength;

/// [value] as an answer index (0–3), or null.
int? asIndex(Object? value) => switch (asSafeInteger(value)) {
  final index? when index >= 0 && index < 4 => index,
  _ => null,
};

bool isIndex(Object? value) => asIndex(value) != null;

bool isCategoryId(Object? value) => CategoryId.fromId(value) != null;

final RegExp _outerControlOrSpace = RegExp(
  r'^[\u0000-\u0020]+|[\u0000-\u0020]+$',
);
final RegExp _tabOrNewline = RegExp('[\t\n\r]');

/// [value] as an https URL, read the way a browser's `new URL()` reads it:
/// surrounding spaces and control characters, and tabs or newlines anywhere,
/// are ignored; the host must be a plain host name and the port in range.
/// Null for anything else.
Uri? parseHttpsUrl(String value) {
  final url = Uri.tryParse(
    value.replaceAll(_outerControlOrSpace, '').replaceAll(_tabOrNewline, ''),
  );
  if (url == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.host.contains('%') ||
      url.port > 65535) {
    return null;
  }
  return url;
}

/// Only https URLs without credentials may ever be loaded.
bool isImageUrl(Object? value) {
  if (value is! String || value.length > 2048) return false;
  return parseHttpsUrl(value)?.userInfo.isEmpty ?? false;
}

/// Validates a decoded question and returns it as a model, or null when any
/// field is missing or out of bounds. Options must be four distinct answers,
/// compared trimmed and case-insensitively.
Question? parseQuestion(Object? value) {
  if (value is! Map<String, Object?>) return null;
  if (value case {
    'id': final String id,
    'category': final Object? category,
    'points': final Object? points,
    'question': final String text,
    'options': final List<Object?> options,
    'correctIndex': final Object? correctIndex,
  }) {
    final categoryId = CategoryId.fromId(category);
    final pointValue = asSafeInteger(points);
    final answers = options.whereType<String>().toList();
    final answerIndex = asIndex(correctIndex);
    final imageUrl = value['imageUrl'];
    if (!isNonEmptyString(id, 100) ||
        categoryId == null ||
        pointValue == null ||
        pointValue < 1 ||
        pointValue > 3 ||
        !isNonEmptyString(text, 4000) ||
        options.length != 4 ||
        answers.length != 4 ||
        !answers.every((option) => isNonEmptyString(option, 500)) ||
        {for (final option in answers) option.trim().toLowerCase()}.length !=
            4 ||
        answerIndex == null ||
        (value.containsKey('imageUrl') && !isImageUrl(imageUrl))) {
      return null;
    }
    return Question(
      id: id,
      category: categoryId,
      points: pointValue,
      question: text,
      options: answers,
      correctIndex: answerIndex,
      imageUrl: imageUrl is String ? imageUrl : null,
    );
  }
  return null;
}

bool isQuestion(Object? value) => parseQuestion(value) != null;

/// Validates a decoded board: the five categories in their fixed order, each
/// with its fixed slots, a playable question count per slot and a matching
/// category total. Returns the board as models, or null.
List<GameCategory>? parseCategories(Object? value) {
  if (value is! List<Object?> || value.length != categoryDefinitions.length) {
    return null;
  }
  final categories = <GameCategory>[];
  for (final (index, item) in value.indexed) {
    final category = _parseCategory(item, categoryDefinitions[index]);
    if (category == null) return null;
    categories.add(category);
  }
  return categories;
}

bool isCategories(Object? value) => parseCategories(value) != null;

GameCategory? _parseCategory(Object? value, CategoryDefinition definition) {
  if (value
      case {
        'id': final Object? id,
        'label': final String label,
        'description': final String description,
        'icon': final String icon,
        'color': final String color,
        'slots': final List<Object?> slots,
        'questionCount': final Object? questionCount,
      }
      when id == definition.id.id &&
          isNonEmptyString(label, 80) &&
          isNonEmptyString(description, 250) &&
          isNonEmptyString(icon, 20) &&
          hexColorPattern.hasMatch(color) &&
          slots.length == definition.points.length) {
    final parsedSlots = <CategorySlot>[];
    for (final (index, slot) in slots.indexed) {
      final parsed = _parseSlot(slot, definition, definition.points[index]);
      if (parsed == null) return null;
      parsedSlots.add(parsed);
    }
    final total = parsedSlots.fold(0, (sum, slot) => sum + slot.questionCount);
    if (questionCount != total) return null;
    return GameCategory(
      id: definition.id,
      label: label,
      icon: icon,
      description: description,
      color: color,
      slots: parsedSlots,
      questionCount: total,
    );
  }
  return null;
}

CategorySlot? _parseSlot(
  Object? value,
  CategoryDefinition definition,
  int points,
) {
  final key = '${definition.prefix}-$points';
  if (value
      case {
        'key': final Object? slotKey,
        'points': final Object? slotPoints,
        'questionCount': final Object? count,
      }
      when slotKey == key && slotPoints == points) {
    return switch (asSafeInteger(count)) {
      final questionCount? when questionCount > 0 && questionCount <= 100000 =>
        CategorySlot(key: key, points: points, questionCount: questionCount),
      _ => null,
    };
  }
  return null;
}

/// The board always has the original five categories and fourteen slots.
List<GameCategory> categoriesFromCounts(Map<String, int> counts) => [
  for (final definition in categoryDefinitions)
    _categoryFromCounts(definition, counts),
];

GameCategory _categoryFromCounts(
  CategoryDefinition definition,
  Map<String, int> counts,
) {
  final slots = [
    for (final points in definition.points)
      CategorySlot(
        key: '${definition.prefix}-$points',
        points: points,
        questionCount: counts['${definition.prefix}-$points'] ?? 0,
      ),
  ];
  return GameCategory(
    id: definition.id,
    label: definition.label,
    icon: definition.icon,
    description: definition.description,
    color: definition.color,
    slots: slots,
    questionCount: slots.fold(0, (sum, slot) => sum + slot.questionCount),
  );
}
