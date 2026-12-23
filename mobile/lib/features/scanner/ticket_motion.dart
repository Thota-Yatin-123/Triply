/// Small, shared motion for the scanner. Presentation only: nothing here
/// delays or triggers any work.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';

/// How far content travels while fading in.
const double _kRise = 8;

/// Fades content in with a small upward movement, once, when it first appears.
/// [order] staggers neighbours.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({required this.child, this.order = 0, super.key});

  final Widget child;
  final int order;

  static const int _stepMs = 40;

  @override
  Widget build(BuildContext context) {
    final delayMs = order * _stepMs;
    final totalMs = TriplyMotion.standard.inMilliseconds + delayMs;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: TriplyMotion.of(context, Duration(milliseconds: totalMs)),
      curve: Interval(delayMs / totalMs, 1, curve: TriplyMotion.curve),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, _kRise * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// `AnimatedSwitcher.transitionBuilder` with a fade and a small rise. The
/// outgoing child stops taking taps as soon as it starts to leave.
Widget fadeRiseTransition(Widget child, Animation<double> animation) {
  return AnimatedBuilder(
    animation: animation,
    builder: (context, child) => IgnorePointer(
      ignoring: animation.status == AnimationStatus.reverse,
      child: Transform.translate(
        offset: Offset(0, _kRise * (1 - animation.value)),
        child: child,
      ),
    ),
    child: FadeTransition(opacity: animation, child: child),
  );
}

/// Like [fadeRiseTransition], but for buttons that replace each other in the
/// same spot: neither takes taps until the change is over, so a double tap on
/// one can't press the other.
Widget guardedFadeTransition(Widget child, Animation<double> animation) {
  return AnimatedBuilder(
    animation: animation,
    builder: (context, child) => IgnorePointer(
      ignoring: animation.status != AnimationStatus.completed,
      child: child,
    ),
    child: FadeTransition(opacity: animation, child: child),
  );
}

/// Shrinks its child very slightly while a finger is on it. It only listens,
/// so the child's own taps, ripples and tooltips work as usual.
class PressScale extends StatefulWidget {
  const PressScale({required this.child, this.enabled = true, super.key});

  final Widget child;
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  Offset? _downAt;

  /// A finger that moves this far is scrolling, not pressing.
  static const double _slop = 18;

  void _release() {
    if (_downAt != null) setState(() => _downAt = null);
  }

  @override
  Widget build(BuildContext context) {
    final pressed =
        widget.enabled && _downAt != null && !TriplyMotion.reduced(context);

    return Listener(
      onPointerDown: (event) => setState(() => _downAt = event.position),
      onPointerMove: (event) {
        final start = _downAt;
        if (start != null && (event.position - start).distance > _slop) {
          _release();
        }
      },
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: AnimatedScale(
        scale: pressed ? 0.97 : 1,
        duration: const Duration(milliseconds: 100),
        curve: TriplyMotion.curve,
        child: widget.child,
      ),
    );
  }
}

/// Briefly confirms a save on top of whatever screen comes next. It never
/// blocks touches or holds up navigation.
void showSavedConfirmation(BuildContext context) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _SavedConfirmation(
      onDone: () {
        entry.remove();
        entry.dispose();
      },
    ),
  );
  overlay.insert(entry);
}

class _SavedConfirmation extends StatefulWidget {
  const _SavedConfirmation({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_SavedConfirmation> createState() => _SavedConfirmationState();
}

class _SavedConfirmationState extends State<_SavedConfirmation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const palette = TriplyNoticePalette.success;
    final reduced = TriplyMotion.reduced(context);

    return IgnorePointer(
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            if (reduced) return child!;
            final t = _controller.value;
            // In over the first 15%, out over the last 20%.
            final opacity = t < 0.15
                ? t / 0.15
                : t > 0.8
                ? (1 - t) / 0.2
                : 1.0;
            final grow = Curves.easeOutCubic.transform(
              (t / 0.25).clamp(0.0, 1.0),
            );
            return Opacity(
              opacity: opacity.clamp(0.0, 1.0),
              child: Transform.scale(scale: 0.92 + 0.08 * grow, child: child),
            );
          },
          child: Material(
            color: palette.background,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: TriplyRadii.controlRadius,
              side: BorderSide(color: palette.border),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: TriplySpacing.lg,
                vertical: TriplySpacing.md,
              ),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_rounded, color: palette.icon),
                    const SizedBox(width: TriplySpacing.sm),
                    Flexible(
                      child: Text(
                        'Saved to My Trips',
                        style: TriplyType.label.copyWith(color: palette.text),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
