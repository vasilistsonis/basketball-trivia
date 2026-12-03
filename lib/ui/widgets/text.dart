// The type helpers the screens repeat. Each uppercases its text like the
// legacy `text-transform: uppercase` while VoiceOver keeps reading the text
// as written.

import 'package:flutter/widgets.dart';

import '../theme.dart';

/// `.ht-display`: Anton caps with the tight 0.86 leading of the big titles.
/// Mark a screen's title as a [header] so VoiceOver can jump to it.
class DisplayText extends StatelessWidget {
  const DisplayText(
    this.text, {
    super.key,
    required this.size,
    this.color,
    this.tracking = -0.01,
    this.height = 0.86,
    this.weight = FontWeight.w400,
    this.textAlign,
    this.maxLines,
    this.tabular = false,
    this.header = false,
  });

  final String text;
  final double size;
  final Color? color;

  /// Letter-spacing in em.
  final double tracking;
  final double? height;

  /// See [HoopsType.display]: anything above 400 is synthesized.
  final FontWeight weight;
  final TextAlign? textAlign;
  final int? maxLines;

  /// Tabular figures, for scores and counters.
  final bool tabular;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text.toUpperCase(),
      semanticsLabel: text,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: HoopsType.display(
        size,
        color: color,
        tracking: tracking,
        height: height,
        weight: weight,
        tabular: tabular,
      ),
    );
    return header ? Semantics(header: true, child: label) : label;
  }
}

/// `.ht-mono`: IBM Plex Mono caps, 10 pt, 0.12 em tracking, ink-3 by
/// default. The workhorse for counters, captions and kickers.
class MonoText extends StatelessWidget {
  const MonoText(
    this.text, {
    super.key,
    this.size = 10,
    this.tracking = 0.12,
    this.color = HoopsColors.ink3,
    this.weight = FontWeight.w400,
    this.height = HoopsType.bodyLineHeight,
    this.textAlign,
    this.maxLines,
    this.tabular = false,
  });

  final String text;
  final double size;

  /// Letter-spacing in em.
  final double tracking;
  final Color? color;
  final FontWeight weight;
  final double? height;
  final TextAlign? textAlign;
  final int? maxLines;
  final bool tabular;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    semanticsLabel: text,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: HoopsType.mono(
      size: size,
      tracking: tracking,
      color: color,
      weight: weight,
      height: height,
      tabular: tabular,
    ),
  );
}

/// `.ht-label`: bold body caps, 11 pt, 0.14 em tracking ("The
/// categories"). The colour defaults to the surrounding text colour.
class LabelText extends StatelessWidget {
  const LabelText(
    this.text, {
    super.key,
    this.size = 11,
    this.tracking = 0.14,
    this.color,
    this.textAlign,
  });

  final String text;
  final double size;

  /// Letter-spacing in em.
  final double tracking;
  final Color? color;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    semanticsLabel: text,
    textAlign: textAlign,
    style: HoopsType.label(size: size, tracking: tracking, color: color),
  );
}

/// The small mono line above a display title, with the gap below it:
/// "Step 01 / 02 — Roster" on setup, the orange "Final buzzer" on the
/// results screen (`color: HoopsColors.orange, tracking: 0.22`).
class Kicker extends StatelessWidget {
  const Kicker(
    this.text, {
    super.key,
    this.color = HoopsColors.ink3,
    this.tracking = 0.18,
    this.spacing = 8,
  });

  final String text;
  final Color color;

  /// Letter-spacing in em.
  final double tracking;

  /// The gap to the title below.
  final double spacing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: spacing),
    child: MonoText(text, tracking: tracking, color: color),
  );
}

/// A short colour bar that tags a team or category: 18 x 4 beside a
/// category name, 14 x 3 on the scoreboard, 22 x 5 on the question card.
class Stripe extends StatelessWidget {
  const Stripe({
    super.key,
    required this.color,
    this.width = 18,
    this.height = 4,
  });

  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: ColoredBox(color: color),
  );
}
