// A whole match on a simulator or device, through the real app: main()'s
// bootstrap, the Swift plugin, and file storage in Application Support and
// Caches.
//
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/app_flow_test.dart -d <device>
//
// Screenshots go to $SCREENSHOT_DIR (default build/screenshots).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/native/native_bridge.dart';
import 'package:hoops_trivia/screens/board_screen.dart';
import 'package:hoops_trivia/screens/game_over_screen.dart';
import 'package:hoops_trivia/screens/home_screen.dart';
import 'package:integration_test/integration_test.dart';

import 'support/app_driver.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    // Draw every frame the app asks for, as on a real device, so animations
    // run their course between the test's own pumps.
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('a full match, saved, relaunched and resumed', (tester) async {
    final semantics = tester.ensureSemantics();
    final driver = AppDriver(tester, capture: binding.takeScreenshot);
    await resetStorage();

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

    // The Swift plugin is registered and answers each effect the game sends.
    // NativeBridge.send drops the replies, so ask the channel directly.
    for (final (method, argument) in [
      ('playSound', 'open'),
      ('haptic', 'select'),
      ('stopSounds', null),
    ]) {
      await expectLater(
        NativeBridge.methods.invokeMethod<void>(method, argument),
        completes,
        reason: '$method should reach the Swift plugin',
      );
    }
    await expectLater(
      NativeBridge.methods.invokeMethod<void>('haptic', 'no-such-haptic'),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'invalid-arguments',
        ),
      ),
    );
    semantics.dispose();
  });
}
