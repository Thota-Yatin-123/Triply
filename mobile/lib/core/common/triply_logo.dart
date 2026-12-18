import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';

/// The Triply mark: a capital "T" with a small aircraft flying an orbit around
/// it. The flight path passes behind the crossbar and in front of the stem, so
/// the plane genuinely circles the letter.
///
/// The mark is drawn in code (no bitmap), so it stays crisp at any size. Its
/// geometry lives on a 100-unit grid and mirrors
/// `assets/branding/triply_logo.svg` and `tool/brand/generate_brand_assets.py`,
/// which produce the launcher icon: keep the three in step.
///
/// Pass [orbit] (0..1) to fly the plane once around the T. 0 and 1 are the
/// resting pose used by the launcher icon. The T itself never moves, and
/// updates repaint only the painter, never the widget tree.
class TriplyLogoMark extends StatelessWidget {
  const TriplyLogoMark({
    super.key,
    this.size = 56,
    this.inkColor = TriplyColors.navy,
    this.pathColor = TriplyColors.plane,
    this.planeColor = TriplyColors.skyDeep,
    this.orbit,
  });

  /// Width and height of the square the mark is drawn in.
  final double size;

  /// Colour of the "T".
  final Color inkColor;

  /// Colour of the flight path.
  final Color pathColor;

  /// Colour of the aircraft.
  final Color planeColor;

  /// Plane position as a fraction of one lap (0..1), or null for the resting
  /// pose.
  final Animation<double>? orbit;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: TriplyLogoPainter(
          inkColor: inkColor,
          pathColor: pathColor,
          planeColor: planeColor,
          orbit: orbit,
        ),
      ),
    );
  }
}

/// App-icon style tile: the mark on the same soft sky tile as the launcher
/// icon. Used where the logo sits on the pastel canvas (the auth screens).
class TriplyLogoBadge extends StatelessWidget {
  const TriplyLogoBadge({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: TriplyShadows.card,
      ),
      child: Center(child: TriplyLogoMark(size: size * 0.84)),
    );
  }
}

/// The "Triply" wordmark in the app's display typography.
///
/// It is brand artwork, so it ignores the user's font scale: it can never
/// overflow the layout it is placed in.
class TriplyWordmark extends StatelessWidget {
  const TriplyWordmark({super.key, this.fontSize = 34});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withNoTextScaling(
      child: Text(
        'Triply',
        maxLines: 1,
        style: TriplyType.display.copyWith(fontSize: fontSize, height: 1.2),
      ),
    );
  }
}

/// Geometry of the mark on a 100-unit grid.
abstract final class _Mark {
  // The "T": a pill-ended crossbar and a stem with a rounded foot.
  static const Rect bar = Rect.fromLTRB(23, 24, 77, 40);
  static const Rect stem = Rect.fromLTRB(42, 24, 58, 82);

  // The orbit: an ellipse around the stem, tilted so it climbs to the right.
  static const double centerX = 50;
  static const double centerY = 53;
  static const double radiusX = 41;
  static const double radiusY = 13;
  static const double tilt = -20 * math.pi / 180;
  static const Rect orbitRect = Rect.fromLTRB(
    -radiusX,
    -radiusY,
    radiusX,
    radiusY,
  );

  static const double pathWidth = 3;

  /// Clear space cut around the path and the plane where they pass over the T.
  static const double gap = 1.7;

  /// Plane angle on the orbit used for the resting pose (and launcher icon).
  static const double restTheta = 38 * math.pi / 180;

  static const Rect layerBounds = Rect.fromLTWH(-20, -20, 140, 140);

  /// Right half of the aircraft silhouette, nose to tail. The plane points
  /// along +x in its own coordinate space.
  static const List<Offset> _planeHalf = <Offset>[
    Offset(12, 0),
    Offset(10.2, 1.5),
    Offset(5, 2),
    Offset(-2.2, 11.5),
    Offset(-5.6, 11.5),
    Offset(-3.4, 2.3),
    Offset(-8.4, 1.9),
    Offset(-10.4, 5.3),
    Offset(-13, 5.3),
    Offset(-12.2, 1.2),
    Offset(-13.4, 0),
  ];

  static final Path plane = _buildPlane();

