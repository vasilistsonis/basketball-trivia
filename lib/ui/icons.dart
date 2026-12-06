// The app's icons and brand marks, drawn natively with the exact geometry of
// the legacy SVGs (src/components/Icons.tsx): a 24-unit viewBox, the same
// stroke widths, caps and joins.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'theme.dart';

/// Every icon of the legacy set, with the size it was drawn at by default.
enum HoopsIcon {
  globe(16),
  clock(16),
  shield(16),
  missing(16),
  player(16),
  arrow(18),
  bolt(16),
  target(16),
  check(14),
  cross(14),
  sound(16),
  soundMuted(16),
  trophy(24),
  basketball(16),

  /// The close glyph of the sheet header (`m6 6 12 12M18 6 6 18`).
  close(20);

  const HoopsIcon(this.defaultSize);

  final double defaultSize;
}

/// The icon for a category id, as the legacy `CATEGORY_ICONS` map; unknown
/// ids get the basketball.
HoopsIcon categoryIconFor(String categoryId) => switch (categoryId) {
  'geography' => HoopsIcon.globe,
  'history' => HoopsIcon.clock,
  'logo' => HoopsIcon.shield,
  'guess-whos-missing' => HoopsIcon.missing,
  'guess-the-player' => HoopsIcon.player,
  _ => HoopsIcon.basketball,
};

/// An icon at [size] (the icon's legacy default when null), in [color].
/// Like SVG `currentColor`, the colour defaults to the surrounding text
/// colour. Icons are decorative unless given a [semanticLabel].
class HoopsIconView extends StatelessWidget {
  const HoopsIconView(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final HoopsIcon icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final paint =
        color ?? DefaultTextStyle.of(context).style.color ?? HoopsColors.ink;
    final glyph = SizedBox.square(
      dimension: size ?? icon.defaultSize,
      child: CustomPaint(painter: HoopsIconPainter(icon, paint)),
    );
    return switch (semanticLabel) {
      final label? => Semantics(image: true, label: label, child: glyph),
      null => glyph,
    };
  }
}

/// Paints a [HoopsIcon], scaled from its 24-unit viewBox to fit the canvas.
class HoopsIconPainter extends CustomPainter {
  HoopsIconPainter(this.icon, this.color);

  final HoopsIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    canvas
      ..save()
      ..translate((size.width - 24 * scale) / 2, (size.height - 24 * scale) / 2)
      ..scale(scale);
    for (final mark in _IconGeometry.of(icon)) {
      canvas.drawPath(
        mark.path,
        Paint()
          ..color = color
          ..style = mark.fill ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = mark.width
          ..strokeCap = mark.cap
          ..strokeJoin = mark.join,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HoopsIconPainter oldDelegate) =>
      oldDelegate.icon != icon || oldDelegate.color != color;
}

typedef _Mark = ({
  Path path,
  double width,
  StrokeCap cap,
  StrokeJoin join,
  bool fill,
});

/// The legacy SVG paths, command for command. SVG's defaults are butt caps
/// and miter joins; arcs with sweep-flag 1 run clockwise on screen.
abstract final class _IconGeometry {
  static final Map<HoopsIcon, List<_Mark>> _cache = {
    for (final icon in HoopsIcon.values) icon: _build(icon),
  };

  static List<_Mark> of(HoopsIcon icon) => _cache[icon] ?? const [];

  static _Mark _stroke(
    Path path,
    double width, {
    StrokeCap cap = StrokeCap.butt,
    StrokeJoin join = StrokeJoin.miter,
  }) => (path: path, width: width, cap: cap, join: join, fill: false);

  static _Mark _fill(Path path) => (
    path: path,
    width: 0,
    cap: StrokeCap.butt,
    join: StrokeJoin.miter,
    fill: true,
  );

  static Path _circle(double cx, double cy, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));

  static Path _lines(List<(double, double, double, double)> segments) {
    final path = Path();
    for (final (x1, y1, x2, y2) in segments) {
      path
        ..moveTo(x1, y1)
        ..lineTo(x2, y2);
    }
    return path;
  }

