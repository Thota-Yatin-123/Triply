import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import 'train_common_widgets.dart';
import 'train_formatters.dart';
import 'train_journey_data.dart';

class _LiveTone {
  const _LiveTone(this.colors, this.icon, this.headline);

  final TriplyNoticeColors colors;
  final IconData icon;
  final String headline;
}

_LiveTone _toneFor(TrainJourneyData data) {
  final status = data.rawStatus;
  final delay = data.trainDelay;

  if (status.contains('cancel')) {
    return const _LiveTone(
      TriplyNoticePalette.error,
      Icons.cancel_rounded,
      'Cancelled',
    );
  }
  if (delay != null && delay > 0) {
    return _LiveTone(
      delay >= 60 ? TriplyNoticePalette.error : TriplyNoticePalette.warning,
      Icons.schedule_rounded,
      'Running ${formatDelay(delay)}',
    );
  }
  if (status == 'running') {
    return const _LiveTone(
      TriplyNoticePalette.success,
      Icons.check_circle_rounded,
      'Running on time',
    );
  }
  if (status.isEmpty) {
    return const _LiveTone(
      TriplyNoticePalette.info,
      Icons.train_rounded,
      'Status unavailable',
    );
  }
  return _LiveTone(
    TriplyNoticePalette.info,
    Icons.train_rounded,
    humanizeWords(status),
  );
}

/// Whether the train is on time, where it is now and what comes next, plus
/// how far it is from the passenger's boarding station.
class TrainLiveCard extends StatelessWidget {
  const TrainLiveCard({
    required this.data,
    required this.loading,
    required this.error,
    required this.onRefresh,
    super.key,
  });

  final TrainJourneyData data;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final String key;
    final Widget body;

    if (data.hasLive) {
      key = 'content';
      body = _LiveContent(data: data, error: error, onRetry: onRefresh);
    } else if (loading) {
      key = 'loading';
      body = const TrainSkeleton(rows: [0.9, 0.6, 1.0]);
    } else {
      key = 'error';
      body = TrainStateMessage(
        icon: Icons.cloud_off_rounded,
        title: 'Live status unavailable',
        message:
            error ?? 'We could not get this train’s live position right now.',
        error: true,
        onRetry: onRefresh,
      );
    }

    return TrainSectionCard(
      title: 'Live status',
      icon: Icons.sensors_rounded,
      trailing: data.hasLive
          ? TrainRefreshButton(
              tooltip: 'Refresh live status',
              loading: loading,
              onPressed: onRefresh,
            )
          : null,
      child: TrainContentSwitcher(stateKey: key, child: body),
    );
  }
}

class _LiveContent extends StatelessWidget {
  const _LiveContent({
    required this.data,
    required this.error,
    required this.onRetry,
  });

  final TrainJourneyData data;
  final String? error;
  final VoidCallback onRetry;

  String? _proximity() {
    final away = data.stopsToBoarding;
    if (away == null) return null;
    if (away > 1) return 'Your boarding station is $away stops ahead.';
    if (away == 1) return 'Your boarding station is the next stop.';
    if (away == 0) return 'The train is at your boarding station.';
    return 'The train has already passed your boarding station.';
  }

  String _stopCaption(TrainStop stop) {
    final expected = formatClockTime(stop.expectedTime);
    if (expected.isNotEmpty) return 'Expected $expected';
    final scheduled = formatClockTime(stop.scheduledTime);
    return scheduled.isEmpty ? '' : 'Scheduled $scheduled';
  }

  @override
  Widget build(BuildContext context) {
    final tone = _toneFor(data);
    final current = data.currentStop;
    final next = data.nextStop;
    final proximity = _proximity();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) ...[
          TrainInlineNotice(
            message: 'Could not refresh. Showing the last update.',
            onRetry: onRetry,
          ),
          const SizedBox(height: 12),
        ],
        AnimatedContainer(
          duration: TriplyMotion.of(context),
          curve: TriplyMotion.curve,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tone.colors.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tone.colors.border),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: TriplyMotion.of(context),
                curve: TriplyMotion.curve,
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tone.colors.iconBackground,
                  shape: BoxShape.circle,
                ),
                child: Icon(tone.icon, color: tone.colors.icon, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSwitcher(
                      duration: TriplyMotion.of(context, TriplyMotion.quick),
                      child: Text(
                        tone.headline,
                        key: ValueKey<String>(tone.headline),
                        style: TriplyType.title.copyWith(
                          color: tone.colors.text,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatUpdatedAt(data.lastUpdated),
                      style: TriplyType.caption.copyWith(
                        color: tone.colors.text.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: TrainInfoTile(
                  label: 'Last seen at',
                  value: current?.name ?? 'Not available yet',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TrainInfoTile(
                  label: 'Next stop',
                  value: next?.name ?? 'Not available yet',
                  caption: next == null ? null : _stopCaption(next),
                ),
              ),
            ],
          ),
        ),
        if (proximity != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.place_outlined,
                size: 18,
                color: TriplyColors.skyDeep,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  proximity,
                  style: TriplyType.bodySm.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