  static Path _buildPlane() {
    final points = <Offset>[
      ..._planeHalf,
      for (var i = _planeHalf.length - 2; i >= 1; i--)
        Offset(_planeHalf[i].dx, -_planeHalf[i].dy),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path..close();
  }

  static final RRect barShape = RRect.fromRectAndRadius(
    bar,
    Radius.circular(bar.height / 2),
  );

  static final RRect stemShape = RRect.fromRectAndCorners(
    stem,
    bottomLeft: Radius.circular(stem.width / 2),
    bottomRight: Radius.circular(stem.width / 2),
  );

  /// Point on the orbit at ellipse angle [theta].
  static Offset orbitPoint(double theta) {
    final x = radiusX * math.cos(theta);
    final y = radiusY * math.sin(theta);
    final c = math.cos(tilt);
    final s = math.sin(tilt);
    return Offset(centerX + x * c - y * s, centerY + x * s + y * c);
  }

  /// Direction of flight at [theta]. The plane circles counter-clockwise on
  /// screen, so [theta] decreases over a lap.
  static double heading(double theta) {
    final dx = radiusX * math.sin(theta);
    final dy = -radiusY * math.cos(theta);
    final c = math.cos(tilt);
    final s = math.sin(tilt);
    return math.atan2(dx * s + dy * c, dx * c - dy * s);
  }

  /// The near side of the orbit is drawn a little larger: a cheap depth cue.
  static double planeScale(double theta) {
    return 0.82 + 0.12 * (0.5 * math.sin(theta) + 0.5);
  }
}

/// Paints the Triply mark. Public so other surfaces can reuse it.
class TriplyLogoPainter extends CustomPainter {
  TriplyLogoPainter({
    required this.inkColor,
    required this.pathColor,
    required this.planeColor,
    this.orbit,
  }) : super(repaint: orbit);

  final Color inkColor;
  final Color pathColor;
  final Color planeColor;
  final Animation<double>? orbit;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;

    final lap = orbit?.value ?? 0;
    final theta = _Mark.restTheta - 2 * math.pi * lap;
    final planeInFront = math.sin(theta) > 0;

    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / 100);

    final pathPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _Mark.pathWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true
      ..color = pathColor;
    final planePaint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true
      ..color = planeColor;
    final inkPaint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true
      ..color = inkColor;

    // One isolated layer, so the clear-space cut-outs below never touch
    // whatever is painted behind the logo.
    canvas.saveLayer(_Mark.layerBounds, Paint());

    // 1. Far half of the orbit, and the plane while it is behind the T.
    _drawOrbitHalf(canvas, pathPaint, front: false);
    if (!planeInFront) {
      _drawPlane(canvas, theta, planePaint);
    }

    // 2. The T, with a gap cut where the near half of the orbit crosses it.
    canvas.saveLayer(_Mark.layerBounds, Paint());
    canvas.drawRRect(_Mark.barShape, inkPaint);
    canvas.drawRRect(_Mark.stemShape, inkPaint);
    final cutPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _Mark.pathWidth + 2 * _Mark.gap
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.clear;
    _drawOrbitHalf(canvas, cutPaint, front: true);
    canvas.restore();

    // 3. Near half of the orbit, in front of the T.
    _drawOrbitHalf(canvas, pathPaint, front: true);

    // 4. The plane in front, with clear space around it.
    if (planeInFront) {
      final scale = _Mark.planeScale(theta);
      final halo = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * _Mark.gap / scale
        ..strokeJoin = StrokeJoin.round
        ..blendMode = BlendMode.clear;
      final haloFill = Paint()..blendMode = BlendMode.clear;
      _drawPlane(canvas, theta, halo);
      _drawPlane(canvas, theta, haloFill);
      _drawPlane(canvas, theta, planePaint);
    }

    canvas.restore();
    canvas.restore();
  }

  void _drawOrbitHalf(Canvas canvas, Paint paint, {required bool front}) {
    canvas.save();
    canvas.translate(_Mark.centerX, _Mark.centerY);
    canvas.rotate(_Mark.tilt);
    canvas.drawArc(_Mark.orbitRect, front ? 0 : math.pi, math.pi, false, paint);
    canvas.restore();
  }

  void _drawPlane(Canvas canvas, double theta, Paint paint) {
    final position = _Mark.orbitPoint(theta);
    canvas.save();
    canvas.translate(position.dx, position.dy);
    canvas.rotate(_Mark.heading(theta));
    canvas.scale(_Mark.planeScale(theta));
    canvas.drawPath(_Mark.plane, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant TriplyLogoPainter oldDelegate) =>
      oldDelegate.inkColor != inkColor ||
      oldDelegate.pathColor != pathColor ||
      oldDelegate.planeColor != planeColor ||
      oldDelegate.orbit != orbit;
}
