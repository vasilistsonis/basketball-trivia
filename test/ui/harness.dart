import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/ui/ui.dart';

/// Loads the app's bundled faces so layout is measured with their real
/// metrics. (Helvetica Neue ships with iOS, not with the test runner; body
/// text falls back to the test font.)
Future<void> loadFonts() async {
  final faces = {
    HoopsType.displayFamily: ['assets/fonts/Anton-Regular.ttf'],
    HoopsType.monoFamily: [
      'assets/fonts/IBMPlexMono-Regular.ttf',
      'assets/fonts/IBMPlexMono-Medium.ttf',
      'assets/fonts/IBMPlexMono-Bold.ttf',
    ],
  };
  for (final MapEntry(key: family, value: files) in faces.entries) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load(file));
    }
    await loader.load();
  }
}

/// The 6.9-inch iPhone of the legacy screenshots: 440 x 956 pt at 3x, with
/// the Dynamic Island and home-indicator insets.
const Size iPhone = Size(440, 956);

/// The iPhone SE: a short screen (`max-height: 700px`).
const Size iPhoneSE = Size(375, 667);

void useScreen(
  WidgetTester tester, {
  Size size = iPhone,
  double top = 62,
  double bottom = 34,
}) {
  tester.view
    ..devicePixelRatio = 3
    ..physicalSize = size * 3
    ..padding = FakeViewPadding(top: top * 3, bottom: bottom * 3)
    ..viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
  addTearDown(tester.view.reset);
}

/// The app's theme around [home], optionally with Reduce Motion on.
Widget app(Widget home, {bool reduceMotion = false}) => MaterialApp(
  theme: buildHoopsTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: child ?? const SizedBox.shrink(),
  ),
  home: home,
);

/// A plain paper page, for components that don't need the full shell.
Widget page(Widget child, {bool reduceMotion = false}) =>
    app(ScreenShell(children: [child]), reduceMotion: reduceMotion);

/// Taps the four corners and the centre of [area] and expects every tap to
/// reach the control whose taps [count] reports.
Future<void> expectTapsAcross(
  WidgetTester tester,
  Rect area,
  int Function() count,
) async {
  final inset = area.deflate(0.5);
  for (final point in [
    inset.topLeft,
    inset.topRight,
    inset.bottomLeft,
    inset.bottomRight,
    inset.center,
  ]) {
    final before = count();
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      count(),
      before + 1,
      reason: 'a tap at $point should reach the control',
    );
  }
}
