import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/common/triply_backdrop.dart';
import '../../core/common/triply_logo.dart';
import '../../core/common/triply_train_loader.dart';
import '../../core/theme/triply_tokens.dart';

/// Launch screen shown by `StartupSplashGate` while the app starts.
///
/// It uses the same pastel canvas, sun and clouds as the sign-in screens, so
/// the hand-off to authentication feels like one continuous scene:
///
/// * the Triply mark sits in the exact centre from the very first frame (the
///   native Android launch window shows the same mark in the same place), and
///   its plane flies around the stationary "T";
/// * the wordmark and a miniature railway fade in underneath. The train is an
///   indeterminate indicator: it loops between two stations and does not
///   pretend to report progress.
///
/// The orbit loops, so if the gate ever waits longer than its current timer
/// the screen keeps moving instead of freezing.
class TriplySplashScreen extends StatefulWidget {
  const TriplySplashScreen({super.key});

  @override
  State<TriplySplashScreen> createState() => _TriplySplashScreenState();
}

class _TriplySplashScreenState extends State<TriplySplashScreen>
    with TickerProviderStateMixin {
  /// One lap of the plane. Matches the gate's timer, so the plane has just
  /// landed back on the launcher-icon pose when the splash hands off.
  static const _lap = Duration(milliseconds: 2800);
  static const _intro = Duration(milliseconds: 900);

  /// Logical size of the logo. The native Android launch drawable
  /// (`launch_logo.png`, 128dp) uses the same size and position.
  static const double _logoSize = 128;
  static const double _wordmarkHeight = 41;

  late final AnimationController _orbitController = AnimationController(
    vsync: this,
    duration: _lap,
  );
  late final AnimationController _introController = AnimationController(
    vsync: this,
    duration: _intro,
  );

  late final Animation<double> _orbit = _orbitController.drive(
    CurveTween(curve: Curves.easeInOutSine),
  );
  late final Animation<double> _backdropFade = _introController.drive(
    CurveTween(curve: const Interval(0, 0.6, curve: Curves.easeOut)),
  );
  late final Animation<double> _wordmarkFade = _introController.drive(
    CurveTween(curve: const Interval(0.15, 0.65, curve: Curves.easeOutCubic)),
  );
  late final Animation<Offset> _wordmarkSlide = _introController.drive(
    Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).chain(
      CurveTween(curve: const Interval(0.15, 0.65, curve: Curves.easeOutCubic)),
    ),
  );
  late final Animation<double> _trainFade = _introController.drive(
    CurveTween(curve: const Interval(0.4, 1, curve: Curves.easeOut)),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (TriplyMotion.reduced(context)) {
      // "Remove animations": show the finished scene with the plane at rest.
      _introController.value = 1;
    } else {
      _introController.forward();
      _orbitController.repeat();
    }
  }

  @override
  void dispose() {
    _orbitController.dispose();
    _introController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Triply, loading',
      child: Scaffold(
        backgroundColor: TriplyColors.canvas,
        body: ExcludeSemantics(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Sun and clouds fade in over the identical canvas colour, so
              // the first frame matches the native launch window exactly.
              FadeTransition(
                opacity: _backdropFade,
                child: const TriplyBackdrop(
                  showPlane: false,
                  child: SizedBox.expand(),
                ),
              ),
              LayoutBuilder(builder: _buildContent),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, BoxConstraints constraints) {
    final width = constraints.maxWidth;
    final height = constraints.maxHeight;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    // Phones keep the exact native-handoff size; short (landscape) screens
    // shrink the mark so the wordmark and railway still fit.
    final logoSize = height < 520
        ? math.max(72.0, math.min(_logoSize, height * 0.26))
        : _logoSize;
    final wordmarkTop = height / 2 + logoSize * 0.44;
    final trainBottom = bottomInset + 40;
    final trainSpace = height - trainBottom - (wordmarkTop + _wordmarkHeight);
    final trainHeight = math.min(96.0, trainSpace);
    final showTrain = trainHeight >= 56 && width >= 240;

    return Stack(
      children: [
        Center(
          child: RepaintBoundary(
            child: TriplyLogoMark(size: logoSize, orbit: _orbit),
          ),
        ),
        Positioned(
          top: wordmarkTop,
          left: 0,
          right: 0,
          child: Center(
            child: FadeTransition(
              opacity: _wordmarkFade,
              child: SlideTransition(
                position: _wordmarkSlide,
                child: TriplyWordmark(fontSize: logoSize * 0.27),
              ),
            ),
          ),
        ),
        if (showTrain)
          Positioned(
            left: 0,
            right: 0,
            bottom: trainBottom,
            height: trainHeight,
            child: FadeTransition(
              opacity: _trainFade,
              child: TriplyTrainLoader(height: trainHeight),
            ),
          ),
      ],
    );
  }
}
