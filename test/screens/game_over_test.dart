import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/screens/game_over_screen.dart';
import 'package:hoops_trivia/ui/ui.dart';

import '../game/helpers.dart';
import '../native/native_test_utils.dart';
import '../ui/harness.dart';

const _teams = [
  Team(name: 'The Aces', color: '#E85D1E', score: 0),
  Team(name: 'Court Kings', color: '#10523A', score: 0),
];

/// Plays a whole match on a fresh controller, the teams taking turns from
/// the top-left slot: The Aces play the even turns, Court Kings the odd.
/// Every answer is right except on the turns in [missed]; [doubled] and
/// [halved] are the turns Double Up and Fifty Fifty are used on.
///
/// The slots are worth 1 2 3 · 1 2 3 · 1 2 · 1 2 3 · 1 2 3, so a clean
/// match ends 13 to 14.
GameController _finishedMatch({
  Set<int> missed = const {},
  Set<int> doubled = const {},
  Set<int> halved = const {},
}) {
  final controller = GameController(
    bank: QuestionBankClient(random: FirstPickRandom()),
    storage: MemoryGameStorage(),
    newGameId: () => 'match-1',
    random: FirstPickRandom(),
  );
  addTearDown(controller.dispose);
  controller
    ..dispatch(const StartSetup())
    ..dispatch(const SetTeams(_teams))
    ..dispatch(const StartGame());
  final keys = [
    for (final category in controller.state.categories)
      for (final slot in category.slots) slot.key,
  ];
  for (final (turn, key) in keys.indexed) {
    final question = bundledQuestionFor(key);
    controller.dispatch(
      SetQuestion(
        slotKey: key,
        question: question,
        gameId: controller.state.gameId,
      ),
    );
    if (doubled.contains(turn)) controller.dispatch(const UseDouble());
    if (halved.contains(turn)) controller.dispatch(const UseFiftyFifty());
    final eliminated = controller.state.fiftyFiftyEliminated;
    final pick = missed.contains(turn)
        ? [
            for (var index = 0; index < 4; index += 1)
              if (index != question.correctIndex && !eliminated.contains(index))
                index,
          ].first
        : question.correctIndex;
    controller
      ..dispatch(SelectAnswer(pick))
      ..dispatch(const RevealAnswer())
      ..dispatch(const ContinueQuestion());
  }
  expect(controller.state.phase, GamePhase.gameOver);
  return controller;
}

/// The Aces 14 (a doubled 1-pointer), Court Kings 10 (a halved 2-pointer
/// and a missed 3-pointer).
GameController _acesWin() =>
    _finishedMatch(missed: {13}, doubled: {0}, halved: {1});

/// The Aces 13, Court Kings 14.
GameController _kingsWin() => _finishedMatch();

/// 13 all: Court Kings miss a 1-pointer.
GameController _tie() => _finishedMatch(missed: {3});

/// The app's phase switch, as far as the results screen needs it.
class _Game extends StatelessWidget {
  const _Game();

  @override
  Widget build(BuildContext context) =>
      switch (GameScope.of(context).state.phase) {
        GamePhase.gameOver => const GameOverScreen(),
        final phase => Text('phase: ${phase.id}'),
      };
}

Future<void> _pumpResults(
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
  // Past the last entrance: the actions rise at 1 s, for 450 ms.
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
}

/// The headline's title.
DisplayText _title(WidgetTester tester) => tester.widget<DisplayText>(
  find.byWidgetPredicate((widget) => widget is DisplayText && widget.header),
);

/// A title size from the stylesheet's `clamp(min, dvh, max)`.
double _clamp(WidgetTester tester, double min, double dvh, double max) =>
    HoopsLayout.clampDvh(
      tester.element(find.byType(GameOverScreen)),
      min,
      dvh,
      max,
    );

String _shareText(String score, String verdict, String record) =>
    'Hoops Trivia · Final score\n$score\n$verdict\n$record';

