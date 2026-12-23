import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import 'train_coach_kind.dart';
import 'train_formation.dart';

/// Fixed dimensions of the drawn train. Every unit has the same height so
/// the rail, wheels and couplings line up along one continuous track.
abstract final class TrainMetrics {
  static const double coachWidth = 62;
  static const double engineWidth = 100;
  static const double couplingWidth = 10;
  static const double bodyHeight = 54;
  static const double positionRowHeight = 26;
  static const double wheelRowHeight = 12;
  static const double footerHeight = 22;
  static const double sidePadding = 20;

  static const double totalHeight =
      positionRowHeight + bodyHeight + wheelRowHeight + footerHeight;
}

/// A single carriage. The position number sits above it, the coach code on
/// it. When [booked] it is drawn in the strongest colour with a soft glow.
class TrainCoach extends StatelessWidget {
  const TrainCoach({
    required this.code,
    required this.kind,
    required this.position,
    this.booked = false,
    this.glow,
    super.key,
  });

  final String code;
  final CoachKind kind;

  /// 1-based place in the train, shown above the carriage.
  final int position;
  final bool booked;

  /// Drives the booked coach's glow. `null` draws a calm, still glow.
  final Animation<double>? glow;

  @override
  Widget build(BuildContext context) {
    final style = booked ? TrainPalette.booked : TrainPalette.forKind(kind);

    return Semantics(
      label: 'Coach $code, position $position${booked ? ', your coach' : ''}',
      excludeSemantics: true,
      child: SizedBox(
        width: TrainMetrics.coachWidth,
        child: Column(
          children: [
            SizedBox(
              height: TrainMetrics.positionRowHeight,
              child: Center(
                child: _PositionBadge(label: '$position', booked: booked),
              ),
            ),
            _CoachBody(code: code, style: style, booked: booked, glow: glow),
            const _Wheels(count: 2, width: TrainMetrics.coachWidth),
            SizedBox(
              height: TrainMetrics.footerHeight,
              child: booked
                  ? Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Your coach',
                          style: TriplyType.caption.copyWith(
                            color: TriplyColors.skyDeep,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _PositionBadge extends StatelessWidget {
  const _PositionBadge({required this.label, required this.booked});

  final String label;
  final bool booked;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: TriplyMotion.of(context, TriplyMotion.quick),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: booked ? TriplyColors.skyDeep : const Color(0x00000000),
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
      ),
      child: Text(
        label,
        style: TriplyType.caption.copyWith(
          color: booked ? Colors.white : TriplyColors.inkMuted,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }
}

class _CoachBody extends StatelessWidget {
  const _CoachBody({
    required this.code,
    required this.style,
    required this.booked,
    required this.glow,
  });

  final String code;
  final CoachStyle style;
  final bool booked;
  final Animation<double>? glow;

  Widget _body(double glowValue) {
    return Container(
      width: TrainMetrics.coachWidth,
      height: TrainMetrics.bodyHeight,
      decoration: BoxDecoration(
        color: style.body,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: style.edge, width: booked ? 2 : 1.5),
        boxShadow: booked
            ? [
                BoxShadow(
                  color: TriplyColors.skyDeep.withValues(
                    alpha: 0.20 + 0.25 * glowValue,
                  ),
                  blurRadius: 8 + 10 * glowValue,
                  spreadRadius: 0.5 + 2 * glowValue,
                ),
              ]
            : null,
      ),
      child: Column(
        children: [
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < 3; i++) _Window(color: style.window),
            ],
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                code.isEmpty ? '—' : code,
                maxLines: 1,
                style: TriplyType.label.copyWith(
                  color: style.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final animation = glow;
    if (!booked || animation == null) return _body(0.4);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => _body(animation.value),
    );
  }
}

class _Window extends StatelessWidget {
  const _Window({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 11,
      height: 9,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

class _Wheels extends StatelessWidget {
  const _Wheels({required this.count, required this.width});

  final int count;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: TrainMetrics.wheelRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < count; i++)
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: TriplyColors.navy,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The locomotive. Drawn with a sloped nose; [facing] says which side the
/// nose points to so the engine always looks away from the carriages.
class TrainEngine extends StatelessWidget {
  const TrainEngine({
    required this.facing,
    this.showFrontLabel = true,
    super.key,
  });

  final TrainFacing facing;

  /// Shows a "Front" marker above the engine.
  final bool showFrontLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Engine, front of the train',
      excludeSemantics: true,
      child: SizedBox(
        width: TrainMetrics.engineWidth,
        child: Column(
          children: [
            SizedBox(
              height: TrainMetrics.positionRowHeight,
              child: Center(
                child: showFrontLabel ? _FrontLabel(facing: facing) : null,
              ),
            ),
            CustomPaint(
              size: const Size(
                TrainMetrics.engineWidth,
                TrainMetrics.bodyHeight,
              ),
              painter: _EnginePainter(facing: facing),
            ),
            const _Wheels(count: 3, width: TrainMetrics.engineWidth),
            SizedBox(
              height: TrainMetrics.footerHeight,
              child: Center(
                child: Text(
                  'Engine',
                  style: TriplyType.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FrontLabel extends StatelessWidget {
  const _FrontLabel({required this.facing});

  final TrainFacing facing;

  @override
  Widget build(BuildContext context) {
    final arrow = Icon(
      facing == TrainFacing.left
          ? Icons.arrow_back_rounded
          : Icons.arrow_forward_rounded,
      size: 14,
      color: TriplyColors.skyDeep,
    );
    final text = Text(
      'Front',
      style: TriplyType.caption.copyWith(
        color: TriplyColors.skyDeep,
        fontWeight: FontWeight.w800,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: facing == TrainFacing.left
          ? [arrow, const SizedBox(width: 2), text]
          : [text, const SizedBox(width: 2), arrow],
    );
  }
}

class _EnginePainter extends CustomPainter {
  const _EnginePainter({required this.facing});

  final TrainFacing facing;

  @override
  void paint(Canvas canvas, Size size) {
    if (facing == TrainFacing.right) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final w = size.width;
    final h = size.height;
    const style = TrainPalette.engine;

    // Body with a sloped nose on the left.
    final body = Path()
      ..moveTo(w * 0.34, 0)
      ..lineTo(w - 8, 0)
      ..quadraticBezierTo(w, 0, w, 8)
      ..lineTo(w, h - 8)
      ..quadraticBezierTo(w, h, w - 8, h)
      ..lineTo(8, h)
      ..quadraticBezierTo(0, h, 0, h - 8)
      ..lineTo(0, h * 0.48)
      ..close();

    canvas.drawPath(body, Paint()..color = style.body);

    // Livery stripe, clipped to the body.
    canvas
      ..save()
      ..clipPath(body)
      ..drawRect(
        Rect.fromLTWH(0, h * 0.64, w, h * 0.10),
        Paint()..color = TriplyColors.sky,
      )
      ..restore();

    // Windscreen on the sloped nose.
    final windscreen = Path()
      ..moveTo(w * 0.07, h * 0.44)
      ..lineTo(w * 0.31, h * 0.10)
      ..lineTo(w * 0.48, h * 0.10)
      ..lineTo(w * 0.48, h * 0.44)
      ..close();
    canvas.drawPath(windscreen, Paint()..color = style.window);

    // Roof vents.
    final vent = Paint()
      ..color = const Color(0x55FFFFFF)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final x in [0.62, 0.70, 0.78]) {
      canvas.drawLine(Offset(w * x, h * 0.16), Offset(w * x, h * 0.34), vent);
    }

    // Headlight.
    canvas.drawCircle(
      Offset(w * 0.045, h * 0.57),
      3.2,
      Paint()..color = TriplyColors.peach,
    );

    // Outline last so it sits on top of everything.
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round
        ..color = style.edge,
    );
  }

  @override
  bool shouldRepaint(_EnginePainter oldDelegate) =>
      oldDelegate.facing != facing;
}

class _Coupling extends StatelessWidget {
  const _Coupling();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: TrainMetrics.couplingWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            height:
                TrainMetrics.positionRowHeight + TrainMetrics.bodyHeight * 0.58,
          ),
          Container(
            height: 4,
            decoration: BoxDecoration(
              color: TriplyColors.inkFaint,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}

/// The whole formation as one horizontally scrollable train.
///
/// Renders exactly the units it is given, in order. When a booked coach is
/// present the strip scrolls to it once, then gives it a short glow.
class TrainFormationStrip extends StatefulWidget {
  const TrainFormationStrip({
    required this.formation,
    required this.bookedIndex,
    super.key,
  });

  final TrainFormation formation;

  /// Index of the booked coach in [TrainFormation.units], or -1.
  final int bookedIndex;

  @override
  State<TrainFormationStrip> createState() => _TrainFormationStripState();
}

class _TrainFormationStripState extends State<TrainFormationStrip>
    with SingleTickerProviderStateMixin {
  final ScrollController _scroll = ScrollController();
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reveal(delay: const Duration(milliseconds: 350));
    });
  }

  @override
  void didUpdateWidget(covariant TrainFormationStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookedIndex != widget.bookedIndex ||
        oldWidget.formation.units.length != widget.formation.units.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _reveal(delay: Duration.zero);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _glow.dispose();
    super.dispose();
  }

  double _widthOf(TrainUnit unit) =>
      unit.isEngine ? TrainMetrics.engineWidth : TrainMetrics.coachWidth;

  double _centreOffsetFor(int index) {
    final units = widget.formation.units;
    var x = TrainMetrics.sidePadding;
    for (var i = 0; i < index; i++) {
      x += _widthOf(units[i]) + TrainMetrics.couplingWidth;
    }
    x += _widthOf(units[index]) / 2;
    return x - _scroll.position.viewportDimension / 2;
  }

  /// Slides the booked coach into the middle of the view, then pulses it.
  Future<void> _reveal({required Duration delay}) async {
    final index = widget.bookedIndex;
    if (index < 0 || index >= widget.formation.units.length) return;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (!mounted || !_scroll.hasClients) return;

    final position = _scroll.position;
    final target = _centreOffsetFor(index)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();

    final reduced = TriplyMotion.reduced(context);
    if (reduced) {
      _scroll.jumpTo(target);
      _glow.value = 0.5;
      return;
    }

    await _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeInOutCubic,
    );
    if (!mounted) return;
    unawaited(_pulse());
  }

  Future<void> _pulse() async {
    for (var i = 0; i < 2; i++) {
      if (!mounted) return;
      await _glow.forward();
      if (!mounted) return;
      await _glow.reverse();
    }
    if (mounted) _glow.value = 0.35;
  }

  Widget _unit(int index) {
    final formation = widget.formation;
    final unit = formation.units[index];

    if (unit.isEngine) {
      final facing =
          formation.facing ??
          (index * 2 < formation.units.length
              ? TrainFacing.left
              : TrainFacing.right);
      return TrainEngine(
        facing: facing,
        showFrontLabel: formation.facing != null,
      );
    }

    return TrainCoach(
      code: unit.code,
      kind: unit.kind,
      position: formation.positionAt(index) ?? index + 1,
      booked: index == widget.bookedIndex,
      glow: _glow,
    );
  }

  String get _directionText {
    final formation = widget.formation;
    if (formation.facing != null) return 'Engine end is the front of the train';
    if (formation.engineCount > 1) return 'Engines at both ends';
    return 'Engine position not reported';
  }

  @override
  Widget build(BuildContext context) {
    final units = widget.formation.units;
    final children = <Widget>[];
    for (var i = 0; i < units.length; i++) {
      if (i > 0) children.add(const _Coupling());
      children.add(_unit(i));
    }

    const fadeColor = TriplyColors.surface;
    const fadeClear = Color(0x00FFFFFF);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(_directionText, style: TriplyType.caption)),
            if (widget.bookedIndex >= 0)
              TextButton.icon(
                onPressed: () => _reveal(delay: Duration.zero),
                icon: const Icon(Icons.my_location_rounded, size: 16),
                label: const Text('Find my coach'),
              ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: TrainMetrics.totalHeight,
          child: Stack(
            children: [
              Positioned.fill(
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: TrainMetrics.sidePadding,
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: TrainMetrics.footerHeight,
                        child: Container(
                          height: 2.5,
                          decoration: BoxDecoration(
                            color: TriplyColors.outline,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: children,
                      ),
                    ],
                  ),
                ),
              ),
              const Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 18,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [fadeColor, fadeClear]),
                    ),
                  ),
                ),
              ),
              const Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 18,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [fadeClear, fadeColor]),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Colour key for the carriage kinds that are actually in this train.
class TrainFormationLegend extends StatelessWidget {
  const TrainFormationLegend({
    required this.kinds,
    required this.showBooked,
    super.key,
  });

  final List<CoachKind> kinds;
  final bool showBooked;

  @override
  Widget build(BuildContext context) {
    // Group by label so two kinds that share a label appear once.
    final seen = <String>{};
    final items = <Widget>[];

    if (showBooked) {
      seen.add('Your coach');
      items.add(_item(TrainPalette.booked, 'Your coach'));
    }
    for (final kind in kinds) {
      if (seen.add(kind.label)) {
        items.add(_item(TrainPalette.forKind(kind), kind.label));
      }
    }
    if (items.length < 2) return const SizedBox.shrink();

    return Wrap(spacing: 14, runSpacing: 6, children: items);
  }

  Widget _item(CoachStyle style, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 10,
          decoration: BoxDecoration(
            color: style.body,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: style.edge, width: 1.2),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: TriplyType.caption),
      ],
    );
  }
}
