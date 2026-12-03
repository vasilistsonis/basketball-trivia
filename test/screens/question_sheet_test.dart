import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/screens/board_screen.dart';
import 'package:hoops_trivia/screens/game_over_screen.dart';
import 'package:hoops_trivia/screens/question_sheet.dart';
import 'package:hoops_trivia/screens/scoreboard.dart';
import 'package:hoops_trivia/ui/ui.dart';

import '../game/helpers.dart';
import '../native/native_test_utils.dart';
import '../ui/harness.dart';

const _teams = [
  Team(name: 'The Aces', color: '#E85D1E', score: 0),
  Team(name: 'Court Kings', color: '#10523A', score: 0),
];

GameController _newController({GameStorage? storage, bool start = true}) {
  final controller = GameController(
    bank: QuestionBankClient(random: FirstPickRandom()),
    storage: storage ?? MemoryGameStorage(),
    newGameId: () => 'match-1',
    random: FirstPickRandom(),
  );
  addTearDown(controller.dispose);
  if (start) {
    controller
      ..dispatch(const StartSetup())
      ..dispatch(const SetTeams(_teams))
      ..dispatch(const StartGame());
  }
  return controller;
}

/// Opens [slotKey] with its first bundled question, or [question].
Question _open(
  GameController controller,
  String slotKey, {
  Question? question,
}) {
  final open = question ?? bundledQuestionFor(slotKey);
  controller.dispatch(
    SetQuestion(
      slotKey: slotKey,
      question: open,
      gameId: controller.state.gameId,
    ),
  );
  return open;
}

/// Plays [slotKey] to the end, right or wrong, and passes the turn.
void _play(GameController controller, String slotKey, {required bool correct}) {
  final question = _open(controller, slotKey);
  controller
    ..dispatch(
      SelectAnswer(
        correct ? question.correctIndex : (question.correctIndex + 1) % 4,
      ),
    )
    ..dispatch(const RevealAnswer())
    ..dispatch(const ContinueQuestion());
}

/// The app's phase switch, as far as a match needs it.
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

Future<void> _pumpGame(
  WidgetTester tester,
  GameController controller, {
  Size size = iPhone,
  double top = 62,
  double bottom = 34,
  bool reduceMotion = false,
}) async {
  useScreen(tester, size: size, top: top, bottom: bottom);
  await tester.pumpWidget(
    app(
      GameScope(controller: controller, child: const _Game()),
      reduceMotion: reduceMotion,
    ),
  );
  await _settle(tester);
}

/// Lets the sheet and its options finish arriving (or leaving). The turn
/// dot pulses forever, so never settle.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Finder _inSheet(Finder finder) =>
    find.descendant(of: find.byType(QuestionSheet), matching: finder);

/// A power-up card, by its name.
Finder _powerUp(String label) => find.bySemanticsLabel(RegExp('^$label\\n'));

/// An option, by its answer.
Finder _option(String text) =>
    find.bySemanticsLabel(RegExp('\\n${RegExp.escape(text)}\$'));

/// The armed Lock In button, whichever letter it names.
final Finder _lockIn = find.textContaining(RegExp(r'^LOCK IN [A-D]$'));

List<Object?> _sent(List<MethodCall> calls, String method) => [
  for (final call in calls)
    if (call.method == method) call.arguments,
];

