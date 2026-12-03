import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

void main() {
  group('Pressable', () {
    late List<bool> states;
    late int taps;

    setUp(() {
      states = [];
      taps = 0;
    });

    Widget control({bool enabled = true, String? label, bool? selected}) => app(
      Center(
        child: Pressable(
          onPressed: enabled ? () => taps++ : null,
          semanticLabel: label,
          selected: selected,
          builder: (context, pressed) {
            states.add(pressed);
            return const SizedBox(
              width: 120,
              height: 50,
              child: Text('Next question'),
            );
          },
        ),
      ),
    );

    testWidgets('is pressed from touch-down to release', (tester) async {
      await tester.pumpWidget(control());
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Pressable)),
      );
      await tester.pump();
      expect(states.last, isTrue);
      expect(taps, 0);
      await gesture.up();
      await tester.pump();
      expect(states.last, isFalse);
      expect(taps, 1);
    });

    testWidgets('a press that slides away is cancelled', (tester) async {
      await tester.pumpWidget(control());
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Pressable)),
      );
      await tester.pump();
      await gesture.moveBy(const Offset(0, 200));
      await tester.pump();
      expect(states.last, isFalse);
      await gesture.up();
      expect(taps, 0);
    });

    testWidgets('disabled controls never look pressed', (tester) async {
      await tester.pumpWidget(control(enabled: false));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Pressable)),
      );
      await tester.pump();
      expect(states, everyElement(isFalse));
      await gesture.up();
      expect(taps, 0);
    });

    testWidgets('disabling a pressed control releases it', (tester) async {
      await tester.pumpWidget(control());
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Pressable)),
      );
      await tester.pump();
      expect(states.last, isTrue);
      await tester.pumpWidget(control(enabled: false));
      expect(states.last, isFalse);
      await gesture.up();
      expect(taps, 0);
    });

    testWidgets('a button merging the text inside it, or with its own label', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(control(selected: false));
      expect(
        tester.getSemantics(find.byType(Pressable)),
        isSemantics(
          label: 'Next question',
          isButton: true,
          isEnabled: true,
          hasSelectedState: true,
          isSelected: false,
          hasTapAction: true,
        ),
      );

      await tester.pumpWidget(control(label: 'Skip'));
      expect(find.bySemanticsLabel('Next question'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Skip')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('VoiceOver can activate it', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(control(label: 'Skip'));
      tester.semantics.tap(find.semantics.byLabel('Skip'));
      expect(taps, 1);
      semantics.dispose();
    });
  });

  group('HitSlop', () {
    testWidgets('tells controls inside whether their hit area is extended', (
      tester,
    ) async {
      late bool inside;
      late bool outside;
      late double insideHeight;
      late double outsideHeight;
      await tester.pumpWidget(
        Column(
          children: [
            Builder(
              builder: (context) {
                outside = HitSlop.extendsHitArea(context);
                outsideHeight = HitSlop.minHeightFor(context, 36);
                return const SizedBox();
              },
            ),
            HitSlop(
              padding: EdgeInsets.zero,
              child: Builder(
                builder: (context) {
                  inside = HitSlop.extendsHitArea(context);
                  insideHeight = HitSlop.minHeightFor(context, 36);
                  return const SizedBox();
                },
              ),
            ),
          ],
        ),
      );
      expect((outside, outsideHeight), (false, HoopsLayout.minTapTarget));
      expect((inside, insideHeight), (true, 36));
    });

    testWidgets('lays its child out inside the padding', (tester) async {
      await tester.pumpWidget(
        const Center(
          child: HitSlop(
            padding: EdgeInsets.fromLTRB(22, 12, 22, 8),
            child: SizedBox(width: 100, height: 36),
          ),
        ),
      );
      expect(tester.getSize(find.byType(HitSlop)), const Size(144, 56));
    });

    testWidgets('delivers taps in the padding to the nearest control', (
      tester,
    ) async {
      var left = 0;
      var right = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              child: HitSlop(
                padding: const EdgeInsets.all(20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: () => left++,
                      child: const ColoredBox(
                        color: HoopsColors.ink,
                        child: SizedBox(width: 40, height: 20),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => right++,
                      child: const ColoredBox(
                        color: HoopsColors.ink,
                        child: SizedBox(width: 40, height: 40),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      // The slop is 20 pt all round a 260 x 40 row; the left control is
      // 20 pt tall, centred in it.
      await expectTapsAcross(
        tester,
        const Rect.fromLTWH(0, 0, 60, 80),
        () => left,
      );
      await expectTapsAcross(
        tester,
        const Rect.fromLTWH(240, 0, 60, 80),
        () => right,
      );
      await tester.tapAt(const Offset(150, 5));
      await tester.tapAt(const Offset(150, 40));
      expect((left, right), (5, 5));
    });
  });
}
