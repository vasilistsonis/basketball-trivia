// Sheets: the paper panel that slides up over a dimmed, blurred backdrop.
// A port of the legacy Modal.tsx and the .modal-* / .q-sheet CSS, with
// iOS-style interactive drag-to-dismiss on top.
//
// Timing, as in the CSS: the panel rises in 400 ms with the strong
// ease-out while the backdrop fades in over the first 200 ms. It leaves the
// way it came, down, and faster than it arrived: 220 ms. With Reduce Motion
// the panel only fades (in 200 ms, out 150 ms).

import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoScrollbar;
import 'package:flutter/material.dart' show Material, MaterialType;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'motion.dart';
import 'pressable.dart';
import 'theme.dart';

const Duration _enterDuration = Duration(milliseconds: 400);
const Duration _exitDuration = Duration(milliseconds: 220);
const Duration _reducedExitDuration = Duration(milliseconds: 150);

/// Shows the content of [builder] in a sheet titled [title] and completes
/// with the value it's popped with (`Navigator.pop(context, value)` from
/// inside the sheet), or null when dismissed.
///
/// A [dismissible] sheet closes from its close button, a tap on the
/// backdrop, a drag or flick down, the Escape key and the VoiceOver escape
/// gesture. A sheet that isn't dismissible has no close button and only
/// rubber-bands when dragged; its content must pop it.
///
/// While the sheet is open the status bar turns light over the backdrop,
/// VoiceOver is confined to the sheet and starts at its title, and keyboard
/// focus moves into the sheet and back to where it was afterwards.
Future<T?> showHoopsSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  bool dismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push(
    HoopsSheetRoute<T>(
      title: title,
      builder: builder,
      dismissible: dismissible,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
    ),
  );
}

/// The route behind [showHoopsSheet], for pushing a sheet by hand.
class HoopsSheetRoute<T> extends PopupRoute<T> {
  HoopsSheetRoute({
    required this.title,
    required this.builder,
    this.dismissible = true,
    this._capturedThemes,
    super.settings,
  });

  final String title;
  final WidgetBuilder builder;
  final bool dismissible;
  final CapturedThemes? _capturedThemes;

  @override
  Duration get transitionDuration => _enterDuration;

  @override
  Duration get reverseTransitionDuration => _exitDuration;

  // The sheet draws its own dimmed, blurred backdrop; the route's barrier is
  // transparent and only turns taps on the backdrop (and Escape) into a pop.
  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => dismissible;

  @override
  String? get barrierLabel => null;

  // VoiceOver users close the sheet with its close button or the escape
  // gesture; the backdrop isn't an element of its own.
  @override
  bool get semanticsDismissible => false;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final page = _SheetRoutePage<T>(route: this, animation: animation);
    return _capturedThemes?.wrap(page) ?? page;
  }
}

class _SheetRoutePage<T> extends StatefulWidget {
  const _SheetRoutePage({required this.route, required this.animation});

  final HoopsSheetRoute<T> route;
  final Animation<double> animation;

  @override
  State<_SheetRoutePage<T>> createState() => _SheetRoutePageState<T>();
}

class _SheetRoutePageState<T> extends State<_SheetRoutePage<T>>
    with SingleTickerProviderStateMixin {
  late final _SheetDrag _drag = _SheetDrag(
    vsync: this,
    dismissible: widget.route.dismissible,
    onDismiss: _close,
  );

  void _close() {
    if (widget.route.isCurrent) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final topGap = math.max(16.0, MediaQuery.paddingOf(context).top);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: HoopsStatusBar.onInk,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: route.title,
        onDismiss: route.dismissible ? _close : null,
        child: _SheetDragScope(
          drag: _drag,
          child: _SheetFrame(
            animation: widget.animation,
            topGap: topGap,
            drag: _drag,
            panel: HoopsSheetPanel(
              title: route.title,
              onClose: route.dismissible ? _close : null,
              child: Builder(builder: route.builder),
            ),
          ),
        ),
      ),
    );
  }
}

/// The paper sheet itself (`.modal-panel`, `.q-sheet`): rounded top
/// corners, an ink outline, safe-area padding at the bottom, and content
/// that scrolls once it's taller than the space the sheet is given.
///
/// With a [title] it has the legacy header: the title in Anton over a rule,
/// and a round close button when [onClose] is set. The header stays put
/// while the content scrolls.
///
/// [showHoopsSheet] builds one for you. Use it directly, inside a
/// [HoopsSheetOverlay], for a sheet that isn't a route, like the question
/// card over the board (with [questionPadding] and no title).
class HoopsSheetPanel extends StatefulWidget {
  const HoopsSheetPanel({
    super.key,
    required this.child,
    this.title,
    this.onClose,
    this.padding = modalPadding,
  });