Finder get _shareButton => find.byType(GhostButton);

/// Either line that tells the player how sharing went.
Finder get _shareStatus => find.textContaining(RegExp('copied|unavailable'));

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

List<Object?> _sent(List<MethodCall> calls, String method) => [
  for (final call in calls)
    if (call.method == method) call.arguments,
];

void main() {
  setUpAll(loadFonts);

  group('the headline', () {
    testWidgets('names the winner and their margin in points', (tester) async {
      final controller = _acesWin();
      expect(controller.state.teams.map((team) => team.score), [14, 10]);
      await _pumpResults(tester, controller);

      expect(find.text('FINAL BUZZER'), findsOneWidget);
      expect(find.text('THE ACES\nTAKE IT.'), findsOneWidget);
      expect(find.text('+4 PTS MARGIN'), findsOneWidget);
      expect(find.text('FINAL · 14/14'), findsOneWidget);
      expect(
        find.bySemanticsLabel('The Aces\nTake It.'),
        findsOneWidget,
        reason: 'VoiceOver reads the title as written, as a header',
      );
      // Eight letters or fewer: the big title.
      expect(_title(tester).size, _clamp(tester, 48, 9.5, 88));
      expect(_title(tester).weight, FontWeight.w700, reason: 'an <h1>');
      expect(
        tester.getTopLeft(find.text('+4 PTS MARGIN')).dy -
            tester.getBottomLeft(find.text('THE ACES\nTAKE IT.')).dy,
        6,
        reason: "the title's 4 pt bottom margin collapses into the line's 6",
      );
    });

    testWidgets('makes a one-point win a PT, and a long name smaller', (
      tester,
    ) async {
      final controller = _kingsWin();
      expect(controller.state.teams.map((team) => team.score), [13, 14]);
      await _pumpResults(tester, controller);

      expect(find.text('COURT KINGS\nTAKE IT.'), findsOneWidget);
      expect(find.text('+1 PT MARGIN'), findsOneWidget);
      expect(_title(tester).size, _clamp(tester, 34, 6.6, 60));
    });

    testWidgets('calls a tie dead even', (tester) async {
      final controller = _tie();
      expect(controller.state.teams.map((team) => team.score), [13, 13]);
      await _pumpResults(tester, controller);

      expect(find.text("IT'S A\nTIE!"), findsOneWidget);
      expect(find.text('DEAD EVEN.'), findsOneWidget);
      expect(find.textContaining('TAKE IT'), findsNothing);
      expect(find.textContaining('MARGIN'), findsNothing);
      expect(_title(tester).size, _clamp(tester, 48, 9.5, 88));
    });
  });

  testWidgets("each team's line has its record, percentage and score", (
    tester,
  ) async {
    await _pumpResults(tester, _acesWin());

    expect(find.text('7 / 7 CORRECT · 100%'), findsOneWidget);
    expect(find.text('6 / 7 CORRECT · 86%'), findsOneWidget);
    expect(
      find.bySemanticsLabel('The Aces\n7 / 7 correct · 100%\n14'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Court Kings\n6 / 7 correct · 86%\n10'),
      findsOneWidget,
    );

    // Only the winner's line is tinted.
    Color? tint(String name) => tester
        .widget<Container>(
          find
              .ancestor(of: find.text(name), matching: find.byType(Container))
              .first,
        )
        .color;
    expect(tint('THE ACES'), const Color.fromRGBO(232, 93, 30, 0.12));
    expect(tint('COURT KINGS'), isNull);
  });

  testWidgets('a tie tints neither line', (tester) async {
    await _pumpResults(tester, _tie());

    expect(find.text('7 / 7 CORRECT · 100%'), findsOneWidget);
    expect(find.text('6 / 7 CORRECT · 86%'), findsOneWidget);
    for (final name in ['THE ACES', 'COURT KINGS']) {
      final row = tester.widget<Container>(
        find
            .ancestor(of: find.text(name), matching: find.byType(Container))
            .first,
      );
      expect(row.color, isNull);
    }
  });

  testWidgets('the match in numbers: correct, misses and power-ups', (
    tester,
  ) async {
    await _pumpResults(tester, _acesWin());

    expect(find.bySemanticsLabel('13\nCorrect'), findsOneWidget);
    expect(find.bySemanticsLabel('1\nMisses'), findsOneWidget);
    expect(find.bySemanticsLabel('2\nPower-ups'), findsOneWidget);
    expect(find.text('POWER-UPS'), findsOneWidget);
  });

  testWidgets('a clean match has no misses and no power-ups', (tester) async {
    await _pumpResults(tester, _kingsWin());

    expect(find.bySemanticsLabel('14\nCorrect'), findsOneWidget);
    expect(find.bySemanticsLabel('0\nMisses'), findsOneWidget);
    expect(find.bySemanticsLabel('0\nPower-ups'), findsOneWidget);
  });

  group('the final buzzer', () {
    late List<MethodCall> calls;
    setUp(() {
      simulateNativeLayer();
      calls = mockNativeMethods();
    });

    testWidgets('sounds once for a win, however often the screen builds', (
      tester,
    ) async {
      final controller = _acesWin();
      await _pumpResults(tester, controller);
      expect(_sent(calls, 'playSound'), ['final']);
      expect(_sent(calls, 'haptic'), ['final']);

      // Something else changes and the screen builds again.
      controller.clearError();
      await tester.pump();
      tester.view.physicalSize = iPhoneSE * 3;
      await tester.pump();
      expect(_sent(calls, 'playSound'), ['final']);
      expect(_sent(calls, 'haptic'), ['final']);
    });

    testWidgets('has its own sound for a tie', (tester) async {
      await _pumpResults(tester, _tie());
      expect(_sent(calls, 'playSound'), ['finalTie']);
      expect(_sent(calls, 'haptic'), ['final']);
    });
  });

  group('Share Result', () {
    testWidgets('copies the final score where there is no share sheet', (
      tester,
    ) async {
      simulateNoNativeLayer();
      final copied = mockClipboard();
      await _pumpResults(tester, _acesWin());

      await tester.tap(find.text('SHARE RESULT'));
      await tester.pump();
      await tester.pump();
      expect(copied, [
        _shareText(
          'The Aces 14 — 10 Court Kings',
          'The Aces take it!',
          '13 of 14 questions correct. Think you can do better?',
        ),
      ]);
      expect(
        find.text('Final score copied. Paste it anywhere.'),
        findsOneWidget,
      );
      expect(find.text('SHARE RESULT'), findsOneWidget);
    });

    testWidgets('shares a tie as dead even', (tester) async {
      simulateNoNativeLayer();
      final copied = mockClipboard();
      await _pumpResults(tester, _tie());

      await tester.tap(find.text('SHARE RESULT'));
      await tester.pump();
      expect(copied, [
        _shareText(
          'The Aces 13 — 13 Court Kings',
          'Dead even!',
          '13 of 14 questions correct. Think you can do better?',
        ),
      ]);
    });

    testWidgets('opens the share sheet from the button and waits for it', (
      tester,
    ) async {
      simulateNativeLayer();
      var reply = Completer<Object?>();
      final calls = mockNativeMethods(
        (call) async => call.method == 'share' ? reply.future : null,
      );
      final copied = mockClipboard();
      await _pumpResults(tester, _kingsWin());
      final origin = tester.getRect(_shareButton);

      await tester.tap(find.text('SHARE RESULT'));
      await tester.pump();
      expect(_sent(calls, 'share'), [
        {
          'text': _shareText(
            'The Aces 13 — 14 Court Kings',
            'Court Kings take it!',
            '14 of 14 questions correct. Think you can do better?',
          ),
          'subject': 'Hoops Trivia · Final score',
          'origin': {
            'x': origin.left,
            'y': origin.top,
            'width': origin.width,
            'height': origin.height,
          },
        },
      ]);
      // While the sheet is up the button says so and can't be pressed.
      expect(find.text('OPENING SHARE…'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Opening share…')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      await tester.tap(find.text('OPENING SHARE…'));
      await tester.pump();
      expect(_sent(calls, 'share'), hasLength(1));

      // Dismissed: nothing to say.
      reply.complete('cancelled');
      await tester.pump();
      await tester.pump();
      expect(find.text('SHARE RESULT'), findsOneWidget);
      expect(_shareStatus, findsNothing);

      // Shared: nothing to say either.
      reply = Completer<Object?>();
      await tester.tap(find.text('SHARE RESULT'));
      await tester.pump();
      reply.complete('shared');
      await tester.pump();
      await tester.pump();
      expect(_sent(calls, 'share'), hasLength(2));
      expect(find.text('SHARE RESULT'), findsOneWidget);
      expect(_shareStatus, findsNothing);
      expect(copied, isEmpty);
    });

    testWidgets('says so when the share sheet fails', (tester) async {
      simulateNativeLayer();
      mockNativeMethods(
        (call) async => call.method == 'share'
            ? throw PlatformException(code: 'share', message: 'busy')
            : null,
      );
      await _pumpResults(tester, _acesWin());

      await tester.tap(find.text('SHARE RESULT'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Sharing is unavailable right now.'), findsOneWidget);
      expect(find.text('SHARE RESULT'), findsOneWidget);
    });

    testWidgets('says so when the clipboard refuses the text', (tester) async {
      simulateNoNativeLayer();
      mockClipboard(fail: true);
      await _pumpResults(tester, _acesWin());

      await tester.tap(find.text('SHARE RESULT'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Sharing is unavailable right now.'), findsOneWidget);
    });
  });

  group('the way back in', () {
    testWidgets('Run It Back sets up a new match', (tester) async {
      final controller = _acesWin();
      await _pumpResults(tester, controller);

      await tester.tap(find.text('RUN IT BACK'));
      await tester.pump();
      expect(controller.state.phase, GamePhase.teamSetup);
      expect(find.text('phase: team-setup'), findsOneWidget);
    });

    testWidgets('Back to Home goes home', (tester) async {
      final controller = _tie();
      await _pumpResults(tester, controller);

      await tester.tap(find.text('BACK TO HOME'));
      await tester.pump();
      expect(controller.state.phase, GamePhase.home);
      expect(find.text('phase: home'), findsOneWidget);
    });

    // Legacy `.ht-text-button { min-height: 36px }`, 8 pt under Share
    // Result: the actions sit where they did, and the gap makes up a 44 pt
    // target.
    testWidgets('Back to Home keeps its legacy size, and the gap above it '
        'takes taps too', (tester) async {
      final controller = _tie();
      await _pumpResults(tester, controller);

      final link = tester.getRect(
        find.ancestor(
          of: find.text('BACK TO HOME'),
          matching: find.byType(HoopsTextButton),
        ),
      );
      final share = tester.getRect(
        find.ancestor(
          of: find.text('SHARE RESULT'),
          matching: find.byType(GhostButton),
        ),
      );
      expect(link.height, 36);
      expect(link.top - share.bottom, 8);

      await tester.tapAt(Offset(link.center.dx, link.top - 7));
      await tester.pump();
      expect(controller.state.phase, GamePhase.home);
    });
  });

  testWidgets('fits an iPhone without scrolling, win or tie', (tester) async {
    for (final match in [_acesWin, _kingsWin, _tie]) {
      await _pumpResults(tester, match());
      expect(tester.takeException(), isNull);
      expect(_shellScroll(tester).maxScrollExtent, 0);
    }
  });
}
