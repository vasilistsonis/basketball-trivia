import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/app.dart';
import 'package:hoops_trivia/game/catalog.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';
import 'package:hoops_trivia/screens/board_screen.dart';
import 'package:hoops_trivia/screens/game_over_screen.dart';
import 'package:hoops_trivia/screens/home_screen.dart';
import 'package:hoops_trivia/screens/team_setup_screen.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'game/helpers.dart';
import 'ui/harness.dart';

/// The bundled bank, counting refreshes.
final class CountingBank extends QuestionBankClient {
  CountingBank({super.storage});

  int refreshes = 0;

  @override
  Future<List<GameCategory>> refreshCategories() {
    refreshes += 1;
    return super.refreshCategories();
  }
}

/// A controller whose match can no longer be read once [breakDown] is
/// called, so the next screen to build fails.
final class BreakingController extends GameController {
  BreakingController({required super.bank, super.storage});

  bool _broken = false;
  bool disposed = false;

  void breakDown() {
    _broken = true;
    notifyListeners();
  }

  @override
  GameState get state =>
      _broken ? throw StateError('The match is unreadable') : super.state;

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

GameController newController(GameStorage storage, {QuestionBankClient? bank}) =>
    GameController(
      bank: bank ?? QuestionBankClient(storage: storage),
      storage: storage,
    );

Future<void> pumpApp(
  WidgetTester tester,
  GameController Function() createController, {
  Stream<bool>? connectivityChanges,
}) async {
  useScreen(tester);
  await tester.pumpWidget(
    HoopsTriviaApp(
      createController: createController,
      connectivityChanges: connectivityChanges,
    ),
  );
  await tester.pumpAndSettle();
}

/// Reports a lifecycle state the way the iOS embedder does.
Future<void> sendLifecycle(WidgetTester tester, AppLifecycleState state) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.lifecycle.name,
      SystemChannels.lifecycle.codec.encodeMessage(state.toString()),
      (_) {},
    );

/// Opens [slotKey] and answers it, correctly unless [correct] is false.
void answerSlot(
  GameController controller,
  String slotKey, {
  bool correct = true,
}) {
  final question = bundledQuestionFor(slotKey);
  controller
    ..dispatch(
      SetQuestion(
        gameId: controller.state.gameId,
        slotKey: slotKey,
        question: question,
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

/// Starts a match without going through the roster screen.
void startMatch(
  GameController controller, {
  String home = 'The Aces',
  String away = 'The Guards',
}) => controller
  ..dispatch(const StartSetup())
  ..dispatch(
    SetTeams([
      Team(name: home, color: '#E85D1E', score: 0),
      Team(name: away, color: '#3B4D8A', score: 0),
    ]),
  )
  ..dispatch(const StartGame());

/// The texts [screen] shows, in order.
List<String> textsOf(WidgetTester tester, Type screen) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: find.byType(screen), matching: find.byType(Text)),
  ))
    text.data ?? text.textSpan?.toPlainText() ?? '',
];

/// A phone as the layout sees it: its size in points, its safe area, and
/// the largest text its cover fits on one screen at.
typedef Phone = ({
  String name,
  Size size,
  double top,
  double bottom,
  double coverFitsTo,
});

extension on Phone {
  /// The part of the screen content can use without scrolling.
  ({double top, double bottom}) get visible =>
      (top: top, bottom: size.height - bottom);
}

/// The iPhone SE, a 6.1-inch iPhone (16e, 17e) and the 6.9-inch one.
const List<Phone> phones = [
  (
    name: 'iPhone SE',
    size: Size(375, 667),
    top: 20,
    bottom: 0,
    coverFitsTo: 19 / 17,
  ),
  (
    name: '6.1-inch iPhone',
    size: Size(390, 844),
    top: 47,
    bottom: 34,
    coverFitsTo: 1.3,
  ),
  (
    name: '6.9-inch iPhone',
    size: Size(440, 956),
    top: 62,
    bottom: 34,
    coverFitsTo: 1.3,
  ),
];

/// A 5.4-inch iPhone (12 mini, 13 mini): tall enough to count as a tall
/// screen, but narrow.
const Phone miniPhone = (
  name: '5.4-inch iPhone',
  size: Size(375, 812),
  top: 50,
  bottom: 34,
  coverFitsTo: 1,
);

