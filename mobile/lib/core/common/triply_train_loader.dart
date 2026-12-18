import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';

/// A miniature railway used instead of a progress bar: a departure station on
/// the left, a destination station on the right and a small train running
/// between them.
///
/// This is an *indeterminate* indicator. The train leaves, arrives, rests and
/// leaves again on a fixed loop that is not tied to real work, so it never
/// claims a percentage or an end point it does not know.
///
/// * The track and stations are painted once and cached; only the train
///   repaints while it moves.
/// * With the OS "reduce motion" setting on, the train parks mid-journey.
/// * The widget is decorative: callers should exclude it from semantics.
class TriplyTrainLoader extends StatefulWidget {
  const TriplyTrainLoader({
    super.key,
    this.height = _designHeight,
    this.cycle = const Duration(milliseconds: 3000),
  });

  /// Height of the scene. Everything scales from the design height (96), so
  /// any value from about 56 up looks right.
  final double height;

  /// Duration of one departure-to-departure loop.
  final Duration cycle;

  @override
  State<TriplyTrainLoader> createState() => _TriplyTrainLoaderState();
}

class _TriplyTrainLoaderState extends State<TriplyTrainLoader>
    with SingleTickerProviderStateMixin {
  /// Loop position at which the train sits roughly mid-track (reduced motion).
  static const double _parkedValue = 0.48;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.cycle,
  );
  bool? _reducedMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = TriplyMotion.reduced(context);
    if (reduced == _reducedMotion) return;
    _reducedMotion = reduced;
    if (reduced) {
      _controller
        ..stop()
        ..value = _parkedValue;
    } else {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const RepaintBoundary(
            child: CustomPaint(painter: _StationsPainter()),
          ),
          RepaintBoundary(
            child: CustomPaint(painter: _TrainPainter(_controller)),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Layout. Everything is drawn in a design space that is 96 units tall and as
// wide as the screen needs, then scaled to the widget's real height.
// ---------------------------------------------------------------------------

const double _designHeight = 96;
const double _groundY = 72; // top of the rail
const double _houseWidth = 34;
const double _stopMargin = 8; // train stops this far from a station house
const double _carGap = 2.5;
const double _maxTrainLength = 124;
const double _locoRatio = 1.12; // locomotive length relative to a carriage

// Loop timeline (0..1): rest, depart, run, arrive, rest, fade, restart.
const double _departAt = 0.10;
const double _arriveAt = 0.86;

double _journey(double t) {
  if (t <= _departAt) return 0;
  if (t >= _arriveAt) return 1;
  return Curves.easeInOutCubic.transform(
    (t - _departAt) / (_arriveAt - _departAt),
  );
}

/// Opacity of the train: it fades out after arriving and back in at the
/// departure station, so the loop restart is never a visible jump.
double _presence(double t) {
  if (t < 0.05) return t / 0.05;
  if (t > 0.95) return (1 - t) / 0.05;
  return 1;
}

class _Layout {
  const _Layout(this.width);

  /// Scene width in design units.
  final double width;

  double get inset => math.max(26, width * 0.075);
  double get leftHouseX => inset;
  double get rightHouseX => width - inset;

  /// Furthest left the train's tail goes, and furthest right its nose goes.
  double get stopStart => leftHouseX + _houseWidth / 2 + _stopMargin;
  double get stopEnd => rightHouseX - _houseWidth / 2 - _stopMargin;

  double get trainLength =>
      math.max(60, math.min(_maxTrainLength, (stopEnd - stopStart) * 0.6));
  double get travel => math.max(0, stopEnd - stopStart - trainLength);
}

// ---------------------------------------------------------------------------
// Track and stations (static).
// ---------------------------------------------------------------------------

class _StationsPainter extends CustomPainter {
  const _StationsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / _designHeight;
    if (scale <= 0 || size.width <= 0) return;
    final layout = _Layout(size.width / scale);

    canvas.save();
    canvas.scale(scale);
    _paintBed(canvas, layout.width);
    _paintStation(canvas, layout.leftHouseX, departure: true);
    _paintStation(canvas, layout.rightHouseX, departure: false);
    canvas.restore();
  }

  void _paintBed(Canvas canvas, double width) {
    // Ballast, sleepers, then the rail on top.
    canvas.drawRRect(
      RRect.fromLTRBR(0, 78, width, 82, const Radius.circular(2)),
      Paint()..color = TriplyColors.divider,
    );
    final sleeper = Paint()..color = TriplyColors.outline;
    for (var x = 3.0; x < width; x += 10) {
      canvas.drawRRect(
        RRect.fromLTRBR(x, 74, x + 5, 78.5, const Radius.circular(1)),
        sleeper,
      );
    }
    canvas.drawLine(
      const Offset(0, _groundY + 1),
      Offset(width, _groundY + 1),
      Paint()
        ..color = TriplyColors.skyDeep
        ..strokeWidth = 2,
    );
  }

  void _paintStation(Canvas canvas, double cx, {required bool departure}) {
    final fill = Paint()..color = TriplyColors.surface;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = TriplyColors.divider;

    // House.
    final body = RRect.fromLTRBR(
      cx - _houseWidth / 2,
      40,
      cx + _houseWidth / 2,
      _groundY,
      const Radius.circular(3),
    );
    canvas.drawRRect(body, fill);
    canvas.drawRRect(body, edge);

    // Gable roof with softly rounded corners.
    final roof = Path()
      ..moveTo(cx - 21, 41)
      ..lineTo(cx, 23)
      ..lineTo(cx + 21, 41)
      ..close();
    canvas.drawPath(roof, Paint()..color = TriplyColors.sky);
    canvas.drawPath(
      roof,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = TriplyColors.sky,
    );

    // Door and windows.
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        cx - 4.5,
        56,
        cx + 4.5,
        _groundY,
        topLeft: const Radius.circular(4.5),
        topRight: const Radius.circular(4.5),
      ),
      Paint()..color = departure ? TriplyColors.skyTint : TriplyColors.peach,
    );
    final glass = Paint()..color = TriplyColors.skyTint;
    canvas.drawRRect(
      RRect.fromLTRBR(cx - 13, 47, cx - 7, 53, const Radius.circular(1.5)),
      glass,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(cx + 7, 47, cx + 13, 53, const Radius.circular(1.5)),
      glass,
    );

    // Platform edge.
    canvas.drawRRect(
      RRect.fromLTRBR(
        cx - 25,
        69.5,
        cx + 25,
        _groundY,
        const Radius.circular(1),
      ),
      Paint()..color = TriplyColors.outline,
    );

    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = TriplyColors.skyDeep;
    if (departure) {
      // A small clock in the gable.
      final face = Offset(cx, 35);
      canvas.drawCircle(face, 4.4, fill);
      canvas.drawCircle(face, 4.4, ink..strokeWidth = 1.2);
      canvas.drawLine(face, Offset(cx, 32), ink..strokeWidth = 1);
      canvas.drawLine(face, Offset(cx + 2.2, 36.2), ink);
    } else {
      // A pennant marking the destination.
      canvas.drawLine(Offset(cx, 23), Offset(cx, 9), ink..strokeWidth = 1.4);
      canvas.drawPath(
        Path()
          ..moveTo(cx, 9)
          ..lineTo(cx + 12, 12.5)
          ..lineTo(cx, 16)
          ..close(),
        Paint()..color = TriplyColors.skyDeep,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StationsPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// The train (animated).
// ---------------------------------------------------------------------------

class _TrainPainter extends CustomPainter {
  _TrainPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / _designHeight;
    if (scale <= 0 || size.width <= 0) return;
    final layout = _Layout(size.width / scale);

    final t = animation.value;
    final tail = layout.stopStart + layout.travel * _journey(t);
    final presence = _presence(t);

    canvas.save();
    canvas.scale(scale);
    if (presence < 1) {
      canvas.saveLayer(
        Rect.fromLTWH(0, 0, layout.width, _designHeight),
        Paint()..color = Colors.black.withValues(alpha: presence),
      );
    }
    _paintTrain(canvas, tail, layout.trainLength);
    if (presence < 1) canvas.restore();
    canvas.restore();
  }

  void _paintTrain(Canvas canvas, double tail, double length) {
    final carLength = (length - 2 * _carGap) / (2 + _locoRatio);
    final locoLength = carLength * _locoRatio;
    final coupler = Paint()..color = TriplyColors.navy;

    var x = tail;
    for (var i = 0; i < 3; i++) {
      final isLoco = i == 2;
      final carLen = isLoco ? locoLength : carLength;
      _paintCar(canvas, x, carLen, isLoco: isLoco, travelled: tail);
      if (!isLoco) {
        canvas.drawRRect(
          RRect.fromLTRBR(
            x + carLen - 1,
            61,
            x + carLen + _carGap + 1,
            63,
            const Radius.circular(1),
          ),
          coupler,
        );
      }
      x += carLen + _carGap;
    }
  }

  void _paintCar(
    Canvas canvas,
    double x,
    double length, {
    required bool isLoco,
    required double travelled,
  }) {
    const top = 44.0;
    const bottom = 66.0;
    final rect = Rect.fromLTRB(x, top, x + length, bottom);
    final body = isLoco
        ? RRect.fromRectAndCorners(
            rect,
            topLeft: const Radius.circular(3),
            bottomLeft: const Radius.circular(3),
            topRight: const Radius.elliptical(15, 17),
            bottomRight: const Radius.circular(5),
          )
        : RRect.fromRectAndRadius(rect, const Radius.circular(4));

    // Body with a darker roof cap.
    canvas.drawRRect(body, Paint()..color = TriplyColors.skyDeep);
    canvas.save();
    canvas.clipRRect(body);
    canvas.drawRect(
      Rect.fromLTRB(x, top, x + length, top + 3),
      Paint()..color = TriplyColors.navy,
    );
    canvas.restore();

    // Livery stripe.
    canvas.drawRRect(
      RRect.fromLTRBR(
        x + 3,
        60,
        x + length - (isLoco ? 7 : 3),
        61.8,
        const Radius.circular(0.9),
      ),
      Paint()..color = TriplyColors.peach,
    );

    // Windows.
    final glass = Paint()..color = TriplyColors.skyTint;
    final windowArea = length - 8 - (isLoco ? 18 : 0);
    final windows = math.max(1, (windowArea / 10).floor());
    final pitch = windowArea / windows;
    for (var i = 0; i < windows; i++) {
      final wx = x + 4 + i * pitch + (pitch - 7) / 2;
      canvas.drawRRect(
        RRect.fromLTRBR(wx, 49, wx + 7, 56, const Radius.circular(2)),
        glass,
      );
    }
    if (isLoco) {
      // Windscreen following the curve of the nose, and a headlight.
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          x + length - 17,
          49,
          x + length - 7,
          56.5,
          topLeft: const Radius.circular(2),
          bottomLeft: const Radius.circular(2),
          topRight: const Radius.elliptical(7, 7),
          bottomRight: const Radius.circular(1.5),
        ),
        glass,
      );
      canvas.drawCircle(
        Offset(x + length - 2.4, 62.5),
        1.5,
        Paint()..color = TriplyColors.peach,
      );
    }

    // Underframe and wheels.
    canvas.drawRRect(
      RRect.fromLTRBR(x + 4, 66, x + length - 4, 68, const Radius.circular(1)),
      Paint()..color = TriplyColors.navy,
    );
    _paintWheel(canvas, Offset(x + length * 0.22, 69), travelled);
    _paintWheel(canvas, Offset(x + length * 0.78, 69), travelled);
  }

  void _paintWheel(Canvas canvas, Offset center, double travelled) {
    const radius = 3.0;
    canvas.drawCircle(center, radius, Paint()..color = TriplyColors.navy);
    final angle = travelled / radius;
    canvas.drawLine(
      center,
      center + Offset(math.cos(angle), math.sin(angle)) * (radius * 0.85),
      Paint()
        ..color = TriplyColors.skyTint
        ..strokeWidth = 0.9
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TrainPainter oldDelegate) =>
      oldDelegate.animation != animation;
}
