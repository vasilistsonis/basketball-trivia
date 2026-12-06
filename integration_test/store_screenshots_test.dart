// The App Store screenshots, taken from the real app on a simulator: the
// match the iPhone set in appstore/screenshots/ shows, played again, with
// the same six screens. test_driver/store_screenshots.dart takes the
// pictures, status bar included, as sRGB JPEGs.
//
//   SIMULATOR_UDID=<id> SCREENSHOT_DIR=appstore/screenshots/ipad \
//   flutter drive --driver=test_driver/store_screenshots.dart \
//     --target=integration_test/store_screenshots_test.dart -d <id> \
//     --dart-define-from-file=config/public.json
//
// With config/public.json and a connection, Home counts the online bank, as
// the store copy does ("350+ questions"). Without them it counts the 56
// built-in questions.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/screens/board_screen.dart';
import 'package:hoops_trivia/screens/game_over_screen.dart';
import 'package:integration_test/integration_test.dart';

import 'support/app_driver.dart';
import 'support/store_handshake.dart';

/// One turn of the match: the tile, the answer and any power-up.
typedef _Turn = ({Tile tile, bool correct, String? powerUp});

_Turn _turn(
  CategoryId category,
  int points, {
  required bool correct,
  String? powerUp,
}) => (
  tile: (category: category, points: points),
  correct: correct,
  powerUp: powerUp,
);

/// Dime Squad against Bucket Getters, Dime Squad first. After six turns the
/// board reads 5 : 1 (03-board).
final _firstSix = [
  _turn(CategoryId.geography, 1, correct: true),
  _turn(CategoryId.geography, 2, correct: false),
  _turn(CategoryId.history, 2, correct: true),
  _turn(CategoryId.history, 1, correct: false),
  _turn(CategoryId.guessWhosMissing, 2, correct: true),
  _turn(CategoryId.guessThePlayer, 1, correct: true),
];

/// The seventh, in 04-question and 05-bucket: Dime Squad doubles up on a
/// 3-point History question and gets it right, 11 : 1.
final _seventh = _turn(
  CategoryId.history,
  3,
  correct: true,
  powerUp: 'Double Up',
);

/// The rest, to the final in 06-results: Dime Squad 13 (6 of 7), Bucket
/// Getters 6 (3 of 7).
final _lastSeven = [
  _turn(CategoryId.geography, 3, correct: true),
  _turn(CategoryId.logo, 1, correct: true),
  _turn(CategoryId.guessThePlayer, 2, correct: true),
  _turn(CategoryId.guessWhosMissing, 1, correct: true),
  _turn(CategoryId.guessWhosMissing, 3, correct: false),
  _turn(CategoryId.logo, 2, correct: false),
  _turn(CategoryId.guessThePlayer, 3, correct: false),
];

/// Whether the app was built with the online bank's address.
const bool _online = String.fromEnvironment('SUPABASE_URL') != '';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Draw every frame the app asks for, as on a real device.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('the App Store screenshots', (tester) async {
    final semantics = tester.ensureSemantics();
    final camera = _HostCamera(tester);
    final driver = AppDriver(tester, capture: camera.shoot);
    await resetStorage();

    // 01: Home, with the whole bank counted.
    await driver.launch();
    if (_online) {
      final builtIn = _questionCount(bankCategories());
      await driver.waitUntil(
        () => _questionCount(driver.controller.state.categories) > builtIn,
        timeout: const Duration(seconds: 30),
      );
      await driver.idle();
    }
    await driver.screenshot('01-home');

    // 02: Team setup, named, in orange and court green, keyboard away.
    await driver.tap(caps('Start Game'));
    await driver.waitFor(caps('Tip Off · 14 Questions'));
    final fields = find.byType(EditableText);
    await driver.typeInto(fields.at(0), 'Dime Squad');
    await driver.typeInto(fields.at(1), 'Bucket Getters');
    await driver.tap(find.bySemanticsLabel('Team 2 colour: Court Green'));
    await driver.tap(caps('Captain · Pick a name').first);
    await driver.waitUntil(
      () => MediaQuery.viewInsetsOf(tester.element(fields.at(1))).bottom == 0,
    );
    await driver.idle();
    await driver.screenshot('02-setup');
    await driver.tap(caps('Tip Off · 14 Questions'));

    // 03: The board before the seventh question.
    await driver.waitFor(find.byType(BoardScreen));
    final score = [0, 0];
    for (final turn in _firstSix) {
      await driver.play(
        score,
        tile: turn.tile,
        correct: turn.correct,
        powerUp: turn.powerUp,
      );
    }
    expect(score, [5, 1]);
    expect(find.text('Q 7 / 14'), findsOneWidget);
    await driver.idle(const Duration(milliseconds: 1200));
    await driver.screenshot('03-board');

    // 04 and 05: Double Up, the right answer chosen, then the bucket.
    await driver.play(
      score,
      tile: _seventh.tile,
      correct: _seventh.correct,
      powerUp: _seventh.powerUp,
      shots: (selected: '04-question', revealed: '05-bucket'),
    );

    // 06: The final.
    for (final turn in _lastSeven) {
      await driver.play(
        score,
        tile: turn.tile,
        correct: turn.correct,
        powerUp: turn.powerUp,
      );
    }
    await driver.waitFor(find.byType(GameOverScreen));
    expect(driver.scores, [13, 6]);
    expect(caps('Dime Squad\nTake It.'), findsOneWidget);
    await driver.waitFor(caps('Back to Home'));
    await driver.idle(const Duration(milliseconds: 1600));
    await driver.screenshot('06-results');
    semantics.dispose();
  });
}

int _questionCount(List<GameCategory> categories) =>
    categories.fold(0, (total, category) => total + category.questionCount);

/// Asks test_driver/store_screenshots.dart for each picture (see
/// support/store_handshake.dart) and keeps drawing frames until it is taken.
final class _HostCamera {
  _HostCamera(this.tester) {
    if (_requests.existsSync()) _requests.deleteSync(recursive: true);
    _requests.createSync(recursive: true);
  }

  final WidgetTester tester;
  final Directory _requests = Directory(
    '${Directory.systemTemp.path}/$storeShotFolder',
  );

  static const Duration _timeout = Duration(seconds: 30);

  Future<void> shoot(String name) async {
    final done = File('${_requests.path}/$name$storeShotDone');
    File('${_requests.path}/$name$storeShotReady').writeAsStringSync(name);
    final deadline = DateTime.now().add(_timeout);
    while (!done.existsSync()) {
      if (DateTime.now().isAfter(deadline)) {
        fail(
          'No picture of $name after $_timeout. Run this test with '
          '--driver=test_driver/store_screenshots.dart and SIMULATOR_UDID set.',
        );
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
    done.deleteSync();
  }
}
