import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

import 'harness.dart';

void main() {
  test('colours are the legacy :root tokens', () {
    const tokens = {
      '#F2EEE5': HoopsColors.paper,
      '#E9E3D5': HoopsColors.paper2,
      '#D9D2C0': HoopsColors.paperEdge,
      '#111111': HoopsColors.ink,
      '#2A2724': HoopsColors.ink2,
      '#6B655B': HoopsColors.ink3,
      '#A39C8C': HoopsColors.ink4,
      '#E85D1E': HoopsColors.orange,
      '#B83E0A': HoopsColors.orangeInk,
      '#10523A': HoopsColors.court,
      '#1E6A4D': HoopsColors.court2,
      '#B5311A': HoopsColors.crimson,
      '#2F7A52': HoopsColors.grass,
    };
    for (final MapEntry(key: hex, value: color) in tokens.entries) {
      expect(color, hexColor(hex), reason: hex);
    }
    expect(HoopsColors.scrim, HoopsColors.ink.withValues(alpha: 0.55));
  });

  group('hexColor', () {
    test('parses #RRGGBB in either case', () {
      expect(hexColor('#3B4D8A'), const Color(0xFF3B4D8A));
      expect(hexColor('#e85d1e'), HoopsColors.orange);
    });

    test('rejects anything else', () {
      for (final bad in [
        '3B4D8A',
        '#FFF',
        '#3B4D8AFF',
        '#GGGGGG',
        '',
        ' #3B4D8A',
      ]) {
        expect(() => hexColor(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('HoopsType', () {
    test(
      'display is Anton with the tight leading spread evenly, tracking in em',
      () {
        final style = HoopsType.display(30);
        expect(style.fontFamily, 'Anton');
        expect(style.height, 0.86);
        expect(style.leadingDistribution, TextLeadingDistribution.even);
        expect(style.letterSpacing, closeTo(-0.3, 1e-9));
        expect(style.fontFeatures, isNull);
        expect(HoopsType.display(46, tabular: true).fontFeatures, [
          const FontFeature.tabularFigures(),
        ]);
        expect(
          HoopsType.display(26, height: null).height,
          kTextHeightNone,
          reason: 'line-height: normal',
        );
      },
    );

    test('mono is 10 pt IBM Plex Mono, 0.12 em, ink-3', () {
      final style = HoopsType.mono();
      expect(style.fontFamily, 'IBM Plex Mono');
      expect(style.fontSize, 10);
      expect(style.letterSpacing, closeTo(1.2, 1e-9));
      expect(style.color, HoopsColors.ink3);
      expect(style.height, 1.5);
    });

    test('label is the bold body face, 11 pt, 0.14 em', () {
      final style = HoopsType.label();
      expect(style.fontFamily, 'Helvetica Neue');
      expect(style.fontWeight, FontWeight.w700);
      expect(style.letterSpacing, closeTo(1.54, 1e-9));
    });

    test('body is Helvetica Neue with the page tracking and line height', () {
      final style = HoopsType.body();
      expect(style.fontFamily, 'Helvetica Neue');
      expect(style.fontFamilyFallback, ['Helvetica', 'Arial']);
      expect(style.fontSize, 16);
      expect(style.letterSpacing, closeTo(-0.08, 1e-9));
      expect(style.height, 1.5);
    });
  });

  group('HoopsLayout', () {
    Future<T> measure<T>(
      WidgetTester tester,
      Size size,
      T Function(BuildContext) read,
    ) async {
      useScreen(tester, size: size);
      late T value;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              value = read(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return value;
    }

    testWidgets('dvh clamps follow the screen height', (tester) async {
      double fontSize(BuildContext context) =>
          HoopsLayout.clampDvh(context, 22, 3, 26);
      expect(await measure(tester, iPhone, fontSize), 26);
      expect(await measure(tester, iPhoneSE, fontSize), 22);
      expect(
        await measure(
          tester,
          const Size(390, 844),
          (context) => HoopsLayout.clampDvh(context, 12, 1.9, 18),
        ),
        closeTo(16.036, 1e-9),
      );
    });

    testWidgets('short screens are the max-height: 700px ones', (tester) async {
      expect(await measure(tester, iPhoneSE, HoopsLayout.isShort), isTrue);
      expect(await measure(tester, iPhone, HoopsLayout.isShort), isFalse);
      expect(await measure(tester, iPhone, HoopsLayout.isNarrow), isTrue);
    });

    testWidgets('gaps give way to larger text, and only to larger text', (
      tester,
    ) async {
      useScreen(tester);
      Future<({double scale, double gap})> at(TextScaler scaler) async {
        late ({double scale, double gap}) value;
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: scaler),
                child: Builder(
                  builder: (context) {
                    value = (
                      scale: HoopsLayout.textScale(context),
                      gap: HoopsLayout.gap(context, 26),
                    );
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
        );
        return value;
      }

      expect(await at(TextScaler.noScaling), (scale: 1.0, gap: 26.0));
      final larger = await at(const TextScaler.linear(1.3));
      expect(larger.scale, closeTo(1.3, 1e-9));
      expect(larger.gap, closeTo(20, 1e-9));
      final smaller = await at(const TextScaler.linear(0.8));
      expect(smaller.scale, closeTo(0.8, 1e-9));
      expect(smaller.gap, 26);
    });
  });

  group('HoopsMotion', () {
    test('curves are the CSS cubic-beziers', () {
      expect(HoopsMotion.easeOut, const Cubic(0.16, 1, 0.3, 1));
      expect(HoopsMotion.easeStandard, const Cubic(0.4, 0, 0.2, 1));
      expect(HoopsMotion.easePop, const Cubic(0.34, 1.56, 0.64, 1));
      expect(HoopsMotion.press, const Duration(milliseconds: 120));
      expect(HoopsMotion.state, const Duration(milliseconds: 220));
    });

    test('stagger spaces items from a start', () {
      expect(
        HoopsMotion.stagger(
          3,
          start: const Duration(milliseconds: 100),
          step: const Duration(milliseconds: 40),
        ),
        const Duration(milliseconds: 220),
      );
    });

    testWidgets('reduced follows the system Reduce Motion setting', (
      tester,
    ) async {
      for (final reduce in [true, false]) {
        late bool reduced;
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) {
                reduced = HoopsMotion.reduced(context);
                return const SizedBox.shrink();
              },
            ),
            reduceMotion: reduce,
          ),
        );
        expect(reduced, reduce);
      }
    });

    // iOS sends Reduce Motion as AccessibilityFeatures.reduceMotion and
    // never sets disableAnimations (Flutter's media_query.dart says so).
    testWidgets('iOS Reduce Motion counts even outside a ReduceMotionScope', (
      tester,
    ) async {
      setReduceMotion(true);
      late bool reduced;
      late bool disableAnimations;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            reduced = HoopsMotion.reduced(context);
            disableAnimations = MediaQuery.disableAnimationsOf(context);
            return const SizedBox.shrink();
          },
        ),
      );
      expect(disableAnimations, isFalse, reason: 'what iOS reports');
      expect(reduced, isTrue);
    });

    testWidgets('so does the disableAnimations flag other platforms send', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      late bool reduced;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              reduced = HoopsMotion.reduced(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(reduced, isTrue);
    });
  });

  group('ReduceMotionScope', () {
    testWidgets('folds iOS Reduce Motion into disableAnimations', (
      tester,
    ) async {
      useScreen(tester);
      late MediaQueryData outside;
      late MediaQueryData inside;
      Widget probe() => Builder(
        builder: (context) {
          outside = MediaQuery.of(context);
          return ReduceMotionScope(
            child: Builder(
              builder: (context) {
                inside = MediaQuery.of(context);
                return const SizedBox.shrink();
              },
            ),
          );
        },
      );

      await tester.pumpWidget(probe());
      expect(inside, outside, reason: 'nothing changes while it is off');

      setReduceMotion(true);
      await tester.pumpWidget(probe());
      expect(outside.disableAnimations, isFalse);
      expect(inside.disableAnimations, isTrue);
      expect(
        inside.copyWith(disableAnimations: false),
        outside,
        reason: 'every other value passes through',
      );
    });

    testWidgets(
      'turning Reduce Motion on or off while the app runs reaches widgets '
      'that read it once, without remounting them',
      (tester) async {
        final seen = <bool>[];
        await tester.pumpWidget(app(_MotionProbe(seen)));
        final probe = tester.state(find.byType(_MotionProbe));

        setReduceMotion(true);
        await tester.pump();
        setReduceMotion(false);
        await tester.pump();

        expect(seen, [false, true, false]);
        expect(tester.state(find.byType(_MotionProbe)), same(probe));
      },
    );

    testWidgets('keeps disableAnimations on when the platform sets it', (
      tester,
    ) async {
      late bool disableAnimations;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ReduceMotionScope(
            child: Builder(
              builder: (context) {
                disableAnimations = MediaQuery.disableAnimationsOf(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(disableAnimations, isTrue);
    });
  });

  group('buildHoopsTheme', () {
    test('paper and ink, an orange caret and selection, no splashes', () {
      final theme = buildHoopsTheme();
      expect(theme.platform, TargetPlatform.iOS);
      expect(theme.scaffoldBackgroundColor, HoopsColors.paper);
      expect(theme.colorScheme.onSurface, HoopsColors.ink);
      expect(theme.textTheme.bodyMedium?.color, HoopsColors.ink);
      expect(theme.splashFactory, NoSplash.splashFactory);
      expect(theme.splashColor, Colors.transparent);
      expect(theme.highlightColor, Colors.transparent);
      expect(theme.hoverColor, Colors.transparent);
      expect(theme.textSelectionTheme.cursorColor, HoopsColors.orange);
      expect(theme.textSelectionTheme.selectionHandleColor, HoopsColors.orange);
      expect(
        theme.textSelectionTheme.selectionColor,
        HoopsColors.orange.withValues(alpha: 0.3),
      );
      expect(theme.cupertinoOverrideTheme?.primaryColor, HoopsColors.orange);
    });

    testWidgets('Material ink responses paint no splash', (tester) async {
      await tester.pumpWidget(
        app(
          Material(
            child: Center(
              child: InkWell(
                onTap: () {},
                child: const SizedBox.square(dimension: 100),
              ),
            ),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(InkWell)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final ink = Material.of(tester.element(find.byType(InkWell)));
      expect(ink, isNot(paints..circle()), reason: 'no ripple');
      await gesture.up();
    });
  });
}

/// Records [HoopsMotion.reduced] each time its dependencies change, the way
/// the board's turn dot and the sheet's curves read it.
class _MotionProbe extends StatefulWidget {
  const _MotionProbe(this.seen);

  final List<bool> seen;

  @override
  State<_MotionProbe> createState() => _MotionProbeState();
}

class _MotionProbeState extends State<_MotionProbe> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.seen.add(HoopsMotion.reduced(context));
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
