import 'dart:ui' show PathMetric;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

/// One stroke or fill of an icon, as the legacy SVG specifies it.
typedef Spec = ({
  double width,
  StrokeCap cap,
  StrokeJoin join,
  PaintingStyle style,
});

Spec stroke(
  double width, {
  StrokeCap cap = StrokeCap.butt,
  StrokeJoin join = StrokeJoin.miter,
}) => (width: width, cap: cap, join: join, style: PaintingStyle.stroke);

const Spec fill = (
  width: 0,
  cap: StrokeCap.butt,
  join: StrokeJoin.miter,
  style: PaintingStyle.fill,
);

/// The paths and paints of [icon] drawn on a [size] canvas.
List<(Path, Paint)> draw(
  HoopsIcon icon, {
  Color color = HoopsColors.ink,
  Size size = const Size(24, 24),
}) {
  final canvas = TestRecordingCanvas();
  HoopsIconPainter(icon, color).paint(canvas, size);
  return [
    for (final call in canvas.invocations)
      if (call.invocation case Invocation(
        memberName: #drawPath,
        positionalArguments: [final Path path, final Paint paint],
      ))
        (path, paint),
  ];
}

/// A paint's stroke spec; widths are rounded back from the engine's 32-bit
/// floats.
Spec specOf(Paint paint) => (
  width: (paint.strokeWidth * 1000).round() / 1000,
  cap: paint.strokeCap,
  join: paint.strokeJoin,
  style: paint.style,
);

/// The lengths of a path's contours.
List<double> contourLengths(Path path) => [
  for (final PathMetric m in path.computeMetrics()) m.length,
];

/// Points every quarter unit along every contour of [path]. (A path's
/// bounds include its curves' control points, so they overstate arcs.)
Iterable<Offset> outline(Path path) sync* {
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at <= metric.length; at += 0.25) {
      if (metric.getTangentForOffset(at) case final tangent?) {
        yield tangent.position;
      }
    }
  }
}

/// The point halfway along a path's [index]th contour.
Offset midpoint(Path path, int index) {
  final metric = path.computeMetrics().elementAt(index);
  return metric.getTangentForOffset(metric.length / 2)?.position ??
      Offset.infinite;
}

