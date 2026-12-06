/// Drives Hoops Trivia through the real app, the way a player would, for the
/// tests in integration_test/.
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/main.dart' as app;
import 'package:hoops_trivia/screens/home_screen.dart';
import 'package:hoops_trivia/screens/question_sheet.dart';
import 'package:path_provider/path_provider.dart';

/// Labels, buttons and headings are drawn in capitals, like the legacy
/// `text-transform: uppercase`; VoiceOver still reads them as written.
Finder caps(String text) => find.text(text.toUpperCase());

/// The screenshots of one question: after choosing an answer, and after the
/// reveal. Null skips it.
typedef Shots = ({String? selected, String? revealed});

/// A tile on the board: its category and the points it is worth.
typedef Tile = ({CategoryId category, int points});

/// Pumps frames in real time while it waits for the app.
///
/// The board animates forever (the turn dot pulses), so nothing here waits
/// for the app to settle; it waits for what it expects to see instead.
final class AppDriver {
  AppDriver(this.tester, {required this.capture});

  final WidgetTester tester;

  /// Saves a picture of the screen as it is now, under the given name.
  final Future<void> Function(String name) capture;

  static const Duration _frame = Duration(milliseconds: 50);
  static const Duration _timeout = Duration(seconds: 15);

  GameController get controller =>
      GameScope.read(tester.element(find.byType(Navigator).first));

  List<int> get scores => [
    for (final team in controller.state.teams) team.score,
  ];

  Future<void> launch() async {
    await app.main();
    await waitFor(find.byType(HomeScreen));
    // The entrance animations.
    await idle(const Duration(milliseconds: 1500));
  }

  /// Takes the app off the screen, which disposes its controller, and starts
  /// it again from main().
  Future<void> relaunch() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await idle(const Duration(milliseconds: 300));
    await launch();
  }

  Future<void> idle([Duration duration = const Duration(milliseconds: 600)]) =>
      tester.pump(duration);

  Future<void> waitUntil(
    bool Function() condition, {
    Duration timeout = _timeout,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('Timed out after $timeout waiting for the app.');
      }
      await tester.pump(_frame);
    }
  }

  Future<void> waitFor(Finder finder) =>
      waitUntil(() => finder.evaluate().isNotEmpty);

  Future<void> waitGone(Finder finder) =>
      waitUntil(() => finder.evaluate().isEmpty);

  Future<void> tap(Finder finder) async {
    await waitFor(finder);
    await tester.ensureVisible(finder.first);
    await idle(const Duration(milliseconds: 150));
    await tester.tap(finder.first);
    await idle(const Duration(milliseconds: 150));
  }

  /// Focuses [field] with a tap, which brings up the software keyboard, then
  /// types into it.
  Future<void> typeInto(Finder field, String text) async {
    await tap(field);
    await tester.enterText(field, text);
    // The keyboard slides up.
    await idle(const Duration(milliseconds: 900));
    expect(find.text(text), findsOneWidget);
  }

  Future<void> screenshot(String name) async {
    await tester.pump();
    await capture(name);
  }

  /// Opens [tile], or the first open tile in board order, and answers it,
  /// rightly or wrongly, after using [powerUp] if given. Adds the points to
  /// [score].
  Future<void> play(
    List<int> score, {
    required bool correct,
    String? powerUp,
    Tile? tile,
    Shots shots = (selected: null, revealed: null),
  }) async {
    final before = controller.state;
    final team = before.currentTeamIndex;
    final open = [
      for (final category in before.categories)
        for (final slot in category.slots)
          if (!before.answeredSlots.containsKey(slot.key) &&
              (tile == null ||
                  (category.id == tile.category && slot.points == tile.points)))
            (category, slot),
    ];
    if (open.isEmpty) fail('No open tile on the board for ${tile ?? 'play'}.');
    final (category, slot) = open.first;
    final points = slot.points == 1 ? 'point' : 'points';
    await tap(
      find.bySemanticsLabel('${category.label}, ${slot.points} $points'),
    );
    await waitUntil(
      () =>
          controller.state.phase == GamePhase.question &&
          caps('Select an Answer').evaluate().isNotEmpty,
    );
    // The options slide in.
    await idle(const Duration(milliseconds: 700));
    final question = switch (controller.state.currentQuestion) {
      final question? => question,
      null => fail('No question is open.'),
    };

    if (powerUp != null) {
      await tap(caps(powerUp));
      await waitUntil(
        () => switch (powerUp) {
          'Double Up' => controller.state.activeDouble,
          _ => controller.state.fiftyFiftyEliminated.isNotEmpty,
        },
      );
      await idle();
    }
    final eliminated = controller.state.fiftyFiftyEliminated;
    final answer = correct
        ? question.correctIndex
        : [
            for (var index = 0; index < question.options.length; index++)
              if (index != question.correctIndex && !eliminated.contains(index))
                index,
          ].first;

    // Look only inside the sheet: an option such as "3" also matches a
    // points tile on the board behind it.
    await tap(
      find.descendant(
        of: find.byType(QuestionSheet),
        matching: find.text(question.options[answer]),
      ),
    );
    final letter = String.fromCharCode(0x41 + answer);
    await waitFor(caps('Lock In $letter'));
    await idle(const Duration(milliseconds: 400));
    if (shots.selected case final name?) await screenshot(name);

    await tap(caps('Lock In $letter'));
    await waitFor(caps(correct ? 'Bucket!' : 'Wrong call.'));
    await idle(const Duration(milliseconds: 500));
    if (shots.revealed case final name?) await screenshot(name);

    final worth = switch (powerUp) {
      'Double Up' => slot.points * 2,
      'Fifty Fifty' => (slot.points / 2).ceil(),
      _ => slot.points,
    };
    if (correct) score[team] += worth;
    expect(scores, score);

    final last = controller.state.answeredSlots.length == before.totalSlots;
    await tap(
      last ? caps('See the Final Score') : find.textContaining('NEXT UP'),
    );
    if (last) return;
    // The sheet slides away before the turn passes.
    await waitUntil(() => controller.state.phase == GamePhase.playing);
    expect(controller.state.currentTeamIndex, 1 - team);
    await idle(const Duration(milliseconds: 400));
  }
}

/// Deletes everything the app stores, so every run starts from a fresh
/// install: the saved match and the mute setting in Application Support,
/// and the question cache in Caches (lib/main.dart).
Future<void> resetStorage() async {
  final directory = await getApplicationSupportDirectory();
  if (directory.existsSync()) {
    for (final entry in directory.listSync()) {
      if (entry is File && entry.path.contains('.json')) entry.deleteSync();
    }
  }
  // Caches is shared with the system and the engine: only the bank's file.
  FileGameStorage(await getApplicationCacheDirectory())
      .removeItem(questionCacheKey);
}
