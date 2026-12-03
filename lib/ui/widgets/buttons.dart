// The shared controls of the legacy stylesheet: .ht-btn-primary,
// .ht-btn-ghost, .ht-text-button, .ht-back-btn, .ht-sound-btn and
// .ht-privacy-link. None of them has a hover state (touch only) and none
// fires haptics; screens decide when a moment deserves one.

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../icons.dart';
import '../motion.dart';
import '../pressable.dart';
import '../theme.dart';

/// The fill of a [PrimaryButton].
enum ButtonTone {
  /// Ink with paper text: the default, and every "next step" action.
  ink,

  /// Orange with white text: the main call to action of a screen.
  orange,
}

/// `.ht-btn-primary`: a full-width Anton button with a trailing arrow.
///
/// It sizes with the screen height like the legacy `dvh` clamps (taller and
/// larger on big phones) and shrinks to 97 % while pressed. A null
/// [onPressed] disables it at 40 % opacity.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tone = ButtonTone.ink,
    this.showArrow = true,
    this.compact = false,
    this.semanticLabel,
  });

  /// Shown uppercase; VoiceOver reads it as written.
  final String label;
  final VoidCallback? onPressed;
  final ButtonTone tone;
  final bool showArrow;

  /// The smaller size of the saved-match card (`.resume-actions`): 12 pt
  /// vertical padding and 22 pt type.
  final bool compact;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      ButtonTone.ink => (HoopsColors.ink, HoopsColors.paper),
      ButtonTone.orange => (HoopsColors.orange, HoopsColors.white),
    };
    final fontSize = compact ? 22.0 : HoopsLayout.clampDvh(context, 22, 3, 26);
    final vertical = compact
        ? 12.0
        : HoopsLayout.clampDvh(context, 12, 1.9, 18);
    return AnimatedOpacity(
      opacity: onPressed == null ? 0.4 : 1,
      duration: HoopsMotion.state,
      curve: HoopsMotion.ease,
      child: PressScale(
        onPressed: onPressed,
        semanticLabel: semanticLabel ?? label,
        child: AnimatedContainer(
          duration: HoopsMotion.state,
          curve: HoopsMotion.ease,
          width: double.infinity,
          color: background,
          padding: EdgeInsets.symmetric(horizontal: 22, vertical: vertical),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: HoopsType.display(
                    fontSize,
                    tracking: 0.01,
                    height: null,
                    color: foreground,
                  ),
                ),
              ),
              if (showArrow) ...[
                const SizedBox(width: 12),
                SizedBox.square(
                  dimension: 28,
                  child: Center(
                    child: HoopsIconView(HoopsIcon.arrow, color: foreground),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// `.ht-btn-ghost`: a full-width outlined button in bold, tracked caps.
///
/// Use [light] on the dark results screen. As in the legacy app, a disabled
/// ghost button looks the same; it just stops responding. It is never
/// shorter than 44 pt, which only matters on the shortest phones.
class GhostButton extends StatelessWidget {
  const GhostButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.light = false,
    this.compact = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool light;

  /// The saved-match card's version (`padding: 0 8px`): put it in a row
  /// that stretches it to the primary button's height.
  final bool compact;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final color = light ? HoopsColors.white : HoopsColors.ink;
    final padding = compact
        ? const EdgeInsets.symmetric(horizontal: 8)
        : EdgeInsets.all(HoopsLayout.clampDvh(context, 10, 1.6, 14));
    return PressScale(
      onPressed: onPressed,
      semanticLabel: semanticLabel ?? label,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: HoopsLayout.minTapTarget),
        padding: padding,
        decoration: BoxDecoration(
          border: Border.all(
            color: light ? HoopsColors.ghostBorderLight : HoopsColors.ink,
            width: 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label.toUpperCase(),
          textAlign: TextAlign.center,
          style: HoopsType.label(size: 13, height: null, color: color),
        ),
      ),
    );
  }
}

/// `.ht-text-button`: small mono caps that dim while pressed ("How to
/// play", "Save & exit", "Back to home"). Use [light] on dark screens.
///
/// It keeps the legacy 36 pt height inside a [TopBar] (which extends its
/// tap area) and is 44 pt tall everywhere else.
class HoopsTextButton extends StatelessWidget {
  const HoopsTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.light = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool light;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final color = light ? HoopsColors.textButtonLight : HoopsColors.ink;
    return _DimOnPress(
      onPressed: onPressed,
      semanticLabel: semanticLabel ?? label,
      minHeight: HitSlop.minHeightFor(context, 36),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Text(
        label.toUpperCase(),
        textAlign: TextAlign.center,
        style: HoopsType.mono(
          size: 11,
          tracking: 0.14,
          height: null,
          color: color,
        ),
      ),
    );
  }
}

/// `.ht-back-btn`: the mono "← Back" (or "Pause") at the leading edge of a
/// [TopBar]. Its padding is hit area: the label itself sits on the 22 pt
/// grid line, like the legacy `margin-left: -10px`.
class BackTextButton extends StatelessWidget {
  const BackTextButton({
    super.key,
    required this.onPressed,
    this.label = 'Back',
    this.arrow = true,
  });

  final VoidCallback? onPressed;
  final String label;

  /// Prefix the label with a left arrow. VoiceOver reads only the label.
  final bool arrow;

  @override
  Widget build(BuildContext context) {
    final text = label.toUpperCase();
    return _Bleed(
      left: 10,
      child: _DimOnPress(
        onPressed: onPressed,
        semanticLabel: label,
        minHeight: HitSlop.minHeightFor(context, 0),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Text(
          arrow ? '← $text' : text,
          style: HoopsType.mono(
            size: 11,
            tracking: 0.16,
            height: null,
            color: HoopsColors.ink,
          ),
        ),
      ),
    );
  }
}

/// `.ht-sound-btn`: a borderless icon button for the trailing end of a
/// [TopBar], used by the sound toggle. It dims and shrinks to 92 % while
/// pressed; [selected] is announced to VoiceOver (the legacy
/// `aria-pressed`). Use [light] on dark screens.
///
/// Inside a [TopBar] it is the legacy 36 pt square set 8 pt into the gutter,
/// so the glyph lines up with the grid; elsewhere it is a 44 pt square.
class TopBarIconButton extends StatelessWidget {
  const TopBarIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.light = false,
    this.selected,
    this.iconSize = 18,
  });

  final HoopsIcon icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final bool light;
  final bool? selected;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final inTopBar = HitSlop.extendsHitArea(context);
    final button = Pressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      selected: selected,
      builder: (context, pressed) => PressFeedback(
        pressed: pressed,
        scale: 0.92,
        pressedOpacity: 0.6,
        child: SizedBox.square(
          dimension: inTopBar ? 36 : HoopsLayout.minTapTarget,
          child: Center(
            child: HoopsIconView(
              icon,
              size: iconSize,
              color: light ? HoopsColors.white : HoopsColors.ink,
            ),
          ),
        ),
      ),
    );
    return inTopBar ? _Bleed(right: 8, child: button) : button;
  }
}