void main() {
  group('HoopsIcon', () {
    test('every icon has its legacy default size', () {
      expect(
        {for (final icon in HoopsIcon.values) icon: icon.defaultSize},
        {
          HoopsIcon.globe: 16,
          HoopsIcon.clock: 16,
          HoopsIcon.shield: 16,
          HoopsIcon.missing: 16,
          HoopsIcon.player: 16,
          HoopsIcon.arrow: 18,
          HoopsIcon.bolt: 16,
          HoopsIcon.target: 16,
          HoopsIcon.check: 14,
          HoopsIcon.cross: 14,
          HoopsIcon.sound: 16,
          HoopsIcon.soundMuted: 16,
          HoopsIcon.trophy: 24,
          HoopsIcon.basketball: 16,
          HoopsIcon.close: 20,
        },
      );
    });

    test('every icon draws its marks with the legacy stroke widths, caps and joins', () {
      final round = StrokeCap.round;
      final roundJoin = StrokeJoin.round;
      final expected = <HoopsIcon, List<Spec>>{
        HoopsIcon.globe: [stroke(1.6), stroke(1.6), stroke(1.6)],
        HoopsIcon.clock: [stroke(1.6), stroke(1.6, cap: round)],
        HoopsIcon.shield: [stroke(1.6, join: roundJoin)],
        HoopsIcon.missing: [stroke(1.6), stroke(1.6), stroke(1.6)],
        HoopsIcon.player: [stroke(1.6), stroke(1.6)],
        HoopsIcon.arrow: [stroke(2.2, cap: round, join: roundJoin)],
        HoopsIcon.bolt: [stroke(1.6, join: roundJoin)],
        HoopsIcon.target: [stroke(1.6), stroke(1.6), fill],
        HoopsIcon.check: [stroke(2.4, cap: round, join: roundJoin)],
        HoopsIcon.cross: [stroke(2.4, cap: round)],
        HoopsIcon.sound: [
          stroke(1.6, join: roundJoin),
          stroke(1.6, cap: round),
        ],
        HoopsIcon.soundMuted: [
          stroke(1.6, join: roundJoin),
          stroke(1.6, cap: round),
        ],
        HoopsIcon.trophy: [
          stroke(1.6, join: roundJoin),
          stroke(1.6),
          stroke(1.6, cap: round),
        ],
        HoopsIcon.basketball: [stroke(1.6), stroke(1.6, cap: round)],
        HoopsIcon.close: [stroke(2, cap: round)],
      };
      expect(expected.keys, unorderedEquals(HoopsIcon.values));
      for (final MapEntry(key: icon, value: specs) in expected.entries) {
        final marks = draw(icon, color: HoopsColors.orange);
        expect(
          [for (final (_, paint) in marks) specOf(paint)],
          specs,
          reason: '$icon',
        );
        for (final (_, paint) in marks) {
          expect(
            paint.color,
            isSameColorAs(HoopsColors.orange),
            reason: '$icon',
          );
        }
      }
    });

    test('geometry stays inside the 24-unit viewBox', () {
      const viewBox = Rect.fromLTRB(0, 0, 24, 24);
      for (final icon in HoopsIcon.values) {
        for (final (path, _) in draw(icon)) {
          for (final point in outline(path)) {
            expect(
              viewBox.inflate(0.01).contains(point),
              isTrue,
              reason: '$icon at $point',
            );
          }
        }
      }
    });

    test('the missing-player dashes follow stroke-dasharray 2 2 over each 5-unit line', () {
      final (dashes, _) = draw(HoopsIcon.missing).last;
      expect(contourLengths(dashes), [2.0, 1.0, 2.0, 1.0, 2.0, 1.0]);
      expect(dashes.getBounds(), const Rect.fromLTRB(16, 7, 21, 15));
    });

    test('arcs turn the way the SVG sweep flags say', () {
      final (waves, _) = draw(HoopsIcon.sound).last;
      // `a5 5 0 010 7`: clockwise downwards, so the wave bows out to the right.
      expect(midpoint(waves, 0).dx, closeTo(16.5 + 5 - 3.5707, 0.01));
      expect(midpoint(waves, 1).dx, greaterThan(19));

      final (seams, _) = draw(HoopsIcon.basketball).last;
      // The side seams bow towards the middle of the ball.
      expect(midpoint(seams, 2).dx, greaterThan(4.9));
      expect(midpoint(seams, 3).dx, lessThan(19.1));

      final (cup, _) = draw(HoopsIcon.trophy).first;
      // `a5 5 0 11-10 0`: the large arc, round the bottom of the cup.
      expect(cup.getBounds().bottom, closeTo(14, 0.01));
    });

    test('scales to fit and centres in a non-square box', () {
      final canvas = TestRecordingCanvas();
      HoopsIconPainter(
        HoopsIcon.check,
        HoopsColors.ink,
      ).paint(canvas, const Size(96, 48));
      final calls = [for (final call in canvas.invocations) call.invocation];
      expect(calls[1].memberName, #translate);
      expect(calls[1].positionalArguments, [24.0, 0.0]);
      expect(calls[2].memberName, #scale);
      expect(calls[2].positionalArguments.first, 2.0);
    });

    test('repaints only when the icon or colour changes', () {
      final painter = HoopsIconPainter(HoopsIcon.bolt, HoopsColors.ink);
      expect(
        painter.shouldRepaint(
          HoopsIconPainter(HoopsIcon.bolt, HoopsColors.ink),
        ),
        isFalse,
      );
      expect(
        painter.shouldRepaint(
          HoopsIconPainter(HoopsIcon.bolt, HoopsColors.orange),
        ),
        isTrue,
      );
      expect(
        painter.shouldRepaint(
          HoopsIconPainter(HoopsIcon.target, HoopsColors.ink),
        ),
        isTrue,
      );
    });
  });

  test(
    'categoryIconFor maps the legacy CATEGORY_ICONS and falls back to the ball',
    () {
      expect(categoryIconFor('geography'), HoopsIcon.globe);
      expect(categoryIconFor('history'), HoopsIcon.clock);
      expect(categoryIconFor('logo'), HoopsIcon.shield);
      expect(categoryIconFor('guess-whos-missing'), HoopsIcon.missing);
      expect(categoryIconFor('guess-the-player'), HoopsIcon.player);
      expect(categoryIconFor('rookies'), HoopsIcon.basketball);
    },
  );

  group('HoopsIconView', () {
    HoopsIconPainter painterOf(WidgetTester tester) =>
        tester.widget<CustomPaint>(find.byType(CustomPaint)).painter
            as HoopsIconPainter;

    testWidgets('takes the default size and the surrounding text colour', (
      tester,
    ) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: DefaultTextStyle(
              style: TextStyle(color: HoopsColors.crimson),
              child: HoopsIconView(HoopsIcon.arrow),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(HoopsIconView)), const Size.square(18));
      expect(painterOf(tester).color, HoopsColors.crimson);
    });

    testWidgets('an explicit size and colour win', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: DefaultTextStyle(
              style: TextStyle(color: HoopsColors.crimson),
              child: HoopsIconView(
                HoopsIcon.arrow,
                size: 28,
                color: HoopsColors.grass,
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(HoopsIconView)), const Size.square(28));
      expect(painterOf(tester).color, HoopsColors.grass);
    });

    testWidgets('falls back to ink without a text colour', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: HoopsIconView(HoopsIcon.globe)),
        ),
      );
      expect(painterOf(tester).color, HoopsColors.ink);
    });

    testWidgets('is decorative unless labelled', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              HoopsIconView(HoopsIcon.globe),
              HoopsIconView(HoopsIcon.trophy, semanticLabel: 'Winner'),
            ],
          ),
        ),
      );
      expect(find.bySemanticsLabel('Winner'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Winner')),
        matchesSemantics(label: 'Winner', isImage: true),
      );
      expect(
        tester.getSemantics(
          find.byWidgetPredicate(
            (w) => w is HoopsIconView && w.icon == HoopsIcon.globe,
          ),
        ),
        isNot(matchesSemantics(isImage: true)),
      );
      semantics.dispose();
    });
  });

  group('Wordmark', () {
    setUpAll(loadFonts);

    testWidgets('spells the name in caps and reads it as written', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        app(const Center(child: Wordmark(animate: false))),
      );
      expect(find.text('HOOPS TRIVIA'), findsOneWidget);
      expect(find.bySemanticsLabel('Hoops Trivia'), findsOneWidget);
      final style = tester.widget<Text>(find.text('HOOPS TRIVIA')).style;
      expect(style?.fontFamily, 'Anton');
      expect(style?.fontSize, 18);
      expect(style?.color, HoopsColors.ink);
      expect(find.byType(Entrance), findsNothing);
      semantics.dispose();
    });

    testWidgets('the light version is white', (tester) async {
      await tester.pumpWidget(
        app(const Center(child: Wordmark(light: true, animate: false))),
      );
      expect(
        tester.widget<Text>(find.text('HOOPS TRIVIA')).style?.color,
        HoopsColors.white,
      );
    });

    testWidgets('a 18 pt ball 8 pt before the name', (tester) async {
      await tester.pumpWidget(
        app(const Center(child: Wordmark(animate: false))),
      );
      final row = tester.getRect(find.byType(Wordmark));
      final name = tester.getRect(find.text('HOOPS TRIVIA'));
      expect(name.left - row.left, 18 + 8);
      expect(
        row.height,
        closeTo(27, 0.01),
        reason: '18 pt Anton at line-height 1.5',
      );
    });

    testWidgets('drops in and the ball spins into place', (tester) async {
      await tester.pumpWidget(app(const Center(child: Wordmark())));
      final entrances = find.byType(Entrance);
      expect(entrances, findsNWidgets(2));
      final outer = tester.widget<Entrance>(entrances.first);
      final ball = tester.widget<Entrance>(entrances.last);
      expect(outer.keyframes, Keyframes.fadeSlideDown);
      expect(ball.keyframes, Keyframes.dotSpin);
      expect(ball.delay, const Duration(milliseconds: 200));
      expect(ball.duration, const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
    });
  });

  group('CourtArc', () {
    testWidgets(
      'three circles and a fainter half-court line, fitted to the box',
      (tester) async {
        await tester.pumpWidget(
          const Center(
            child: SizedBox(width: 400, height: 200, child: CourtArc()),
          ),
        );
        final ink = HoopsColors.ink.withValues(alpha: 0.08);
        final line = HoopsColors.ink.withValues(alpha: 0.08 * 0.6);
        expect(
          tester.renderObject(find.byType(CourtArc)),
          paints
            ..translate(x: 100, y: 0)
            ..scale(x: 0.5)
            ..circle(
              x: 200,
              y: 200,
              radius: 180,
              color: ink,
              style: PaintingStyle.stroke,
            )
            ..circle(radius: 120, color: ink)
            ..circle(radius: 60, color: ink)
            ..line(
              p1: const Offset(0, 200),
              p2: const Offset(400, 200),
              color: line,
            ),
        );
        bool hairline(Symbol method, List<dynamic> arguments) =>
            switch (arguments.lastOrNull) {
              final Paint paint => (paint.strokeWidth - 1.2).abs() < 1e-6,
              _ => true,
            };
        expect(
          tester.renderObject(find.byType(CourtArc)),
          paints..everything(hairline),
        );
      },
    );

    testWidgets('takes the stroke colour and opacity it is given', (
      tester,
    ) async {
      await tester.pumpWidget(
        const Center(
          child: SizedBox.square(
            dimension: 400,
            child: CourtArc(stroke: HoopsColors.white, opacity: 0.1),
          ),
        ),
      );
      expect(
        tester.renderObject(find.byType(CourtArc)),
        paints..circle(
          radius: 180,
          color: HoopsColors.white.withValues(alpha: 0.1),
        ),
      );
    });
  });

  group('PaperGrain', () {
    bool multipliedTile(Symbol method, List<dynamic> arguments) =>
        switch (arguments) {
          [_, Paint(blendMode: BlendMode.multiply, shader: ImageShader())] =>
            method == #drawRect,
          _ => false,
        };

    testWidgets('fills its box with a single multiplied, tiled draw', (
      tester,
    ) async {
      await tester.pumpWidget(
        const Center(
          child: SizedBox(width: 300, height: 600, child: PaperGrain()),
        ),
      );
      final grain = tester.renderObject(find.byType(PaperGrain));
      expect(grain, paints..rect(rect: const Rect.fromLTWH(0, 0, 300, 600)));
      expect(grain, paints..something(multipliedTile));
      expect(grain, paintsExactlyCountTimes(#drawRect, 1));
    });
  });
}
