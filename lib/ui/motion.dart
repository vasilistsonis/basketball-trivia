// Motion primitives: ports of the legacy CSS keyframes and press feedback.
//
// Everything here honours iOS Reduce Motion the way the legacy stylesheet
// did: the fades and colour changes that explain state stay, with the same
// timing; anything that travels, scales or spins is dropped.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'pressable.dart';
import 'theme.dart';

/// One frame of a motion: opacity plus a transform. Translation is in
/// logical pixels, rotation in turns (0.5 is 180 degrees).
@immutable
class MotionPose {
  const MotionPose({
    this.opacity = 1,
    this.dx = 0,
    this.dy = 0,
    this.scale = 1,
    this.turns = 0,
  });

  /// Fully visible, untransformed.
  static const MotionPose rest = MotionPose();

  final double opacity;
  final double dx;
  final double dy;
  final double scale;
  final double turns;

  /// The same pose with its travel, scale and rotation dropped: what Reduce
  /// Motion keeps.
  MotionPose get withoutTravel => MotionPose(opacity: opacity);

  static MotionPose lerp(MotionPose a, MotionPose b, double t) => MotionPose(
    opacity: _lerp(a.opacity, b.opacity, t),
    dx: _lerp(a.dx, b.dx, t),
    dy: _lerp(a.dy, b.dy, t),
    scale: _lerp(a.scale, b.scale, t),
    turns: _lerp(a.turns, b.turns, t),
  );

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  /// The transform, applied like CSS `translate(...) rotate(...) scale(...)`.
  Matrix4 get transform {
    final matrix = Matrix4.translationValues(dx, dy, 0);
    if (turns != 0) matrix.rotateZ(turns * 2 * math.pi);
    if (scale != 1) matrix.scaleByDouble(scale, scale, 1, 1);
    return matrix;
  }

  @override
  bool operator ==(Object other) =>
      other is MotionPose &&
      other.opacity == opacity &&
      other.dx == dx &&
      other.dy == dy &&
      other.scale == scale &&
      other.turns == turns;

  @override
  int get hashCode => Object.hash(opacity, dx, dy, scale, turns);

  @override
  String toString() =>
      'MotionPose(opacity: $opacity, dx: $dx, dy: $dy, scale: $scale, turns: $turns)';
}

/// A CSS `@keyframes` rule: poses at offsets from 0 to 1. As in CSS, the
/// timing curve applies to each segment between two stops, not to the whole
/// animation.
@immutable
class Keyframes {
  /// [stops] are at least two `(offset, pose)` pairs in increasing offset
  /// order, the first at 0 and the last at 1.
  const Keyframes(this.stops);

  final List<(double, MotionPose)> stops;

  /// `fadeIn`: opacity only.
  static const fadeIn = Keyframes([
    (0, MotionPose(opacity: 0)),
    (1, MotionPose.rest),
  ]);

  /// `fadeSlideUp`: rises 16 pt into place.
  static const fadeSlideUp = Keyframes([
    (0, MotionPose(opacity: 0, dy: HoopsMotion.enterY)),
    (1, MotionPose.rest),
  ]);

  /// `fadeSlideDown`: drops 10 pt into place (top bars, the scoreboard).
  static const fadeSlideDown = Keyframes([
    (0, MotionPose(opacity: 0, dy: -HoopsMotion.enterYSm)),
    (1, MotionPose.rest),
  ]);

  /// `fadeSlideRight`, `titleAccent` and `optionSlideIn`: slides 12 pt in
  /// from the left.
  static const fadeSlideRight = Keyframes([
    (0, MotionPose(opacity: 0, dx: -HoopsMotion.enterX)),
    (1, MotionPose.rest),
  ]);

  /// `titleReveal`: the big display titles rise 30 pt and grow from 95 %.
  static const titleReveal = Keyframes([
    (
      0,
      MotionPose(
        opacity: 0,
        dy: HoopsMotion.enterYLg,
        scale: HoopsMotion.enterScale,
      ),
    ),
    (1, MotionPose.rest),
  ]);

