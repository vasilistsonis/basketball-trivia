/// Replaces the Supabase `questions` table with the seed bank.
///
///     dart run tool/seed.dart            seed an empty table
///     dart run tool/seed.dart --force    DELETE every row, then INSERT
///     dart run tool/seed.dart --dry-run  validate and count; no network
///
/// Without --force the tool refuses to run when `questions` already has rows,
/// or when it cannot count them: the live bank is larger than the seed.
///
/// Reads SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY from the environment or
/// from the project's .env (real environment variables win). This is a local
/// tool only: the service-role key bypasses row-level security, so it must
/// never be passed to `flutter build` or shipped with the app.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'seed_questions.dart';

/// A board slot: the category it asks and the points a correct answer earns.
typedef Slot = ({String key, String category, int points});

/// The board's fourteen slots in board order, as in the app's catalog. Every
/// category runs from 1 to 3 points except Logo, which stops at 2.
final List<Slot> boardSlots = [
  for (final (category, prefix, maxPoints) in const [
    ('geography', 'geography', 3),
    ('history', 'history', 3),
    ('logo', 'logo', 2),
    ('guess-whos-missing', 'missing', 3),
    ('guess-the-player', 'player', 3),
  ])
    for (var points = 1; points <= maxPoints; points++)
      (key: '$prefix-$points', category: category, points: points),
];

/// Every reason [questions] cannot be seeded; empty when all of them can.
///
/// Applies the app's own row check, since the app silently drops a row whose
/// slot, category or points disagree or whose options are blank or repeated,
/// plus the table's unique constraint on the question text.
List<String> validateQuestions(Iterable<SeedQuestion> questions) {
  final slots = {for (final slot in boardSlots) slot.key: slot};
  final texts = <String>{};
  final problems = <String>[];
  for (final (index, question) in questions.indexed) {
    final label = 'Question ${index + 1} (${question.slotKey})';
    for (final problem in _rowProblems(question, slots[question.slotKey])) {
      problems.add('$label: $problem');
    }
    if (!texts.add(question.question)) {
      problems.add('$label: repeats the text of an earlier question');
    }
  }
  return problems;
}

Iterable<String> _rowProblems(SeedQuestion question, Slot? slot) sync* {
  if (slot == null) {
    yield 'unknown slot key';
  } else if (slot.category != question.category ||
      slot.points != question.points) {
    yield 'the slot holds ${slot.category} questions worth ${slot.points}, '
        'not ${question.category} worth ${question.points}';
  }
  if (!_isText(question.question, maxLength: 4000)) {
    yield 'the question is blank or longer than 4000 characters';
  }
  final (a, b, c, d) = question.options;
  final options = [a, b, c, d];
  if (!options.every((option) => _isText(option, maxLength: 500))) {
    yield 'an option is blank or longer than 500 characters';
  }
  final distinct = {for (final option in options) option.trim().toLowerCase()};
  if (distinct.length != options.length) {
    yield 'two options are the same';
  }
  if (question.correctIndex case < 0 || > 3) {
    yield 'correct_index must be 0 to 3';
  }
}

bool _isText(String value, {required int maxLength}) =>
    value.trim().isNotEmpty && value.length <= maxLength;