/// `.ht-privacy-link`: underlined mono caps for a quiet footer link. Use
/// [light] on dark screens. Its tap area is at least 44 pt tall.
///
/// The label stays on one line: one too long for the space, which only the
/// largest text on the narrowest screens makes, shrinks to fit rather than
/// wrapping, so the rule stays under all of it.
class HoopsLinkButton extends StatelessWidget {
  const HoopsLinkButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.light = false,
    this.link = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool light;

  /// Whether VoiceOver announces it as a link, for one that opens a web
  /// page outside the app. Otherwise it is a button, like Home's Privacy,
  /// which opens a sheet.
  final bool link;

  @override
  Widget build(BuildContext context) {
    final color = light ? HoopsColors.linkLight : HoopsColors.ink3;
    const size = 10.0;
    return _DimOnPress(
      onPressed: onPressed,
      semanticLabel: label,
      link: link,
      minHeight: HitSlop.minHeightFor(context, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Text(
              label.toUpperCase(),
              style: HoopsType.mono(
                size: size,
                tracking: 0.16,
                height: null,
                color: color,
              ),
            ),
            // `text-underline-offset: 3px`, measured from the baseline. A
            // text decoration can't be offset, so the rule is drawn here.
            Positioned(
              left: 0,
              right: 0,
              top: HoopsType.monoAscent * size + 3,
              height: 1,
              child: ColoredBox(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text-style buttons dim to half opacity while pressed, over 120 ms.
class _DimOnPress extends StatelessWidget {
  const _DimOnPress({
    required this.onPressed,
    required this.semanticLabel,
    required this.minHeight,
    required this.padding,
    required this.child,
    this.link = false,
  });

  final VoidCallback? onPressed;
  final String semanticLabel;
  final double minHeight;
  final EdgeInsets padding;
  final Widget child;
  final bool link;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    semanticLabel: semanticLabel,
    link: link,
    builder: (context, pressed) => AnimatedOpacity(
      opacity: pressed ? 0.5 : 1,
      duration: HoopsMotion.press,
      curve: HoopsMotion.ease,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: padding,
          child: Center(widthFactor: 1, heightFactor: 1, child: child),
        ),
      ),
    ),
  );
}

/// A negative horizontal margin: [child] takes [left] + [right] less room
/// than its width and is drawn shifted [left] to the left. Its overhang has
/// no tap area of its own; the [HitSlop] of the [TopBar] around it delivers
/// taps there.
class _Bleed extends SingleChildRenderObjectWidget {
  const _Bleed({this.left = 0, this.right = 0, super.child});

  final double left;
  final double right;

  @override
  _RenderBleed createRenderObject(BuildContext context) =>
      _RenderBleed(left, right);

  @override
  void updateRenderObject(BuildContext context, _RenderBleed renderObject) {
    renderObject
      ..left = left
      ..right = right;
  }
}

class _RenderBleed extends RenderShiftedBox {
  _RenderBleed(this._left, this._right) : super(null);

  double _left;
  set left(double value) {
    if (value == _left) return;
    _left = value;
    markNeedsLayout();
  }

  double _right;
  set right(double value) {
    if (value == _right) return;
    _right = value;
    markNeedsLayout();
  }

  double get _overhang => _left + _right;

  @override
  double computeMinIntrinsicWidth(double height) =>
      ((child?.getMinIntrinsicWidth(height) ?? 0) - _overhang).clamp(
        0,
        double.infinity,
      );

  @override
  double computeMaxIntrinsicWidth(double height) =>
      ((child?.getMaxIntrinsicWidth(height) ?? 0) - _overhang).clamp(
        0,
        double.infinity,
      );

  @override
  double computeMinIntrinsicHeight(double width) =>
      child?.getMinIntrinsicHeight(width + _overhang) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      child?.getMaxIntrinsicHeight(width + _overhang) ?? 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final childSize =
        child?.getDryLayout(_childConstraints(constraints)) ?? Size.zero;
    return constraints.constrain(
      Size(childSize.width - _overhang, childSize.height),
    );
  }

  BoxConstraints _childConstraints(BoxConstraints constraints) =>
      constraints.loosen().copyWith(maxWidth: constraints.maxWidth + _overhang);

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_childConstraints(constraints), parentUsesSize: true);
    size = constraints.constrain(
      Size(child.size.width - _overhang, child.size.height),
    );
    if (child.parentData case final BoxParentData data) {
      data.offset = Offset(-_left, 0);
    }
  }
}
