import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

/// What a sheet completed with.
class Outcome {
  bool closed = false;
  String? value;
}

const Key behind = Key('behind');
const Key content = Key('content');

/// Content of a fixed height, with a button that pops the sheet with a
/// value.
Widget rules(BuildContext context, {double height = 300}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    SizedBox(key: content, height: height - 44),
    HoopsTextButton(
      label: 'Got it',
      onPressed: () => Navigator.pop(context, 'done'),
    ),
  ],
);

/// Pumps a screen, opens a sheet over it and lets it settle.
Future<Outcome> openSheet(
  WidgetTester tester, {
  bool dismissible = true,
  bool reduceMotion = false,
  double contentHeight = 300,
  bool settle = true,
}) async {
  useScreen(tester);
  late BuildContext screen;
  await tester.pumpWidget(
    app(
      Builder(
        builder: (context) {
          screen = context;
          return ScreenShell(
            children: [
              Expanded(
                child: Focus(
                  key: behind,
                  autofocus: true,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          );
        },
      ),
      reduceMotion: reduceMotion,
    ),
  );
  final outcome = Outcome();
  showHoopsSheet<String>(
    screen,
    title: 'How to play',
    dismissible: dismissible,
    builder: (context) => rules(context, height: contentHeight),
  ).then((value) {
    outcome
      ..closed = true
      ..value = value;
  });
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return outcome;
}

Rect panelRect(WidgetTester tester) =>
    tester.getRect(find.byType(HoopsSheetPanel));

Finder get header => find.text('HOW TO PLAY');

void main() {
  setUpAll(loadFonts);

  group('showHoopsSheet', () {
    testWidgets('a paper panel from the bottom edge, with the title in caps', (
      tester,
    ) async {
      await openSheet(tester);
      expect(header, findsOneWidget);
      final panel = panelRect(tester);
      expect(panel.bottom, 956);
      expect(panel.width, 440);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byType(HoopsSheetPanel),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, HoopsColors.paper);
      expect(
        decoration.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(24)),
      );
      final title = tester.widget<Text>(header).style;
      expect(title?.fontFamily, HoopsType.displayFamily);
      expect(title?.fontSize, 30);
    });

    testWidgets('the content clears the home indicator', (tester) async {
      await openSheet(tester);
      final button = tester.getRect(find.byType(HoopsTextButton));
      // .modal-panel's 18 pt bottom padding plus the 34 pt safe area.
      expect(button.bottom, 956 - 18 - 34);
      expect(tester.getRect(find.byKey(content)).left, 22);
    });

    testWidgets('never wider than 600 pt', (tester) async {
      await openSheet(tester);
      tester.view.physicalSize = const Size(1024, 1366) * 3;
      await tester.pumpAndSettle();
      expect(panelRect(tester).width, 600);
      expect(panelRect(tester).center.dx, 512);
    });

    testWidgets('rises over 400 ms behind a dimming backdrop', (tester) async {
      final outcome = await openSheet(tester, settle: false);
      expect(panelRect(tester).top, greaterThan(900));
      await tester.pump(const Duration(milliseconds: 200));
      // The strong ease-out covers most of the way in the first half.
      final travel = panelRect(tester).bottom - 956;
      expect(travel, greaterThan(0));
      expect(travel, lessThan(panelRect(tester).height * 0.15));
      await tester.pump(const Duration(milliseconds: 200));
      expect(panelRect(tester).bottom, 956);
      final scrim = tester.widget<ColoredBox>(
        find.descendant(
          of: find.byType(BackdropFilter),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(scrim.color, isSameColorAs(HoopsColors.scrim));
      expect(outcome.closed, isFalse);
    });

    testWidgets('turns the status bar light while open', (tester) async {
      await openSheet(tester);
      final regions = tester
          .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .map((region) => region.value);
      expect(regions, contains(HoopsStatusBar.onInk));
    });

    testWidgets('closes from its close button, over 220 ms', (tester) async {
      final outcome = await openSheet(tester);
      await tester.tap(find.bySemanticsLabel('Close How to play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 221));
      await tester.pump();
      expect(find.byType(HoopsSheetPanel), findsNothing);
      expect(outcome.closed, isTrue);
      expect(outcome.value, isNull);
    });

    testWidgets(
      'the close button is a 40 pt circle, tappable from the panel edge',
      (tester) async {
        final outcome = await openSheet(tester);
        final close = tester.getRect(
          find.bySemanticsLabel('Close How to play'),
        );
        expect(close.size, Size(40, close.height));
        expect(close.right, 440 - 22);
        final panel = panelRect(tester);
        await tester.tapAt(Offset(panel.right - 2, panel.top + 2));
        await tester.pumpAndSettle();
        expect(outcome.closed, isTrue);
      },
    );

    testWidgets('closes on a tap on the backdrop', (tester) async {
      final outcome = await openSheet(tester);
      await tester.tapAt(const Offset(220, 100));
      await tester.pumpAndSettle();
      expect(outcome.closed, isTrue);
    });

    testWidgets('closes with Escape', (tester) async {
      final outcome = await openSheet(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(outcome.closed, isTrue);
    });

    testWidgets('completes with the value its content pops', (tester) async {
      final outcome = await openSheet(tester);
      await tester.tap(find.text('GOT IT'));
      await tester.pumpAndSettle();
      expect(outcome.value, 'done');
    });

    testWidgets(
      'VoiceOver: a named route that starts at its title and closes with the escape gesture',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final outcome = await openSheet(tester);
        final route = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.namesRoute == true,
        );
        final node = tester.getSemantics(route);
        expect(
          node,
          isSemantics(
            label: 'How to play',
            scopesRoute: true,
            namesRoute: true,
            hasDismissAction: true,
          ),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('How to play').last),
          isSemantics(isHeader: true),
        );
        node.owner?.performAction(node.id, SemanticsAction.dismiss);
        await tester.pumpAndSettle();
        expect(outcome.closed, isTrue);
        semantics.dispose();
      },
    );

    testWidgets('takes keyboard focus and gives it back', (tester) async {
      await openSheet(tester);
      FocusNode screenFocus() => Focus.of(
        tester.element(
          find.descendant(
            of: find.byKey(behind),
            matching: find.byType(SizedBox),
          ),
        ),
      );
      expect(screenFocus().hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(screenFocus().hasPrimaryFocus, isTrue);
    });
  });

  group('dragging a sheet', () {
    testWidgets('a short, slow drag down springs back', (tester) async {
      final outcome = await openSheet(tester);
      final rest = panelRect(tester).top;
      final gesture = await tester.startGesture(tester.getCenter(header));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(panelRect(tester).top, closeTo(rest + 100 - kDragSlopDefault, 20));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(panelRect(tester).top, closeTo(rest, 0.01));
      expect(outcome.closed, isFalse);
    });

    testWidgets('past half its height, it closes', (tester) async {
      final outcome = await openSheet(tester);
      await tester.timedDrag(
        header,
        Offset(0, panelRect(tester).height * 0.6),
        const Duration(seconds: 2),
      );
      await tester.pumpAndSettle();
      expect(outcome.closed, isTrue);
    });

    testWidgets('a quick flick closes it from a short drag', (tester) async {
      final outcome = await openSheet(tester);
      await tester.fling(header, const Offset(0, 80), 1500);
      await tester.pumpAndSettle();
      expect(outcome.closed, isTrue);
    });

    testWidgets('the backdrop lightens as it goes', (tester) async {
      await openSheet(tester);
      double dim() => tester
          .widget<ColoredBox>(
            find.descendant(
              of: find.byType(BackdropFilter),
              matching: find.byType(ColoredBox),
            ),
          )
          .color
          .a;
      final open = dim();
      final gesture = await tester.startGesture(tester.getCenter(header));
      await gesture.moveBy(const Offset(0, 20));
      await gesture.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(dim(), lessThan(open));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('pulling down from the top of the content moves the sheet', (
      tester,
    ) async {
      final outcome = await openSheet(tester);
      await tester.timedDragFrom(
        tester.getCenter(find.byKey(content)),
        Offset(0, panelRect(tester).height * 0.6),
        const Duration(seconds: 2),
      );
      await tester.pumpAndSettle();
      expect(outcome.closed, isTrue);
    });

    testWidgets('pulling up meets resistance, then springs back', (
      tester,
    ) async {
      final outcome = await openSheet(tester);
      final rest = panelRect(tester).top;
      final gesture = await tester.startGesture(tester.getCenter(header));
      await gesture.moveBy(const Offset(0, -20));
      await gesture.moveBy(const Offset(0, -200));
      await tester.pump();
      final lifted = rest - panelRect(tester).top;
      expect(lifted, greaterThan(20));
      expect(
        lifted,
        lessThan(120),
        reason: 'rubber-banded, never more than 120 pt',
      );
      // The paper continues below the lifted panel.
      final skirt = find.descendant(
        of: find.byType(Stack),
        matching: find.byWidgetPredicate(
          (widget) => widget is Positioned && widget.height == 160,
        ),
      );
      expect(skirt, findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(panelRect(tester).top, closeTo(rest, 0.01));
      expect(outcome.closed, isFalse);
    });

    testWidgets('long content scrolls under a pinned header', (tester) async {
      final outcome = await openSheet(tester, contentHeight: 2000);
      expect(
        panelRect(tester).top,
        closeTo(62, 0.01),
        reason: 'the panel stops below the safe area',
      );
      final title = tester.getRect(header);
      await tester.dragFrom(const Offset(220, 600), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.getRect(header), title);
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(HoopsSheetPanel),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.pixels, greaterThan(0));
      // Scrolled, a pull down scrolls the content back first.
      await tester.dragFrom(const Offset(220, 400), const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(outcome.closed, isFalse);
    });
  });

  group('a sheet that must be answered', () {
    testWidgets('has no close button and ignores the backdrop and Escape', (
      tester,
    ) async {
      final outcome = await openSheet(tester, dismissible: false);
      expect(find.bySemanticsLabel('Close How to play'), findsNothing);
      await tester.tapAt(const Offset(220, 100));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(outcome.closed, isFalse);
    });

    testWidgets('rubber-bands when dragged and springs back', (tester) async {
      final outcome = await openSheet(tester, dismissible: false);
      final rest = panelRect(tester).top;
      final gesture = await tester.startGesture(tester.getCenter(header));
      await gesture.moveBy(const Offset(0, 20));
      await gesture.moveBy(const Offset(0, 400));
      await tester.pump();
      expect(panelRect(tester).top - rest, lessThan(120));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(panelRect(tester).top, closeTo(rest, 0.01));
      expect(outcome.closed, isFalse);
    });

    testWidgets('closes when its content pops it', (tester) async {
      final outcome = await openSheet(tester, dismissible: false);
      await tester.tap(find.text('GOT IT'));
      await tester.pumpAndSettle();
      expect(outcome.value, 'done');
    });
  });

  group('Reduce Motion', () {
    testWidgets('the panel fades in place', (tester) async {
      await openSheet(tester, reduceMotion: true, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      final opacity = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.byType(HoopsSheetPanel),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(opacity.opacity, inExclusiveRange(0, 1));
      expect(panelRect(tester).bottom, 956);
      await tester.pumpAndSettle();
    });

    testWidgets('and fades out in 150 ms', (tester) async {
      final outcome = await openSheet(tester, reduceMotion: true);
      await tester.tap(find.bySemanticsLabel('Close How to play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final opacity = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.byType(HoopsSheetPanel),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(opacity.opacity, closeTo(0, 0.01));
      expect(panelRect(tester).bottom, 956);
      await tester.pumpAndSettle();
      expect(outcome.closed, isTrue);
    });

    testWidgets('turned on while the sheet is open, it fades out in place', (
      tester,
    ) async {
      final outcome = await openSheet(tester);
      setReduceMotion(true);
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Close How to play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      expect(panelRect(tester).bottom, 956, reason: 'no slide down');
      await tester.pump(const Duration(milliseconds: 75));
      final opacity = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.byType(HoopsSheetPanel),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(opacity.opacity, closeTo(0, 0.01));
      await tester.pumpAndSettle();
      expect(outcome.closed, isTrue);
    });
  });

  group('HoopsSheetPanel', () {
    testWidgets('without a title: just the padded content', (tester) async {
      useScreen(tester);
      await tester.pumpWidget(
        app(
          const Align(
            alignment: Alignment.bottomCenter,
            child: HoopsSheetPanel(
              padding: HoopsSheetPanel.questionPadding,
              child: SizedBox(key: content, height: 200),
            ),
          ),
        ),
      );
      final panel = panelRect(tester);
      final body = tester.getRect(find.byKey(content));
      expect(body.top - panel.top, 20);
      expect(body.left - panel.left, 20);
      expect(panel.bottom - body.bottom, 16 + 34);
      expect(find.byType(Pressable), findsNothing);
    });

    testWidgets('a shorter title on short screens', (tester) async {
      useScreen(tester, size: iPhoneSE, top: 20, bottom: 0);
      await tester.pumpWidget(
        app(
          Align(
            alignment: Alignment.bottomCenter,
            child: HoopsSheetPanel(
              title: 'Paused',
              onClose: () {},
              child: const SizedBox(height: 100),
            ),
          ),
        ),
      );
      expect(tester.widget<Text>(find.text('PAUSED')).style?.fontSize, 26);
    });
  });

  group('HoopsSheetOverlay', () {
    late int behindTaps;
    late int backdropTaps;
    late int closed;

    Widget board({
      bool closing = false,
      bool withBackdropHandler = false,
    }) => app(
      Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => behindTaps++,
              child: Semantics(label: 'Board', child: const SizedBox.expand()),
            ),
          ),
          HoopsSheetOverlay(
            closing: closing,
            onClosed: () => closed++,
            onBackdropTap: withBackdropHandler ? () => backdropTaps++ : null,
            semanticLabel: 'Question',
            child: const HoopsSheetPanel(
              padding: HoopsSheetPanel.questionPadding,
              child: SizedBox(key: content, height: 300),
            ),
          ),
        ],
      ),
    );

    setUp(() {
      behindTaps = 0;
      backdropTaps = 0;
      closed = 0;
    });

    testWidgets('rises in, and calls onClosed once it has gone', (
      tester,
    ) async {
      useScreen(tester);
      await tester.pumpWidget(board());
      expect(panelRect(tester).top, greaterThan(900));
      await tester.pumpAndSettle();
      expect(panelRect(tester).bottom, 956);

      await tester.pumpWidget(board(closing: true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(closed, 0);
      await tester.pump(const Duration(milliseconds: 121));
      expect(closed, 1);
    });

    testWidgets('the backdrop swallows taps, or hands them to onBackdropTap', (
      tester,
    ) async {
      useScreen(tester);
      await tester.pumpWidget(board());
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(220, 100));
      expect(behindTaps, 0);

      await tester.pumpWidget(board(withBackdropHandler: true));
      await tester.tapAt(const Offset(220, 100));
      expect((behindTaps, backdropTaps), (0, 1));
    });

    testWidgets('VoiceOver sees only the sheet', (tester) async {
      final semantics = tester.ensureSemantics();
      useScreen(tester);
      await tester.pumpWidget(board());
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Board'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Question')),
        isSemantics(scopesRoute: true, namesRoute: true),
      );
      semantics.dispose();
    });
  });
}