  /// `countUp`: stat numbers rise 10 pt and grow from 80 %.
  static const countUp = Keyframes([
    (
      0,
      MotionPose(
        opacity: 0,
        dy: HoopsMotion.enterYSm,
        scale: HoopsMotion.enterScaleLg,
      ),
    ),
    (1, MotionPose.rest),
  ]);

  /// `cardSlideUp`: the team cards rise 24 pt.
  static const cardSlideUp = Keyframes([
    (0, MotionPose(opacity: 0, dy: HoopsMotion.enterY * 1.5)),
    (1, MotionPose.rest),
  ]);

  /// `resultSlam`: the verdict banner overshoots slightly and settles.
  static const resultSlam = Keyframes([
    (0, MotionPose(opacity: 0, dy: 10, scale: 0.96)),
    (0.6, MotionPose(dy: -2, scale: 1.01)),
    (1, MotionPose.rest),
  ]);

  /// `goTitleSlam`: the results title lands from 40 pt below.
  static const goTitleSlam = Keyframes([
    (0, MotionPose(opacity: 0, dy: 40, scale: 0.85)),
    (0.6, MotionPose(dy: -4, scale: 1.02)),
    (1, MotionPose.rest),
  ]);

  /// `dotSpin`: the wordmark ball spins in half a turn.
  static const dotSpin = Keyframes([
    (0, MotionPose(opacity: 0, turns: -0.5, scale: 0.6)),
    (1, MotionPose.rest),
  ]);

  /// `slotStamp`: an answered tile settles from 110 %.
  static const slotStamp = Keyframes([
    (0, MotionPose(opacity: 0.5, scale: 1.1)),
    (1, MotionPose.rest),
  ]);

  /// `optionElim`: a Fifty Fifty answer dips and stays at 35 %.
  static const optionElim = Keyframes([
    (0, MotionPose.rest),
    (0.5, MotionPose(opacity: 0.5, scale: 0.98)),
    (1, MotionPose(opacity: 0.35)),
  ]);

  /// The pose at progress [t] (0 to 1), each segment eased with [curve].
  MotionPose at(double t, Curve curve) {
    var (fromAt, from) = stops.first;
    for (final (toAt, to) in stops.skip(1)) {
      if (t <= toAt) {
        final span = toAt - fromAt;
        final local = span <= 0 ? 1.0 : ((t - fromAt) / span).clamp(0.0, 1.0);
        return MotionPose.lerp(from, to, curve.transform(local));
      }
      (fromAt, from) = (toAt, to);
    }
    return stops.last.$2;
  }
}

/// Plays [keyframes] once when it first appears, after [delay], like a CSS
/// animation with `fill-mode: both`: the first pose holds during the delay
/// and the last one after. Give it a new key to replay it.
///
/// Stagger lists with [HoopsMotion.stagger]. Entrances never block taps.
class Entrance extends StatefulWidget {
  const Entrance({
    super.key,
    required this.child,
    this.keyframes = Keyframes.fadeSlideUp,
    this.duration = const Duration(milliseconds: 400),
    this.delay = Duration.zero,
    this.curve = HoopsMotion.easeOut,
    this.alignment = Alignment.center,
  });

  final Widget child;
  final Keyframes keyframes;
  final Duration duration;
  final Duration delay;
  final Curve curve;

  /// The transform origin, centre by default as in CSS.
  final AlignmentGeometry alignment;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: widget.delay + widget.duration,
  )..forward();

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  MotionPose _pose() {
    final total = widget.delay + widget.duration;
    final elapsed = total * _clock.value;
    final t = widget.duration == Duration.zero
        ? 1.0
        : ((elapsed - widget.delay).inMicroseconds /
                  widget.duration.inMicroseconds)
              .clamp(0.0, 1.0);
    return widget.keyframes.at(t, widget.curve);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = HoopsMotion.reduced(context);
    return AnimatedBuilder(
      animation: _clock,
      child: widget.child,
      builder: (context, child) {
        final pose = reduced ? _pose().withoutTravel : _pose();
        return Opacity(
          opacity: pose.opacity.clamp(0.0, 1.0),
          child: Transform(
            transform: pose.transform,
            alignment: widget.alignment,
            child: child,
          ),
        );
      },
    );
  }
}