  static List<_Mark> _build(HoopsIcon icon) => switch (icon) {
    HoopsIcon.globe => [
      _stroke(_circle(12, 12, 9), 1.6),
      _stroke(
        Path()..addOval(
          Rect.fromCenter(center: const Offset(12, 12), width: 8, height: 18),
        ),
        1.6,
      ),
      _stroke(_lines([(3, 12, 21, 12)]), 1.6),
    ],
    HoopsIcon.clock => [
      _stroke(_circle(12, 12, 9), 1.6),
      _stroke(
        Path()
          ..moveTo(12, 7)
          ..lineTo(12, 12)
          ..lineTo(15, 14),
        1.6,
        cap: StrokeCap.round,
      ),
    ],
    HoopsIcon.shield => [
      _stroke(
        Path()
          ..moveTo(12, 3)
          ..lineTo(20, 6)
          ..lineTo(20, 12)
          ..cubicTo(20, 17, 16.5, 20, 12, 21)
          ..cubicTo(7.5, 20, 4, 17, 4, 12)
          ..lineTo(4, 6)
          ..lineTo(12, 3)
          ..close(),
        1.6,
        join: StrokeJoin.round,
      ),
    ],
    HoopsIcon.missing => [
      _stroke(_circle(8, 8, 3), 1.6),
      _stroke(
        Path()
          ..moveTo(3, 19)
          ..cubicTo(3, 16, 5, 14, 8, 14)
          ..cubicTo(11, 14, 13, 16, 13, 19),
        1.6,
      ),
      // `M16 7h5M16 11h5M16 15h5` with `stroke-dasharray="2 2"`: each 5-unit
      // line is a 2-unit dash, a 2-unit gap and a final 1-unit dash.
      _stroke(
        _lines([
          for (final y in const [7.0, 11.0, 15.0]) ...[
            (16, y, 18, y),
            (20, y, 21, y),
          ],
        ]),
        1.6,
      ),
    ],
    HoopsIcon.player => [
      _stroke(_circle(12, 7, 3.2), 1.6),
      _stroke(
        Path()
          ..moveTo(5, 21)
          ..cubicTo(5, 17, 8, 14, 12, 14)
          ..cubicTo(16, 14, 19, 17, 19, 21),
        1.6,
      ),
    ],
    HoopsIcon.arrow => [
      _stroke(
        _lines([(5, 12, 19, 12)])
          ..moveTo(13, 6)
          ..lineTo(19, 12)
          ..lineTo(13, 18),
        2.2,
        cap: StrokeCap.round,
        join: StrokeJoin.round,
      ),
    ],
    HoopsIcon.bolt => [
      _stroke(
        Path()
          ..moveTo(13, 2)
          ..lineTo(4, 14)
          ..lineTo(11, 14)
          ..lineTo(10, 22)
          ..lineTo(19, 10)
          ..lineTo(12, 10)
          ..lineTo(13, 2)
          ..close(),
        1.6,
        join: StrokeJoin.round,
      ),
    ],
    HoopsIcon.target => [
      _stroke(_circle(12, 12, 9), 1.6),
      _stroke(_circle(12, 12, 5), 1.6),
      _fill(_circle(12, 12, 1.5)),
    ],
    HoopsIcon.check => [
      _stroke(
        Path()
          ..moveTo(4, 12)
          ..lineTo(9, 17)
          ..lineTo(20, 5),
        2.4,
        cap: StrokeCap.round,
        join: StrokeJoin.round,
      ),
    ],
    HoopsIcon.cross => [
      _stroke(
        _lines([(5, 5, 19, 19), (19, 5, 5, 19)]),
        2.4,
        cap: StrokeCap.round,
      ),
    ],
    HoopsIcon.sound => [
      _speaker(),
      _stroke(
        Path()
          ..moveTo(16.5, 8.5)
          ..arcToPoint(
            const Offset(16.5, 15.5),
            radius: const Radius.circular(5),
          )
          ..moveTo(19, 6)
          ..arcToPoint(
            const Offset(19, 18),
            radius: const Radius.circular(8.5),
          ),
        1.6,
        cap: StrokeCap.round,
      ),
    ],
    HoopsIcon.soundMuted => [
      _speaker(),
      _stroke(
        _lines([(16, 9, 21, 15), (21, 9, 16, 15)]),
        1.6,
        cap: StrokeCap.round,
      ),
    ],
    HoopsIcon.trophy => [
      _stroke(
        Path()
          ..moveTo(7, 4)
          ..lineTo(17, 4)
          ..lineTo(17, 9)
          ..arcToPoint(
            const Offset(7, 9),
            radius: const Radius.circular(5),
            largeArc: true,
          )
          ..lineTo(7, 4)
          ..close(),
        1.6,
        join: StrokeJoin.round,
      ),
      _stroke(
        Path()
          ..moveTo(7, 6)
          ..lineTo(3, 6)
          ..lineTo(3, 8)
          ..arcToPoint(
            const Offset(6, 11),
            radius: const Radius.circular(3),
            clockwise: false,
          )
          ..moveTo(17, 6)
          ..lineTo(21, 6)
          ..lineTo(21, 8)
          ..arcToPoint(const Offset(18, 11), radius: const Radius.circular(3)),
        1.6,
      ),
      _stroke(
        _lines([(9, 19, 15, 19), (12, 14, 12, 19)]),
        1.6,
        cap: StrokeCap.round,
      ),
    ],
    HoopsIcon.basketball => [
      _stroke(_circle(12, 12, 10), 1.6),
      _stroke(
        _lines([(2, 12, 22, 12), (12, 2, 12, 22)])
          ..moveTo(4.9, 5)
          ..arcToPoint(const Offset(4.9, 19), radius: const Radius.circular(14))
          ..moveTo(19.1, 5)
          ..arcToPoint(
            const Offset(19.1, 19),
            radius: const Radius.circular(14),
            clockwise: false,
          ),
        1.6,
        cap: StrokeCap.round,
      ),
    ],
    HoopsIcon.close => [
      _stroke(
        _lines([(6, 6, 18, 18), (18, 6, 6, 18)]),
        2,
        cap: StrokeCap.round,
      ),
    ],
  };

