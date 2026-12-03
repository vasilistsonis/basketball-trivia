import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/app.dart' show DynamicType;
import 'package:hoops_trivia/game/catalog.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';
import 'package:hoops_trivia/native/native.dart';
import 'package:hoops_trivia/screens/home_screen.dart';
import 'package:hoops_trivia/ui/ui.dart';

import '../game/helpers.dart';
import '../native/native_test_utils.dart';
import '../ui/harness.dart';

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

/// A bank with nothing to play.
final class EmptyBank extends QuestionBankClient {
  @override
  List<GameCategory> getCategories() => const [];

  @override
  Future<List<GameCategory>> refreshCategories() async => const [];
}

/// Storage that reads but cannot write, like a full disk.
final class FullStorage extends MemoryGameStorage {
  @override
  void setItem(String key, String value) =>
      throw const FileSystemException('No space left on device');
}

GameController newController({GameStorage? storage, QuestionBankClient? bank}) {
  final store = storage ?? MemoryGameStorage();
  final controller = GameController(
    bank: bank ?? QuestionBankClient(storage: store),
    storage: store,
  );
  addTearDown(controller.dispose);
  return controller;
}

/// Storage holding [state] as the saved match.
MemoryGameStorage savedMatch(GameState state) {
  final storage = MemoryGameStorage();
  final snapshot = createSavedGame(state) ?? fail('Not a saveable match');
  expect(writeSavedGame(storage, snapshot), isTrue);
  return storage;
}

/// One question in: The Aces lead The Guards 3 : 0.
GameState matchInProgress() => gameReducer(
  correctAnswer(openQuestion(startGame())),
  const ContinueQuestion(),
);

/// All fourteen slots answered correctly.
GameState finishedMatch() {
  var state = startGame();
  for (final slot in slotDefinitions) {
    state = gameReducer(
      correctAnswer(openQuestion(state, slot.key)),
      const ContinueQuestion(),
    );
  }
  expect(state.phase, GamePhase.gameOver);
  return state;
}

