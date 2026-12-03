// Hoops Trivia design tokens. Sports-editorial: paper, ink, one accent
// orange. A port of the `:root` block and type classes of the legacy
// stylesheet (src/styles/global.css).

import 'package:flutter/cupertino.dart' show CupertinoThemeData;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

/// Every colour of the legacy `:root`, plus the translucent washes the shared
/// components use.
abstract final class HoopsColors {
  static const Color paper = Color(0xFFF2EEE5);
  static const Color paper2 = Color(0xFFE9E3D5);
  static const Color paperEdge = Color(0xFFD9D2C0);
  static const Color ink = Color(0xFF111111);
  static const Color ink2 = Color(0xFF2A2724);
  static const Color ink3 = Color(0xFF6B655B);
  static const Color ink4 = Color(0xFFA39C8C);
  static const Color orange = Color(0xFFE85D1E);
  static const Color orangeInk = Color(0xFFB83E0A);
  static const Color court = Color(0xFF10523A);
  static const Color court2 = Color(0xFF1E6A4D);
  static const Color crimson = Color(0xFFB5311A);
  static const Color grass = Color(0xFF2F7A52);
  static const Color white = Color(0xFFFFFFFF);

  /// The dimmed backdrop behind sheets (`rgba(17,17,17,0.55)`).
  static const Color scrim = Color.fromRGBO(17, 17, 17, 0.55);

  /// The tinted fill of error banners (`rgba(181,49,26,0.06)`).
  static const Color errorWash = Color.fromRGBO(181, 49, 26, 0.06);

  /// Ghost-button border on dark screens (`rgba(255,255,255,0.6)`).
  static const Color ghostBorderLight = Color.fromRGBO(255, 255, 255, 0.6);

  /// Text buttons on dark screens (`rgba(255,255,255,0.75)`).
  static const Color textButtonLight = Color.fromRGBO(255, 255, 255, 0.75);

  /// Underlined links on dark screens (`rgba(255,255,255,0.65)`).
  static const Color linkLight = Color.fromRGBO(255, 255, 255, 0.65);
}

/// Parses a CSS `#RRGGBB` colour, the format category and team colours are
/// stored in. Throws a [FormatException] for anything else.
Color hexColor(String hex) {
  if (RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex)?.group(1)
      case final digits?) {
    return Color(0xFF000000 | int.parse(digits, radix: 16));
  }
  throw FormatException('Expected a #RRGGBB colour', hex);
}

/// The type classes of the legacy stylesheet. Letter-spacing is specified in
/// em, as in CSS, and converted to logical pixels for the given size.
///
/// None of these styles uppercase text by themselves (TextStyle has no
/// text-transform); use [DisplayText], [MonoText] and [LabelText], which do,
/// and keep the original casing for VoiceOver.
///
/// `height: null` means the font's own line height, CSS `line-height:
/// normal`, which is what text inside a `<button>` gets whatever the line
/// height around it: Anton's is 1.51, IBM Plex Mono's 1.3. Every other
/// height distributes its leading evenly above and below the glyphs, as CSS
/// does.
abstract final class HoopsType {
  static const String displayFamily = 'Anton';
  static const String monoFamily = 'IBM Plex Mono';
  static const String bodyFamily = 'Helvetica Neue';
  static const List<String> bodyFallback = ['Helvetica', 'Arial'];

  /// `body { line-height: 1.5 }`, inherited by every block that doesn't set
  /// its own.
  static const double bodyLineHeight = 1.5;