/// How many questions each slot holds, in board order. A slot with none keeps
/// using the app's bundled questions.
Map<String, int> slotCounts(Iterable<SeedQuestion> questions) {
  final counts = {for (final slot in boardSlots) slot.key: 0};
  for (final question in questions) {
    counts.update(question.slotKey, (count) => count + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// Parses `.env` contents: one `KEY=value` per line, where blank lines and
/// `#` comment lines are skipped, a value may be wrapped in single or double
/// quotes, and an unquoted value ends at a ` #` comment.
Map<String, String> parseEnv(String contents) {
  final values = <String, String>{};
  for (final rawLine in const LineSplitter().convert(contents)) {
    final line = rawLine.trim();
    final separator = line.indexOf('=');
    if (line.startsWith('#') || separator < 1) continue;
    values[line.substring(0, separator).trim()] = _envValue(
      line.substring(separator + 1).trim(),
    );
  }
  return values;
}

String _envValue(String raw) {
  if (raw.startsWith('"') || raw.startsWith("'")) {
    final end = raw.indexOf(raw[0], 1);
    if (end > 0) return raw.substring(1, end);
  }
  final comment = raw.indexOf(RegExp(r'\s#'));
  return comment == -1 ? raw : raw.substring(0, comment).trimRight();
}

/// The project the seed writes to: its URL, without a trailing slash, and the
/// service-role key.
typedef SeedTarget = ({String url, String serviceKey});

/// Resolves the target from [environment], falling back to [dotenv] for any
/// variable that is unset or empty.
///
/// Throws a [SeedException] when the URL is missing or invalid, or when no
/// service-role key is set: a public key cannot write, and seeding with one
/// would only fail after the checks.
SeedTarget resolveTarget({
  required Map<String, String> environment,
  required Map<String, String> dotenv,
}) {
  String setting(String name) => switch (environment[name]) {
    final value? when value.isNotEmpty => value,
    _ => dotenv[name] ?? '',
  };

  final key = setting('SUPABASE_SERVICE_ROLE_KEY');
  if (key.isEmpty) {
    throw const SeedException(
      'Missing SUPABASE_SERVICE_ROLE_KEY. Add it to your local .env file.',
    );
  }
  if (!_isServiceRoleKey(key)) {
    throw const SeedException(
      'SUPABASE_SERVICE_ROLE_KEY is not a service-role key '
      '(sb_secret_… or a JWT whose role is service_role).',
    );
  }
  final url = setting('SUPABASE_URL');
  final uri = Uri.tryParse(url);
  if (url.isEmpty || uri == null || uri.host.isEmpty) {
    throw const SeedException(
      'Missing SUPABASE_URL. Add it to your local .env file.',
    );
  }
  // The service key bypasses row-level security, so it only travels in clear
  // text to the Supabase CLI's local stack.
  final local = const {'localhost', '127.0.0.1', '::1'}.contains(uri.host);
  if (!uri.isScheme('https') && !(local && uri.isScheme('http'))) {
    throw const SeedException('SUPABASE_URL must be an https:// URL.');
  }
  return (url: url.replaceFirst(RegExp(r'/$'), ''), serviceKey: key);
}

/// Supabase issues `sb_secret_…` keys, or legacy JWTs that name their role.
bool _isServiceRoleKey(String key) {
  if (key.startsWith('sb_secret_')) return true;
  final parts = key.split('.');
  if (parts.length != 3) return false;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return payload is Map && payload['role'] == 'service_role';
  } on FormatException {
    return false;
  }
}

/// Replaces every row of `questions` with [questions] using the same two
/// PostgREST calls as the legacy server: DELETE all rows, then one bulk
/// INSERT.
///
/// Unless [force] is set, the rows are counted first and nothing is changed
/// when there are any, or when the count cannot be read.
///
/// The pair is not atomic: if the INSERT fails the table stays empty until
/// the next run, and the app keeps playing from its bundled bank and its
/// cached copy.
Future<void> replaceQuestions(
  http.Client client,
  SeedTarget target,
  List<SeedQuestion> questions, {
  bool force = false,
}) async {
  final headers = {
    'apikey': target.serviceKey,
    'Authorization': 'Bearer ${target.serviceKey}',
    'Content-Type': 'application/json',
  };
  Uri rest(String path) => Uri.parse('${target.url}/rest/v1/$path');

  if (!force) {
    final existing = await _countRows(
      client.get(
        rest('questions?select=id&limit=1'),
        headers: {...headers, 'Prefer': 'count=exact'},
      ),
    );
    if (existing > 0) {
      throw SeedException(
        'The questions table already holds $existing rows. Seeding would '
        'delete all of them and insert ${questions.length}. Nothing was '
        'changed. Pass --force to replace them anyway.',
      );
    }
  }
  await _expectSuccess(
    client.delete(rest('questions?id=not.is.null'), headers: headers),
  );
  await _expectSuccess(
    client.post(
      rest('questions'),
      headers: {...headers, 'Prefer': 'return=minimal'},
      // Bytes, so package:http sends the Content-Type above unchanged.
      body: utf8.encode(jsonEncode([for (final q in questions) q.toRow()])),
    ),
  );
}

Future<http.Response> _expectSuccess(Future<http.Response> request) async {
  final response = await request;
  if (response.statusCode case < 200 || >= 300) {
    throw SeedException(
      'Supabase request failed (${response.statusCode}): ${response.body}',
    );
  }
  return response;
}

/// The total of a `Content-Range: 0-0/908` (or `*/0`) header.
Future<int> _countRows(Future<http.Response> request) async {
  final response = await _expectSuccess(request);
  final total = response.headers['content-range']?.split('/').last;
  final count = int.tryParse(total ?? '');
  if (count == null || count < 0) {
    throw const SeedException(
      'Could not count the rows in questions, so nothing was changed.',
    );
  }
  return count;
}

/// A seeding failure, with a message meant for the terminal.
final class SeedException implements Exception {
  const SeedException(this.message);

  final String message;

  @override
  String toString() => message;
}

Future<void> main(List<String> arguments) async {
  final known = switch (arguments) {
    [] || ['--dry-run'] || ['--force'] => true,
    _ => false,
  };
  if (!known) {
    stderr.writeln('Usage: dart run tool/seed.dart [--dry-run | --force]');
    exitCode = 64;
    return;
  }
  final dryRun = arguments.contains('--dry-run');

  final problems = validateQuestions(seedQuestions);
  if (problems.isNotEmpty) {
    stderr
      ..writeln('Nothing was sent; fix these questions first:')
      ..writeAll(problems.map((problem) => '  $problem\n'));
    exitCode = 1;
    return;
  }

  if (dryRun) {
    stdout.writeln(
      'Dry run: ${seedQuestions.length} questions are valid; nothing was sent.',
    );
  } else {
    final client = http.Client();
    try {
      final target = resolveTarget(
        environment: Platform.environment,
        dotenv: _readDotenv(),
      );
      await replaceQuestions(
        client,
        target,
        seedQuestions,
        force: arguments.contains('--force'),
      );
    } on SeedException catch (error) {
      stderr.writeln(error.message);
      exitCode = 1;
      return;
    } on http.ClientException catch (error) {
      stderr.writeln('Could not reach Supabase: ${error.message}');
      exitCode = 1;
      return;
    } finally {
      client.close();
    }
    stdout.writeln('Seeded Supabase with ${seedQuestions.length} questions.');
  }

  stdout.writeln('\nQuestions per slot:');
  for (final MapEntry(key: slot, value: count) in slotCounts(
    seedQuestions,
  ).entries) {
    final note = count == 0 ? ' (the app uses its bundled questions)' : '';
    stdout.writeln('  $slot: $count$note');
  }
}

/// The project's .env sits beside tool/, wherever the command runs from.
Map<String, String> _readDotenv() {
  final file = File.fromUri(Platform.script.resolve('../.env'));
  return file.existsSync() ? parseEnv(file.readAsStringSync()) : const {};
}
