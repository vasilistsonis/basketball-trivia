import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'theme.dart';

/// Builds a control's look for its current press state.
typedef PressedWidgetBuilder = Widget Function(
  BuildContext context,
  bool pressed,
);

/// The tap primitive under every Hoops control: press tracking for the
/// visual feedback, button (or [link]) semantics, and activation from a
/// hardware keyboard (Enter/Space) like the legacy `<button>`s.
///
/// Press feedback starts on touch-down, not on release, so a control
/// responds the instant a finger lands. Inside a scroll view Flutter holds
/// it back for a moment, as UIKit does, so scrolling doesn't flash buttons.
///
/// A null [onPressed] disables the control: no feedback, no activation, and
/// VoiceOver announces it as dimmed.
///
/// Pressable does not enforce a size; each control sizes its own hit area.
/// See [HitSlop] for containers that extend their controls' hit areas into
/// their padding.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onPressed,
    required this.builder,
    this.semanticLabel,
    this.selected,
    this.link = false,
  });

  final VoidCallback? onPressed;
  final PressedWidgetBuilder builder;

  /// The VoiceOver label. When null, the label is merged from the text
  /// inside the control.
  final String? semanticLabel;

  /// Reported to VoiceOver as the selected trait (the legacy `aria-pressed`).
  final bool? selected;

  /// Whether VoiceOver announces the control as a link rather than a
  /// button: for one that opens a web page outside the app.
  final bool link;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) => widget.onPressed?.call(),
    ),
  };

  void _setPressed(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  void didUpdateWidget(Pressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null) _pressed = false;
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    final enabled = onPressed != null;
    final label = widget.semanticLabel;
    final control = Semantics(
      container: true,
      button: widget.link ? null : true,
      link: widget.link ? true : null,
      enabled: enabled,
      selected: widget.selected,
      label: label,
      excludeSemantics: label != null,
      onTap: onPressed,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: _actions,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onTap: onPressed,
          child: widget.builder(context, enabled && _pressed),
        ),
      ),
    );
    return label == null ? MergeSemantics(child: control) : control;
  }
}

/// Lays [child] out inside [padding], and delivers taps that land in the
/// padding to the nearest point of the content, or, when no control is
/// there, to the nearest point of the content's horizontal centre line,
/// where the controls of a centred row sit.
///
/// This is the native form of the legacy CSS trick of giving a small control
/// generous padding plus a negative margin: the top bar, the sheet header
/// and the error banner keep the exact legacy layout while the controls at
/// their edges stay comfortably tappable out to the container's edge.
///
/// Controls inside a HitSlop can keep their smaller legacy sizes (see
/// [HitSlop.extendsHitArea]); everywhere else they grow to
/// [HoopsLayout.minTapTarget].
class HitSlop extends StatelessWidget {
  const HitSlop({super.key, required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  /// Whether an ancestor [HitSlop] already gives controls in [context] a
  /// tap area beyond their bounds.
  static bool extendsHitArea(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_HitSlopScope>() != null;

  /// The height a small control should take: its legacy [compact] height
  /// inside a [HitSlop], or the minimum tap target elsewhere.
  static double minHeightFor(BuildContext context, double compact) =>
      extendsHitArea(context) ? compact : HoopsLayout.minTapTarget;

  @override
  Widget build(BuildContext context) => _HitSlopScope(
    child: _ClampHits(
      padding: padding,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class _HitSlopScope extends InheritedWidget {
  const _HitSlopScope({required super.child});

  @override
  bool updateShouldNotify(_HitSlopScope oldWidget) => false;
}

class _ClampHits extends SingleChildRenderObjectWidget {
  const _ClampHits({required this.padding, super.child});

  final EdgeInsets padding;

  @override
  _RenderClampHits createRenderObject(BuildContext context) =>
      _RenderClampHits(padding);

  @override
  void updateRenderObject(BuildContext context, _RenderClampHits renderObject) {
    renderObject.padding = padding;
  }
}

class _RenderClampHits extends RenderProxyBox {
  _RenderClampHits(this.padding);

  EdgeInsets padding;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final content = padding.deflateRect(Offset.zero & size);
    if (content.isEmpty || content.contains(position)) {
      return super.hitTestChildren(result, position: position);
    }
    // Rect.contains excludes the right and bottom edges.
    final x = position.dx.clamp(
      content.left,
      content.right - precisionErrorTolerance,
    );
    final y = position.dy.clamp(
      content.top,
      content.bottom - precisionErrorTolerance,
    );
    final entries = result.path.length;
    if (super.hitTestChildren(result, position: Offset(x, y))) return true;
    // Nothing at the nearest point (a control shorter than the row, centred
    // in it): try the nearest point of the row's centre line instead.
    if (result.path.length != entries) return false;
    return super.hitTestChildren(
      result,
      position: Offset(x, content.center.dy),
    );
  }
}
