import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/native/native.dart' show Sfx;
import 'package:hoops_trivia/ui/ui.dart';
import 'package:hoops_trivia/ui/widgets/sound_toggle.dart';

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

  // 320 pt is the iPhone SE (1st gen), an SE or mini with Display Zoom, and
  // iPad Slide Over. Legacy text never scaled, so its bars always fit there;
  // with Dynamic Type the screens' bars are wider than the screen.
  group('TopBar on a 320 pt screen with large text', () {
    const width = 320.0;
    const gutter = HoopsLayout.gutter;

    // The screens' own bars, and whether they sit on the dark shell.
    final bars = <String, (TopBar, bool)>{
      'Home': (
        TopBar(
          leading: const Wordmark(),
          trailing: [
            HoopsTextButton(label: 'How to play', onPressed: () {}),
            const SoundToggle(),
          ],
        ),
        false,
      ),
      'Team Setup': (
        TopBar(
          leading: BackTextButton(onPressed: () {}),
          middle: const Wordmark(),
          trailing: const [SizedBox(width: 32)],
        ),
        false,
      ),
      'Board': (
        TopBar(
          leading: BackTextButton(
            label: 'Pause',
            arrow: false,
            onPressed: () {},
          ),
          middle: const MonoText('Q 14 / 14'),
          trailing: const [Wordmark(), SoundToggle()],
        ),
        false,
      ),
      'Game Over': (
        const TopBar(
          leading: Wordmark(light: true),
          trailing: [
            MonoText(
              'Final · 14/14',
              color: Color.fromRGBO(255, 255, 255, 0.6),
            ),
            SoundToggle(light: true),
          ],
        ),
        true,
      ),
      'Recovery': (const TopBar(leading: Wordmark()), false),
    };

    Future<void> pumpBar(
      WidgetTester tester,
      TopBar bar, {
      required bool dark,
      required double textScale,
      double width = width,
    }) async {
      useScreen(tester, size: Size(width, 568), top: 20, bottom: 0);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(() => Sfx.instance.setMuted(false));
      await tester.pumpWidget(
        app(ScreenShell(dark: dark, children: [bar, const Spacer()])),
      );
      await tester.pumpAndSettle();
    }

    List<Rect> itemRects(WidgetTester tester, TopBar bar) => [
      ?bar.leading,
      ?bar.middle,
      ...bar.trailing,
    ].map((item) => tester.getRect(find.byWidget(item))).toList();

    for (final MapEntry(key: screen, value: (bar, dark)) in bars.entries) {
      testWidgets('$screen at the default text size keeps its legacy layout', (
        tester,
      ) async {
        await pumpBar(tester, bar, dark: dark, textScale: 1, width: 440);
        final wide = itemRects(tester, bar);
        await pumpBar(tester, bar, dark: dark, textScale: 1);
        final narrow = itemRects(tester, bar);
        for (final (i, rect) in narrow.indexed) {
          expect(rect.size, wide[i].size, reason: 'item $i at full size');
          expect(rect.top, wide[i].top, reason: 'item $i in place');
        }
        expect(narrow.first.left, wide.first.left);
      });

      for (final textScale in [1.12, 1.24, 1.3]) {
        final hasToggle = bar.trailing.any((item) => item is SoundToggle);
        testWidgets(
          '$screen at ${textScale}x: everything stays on screen, in order'
          '${hasToggle ? ', and the sound toggle works' : ''}',
          (tester) async {
            await pumpBar(tester, bar, dark: dark, textScale: textScale);
            // Overflow would have failed the test already.
            final items = itemRects(tester, bar);
            // The bar's text and icons shrink together, if at all.
            final scale = hasToggle
                ? tester.getRect(find.byType(HoopsIconView)).width / 18
                : 1.0;
            for (final (i, rect) in items.indexed) {
              expect(rect.left, greaterThanOrEqualTo(gutter - 10 - 1e-6));
              expect(rect.right, lessThanOrEqualTo(width - gutter + 1e-6));
              if (i > 0) {
                expect(
                  rect.left,
                  greaterThanOrEqualTo(items[i - 1].right - 1e-6),
                  reason: 'item $i starts after item ${i - 1}',
                );
              }
            }
            if (!hasToggle) return;
            // The toggle's 36 pt square overhangs 8 pt into the gutter.
            final glyph = tester.getRect(find.byType(HoopsIconView));
            expect(
              glyph.center.dx + 18 * scale,
              lessThanOrEqualTo(width - gutter + 8 * scale + 1e-6),
            );

            final muted = Sfx.instance.isMuted;
            await tester.tap(find.byType(SoundToggle));
            await tester.pump(const Duration(milliseconds: 300));
            expect(Sfx.instance.isMuted, !muted, reason: 'tap on the toggle');
            // And from the screen edge, through the bar's padding.
            await tester.tapAt(Offset(width - 1, glyph.center.dy));
            await tester.pump(const Duration(milliseconds: 300));
            expect(Sfx.instance.isMuted, muted, reason: 'tap at the edge');
          },
        );
      }
    }

    testWidgets('a bar that fits keeps its natural size and spacing', (
      tester,
    ) async {
      final (bar, dark) = bars['Board']!;
      await pumpBar(tester, bar, dark: dark, textScale: 1);
      final glyph = tester.getRect(find.byType(HoopsIconView));
      expect(glyph.size, const Size.square(18));
      expect(glyph.center.dx, width - 32);
      expect(tester.getRect(find.text('PAUSE')).left, gutter);
    });

    testWidgets('a bar that doesn\'t fit shrinks just enough to fill the row', (
      tester,
    ) async {
      final (bar, dark) = bars['Board']!;
      await pumpBar(tester, bar, dark: dark, textScale: 1.3);
      final pause = tester.getRect(find.text('PAUSE'));
      final glyph = tester.getRect(find.byType(HoopsIconView));
      // Scaled about the row's left edge: the label stays on the grid line
      // and the row, scaled, fills it to the right grid line, where the
      // toggle's square overhangs into the gutter.
      expect(pause.left, closeTo(gutter, 1e-6));
      final scale = glyph.width / 18;
      expect(scale, inExclusiveRange(0.8, 1));
      expect(
        glyph.center.dx + 18 * scale,
        closeTo(width - gutter + 8 * scale, 1e-6),
      );
      // The groups, scaled, still sit side by side in order.
      final middle = tester.getRect(find.text('Q 14 / 14'));
      final wordmark = tester.getRect(find.byType(Wordmark));
      expect(middle.left, greaterThanOrEqualTo(pause.right - 1e-6));
      expect(wordmark.left, greaterThanOrEqualTo(middle.right - 1e-6));
      // The bar keeps its height; the row is centred in it.
      final barRect = tester.getRect(find.byType(TopBar));
      expect(glyph.center.dy, closeTo(barRect.top + 12 + 18, 1e-6));
    });

    // At full size the toggle's 36 pt square fills the bar's content
    // height; shrunk, it's shorter and centred, which mustn't leave a strip
    // above or below it that no longer takes taps.
    testWidgets('a shrunk bar takes taps across its full height', (
      tester,
    ) async {
      final (bar, dark) = bars['Board']!;
      await pumpBar(tester, bar, dark: dark, textScale: 1.3);
      final barRect = tester.getRect(find.byType(TopBar));
      final content = TopBar.padding.deflateRect(barRect);
      final toggle = tester.getRect(find.byType(SoundToggle));
      expect(content.height, 36);
      expect(toggle.top, greaterThan(content.top + 1), reason: 'shrunk');
      expect(toggle.bottom, lessThan(content.bottom - 1), reason: 'shrunk');

      for (final dy in [content.top + 0.5, content.bottom - 0.5]) {
        final muted = Sfx.instance.isMuted;
        await tester.tapAt(Offset(toggle.center.dx, dy));
        await tester.pump(const Duration(milliseconds: 300));
        expect(Sfx.instance.isMuted, !muted, reason: 'a tap at y = $dy');
      }
    });

    testWidgets('a shrunk bar reports the baseline it paints', (tester) async {
      // Text only: the icons can't report a dry baseline.
      await pumpBar(
        tester,
        const TopBar(
          leading: MonoText('Pause the game'),
          middle: MonoText('Question 14 of 14'),
          trailing: [MonoText('Hoops Trivia')],
        ),
        dark: false,
        textScale: 1.3,
      );
      // Only a parent may ask for a baseline during its layout; the flag
      // lets the test ask afterwards.
      double baselineOf(RenderBox box) {
        RenderObject.debugCheckingIntrinsics = true;
        try {
          return box.getDistanceToBaseline(TextBaseline.alphabetic)!;
        } finally {
          RenderObject.debugCheckingIntrinsics = false;
        }
      }

      final rowFinder = find
          .descendant(of: find.byType(TopBar), matching: find.byType(Row))
          .first;
      final row = tester.renderObject<RenderBox>(rowFinder);
      expect(
        tester.getRect(rowFinder).width,
        lessThan(row.size.width),
        reason: 'the row is shrunk',
      );
      final painted = row.localToGlobal(Offset(0, baselineOf(row))).dy;
      final box = tester.renderObject<RenderBox>(find.byType(TopBar));
      final top = box.localToGlobal(Offset.zero).dy;
      expect(top + baselineOf(box), closeTo(painted, 1e-6));
      final dry = box.getDryBaseline(box.constraints, TextBaseline.alphabetic);
      expect(top + dry!, closeTo(painted, 1e-6));
    });
  });
}
