import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import 'train_common_widgets.dart';
import 'train_formatters.dart';
import 'train_journey_data.dart';

/// Everything about getting on: the station, when the train is due there,
/// and the platform, grouped as three tiles.
class TrainBoardingCard extends StatelessWidget {
  const TrainBoardingCard({
    required this.data,
    required this.hasStation,
    required this.fallbackName,
    required this.fallbackPlatform,
    required this.loading,
    required this.error,
    required this.onRetry,
    super.key,
  });

  final TrainJourneyData data;

  /// False when the ticket has no boarding station at all.
  final bool hasStation;

  /// Station name to show if the train services do not supply one.
  final String fallbackName;

  /// Platform from the coach-position service, used only when the live
  /// status and schedule have none.
  final String fallbackPlatform;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final String key;
    final Widget body;

    if (!hasStation) {
      key = 'no-station';
      body = const TrainStateMessage(
        icon: Icons.location_off_outlined,
        title: 'No boarding station saved',
        message:
            'This ticket has no boarding station, so platform and timing '
            'details cannot be shown.',
      );
    } else if (!data.hasLive && !data.hasSchedule) {
      if (loading) {
        key = 'loading';
        body = const TrainSkeleton(rows: [0.55, 1.0, 0.8]);
      } else {
        key = 'error';
        body = TrainStateMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Boarding details unavailable',
          message:
              error ?? 'We could not get timings for your boarding station.',
          error: true,
          onRetry: onRetry,
        );
      }
    } else {
      key = 'content';
      body = _BoardingContent(
        data: data,
        fallbackName: fallbackName,
        fallbackPlatform: fallbackPlatform,
      );
    }

    return TrainSectionCard(
      title: 'Departure',
      icon: Icons.train_rounded,
      child: TrainContentSwitcher(stateKey: key, child: body),
    );
  }
}

class _BoardingContent extends StatelessWidget {
  const _BoardingContent({
    required this.data,
    required this.fallbackName,
    required this.fallbackPlatform,
  });

  final TrainJourneyData data;
  final String fallbackName;
  final String fallbackPlatform;

  @override
  Widget build(BuildContext context) {
    final stop = data.boardingStop;
    final name = (stop != null && stop.name.isNotEmpty)
        ? stop.name
        : fallbackName;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: TriplyType.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (data.passedBoarding) ...[
              const SizedBox(width: 8),
              const TrainTag('Train has left'),
            ],
          ],
        ),
        const SizedBox(height: 14),
        if (stop == null)
          Text(
            'Timings for this station are not available yet.',
            style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
          )
        else
          _tiles(stop),
        const SizedBox(height: 12),
        Text(
          'Platforms can change. Always confirm at the station.',
          style: TriplyType.caption,
        ),
      ],
    );
  }

  Widget _tiles(TrainStop stop) {
    final scheduled = formatClockTime(stop.scheduledTime);
    final expected = formatClockTime(stop.expectedTime);
    final platform = stop.platform.isNotEmpty
        ? stop.platform
        : fallbackPlatform;

    final delay = stop.delayMinutes;
    final delayColor = delay == null
        ? null
        : delay > 0
        ? TriplyNoticePalette.warning.text
        : TriplyNoticePalette.success.text;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: TrainInfoTile(
              label: stop.scheduledIsDeparture
                  ? 'Scheduled departure'
                  : 'Scheduled arrival',
              value: scheduled.isEmpty ? '—' : scheduled,
              caption: scheduled.isEmpty ? null : 'Timetable',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TrainInfoTile(
              label: data.passedBoarding ? 'Left at' : 'Expected',
              value: expected.isEmpty ? '—' : expected,
              caption: delay == null ? null : formatDelay(delay),
              captionColor: delayColor,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TrainInfoTile(
              label: 'Platform',
              value: platform.isEmpty ? '—' : platform,
              caption: platform.isEmpty ? 'Not announced yet' : null,
              emphasize: true,
            ),
          ),
        ],
      ),
    );
  }
}
