import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import 'train_common_widgets.dart';
import 'train_formatters.dart';
import 'train_journey_data.dart';

/// Where the train goes next. Collapsed it shows the next few stops from the
/// train's current position; expanded it lists the whole route with stops
/// already passed dimmed.
class TrainStopsCard extends StatefulWidget {
  const TrainStopsCard({
    required this.data,
    required this.loading,
    required this.error,
    required this.destinationCode,
    required this.onRetry,
    super.key,
  });

  final TrainJourneyData data;
  final bool loading;
  final String? error;
  final String destinationCode;
  final VoidCallback onRetry;

  @override
  State<TrainStopsCard> createState() => _TrainStopsCardState();
}

class _TrainStopsCardState extends State<TrainStopsCard> {
  static const _collapsedCount = 4;
  bool _expanded = false;

  TrainJourneyData get _data => widget.data;

  /// Index range shown when collapsed: from the train's position (or the
  /// boarding station, or the start) for the next few stops.
  int get _collapsedStart {
    if (_data.currentIndex >= 0) return _data.currentIndex;
    if (_data.boardingIndex >= 0) return _data.boardingIndex;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final stops = _data.stops;
    final String key;
    final Widget body;

    if (stops.isEmpty) {
      if (widget.loading) {
        key = 'loading';
        body = const TrainSkeleton(rows: [1.0, 0.8, 0.9, 0.7]);
      } else if (widget.error != null) {
        key = 'error';
        body = TrainStateMessage(
          icon: Icons.route_outlined,
          title: 'Stops unavailable',
          message: widget.error,
          error: true,
          onRetry: widget.onRetry,
        );
      } else {
        key = 'empty';
        body = const TrainStateMessage(
          icon: Icons.route_outlined,
          title: 'No stop details yet',
          message: 'The route for this train is not available right now.',
        );
      }
    } else {
      key = 'content';
      body = _list(stops);
    }

    final live = _data.currentIndex >= 0 && !_expanded;
    return TrainSectionCard(
      title: live ? 'Upcoming stops' : 'Stops',
      icon: Icons.route_rounded,
      child: TrainContentSwitcher(stateKey: key, child: body),
    );
  }

  Widget _list(List<TrainStop> stops) {
    final start = _collapsedStart;
    final end = (start + _collapsedCount).clamp(0, stops.length).toInt();
    final firstIndex = _expanded ? 0 : start;
    final lastIndex = _expanded ? stops.length : end;
    final canExpand = stops.length > (lastIndex - firstIndex) || _expanded;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.error != null && _data.schedule == null) ...[
          TrainInlineNotice(
            message: 'Planned times are missing. Showing live times only.',
            onRetry: widget.onRetry,
          ),
          const SizedBox(height: 12),
        ],
        for (var i = firstIndex; i < lastIndex; i++)
          _StopRow(
            stop: stops[i],
            passed: _data.isPassed(i),
            current: i == _data.currentIndex,
            boarding: i == _data.boardingIndex,
            destination: _isDestination(stops[i]),
            isLast: i == lastIndex - 1,
          ),
        if (canExpand)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: AnimatedRotation(
                turns: _expanded ? 0.5 : 0,
                duration: TriplyMotion.of(context, TriplyMotion.quick),
                child: const Icon(Icons.expand_more_rounded, size: 20),
              ),
              label: Text(
                _expanded ? 'Show fewer' : 'View all ${stops.length} stops',
              ),
            ),
          ),
      ],
    );
  }

  bool _isDestination(TrainStop stop) {
    final code = widget.destinationCode.trim().toUpperCase();
    if (code.isNotEmpty) return stop.code.toUpperCase() == code;
    return false;
  }
}

class _StopRow extends StatelessWidget {
  const _StopRow({
    required this.stop,
    required this.passed,
    required this.current,
    required this.boarding,
    required this.destination,
    required this.isLast,
  });

  final TrainStop stop;
  final bool passed;
  final bool current;
  final bool boarding;
  final bool destination;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final scheduled = formatClockTime(stop.scheduledTime);
    final expected = formatClockTime(stop.expectedTime);
    final mainTime = scheduled.isNotEmpty ? scheduled : expected;
    final showExpected =
        !passed &&
        scheduled.isNotEmpty &&
        expected.isNotEmpty &&
        expected != scheduled;
    final isLate = (stop.delayMinutes ?? 0) > 0;

    final nameColor = passed ? TriplyColors.inkMuted : TriplyColors.ink;
    final tags = <Widget>[
      if (current) const TrainTag('Train is here'),
      if (boarding) const TrainTag('Your boarding'),
      if (destination) const TrainTag('Your destination'),
    ];

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                const SizedBox(height: 3),
                _Dot(passed: passed, current: current, boarding: boarding),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: passed
                          ? TriplyColors.inkFaint
                          : TriplyColors.divider,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stop.name,
                    style: TriplyType.bodySm.copyWith(
                      color: nameColor,
                      fontWeight: passed ? FontWeight.w500 : FontWeight.w700,
                    ),
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 4, children: tags),
                  ],
                  if (stop.platform.isNotEmpty && !passed)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'Platform ${stop.platform}',
                        style: TriplyType.caption,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: EdgeInsets.only(bottom: isLast ? 4 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  mainTime.isEmpty ? '—' : mainTime,
                  style: TriplyType.bodySm.copyWith(
                    color: nameColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (showExpected)
                  Text(
                    'Expected $expected',
                    style: TriplyType.caption.copyWith(
                      color: isLate
                          ? TriplyNoticePalette.warning.text
                          : TriplyColors.inkMuted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.passed,
    required this.current,
    required this.boarding,
  });

  final bool passed;
  final bool current;
  final bool boarding;

  @override
  Widget build(BuildContext context) {
    final Widget dot;
    if (current) {
      dot = Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: TriplyColors.skyDeep,
          shape: BoxShape.circle,
          border: Border.all(color: TriplyColors.skyTint, width: 4),
        ),
      );
    } else if (boarding) {
      dot = Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: TriplyColors.sky,
          shape: BoxShape.circle,
          border: Border.all(color: TriplyColors.skyDeep, width: 2),
        ),
      );
    } else if (passed) {
      dot = Container(
        width: 10,
        height: 10,
        decoration: const BoxDecoration(
          color: TriplyColors.inkFaint,
          shape: BoxShape.circle,
        ),
      );
    } else {
      dot = Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: TriplyColors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: TriplyColors.outline, width: 2),
        ),
      );
    }
    return SizedBox(width: 18, height: 18, child: Center(child: dot));
  }
}
