import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/bundled_questions.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/screens/board_screen.dart';
import 'package:hoops_trivia/screens/game_over_screen.dart';
import 'package:hoops_trivia/screens/scoreboard.dart';
import 'package:hoops_trivia/ui/ui.dart';

import '../game/helpers.dart';
import '../ui/harness.dart';

const _teams = [
  Team(name: 'The Aces', color: '#E85D1E', score: 0),
  Team(name: 'Court Kings', color: '#10523A', score: 0),
];

GameController _newController({
  GameStorage? storage,
  QuestionBankClient? bank,
}) {
  final controller = GameController(
    bank: bank ?? QuestionBankClient(random: FirstPickRandom()),
    storage: storage ?? MemoryGameStorage(),
    newGameId: () => 'match-1',
    random: FirstPickRandom(),
  );
  addTearDown(controller.dispose);
  return controller
    ..dispatch(const StartSetup())
    ..dispatch(const SetTeams(_teams))
    ..dispatch(const StartGame());
}

/// Plays [slotKey] to the end: opens its first bundled question, answers it
/// right or wrong, and passes the turn.
void _play(GameController controller, String slotKey, {required bool correct}) {
  final question = bundledQuestionFor(slotKey);
  controller
    ..dispatch(
      SetQuestion(
        slotKey: slotKey,
        question: question,
        gameId: controller.state.gameId,
      ),
    )
    ..dispatch(
      SelectAnswer(
        correct ? question.correctIndex : (question.correctIndex + 1) % 4,
      ),
    )
    ..dispatch(const RevealAnswer())
    ..dispatch(const ContinueQuestion());
}

/// The app's phase switch, as far as the board needs it.
class _Game extends StatelessWidget {
  const _Game();

  @override
  Widget build(BuildContext context) =>
      switch (GameScope.of(context).state.phase) {
        GamePhase.playing || GamePhase.question => const BoardScreen(),
        GamePhase.gameOver => const GameOverScreen(),
        final phase => Text('phase: ${phase.id}'),
      };
}

Future<void> _pumpBoard(
  WidgetTester tester,
  GameController controller, {
  Size size = iPhone,
  double top = 62,
  double bottom = 34,
}) async {
  useScreen(tester, size: size, top: top, bottom: bottom);
  await tester.pumpWidget(
    app(GameScope(controller: controller, child: const _Game())),
  );
  // Past every entrance. The turn dot pulses forever, so never settle.
  await tester.pump(const Duration(seconds: 1));
}

/// Lets a sheet that was just opened or closed finish moving: one frame to
/// start its animation, then past its 400 ms.
Future<void> _settleSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// The tile whose VoiceOver label is [label].
Finder _tile(String label) => find.bySemanticsLabel(label);

/// The rows' scroll position inside the screen shell.
ScrollPosition _shellScroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ScreenShell),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// A bank whose questions never arrive until the test says so.
final class _PendingBank extends QuestionBankClient {
  _PendingBank() : super(random: FirstPickRandom());

  final List<Completer<QuestionBankEntry>> requests = [];

  @override
  Future<QuestionBankEntry> getQuestion(
    String slotKey, [
    List<int> excludeIds = const [],
  ]) {
    final request = Completer<QuestionBankEntry>();
    requests.add(request);
    return request.future;
  }
}

/// A bank that cannot open any question.
final class _BrokenBank extends QuestionBankClient {
  _BrokenBank() : super(random: FirstPickRandom());

  @override
  Future<QuestionBankEntry> getQuestion(
    String slotKey, [
    List<int> excludeIds = const [],
  ]) async => throw const QuestionBankException('offline');
}

/// Storage that can't save, like a full disk.
final class _FullStorage implements GameStorage {
  @override
  String? getItem(String key) => null;

  @override
  void setItem(String key, String value) =>
      throw const FileSystemException('No space left on device');

  @override
  void removeItem(String key) =>
      throw const FileSystemException('Read-only file system');
}

