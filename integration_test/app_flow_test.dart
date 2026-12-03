// A whole match on a simulator or device, through the real app: main()'s
// bootstrap, the Swift plugin, and file storage in Application Support.
//
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/app_flow_test.dart -d <device>
//
// Screenshots go to $SCREENSHOT_DIR (default build/screenshots).
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/main.dart' as app;
import 'package:hoops_trivia/screens/board_screen.dart';
import 'package:hoops_trivia/screens/game_over_screen.dart';
import 'package:hoops_trivia/screens/home_screen.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    // Draw every frame the app asks for, as on a real device, so animations
    // run their course between the test's own pumps.
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('a full match, saved, relaunched and resumed', (tester) async {
    final semantics = tester.ensureSemantics();
    final driver = _Driver(tester, binding);
    await _resetStorage();

    // Home.
    await driver.launch();
    expect(caps('Start Game'), findsOneWidget);
    expect(caps('Resume'), findsNothing);
    await driver.screenshot('01-home');

    // Team setup, with the keyboard up.
    await driver.tap(caps('Start Game'));
    await driver.waitFor(caps('Tip Off · 14 Questions'));
    final fields = find.byType(EditableText);
    expect(fields, findsNWidgets(2));
    await driver.typeInto(fields.at(0), 'Splash Bros');
    await driver.typeInto(fields.at(1), 'Dime Squad');
    expect(
      MediaQuery.viewInsetsOf(tester.element(fields.at(1))).bottom,
      greaterThan(0),
      reason: 'the software keyboard should be up',
    );
    await driver.screenshot('02-setup');
    // A tap outside the fields puts the keyboard away.
    await driver.tap(caps('Captain · Pick a name').first);
    await driver.waitUntil(
      () => MediaQuery.viewInsetsOf(tester.element(fields.at(1))).bottom == 0,
    );
    // The same screen as the App Store's setup shot, for comparison.
    await driver.idle();
    await driver.screenshot('02-setup-named');
    await driver.tap(caps('Tip Off · 14 Questions'));

    // The board.
    await driver.waitFor(find.byType(BoardScreen));
    var match = driver.controller.state;
    expect(match.phase, GamePhase.playing);
    expect(match.teams.map((team) => team.name), ['Splash Bros', 'Dime Squad']);
    expect(match.totalSlots, 14);
    // The cross-fade and the rows' entrance.
    await driver.idle(const Duration(milliseconds: 1200));
    await driver.screenshot('03-board');

    final score = [0, 0];
    // Q1, Splash Bros: Double Up, the right answer.
    await driver.play(
      score,
      correct: true,
      powerUp: 'Double Up',
      shots: (
        selected: '04-question-selected',
        revealed: '05-revealed-correct',
      ),
    );
    // Q2, Dime Squad: Fifty Fifty, a wrong answer.
    await driver.play(
      score,
      correct: false,
      powerUp: 'Fifty Fifty',
      shots: (selected: null, revealed: '06-revealed-wrong'),
    );
    // Q3, Splash Bros: Fifty Fifty, right. Q4, Dime Squad: Double Up, wrong.
    await driver.play(score, correct: true, powerUp: 'Fifty Fifty');
    await driver.play(score, correct: false, powerUp: 'Double Up');
    for (var question = 5; question <= 6; question++) {
      await driver.play(score, correct: question.isOdd);
    }
    expect(driver.scores, score);

    // Pause, read the rules, then save and exit.
    await driver.tap(caps('Pause'));
    await driver.waitFor(caps('Keep Playing'));
    await driver.idle(); // The sheet slides up.
    await driver.screenshot('07-pause');
    await driver.tap(caps('How to Play'));
    await driver.waitFor(caps('Got it. Let’s play.'));
    await driver.idle();
    await driver.screenshot('08-how-to-play');
    await driver.tap(caps('Got it. Let’s play.'));
    await driver.waitGone(caps('Got it. Let’s play.'));
    await driver.tap(caps('Pause'));
    await driver.waitFor(caps('Save & Exit'));
    await driver.tap(caps('Save & Exit'));
    await driver.waitFor(find.byType(HomeScreen));
    expect(caps('Still on the clock'), findsOneWidget);
    expect(caps('6/14 played'), findsOneWidget);

    // Quit and relaunch: the new controller reads the match from disk.
    await driver.relaunch();
    expect(caps('Still on the clock'), findsOneWidget);
    expect(find.text('${score[0]} : ${score[1]}'), findsOneWidget);
    await driver.tap(caps('Resume'));
    await driver.waitFor(find.byType(BoardScreen));
    match = driver.controller.state;
    expect(match.phase, GamePhase.playing);
    expect(match.answeredSlots, hasLength(6));
    expect(driver.scores, score);
    expect(find.text('Q 7 / 14'), findsOneWidget);

    // The rest of the match.
    for (var question = 7; question <= 14; question++) {
      await driver.play(score, correct: question % 3 != 0);
    }

    // Results.
    await driver.waitFor(find.byType(GameOverScreen));
    expect(driver.controller.state.phase, GamePhase.gameOver);
    expect(driver.scores, score);
    expect(caps('Final · 14/14'), findsOneWidget);
    expect(
      caps(switch (score) {
        [final a, final b] when a > b => 'Splash Bros\nTake It.',
        [final a, final b] when b > a => 'Dime Squad\nTake It.',
        _ => 'It\'s a\nTie!',
      }),
      findsOneWidget,
    );
    // Wait for the actions to rise in before the shot.
    await driver.waitFor(caps('Back to Home'));
    await driver.idle(const Duration(milliseconds: 1600));
    await driver.screenshot('09-results');

    await driver.tap(caps('Back to Home'));
    await driver.waitFor(find.byType(HomeScreen));
    expect(caps('Your last game'), findsOneWidget);
    expect(caps('Results'), findsOneWidget);
    semantics.dispose();
  });
}

/// Labels, buttons and headings are drawn in capitals, like the legacy
/// `text-transform: uppercase`; VoiceOver still reads them as written.
Finder caps(String text) => find.text(text.toUpperCase());

/// The screenshots of one question: after choosing an answer, and after the
/// reveal. Null skips it.
typedef _Shots = ({String? selected, String? revealed});

/// Drives the app the way a player would, pumping frames in real time.
///
/// The board animates forever (the turn dot pulses), so nothing here waits
/// for the app to settle; it waits for what it expects to see instead.
final class _Driver {
  _Driver(this.tester, this.binding);

  final WidgetTester tester;
  final IntegrationTestWidgetsFlutterBinding binding;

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

  Future<void> waitUntil(bool Function() condition) async {
    final deadline = DateTime.now().add(_timeout);
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('Timed out after $_timeout waiting for the app.');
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
    await binding.takeScreenshot(name);
  }

  /// Opens the next open tile in board order and answers it, rightly or
  /// wrongly, after using [powerUp] if given. Adds the points to [score].
  Future<void> play(
    List<int> score, {
    required bool correct,
    String? powerUp,
    _Shots shots = (selected: null, revealed: null),
  }) async {
    final before = controller.state;
    final team = before.currentTeamIndex;
    final (category, slot) = [
      for (final category in before.categories)
        for (final slot in category.slots)
          if (!before.answeredSlots.containsKey(slot.key)) (category, slot),
    ].first;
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

    await tap(find.text(question.options[answer]));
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
/// install: the saved match, the question cache and the mute setting.
Future<void> _resetStorage() async {
  final directory = await getApplicationSupportDirectory();
  if (!directory.existsSync()) return;
  for (final entry in directory.listSync()) {
    if (entry is File && entry.path.contains('.json')) entry.deleteSync();
  }
}
