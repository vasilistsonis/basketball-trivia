/// The question bank: the bundled starter questions, plus an optional
/// Supabase bank that is fetched in the background and cached on the device.
///
/// Only the public Supabase URL and anonymous/publishable key belong in the
/// app. Missing configuration simply uses the bundled bank. Database writes
/// remain in server tooling; this client only issues read requests against
/// `questions`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'bundled_questions.dart';
import 'catalog.dart';
import 'game_storage.dart';
import 'models.dart';

const String questionCacheKey = 'hoops-trivia:questions:v1';
const int _cacheVersion = 1;
const int _maxCacheLength = 8000000;
const int _pageSize = 1000;
const int maxRemoteQuestions = 20000;
const Duration refreshInterval = Duration(minutes: 15);
const Duration retryInterval = Duration(seconds: 60);
const Duration defaultRequestTimeout = Duration(seconds: 8);

const String _columns =
    'id,category,slot_key,points,question,option_a,option_b,option_c,option_d,correct_index,image_url';

/// The validated public Supabase project: an https origin and a key that is
/// safe to ship.
typedef QuestionBankConfig = ({String url, String key});

/// Thrown when the remote bank cannot be read, or a slot has no question.
final class QuestionBankException implements Exception {
  const QuestionBankException(this.message);

  final String message;

  @override
  String toString() => 'QuestionBankException: $message';
}

/// Validate every field before remote or cached content reaches the game.
QuestionBankEntry? parseBankQuestion(Object? value) {
  if (value is! Map<String, Object?>) return null;
  final id = asSafeInteger(value['id']);
  final slotKey = value['slotKey'];
  if (id == null || id <= 0 || slotKey is! String) return null;
  final slot = findSlot(slotKey);
  final imageUrl = value['imageUrl'];
  final question = parseQuestion({
    'id': '$id',
    'category': value['category'],
    'points': value['points'],
    'question': value['question'],
    'options': value['options'],
    'correctIndex': value['correctIndex'],
    if (_isTruthy(imageUrl)) 'imageUrl': imageUrl,
  });
  if (slot == null ||
      question == null ||
      slot.category.id != value['category'] ||
      slot.points != value['points']) {
    return null;
  }
  return QuestionBankEntry(
    id: id,
    slotKey: slotKey,
    category: question.category,
    points: question.points,
    question: question.question,
    options: question.options,
    correctIndex: question.correctIndex,
    imageUrl: question.imageUrl,
  );
}

/// Validates a `questions` table row as PostgREST returns it.
QuestionBankEntry? parseQuestionRow(Object? value) {
  if (value is! Map<String, Object?>) return null;
  final imageUrl = value['image_url'];
  if (imageUrl != null && imageUrl != '' && !isImageUrl(imageUrl)) return null;
  return parseBankQuestion({
    'id': value['id'],
    'category': value['category'],
    'slotKey': value['slot_key'],
    'points': value['points'],
    'question': value['question'],
    'options': [
      value['option_a'],
      value['option_b'],
      value['option_c'],
      value['option_d'],
    ],
    'correctIndex': value['correct_index'],
    'imageUrl': imageUrl,
  });
}

/// The configuration to use, or null when it is missing or unsafe: the URL
/// must be https without credentials, and the key must not be a secret key
/// or a JWT for any role but `anon`.
QuestionBankConfig? publicConfig(String? url, String? key) {
  if (url == null ||
      url.isEmpty ||
      key == null ||
      key.isEmpty ||
      key.startsWith('sb_secret_')) {
    return null;
  }
  final parsed = parseHttpsUrl(url);
  if (parsed == null || parsed.userInfo.isNotEmpty) return null;
  final segments = key.split('.');
  if (segments.length == 3 && !_isAnonJwtPayload(segments[1])) return null;
  return (url: parsed.origin, key: key);
}

bool _isAnonJwtPayload(String segment) {
  try {
    // Decoded the way the browser's `atob` does: one character per byte.
    final payload = jsonDecode(
      latin1.decode(base64Url.decode(base64Url.normalize(segment))),
    );
    return payload is Map<String, Object?> && payload['role'] == 'anon';
  } on FormatException {
    return false;
  }
}

