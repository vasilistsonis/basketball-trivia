import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

void main() {
  setUpAll(loadFonts);

  group('Notice', () {
    testWidgets('quiet mono, as written, with the 1 dvh gap below', (
      tester,
    ) async {
      useScreen(tester);
      await tester.pumpWidget(
        page(const Notice('Saved games are off on this device.')),
      );
      final text = find.text('Saved games are off on this device.');
      final style = tester.widget<Text>(text).style;
      expect(style?.fontFamily, HoopsType.monoFamily);
      expect(style?.fontSize, 11);
      expect(style?.letterSpacing, closeTo(0.44, 1e-9));
      expect(style?.color, HoopsColors.ink3);
      expect(
        tester.getSize(find.byType(Notice)).height,
        closeTo(tester.getSize(text).height + 9.56, 1e-9),
      );
    });

    testWidgets('crimson for errors', (tester) async {
      await tester.pumpWidget(
        page(const Notice('Use two different names.', error: true)),
      );
      expect(
        tester.widget<Text>(find.text('Use two different names.')).style?.color,
        HoopsColors.crimson,
      );
    });

    testWidgets('VoiceOver announces it when it appears', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        page(const Notice('Use two different names.', error: true)),
      );
      expect(
        tester.getSemantics(find.byType(Notice)),
        matchesSemantics(
          label: 'Use two different names.',
          isLiveRegion: true,
          textDirection: TextDirection.ltr,
        ),
      );
      semantics.dispose();
    });

    // Legacy: the setup tip was a plain <p>; only the error had
    // role="alert".
    testWidgets('a tip is read in place, not announced', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        page(const Notice('Tip off starts a fresh game.')),
      );
      expect(
        tester.getSemantics(find.byType(Notice)),
        isSemantics(label: 'Tip off starts a fresh game.', isLiveRegion: false),
      );
      semantics.dispose();
    });

    // Legacy: the Home storage warning was role="status".
    testWidgets('a status notice can still announce itself', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        page(
          const Notice('Saved games are off on this device.', liveRegion: true),
        ),
      );
      expect(
        tester.getSemantics(find.byType(Notice)),
        isSemantics(
          label: 'Saved games are off on this device.',
          isLiveRegion: true,
        ),
      );
      semantics.dispose();
    });

    // The setup screen shows the error in the tip's place, so the two share
    // a semantics node: a live tip would be announced again as the error
    // clears.
    testWidgets('an error that clears back to a tip is not announced again', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      const tip = 'Tip off starts a fresh game.';
      const error = 'Use two different names.';
      final showError = ValueNotifier(false);
      addTearDown(showError.dispose);
      await tester.pumpWidget(
        page(
          ValueListenableBuilder(
            valueListenable: showError,
            builder: (context, on, _) =>
                on ? const Notice(error, error: true) : const Notice(tip),
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(Notice));
      expect(node, isSemantics(label: tip, isLiveRegion: false));

      showError.value = true;
      await tester.pump();
      expect(
        tester.getSemantics(find.byType(Notice)),
        isSemantics(label: error, isLiveRegion: true),
      );

      showError.value = false;
      await tester.pump();
      final cleared = tester.getSemantics(find.byType(Notice));
      expect(cleared.id, node.id, reason: 'the same node, as on the screen');
      expect(cleared, isSemantics(label: tip, isLiveRegion: false));
      semantics.dispose();
    });
  });

  group('ErrorBanner', () {
    const message = 'Couldn’t load the latest questions. Playing offline.';

    testWidgets('a crimson outline on a crimson wash, inside the gutters', (
      tester,
    ) async {
      useScreen(tester);
      await tester.pumpWidget(
        page(ErrorBanner(message: message, onDismiss: () {})),
      );
      final box = find
          .descendant(
            of: find.byType(ErrorBanner),
            matching: find.byType(DecoratedBox),
          )
          .first;
      expect(
        tester.widget<DecoratedBox>(box).decoration,
        BoxDecoration(
          color: HoopsColors.errorWash,
          border: Border.all(color: HoopsColors.crimson, width: 1.5),
        ),
      );
      final rect = tester.getRect(box);
      expect(rect.left, 22);
      expect(rect.right, 440 - 22);
      expect(rect.top - tester.getRect(find.byType(ErrorBanner)).top, 8);
      final style = tester.widget<Text>(find.text(message)).style;
      expect(style?.fontSize, 11);
      expect(style?.color, HoopsColors.crimson);
    });

    testWidgets('dismisses from anywhere beside the button, edge to edge', (
      tester,
    ) async {
      useScreen(tester);
      var dismissed = 0;
      await tester.pumpWidget(
        page(ErrorBanner(message: message, onDismiss: () => dismissed++)),
      );
      final box = tester.getRect(
        find
            .descendant(
              of: find.byType(ErrorBanner),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final button = tester.getRect(find.bySemanticsLabel('Dismiss error'));
      expect(button.width, greaterThanOrEqualTo(32));
      await expectTapsAcross(
        tester,
        Rect.fromLTRB(button.left, box.top, box.right, box.bottom),
        () => dismissed,
      );
    });

    testWidgets('the message itself is not a button', (tester) async {
      var dismissed = 0;
      await tester.pumpWidget(
        page(ErrorBanner(message: message, onDismiss: () => dismissed++)),
      );
      await tester.tap(find.text(message), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(dismissed, 0);
    });

    testWidgets('announced, with a labelled dismiss button', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        page(ErrorBanner(message: message, onDismiss: () {})),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Dismiss error')),
        matchesSemantics(
          label: 'Dismiss error',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.byType(ErrorBanner)),
        isSemantics(isLiveRegion: true, label: message),
      );
      semantics.dispose();
    });
  });
}
