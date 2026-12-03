import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';
import 'package:hoops_trivia/game/saved_game.dart';
import 'package:hoops_trivia/screens/team_setup_screen.dart';
import 'package:hoops_trivia/ui/ui.dart';

import '../game/helpers.dart';
import '../ui/harness.dart';

const keyboardHeight = 336.0;

Future<GameController> showSetup(
  WidgetTester tester, {
  GameStorage? storage,
  Size size = iPhone,
}) async {
  // The iPhone SE has a 20 pt status bar and no home indicator.
  final se = size == iPhoneSE;
  useScreen(tester, size: size, top: se ? 20 : 62, bottom: se ? 0 : 34);
  final store = storage ?? MemoryGameStorage();
  final controller = GameController(
    bank: QuestionBankClient(storage: store),
    storage: store,
  )..dispatch(const StartSetup());
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    app(GameScope(controller: controller, child: const TeamSetupScreen())),
  );
  await tester.pumpAndSettle();
  return controller;
}

Finder field(int team) => find.byType(CupertinoTextField).at(team);

Finder swatch(String label) => find.byWidgetPredicate(
  (widget) => widget is Pressable && widget.semanticLabel == label,
);

Finder get tipOff => find.text('TIP OFF · 14 QUESTIONS');

/// What the name field draws, as opposed to the text it holds.
String shownName(WidgetTester tester, int team) =>
    tester
        .state<EditableTextState>(
          find.descendant(of: field(team), matching: find.byType(EditableText)),
        )
        .renderEditable
        .text
        ?.toPlainText(includeSemanticsLabels: false) ??
    '';

/// What [team]'s name field holds.
TextEditingValue nameOf(WidgetTester tester, int team) =>
    tester.widget<CupertinoTextField>(field(team)).controller!.value;

/// Sends the focused field an edit the way the iOS keyboard does: [text]
/// with the caret at [caret], then [rest] after it.
Future<void> edit(
  WidgetTester tester,
  String text, {
  int? caret,
  String rest = '',
}) async {
  tester.testTextInput.updateEditingValue(
    TextEditingValue(
      text: '$text$rest',
      selection: TextSelection.collapsed(offset: caret ?? text.length),
    ),
  );
  await tester.pump();
}

bool hasFocus(WidgetTester tester, int team) =>
    tester.widget<CupertinoTextField>(field(team)).focusNode?.hasFocus ?? false;

