import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';

/// Full-screen Triply background for auth screens: pastel canvas, a warm
/// sun, and a quiet sky scene (one plane crossing about once a minute and a
/// slowly drifting cloud).
///
/// * Uses a single built-in [AnimationController]; no packages.
/// * Sits behind [child], ignores touches, and is hidden from screen readers.
/// * When the OS "reduce motion" setting is on, nothing moves: the scene is
///   drawn once with the plane parked mid-sky.
/// * [showPlane] hides the crossing plane for screens that already have a
///   plane of their own, such as the startup splash.
class TriplyBackdrop extends StatefulWidget {
  const TriplyBackdrop({required this.child, this.showPlane = true, super.key});

  final Widget child;

  /// Whether the small plane crosses the sky. Clouds and the sun are always
  /// drawn.
  final bool showPlane;

  @override
  State<TriplyBackdrop> createState() => _TriplyBackdropState();
}

class _TriplyBackdropState extends State<TriplyBackdrop>
    with SingleTickerProviderStateMixin {
  /// One full loop. The plane flies during [_flightStart]..[_flightEnd] of
  /// it (~18 s) and is off-screen the rest of the time; the cloud makes one
  /// slow pass per loop.
  static const _loop = Duration(seconds: 60);
  static const _restingValue = 0.19; // plane mid-sky when motion is reduced

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _loop,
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
        ..value = _restingValue;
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
    final width = MediaQuery.sizeOf(context).width;
    final topInset = MediaQuery.paddingOf(context).top;

    return ColoredBox(
      color: TriplyColors.canvas,
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) => _Sky(
                        progress: _controller.value,
                        width: width,
                        topInset: topInset,
                        showPlane: widget.showPlane,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

const _flightStart = 0.04;
const _flightEnd = 0.34;
const _planeSize = 30.0;
const _planeLift = 18.0; // gentle climb in px over the crossing

class _Sky extends StatelessWidget {
  const _Sky({
    required this.progress,
    required this.width,
    required this.topInset,
    required this.showPlane,
  });

  final double progress;
  final double width;
  final double topInset;
  final bool showPlane;

  @override
  Widget build(BuildContext context) {
    const driftingCloudWidth = 150.0;
    final driftX =
        -driftingCloudWidth + (width + driftingCloudWidth) * progress;

    return Stack(
      children: [
        // Warm accent, top-right, partly off-screen.
        const Positioned(
          top: -56,
          right: -48,
          child: _Disc(diameter: 176, color: TriplyColors.peach),
        ),
        // Static cloud, lower left.
        Positioned(
          left: -36,
          top: topInset + 360,
          child: const _Cloud(width: 130),
        ),
        // Drifting cloud.
        Positioned(
          left: driftX,
          top: topInset + 150,
          child: const _Cloud(width: driftingCloudWidth),
        ),
        if (showPlane) ..._plane(),
      ],
    );
  }

  List<Widget> _plane() {
    final p = (progress - _flightStart) / (_flightEnd - _flightStart);
    if (p < 0 || p > 1) return const [];

    final eased = Curves.easeInOutSine.transform(p);
    final travel = width + 2 * _planeSize;
    final x = -_planeSize + travel * eased;
    final y = topInset + 72 - _planeLift * math.sin(math.pi * eased);

    // Tilt slightly along the flight path (the icon points up, so +90°).
    final slope = -_planeLift * math.pi * math.cos(math.pi * eased);
    final angle = math.pi / 2 + math.atan2(slope, travel);

    return [
      Positioned(
        left: x,
        top: y,
        child: Transform.rotate(
          angle: angle,
          child: const Icon(
            Icons.flight_rounded,
            size: _planeSize,
            color: TriplyColors.plane,
          ),
        ),
      ),
    ];
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.diameter, required this.color});

  final double diameter;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _Cloud extends StatelessWidget {
  const _Cloud({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: width * 0.5,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: width * 0.26,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: TriplyColors.cloud,
                borderRadius: BorderRadius.circular(width),
              ),
            ),
          ),
          Positioned(
            left: width * 0.16,
            bottom: width * 0.10,
            child: _Disc(diameter: width * 0.30, color: TriplyColors.cloud),
          ),
          Positioned(
            left: width * 0.36,
            bottom: width * 0.10,
            child: _Disc(diameter: width * 0.40, color: TriplyColors.cloud),
          ),
        ],
      ),
    );
  }
}
