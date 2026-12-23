import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import 'train_common_widgets.dart';
import 'train_formatters.dart';
import 'train_journey_data.dart';

class TrainArrivalCard extends StatelessWidget {
  const TrainArrivalCard({
    required this.data,
    required this.fallbackName,
    required this.loading,
    required this.error,
    required this.onRetry,
    super.key,
  });

  final TrainJourneyData data;
  final String fallbackName;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final stop = data.destinationStop;

    return TrainSectionCard(
      title: 'Arrival',
      icon: Icons.flag_rounded,
      child: stop == null
          ? loading
                ? const TrainSkeleton(rows: [0.7, 1.0])
                : TrainStateMessage(
                    icon: Icons.location_off_outlined,
                    title: 'Arrival details unavailable',
                    message:
                        error ??
                        'We could not get timings for your destination.',
                    error: true,
                    onRetry: onRetry,
                  )
          : _ArrivalContent(stop: stop, fallbackName: fallbackName),
    );
  }
}

class _ArrivalContent extends StatelessWidget {
  const _ArrivalContent({required this.stop, required this.fallbackName});

  final TrainStop stop;
  final String fallbackName;

  @override
  Widget build(BuildContext context) {
    final name = stop.name.isNotEmpty ? stop.name : fallbackName;
    final scheduled = formatClockTime(stop.scheduledArrival);
    final expected = formatClockTime(stop.expectedArrival);
    final delay = stop.arrivalDelayMinutes;
    final delayColor = delay == null
        ? null
        : delay > 0
        ? TriplyNoticePalette.warning.text
        : TriplyNoticePalette.success.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          name,
          style: TriplyType.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: TrainInfoTile(
                  label: 'Scheduled arrival',
                  value: scheduled.isEmpty ? '—' : scheduled,
                  caption: 'Timetable',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TrainInfoTile(
                  label: 'Expected arrival',
                  value: expected.isEmpty ? '—' : expected,
                  caption: delay == null
                      ? 'Live estimate unavailable'
                      : formatDelay(delay),
                  captionColor: delayColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