  /// IBM Plex Mono's ascent, as a fraction of the font size.
  static const double monoAscent = 1.025;

  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  /// `.ht-display`: Anton, uppercase, tight 0.86 leading. Pass
  /// [tabular] for scores and counters so digits don't jitter as they change.
  ///
  /// Anton has a single weight, so a bolder [weight] is synthesized from it,
  /// as a browser does.
  static TextStyle display(
    double size, {
    Color? color,
    double tracking = -0.01,
    double? height = 0.86,
    FontWeight weight = FontWeight.w400,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: displayFamily,
    fontWeight: weight,
    fontSize: size,
    letterSpacing: tracking * size,
    height: height ?? kTextHeightNone,
    leadingDistribution: TextLeadingDistribution.even,
    color: color,
    fontFeatures: tabular ? _tabular : null,
  );

  /// `.ht-mono`: IBM Plex Mono, 10 px, 0.12 em tracking, ink-3.
  static TextStyle mono({
    double size = 10,
    double tracking = 0.12,
    Color? color = HoopsColors.ink3,
    FontWeight weight = FontWeight.w400,
    double? height = bodyLineHeight,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: monoFamily,
    fontWeight: weight,
    fontSize: size,
    letterSpacing: tracking * size,
    height: height ?? kTextHeightNone,
    leadingDistribution: TextLeadingDistribution.even,
    color: color,
    fontFeatures: tabular ? _tabular : null,
  );

  /// `.ht-label`: the body face at 700, 11 px, 0.14 em tracking.
  static TextStyle label({
    double size = 11,
    double tracking = 0.14,
    Color? color,
    double? height = bodyLineHeight,
  }) => TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontWeight: FontWeight.w700,
    fontSize: size,
    letterSpacing: tracking * size,
    height: height ?? kTextHeightNone,
    leadingDistribution: TextLeadingDistribution.even,
    color: color,
  );

  /// The body face, Helvetica Neue (shipped with iOS), with the page's
  /// -0.005 em tracking and 1.5 line height.
  static TextStyle body({
    double size = 16,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double tracking = -0.005,
    double? height = bodyLineHeight,
  }) => TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontWeight: weight,
    fontSize: size,
    letterSpacing: tracking * size,
    height: height ?? kTextHeightNone,
    leadingDistribution: TextLeadingDistribution.even,
    color: color,
  );
}

/// Motion tokens. One strong ease-out for anything entering or settling, a
/// standard curve for state changes, a springy one for small pops.
abstract final class HoopsMotion {
  static const Curve easeOut = Cubic(0.16, 1, 0.3, 1);
  static const Curve easeStandard = Cubic(0.4, 0, 0.2, 1);
  static const Curve easePop = Cubic(0.34, 1.56, 0.64, 1);

  /// CSS `ease`, used for opacity and colour transitions.
  static const Curve ease = Curves.ease;

  /// Press feedback: fast enough to feel like it happens under the finger.
  static const Duration press = Duration(milliseconds: 120);

  /// State changes: colour, opacity, disabled.
  static const Duration state = Duration(milliseconds: 220);

  /// How far a pressed button shrinks.
  static const double pressScale = 0.97;

  // Entrance travel. Reduced motion zeroes these so every entrance becomes a
  // plain fade while keeping its timing.
  static const double enterY = 16;
  static const double enterYSm = 10;
  static const double enterYLg = 30;
  static const double enterX = 12;
  static const double enterScale = 0.95;
  static const double enterScaleLg = 0.8;

  /// Whether the user asked iOS to reduce motion. Reduced motion keeps the
  /// fades and colour changes that explain state, and drops everything that
  /// travels or bounces.
  ///
  /// iOS reports Settings > Accessibility > Motion > Reduce Motion only as
  /// `AccessibilityFeatures.reduceMotion`, never as
  /// [MediaQueryData.disableAnimations], so either one counts. A
  /// [ReduceMotionScope] at the root of the app folds the first into the
  /// second, which is what rebuilds every caller when the player changes
  /// the setting while the app runs.
  static bool reduced(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return true;
    final features = View.maybeOf(context)
        ?.platformDispatcher
        .accessibilityFeatures;
    return features?.reduceMotion ?? false;
  }

  /// The delay of the [index]th item of a staggered entrance, e.g. the board
  /// rows: `stagger(i, start: 100ms, step: 40ms)`.
  static Duration stagger(
    int index, {
    Duration start = Duration.zero,
    required Duration step,
  }) => start + step * index;
}

/// Brings iOS Reduce Motion to [HoopsMotion.reduced] and to Flutter's own
/// animations below it, by folding it into
/// [MediaQueryData.disableAnimations]. Put it at the root of the app, above
/// the navigator, so sheets get it too.
///
/// iOS reports Reduce Motion only as `AccessibilityFeatures.reduceMotion`,
/// which [MediaQueryData] doesn't carry, so without this scope nothing
/// rebuilds when the player turns the setting on or off while the app runs:
/// the legacy `@media (prefers-reduced-motion: reduce)` followed it live.
class ReduceMotionScope extends StatefulWidget {
  const ReduceMotionScope({super.key, required this.child});

  final Widget child;

  @override
  State<ReduceMotionScope> createState() => _ReduceMotionScopeState();
}

