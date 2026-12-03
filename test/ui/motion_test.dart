import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

Matcher poseCloseTo(MotionPose expected) => isA<MotionPose>()
    .having((p) => p.opacity, 'opacity', closeTo(expected.opacity, 1e-9))
    .having((p) => p.dx, 'dx', closeTo(expected.dx, 1e-9))
    .having((p) => p.dy, 'dy', closeTo(expected.dy, 1e-9))
    .having((p) => p.scale, 'scale', closeTo(expected.scale, 1e-9))
    .having((p) => p.turns, 'turns', closeTo(expected.turns, 1e-9));

/// The opacity and transform an [Entrance] or [ScorePop] currently applies.
({double opacity, Matrix4 transform}) applied(
  WidgetTester tester,
  Finder subject,
) {
  final opacities = find.descendant(
    of: subject,
    matching: find.byType(Opacity),
  );
  final transform = find
      .descendant(of: subject, matching: find.byType(Transform))
      .first;
  return (
    opacity: opacities.evaluate().isEmpty
        ? 1
        : tester.widget<Opacity>(opacities.first).opacity,
    transform: tester.widget<Transform>(transform).transform,
  );
}

void main() {
  group('MotionPose', () {
    test('composes like CSS translate() rotate() scale()', () {
      const pose = MotionPose(dx: 10, dy: 0, turns: 0.25, scale: 2);
      final point = MatrixUtils.transformPoint(
        pose.transform,
        const Offset(1, 0),
      );
      expect(point.dx, closeTo(10, 1e-9));
      expect(point.dy, closeTo(2, 1e-9));
    });

    test('rest is the identity', () {
      expect(MotionPose.rest.transform, Matrix4.identity());
      expect(MotionPose.rest.opacity, 1);
    });

    test('withoutTravel keeps only the opacity', () {
      const pose = MotionPose(
        opacity: 0.3,
        dx: 4,
        dy: 5,
        scale: 0.8,
        turns: 0.1,
      );
      expect(pose.withoutTravel, const MotionPose(opacity: 0.3));
    });

    test('lerps every channel', () {
      expect(
        MotionPose.lerp(
          const MotionPose(opacity: 0, dy: 16, scale: 0.8),
          MotionPose.rest,
          0.25,
        ),
        poseCloseTo(const MotionPose(opacity: 0.25, dy: 12, scale: 0.85)),
      );
    });

    test('equality is by value', () {
      final computed = MotionPose.lerp(
        MotionPose.rest,
        const MotionPose(dy: 6),
        0.5,
      );
      expect(computed, const MotionPose(dy: 3));
      expect(computed.hashCode, const MotionPose(dy: 3).hashCode);
      expect(computed, isNot(const MotionPose(dx: 3)));
    });
  });

  group('Keyframes', () {
    test('two stops ease over the whole run', () {
      const curve = HoopsMotion.easeOut;
      expect(
        Keyframes.fadeSlideUp.at(0, curve),
        poseCloseTo(const MotionPose(opacity: 0, dy: 16)),
      );
      expect(
        Keyframes.fadeSlideUp.at(0.4, curve),
        poseCloseTo(
          MotionPose.lerp(
            const MotionPose(opacity: 0, dy: 16),
            MotionPose.rest,
            curve.transform(0.4),
          ),
        ),
      );
      expect(Keyframes.fadeSlideUp.at(1, curve), MotionPose.rest);
    });

    test('the curve applies to each segment, as in CSS', () {
      final [(_, first), (_, middle), (_, last)] = Keyframes.resultSlam.stops;
      const curve = Curves.easeIn;
      expect(
        Keyframes.resultSlam.at(0.3, curve),
        poseCloseTo(MotionPose.lerp(first, middle, curve.transform(0.5))),
      );
      expect(Keyframes.resultSlam.at(0.6, curve), poseCloseTo(middle));
      expect(
        Keyframes.resultSlam.at(0.8, curve),
        poseCloseTo(MotionPose.lerp(middle, last, curve.transform(0.5))),
      );
    });

    test('Fifty Fifty eliminations rest at 35 %', () {
      expect(
        Keyframes.optionElim.at(1, Curves.linear),
        const MotionPose(opacity: 0.35),
      );
    });

    test('every preset starts at 0 and ends at 1 in order', () {
      const presets = [
        Keyframes.fadeIn,
        Keyframes.fadeSlideUp,
        Keyframes.fadeSlideDown,
        Keyframes.fadeSlideRight,
        Keyframes.titleReveal,
        Keyframes.countUp,
        Keyframes.cardSlideUp,
        Keyframes.resultSlam,
        Keyframes.goTitleSlam,
        Keyframes.dotSpin,
        Keyframes.slotStamp,
        Keyframes.optionElim,
      ];
      for (final preset in presets) {
        final offsets = [for (final (at, _) in preset.stops) at];
        expect(offsets.first, 0);
        expect(offsets.last, 1);
        expect(offsets, orderedEquals([...offsets]..sort()));
      }
    });
  });

  group('Entrance', () {
    final subject = find.byType(Entrance);

    Widget entrance({
      Duration delay = Duration.zero,
      bool reduceMotion = false,
      VoidCallback? onTap,
    }) => app(
      Center(
        child: Entrance(
          delay: delay,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: const SizedBox.square(dimension: 80),
          ),
        ),
      ),
      reduceMotion: reduceMotion,
    );

    testWidgets(
      'holds the first pose through the delay, then plays, then rests',
      (tester) async {
        await tester.pumpWidget(
          entrance(delay: const Duration(milliseconds: 100)),
        );
        var now = applied(tester, subject);
        expect(now.opacity, 0);
        expect(now.transform.getTranslation().y, closeTo(16, 1e-9));

        await tester.pump(const Duration(milliseconds: 100));
        expect(applied(tester, subject).opacity, closeTo(0, 1e-9));

        await tester.pump(const Duration(milliseconds: 200));
        final eased = HoopsMotion.easeOut.transform(0.5);
        now = applied(tester, subject);
        expect(now.opacity, closeTo(eased, 1e-6));
        expect(
          now.transform.getTranslation().y,
          closeTo(16 * (1 - eased), 1e-6),
        );

        await tester.pump(const Duration(milliseconds: 200));
        now = applied(tester, subject);
        expect(now.opacity, 1);
        expect(now.transform, Matrix4.identity());
      },
    );

    testWidgets(
      'with Reduce Motion it fades on the same clock without moving',
      (tester) async {
        await tester.pumpWidget(entrance(reduceMotion: true));
        expect(applied(tester, subject).opacity, 0);
        expect(applied(tester, subject).transform, Matrix4.identity());

        await tester.pump(const Duration(milliseconds: 200));
        final now = applied(tester, subject);
        expect(now.opacity, closeTo(HoopsMotion.easeOut.transform(0.5), 1e-6));
        expect(now.transform, Matrix4.identity());
      },
    );

    testWidgets('never blocks taps, even before it shows', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        entrance(delay: const Duration(seconds: 1), onTap: () => taps++),
      );
      await tester.tap(find.byType(Entrance));
      expect(taps, 1);
      await tester.pumpAndSettle();
    });
  });

  group('PressScale', () {
    double scaleOf(WidgetTester tester) =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

    Widget button({VoidCallback? onPressed, bool reduceMotion = false}) => app(
      Center(
        child: PressScale(
          onPressed: onPressed,
          semanticLabel: 'Go',
          child: const SizedBox(width: 200, height: 60),
        ),
      ),
      reduceMotion: reduceMotion,
    );

    testWidgets('shrinks to 97 % under the finger and fires on release', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(button(onPressed: () => taps++));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressScale)),
      );
      await tester.pump();
      expect(scaleOf(tester), HoopsMotion.pressScale);
      final animated = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(animated.duration, HoopsMotion.press);
      expect(animated.curve, HoopsMotion.easeOut);
      expect(taps, 0);

      await gesture.up();
      await tester.pump();
      expect(scaleOf(tester), 1);
      expect(taps, 1);
    });

    testWidgets('a cancelled press springs back without firing', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(button(onPressed: () => taps++));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressScale)),
      );
      await tester.pump();
      await gesture.moveBy(const Offset(0, 300));
      await gesture.up();
      await tester.pump();
      expect(scaleOf(tester), 1);
      expect(taps, 0);
    });

    testWidgets('Reduce Motion keeps it still', (tester) async {
      await tester.pumpWidget(button(onPressed: () {}, reduceMotion: true));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressScale)),
      );
      await tester.pump();
      expect(scaleOf(tester), 1);
      await gesture.up();
    });

    testWidgets('disabled: no feedback, no tap, announced as dimmed', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(button());
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressScale)),
      );
      await tester.pump();
      expect(scaleOf(tester), 1);
      await gesture.up();
      expect(
        tester.getSemantics(find.byType(PressScale)),
        matchesSemantics(
          label: 'Go',
          isButton: true,
          hasEnabledState: true,
          isFocusable: false,
        ),
      );
      semantics.dispose();
    });

    testWidgets('activates from a hardware keyboard', (tester) async {
      var taps = 0;
      await tester.pumpWidget(button(onPressed: () => taps++));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(taps, 2);
    });
  });

  group('PressFeedback', () {
    testWidgets('dims to the pressed opacity', (tester) async {
      await tester.pumpWidget(
        app(
          const PressFeedback(
            pressed: true,
            pressedOpacity: 0.6,
            scale: 0.92,
            child: SizedBox(),
          ),
        ),
      );
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0.6,
      );
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        0.92,
      );
    });

    testWidgets('adds no opacity layer when it doesn\'t dim', (tester) async {
      await tester.pumpWidget(
        app(const PressFeedback(pressed: true, child: SizedBox())),
      );
      expect(find.byType(AnimatedOpacity), findsNothing);
    });
  });

  group('ScorePop', () {
    const style = TextStyle(fontSize: 46, color: HoopsColors.white);
    final subject = find.byType(ScorePop);

    Widget score(int value, {bool reduceMotion = false}) => app(
      Center(
        child: ScorePop(value: value, style: style),
      ),
      reduceMotion: reduceMotion,
    );

    Color? colorOf(WidgetTester tester) => tester
        .widget<Text>(find.descendant(of: subject, matching: find.byType(Text)))
        .style
        ?.color;

    testWidgets('shows the first value zero-padded, without a pop', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(score(5));
      expect(find.text('05'), findsOneWidget);
      expect(find.bySemanticsLabel('5'), findsOneWidget);
      expect(applied(tester, subject).transform, Matrix4.identity());
      expect(colorOf(tester), isSameColorAs(HoopsColors.white));
      semantics.dispose();
    });

    testWidgets('pops up in orange when the value changes, and settles', (
      tester,
    ) async {
      await tester.pumpWidget(score(5));
      await tester.pumpWidget(score(6));
      expect(find.text('06'), findsOneWidget);
      final start = applied(tester, subject).transform;
      expect(start.getTranslation().y, closeTo(-6, 1e-9));
      expect(start.getMaxScaleOnAxis(), closeTo(1.18, 1e-6));
      expect(colorOf(tester), isSameColorAs(HoopsColors.orange));

      await tester.pump(const Duration(milliseconds: 500));
      expect(applied(tester, subject).transform, Matrix4.identity());
      expect(colorOf(tester), isSameColorAs(HoopsColors.white));
    });

    testWidgets('a rebuild with the same value doesn\'t pop', (tester) async {
      await tester.pumpWidget(score(5));
      await tester.pumpWidget(score(5));
      expect(applied(tester, subject).transform, Matrix4.identity());
      expect(colorOf(tester), isSameColorAs(HoopsColors.white));
    });

    testWidgets('Reduce Motion keeps the colour flash and drops the jump', (
      tester,
    ) async {
      await tester.pumpWidget(score(5, reduceMotion: true));
      await tester.pumpWidget(score(6, reduceMotion: true));
      expect(applied(tester, subject).transform, Matrix4.identity());
      expect(colorOf(tester), isSameColorAs(HoopsColors.orange));
      await tester.pumpAndSettle();
      expect(colorOf(tester), isSameColorAs(HoopsColors.white));
    });
  });
}