void main() {
  setUpAll(loadFonts);

  group('a fresh match', () {
    testWidgets('shows five category rows and fourteen open tiles', (
      tester,
    ) async {
      await _pumpBoard(tester, _newController());

      for (final label in [
        'GEOGRAPHY',
        'HISTORY',
        'LOGO',
        "WHO'S MISSING?",
        'GUESS THE PLAYER',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      for (final number in ['01', '02', '03', '04', '05']) {
        expect(find.text(number), findsOneWidget);
      }
      final open = find.bySemanticsLabel(RegExp(r', \d points?$'));
      expect(open, findsNWidgets(14));
      expect(_tile('Logo, 1 point'), findsOneWidget);
      expect(_tile('Logo, 2 points'), findsOneWidget);
      expect(find.text('POINT'), findsNWidgets(5));
      expect(find.text('POINTS'), findsNWidgets(9));
      expect(
        tester.getSemantics(_tile('Geography, 2 points')),
        matchesSemantics(
          label: 'Geography, 2 points',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('shows the question count, the scoreboard and the turn', (
      tester,
    ) async {
      await _pumpBoard(tester, _newController());

      expect(find.text('Q 1 / 14'), findsOneWidget);
      expect(find.text('PAUSE'), findsOneWidget);
      expect(find.text('TEAM 01'), findsOneWidget);
      expect(find.text('TEAM 02'), findsOneWidget);
      expect(find.text('THE ACES'), findsOneWidget);
      expect(find.text('COURT KINGS'), findsOneWidget);
      expect(find.text('00'), findsNWidgets(2));
      expect(find.text('VS'), findsOneWidget);
      expect(find.text('THE ACES · ON THE BALL'), findsOneWidget);
      expect(find.text('2×'), findsOneWidget);
      expect(find.text('50·50'), findsOneWidget);
    });

    for (final (name, size, top, bottom) in [
      ('iPhone', iPhone, 62.0, 34.0),
      ('iPhone SE', iPhoneSE, 20.0, 0.0),
      ('iPad portrait', const Size(820, 1180), 24.0, 20.0),
      ('iPad landscape', const Size(1180, 820), 24.0, 20.0),
    ]) {
      testWidgets('fits the $name screen without scrolling', (tester) async {
        await _pumpBoard(
          tester,
          _newController(),
          size: size,
          top: top,
          bottom: bottom,
        );
        expect(tester.takeException(), isNull);
        expect(_shellScroll(tester).maxScrollExtent, 0);

        // The rows share the height evenly, every tile inside the screen.
        final rows = [
          for (final label in ['Geography', 'History', 'Logo'])
            tester.getRect(_tile('$label, 1 point')),
        ];
        expect(rows[1].height, moreOrLessEquals(rows[0].height));
        expect(rows[2].height, moreOrLessEquals(rows[0].height));
        expect(rows[0].height, greaterThanOrEqualTo(40));
        final last = tester.getRect(_tile('Guess the Player, 3 points'));
        expect(last.bottom, lessThanOrEqualTo(size.height - bottom));
        expect(last.right, lessThanOrEqualTo(size.width));
      });
    }

    testWidgets('caps the tiles on a tall screen', (tester) async {
      await _pumpBoard(
        tester,
        _newController(),
        size: const Size(1024, 1366),
        top: 24,
        bottom: 20,
      );
      final first = tester.getRect(_tile('Geography, 1 point'));
      final last = tester.getRect(_tile('Guess the Player, 1 point'));
      // Five rows of at most 124 pt plus their gaps, inside the 4 pt inset.
      expect(last.bottom - first.top, lessThanOrEqualTo(5 * 124 + 4 * 12 - 4));
      // And the column stays within the 900 pt shell.
      expect(
        tester.getRect(_tile('Geography, 3 points')).right - first.left,
        lessThanOrEqualTo(900 - 2 * 14),
      );
    });
  });

  testWidgets('answered tiles show the verdict, the team and the points', (
    tester,
  ) async {
    final controller = _newController();
    _play(controller, 'geography-1', correct: true);
    _play(controller, 'geography-2', correct: false);
    await _pumpBoard(tester, controller);

    expect(
      tester.getSemantics(_tile('Geography, 1: The Aces, correct')),
      matchesSemantics(
        label: 'Geography, 1: The Aces, correct',
        isButton: true,
        hasEnabledState: true,
      ),
    );
    expect(_tile('Geography, 2: Court Kings, wrong'), findsOneWidget);
    expect(find.text('T1·1'), findsOneWidget);
    expect(find.text('T2·2'), findsOneWidget);
    expect(_tile('Geography, 3 points'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r', \d points?$')), findsNWidgets(12));

    // A check on court green framed in team 1's orange; a cross on ink
    // framed in team 2's green.
    BoxDecoration frame(String label) => tester
        .widgetList<Container>(
          find.descendant(of: _tile(label), matching: find.byType(Container)),
        )
        .map((container) => container.decoration)
        .whereType<BoxDecoration>()
        .first;
    final right = frame('Geography, 1: The Aces, correct');
    expect(right.color, HoopsColors.court);
    expect(right.border, Border.all(color: hexColor('#E85D1E'), width: 1.5));
    final wrong = frame('Geography, 2: Court Kings, wrong');
    expect(wrong.color, HoopsColors.ink);
    expect(wrong.border, Border.all(color: hexColor('#10523A'), width: 1.5));
    expect(
      find.byWidgetPredicate(
        (widget) => widget is HoopsIconView && widget.icon == HoopsIcon.check,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is HoopsIconView && widget.icon == HoopsIcon.cross,
      ),
      findsOneWidget,
    );

    // Two played: question 3 is up, the score and the turn moved on.
    expect(find.text('Q 3 / 14'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Scoreboard), matching: find.text('01')),
      findsOneWidget,
    );
    expect(find.text('THE ACES · ON THE BALL'), findsOneWidget);
  });

  testWidgets('a completed row dims its name', (tester) async {
    final controller = _newController();
    _play(controller, 'logo-1', correct: true);
    await _pumpBoard(tester, controller);
    double dim(String label) => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.text(label),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;
    expect(dim('LOGO'), 1);

    _play(controller, 'logo-2', correct: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(dim('LOGO'), 0.4);
    expect(dim('GEOGRAPHY'), 1);
  });

  testWidgets('used power-ups leave the turn bar', (tester) async {
    final controller = _newController();
    final question = bundledQuestionFor('history-2');
    controller
      ..dispatch(
        SetQuestion(
          slotKey: 'history-2',
          question: question,
          gameId: controller.state.gameId,
        ),
      )
      ..dispatch(const UseDouble())
      ..dispatch(SelectAnswer(question.correctIndex))
      ..dispatch(const RevealAnswer())
      ..dispatch(const ContinueQuestion());
    await _pumpBoard(tester, controller);
    // Team 2 still holds both.
    expect(find.text('COURT KINGS · ON THE BALL'), findsOneWidget);
    expect(find.text('2×'), findsOneWidget);
    expect(find.text('50·50'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Scoreboard), matching: find.text('04')),
      findsOneWidget,
    );

    _play(controller, 'history-1', correct: false);
    await tester.pump();
    expect(find.text('THE ACES · ON THE BALL'), findsOneWidget);
    expect(find.text('2×'), findsNothing);
    expect(find.text('50·50'), findsOneWidget);
  });

  testWidgets('a team with both power-ups spent still lays out', (
    tester,
  ) async {
    final controller = _newController();
    void spend(String slotKey, GameAction powerUp) {
      final question = bundledQuestionFor(slotKey);
      controller
        ..dispatch(
          SetQuestion(
            slotKey: slotKey,
            question: question,
            gameId: controller.state.gameId,
          ),
        )
        ..dispatch(powerUp)
        ..dispatch(SelectAnswer(question.correctIndex))
        ..dispatch(const RevealAnswer())
        ..dispatch(const ContinueQuestion());
    }

    spend('history-2', const UseDouble());
    _play(controller, 'history-1', correct: false);
    spend('geography-1', const UseFiftyFifty());
    _play(controller, 'geography-2', correct: true);
    expect(
      controller.state.powerUps.first,
      const PowerUps(usedDouble: true, usedFiftyFifty: true),
    );
    await _pumpBoard(tester, controller);

    expect(tester.takeException(), isNull);
    expect(find.text('THE ACES · ON THE BALL'), findsOneWidget);
    expect(find.text('2×'), findsNothing);
    expect(find.text('50·50'), findsNothing);
    expect(_shellScroll(tester).maxScrollExtent, 0);
  });

  group('tapping a tile', () {
    testWidgets('opens a question from the bundled bank', (tester) async {
      final controller = _newController();
      await _pumpBoard(tester, controller);

      await tester.tap(_tile('Geography, 3 points'));
      await tester.pump();
      final expected = bundledQuestions.firstWhere(
        (entry) => entry.slotKey == 'geography-3',
      );
      expect(controller.state.phase, GamePhase.question);
      expect(controller.state.currentSlotKey, 'geography-3');
      expect(controller.state.currentQuestion, expected.toQuestion());

      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(expected.question), findsOneWidget);
      // The board stays in place underneath.
      expect(find.text('Q 1 / 14'), findsOneWidget);
    });

    testWidgets('shows the loading veil only for a slow question', (
      tester,
    ) async {
      final bank = _PendingBank();
      final controller = _newController(bank: bank);
      await _pumpBoard(tester, controller);

      await tester.tap(_tile('History, 1 point'));
      await tester.pump();
      expect(controller.loading, isTrue);
      expect(bank.requests, hasLength(1));
      double veil() => tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.text('LOADING QUESTION...'),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;
      expect(veil(), 0);
      await tester.pump(const Duration(milliseconds: 199));
      expect(veil(), 0);
      await tester.pump(const Duration(milliseconds: 151));
      expect(veil(), 1);

      // Every tile waits for the question in flight.
      expect(
        tester.getSemantics(_tile('Logo, 2 points')),
        matchesSemantics(
          label: 'Logo, 2 points',
          isButton: true,
          hasEnabledState: true,
        ),
      );
      await tester.tap(_tile('Logo, 2 points'));
      await tester.pump();
      expect(bank.requests, hasLength(1));

      bank.requests.single.complete(
        bundledQuestions.firstWhere((entry) => entry.slotKey == 'history-1'),
      );
      await tester.pump();
      expect(controller.state.phase, GamePhase.question);
      expect(find.text('LOADING QUESTION...'), findsNothing);
    });

    testWidgets('that fails shows an error banner, which dismisses', (
      tester,
    ) async {
      final controller = _newController(bank: _BrokenBank());
      await _pumpBoard(tester, controller);

      await tester.tap(_tile('Geography, 1 point'));
      await tester.pump();
      expect(controller.state.phase, GamePhase.playing);
      expect(find.text(questionErrorMessage), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Dismiss error'));
      await tester.pump();
      expect(find.text(questionErrorMessage), findsNothing);
    });

    testWidgets('does nothing once the tile is played', (tester) async {
      final controller = _newController();
      _play(controller, 'geography-1', correct: true);
      await _pumpBoard(tester, controller);

      await tester.tap(_tile('Geography, 1: The Aces, correct'));
      await tester.pump();
      expect(controller.state.phase, GamePhase.playing);
      expect(controller.loading, isFalse);
    });
  });

  group('the pause sheet', () {
    Future<void> pause(WidgetTester tester) async {
      await tester.tap(find.text('PAUSE'));
      await _settleSheet(tester);
    }

    testWidgets('tells the player the match is saved, and resumes', (
      tester,
    ) async {
      final controller = _newController();
      await _pumpBoard(tester, controller);
      await pause(tester);

      expect(find.text('TIME OUT.'), findsOneWidget);
      expect(
        find.text(
          'Your match is saved on this device. Come back whenever '
          'you’re ready.',
        ),
        findsOneWidget,
      );
      expect(find.text('HOW TO PLAY'), findsOneWidget);
      expect(find.text('SAVE & EXIT'), findsOneWidget);

      await tester.tap(find.text('KEEP PLAYING'));
      await _settleSheet(tester);
      expect(find.text('TIME OUT.'), findsNothing);
      expect(controller.state.phase, GamePhase.playing);
    });

    testWidgets('says the match is only paused when it cannot be saved', (
      tester,
    ) async {
      final controller = _newController(storage: _FullStorage());
      expect(controller.storageWarning, isNotNull);
      await _pumpBoard(tester, controller);
      await pause(tester);

      expect(
        find.text('Your match is paused. Keep playing to finish this game.'),
        findsOneWidget,
      );
    });

    testWidgets('opens the rules', (tester) async {
      await _pumpBoard(tester, _newController());
      await pause(tester);

      await tester.tap(find.text('HOW TO PLAY'));
      await _settleSheet(tester);
      expect(find.text('TIME OUT.'), findsNothing);
      expect(find.text('PICK YOUR SIDES'), findsOneWidget);
    });

    testWidgets('saves and exits to the home screen', (tester) async {
      final storage = MemoryGameStorage();
      final controller = _newController(storage: storage);
      _play(controller, 'geography-1', correct: true);
      await _pumpBoard(tester, controller);
      final match = controller.state;
      await pause(tester);

      await tester.tap(find.text('SAVE & EXIT'));
      await _settleSheet(tester);
      expect(controller.state.phase, GamePhase.home);
      expect(controller.savedGame?.state, match);
      expect(find.text('TIME OUT.'), findsNothing);
      expect(find.text('phase: home'), findsOneWidget);
    });

    // Legacy `.pause-actions { gap: 10px }` and `.ht-text-button
    // { min-height: 36px }`: the sheet keeps its height, and the gap makes
    // up a 46 pt target.
    testWidgets('Save & Exit keeps its legacy size, and the gap above it '
        'takes taps too', (tester) async {
      final controller = _newController();
      await _pumpBoard(tester, controller);
      await pause(tester);

      final link = tester.getRect(
        find.ancestor(
          of: find.text('SAVE & EXIT'),
          matching: find.byType(HoopsTextButton),
        ),
      );
      final rules = tester.getRect(
        find.ancestor(
          of: find.text('HOW TO PLAY'),
          matching: find.byType(GhostButton),
        ),
      );
      expect(link.height, 36);
      expect(link.top - rules.bottom, 10);

      await tester.tapAt(Offset(link.center.dx, link.top - 9));
      await _settleSheet(tester);
      expect(controller.state.phase, GamePhase.home);
    });
  });

  testWidgets('the board stays put while a question comes and goes', (
    tester,
  ) async {
    final controller = _newController();
    await _pumpBoard(tester, controller);
    final board = tester.element(find.byType(Scoreboard));

    controller.dispatch(
      SetQuestion(
        slotKey: 'logo-1',
        question: bundledQuestionFor('logo-1'),
        gameId: controller.state.gameId,
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.element(find.byType(Scoreboard)), same(board));
  });
}