/// Finished matches: an 8-letter winner, which gets the large headline, a
/// 16-letter one, and a tie.
const finals = [
  ('The Aces', 'The Jets', true),
  ('Sixteen Chars Ab', 'Sixteen Chars Cd', true),
  ('The Aces', 'The Jets', false),
];

const tipOffLabel = 'TIP OFF · 14 QUESTIONS';

/// Whether the system's Helvetica Neue, iOS's body face, can be loaded.
final Object helveticaNeueMissing = File(helveticaNeuePath).existsSync()
    ? false
    : 'Needs Helvetica Neue from macOS';

const helveticaNeuePath = '/System/Library/Fonts/HelveticaNeue.ttc';

Future<void> loadHelveticaNeue() async {
  final bytes = File(helveticaNeuePath).readAsBytesSync();
  await (FontLoader(
    HoopsType.bodyFamily,
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

/// Storage holding a match one question in.
MemoryGameStorage storageWithMatch() {
  final storage = MemoryGameStorage();
  final match = gameReducer(
    correctAnswer(openQuestion(startGame())),
    const ContinueQuestion(),
  );
  expect(writeSavedGame(storage, createSavedGame(match)!), isTrue);
  return storage;
}

/// The app, afresh, on [phone] with [textScale] Dynamic Type.
Future<GameController> showOnDevice(
  WidgetTester tester,
  Phone phone,
  double textScale,
  GameStorage storage,
) async {
  useScreen(tester, size: phone.size, top: phone.top, bottom: phone.bottom);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final controller = newController(storage);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    HoopsTriviaApp(
      createController: () => controller,
      connectivityChanges: const Stream.empty(),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

/// How far the current screen scrolls.
double shellScrollExtent(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ScreenShell),
            matching: find.byType(Scrollable),
          )
          .last,
    )
    .position
    .maxScrollExtent;

/// The primary button labelled [label], a String or a Finder.
Finder primaryButton(Object label) => find.ancestor(
  of: label is Finder ? label : find.text('$label'),
  matching: find.byType(PrimaryButton),
);

void expectWithin(
  WidgetTester tester,
  Finder finder,
  ({double top, double bottom}) visible, {
  String? reason,
}) {
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(visible.top - 0.01), reason: reason);
  expect(rect.bottom, lessThanOrEqualTo(visible.bottom + 0.01), reason: reason);
}

/// How many lines [finder]'s text lays out on.
int lineCount(WidgetTester tester, Finder finder) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find
        .descendant(
          of: finder,
          matching: find.byType(RichText),
          matchRoot: true,
        )
        .first,
  );
  final text = paragraph.text.toPlainText();
  return paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.length),
      )
      .map((box) => box.top)
      .toSet()
      .length;
}

