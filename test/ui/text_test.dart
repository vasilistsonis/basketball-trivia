import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

TextStyle? styleOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style;

void main() {
  setUpAll(loadFonts);

  group('DisplayText', () {
    testWidgets(
      'Anton caps at the tight display leading; VoiceOver reads it as written',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          page(const DisplayText('Pick your sides.', size: 54, header: true)),
        );
        expect(find.text('PICK YOUR SIDES.'), findsOneWidget);
        final style = styleOf(tester, 'PICK YOUR SIDES.');
        expect(style?.fontFamily, HoopsType.displayFamily);
        expect(style?.height, 0.86);
        expect(style?.letterSpacing, closeTo(-0.54, 1e-9));
        expect(
          tester.getSemantics(find.byType(DisplayText)),
          matchesSemantics(
            label: 'Pick your sides.',
            isHeader: true,
            textDirection: TextDirection.ltr,
          ),
        );
        semantics.dispose();
      },
    );

    testWidgets('not a header unless asked', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(page(const DisplayText('Final', size: 30)));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Final')),
        isNot(isSemantics(isHeader: true)),
      );
      semantics.dispose();
    });

    testWidgets('tabular figures and a line limit for scores', (tester) async {
      await tester.pumpWidget(
        page(const DisplayText('12', size: 46, tabular: true, maxLines: 1)),
      );
      final text = tester.widget<Text>(find.text('12'));
      expect(text.style?.fontFeatures, [const FontFeature.tabularFigures()]);
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
    });
  });

  group('MonoText', () {
    testWidgets('10 pt Plex Mono caps, 0.12 em, ink-3', (tester) async {
      await tester.pumpWidget(page(const MonoText('Q 3 / 20')));
      final style = styleOf(tester, 'Q 3 / 20');
      expect(style?.fontFamily, HoopsType.monoFamily);
      expect(style?.fontSize, 10);
      expect(style?.letterSpacing, closeTo(1.2, 1e-9));
      expect(style?.color, HoopsColors.ink3);
      expect(find.bySemanticsLabel('Q 3 / 20'), findsOneWidget);
    });

    testWidgets('uppercases what it is given', (tester) async {
      await tester.pumpWidget(
        page(
          const MonoText(
            'Final · 20/20',
            color: HoopsColors.white,
            weight: FontWeight.w700,
          ),
        ),
      );
      final style = styleOf(tester, 'FINAL · 20/20');
      expect(style?.color, HoopsColors.white);
      expect(style?.fontWeight, FontWeight.w700);
    });
  });

  group('LabelText', () {
    testWidgets('bold body caps that take the surrounding colour', (
      tester,
    ) async {
      await tester.pumpWidget(page(const LabelText('The categories')));
      final text = find.text('THE CATEGORIES');
      expect(styleOf(tester, 'THE CATEGORIES')?.fontWeight, FontWeight.w700);
      expect(
        DefaultTextStyle.of(tester.element(text)).style
            .merge(styleOf(tester, 'THE CATEGORIES'))
            .color,
        HoopsColors.ink,
      );
    });
  });

  group('Kicker', () {
    testWidgets('mono at 0.18 em with an 8 pt gap below', (tester) async {
      await tester.pumpWidget(page(const Kicker('Step 01 / 02 — Roster')));
      final text = find.text('STEP 01 / 02 — ROSTER');
      expect(
        styleOf(tester, 'STEP 01 / 02 — ROSTER')?.letterSpacing,
        closeTo(1.8, 1e-9),
      );
      expect(
        tester.getSize(find.byType(Kicker)).height,
        tester.getSize(text).height + 8,
      );
    });

    testWidgets('the orange results kicker', (tester) async {
      await tester.pumpWidget(
        page(
          const Kicker(
            'Final buzzer',
            color: HoopsColors.orange,
            tracking: 0.22,
          ),
        ),
      );
      final style = styleOf(tester, 'FINAL BUZZER');
      expect(style?.color, HoopsColors.orange);
      expect(style?.letterSpacing, closeTo(2.2, 1e-9));
    });
  });

  testWidgets('Stripe is a solid bar of the given size', (tester) async {
    await tester.pumpWidget(
      page(const Center(child: Stripe(color: HoopsColors.court))),
    );
    expect(tester.getSize(find.byType(Stripe)), const Size(18, 4));
    expect(
      tester
          .widget<ColoredBox>(
            find.descendant(
              of: find.byType(Stripe),
              matching: find.byType(ColoredBox),
            ),
          )
          .color,
      HoopsColors.court,
    );
  });
}