/// The board for the bundled bank plus [remote] questions.
///
/// Questions with an image only count when [withImages] is true, which the
/// client sets while the device is online and the image can be fetched.
List<GameCategory> bankCategories([
  List<QuestionBankEntry> remote = const [],
  bool withImages = false,
]) {
  final remoteCounts = <String, int>{};
  for (final question in remote) {
    if (withImages || !question.hasImage) {
      remoteCounts.update(
        question.slotKey,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
  }
  // A missing, empty, or image-only remote slot always retains its bundled
  // bank.
  return categoriesFromCounts({..._bundledCounts, ...remoteCounts});
}

final Map<String, int> _bundledCounts = {
  for (final slot in slotDefinitions)
    slot.key: bundledQuestions
        .where((question) => question.slotKey == slot.key)
        .length,
};

/// Requests explicit pages; PostgREST's default row cap must never truncate
/// the bank.
///
/// Completing [abortTrigger] aborts the request in flight.
Future<List<QuestionBankEntry>> fetchRemoteQuestions(
  QuestionBankConfig config,
  http.Client client, {
  Future<void>? abortTrigger,
}) async {
  final questions = <int, QuestionBankEntry>{};
  final endpoint = Uri.parse('${config.url}/rest/v1/questions');
  var offset = 0;
  var previousPage = '';
  while (offset < maxRemoteQuestions) {
    final uri = endpoint.replace(
      queryParameters: {
        'select': _columns,
        'order': 'id.asc',
        'limit': '$_pageSize',
        'offset': '$offset',
      },
    );
    final request =
        http.AbortableRequest('GET', uri, abortTrigger: abortTrigger)
          ..headers.addAll({
            'apikey': config.key,
            'Authorization': 'Bearer ${config.key}',
            'Prefer': 'count=exact',
            'Range-Unit': 'items',
            'Range': '$offset-${offset + _pageSize - 1}',
          });
    final response = await http.Response.fromStream(await client.send(request));
    if (response.statusCode == 416 && offset > 0) break;
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw QuestionBankException(
        'Question bank request failed (${response.statusCode})',
      );
    }
    // Like `fetch`'s `response.json()`: UTF-8 whatever the headers say.
    final rows = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (rows is! List<Object?> || rows.length > _pageSize) {
      throw const QuestionBankException('Invalid question bank response');
    }
    if (rows.isEmpty) break;
    final fingerprint = jsonEncode([rows.first, rows.last]);
    if (fingerprint == previousPage) {
      throw const QuestionBankException(
        'Question bank pagination did not advance',
      );
    }
    previousPage = fingerprint;
    for (final row in rows) {
      if (parseQuestionRow(row) case final question?) {
        questions[question.id] = question;
      }
    }
    offset += rows.length;
    final total = _contentRangeTotal(response.headers['content-range']);
    if (total != null && total > maxRemoteQuestions) {
      throw const QuestionBankException(
        'Question bank exceeds the offline cache limit',
      );
    }
    if (total != null && offset >= total) return questions.values.toList();
    // Without Content-Range, continue until an empty page. A server may
    // enforce a lower page cap than requested, so a short page alone is not
    // the end.
  }
  if (offset >= maxRemoteQuestions) {
    throw const QuestionBankException(
      'Question bank exceeds the offline cache limit',
    );
  }
  return questions.values.toList();
}

/// The total after the slash of a `Content-Range: 0-999/1205` header.
num? _contentRangeTotal(String? header) {
  final total = header?.split('/').elementAtOrNull(1);
  return total != null && RegExp(r'^\d+$').hasMatch(total)
      ? num.parse(total)
      : null;
}

/// JavaScript truthiness, for the optional image field the web app tested
/// with `value.imageUrl ? ... : ...`.
bool _isTruthy(Object? value) => switch (value) {
  null || false || '' => false,
  final num number => number != 0 && !number.isNaN,
  _ => true,
};

typedef _Cache = ({List<QuestionBankEntry> questions, num savedAt});

_Cache? _readCache(GameStorage? storage) {
  try {
    final raw = storage?.getItem(questionCacheKey);
    if (raw == null || raw.isEmpty || raw.length > _maxCacheLength) {
      return null;
    }
    final cache = jsonDecode(raw);
    if (cache
        case {
          'version': _cacheVersion,
          'savedAt': final num savedAt,
          'questions': final List<Object?> entries,
        }
        when savedAt.isFinite && entries.length <= maxRemoteQuestions) {
      final unique = <int, QuestionBankEntry>{};
      for (final entry in entries) {
        if (parseBankQuestion(entry) case final question?) {
          unique[question.id] = question;
        }
      }
      return unique.isEmpty
          ? null
          : (questions: unique.values.toList(), savedAt: savedAt);
    }
    return null;
  } on Exception {
    return null;
  }
}

/// Serves questions from the cached remote bank or the bundled bank, and
/// refreshes the remote bank in the background.
///
/// [storage] holds only that cache; the app gives the client a store of its
/// own, in Library/Caches, which iOS may clear at any time
/// ([openAppStorage]). A missing or unreadable cache is a cold start: the
/// bundled bank until the next refresh.
///
/// [clock], [random], [httpClient], [isOnline] and [requestTimeout] are
/// injectable for tests.
class QuestionBankClient {
  QuestionBankClient({
    String? url,
    String? key,
    GameStorage? storage,
    this._httpClient,
    DateTime Function()? clock,
    Random? random,
    this._isOnline,
    this._requestTimeout = defaultRequestTimeout,
  }) : _config = publicConfig(url, key),
       _storage = storage,
       _clock = clock ?? DateTime.now,
       _random = random ?? Random() {
    final cache = _readCache(storage);
    if (cache != null) {
      _remoteQuestions = cache.questions;
      _nextRefreshAt =
          min(cache.savedAt, _now()) + refreshInterval.inMilliseconds;
    }
  }

  /// A client configured at build time with `SUPABASE_URL` and
  /// `SUPABASE_ANON_KEY` (`--dart-define-from-file=config/public.json`).
  /// Without them the app plays from the bundled bank.
  factory QuestionBankClient.fromEnvironment({
    GameStorage? storage,
    http.Client? httpClient,
    bool Function()? isOnline,
  }) => QuestionBankClient(
    url: const String.fromEnvironment('SUPABASE_URL'),
    key: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    storage: storage,
    httpClient: httpClient,
    isOnline: isOnline,
  );

  final QuestionBankConfig? _config;
  final GameStorage? _storage;
  http.Client? _httpClient;
  final DateTime Function() _clock;
  final Random _random;
  final bool Function()? _isOnline;
  final Duration _requestTimeout;

  List<QuestionBankEntry> _remoteQuestions = const [];

  /// Milliseconds since the epoch; 0 means "refresh now".
  num _nextRefreshAt = 0;
  Future<List<GameCategory>>? _refreshing;

  int _now() => _clock().millisecondsSinceEpoch;

  /// Synchronous, validated content makes the first launch playable offline.
  List<GameCategory> getCategories() =>
      bankCategories(_remoteQuestions, _canLoadImages);

  /// Pictured questions are only offered while the device is online, so a
  /// failed image request cannot leave an unanswerable question.
  bool get _canLoadImages => _isOnline?.call() ?? true;

  /// Refreshes all pages in the background while keeping the current bank
  /// usable. Concurrent calls share one request; failures keep the previous
  /// bank and retry after [retryInterval].
  Future<List<GameCategory>> refreshCategories() {
    if (_refreshing case final pending?) return pending;
    final config = _config;
    if (config == null ||
        _now() < _nextRefreshAt ||
        _isOnline?.call() == false) {
      return Future.value(getCategories());
    }
    _nextRefreshAt = _now() + retryInterval.inMilliseconds;
    return _refreshing = _refresh(config);
  }

  Future<List<GameCategory>> _refresh(QuestionBankConfig config) async {
    final abort = Completer<void>();
    try {
      final questions =
          await fetchRemoteQuestions(
            config,
            _httpClient ??= http.Client(),
            abortTrigger: abort.future,
          ).timeout(
            _requestTimeout,
            onTimeout: () {
              abort.complete();
              throw TimeoutException(
                'Question bank request timed out',
                _requestTimeout,
              );
            },
          );
      if (questions.isNotEmpty) {
        _remoteQuestions = questions;
        _nextRefreshAt = _now() + refreshInterval.inMilliseconds;
        _writeCache(questions);
      }
    } on Exception {
      // The bundled bank and any previous cache stay available after failure.
    } finally {
      _refreshing = null;
    }
    return getCategories();
  }

  void _writeCache(List<QuestionBankEntry> questions) {
    try {
      _storage?.setItem(
        questionCacheKey,
        jsonEncode({
          'version': _cacheVersion,
          'savedAt': _now(),
          'questions': [for (final question in questions) question.toJson()],
        }),
      );
    } on Exception {
      // A full or unavailable cache must not interrupt a playable match.
    }
  }

  /// Returns immediately from cached or bundled content and schedules a
  /// refresh. Unseen questions come first (cached, then bundled); a slot
  /// whose questions were all seen stays playable.
  Future<QuestionBankEntry> getQuestion(
    String slotKey, [
    List<int> excludeIds = const [],
  ]) async {
    if (findSlot(slotKey) == null) {
      throw const QuestionBankException('This question slot is not available');
    }
    unawaited(refreshCategories());
    // Image files are not cached with the bank, so pictured questions are
    // only eligible online. A failed image request must never leave an
    // unanswerable question while offline.
    final withImages = _canLoadImages;
    final cached = [
      for (final question in _remoteQuestions)
        if (question.slotKey == slotKey && (withImages || !question.hasImage))
          question,
    ];
    final bundled = [
      for (final question in bundledQuestions)
        if (question.slotKey == slotKey) question,
    ];
    final excluded = excludeIds.toSet();
    final unseenCached = [
      for (final question in cached)
        if (!excluded.contains(question.id)) question,
    ];
    final unseenBundled = [
      for (final question in bundled)
        if (!excluded.contains(question.id)) question,
    ];
    final candidates = unseenCached.isNotEmpty
        ? unseenCached
        : unseenBundled.isNotEmpty
        ? unseenBundled
        : cached.isNotEmpty
        ? cached
        : bundled;
    if (candidates.isEmpty) {
      throw const QuestionBankException('This question slot is not available');
    }
    return candidates[_random.nextInt(candidates.length)];
  }
}