  /// `.modal-panel { padding: 20px 22px 18px }`.
  static const EdgeInsets modalPadding = EdgeInsets.fromLTRB(22, 20, 22, 18);

  /// `.q-sheet { padding: 20px 20px 16px }`.
  static const EdgeInsets questionPadding = EdgeInsets.fromLTRB(20, 20, 20, 16);

  final Widget child;
  final String? title;
  final VoidCallback? onClose;

  /// The panel's padding; the bottom safe-area inset is added to it.
  final EdgeInsets padding;

  @override
  State<HoopsSheetPanel> createState() => _HoopsSheetPanelState();
}

class _HoopsSheetPanelState extends State<HoopsSheetPanel> {
  // Inside a sheet route the content's scroll view also drives the drag:
  // pulling down at the top of the content moves the sheet instead.
  late final _SheetDrag? _drag = _SheetDragScope.maybeOf(context);
  late final ScrollController _scroll = switch (_drag) {
    final drag? => _SheetScrollController(drag),
    null => ScrollController(),
  };

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = widget.padding;
    final short = HoopsLayout.isShort(context);
    final title = widget.title;
    final header = title == null
        ? null
        : _SheetHeader(
            title: title,
            onClose: widget.onClose,
            padding: padding,
            short: short,
          );
    final content = CupertinoScrollbar(
      controller: _scroll,
      child: SingleChildScrollView(
        controller: _scroll,
        physics: _drag == null ? null : const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          padding.left,
          header == null ? padding.top : (short ? 10 : 14),
          padding.right,
          padding.bottom + MediaQuery.paddingOf(context).bottom,
        ),
        child: widget.child,
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: DefaultTextStyle(
        style: HoopsType.body(color: HoopsColors.ink),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: HoopsColors.paper,
            border: Border(top: _outline, left: _outline, right: _outline),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?header,
              Flexible(child: content),
            ],
          ),
        ),
      ),
    );
  }
}

const BorderSide _outline = BorderSide(color: HoopsColors.ink, width: 1.5);

