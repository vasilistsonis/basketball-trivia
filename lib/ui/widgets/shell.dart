import 'package:flutter/foundation.dart'
    show clampDouble, precisionErrorTolerance;
import 'package:flutter/material.dart' show Material, MaterialType;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';

import '../icons.dart' show PaperGrain;
import '../pressable.dart';
import '../theme.dart';

/// The frame of every screen (`.ht-app` + `.ht-paper-grain` + `.ht-shell`):
/// the paper surface and its grain edge to edge, the content inside the
/// safe area in a column at most 900 pt wide, with 12 pt below it.
///
/// Every screen fits in one viewport: [children] that are [Expanded] or
/// [Flexible] share the height left over. The shell only scrolls as a last
/// resort on very short screens, e.g. with the keyboard open, which it
/// makes room for.
///
/// [dark] is the results screen (`.go-shell`): ink with paper text, a
/// fainter grain and a light status bar.
///
/// The shell measures its content's intrinsic height to decide whether it
/// fits, so build children from ordinary layout widgets; LayoutBuilder
/// can't report an intrinsic height (size from [HoopsLayout] instead).
class ScreenShell extends StatelessWidget {
  const ScreenShell({super.key, required this.children, this.dark = false});

  final List<Widget> children;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final (background, foreground, grain, statusBar) = dark
        ? (HoopsColors.ink, HoopsColors.paper, 0.18, HoopsStatusBar.onInk)
        : (HoopsColors.paper, HoopsColors.ink, 0.45, HoopsStatusBar.onPaper);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBar,
      child: Material(
        type: MaterialType.transparency,
        child: DefaultTextStyle(
          style: HoopsType.body(color: foreground),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Background and grain share one layer so the grain's multiply
              // blend sees the surface.
              RepaintBoundary(
                child: ColoredBox(
                  color: background,
                  child: PaperGrain(opacity: grain),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: SafeArea(child: _ShellColumn(children: children)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShellColumn extends StatelessWidget {
  const _ShellColumn({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, viewport) => SingleChildScrollView(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: HoopsLayout.maxShellWidth,
            minHeight: viewport.maxHeight,
          ),
          // At least the viewport's height, so flexible children fill it;
          // taller only when the content can't fit, and then it scrolls.
          child: IntrinsicHeight(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// `.ht-topbar`: [leading] on the left grid line, [trailing] grouped on the
/// right (10 pt apart, `.ht-topbar-right`), [middle] spaced evenly between.
/// Without a [leading] the left slot is empty, so [trailing] stays right.
///
/// Taps in the bar's padding reach the nearest control, so the back button
/// and the sound toggle are tappable out to the screen edge and up to the
/// status bar while the bar keeps its legacy 12/22/8 pt padding.
///
/// When the row is wider than the screen, which only large Dynamic Type on
/// a narrow screen does (320 pt, or up to about 360 pt for the Board at
/// 1.3x), the whole row shrinks just enough to fit, like a label that
/// adjusts its font size to fit, so no control is pushed off the edge. A
/// row that fits is laid out exactly as legacy laid it out, however
/// tightly.
class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    this.leading,
    this.middle,
    this.trailing = const [],
  });

  final Widget? leading;
  final Widget? middle;
  final List<Widget> trailing;

  static const EdgeInsets padding = EdgeInsets.fromLTRB(
    HoopsLayout.gutter,
    12,
    HoopsLayout.gutter,
    8,
  );

  @override
  Widget build(BuildContext context) => HitSlop(
    padding: padding,
    child: _ShrinkToFit(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          leading ?? const SizedBox.shrink(),
          ?middle,
          if (trailing.isNotEmpty)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: trailing,
            ),
        ],
      ),
    ),
  );
}

/// Lays its row out across the width it's given; a row whose content is
/// wider than that is laid out at its natural width instead and scaled down
/// about its left edge to fill the width exactly, centred in its natural
/// height, so the layout below doesn't move.
///
/// Unlike a LayoutBuilder, it can report its intrinsic height, which the
/// [ScreenShell] needs.
class _ShrinkToFit extends SingleChildRenderObjectWidget {
  const _ShrinkToFit({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderShrinkToFit();
}

class _RenderShrinkToFit extends RenderProxyBox {
  /// The scale the child is painted at: 1 when it fits.
  double _scale = 1;

  /// Where the scaled child is painted, centred in its natural height.
  Matrix4 get _transform => Matrix4.translationValues(
    0,
    _scaled(0, _scale, child?.size.height ?? 0),
    0,
  )..scaleByDouble(_scale, _scale, 1, 1);

  /// Whether [child] fits in [width] at its natural size.
  bool _fits(RenderBox child, double width) =>
      !width.isFinite ||
      child.getMaxIntrinsicWidth(double.infinity) <=
          width + precisionErrorTolerance;

  // It can be squeezed to any width; it only needs its natural width to
  // show at full size.
  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) => switch (child) {
    null => 0,
    final child => child.getMinIntrinsicHeight(
      _fits(child, width) ? width : double.infinity,
    ),
  };

  @override
  double computeMaxIntrinsicHeight(double width) => switch (child) {
    null => 0,
    final child => child.getMaxIntrinsicHeight(
      _fits(child, width) ? width : double.infinity,
    ),
  };

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    if (_fits(child, constraints.maxWidth)) {
      return child.getDryLayout(constraints);
    }
    final natural = child.getDryLayout(_natural(constraints));
    if (natural.width <= constraints.maxWidth) {
      return child.getDryLayout(constraints);
    }
    return constraints.constrain(Size(constraints.maxWidth, natural.height));
  }

  /// [constraints] with the width left open, for the natural layout.
  static BoxConstraints _natural(BoxConstraints constraints) =>
      constraints.copyWith(minWidth: 0, maxWidth: double.infinity);

  @override
  void performLayout() {
    final child = this.child;
    _scale = 1;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    if (!_fits(child, constraints.maxWidth)) {
      child.layout(_natural(constraints), parentUsesSize: true);
      if (child.size.width > constraints.maxWidth) {
        _scale = constraints.maxWidth / child.size.width;
        size = constraints.constrain(
          Size(constraints.maxWidth, child.size.height),
        );
        return;
      }
    }
    child.layout(constraints, parentUsesSize: true);
    size = child.size;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final distance = super.computeDistanceToActualBaseline(baseline);
    if (distance == null || _scale == 1) return distance;
    return _scaled(distance, _scale, child!.size.height);
  }

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final child = this.child;
    if (child == null || _fits(child, constraints.maxWidth)) {
      return super.computeDryBaseline(constraints, baseline);
    }
    final natural = _natural(constraints);
    final size = child.getDryLayout(natural);
    if (size.width <= constraints.maxWidth) {
      return super.computeDryBaseline(constraints, baseline);
    }
    final distance = child.getDryBaseline(natural, baseline);
    if (distance == null) return null;
    return _scaled(distance, constraints.maxWidth / size.width, size.height);
  }

  /// Where [y] in a child [height] tall lands once it's scaled by [scale]
  /// and centred, as [_transform] paints it.
  static double _scaled(double y, double scale, double height) =>
      (1 - scale) * height / 2 + y * scale;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      super.paint,
      oldLayer: layer is TransformLayer ? layer as TransformLayer? : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null ||
        _scale == 1 ||
        child.size.height <= precisionErrorTolerance) {
      return super.hitTestChildren(result, position: position);
    }
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      // The shrunk row is shorter than the bar it's centred in. A tap just
      // above or below it goes to its nearest edge, so the controls still
      // take taps across the bar's full height, as they did at full size.
      hitTest: (result, position) => child.hitTest(
        result,
        position: Offset(
          position.dx,
          clampDouble(
            position.dy,
            0,
            child.size.height - precisionErrorTolerance,
          ),
        ),
      ),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_scale != 1) transform.multiply(_transform);
  }
}
