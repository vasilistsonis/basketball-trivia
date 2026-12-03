import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

void main() {
  setUpAll(loadFonts);

  group('PrimaryButton', () {
    testWidgets('shows its label in caps and reads it as written', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        page(PrimaryButton(label: 'Start game', onPressed: () {})),
      );
      expect(find.text('START GAME'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Start game')),
        matchesSemantics(
          label: 'Start game',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('sizes with the screen height like the legacy dvh clamps', (
      tester,
    ) async {
      useScreen(tester);
      await tester.pumpWidget(
        page(PrimaryButton(label: 'Start game', onPressed: () {})),
      );
      // clamp(12px, 1.9dvh, 18px) of padding around clamp(22px, 3dvh, 26px)
      // type at Anton's own line height.
      final label = find.text('START GAME');
      expect(tester.widget<Text>(label).style?.fontSize, 26);
      expect(tester.getSize(label).height, 39);
      expect(
        tester.getSize(find.byType(PrimaryButton)),
        const Size(440, 18 + 39 + 18),
      );

      useScreen(tester, size: iPhoneSE, top: 20, bottom: 0);
      await tester.pumpWidget(
        page(PrimaryButton(label: 'Start game', onPressed: () {})),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(label).style?.fontSize, 22);
      expect(
        tester.getSize(find.byType(PrimaryButton)).height,
        closeTo(667 * 0.019 * 2 + tester.getSize(label).height, 1e-6),
      );
    });

    testWidgets('compact is the saved-match size', (tester) async {
      useScreen(tester);
      await tester.pumpWidget(
        page(PrimaryButton(label: 'Resume', compact: true, onPressed: () {})),
      );
      final label = find.text('RESUME');
      expect(tester.widget<Text>(label).style?.fontSize, 22);
      expect(
        tester.getSize(find.byType(PrimaryButton)).height,
        12 + tester.getSize(label).height + 12,
      );
    });

    testWidgets('ink with paper text, or orange with white', (tester) async {
      for (final (tone, background, foreground) in [
        (ButtonTone.ink, HoopsColors.ink, HoopsColors.paper),
        (ButtonTone.orange, HoopsColors.orange, HoopsColors.white),
      ]) {
        await tester.pumpWidget(
          page(PrimaryButton(label: 'Go', tone: tone, onPressed: () {})),
        );
        final fill = tester
            .widget<AnimatedContainer>(find.byType(AnimatedContainer))
            .decoration;
        expect(fill, BoxDecoration(color: background));
        expect(tester.widget<Text>(find.text('GO')).style?.color, foreground);
        expect(
          tester.widget<HoopsIconView>(find.byType(HoopsIconView)).color,
          foreground,
        );
      }
    });

    testWidgets('the arrow is optional', (tester) async {
      await tester.pumpWidget(
        page(PrimaryButton(label: 'Go', showArrow: false, onPressed: () {})),
      );
      expect(find.byType(HoopsIconView), findsNothing);
    });

    testWidgets('fires on tap and shrinks while pressed', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        page(PrimaryButton(label: 'Go', onPressed: () => taps++)),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PrimaryButton)),
      );
      await tester.pump();
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        HoopsMotion.pressScale,
      );
      await gesture.up();
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('disabled: 40 % opacity, no taps, dimmed for VoiceOver', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        page(const PrimaryButton(label: 'Go', onPressed: null)),
      );
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: find.byType(PressScale),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity,
        0.4,
      );
      await tester.tap(find.byType(PrimaryButton), warnIfMissed: false);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Go')),
        matchesSemantics(label: 'Go', isButton: true, hasEnabledState: true),
      );
      semantics.dispose();
    });
  });

  group('GhostButton', () {
    testWidgets('an ink outline around bold, tracked caps', (tester) async {
      await tester.pumpWidget(
        page(GhostButton(label: 'Resume later', onPressed: () {})),
      );
      final decoration = tester
          .widget<Container>(
            find.descendant(
              of: find.byType(GhostButton),
              matching: find.byType(Container),
            ),
          )
          .decoration;
      expect(
        decoration,
        BoxDecoration(border: Border.all(color: HoopsColors.ink, width: 1.5)),
      );
      final style = tester.widget<Text>(find.text('RESUME LATER')).style;
      expect(style?.fontSize, 13);
      expect(style?.fontWeight, FontWeight.w700);
      expect(style?.letterSpacing, closeTo(13 * 0.14, 1e-9));
      expect(style?.color, HoopsColors.ink);
    });

    testWidgets('the light version for the dark results screen', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(GhostButton(label: 'Home', light: true, onPressed: () {})),
      );
      final decoration = tester
          .widget<Container>(
            find.descendant(
              of: find.byType(GhostButton),
              matching: find.byType(Container),
            ),
          )
          .decoration;
      expect(
        decoration,
        BoxDecoration(
          border: Border.all(color: HoopsColors.ghostBorderLight, width: 1.5),
        ),
      );
      expect(
        tester.widget<Text>(find.text('HOME')).style?.color,
        HoopsColors.white,
      );
    });

    testWidgets('never shorter than a tap target, and tappable edge to edge', (
      tester,
    ) async {
      useScreen(tester, size: iPhoneSE, top: 20, bottom: 0);
      var taps = 0;
      await tester.pumpWidget(
        page(GhostButton(label: 'Home', onPressed: () => taps++)),
      );
      final area = tester.getRect(find.byType(GhostButton));
      expect(area.height, greaterThanOrEqualTo(HoopsLayout.minTapTarget));
      expect(area.width, 375);
      await expectTapsAcross(tester, area, () => taps);
    });

    testWidgets('disabled looks the same and does nothing', (tester) async {
      await tester.pumpWidget(
        page(const GhostButton(label: 'Home', onPressed: null)),
      );
      expect(find.byType(AnimatedOpacity), findsNothing);
      await tester.tap(find.byType(GhostButton), warnIfMissed: false);
    });
  });

  group('HoopsTextButton', () {
    testWidgets('small mono caps, 44 pt tall outside a top bar', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        page(
          Center(
            child: HoopsTextButton(
              label: 'How to play',
              onPressed: () => taps++,
            ),
          ),
        ),
      );
      final style = tester.widget<Text>(find.text('HOW TO PLAY')).style;
      expect(style?.fontFamily, HoopsType.monoFamily);
      expect(style?.fontSize, 11);
      expect(style?.letterSpacing, closeTo(11 * 0.14, 1e-9));
      final area = tester.getRect(find.byType(HoopsTextButton));
      expect(area.height, HoopsLayout.minTapTarget);
      await expectTapsAcross(tester, area, () => taps);
    });

    testWidgets('keeps its legacy 36 pt inside a top bar', (tester) async {
      await tester.pumpWidget(
        page(
          TopBar(
            trailing: [HoopsTextButton(label: 'How to play', onPressed: () {})],
          ),
        ),
      );
      expect(tester.getSize(find.byType(HoopsTextButton)).height, 36);
    });

    testWidgets('dims to half while pressed', (tester) async {
      await tester.pumpWidget(
        page(
          Center(
            child: HoopsTextButton(label: 'Save & exit', onPressed: () {}),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(HoopsTextButton)),
      );
      await tester.pump();
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0.5,
      );
      await gesture.up();
      await tester.pump();
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        1,
      );
    });

    testWidgets('translucent white on dark screens', (tester) async {
      await tester.pumpWidget(
        page(
          Center(
            child: HoopsTextButton(
              label: 'Back to home',
              light: true,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(
        tester.widget<Text>(find.text('BACK TO HOME')).style?.color,
        HoopsColors.textButtonLight,
      );
    });
  });

  group('BackTextButton', () {
    testWidgets('an arrow and the label in caps; VoiceOver reads the label', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        page(TopBar(leading: BackTextButton(onPressed: () {}))),
      );
      expect(find.text('← BACK'), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      await tester.pumpWidget(
        page(
          TopBar(
            leading: BackTextButton(
              label: 'Pause',
              arrow: false,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(find.text('PAUSE'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets(
      'its label sits on the 22 pt grid line, its padding bleeds into the gutter',
      (tester) async {
        useScreen(tester);
        await tester.pumpWidget(
          page(TopBar(leading: BackTextButton(onPressed: () {}))),
        );
        expect(tester.getTopLeft(find.text('← BACK')).dx, HoopsLayout.gutter);
      },
    );
  });

  group('TopBarIconButton', () {
    Widget sound({
      bool? selected,
      bool light = false,
      VoidCallback? onPressed,
    }) => TopBarIconButton(
      icon: HoopsIcon.sound,
      semanticLabel: 'Sound',
      selected: selected,
      light: light,
      onPressed: onPressed ?? () {},
    );

    testWidgets('a 36 pt square in a top bar, its glyph 32 pt from the edge', (
      tester,
    ) async {
      useScreen(tester);
      await tester.pumpWidget(page(TopBar(trailing: [sound()])));
      final glyph = tester.getRect(find.byType(HoopsIconView));
      expect(glyph.size, const Size.square(18));
      expect(glyph.center.dx, 440 - 32);
      expect(
        tester.getSize(find.byType(TopBarIconButton)).width,
        28,
        reason:
            'it takes 8 pt less room than its 36 pt, like margin-right: -8px',
      );
    });

    testWidgets('a 44 pt square elsewhere', (tester) async {
      await tester.pumpWidget(page(Center(child: sound())));
      expect(
        tester.getSize(find.byType(TopBarIconButton)),
        const Size.square(44),
      );
    });

    testWidgets('announces its label and selected state', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(page(Center(child: sound(selected: true))));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Sound')),
        matchesSemantics(
          label: 'Sound',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('dims and shrinks while pressed', (tester) async {
      await tester.pumpWidget(page(Center(child: sound())));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(TopBarIconButton)),
      );
      await tester.pump();
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0.6,
      );
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        0.92,
      );
      await gesture.up();
    });

    testWidgets('white on dark screens', (tester) async {
      await tester.pumpWidget(page(Center(child: sound(light: true))));
      expect(
        tester.widget<HoopsIconView>(find.byType(HoopsIconView)).color,
        HoopsColors.white,
      );
    });
  });

  group('HoopsLinkButton', () {
    testWidgets('mono caps underlined 3 pt below the baseline', (tester) async {
      await tester.pumpWidget(
        page(
          Center(
            child: HoopsLinkButton(label: 'Privacy', onPressed: () {}),
          ),
        ),
      );
      final text = find.text('PRIVACY');
      final paragraph = tester.renderObject<RenderParagraph>(text);
      final baseline = paragraph.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      expect(baseline, closeTo(HoopsType.monoAscent * 10, 0.01));
      final ruleBox = find.descendant(
        of: find.byType(HoopsLinkButton),
        matching: find.byType(ColoredBox),
      );
      final rule = tester.getRect(ruleBox);
      expect(
        rule.top - tester.getTopLeft(text).dy,
        closeTo(baseline + 3, 0.01),
      );
      expect(rule.height, 1);
      expect(rule.width, tester.getSize(text).width);
      expect(tester.widget<ColoredBox>(ruleBox).color, HoopsColors.ink3);
    });

    testWidgets('a full tap target', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        page(
          Center(
            child: HoopsLinkButton(label: 'Privacy', onPressed: () => taps++),
          ),
        ),
      );
      final area = tester.getRect(find.byType(HoopsLinkButton));
      expect(area.height, HoopsLayout.minTapTarget);
      await expectTapsAcross(tester, area, () => taps);
    });

    testWidgets('translucent white on dark screens', (tester) async {
      await tester.pumpWidget(
        page(
          Center(
            child: HoopsLinkButton(
              label: 'Privacy',
              light: true,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(
        tester.widget<Text>(find.text('PRIVACY')).style?.color,
        HoopsColors.linkLight,
      );
    });

    testWidgets('a button for VoiceOver, or a link when it opens a web page', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        page(
          Column(
            children: [
              HoopsLinkButton(label: 'Privacy', onPressed: () {}),
              HoopsLinkButton(label: 'Policy', link: true, onPressed: () {}),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Privacy')),
        isSemantics(isButton: true, isLink: false, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Policy')),
        isSemantics(isLink: true, isButton: false, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('a label too long for its line shrinks onto one line, '
        'underlined in full', (tester) async {
      await tester.pumpWidget(
        page(
          Center(
            child: SizedBox(
              width: 150,
              child: Center(
                child: HoopsLinkButton(
                  label: 'Read the full privacy policy',
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final text = find.text('READ THE FULL PRIVACY POLICY');
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(
        paragraph
            .getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: paragraph.text.toPlainText().length,
              ),
            )
            .map((box) => box.top)
            .toSet(),
        hasLength(1),
      );
      final shown = tester.getRect(text);
      expect(shown.width, lessThanOrEqualTo(150 - 2 * 12 + 0.01));
      final rule = tester.getRect(
        find.descendant(
          of: find.byType(HoopsLinkButton),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(rule.width, closeTo(shown.width, 0.01));
      final area = tester.getRect(find.byType(HoopsLinkButton));
      expect(area.height, HoopsLayout.minTapTarget);
    });
  });
}