class _ReduceMotionScopeState extends State<ReduceMotionScope>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAccessibilityFeatures() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    final reduceMotion = View.of(context)
        .platformDispatcher
        .accessibilityFeatures
        .reduceMotion;
    // Always the same shape, so turning the setting on or off rebuilds the
    // subtree's dependents without remounting anything.
    return MediaQuery(
      data: data.copyWith(
        disableAnimations: data.disableAnimations || reduceMotion,
      ),
      child: widget.child,
    );
  }
}

/// Layout constants and the viewport-relative sizing of the legacy CSS.
///
/// The legacy `dvh` unit is a percentage of the screen height, which never
/// changed with the keyboard in the web view; [dvh] uses the full screen
/// height for the same reason.
abstract final class HoopsLayout {
  /// The page gutter (`padding: 0 22px`).
  static const double gutter = 22;

  /// `.ht-shell { max-width: 900px }`.
  static const double maxShellWidth = 900;

  /// `.modal-panel, .q-sheet { max-width: 600px }`.
  static const double maxSheetWidth = 600;

  /// Apple's minimum comfortable tap target.
  static const double minTapTarget = 44;

  /// `@media (max-height: 700px)`: iPhone SE and other short phones.
  static const double shortScreenHeight = 700;

  /// `@media (max-width: 600px)`: every iPhone in portrait.
  static const double narrowScreenWidth = 600;

  /// [percent] of the screen height, the CSS `dvh` unit.
  static double dvh(BuildContext context, double percent) =>
      MediaQuery.sizeOf(context).height * percent / 100;

  /// CSS `clamp(min, <percent>dvh, max)`.
  static double clampDvh(
    BuildContext context,
    double min,
    double percent,
    double max,
  ) => dvh(context, percent).clamp(min, max);

  static bool isShort(BuildContext context) =>
      MediaQuery.sizeOf(context).height <= shortScreenHeight;

  static bool isNarrow(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= narrowScreenWidth;

  /// How much Dynamic Type has grown, or shrunk, body text (16 pt).
  static double textScale(BuildContext context) {
    const body = 16.0;
    return MediaQuery.textScalerOf(context).scale(body) / body;
  }

  /// [space], one of a screen's screen-relative gaps, given back to the text
  /// as Dynamic Type makes it larger, so more of the screen fits. At the
  /// default text size, and below it, the gap is the legacy one.
  static double gap(BuildContext context, double space) {
    final scale = textScale(context);
    return scale > 1 ? space / scale : space;
  }
}

/// Status-bar styles, named after the surface they sit on.
abstract final class HoopsStatusBar {
  /// Dark text over paper.
  static const SystemUiOverlayStyle onPaper = SystemUiOverlayStyle.dark;

  /// Light text over ink: the results screen and any open sheet's backdrop.
  static const SystemUiOverlayStyle onInk = SystemUiOverlayStyle.light;
}

/// The app theme: paper background, ink text, an orange caret and selection,
/// and no Material splashes or ink ripples anywhere. Every control draws its
/// own press state instead.
ThemeData buildHoopsTheme() {
  final base = ThemeData(
    useMaterial3: true,
    // iOS only: Cupertino scrolling physics, text selection and transitions,
    // in tests too.
    platform: TargetPlatform.iOS,
    brightness: Brightness.light,
    colorScheme: const ColorScheme.light(
      primary: HoopsColors.ink,
      onPrimary: HoopsColors.paper,
      secondary: HoopsColors.orange,
      onSecondary: HoopsColors.white,
      surface: HoopsColors.paper,
      onSurface: HoopsColors.ink,
      error: HoopsColors.crimson,
      onError: HoopsColors.white,
    ),
    scaffoldBackgroundColor: HoopsColors.paper,
    canvasColor: HoopsColors.paper,
    fontFamily: HoopsType.bodyFamily,
    fontFamilyFallback: HoopsType.bodyFallback,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: HoopsColors.orange,
      selectionColor: HoopsColors.orange.withValues(alpha: 0.3),
      selectionHandleColor: HoopsColors.orange,
    ),
    cupertinoOverrideTheme: const CupertinoThemeData(
      brightness: Brightness.light,
      primaryColor: HoopsColors.orange,
      scaffoldBackgroundColor: HoopsColors.paper,
      barBackgroundColor: HoopsColors.paper,
    ),
    iconTheme: const IconThemeData(color: HoopsColors.ink),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: HoopsColors.ink,
      displayColor: HoopsColors.ink,
    ),
  );
}
