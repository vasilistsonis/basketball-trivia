import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/app.dart';
import 'package:hoops_trivia/game/models.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/screens/info_sheet.dart';
import 'package:hoops_trivia/ui/ui.dart';

import '../native/native_test_utils.dart';
import '../ui/harness.dart';

/// Opens the [view] sheet from a plain page and lets it settle, with
/// [textScale] as the player's text size, applied the way the app applies
/// it ([DynamicType]).
Future<void> openSheet(
  WidgetTester tester,
  InfoView view, {
  GameCategory? category,
  Size size = iPhone,
  double textScale = 1,
}) async {
  useScreen(tester, size: size);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  // A fresh app each time, so no sheet is left over from a previous call.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    // Above the app's navigator, as in the app, so the sheet's text scales.
    DynamicType(
      child: app(
        Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () => showInfoSheet(context, view, category: category),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder richText(String text) => find.text(text, findRichText: true);

/// How many lines [text] lays out on.
int lineCount(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(text);
  final length = paragraph.text.toPlainText().length;
  return {
    for (final box in paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: length),
    ))
      box.top,
  }.length;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
  });

  final geography = bankCategories().firstWhere(
    (category) => category.id == CategoryId.geography,
  );

  group('How to play', () {
    testWidgets('lists the five steps, the timeout note and the button', (
      tester,
    ) async {
      await openSheet(tester, InfoView.rules);

      expect(find.text('HOW TO PLAY'), findsOneWidget);
      for (final heading in [
        'PICK YOUR SIDES',
        'CALL YOUR SHOT',
        'SCORE',
        'POWER-UPS',
        'FINAL BUZZER',
      ]) {
        expect(find.text(heading), findsOneWidget, reason: heading);
      }
      for (final number in ['1.', '2.', '3.', '4.', '5.']) {
        expect(find.text(number), findsOneWidget);
      }
      expect(
        richText(
          'Name two teams. Team 1 starts; turns alternate after every '
          'answer.',
        ),
        findsOneWidget,
      );
      expect(
        richText(
          'Right answer: the tile’s points. Wrong answer: zero, nothing taken '
          'away.',
        ),
        findsOneWidget,
      );
      expect(
        richText(
          'One of each per team, one per question. Double Up doubles the '
          'points. Fifty Fifty removes two wrong answers for half points, '
          'rounded up.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Need a timeout? Pause, then Save & Exit. Your match waits on this '
          'device.',
        ),
        findsOneWidget,
      );
      expect(find.text('GOT IT. LET’S PLAY.'), findsOneWidget);
    });

    testWidgets('the step names are headings for VoiceOver', (tester) async {
      final semantics = tester.ensureSemantics();
      await openSheet(tester, InfoView.rules);

      expect(
        tester.getSemantics(find.text('CALL YOUR SHOT')),
        isSemantics(label: 'Call your shot', isHeader: true),
      );
      semantics.dispose();
    });

    testWidgets('drops the note on short phones so it fits one screen', (
      tester,
    ) async {
      await openSheet(tester, InfoView.rules, size: iPhoneSE);

      expect(find.textContaining('Need a timeout?'), findsNothing);
      expect(find.text('FINAL BUZZER'), findsOneWidget);
      expect(find.text('GOT IT. LET’S PLAY.'), findsOneWidget);
    });

    testWidgets('the button closes the sheet', (tester) async {
      await openSheet(tester, InfoView.rules);

      await tester.tap(find.text('GOT IT. LET’S PLAY.'));
      await tester.pumpAndSettle();

      expect(find.text('HOW TO PLAY'), findsNothing);
    });
  });

  group('Privacy', () {
    testWidgets('describes what the native app keeps and sends', (
      tester,
    ) async {
      await openSheet(tester, InfoView.privacy);

      expect(find.text('YOUR PRIVACY'), findsOneWidget);
      for (final heading in [
        'YOUR GAME STAYS ON YOUR DEVICE',
        'QUESTIONS AND CONNECTIONS',
        'NO ADVERTISING OR TRACKING',
        'SHARING IS YOUR CHOICE',
      ]) {
        expect(find.text(heading), findsOneWidget, reason: heading);
      }
      expect(
        find.text(
          'Hoops Trivia is a game you share with the people beside you. You '
          'do not need an account to play.',
        ),
        findsOneWidget,
      );
      expect(
        richText(
          'Team names, scores, and game progress are saved in this app’s '
          'storage on this device so you can resume a game. The app does '
          'not upload them to a server.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('local storage'), findsNothing);
      expect(
        find.textContaining(
          'request questions from Supabase',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('images from their hosts', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'does not include advertising, analytics, or cross-app tracking',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'shared only when you choose the share action',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.textContaining('available offline'), findsOneWidget);
    });

    final policyLink = find.text('READ THE FULL PRIVACY POLICY');

    testWidgets('ends with a link to the full policy, after the note', (
      tester,
    ) async {
      await openSheet(tester, InfoView.privacy);

      expect(policyLink, findsOneWidget);
      final note = tester.getRect(find.textContaining('available offline'));
      final link = tester.getRect(policyLink);
      final done = tester.getRect(find.text('DONE'));
      expect(link.top, greaterThan(note.bottom));
      expect(link.bottom, lessThan(done.top));
    });

    testWidgets('the link opens the full policy outside the app', (
      tester,
    ) async {
      simulateNativeLayer();
      final calls = mockNativeMethods(
        (call) async => call.method == 'openUrl' ? true : null,
      );
      await openSheet(tester, InfoView.privacy);

      await tester.ensureVisible(policyLink);
      await tester.pumpAndSettle();
      await tester.tap(policyLink);
      await tester.pumpAndSettle();

      expect(
        [
          for (final call in calls)
            if (call.method == 'openUrl') call.arguments,
        ],
        ['https://hoopstrivia.com/privacy.html'],
      );
      // The sheet is still there on the way back from Safari.
      expect(find.text('YOUR PRIVACY'), findsOneWidget);
    });

    testWidgets('without the native layer the link does nothing', (
      tester,
    ) async {
      final calls = mockNativeMethods((_) async => true);
      await openSheet(tester, InfoView.privacy);

      await tester.ensureVisible(policyLink);
      await tester.pumpAndSettle();
      await tester.tap(policyLink);
      await tester.pumpAndSettle();

      expect(calls, isEmpty);
      expect(find.text('YOUR PRIVACY'), findsOneWidget);
    });

    testWidgets('the link is a link for VoiceOver, with a 44 pt tap target', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openSheet(tester, InfoView.privacy);

      expect(
        tester.getSemantics(
          find.bySemanticsLabel('Read the full privacy policy'),
        ),
        isSemantics(
          label: 'Read the full privacy policy',
          isLink: true,
          isButton: false,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      final target = tester.getRect(
        find.ancestor(of: policyLink, matching: find.byType(Pressable)),
      );
      expect(target.height, greaterThanOrEqualTo(HoopsLayout.minTapTarget));
      expect(target.width, greaterThanOrEqualTo(HoopsLayout.minTapTarget));
      semantics.dispose();
    });

    testWidgets('the link is the Privacy Policy URL of the App Store '
        'listing', (tester) async {
      expect(privacyPolicyUrl, 'https://hoopstrivia.com/privacy.html');
      expect(
        File('appstore/listing.md').readAsStringSync(),
        contains('- Privacy Policy URL: $privacyPolicyUrl\n'),
      );
    });

    testWidgets('lays out from a 320 pt phone to an iPad, up to the largest '
        'text, the link on one line', (tester) async {
      for (final size in [
        const Size(320, 568),
        iPhoneSE,
        iPhone,
        const Size(820, 1180),
      ]) {
        for (final textScale in [1.0, 19 / 17, DynamicType.maxBodyScale]) {
          final reason = '$size at ${(textScale * 100).round()} % text';
          await openSheet(
            tester,
            InfoView.privacy,
            size: size,
            textScale: textScale,
          );
          expect(tester.takeException(), isNull, reason: reason);

          await tester.ensureVisible(policyLink);
          await tester.pumpAndSettle();
          expect(lineCount(tester, policyLink), 1, reason: reason);
          // Inside the sheet's column: as wide as Done at most.
          final link = tester.getRect(
            find.ancestor(of: policyLink, matching: find.byType(Pressable)),
          );
          final done = tester.getRect(find.byType(PrimaryButton));
          expect(link.left, greaterThanOrEqualTo(done.left), reason: reason);
          expect(link.right, lessThanOrEqualTo(done.right), reason: reason);
          expect(policyLink.hitTestable(), findsOneWidget, reason: reason);

          await tester.ensureVisible(find.text('DONE'));
          await tester.pumpAndSettle();
          expect(
            find.text('DONE').hitTestable(),
            findsOneWidget,
            reason: reason,
          );
        }
      }
    });

    testWidgets('Done closes it', (tester) async {
      await openSheet(tester, InfoView.privacy);

      await tester.ensureVisible(find.text('DONE'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('DONE'));
      await tester.pumpAndSettle();

      expect(find.text('YOUR PRIVACY'), findsNothing);
    });
  });

  group('Category preview', () {
    testWidgets('shows the icon, description, tip and question count', (
      tester,
    ) async {
      await openSheet(tester, InfoView.category, category: geography);

      expect(find.text('GEOGRAPHY'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is HoopsIconView &&
              widget.icon == HoopsIcon.globe &&
              widget.size == 36 &&
              widget.color == hexColor(geography.color),
        ),
        findsOneWidget,
      );
      expect(find.text(geography.description), findsOneWidget);
      expect(
        find.text(
          'Think home courts, host cities, and the places behind '
          'basketball’s biggest teams.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          '${geography.questionCount} questions in this category. Each '
          'points tile draws a question from its pool when you play.',
        ),
        findsOneWidget,
      );
      expect(find.text('DONE'), findsOneWidget);
    });

    testWidgets('groups thousands in the question count', (tester) async {
      await openSheet(
        tester,
        InfoView.category,
        category: geography.copyWith(questionCount: 12345),
      );

      expect(
        find.textContaining('12,345 questions in this category.'),
        findsOneWidget,
      );
    });

    testWidgets('every category has its own tip', (tester) async {
      final tips = {
        CategoryId.history:
            'Put your knowledge of champions, records, '
            'awards, and memorable seasons to the test.',
        CategoryId.logo:
            'Recognize the teams behind the crests, colors, and visual clues.',
        CategoryId.guessWhosMissing:
            'Read the lineup and find the player who completes the five.',
        CategoryId.guessThePlayer:
            'Follow the career clues, clubs, and '
            'achievements to name the player.',
      };
      for (final MapEntry(key: id, value: tip) in tips.entries) {
        final category = bankCategories().firstWhere((c) => c.id == id);
        await openSheet(tester, InfoView.category, category: category);
        expect(find.text(tip), findsOneWidget, reason: id.id);
      }
    });

    testWidgets('without a category it invites a pick', (tester) async {
      await openSheet(tester, InfoView.category);

      expect(find.text('THE CATEGORIES'), findsOneWidget);
      expect(
        find.text('Pick a category to explore its questions.'),
        findsOneWidget,
      );
    });

    testWidgets('the close button dismisses it', (tester) async {
      await openSheet(tester, InfoView.category, category: geography);

      await tester.tap(find.bySemanticsLabel('Close Geography'));
      await tester.pumpAndSettle();

      expect(find.text('GEOGRAPHY'), findsNothing);
    });
  });

  testWidgets('sheets stay a centred column from iPhone SE to iPad landscape', (
    tester,
  ) async {
    for (final size in [
      iPhoneSE,
      iPhone,
      const Size(820, 1180),
      const Size(1180, 820),
    ]) {
      for (final view in InfoView.values) {
        await openSheet(tester, view, category: geography, size: size);
        final button = tester.getRect(find.byType(PrimaryButton));
        expect(
          button.width,
          lessThanOrEqualTo(HoopsLayout.maxSheetWidth - 2 * HoopsLayout.gutter),
          reason: '$view at $size',
        );
      }
    }
  });
}