/// `.modal-header`: the title over a 1.5 pt rule, the close button beside
/// it. Taps in the panel's padding around the close button reach it.
class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    required this.onClose,
    required this.padding,
    required this.short,
  });

  final String title;
  final VoidCallback? onClose;
  final EdgeInsets padding;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final size = short ? 26.0 : 30.0;
    final onClose = this.onClose;
    return HitSlop(
      padding: EdgeInsets.fromLTRB(padding.left, padding.top, padding.right, 0),
      child: DecoratedBox(
        decoration: const BoxDecoration(border: Border(bottom: _outline)),
        child: Padding(
          padding: EdgeInsets.only(bottom: (short ? 8 : 12) + _outline.width),
          // The close button stretches to the title's height so taps above
          // and below it land on it even when the title wraps.
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Semantics(
                      header: true,
                      child: Text(
                        title.toUpperCase(),
                        semanticsLabel: title,
                        // The heading inherits the page's -0.005 em of 16 pt.
                        style: HoopsType.display(
                          size,
                          tracking: -0.08 / size,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
                if (onClose != null)
                  _CloseButton(title: title, onPressed: onClose),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.modal-close`: a 40 pt outlined circle with the close glyph.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.title, required this.onPressed});

  final String title;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    semanticLabel: 'Close $title',
    builder: (context, pressed) => PressFeedback(
      pressed: pressed,
      scale: 0.92,
      child: const SizedBox(
        width: 40,
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.fromBorderSide(_outline),
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Center(
                child: HoopsIconView(HoopsIcon.close, color: HoopsColors.ink),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A sheet that is part of a screen rather than a route: the question card
/// over the board. It brings [child] (usually a [HoopsSheetPanel]) up over
/// a dimmed, blurred backdrop when it appears, and takes it away when
/// [closing] turns true, calling [onClosed] once it's gone.
///
/// The backdrop swallows taps (or passes them to [onBackdropTap]) and
/// VoiceOver ignores what's behind it. Give it a [semanticLabel] so
/// VoiceOver announces it. The status bar is left to the screen.
class HoopsSheetOverlay extends StatefulWidget {
  const HoopsSheetOverlay({
    super.key,
    required this.child,
    this.closing = false,
    this.onClosed,
    this.onBackdropTap,
    this.semanticLabel,
  });

  final Widget child;
  final bool closing;
  final VoidCallback? onClosed;
  final VoidCallback? onBackdropTap;
  final String? semanticLabel;

  @override
  State<HoopsSheetOverlay> createState() => _HoopsSheetOverlayState();
}

class _HoopsSheetOverlayState extends State<HoopsSheetOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _presence = AnimationController(
    vsync: this,
    duration: _enterDuration,
    reverseDuration: _exitDuration,
  )..addStatusListener(_onStatus);

  @override
  void initState() {
    super.initState();
    if (!widget.closing) _presence.forward();
  }

  @override
  void didUpdateWidget(HoopsSheetOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.closing == oldWidget.closing) return;
    if (widget.closing) {
      _presence.reverse();
    } else {
      _presence.forward();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status.isDismissed && widget.closing) widget.onClosed?.call();
  }

  @override
  void dispose() {
    _presence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.semanticLabel;
    return BlockSemantics(
      child: Semantics(
        scopesRoute: true,
        namesRoute: label != null,
        explicitChildNodes: true,
        label: label,
        child: _SheetFrame(
          animation: _presence,
          // `.q-sheet { max-height: calc(100dvh - env(safe-area-inset-top) - 8px) }`
          topGap: MediaQuery.paddingOf(context).top + 8,
          absorbBackdrop: true,
          onBackdropTap: widget.onBackdropTap,
          panel: widget.child,
        ),
      ),
    );
  }
}

/// The backdrop and the panel's motion, shared by the route and the overlay.
class _SheetFrame extends StatefulWidget {
  const _SheetFrame({
    required this.animation,
    required this.topGap,
    required this.panel,
    this.drag,
    this.absorbBackdrop = false,
    this.onBackdropTap,
  });

  final Animation<double> animation;

  /// The space kept free above the panel.
  final double topGap;
  final Widget panel;
  final _SheetDrag? drag;

  /// Whether the backdrop takes taps itself; otherwise they fall through to
  /// the route's barrier below.
  final bool absorbBackdrop;
  final VoidCallback? onBackdropTap;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame> {
  late final CurvedAnimation _backdrop = CurvedAnimation(
    parent: widget.animation,
    curve: const Interval(0, 0.5, curve: HoopsMotion.ease),
    reverseCurve: HoopsMotion.ease.flipped,
  );
  late CurvedAnimation _panel;
  bool? _reduced;

  /// The rubber band that shows below the panel when it's dragged up.
  static const double _skirt = 160;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = HoopsMotion.reduced(context);
    if (reduced == _reduced) return;
    if (_reduced != null) _panel.dispose();
    _reduced = reduced;
    _panel = reduced
        ? CurvedAnimation(
            parent: widget.animation,
            curve: const Interval(0, 0.5, curve: HoopsMotion.ease),
            reverseCurve: Interval(
              0,
              _reducedExitDuration.inMicroseconds /
                  _exitDuration.inMicroseconds,
              curve: HoopsMotion.ease,
            ).flipped,
          )
        : CurvedAnimation(
            parent: widget.animation,
            curve: HoopsMotion.easeOut,
            reverseCurve: HoopsMotion.easeOut.flipped,
          );
  }

  @override
  void dispose() {
    _backdrop.dispose();
    _panel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drag = widget.drag;
    final reduced = _reduced ?? false;
    var panel = widget.panel;
    if (drag != null) {
      panel = GestureDetector(
        excludeFromSemantics: true,
        onVerticalDragUpdate: (details) =>
            drag.dragBy(details.primaryDelta ?? 0),
        onVerticalDragEnd: (details) =>
            drag.release(details.primaryVelocity ?? 0),
        onVerticalDragCancel: () => drag.release(0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            KeyedSubtree(key: drag.panelKey, child: panel),
            const Positioned(
              left: 0,
              right: 0,
              bottom: -_skirt,
              height: _skirt,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: HoopsColors.paper,
                  border: Border(left: _outline, right: _outline),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return AnimatedBuilder(
      animation: Listenable.merge([_backdrop, _panel, ?drag]),
      child: panel,
      builder: (context, child) {
        final shown = _panel.value;
        final offset = drag?.offset ?? 0;
        // The backdrop lightens as the sheet is pulled down.
        final dim = (_backdrop.value * (1 - (drag?.fraction ?? 0))).clamp(
          0.0,
          1.0,
        );
        Widget backdrop = BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 4 * dim, sigmaY: 4 * dim),
          child: ColoredBox(
            color: HoopsColors.scrim.withValues(
              alpha: HoopsColors.scrim.a * dim,
            ),
          ),
        );
        backdrop = widget.absorbBackdrop
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onBackdropTap,
                child: backdrop,
              )
            : IgnorePointer(child: backdrop);

        // Sliding: the panel travels its own height, and a drag offset
        // carries through the exit so a flicked sheet keeps going down.
        final moved = reduced
            ? Opacity(
                opacity: shown,
                child: Transform.translate(
                  offset: Offset(0, offset),
                  child: child,
                ),
              )
            : FractionalTranslation(
                translation: Offset(0, 1 - shown),
                child: Transform.translate(
                  offset: Offset(0, shown * offset),
                  child: child,
                ),
              );

        return Stack(
          fit: StackFit.expand,
          children: [
            backdrop,
            Padding(
              padding: EdgeInsets.only(
                top: widget.topGap,
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: HoopsLayout.maxSheetWidth,
                  ),
                  child: moved,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The interactive drag of a sheet route: where the finger has pulled the
/// panel, and what happens when it lets go.
class _SheetDrag extends ChangeNotifier {
  _SheetDrag({
    required TickerProvider vsync,
    required this.dismissible,
    required this.onDismiss,
  }) : _settle = AnimationController.unbounded(vsync: vsync) {
    _settle.addListener(() => _setTravel(_settle.value));
  }

  final bool dismissible;
  final VoidCallback onDismiss;
  final GlobalKey panelKey = GlobalKey(debugLabel: 'HoopsSheetPanel');
  final AnimationController _settle;

  /// How far a flick would carry the sheet, per pt/s of release velocity:
  /// UIScrollView's normal deceleration rate (0.998 per ms) projected to
  /// rest, as Apple's fluid-interface guidelines suggest for dismissal.
  static const double _projection = 0.998 / (1 - 0.998) / 1000;

  /// The longest a rubber-banded drag can stretch.
  static const double _stretchLimit = 120;

  static final SpringDescription _spring =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 400),
      );

  /// The finger's travel since the sheet was at rest, down positive.
  double _travel = 0;
  bool _dismissed = false;

  /// The panel's height, measured as a drag starts moving it.
  double _height = 0;

  bool get isDisplaced => _travel != 0;

  /// The panel's displacement, down positive. Pulling up, or pulling down a
  /// sheet that can't be dismissed, meets increasing resistance.
  double get offset => switch (_travel) {
    >= 0 when dismissible => _travel,
    >= 0 => _rubberBand(_travel),
    _ => -_rubberBand(-_travel),
  };

  /// [offset] as a fraction of the panel's height, from 0 to 1.
  double get fraction => _height > 0 ? (offset / _height).clamp(0.0, 1.0) : 0;

  /// UIScrollView's rubber-band curve.
  static double _rubberBand(double distance) =>
      (1 - 1 / (distance * 0.55 / _stretchLimit + 1)) * _stretchLimit;

  /// Moves the sheet by [delta]. With [handOff], the part of an upward move
  /// past the resting position is not applied but returned, for the
  /// content's scroll view to use.
  double dragBy(double delta, {bool handOff = false}) {
    if (_dismissed) return 0;
    _settle.stop();
    if (_travel == 0) _height = panelKey.currentContext?.size?.height ?? 0;
    final next = _travel + delta;
    if (handOff && next < 0) {
      _setTravel(0);
      return next;
    }
    _setTravel(next);
    return 0;
  }

  /// Ends a drag with [velocity] (pt/s, down positive): dismisses the sheet
  /// if the flick would carry it past half its height, otherwise springs it
  /// back to rest.
  void release(double velocity) {
    if (_dismissed || _travel == 0) return;
    if (dismissible &&
        _travel > 0 &&
        _travel + velocity * _projection > _height / 2) {
      _dismissed = true;
      onDismiss();
      return;
    }
    _settle
      ..value = _travel
      ..animateWith(SpringSimulation(_spring, _travel, 0, velocity));
  }

  void _setTravel(double travel) {
    if (travel == _travel) return;
    _travel = travel;
    notifyListeners();
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }
}

class _SheetDragScope extends InheritedWidget {
  const _SheetDragScope({required this.drag, required super.child});

  final _SheetDrag drag;

  static _SheetDrag? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_SheetDragScope>()?.drag;

  @override
  bool updateShouldNotify(_SheetDragScope oldWidget) => drag != oldWidget.drag;
}

class _SheetScrollController extends ScrollController {
  _SheetScrollController(this.sheet);

  final _SheetDrag sheet;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _SheetScrollPosition(
    sheet: sheet,
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );
}

/// Hands drags between the content and the sheet, as iOS sheets do: at the
/// top of the content, pulling down moves the sheet; pushing a displaced
/// sheet back up returns it to rest before the content scrolls again.
class _SheetScrollPosition extends ScrollPositionWithSingleContext {
  _SheetScrollPosition({
    required this.sheet,
    required super.physics,
    required super.context,
    super.oldPosition,
  });

  final _SheetDrag sheet;

  @override
  void applyUserOffset(double delta) {
    // A positive delta is the finger moving down.
    if (sheet.isDisplaced || (delta > 0 && pixels <= minScrollExtent)) {
      final rest = sheet.dragBy(delta, handOff: true);
      if (rest != 0) super.applyUserOffset(rest);
      return;
    }
    super.applyUserOffset(delta);
  }

  @override
  void goBallistic(double velocity) {
    if (sheet.isDisplaced) {
      // A scroll velocity is positive when the content moves up.
      sheet.release(-velocity);
      super.goBallistic(0);
      return;
    }
    super.goBallistic(velocity);
  }
}