  /// `M4 9h4l5-4v14l-5-4H4V9z`, shared by both sound icons.
  static _Mark _speaker() => _stroke(
    Path()
      ..moveTo(4, 9)
      ..lineTo(8, 9)
      ..lineTo(13, 5)
      ..lineTo(13, 19)
      ..lineTo(8, 15)
      ..lineTo(4, 15)
      ..lineTo(4, 9)
      ..close(),
    1.6,
    join: StrokeJoin.round,
  );
}

/// The decorative court lines behind the hero titles: three concentric
/// circles and a half-court line on a 400-unit viewBox, fitted and centred
/// in the box it's given.
class CourtArc extends StatelessWidget {
  const CourtArc({
    super.key,
    this.stroke = HoopsColors.ink,
    this.opacity = 0.08,
  });

  final Color stroke;
  final double opacity;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _CourtArcPainter(stroke, opacity),
    size: Size.infinite,
  );
}

class _CourtArcPainter extends CustomPainter {
  _CourtArcPainter(this.stroke, this.opacity);

  final Color stroke;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 400;
    canvas
      ..save()
      ..translate(
        (size.width - 400 * scale) / 2,
        (size.height - 400 * scale) / 2,
      )
      ..scale(scale);
    // Each SVG element carries its own opacity, so where the line crosses a
    // circle the two strokes compound, as they did on the web.
    Paint line(double alpha) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = stroke.withValues(alpha: stroke.a * alpha);
    final ring = line(opacity);
    for (final radius in const [180.0, 120.0, 60.0]) {
      canvas.drawCircle(const Offset(200, 200), radius, ring);
    }
    canvas
      ..drawLine(
        const Offset(0, 200),
        const Offset(400, 200),
        line(opacity * 0.6),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_CourtArcPainter oldDelegate) =>
      oldDelegate.stroke != stroke || oldDelegate.opacity != opacity;
}

