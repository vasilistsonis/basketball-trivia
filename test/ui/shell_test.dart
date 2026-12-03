import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

const Key fill = Key('fill');

/// A screen in the legacy shape: a top bar, a block that takes the height
/// left over, and an action pinned at the bottom.
Widget screen({bool dark = false}) => ScreenShell(
  dark: dark,
  children: [
    TopBar(
      leading: const Wordmark(animate: false),
      trailing: [HoopsTextButton(label: 'How to play', onPressed: () {})],
    ),
    const Expanded(child: SizedBox(key: fill)),
    PrimaryButton(label: 'Start game', onPressed: () {}),
  ],
);

SystemUiOverlayStyle statusBarOf(WidgetTester tester) => tester
    .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
    )
    .value;

void main() {
  setUpAll(loadFonts);

  group('ScreenShell', () {
    testWidgets('paper, grain at 45 %, dark status bar, ink text', (
      tester,
    ) async {
      await tester.pumpWidget(app(screen()));
      final surface = find
          .descendant(
            of: find.byType(ScreenShell),
            matching: find.byType(ColoredBox),
          )
          .first;
      expect(tester.widget<ColoredBox>(surface).color, HoopsColors.paper);
      expect(tester.widget<PaperGrain>(find.byType(PaperGrain)).opacity, 0.45);
      expect(statusBarOf(tester), HoopsStatusBar.onPaper);
      final text = DefaultTextStyle.of(tester.element(find.byType(TopBar)))
          .style;
      expect(text.color, HoopsColors.ink);
      expect(text.fontFamily, HoopsType.bodyFamily);
    });

    testWidgets('dark: ink, a fainter grain, light status bar, paper text', (
      tester,
    ) async {
      await tester.pumpWidget(app(screen(dark: true)));
      final surface = find
          .descendant(
            of: find.byType(ScreenShell),
            matching: find.byType(ColoredBox),
          )
          .first;
      expect(tester.widget<ColoredBox>(surface).color, HoopsColors.ink);
      expect(tester.widget<PaperGrain>(find.byType(PaperGrain)).opacity, 0.18);
      expect(statusBarOf(tester), HoopsStatusBar.onInk);
      expect(
        DefaultTextStyle.of(tester.element(find.byType(TopBar))).style.color,
        HoopsColors.paper,
      );
    });

    testWidgets(
      'the surface runs edge to edge, the content stays in the safe area',
      (tester) async {
        useScreen(tester);
        await tester.pumpWidget(app(screen()));
        expect(
          tester.getRect(find.byType(PaperGrain)),
          const Rect.fromLTWH(0, 0, 440, 956),
        );
        expect(tester.getRect(find.byType(TopBar)).top, 62);
        // 12 pt below the last child, above the home indicator.
        expect(
          tester.getRect(find.byType(PrimaryButton)).bottom,
          956 - 34 - 12,
        );
      },
    );

    testWidgets('flexible children share the height left over', (tester) async {
      useScreen(tester);
      await tester.pumpWidget(app(screen()));
      final top = tester.getRect(find.byType(TopBar)).bottom;
      final bottom = tester.getRect(find.byType(PrimaryButton)).top;
      expect(
        tester.getRect(find.byKey(fill)),
        Rect.fromLTRB(0, top, 440, bottom),
      );
      expect(find.byType(Scrollable), findsOneWidget);
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position
            .maxScrollExtent,
        0,
      );
    });

    testWidgets('at most 900 pt wide, centred', (tester) async {
      useScreen(tester, size: const Size(1366, 1024), top: 24, bottom: 20);
      await tester.pumpWidget(app(screen()));
      expect(tester.getRect(find.byType(PrimaryButton)).left, (1366 - 900) / 2);
      expect(tester.getRect(find.byType(PrimaryButton)).width, 900);
    });

    testWidgets('scrolls only when the content can\'t fit', (tester) async {
      useScreen(tester, size: iPhoneSE, top: 20, bottom: 0);
      await tester.pumpWidget(
        app(
          ScreenShell(
            children: [
              const SizedBox(height: 500),
              const Expanded(child: SizedBox(key: fill)),
              PrimaryButton(label: 'Start game', onPressed: () {}),
              const SizedBox(height: 300),
            ],
          ),
        ),
      );
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      expect(position.maxScrollExtent, greaterThan(0));
      expect(tester.getSize(find.byKey(fill)).height, 0);
      await tester.drag(find.byType(PrimaryButton), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(position.pixels, position.maxScrollExtent);
    });

    testWidgets('makes room for the keyboard', (tester) async {
      useScreen(tester, top: 62, bottom: 0);
      tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
      await tester.pumpWidget(app(screen()));
      expect(tester.getRect(find.byType(PrimaryButton)).bottom, 956 - 336 - 12);
    });
  });

  group('TopBar', () {
    late int back;
    late int sound;

    Widget bar({Widget? middle}) => app(
      ScreenShell(
        children: [
          TopBar(
            leading: BackTextButton(onPressed: () => back++),
            middle: middle,
            trailing: [
              TopBarIconButton(
                icon: HoopsIcon.sound,
                semanticLabel: 'Sound',
                onPressed: () => sound++,
              ),
            ],
          ),
          const Spacer(),
        ],
      ),
    );

    setUp(() {
      back = 0;
      sound = 0;
    });

    testWidgets('the legacy 12/22/8 padding around a 36 pt row', (
      tester,
    ) async {
      useScreen(tester);
      await tester.pumpWidget(bar());
      expect(
        tester.getRect(find.byType(TopBar)),
        const Rect.fromLTRB(0, 62, 440, 62 + 12 + 36 + 8),
      );
    });

    testWidgets('spaces the middle evenly between the ends', (tester) async {
      useScreen(tester);
      await tester.pumpWidget(bar(middle: const MonoText('Q 3 / 20')));
      final back = tester.getRect(find.byType(BackTextButton));
      final middle = tester.getRect(find.byType(MonoText));
      final sound = tester.getRect(find.byType(TopBarIconButton));
      expect(
        middle.left - back.right,
        closeTo(sound.left - middle.right, 0.01),
      );
      expect(middle.center.dy, closeTo(sound.center.dy, 0.01));
    });

    testWidgets(
      'the ends are tappable out to the screen edges and up to the status bar',
      (tester) async {
        useScreen(tester);
        await tester.pumpWidget(bar());
        final barRect = tester.getRect(find.byType(TopBar));
        final label = tester.getRect(find.text('← BACK'));
        // The back button's own padding reaches 10 pt past its label.
        await expectTapsAcross(
          tester,
          Rect.fromLTRB(0, barRect.top, label.right + 10, barRect.bottom),
          () => back,
        );
        final glyph = tester.getRect(find.byType(HoopsIconView));
        // The sound button's 36 pt square is centred on its glyph.
        await expectTapsAcross(
          tester,
          Rect.fromLTRB(glyph.center.dx - 18, barRect.top, 440, barRect.bottom),
          () => sound,
        );
        expect((back, sound), (5, 5));
      },
    );

    testWidgets('taps between the controls reach neither', (tester) async {
      useScreen(tester);
      await tester.pumpWidget(bar());
      await tester.tapAt(tester.getRect(find.byType(TopBar)).center);
      await tester.tapAt(
        tester.getRect(find.byType(TopBar)).topCenter + const Offset(0, 1),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect((back, sound), (0, 0));
    });

    testWidgets('keeps the trailing controls right without a leading one', (
      tester,
    ) async {
      useScreen(tester);
      await tester.pumpWidget(
        app(
          ScreenShell(
            children: [
              TopBar(
                trailing: [
                  TopBarIconButton(
                    icon: HoopsIcon.sound,
                    semanticLabel: 'Sound',
                    onPressed: () {},
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      expect(tester.getRect(find.byType(HoopsIconView)).center.dx, 440 - 32);
    });
  });
}
