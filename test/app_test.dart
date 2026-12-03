import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/app.dart';
import 'package:hoops_trivia/game/catalog.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';
import 'package:hoops_trivia/screens/board_screen.dart';
import 'package:hoops_trivia/screens/game_over_screen.dart';
import 'package:hoops_trivia/screens/home_screen.dart';
import 'package:hoops_trivia/screens/team_setup_screen.dart';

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

/// Opens [slotKey] and answers it correctly.
void answerSlot(GameController controller, String slotKey) {
  final question = bundledQuestionFor(slotKey);
  controller
    ..dispatch(
      SetQuestion(
        gameId: controller.state.gameId,
        slotKey: slotKey,
        question: question,
      ),
    )
    ..dispatch(SelectAnswer(question.correctIndex))
    ..dispatch(const RevealAnswer())
    ..dispatch(const ContinueQuestion());
}

/// Starts a match without going through the roster screen.
void startMatch(GameController controller) => controller
  ..dispatch(const StartSetup())
  ..dispatch(
    const SetTeams([
      Team(name: 'The Aces', color: '#E85D1E', score: 0),
      Team(name: 'The Guards', color: '#3B4D8A', score: 0),
    ]),
  )
  ..dispatch(const StartGame());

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

    await tester.tap(find.text('TIP OFF · 14 QUESTIONS'));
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

  testWidgets('caps Dynamic Type at 130 %, the most the one-screen layouts '
      'hold', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, () => newController(MemoryGameStorage()));

    final scaler = MediaQuery.textScalerOf(
      tester.element(find.byType(HomeScreen)),
    );
    expect(scaler.scale(10), closeTo(13, 0.001));

    tester.platformDispatcher.textScaleFactorTestValue = 1.1;
    await tester.pumpAndSettle();
    expect(
      MediaQuery.textScalerOf(tester.element(find.byType(HomeScreen)))
          .scale(10),
      closeTo(11, 0.001),
    );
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