/// The Hoops Trivia wordmark: the orange ball and the name in Anton.
/// It drops in and the ball spins into place when it appears, unless
/// [animate] is false.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.light = false, this.animate = true});

  /// White lettering, for the dark results screen.
  final bool light;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    const ball = SizedBox.square(
      dimension: 18,
      child: CustomPaint(painter: _BallPainter()),
    );
    final mark = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (animate)
          const Entrance(
            keyframes: Keyframes.dotSpin,
            duration: Duration(milliseconds: 500),
            delay: Duration(milliseconds: 200),
            child: ball,
          )
        else
          ball,
        const SizedBox(width: 8),
        Text(
          'HOOPS TRIVIA',
          semanticsLabel: 'Hoops Trivia',
          maxLines: 1,
          style: HoopsType.display(
            18,
            tracking: 0.02,
            height: HoopsType.bodyLineHeight,
            color: light ? HoopsColors.white : HoopsColors.ink,
          ),
        ),
      ],
    );
    if (!animate) return mark;
    return Entrance(keyframes: Keyframes.fadeSlideDown, child: mark);
  }
}

/// The wordmark ball: an orange disc crossed by two hairline seams.
class _BallPainter extends CustomPainter {
  const _BallPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final disc = Offset.zero & size;
    canvas
      ..save()
      ..clipPath(Path()..addOval(disc))
      ..drawRect(disc, Paint()..color = HoopsColors.orange);
    // Two linear gradients with hard stops at 49 % and 51 %; where they
    // cross, the 35 % black compounds just as the layered gradients did.
    final seam = Paint()..color = const Color.fromRGBO(0, 0, 0, 0.35);
    canvas
      ..drawRect(
        Rect.fromLTRB(0, size.height * 0.49, size.width, size.height * 0.51),
        seam,
      )
      ..drawRect(
        Rect.fromLTRB(size.width * 0.49, 0, size.width * 0.51, size.height),
        seam,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BallPainter oldDelegate) => false;
}

/// The paper texture: a 3 pt grid of soft ink dots, multiplied onto the
/// surface below at [opacity] (0.45 on paper, 0.18 on the dark results
/// screen).
///
/// It is one rectangle filled with a cached, repeating 3 pt image tile, so
/// it costs a single draw however large the screen. Put it directly over
/// the background it textures, in the same layer, so the multiply blend
/// sees it; [ScreenShell] does this for you.
class PaperGrain extends StatelessWidget {
  const PaperGrain({super.key, this.opacity = 0.45});

  final double opacity;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _GrainPainter(opacity, MediaQuery.devicePixelRatioOf(context)),
  );
}

class _GrainPainter extends CustomPainter {
  _GrainPainter(this.opacity, this.pixelRatio);

  final double opacity;
  final double pixelRatio;

  static const double _tile = 3;
  static final Map<(double, double), Shader> _shaders = {};

  /// `radial-gradient(rgba(17,17,17,0.05) 1px, transparent 1px)` on a 3 px
  /// tile: a 1 px dot centred in each cell. The element's opacity is baked
  /// into the dot so a single fill does the whole job.
  static Shader _shader(double opacity, double pixelRatio) =>
      _shaders.putIfAbsent((opacity, pixelRatio), () {
        final pixels = math.max(1, (_tile * pixelRatio).round());
        final recorder = ui.PictureRecorder();
        Canvas(recorder)
          ..scale(pixels / _tile)
          ..drawCircle(
            const Offset(_tile / 2, _tile / 2),
            1,
            Paint()..color = HoopsColors.ink.withValues(alpha: 0.05 * opacity),
          );
        final picture = recorder.endRecording();
        final image = picture.toImageSync(pixels, pixels);
        picture.dispose();
        final toLogical = _tile / pixels;
        return ImageShader(
          image,
          TileMode.repeated,
          TileMode.repeated,
          Matrix4.diagonal3Values(toLogical, toLogical, 1).storage,
          filterQuality: FilterQuality.none,
        );
      });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = _shader(opacity, pixelRatio)
        ..blendMode = BlendMode.multiply,
    );
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) =>
      oldDelegate.opacity != opacity || oldDelegate.pixelRatio != pixelRatio;
}