/// A [Pressable] that shrinks while pressed: scale 0.97 over 120 ms with the
/// strong ease-out, so the control feels like it's listening. Reduce Motion
/// keeps the [pressedOpacity] change and drops the scale.
class PressScale extends StatelessWidget {
  const PressScale({
    super.key,
    required this.onPressed,
    required this.child,
    this.scale = HoopsMotion.pressScale,
    this.pressedOpacity = 1,
    this.semanticLabel,
    this.selected,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final double scale;
  final double pressedOpacity;
  final String? semanticLabel;
  final bool? selected;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    semanticLabel: semanticLabel,
    selected: selected,
    builder: (context, pressed) => PressFeedback(
      pressed: pressed,
      scale: scale,
      pressedOpacity: pressedOpacity,
      child: child,
    ),
  );
}

/// The visual half of [PressScale], for controls that track the press
/// themselves (see [Pressable]).
class PressFeedback extends StatelessWidget {
  const PressFeedback({
    super.key,
    required this.pressed,
    required this.child,
    this.scale = HoopsMotion.pressScale,
    this.pressedOpacity = 1,
  });

  final bool pressed;
  final Widget child;
  final double scale;
  final double pressedOpacity;

  @override
  Widget build(BuildContext context) {
    final travel = !HoopsMotion.reduced(context);
    Widget result = child;
    if (pressedOpacity != 1) {
      result = AnimatedOpacity(
        opacity: pressed ? pressedOpacity : 1,
        duration: HoopsMotion.press,
        curve: HoopsMotion.ease,
        child: result,
      );
    }
    return AnimatedScale(
      scale: pressed && travel ? scale : 1,
      duration: HoopsMotion.press,
      curve: HoopsMotion.easeOut,
      child: result,
    );
  }
}

/// A score that pops when it changes: it jumps 6 pt up at 118 % in orange
/// and settles back in white over half a second. The first value shows
/// without a pop.
///
/// The pop scales about the centre of the box ScorePop is given, as the
/// legacy block element did, so give it the full width of its column.
class ScorePop extends StatefulWidget {
  const ScorePop({
    super.key,
    required this.value,
    required this.style,
    this.textAlign = TextAlign.start,
    this.popColor = HoopsColors.orange,
    this.digits = 2,
  });

  final int value;

  /// The settled style; its colour is where the flash fades to.
  final TextStyle style;
  final TextAlign textAlign;
  final Color popColor;

  /// Zero-padded width, `05` rather than `5`.
  final int digits;

  @override
  State<ScorePop> createState() => _ScorePopState();
}

class _ScorePopState extends State<ScorePop>
    with SingleTickerProviderStateMixin {
  static const _from = MotionPose(dy: -6, scale: 1.18);

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    value: 1,
  );
  late final Animation<double> _eased = CurvedAnimation(
    parent: _pop,
    curve: HoopsMotion.easeOut,
  );

  @override
  void didUpdateWidget(ScorePop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = HoopsMotion.reduced(context);
    final text = widget.value.toString().padLeft(widget.digits, '0');
    return AnimatedBuilder(
      animation: _eased,
      builder: (context, _) {
        final t = _eased.value;
        final pose = MotionPose.lerp(_from, MotionPose.rest, t);
        final color = Color.lerp(widget.popColor, widget.style.color, t);
        return Transform(
          transform: (reduced ? pose.withoutTravel : pose).transform,
          alignment: Alignment.center,
          child: Text(
            text,
            textAlign: widget.textAlign,
            style: widget.style.copyWith(color: color),
            semanticsLabel: '${widget.value}',
          ),
        );
      },
    );
  }
}