/// Home as the app shows it, Dynamic Type included, with [textScale] as the
/// player's text size.
Future<void> showHome(
  WidgetTester tester,
  GameController controller, {
  Size size = iPhone,
  double textScale = 1,
  Sfx? sfx,
}) async {
  useScreen(tester, size: size);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    app(
      DynamicType(
        child: GameScope(
          controller: controller,
          child: HomeScreen(sfx: sfx),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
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

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
  });

  tearDown(() => Sfx.instance.setMuted(false));

  testWidgets('plays the launch sound once per session', (tester) async {
    simulateNativeLayer();
    final calls = mockNativeMethods();
    // A session of its own, whatever earlier tests played.
    final session = Sfx.forTesting();
    final controller = newController();
    await showHome(tester, controller, sfx: session);

    bool isIntro(MethodCall call) =>
        call.method == 'playSound' && call.arguments == 'intro';
    expect(calls.where(isIntro), hasLength(1));

    // Back on Home after a trip to the roster: no second launch sound.
    await tester.pumpWidget(const SizedBox.shrink());
    await showHome(tester, controller, sfx: session);
    expect(calls.where(isIntro), hasLength(1));
  });

  testWidgets('shows the cover: title, numbers and the five categories', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = newController();
    await showHome(tester, controller);

    expect(find.text('HOOPS TRIVIA'), findsOneWidget);
    expect(find.text('HOW TO PLAY'), findsOneWidget);
    expect(find.bySemanticsLabel('Turn sound off'), findsOneWidget);
    expect(find.text('SEASON 26 · VOL. 01'), findsOneWidget);
    expect(find.text('DROP'), findsOneWidget);
    expect(find.text('DIMES.'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Drop Dimes.'),
      findsOneWidget,
      reason: 'the title reads as one heading',
    );
    expect(
      find.text(
        'Two teams. Five categories. One scoreboard. Pick your slots and '
        'prove you watch every game.',
      ),
      findsOneWidget,
    );
    expect(find.text('START GAME'), findsOneWidget);
    expect(find.text('RESUME'), findsNothing);

    final categories = controller.state.categories;
    final total = categories.fold(0, (sum, c) => sum + c.questionCount);
    expect(find.text('$total'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('2×'), findsOneWidget);
    for (final label in ['QUESTIONS', 'CATEGORIES', 'POWER-UPS']) {
      expect(find.text(label), findsOneWidget);
    }

    expect(find.text('THE CATEGORIES'), findsOneWidget);
    expect(find.text('TAP TO PREVIEW'), findsOneWidget);
    for (final (index, category) in categories.indexed) {
      expect(find.text('0${index + 1}'), findsOneWidget);
      expect(find.text(category.label.toUpperCase()), findsOneWidget);
      expect(find.bySemanticsLabel('Preview ${category.label}'), findsOne);
      final stripe = tester.widget<Stripe>(
        find.descendant(
          of: find.bySemanticsLabel('Preview ${category.label}'),
          matching: find.byType(Stripe),
        ),
      );
      expect(stripe.color, hexColor(category.color));
    }
    expect(find.text('PRIVACY'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('refreshes the question bank when shown', (tester) async {
    final bank = CountingBank();
    await showHome(tester, newController(bank: bank));

    expect(bank.refreshes, 1);
  });

  testWidgets('Start Game opens the roster', (tester) async {
    final controller = newController();
    await showHome(tester, controller);

    await tester.tap(find.text('START GAME'));
    await tester.pump();

    expect(controller.state.phase, GamePhase.teamSetup);
  });

  testWidgets('without a board, the numbers are dashes and Start waits', (
    tester,
  ) async {
    final controller = newController(bank: EmptyBank());
    await showHome(tester, controller);

    expect(find.text('—'), findsNWidgets(2));
    await tester.tap(find.text('START GAME'));
    await tester.pump();

    expect(controller.state.phase, GamePhase.home);
  });

  group('sheets', () {
    testWidgets('How to play opens the rules', (tester) async {
      await showHome(tester, newController());

      await tester.tap(find.text('HOW TO PLAY'));
      await tester.pumpAndSettle();

      expect(find.text('CALL YOUR SHOT'), findsOneWidget);
    });

    testWidgets('Privacy opens the privacy notes', (tester) async {
      await showHome(tester, newController());

      await tester.tap(find.text('PRIVACY'));
      await tester.pumpAndSettle();

      expect(find.text('YOUR PRIVACY'), findsOneWidget);
    });

    testWidgets('Privacy keeps its legacy size and answers taps above it', (
      tester,
    ) async {
      await showHome(tester, newController());
      final link = tester.getRect(
        find.ancestor(
          of: find.text('PRIVACY'),
          matching: find.byType(Pressable),
        ),
      );
      // `padding: 8px 12px` around one line of 10 pt mono, as on the web, so
      // the category rows above keep their legacy height.
      expect(link.height, lessThan(HoopsLayout.minTapTarget));

      // The footer's top padding belongs to the link.
      await tester.tapAt(link.topCenter - const Offset(0, 4));
      await tester.pumpAndSettle();

      expect(find.text('YOUR PRIVACY'), findsOneWidget);
    });

    testWidgets('each category row opens its preview', (tester) async {
      final controller = newController();
      await showHome(tester, controller);
      final history = controller.state.categories[1];

      await tester.tap(find.text('HISTORY'));
      await tester.pumpAndSettle();

      expect(find.text(history.description), findsOneWidget);
      expect(
        find.textContaining('${history.questionCount} questions'),
        findsOneWidget,
      );
    });
  });

  group('saved match', () {
    testWidgets('a match in progress offers Resume in place of the pitch', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final storage = savedMatch(matchInProgress());
      final controller = newController(storage: storage);
      await showHome(tester, controller);

      expect(find.bySemanticsLabel('Saved match'), findsOneWidget);
      expect(find.text('STILL ON THE CLOCK'), findsOneWidget);
      expect(find.text('1/14 PLAYED'), findsOneWidget);
      expect(find.text('THE ACES'), findsOneWidget);
      expect(find.text('3 : 0'), findsOneWidget);
      expect(find.text('THE GUARDS'), findsOneWidget);
      expect(find.text('RESUME'), findsOneWidget);
      expect(find.text('NEW GAME'), findsOneWidget);
      expect(find.text('START GAME'), findsNothing);
      expect(find.textContaining('Two teams.'), findsNothing);

      await tester.tap(find.text('RESUME'));
      await tester.pump();

      expect(controller.state.phase, GamePhase.playing);
      expect(controller.state.answeredSlots, hasLength(1));
      semantics.dispose();
    });

    testWidgets('a finished match offers its results', (tester) async {
      final controller = newController(storage: savedMatch(finishedMatch()));
      await showHome(tester, controller);

      expect(find.text('YOUR LAST GAME'), findsOneWidget);
      expect(find.text('14/14 PLAYED'), findsOneWidget);
      expect(find.text('RESULTS'), findsOneWidget);

      await tester.tap(find.text('RESULTS'));
      await tester.pump();

      expect(controller.state.phase, GamePhase.gameOver);
    });

    testWidgets('New Game goes to the roster', (tester) async {
      final controller = newController(storage: savedMatch(matchInProgress()));
      await showHome(tester, controller);

      await tester.tap(find.text('NEW GAME'));
      await tester.pump();

      expect(controller.state.phase, GamePhase.teamSetup);
    });

    testWidgets('short phones drop the season line to fit the card', (
      tester,
    ) async {
      await showHome(
        tester,
        newController(storage: savedMatch(matchInProgress())),
        size: iPhoneSE,
      );
      expect(find.text('SEASON 26 · VOL. 01'), findsNothing);
      final compact = tester.getSize(find.text('DROP')).height;

      await showHome(tester, newController(), size: iPhoneSE);
      expect(find.text('SEASON 26 · VOL. 01'), findsOneWidget);
      expect(tester.getSize(find.text('DROP')).height, greaterThan(compact));
    });

    testWidgets('larger text makes a phone short sooner: the season line '
        'goes even without a saved match', (tester) async {
      for (final (size, textScale, kept) in [
        (iPhoneSE, 1.0, true),
        (iPhoneSE, 19 / 17, false),
        (const Size(390, 844), 21 / 17, false),
        (const Size(390, 844), 19 / 17, true),
        (iPhone, 1.3, true),
      ]) {
        await showHome(
          tester,
          newController(),
          size: size,
          textScale: textScale,
        );
        expect(
          find.text('SEASON 26 · VOL. 01'),
          kept ? findsOneWidget : findsNothing,
          reason: '$size at $textScale',
        );
      }
    });

    testWidgets('tall phones keep the season line with a saved match', (
      tester,
    ) async {
      await showHome(
        tester,
        newController(storage: savedMatch(matchInProgress())),
      );

      expect(find.text('SEASON 26 · VOL. 01'), findsOneWidget);
    });

    testWidgets('long team names are cut short around the score', (
      tester,
    ) async {
      final state = matchInProgress();
      final storage = savedMatch(
        state.copyWith(
          teams: [
            state.teams[0].copyWith(name: 'Extraordinarily Long Name'),
            state.teams[1],
          ],
        ),
      );
      await showHome(tester, newController(storage: storage), size: iPhoneSE);

      final name = find.text('EXTRAORDINARILY LONG NAME');
      expect(tester.widget<Text>(name).maxLines, 1);
      expect(
        tester.getRect(name).right,
        lessThan(tester.getRect(find.text('3 : 0')).left),
      );
    });
  });

  testWidgets('a storage problem shows its warning, which VoiceOver '
      'announces', (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = newController(storage: FullStorage());
    controller
      ..dispatch(const StartSetup())
      ..dispatch(const StartGame())
      ..dispatch(const GoHome());
    await showHome(tester, controller);

    expect(find.text(storageWarningMessage), findsOneWidget);
    // Legacy Home gave it role="status".
    expect(
      tester.getSemantics(find.byType(Notice)),
      isSemantics(label: storageWarningMessage, isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('the sound toggle mutes and unmutes', (tester) async {
    final semantics = tester.ensureSemantics();
    await showHome(tester, newController());

    await tester.tap(find.bySemanticsLabel('Turn sound off'));
    await tester.pump();
    expect(Sfx.instance.isMuted, isTrue);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Turn sound on')),
      isSemantics(label: 'Turn sound on', isButton: true, isSelected: false),
    );

    await tester.tap(find.bySemanticsLabel('Turn sound on'));
    await tester.pump();
    expect(Sfx.instance.isMuted, isFalse);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Turn sound off')),
      isSemantics(label: 'Turn sound off', isButton: true, isSelected: true),
    );
    semantics.dispose();
  });

  testWidgets('category rows share the height left, 36 to 64 pt each', (
    tester,
  ) async {
    final controller = newController();
    await showHome(tester, controller);

    for (final category in controller.state.categories) {
      final row = find.ancestor(
        of: find.text(category.label.toUpperCase()),
        matching: find.byType(Pressable),
      );
      expect(
        tester.getSize(row).height,
        inInclusiveRange(36, 64),
        reason: category.label,
      );
    }
    // Everything fits on the 6.9-inch iPhone, privacy link included.
    expect(
      tester.getRect(find.text('PRIVACY')).bottom,
      lessThanOrEqualTo(iPhone.height - 34),
    );
  });

  testWidgets('lays out from iPhone SE to iPad landscape', (tester) async {
    for (final saved in [false, true]) {
      for (final size in [
        iPhoneSE,
        iPhone,
        const Size(820, 1180),
        const Size(1180, 820),
      ]) {
        final storage = saved ? savedMatch(matchInProgress()) : null;
        await showHome(tester, newController(storage: storage), size: size);
        final title = tester.getRect(find.text('DROP'));
        expect(
          title.left,
          (size.width - HoopsLayout.maxShellWidth).clamp(0, double.infinity) /
                  2 +
              HoopsLayout.gutter,
          reason: 'the column is centred at $size',
        );
      }
    }
  });

  testWidgets('at the largest text size the app allows, the way in stays on '
      'screen and the rest scrolls into view', (tester) async {
    await showHome(
      tester,
      newController(storage: savedMatch(matchInProgress())),
      size: iPhoneSE,
      textScale: 2,
    );

    // No scrolling needed to carry on or start over.
    for (final label in ['RESUME', 'NEW GAME']) {
      expect(
        tester.getRect(find.text(label)).bottom,
        lessThanOrEqualTo(iPhoneSE.height - 34),
        reason: label,
      );
      expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
    }
    await tester.ensureVisible(find.text('PRIVACY'));
    await tester.pumpAndSettle();
    expect(find.text('PRIVACY').hitTestable(), findsOneWidget);
  });

  // 320 pt: the iPhone SE (1st generation), an SE or mini with Display
  // Zoom, iPad Slide Over.
  for (final textScale in [1.0, 19 / 17, 1.3]) {
    testWidgets('on a 320 pt screen at ${(textScale * 100).round()} % text, '
        'the stat labels never break mid-word', (tester) async {
      await showHome(
        tester,
        newController(),
        size: const Size(320, 568),
        textScale: textScale,
      );

      for (final label in ['QUESTIONS', 'CATEGORIES', 'POWER-UPS']) {
        expect(lineCount(tester, find.text(label)), 1, reason: label);
        final column = tester.getRect(
          find
              .ancestor(of: find.text(label), matching: find.byType(Column))
              .first,
        );
        final shown = tester.getRect(find.text(label));
        expect(shown.left, greaterThanOrEqualTo(column.left - 0.01));
        expect(shown.right, lessThanOrEqualTo(column.right + 0.01));
      }
    });
  }
}
