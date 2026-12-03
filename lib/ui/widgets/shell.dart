import 'package:flutter/material.dart' show Material, MaterialType;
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
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        leading ?? const SizedBox.shrink(),
        ?middle,
        if (trailing.isNotEmpty)
          Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: trailing),
      ],
    ),
  );
}