void main() {
  setUpAll(loadFonts);

  late List<MethodCall> calls;
  setUp(() {
    simulateNativeLayer();
    calls = mockNativeMethods();
  });

  testWidgets('a tapped tile opens with its category, points and team', (
    tester,
  ) async {
    final controller = _newController();
    await _pumpGame(tester, controller);
    await tester.tap(find.bySemanticsLabel('Geography, 3 points'));
    await _settle(tester);

    final question = controller.state.currentQuestion;
    expect(question, bundledQuestionFor('geography-3'));
    expect(_inSheet(find.text('GEOGRAPHY')), findsOneWidget);
    expect(_inSheet(find.text('3')), findsOneWidget);
    expect(_inSheet(find.text('PTS')), findsOneWidget);
    expect(find.text('THE ACES · LOCK IN YOUR ANSWER'), findsOneWidget);
    expect(find.text(question?.question ?? ''), findsOneWidget);
    for (final letter in ['A', 'B', 'C', 'D']) {
      expect(_inSheet(find.text(letter)), findsOneWidget);
    }
    for (final option in question?.options ?? const <String>[]) {
      expect(find.text(option), findsOneWidget);
    }
    expect(find.text('DOUBLE UP'), findsOneWidget);
    expect(find.text('2× THE POINTS'), findsOneWidget);
    expect(find.text('FIFTY FIFTY'), findsOneWidget);
    expect(find.text('DROP TWO WRONG'), findsOneWidget);
    expect(_sent(calls, 'playSound'), ['open']);

    // Nothing to lock in yet.
    expect(find.text('SELECT AN ANSWER'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Select an Answer')),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
    );
    await tester.tap(find.text('SELECT AN ANSWER'));
    await tester.pump();
    expect(controller.state.answerRevealed, isFalse);
  });

  testWidgets('choosing an answer arms Lock In with its letter', (
    tester,
  ) async {
    final controller = _newController();
    final question = _open(controller, 'history-2');
    await _pumpGame(tester, controller);

    await tester.tap(find.text(question.options[1]));
    await tester.pump(const Duration(milliseconds: 300));
    expect(controller.state.selectedAnswerIndex, 1);
    expect(find.text('LOCK IN B'), findsOneWidget);
    expect(
      tester.getSemantics(_option(question.options[1])),
      isSemantics(hasSelectedState: true, isSelected: true),
    );
    expect(_sent(calls, 'haptic'), ['select']);

    await tester.tap(find.text(question.options[2]));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('LOCK IN C'), findsOneWidget);
    expect(
      tester.getSemantics(_option(question.options[1])),
      isSemantics(hasSelectedState: true, isSelected: false),
    );
  });

  testWidgets(
    'the chosen answer lifts onto its shadow, unless motion is reduced',
    (tester) async {
      Matrix4 lift(String option) => tester
          .widgetList<AnimatedContainer>(
            find.ancestor(
              of: find.text(option),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .map((container) => container.transform)
          .nonNulls
          .first;

      for (final reduced in [false, true]) {
        final controller = _newController();
        final question = _open(controller, 'logo-2');
        controller.dispatch(const SelectAnswer(0));
        await _pumpGame(tester, controller, reduceMotion: reduced);
        expect(
          lift(question.options[0]),
          reduced ? Matrix4.identity() : Matrix4.translationValues(3, -3, 0),
        );
        expect(lift(question.options[1]), Matrix4.identity());
      }
    },
  );

  group('power-ups', () {
    testWidgets('Double Up doubles the points and rules out Fifty Fifty', (
      tester,
    ) async {
      final controller = _newController();
      _open(controller, 'geography-3');
      await _pumpGame(tester, controller);
      expect(
        tester.getSemantics(_powerUp('Double Up')),
        isSemantics(
          hasEnabledState: true,
          isEnabled: true,
          hasSelectedState: true,
          isSelected: false,
        ),
      );

      await tester.tap(find.text('DOUBLE UP'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.state.activeDouble, isTrue);
      expect(_sent(calls, 'playSound'), ['open', 'powerUp']);
      expect(_inSheet(find.text('6')), findsOneWidget);
      expect(_inSheet(find.text('2× PTS')), findsOneWidget);
      final badge = tester.widget<Container>(
        find
            .ancestor(
              of: _inSheet(find.text('6')),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(badge.color, HoopsColors.orange);
      expect(
        tester.getSemantics(_powerUp('Double Up')),
        isSemantics(
          hasEnabledState: true,
          isEnabled: false,
          hasSelectedState: true,
          isSelected: true,
        ),
      );
      expect(
        tester.getSemantics(_powerUp('Fifty Fifty')),
        isSemantics(hasEnabledState: true, isEnabled: false),
      );

      await tester.tap(find.text('FIFTY FIFTY'));
      await tester.pump();
      expect(controller.state.fiftyFiftyEliminated, isEmpty);
    });

    testWidgets('Fifty Fifty drops two wrong answers for half the points', (
      tester,
    ) async {
      final controller = _newController();
      final question = _open(controller, 'history-3');
      await _pumpGame(tester, controller);

      await tester.tap(find.text('FIFTY FIFTY'));
      await _settle(tester);
      final eliminated = controller.state.fiftyFiftyEliminated;
      expect(eliminated, hasLength(2));
      expect(eliminated, isNot(contains(question.correctIndex)));
      expect(_inSheet(find.text('2')), findsOneWidget);
      expect(_inSheet(find.text('50/50')), findsOneWidget);
      expect(
        tester.getSemantics(_powerUp('Double Up')),
        isSemantics(hasEnabledState: true, isEnabled: false),
      );
      expect(
        tester.getSemantics(_powerUp('Fifty Fifty')),
        isSemantics(
          hasEnabledState: true,
          isEnabled: false,
          hasSelectedState: true,
          isSelected: true,
        ),
      );

      for (final (index, option) in question.options.indexed) {
        final gone = eliminated.contains(index);
        expect(
          tester.getSemantics(_option(option)),
          isSemantics(hasEnabledState: true, isEnabled: !gone),
        );
        final style = DefaultTextStyle.of(tester.element(find.text(option)));
        expect(
          style.style.decoration,
          gone ? TextDecoration.lineThrough : TextDecoration.none,
        );
      }
      // A dropped answer can't be chosen.
      await tester.tap(find.text(question.options[eliminated.first]));
      await tester.pump();
      expect(controller.state.selectedAnswerIndex, isNull);
    });

    testWidgets('a team uses each power-up once per match', (tester) async {
      final controller = _newController();
      final first = _open(controller, 'logo-1');
      controller
        ..dispatch(const UseDouble())
        ..dispatch(SelectAnswer(first.correctIndex))
        ..dispatch(const RevealAnswer())
        ..dispatch(const ContinueQuestion());
      _play(controller, 'logo-2', correct: false);
      _open(controller, 'geography-1');
      await _pumpGame(tester, controller);

      expect(find.text('THE ACES · LOCK IN YOUR ANSWER'), findsOneWidget);
      expect(
        tester.getSemantics(_powerUp('Double Up')),
        isSemantics(
          hasEnabledState: true,
          isEnabled: false,
          hasSelectedState: true,
          isSelected: false,
        ),
      );
      expect(
        tester.getSemantics(_powerUp('Fifty Fifty')),
        isSemantics(hasEnabledState: true, isEnabled: true),
      );
    });
  });

  group('locking in', () {
    testWidgets('the right answer is a Bucket! worth the points', (
      tester,
    ) async {
      final controller = _newController();
      final question = _open(controller, 'geography-3');
      await _pumpGame(tester, controller);

      await tester.tap(find.text(question.options[question.correctIndex]));
      await tester.pump();
      await tester.tap(_lockIn);
      await _settle(tester);

      expect(controller.state.answerRevealed, isTrue);
      expect(controller.state.teams[0].score, 3);
      expect(_sent(calls, 'playSound'), ['open', 'correct']);
      expect(_sent(calls, 'haptic'), ['select', 'correct']);
      expect(find.text('BUCKET!'), findsOneWidget);
      expect(find.text('+3 PTS'), findsOneWidget);
      expect(find.text('THE ACES · RESULT'), findsOneWidget);
      expect(find.text('DOUBLE UP'), findsNothing);
      expect(find.text('NEXT UP · COURT KINGS'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(Scoreboard), matching: find.text('03')),
        findsOneWidget,
      );
      for (final option in question.options) {
        expect(
          tester.getSemantics(_option(option)),
          isSemantics(hasEnabledState: true, isEnabled: false),
        );
      }
      expect(
        find.descendant(
          of: _option(question.options[question.correctIndex]),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is HoopsIconView && widget.icon == HoopsIcon.check,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a wrong answer is a Wrong call. that shows the right one', (
      tester,
    ) async {
      final controller = _newController();
      final question = _open(controller, 'missing-1');
      final wrong = (question.correctIndex + 1) % 4;
      controller.dispatch(const UseDouble());
      await _pumpGame(tester, controller);

      await tester.tap(find.text(question.options[wrong]));
      await tester.pump();
      await tester.tap(_lockIn);
      await _settle(tester);

      expect(controller.state.teams[0].score, 0);
      expect(_sent(calls, 'playSound'), ['open', 'wrong']);
      expect(_sent(calls, 'haptic'), ['select', 'wrong']);
      expect(find.text('WRONG CALL.'), findsOneWidget);
      expect(
        find.text(
          '+0 PTS · ANSWER WAS '
          '${question.options[question.correctIndex].toUpperCase()}',
        ),
        findsOneWidget,
      );
      // The pick is crossed out, the right answer checked.
      expect(
        find.descendant(
          of: _option(question.options[wrong]),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is HoopsIconView && widget.icon == HoopsIcon.cross,
          ),
        ),
        findsOneWidget,
      );
      expect(_inSheet(find.text('2× PTS')), findsOneWidget);
    });
  });

  testWidgets('Next Up slides the sheet away, then passes the turn', (
    tester,
  ) async {
    final controller = _newController();
    final question = _open(controller, 'player-2');
    controller
      ..dispatch(SelectAnswer(question.correctIndex))
      ..dispatch(const RevealAnswer());
    await _pumpGame(tester, controller);

    await tester.tap(find.text('NEXT UP · COURT KINGS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // Still on its way down: the turn hasn't passed.
    expect(controller.state.phase, GamePhase.question);
    expect(find.byType(QuestionSheet), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Next Up · Court Kings')),
      isSemantics(hasEnabledState: true, isEnabled: false),
    );

    await tester.pump(const Duration(milliseconds: 30));
    expect(controller.state.phase, GamePhase.playing);
    expect(controller.state.currentTeamIndex, 1);
    await tester.pump();
    expect(find.byType(QuestionSheet), findsNothing);
    expect(find.text('COURT KINGS · ON THE BALL'), findsOneWidget);
    expect(find.text('Q 2 / 14'), findsOneWidget);
  });

  testWidgets('an answer is required: no backdrop tap or drag dismisses it', (
    tester,
  ) async {
    final controller = _newController();
    final question = _open(controller, 'geography-2');
    await _pumpGame(tester, controller);
    final resting = tester.getRect(find.text(question.question));

    await tester.tapAt(const Offset(220, 120));
    await _settle(tester);
    await tester.drag(find.text(question.question), const Offset(0, 400));
    await _settle(tester);

    expect(controller.state.phase, GamePhase.question);
    expect(tester.getRect(find.text(question.question)), resting);
  });

  group('a match resumed mid-question', () {
    testWidgets('comes back with its selection and dropped answers', (
      tester,
    ) async {
      final storage = MemoryGameStorage();
      final before = _newController(storage: storage);
      final question = _open(before, 'history-1');
      before.dispatch(const UseFiftyFifty());
      final keep = [
        for (var index = 0; index < 4; index += 1)
          if (!before.state.fiftyFiftyEliminated.contains(index)) index,
      ];
      before.dispatch(SelectAnswer(keep.last));

      final after = _newController(storage: storage, start: false)
        ..resumeGame();
      expect(after.state, before.state);
      await _pumpGame(tester, after);

      final letter = String.fromCharCode(0x41 + keep.last);
      expect(find.text('LOCK IN $letter'), findsOneWidget);
      expect(_inSheet(find.text('50/50')), findsOneWidget);
      expect(
        tester.getSemantics(_option(question.options[keep.last])),
        isSemantics(hasSelectedState: true, isSelected: true),
      );
      for (final index in after.state.fiftyFiftyEliminated) {
        expect(
          tester.getSemantics(_option(question.options[index])),
          isSemantics(hasEnabledState: true, isEnabled: false),
        );
      }
    });

    testWidgets('comes back revealed, without scoring again', (tester) async {
      final storage = MemoryGameStorage();
      final before = _newController(storage: storage);
      final question = _open(before, 'history-1');
      before
        ..dispatch(SelectAnswer(question.correctIndex))
        ..dispatch(const RevealAnswer());

      final after = _newController(storage: storage, start: false)
        ..resumeGame();
      await _pumpGame(tester, after);

      expect(after.state.teams[0].score, 1);
      expect(find.text('BUCKET!'), findsOneWidget);
      expect(find.text('+1 PT'), findsOneWidget);
      await tester.tap(find.text('NEXT UP · COURT KINGS'));
      await _settle(tester);
      expect(after.state.phase, GamePhase.playing);
      expect(after.state.teams[0].score, 1);
    });
  });

  testWidgets('the last question leads to the final score', (tester) async {
    final controller = _newController();
    final keys = [
      for (final category in controller.state.categories)
        for (final slot in category.slots) slot.key,
    ];
    for (final key in keys.take(keys.length - 1)) {
      _play(controller, key, correct: true);
    }
    await _pumpGame(tester, controller);
    expect(find.text('Q 14 / 14'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Guess the Player, 3 points'));
    await _settle(tester);
    final options = controller.state.currentQuestion?.options;
    await tester.tap(find.text(options?.first ?? ''));
    await tester.pump();
    await tester.tap(_lockIn);
    await _settle(tester);
    expect(find.text('SEE THE FINAL SCORE'), findsOneWidget);

    await tester.tap(find.text('SEE THE FINAL SCORE'));
    await _settle(tester);
    expect(controller.state.phase, GamePhase.gameOver);
    expect(find.text('FINAL BUZZER'), findsOneWidget);
  });

  testWidgets('a long question scrolls inside the sheet on a small phone', (
    tester,
  ) async {
    final controller = _newController();
    final long = Question(
      id: 'long-question',
      category: CategoryId.history,
      points: 3,
      question:
          'Which of these long-running franchises, founded in the earliest '
          'days of professional basketball and relocated more than once '
          'across the continent, won the championship in the season that '
          'is often described as the turning point of the modern era of '
          'the sport, according to most historians of the league?',
      options: const [
        'The franchise that is now known by a different name after two moves',
        'A team from the Atlantic Division that won three titles in a row',
        'The original club from the industrial Midwest that folded in the war',
        'None of the above, as the championship was not awarded that season',
      ],
      correctIndex: 1,
    );
    _open(controller, 'history-3', question: long);
    await _pumpGame(tester, controller, size: iPhoneSE, top: 20, bottom: 0);
    expect(tester.takeException(), isNull);

    // The sheet stops 8 pt under the status bar and its content scrolls.
    expect(tester.getRect(find.text(long.question)).top, greaterThan(20 + 8));
    expect(
      tester.getRect(find.text('SELECT AN ANSWER')).top,
      greaterThan(iPhoneSE.height),
    );
    final sheet = _inSheet(find.byType(Scrollable)).first;
    final option = find.text(long.options[3]);
    await tester.scrollUntilVisible(option, 200, scrollable: sheet);
    await tester.tap(option);
    await tester.pump();
    final lockIn = find.text('LOCK IN D');
    await tester.scrollUntilVisible(lockIn, 200, scrollable: sheet);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(lockIn);
    await tester.pump();
    expect(controller.state.answerRevealed, isTrue);
  });

  testWidgets('a picture that fails to load never blocks the answer', (
    tester,
  ) async {
    final controller = _newController();
    final base = bundledQuestionFor('logo-1');
    final pictured = Question(
      id: 'pictured',
      category: base.category,
      points: base.points,
      question: base.question,
      options: base.options,
      correctIndex: base.correctIndex,
      imageUrl: 'https://example.com/crest.png',
    );
    _open(controller, 'logo-1', question: pictured);
    expect(controller.state.currentQuestion, pictured);
    await _pumpGame(tester, controller);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(find.text('IMAGE UNAVAILABLE'), findsOneWidget);
    await tester.tap(find.text(base.options[base.correctIndex]));
    await tester.pump();
    await tester.tap(_lockIn);
    await tester.pump();
    expect(controller.state.answerRevealed, isTrue);
  });
}