/// Lets the screen switch start, then runs it for [milliseconds]. The board
/// pulses for as long as it is shown, so it never settles.
Future<void> pumpFor(WidgetTester tester, [int milliseconds = 600]) async {
  await tester.pump();
  await tester.pump(Duration(milliseconds: milliseconds));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
  });

  testWidgets('shows one screen per phase, from the cover to the results '
      'and home again', (tester) async {
    final storage = MemoryGameStorage();
    final controller = newController(storage);
    await pumpApp(tester, () => controller);

    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.text('START GAME'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.byType(TeamSetupScreen), findsOneWidget);

    await tester.tap(find.text(tipOffLabel));
    await pumpFor(tester);
    expect(find.byType(TeamSetupScreen), findsNothing);
    expect(find.byType(BoardScreen), findsOneWidget);
    expect(controller.state.phase, GamePhase.playing);

    // The board stays the same screen while a question comes and goes.
    final board = tester.state(find.byType(BoardScreen));
    final question = bundledQuestionFor('geography-3');
    controller.dispatch(
      SetQuestion(
        gameId: controller.state.gameId,
        slotKey: 'geography-3',
        question: question,
      ),
    );
    await pumpFor(tester);
    expect(controller.state.phase, GamePhase.question);
    expect(tester.state(find.byType(BoardScreen)), same(board));

    controller
      ..dispatch(SelectAnswer(question.correctIndex))
      ..dispatch(const RevealAnswer())
      ..dispatch(const ContinueQuestion());
    await pumpFor(tester);
    expect(controller.state.phase, GamePhase.playing);
    expect(tester.state(find.byType(BoardScreen)), same(board));

    for (final slot in slotDefinitions.where((s) => s.key != 'geography-3')) {
      answerSlot(controller, slot.key);
    }
    await pumpFor(tester, 2000);
    expect(controller.state.phase, GamePhase.gameOver);
    expect(find.byType(BoardScreen), findsNothing);
    expect(find.byType(GameOverScreen), findsOneWidget);

    await tester.tap(find.text('BACK TO HOME'));
    await tester.pumpAndSettle();
    expect(find.byType(GameOverScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('RESULTS'), findsOneWidget);
  });

  testWidgets('cross-fades, and the leaving screen keeps its state but takes '
      'no taps or VoiceOver focus', (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = newController(MemoryGameStorage());
    await pumpApp(tester, () => controller);
    final home = tester.state(find.byType(HomeScreen));
    expect(find.semantics.byLabel('Turn sound off'), findsOne);

    await tester.tap(find.text('START GAME'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(TeamSetupScreen), findsOneWidget);
    expect(tester.state(find.byType(HomeScreen)), same(home));
    IgnorePointer shield(Type screen) => tester.widget<IgnorePointer>(
      find
          .ancestor(
            of: find.byType(screen),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(shield(HomeScreen).ignoring, isTrue);
    expect(shield(TeamSetupScreen).ignoring, isFalse);
    expect(find.semantics.byLabel('Turn sound off'), findsNothing);
    expect(find.semantics.byLabel('Back'), findsOne);

    final fade = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byType(HomeScreen),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(fade.opacity.value, inExclusiveRange(0, 1));

    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(HomeScreen), findsNothing);
    semantics.dispose();
  });

  group('the leaving screen goes on showing its own match as it fades', () {
    Future<void> expectFrozen(
      WidgetTester tester,
      Type screen,
      List<String> shown,
    ) async {
      // The first frame of the fade, when the leaving screen is still at
      // nearly full opacity, and on through it.
      for (final step in [0, 60, 60]) {
        await tester.pump(Duration(milliseconds: step));
        expect(find.byType(screen), findsOneWidget);
        expect(textsOf(tester, screen), shown);
      }
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byType(screen), findsNothing);
    }

    testWidgets('the results, after Back to Home', (tester) async {
      final controller = newController(MemoryGameStorage());
      await pumpApp(tester, () => controller);
      startMatch(controller);
      for (final slot in slotDefinitions) {
        answerSlot(controller, slot.key);
      }
      await pumpFor(tester, 3000);
      final [home, away] = controller.state.teams;
      expect(home.score, isNot(away.score));
      final shown = textsOf(tester, GameOverScreen);
      expect(shown, contains('FINAL · 14/14'));
      expect(shown, isNot(contains("IT'S A\nTIE!")));

      await tester.tap(find.text('BACK TO HOME'));
      await tester.pump();
      expect(controller.state.phase, GamePhase.home);
      expect(controller.state.totalSlots, 0);
      await expectFrozen(tester, GameOverScreen, shown);
    });

    testWidgets('the results, after Run It Back', (tester) async {
      final controller = newController(MemoryGameStorage());
      await pumpApp(tester, () => controller);
      startMatch(controller);
      for (final slot in slotDefinitions) {
        answerSlot(controller, slot.key);
      }
      await pumpFor(tester, 3000);
      final shown = textsOf(tester, GameOverScreen);

      await tester.tap(find.text('RUN IT BACK'));
      await tester.pump();
      expect(controller.state.phase, GamePhase.teamSetup);
      await expectFrozen(tester, GameOverScreen, shown);
    });

    testWidgets('the board, after Save & Exit', (tester) async {
      final controller = newController(MemoryGameStorage());
      await pumpApp(tester, () => controller);
      startMatch(controller);
      answerSlot(controller, 'geography-3');
      await pumpFor(tester);
      final shown = textsOf(tester, BoardScreen);
      expect(shown, contains('Q 2 / 14'));

      controller.dispatch(const GoHome());
      await tester.pump();
      await expectFrozen(tester, BoardScreen, shown);
    });

    testWidgets('the roster, after Tip Off on a first match', (tester) async {
      final controller = newController(MemoryGameStorage());
      await pumpApp(tester, () => controller);
      await tester.tap(find.text('START GAME'));
      await tester.pumpAndSettle();
      final shown = textsOf(tester, TeamSetupScreen);

      await tester.tap(find.text(tipOffLabel));
      await tester.pump();
      expect(controller.state.phase, GamePhase.playing);
      expect(controller.savedGame, isNotNull);
      await expectFrozen(tester, TeamSetupScreen, shown);
      expect(find.textContaining('replaces your saved match'), findsNothing);
    });

    testWidgets('a screen called back mid-fade shows its latest match when '
        'it leaves again', (tester) async {
      final controller = newController(MemoryGameStorage());
      await pumpApp(tester, () => controller);
      startMatch(controller);
      answerSlot(controller, 'geography-3');
      await pumpFor(tester);
      // Save & Exit, then Resume while the board is still fading out: the
      // switcher takes the fading board back as the current screen.
      controller.dispatch(const GoHome());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      controller.resumeGame();
      await pumpFor(tester);
      expect(controller.state.phase, GamePhase.playing);
      answerSlot(controller, 'geography-1');
      await pumpFor(tester);
      final shown = textsOf(tester, BoardScreen);
      expect(shown, contains('Q 3 / 14'));

      controller.dispatch(const GoHome());
      await tester.pump();
      await expectFrozen(tester, BoardScreen, shown);
    });

    testWidgets('what the leaving screen still does reaches the match', (
      tester,
    ) async {
      final controller = newController(MemoryGameStorage());
      await pumpApp(tester, () => controller);
      startMatch(controller);
      await pumpFor(tester);
      controller.dispatch(const GoHome());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final leaving = GameScope.read(tester.element(find.byType(BoardScreen)));
      expect(leaving, isNot(same(controller)));
      expect(leaving.state.phase, GamePhase.playing);
      leaving.dispatch(const StartSetup());
      expect(controller.state.phase, GamePhase.teamSetup);
      await tester.pumpAndSettle();
    });
  });

  group('Lifecycle', () {
    testWidgets('saves the match when the app leaves the screen', (
      tester,
    ) async {
      final storage = MemoryGameStorage();
      final controller = newController(storage);
      await pumpApp(tester, () => controller);
      startMatch(controller);
      answerSlot(controller, 'geography-3');
      await pumpFor(tester);
      // Start from an empty slot, to see what leaving the screen writes.
      expect(removeSavedGame(storage), isTrue);

      await sendLifecycle(tester, AppLifecycleState.inactive);
      expect(readSavedGame(storage), isNull);

      await sendLifecycle(tester, AppLifecycleState.hidden);
      expect(readSavedGame(storage)?.state, controller.state);

      await sendLifecycle(tester, AppLifecycleState.resumed);
      await pumpFor(tester);
    });

    testWidgets('coming back refreshes the questions and re-sends the '
        'status bar style', (tester) async {
      final styles = <Map<Object?, Object?>>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call case MethodCall(
          method: 'SystemChrome.setSystemUIOverlayStyle',
          arguments: final Map<Object?, Object?> style,
        )) {
          styles.add(style);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final storage = MemoryGameStorage();
      final bank = CountingBank(storage: storage);
      await pumpApp(tester, () => newController(storage, bank: bank));
      await sendLifecycle(tester, AppLifecycleState.paused);
      await tester.pump();
      final refreshes = bank.refreshes;
      styles.clear();

      await sendLifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(bank.refreshes, refreshes + 1);
      // An empty style first, which iOS ignores, then the cover's own: dark
      // text on paper.
      expect(styles, hasLength(2));
      expect(styles.first, containsPair('statusBarBrightness', null));
      expect(
        styles.last,
        containsPair('statusBarBrightness', 'Brightness.light'),
      );
      expect(
        styles.last,
        containsPair('statusBarIconBrightness', 'Brightness.dark'),
      );
    });
  });

  testWidgets('refreshes the questions when the connection comes back', (
    tester,
  ) async {
    final online = StreamController<bool>();
    addTearDown(online.close);
    final storage = MemoryGameStorage();
    final bank = CountingBank(storage: storage);
    await pumpApp(
      tester,
      () => newController(storage, bank: bank),
      connectivityChanges: online.stream,
    );
    final refreshes = bank.refreshes;

    online.add(false);
    await tester.pumpAndSettle();
    expect(bank.refreshes, refreshes);

    online.add(true);
    await tester.pumpAndSettle();
    expect(bank.refreshes, refreshes + 1);
  });

  group('Dynamic Type', () {
    TextScaler scalerOnHome(WidgetTester tester) =>
        MediaQuery.textScalerOf(tester.element(find.byType(HomeScreen)));

    testWidgets('scales body text up to 130 %, and grows larger type only by '
        'the points body text gains, as UIKit text styles do', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester, () => newController(MemoryGameStorage()));

      // Capped at 130 %: body and mono text scale in full...
      var scaler = scalerOnHome(tester);
      expect(scaler.scale(10), closeTo(13, 0.001));
      expect(scaler.scale(17), closeTo(22.1, 0.001));
      // ...and the titles, scores and buttons gain body text's 5.1 pt,
      // like Large Title's 34 to 40 pt at XXXL, not 30 % of their size.
      expect(scaler.scale(26), closeTo(31.1, 0.001));
      expect(scaler.scale(96), closeTo(101.1, 0.001));

      // XL, 19 / 17 pt.
      tester.platformDispatcher.textScaleFactorTestValue = 19 / 17;
      await tester.pumpAndSettle();
      scaler = scalerOnHome(tester);
      expect(scaler.scale(17), closeTo(19, 0.001));
      expect(scaler.scale(34), closeTo(36, 0.001));
      expect(scaler.scale(96), closeTo(98, 0.001));

      // Smaller text sizes shrink large type by points too.
      tester.platformDispatcher.textScaleFactorTestValue = 15 / 17;
      await tester.pumpAndSettle();
      scaler = scalerOnHome(tester);
      expect(scaler.scale(17), closeTo(15, 0.001));
      expect(scaler.scale(34), closeTo(32, 0.001));
    });

    testWidgets('leaves text alone at the default size', (tester) async {
      await pumpApp(tester, () => newController(MemoryGameStorage()));

      final scaler = scalerOnHome(tester);
      for (final size in [9.0, 16.0, 17.0, 26.0, 96.0]) {
        expect(scaler.scale(size), size);
      }
    });

    // iOS draws body text in Helvetica Neue, which the test runner lacks;
    // its stand-in is much wider, so these load the face from macOS.
    group('layout', skip: helveticaNeueMissing, () {
      setUpAll(loadHelveticaNeue);

      for (final device in phones) {
        for (final textScale in [1.0, 19 / 17, 21 / 17, 1.3]) {
          final label = '${device.name} at ${(textScale * 100).round()} % text';

          testWidgets('$label: the way forward on every screen is on screen '
              'without scrolling', (tester) async {
            final visible = device.visible;
            await showOnDevice(tester, device, textScale, MemoryGameStorage());
            expectWithin(tester, find.text('START GAME'), visible);

            await showOnDevice(tester, device, textScale, storageWithMatch());
            expectWithin(tester, find.text('RESUME'), visible);
            expectWithin(tester, find.text('NEW GAME'), visible);

            final setup = await showOnDevice(
              tester,
              device,
              textScale,
              MemoryGameStorage(),
            );
            setup.dispatch(const StartSetup());
            await tester.pumpAndSettle();
            expectWithin(tester, primaryButton(tipOffLabel), visible);

            for (final (home, away, correct) in finals) {
              final match = await showOnDevice(
                tester,
                device,
                textScale,
                MemoryGameStorage(),
              );
              startMatch(match, home: home, away: away);
              for (final slot in slotDefinitions) {
                answerSlot(match, slot.key, correct: correct);
              }
              await pumpFor(tester, 3000);
              expectWithin(
                tester,
                primaryButton('RUN IT BACK'),
                visible,
                reason: '$home v $away',
              );
            }
          });

          testWidgets('$label: the cover and the roster fit on one screen', (
            tester,
          ) async {
            // Past what the cover holds, it scrolls (the way in stays on
            // screen, above).
            final coverFits = textScale <= device.coverFitsTo + 0.001;
            await showOnDevice(tester, device, textScale, MemoryGameStorage());
            if (coverFits) expect(shellScrollExtent(tester), 0);

            await showOnDevice(tester, device, textScale, storageWithMatch());
            // A 6.1-inch phone at XL still counts as a tall one, which runs
            // a point over with a saved match, as a 5.4-inch phone does at
            // the default size, in the legacy layout too.
            final tallAtXL =
                device.size == const Size(390, 844) && textScale == 19 / 17;
            if (coverFits && !tallAtXL) expect(shellScrollExtent(tester), 0);

            final setup = await showOnDevice(
              tester,
              device,
              textScale,
              MemoryGameStorage(),
            );
            setup.dispatch(const StartSetup());
            await tester.pumpAndSettle();
            expect(shellScrollExtent(tester), 0);
            expect(
              lineCount(tester, find.text(tipOffLabel)),
              device.size.width >= 390 ? 1 : lessThanOrEqualTo(2),
            );
          });
        }
      }

      testWidgets('a 5.4-inch iPhone at 130 % text: the roster gives its '
          'spacing to the larger text, so Tip Off, on two lines, still fits', (
        tester,
      ) async {
        const mini = miniPhone;
        final setup = await showOnDevice(
          tester,
          mini,
          1.3,
          MemoryGameStorage(),
        );
        setup.dispatch(const StartSetup());
        await tester.pumpAndSettle();

        expect(lineCount(tester, find.text(tipOffLabel)), 2);
        expect(shellScrollExtent(tester), 0);
        expectWithin(tester, primaryButton(tipOffLabel), mini.visible);
      });

      testWidgets('the 6.9-inch iPhone fits the results too at 130 % text', (
        tester,
      ) async {
        final device = phones.last;
        for (final (home, away, correct) in finals) {
          final match = await showOnDevice(
            tester,
            device,
            1.3,
            MemoryGameStorage(),
          );
          startMatch(match, home: home, away: away);
          for (final slot in slotDefinitions) {
            answerSlot(match, slot.key, correct: correct);
          }
          await pumpFor(tester, 3000);
          expect(shellScrollExtent(tester), 0, reason: '$home v $away');
        }
      });

      testWidgets('a 6.1-inch iPhone at XXL text: the results give their '
          'spacing to the text, so Share Result stays on screen', (
        tester,
      ) async {
        final device = phones[1];
        for (final (home, away, correct) in finals) {
          final match = await showOnDevice(
            tester,
            device,
            21 / 17,
            MemoryGameStorage(),
          );
          startMatch(match, home: home, away: away);
          for (final slot in slotDefinitions) {
            answerSlot(match, slot.key, correct: correct);
          }
          await pumpFor(tester, 3000);
          expectWithin(
            tester,
            find.ancestor(
              of: find.text('SHARE RESULT'),
              matching: find.byType(GhostButton),
            ),
            device.visible,
            reason: '$home v $away',
          );
        }
      });

      for (final (device, textScale) in [
        (phones[0], 21 / 17),
        (miniPhone, 1.3),
        (phones[1], 1.3),
        (phones[2], 1.3),
      ]) {
        final size = '${(textScale * 100).round()} %';
        testWidgets('${device.name} at $size text: Lock In and Next Up stay '
            'on screen', (tester) async {
          final match = await showOnDevice(
            tester,
            device,
            textScale,
            MemoryGameStorage(),
          );
          startMatch(match, home: finals[1].$1, away: finals[1].$2);
          for (final slot in slotDefinitions.take(13)) {
            final question = bundledQuestionFor(slot.key);
            match.dispatch(
              SetQuestion(
                gameId: match.state.gameId,
                slotKey: slot.key,
                question: question,
              ),
            );
            await pumpFor(tester);
            match.dispatch(SelectAnswer((question.correctIndex + 1) % 4));
            await pumpFor(tester);
            expectWithin(
              tester,
              primaryButton(find.textContaining('LOCK IN')),
              device.visible,
              reason: slot.key,
            );
            match.dispatch(const RevealAnswer());
            await pumpFor(tester);
            expectWithin(
              tester,
              primaryButton(find.textContaining('NEXT UP')),
              device.visible,
              reason: slot.key,
            );
            match.dispatch(const ContinueQuestion());
            await pumpFor(tester);
          }
        });
      }
    });
  });

  group('Reduce Motion', () {
    /// How far every [Entrance] on Home has moved its content now.
    List<Offset> homeEntranceTravel(WidgetTester tester) {
      final entrances = find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(Entrance),
      );
      Offset travelOf(Element entrance) {
        final own = find
            .descendant(
              of: find.byElementPredicate((element) => element == entrance),
              matching: find.byType(Transform),
            )
            .first;
        final move = tester.widget<Transform>(own).transform.getTranslation();
        return Offset(move.x, move.y);
      }

      return [for (final entrance in entrances.evaluate()) travelOf(entrance)];
    }

    Future<void> showHomeAt250ms(WidgetTester tester) async {
      useScreen(tester);
      await tester.pumpWidget(
        HoopsTriviaApp(
          createController: () => newController(MemoryGameStorage()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }

    testWidgets('the app passes the iOS setting to every screen, and Home '
        'fades in without moving', (tester) async {
      setReduceMotion(true);
      await showHomeAt250ms(tester);

      final home = tester.element(find.byType(HomeScreen));
      expect(MediaQuery.disableAnimationsOf(home), isTrue);
      expect(HoopsMotion.reduced(home), isTrue);
      final travel = homeEntranceTravel(tester);
      expect(travel, isNotEmpty);
      for (final move in travel) {
        expect(move, Offset.zero);
      }
      await tester.pumpAndSettle();
    });

    testWidgets('without it, Home slides in', (tester) async {
      await showHomeAt250ms(tester);

      final home = tester.element(find.byType(HomeScreen));
      expect(MediaQuery.disableAnimationsOf(home), isFalse);
      expect(HoopsMotion.reduced(home), isFalse);
      expect(
        homeEntranceTravel(tester).where((move) => move != Offset.zero),
        isNotEmpty,
      );
      await tester.pumpAndSettle();
    });

    testWidgets('turning it on mid-match stills the turn dot at once', (
      tester,
    ) async {
      final controller = newController(MemoryGameStorage());
      await pumpApp(tester, () => controller);
      startMatch(controller);
      await pumpFor(tester, 2000);
      expect(find.byType(BoardScreen), findsOneWidget);

      final dot = find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_TurnDot',
      );
      expect(dot, findsOneWidget);
      final pulse = find.descendant(
        of: dot,
        matching: find.byType(FadeTransition),
      );
      expect(pulse, findsOneWidget);
      final opacity = tester.widget<FadeTransition>(pulse).opacity;
      final before = opacity.value;
      await tester.pump(const Duration(milliseconds: 375));
      expect(opacity.value, isNot(before), reason: 'the dot pulses');

      setReduceMotion(true);
      await tester.pump();
      expect(pulse, findsNothing);
      expect(
        MediaQuery.disableAnimationsOf(
          tester.element(find.byType(BoardScreen)),
        ),
        isTrue,
      );

      setReduceMotion(false);
      await tester.pump();
      expect(pulse, findsOneWidget);
    });
  });

  testWidgets('is titled Hoops Trivia, with no debug banner', (tester) async {
    await pumpApp(tester, () => newController(MemoryGameStorage()));

    expect(tester.widget<Title>(find.byType(Title)).title, 'Hoops Trivia');
    expect(find.byType(CheckedModeBanner), findsNothing);
  });

  group('Recovery', () {
    testWidgets('a screen that fails to build gives way to the recovery '
        'screen, and Reload starts over from the saved match', (tester) async {
      final semantics = tester.ensureSemantics();
      final storage = MemoryGameStorage();
      final created = <GameController>[];
      late final BreakingController breaking;
      await pumpApp(tester, () {
        final controller = created.isEmpty
            ? breaking = BreakingController(
                bank: QuestionBankClient(storage: storage),
                storage: storage,
              )
            : newController(storage);
        created.add(controller);
        return controller;
      });
      startMatch(breaking);
      answerSlot(breaking, 'geography-3');
      breaking.dispatch(const GoHome());
      await tester.pumpAndSettle();
      expect(find.text('RESUME'), findsOneWidget);

      breaking.breakDown();
      await tester.pump();
      expect(tester.takeException(), isStateError);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(HomeScreen), findsNothing);
      expect(find.text('A QUICK TIMEOUT'), findsOneWidget);
      expect(find.text('LET’S GET\nBACK IN PLAY.'), findsOneWidget);
      expect(
        find.text(
          'Something interrupted the app. Reload to try again. Your saved '
          'game will stay on this device.',
        ),
        findsOneWidget,
      );
      expect(created, hasLength(1));

      await tester.tap(find.text('RELOAD APP'));
      await tester.pumpAndSettle();

      expect(created, hasLength(2));
      expect(breaking.disposed, isTrue);
      expect(find.text('A QUICK TIMEOUT'), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.bySemanticsLabel('Saved match'), findsOneWidget);
      expect(find.text('RESUME'), findsOneWidget);
      semantics.dispose();
    });
  });
}