/// Focuses a name field and brings up the keyboard. The caret blinks from
/// here on, so the test pumps fixed durations instead of settling.
Future<void> focusName(WidgetTester tester, int team) async {
  await tester.tap(field(team));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
  });

  testWidgets('shows the roster: heading, two team cards and Tip Off', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await showSetup(tester);

    expect(find.text('← BACK'), findsOneWidget);
    expect(find.text('HOOPS TRIVIA'), findsOneWidget);
    expect(find.text('STEP 01 / 02 — ROSTER'), findsOneWidget);
    expect(find.text('PICK\nYOUR SIDES.'), findsOneWidget);
    expect(find.text('TEAM 01'), findsOneWidget);
    expect(find.text('TEAM 02'), findsOneWidget);
    expect(find.text('CAPTAIN · PICK A NAME'), findsNWidgets(2));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.bySemanticsLabel('Team 1 name'), findsOneWidget);
    expect(find.bySemanticsLabel('Team 2 name'), findsOneWidget);
    expect(shownName(tester, 0), 'TEAM 1');
    expect(shownName(tester, 1), 'TEAM 2');
    expect(tipOff, findsOneWidget);
    expect(find.textContaining('replaces your saved match'), findsNothing);

    for (final team in [1, 2]) {
      for (final color in teamColors) {
        final label = 'Team $team colour: ${color.name}';
        final selected = color.hex == defaultTeams[team - 1].color;
        expect(
          tester.getSemantics(swatch(label)),
          isSemantics(label: label, isButton: true, isSelected: selected),
          reason: label,
        );
      }
    }
    semantics.dispose();
  });

  testWidgets('the name fields are native iOS text inputs for team names', (
    tester,
  ) async {
    await showSetup(tester);

    final input = tester.widget<CupertinoTextField>(field(0));
    expect(input.placeholder, 'TEAM NAME');
    expect(input.textCapitalization, TextCapitalization.characters);
    expect(input.autocorrect, isFalse);
    expect(input.enableSuggestions, isFalse);
    expect(input.textInputAction, TextInputAction.done);
    expect(input.keyboardAppearance, Brightness.light);
    expect(input.inputFormatters, hasLength(1));
  });

  testWidgets('names keep their typed case and are drawn in capitals', (
    tester,
  ) async {
    await showSetup(tester);

    await tester.enterText(field(0), 'Dime Squad');
    await tester.pump();

    expect(
      tester.widget<CupertinoTextField>(field(0)).controller?.text,
      'Dime Squad',
    );
    expect(shownName(tester, 0), 'DIME SQUAD');
  });

  testWidgets('a name stops at 16 characters', (tester) async {
    await showSetup(tester);

    await tester.enterText(field(0), 'Twenty characters!!!');
    await tester.pump();

    expect(nameOf(tester, 0).text, 'Twenty character');
  });

  // The legacy `<input maxLength={16}>` counted UTF-16 code units, as
  // WebKit does, and never split a character.
  group('16 characters as WebKit counts them', () {
    const ball = '🏀', flag = '🇬🇷', grin = '😀';
    const family = '👨‍👩‍👧‍👦';

    for (final (typed, held) in [
      ('A${ball * 15}', 'A${ball * 7}'),
      ('${grin * 15}1', grin * 8),
      (flag * 20, flag * 4),
      ('${family * 2}AB', family),
      ('Dime Squad $ball$ball', 'Dime Squad $ball$ball'),
    ]) {
      testWidgets('"$typed" is held as "$held"', (tester) async {
        await showSetup(tester);

        await tester.enterText(field(0), typed);
        await tester.pump();

        expect(nameOf(tester, 0).text, held);
        expect(held.length, lessThanOrEqualTo(16));
      });
    }

    testWidgets('a full field takes no more, wherever the caret is', (
      tester,
    ) async {
      await showSetup(tester);
      await focusName(tester, 0);
      await edit(tester, 'Sixteen Letters!', caret: 3);

      await edit(tester, 'SixX', caret: 4, rest: 'teen Letters!');

      expect(nameOf(tester, 0).text, 'Sixteen Letters!');
      expect(
        nameOf(tester, 0).selection,
        const TextSelection.collapsed(offset: 3),
      );
    });

    testWidgets('text pasted in the middle keeps what fits and nothing after '
        'it is lost', (tester) async {
      await showSetup(tester);
      await focusName(tester, 0);
      await edit(tester, 'Dime Squads', caret: 4);

      // Five units of room: two basketballs fit, the third doesn't.
      await edit(tester, 'Dime$ball$ball${ball}X', caret: 11, rest: ' Squads');

      expect(nameOf(tester, 0).text, 'Dime$ball$ball Squads');
      expect(
        nameOf(tester, 0).selection,
        const TextSelection.collapsed(offset: 8),
      );
    });

    testWidgets('text being composed counts once it is committed', (
      tester,
    ) async {
      await showSetup(tester);
      await focusName(tester, 0);
      await edit(tester, '');
      const long = 'あいうえおかきくけこさしすせそたち';
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: long,
          selection: TextSelection.collapsed(offset: long.length),
          composing: TextRange(start: 0, end: long.length),
        ),
      );
      await tester.pump();
      expect(nameOf(tester, 0).text, long, reason: 'still composing');

      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: long,
          selection: TextSelection.collapsed(offset: long.length),
        ),
      );
      await tester.pump();
      expect(nameOf(tester, 0).text, long.substring(0, 16));
    });

    testWidgets('text composed in the middle keeps what fits once committed, '
        'and nothing after it is lost', (tester) async {
      await showSetup(tester);
      await focusName(tester, 0);
      await edit(tester, 'Dime Squads', caret: 4);

      // Kana composed after "Dime": eight of them, with room for five.
      const kana = 'あいうえおかきく';
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Dime$kana Squads',
          selection: TextSelection.collapsed(offset: 12),
          composing: TextRange(start: 4, end: 12),
        ),
      );
      await tester.pump();
      expect(nameOf(tester, 0).text, 'Dime$kana Squads');

      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Dime$kana Squads',
          selection: TextSelection.collapsed(offset: 12),
        ),
      );
      await tester.pump();
      expect(nameOf(tester, 0).text, 'Dimeあいうえお Squads');
      expect(
        nameOf(tester, 0).selection,
        const TextSelection.collapsed(offset: 9),
      );
    });

    testWidgets('two names alike in their first 16 units clash, as they '
        'did on the web', (tester) async {
      final controller = await showSetup(tester);

      await tester.enterText(field(0), '${grin * 15}1');
      await tester.enterText(field(1), '${grin * 15}2');
      await tester.tap(tipOff);
      await tester.pump();

      expect(controller.state.phase, GamePhase.teamSetup);
      expect(find.text(sameNameMessage), findsOneWidget);
    });

    testWidgets('a name of emoji is saved whole', (tester) async {
      final controller = await showSetup(tester);

      await tester.enterText(field(0), 'A${ball * 15}');
      await tester.tap(tipOff);
      await tester.pump();

      expect(controller.state.phase, GamePhase.playing);
      final name = controller.state.teams.first.name;
      expect(name, 'A${ball * 7}');
      expect(name.characters.last, ball);
    });
  });

  testWidgets('VoiceOver reads the name as typed while it is drawn in '
      'capitals', (tester) async {
    final semantics = tester.ensureSemantics();
    await showSetup(tester);
    expect(shownName(tester, 0), 'TEAM 1');
    expect(
      tester.getSemantics(find.bySemanticsLabel('Team 1 name')).value,
      'Team 1',
    );

    // Mid-composition too, where the text is drawn in three parts.
    await focusName(tester, 1);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'Dime Squad',
        selection: TextSelection.collapsed(offset: 10),
        composing: TextRange(start: 5, end: 10),
      ),
    );
    await tester.pump();
    expect(shownName(tester, 1), 'DIME SQUAD');
    expect(
      tester.getSemantics(find.bySemanticsLabel('Team 2 name')).value,
      'Dime Squad',
    );
    semantics.dispose();
  });

  testWidgets('Tip Off saves the teams and starts the match', (tester) async {
    final controller = await showSetup(tester);

    await tester.enterText(field(0), '  Dime Squad ');
    await tester.enterText(field(1), 'Bucket Getters');
    await tester.tap(swatch('Team 1 colour: Court Green'));
    await tester.tap(swatch('Team 2 colour: Crimson'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(tipOff);
    await tester.pump();

    final state = controller.state;
    expect(state.phase, GamePhase.playing);
    expect(state.gameId, isNotNull);
    expect(state.teams, const [
      Team(name: 'Dime Squad', color: '#10523A', score: 0),
      Team(name: 'Bucket Getters', color: '#B5311A', score: 0),
    ]);
    expect(hasFocus(tester, 0) || hasFocus(tester, 1), isFalse);
  });

  testWidgets('blank names become Team 1 and Team 2', (tester) async {
    final controller = await showSetup(tester);

    await tester.enterText(field(0), '   ');
    await tester.enterText(field(1), '');
    await tester.tap(tipOff);
    await tester.pump();

    expect(controller.state.phase, GamePhase.playing);
    expect(
      [for (final team in controller.state.teams) team.name],
      ['Team 1', 'Team 2'],
    );
  });

  group('same names', () {
    testWidgets('are refused whatever their case and spacing', (tester) async {
      final controller = await showSetup(tester);

      await tester.enterText(field(0), 'Dime Squad');
      await tester.enterText(field(1), ' DIME squad ');
      await tester.tap(tipOff);
      await tester.pump();

      expect(controller.state.phase, GamePhase.teamSetup);
      expect(find.text(sameNameMessage), findsOneWidget);
    });

    for (final (home, away) in [('Άρης', 'ΆΡΗΣ'), ('Αρης', 'ΑΡΗΣ')]) {
      testWidgets('$home and $away clash: a final sigma is still a sigma', (
        tester,
      ) async {
        final controller = await showSetup(tester);

        await tester.enterText(field(0), home);
        await tester.enterText(field(1), away);
        await tester.tap(tipOff);
        await tester.pump();

        expect(controller.state.phase, GamePhase.teamSetup);
        expect(find.text(sameNameMessage), findsOneWidget);
      });
    }

    testWidgets('two blank names clash as Team 1 and Team 2 do not', (
      tester,
    ) async {
      final controller = await showSetup(tester);

      await tester.enterText(field(0), 'Team 2');
      await tester.enterText(field(1), '');
      await tester.tap(tipOff);
      await tester.pump();

      expect(controller.state.phase, GamePhase.teamSetup);
      expect(find.text(sameNameMessage), findsOneWidget);
    });

    testWidgets('editing a name clears the message', (tester) async {
      await showSetup(tester);
      await tester.enterText(field(0), 'Aces');
      await tester.enterText(field(1), 'aces');
      await tester.tap(tipOff);
      await tester.pump();
      expect(find.text(sameNameMessage), findsOneWidget);

      await tester.enterText(field(1), 'Guards');
      await tester.pump();

      expect(find.text(sameNameMessage), findsNothing);
    });

    testWidgets('picking a colour clears the message', (tester) async {
      await showSetup(tester);
      await tester.enterText(field(0), 'Aces');
      await tester.enterText(field(1), 'Aces');
      await tester.tap(tipOff);
      await tester.pump();

      await tester.tap(swatch('Team 2 colour: Crimson'));
      await tester.pump();

      expect(find.text(sameNameMessage), findsNothing);
    });
  });

  group('saved match', () {
    MemoryGameStorage withSavedMatch() {
      final storage = MemoryGameStorage();
      final snapshot =
          createSavedGame(startGame()) ?? fail('Not a saveable match');
      expect(writeSavedGame(storage, snapshot), isTrue);
      return storage;
    }

    testWidgets('warns that Tip Off replaces it', (tester) async {
      await showSetup(tester, storage: withSavedMatch());

      expect(
        find.text('Tip off starts a fresh game and replaces your saved match.'),
        findsOneWidget,
      );
    });

    testWidgets('the name error takes the warning’s place', (tester) async {
      await showSetup(tester, storage: withSavedMatch());
      await tester.enterText(field(1), 'Team 1');
      await tester.tap(tipOff);
      await tester.pump();

      expect(find.text(sameNameMessage), findsOneWidget);
      expect(find.textContaining('replaces your saved match'), findsNothing);
    });
  });

  testWidgets('a swatch recolours the jersey and shows as selected', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await showSetup(tester);

    await tester.tap(swatch('Team 1 colour: Leather Brown'));
    await tester.pumpAndSettle();

    final jersey = tester.widget<Container>(
      find.ancestor(of: find.text('1'), matching: find.byType(Container)).first,
    );
    expect((jersey.decoration as BoxDecoration?)?.color, hexColor('#6B4E2E'));
    expect(
      tester.getSemantics(swatch('Team 1 colour: Leather Brown')),
      isSemantics(isSelected: true, isButton: true),
    );
    expect(
      tester.getSemantics(swatch('Team 1 colour: Orange')),
      isSemantics(isSelected: false, isButton: true),
    );
    semantics.dispose();
  });

  testWidgets('swatches answer taps 9 pt beyond their edges', (tester) async {
    await showSetup(tester);
    final crimson = tester.getRect(swatch('Team 1 colour: Crimson'));

    // Above the swatch, in the card's padding.
    await tester.tapAt(Offset(crimson.center.dx, crimson.top - 8));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getSemantics(swatch('Team 1 colour: Crimson')),
      isSemantics(isSelected: true, isButton: true),
    );

    // In the gap beside it: the nearer swatch takes the tap.
    final navy = tester.getRect(swatch('Team 1 colour: Navy Blue'));
    await tester.tapAt(Offset(navy.right - 2, navy.center.dy));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getSemantics(swatch('Team 1 colour: Navy Blue')),
      isSemantics(isSelected: true, isButton: true),
    );
  });

  group('keyboard', () {
    testWidgets('Done puts it away', (tester) async {
      await showSetup(tester);
      await focusName(tester, 0);
      expect(hasFocus(tester, 0), isTrue);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(hasFocus(tester, 0), isFalse);
    });

    testWidgets('a tap outside the fields puts it away', (tester) async {
      await showSetup(tester);
      await focusName(tester, 1);

      await tester.tap(find.text('CAPTAIN · PICK A NAME').first);
      await tester.pump();

      expect(hasFocus(tester, 1), isFalse);
    });

    testWidgets('a tap on the field keeps it', (tester) async {
      await showSetup(tester);
      await focusName(tester, 0);

      await tester.tap(field(0));
      await tester.pump(const Duration(milliseconds: 300));

      expect(hasFocus(tester, 0), isTrue);
    });

    testWidgets('never covers the field being edited or Tip Off', (
      tester,
    ) async {
      await showSetup(tester, size: iPhoneSE);
      await focusName(tester, 1);
      tester.view
        ..viewInsets = const FakeViewPadding(bottom: keyboardHeight * 3)
        ..padding = const FakeViewPadding(top: 20 * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final visibleBottom = iPhoneSE.height - keyboardHeight;
      final name = tester.getRect(field(1));
      expect(name.top, greaterThanOrEqualTo(20));
      expect(name.bottom, lessThanOrEqualTo(visibleBottom));

      await tester.ensureVisible(tipOff);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getRect(tipOff).bottom, lessThanOrEqualTo(visibleBottom));
      expect(tipOff.hitTestable(), findsOneWidget);
    });
  });

  testWidgets('Back returns home and puts the keyboard away', (tester) async {
    final controller = await showSetup(tester);
    await focusName(tester, 0);

    await tester.tap(find.text('← BACK'));
    await tester.pump();

    expect(controller.state.phase, GamePhase.home);
    expect(hasFocus(tester, 0), isFalse);
  });

  group('layout', () {
    testWidgets('cards grow to 240 pt and Tip Off sits at the bottom', (
      tester,
    ) async {
      await showSetup(tester);

      for (final number in ['TEAM 01', 'TEAM 02']) {
        final card = find
            .ancestor(of: find.text(number), matching: find.byType(Container))
            .last;
        expect(tester.getSize(card).height, 240, reason: number);
      }
      // 34 pt home indicator and the shell's 12 pt below the button.
      final button = find.ancestor(
        of: tipOff,
        matching: find.byType(PrimaryButton),
      );
      expect(
        tester.getRect(button).bottom,
        moreOrLessEquals(iPhone.height - 34 - 12),
      );
    });

    testWidgets('fits from iPhone SE to iPad landscape', (tester) async {
      for (final size in [
        iPhoneSE,
        iPhone,
        const Size(820, 1180),
        const Size(1180, 820),
      ]) {
        await showSetup(tester, size: size);
        final button = tester.getRect(
          find.ancestor(of: tipOff, matching: find.byType(PrimaryButton)),
        );
        final bottomInset = size == iPhoneSE ? 0 : 34;
        expect(
          button.bottom,
          moreOrLessEquals(size.height - bottomInset - 12),
          reason: 'no scrolling needed at $size',
        );
        expect(
          button.width,
          lessThanOrEqualTo(HoopsLayout.maxShellWidth - 2 * HoopsLayout.gutter),
          reason: 'a centred column at $size',
        );
      }
    });
  });
}
