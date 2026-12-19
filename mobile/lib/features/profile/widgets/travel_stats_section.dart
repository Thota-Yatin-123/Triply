import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import '../travel_stats.dart';
import 'profile_common.dart';

class TravelStatsSection extends StatelessWidget {
  const TravelStatsSection({
    super.key,
    required this.stats,
    required this.isLoading,
    this.errorMessage,
    this.onRetry,
  });

  final TravelStats stats;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ProfileSectionTitle(
            title: 'Travel stats',
            icon: Icons.explore_outlined,
          ),
          const SizedBox(height: TriplySpacing.md),
          AnimatedSwitcher(
            duration: TriplyMotion.of(context, TriplyMotion.quick),
            child: _body(),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (isLoading) {
      return const _StatsSkeleton(key: ValueKey('loading'));
    }

    if (errorMessage != null) {
      return Column(
        key: const ValueKey('error'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProfileNoticeBox(message: ProfileMessage.error(errorMessage!)),
          if (onRetry != null)
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
        ],
      );
    }

    if (stats.isEmpty) {
      return const _EmptyStats(key: ValueKey('empty'));
    }

    return Column(
      key: const ValueKey('data'),
      children: [
        _TotalTile(total: stats.total),
        const SizedBox(height: TriplySpacing.sm),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: Icons.flight_rounded,
                value: stats.flights,
                label: 'Flights',
                background: TriplyColors.skyTint,
                foreground: TriplyColors.skyDeep,
              ),
            ),
            const SizedBox(width: TriplySpacing.sm),
            Expanded(
              child: _StatTile(
                icon: Icons.train_rounded,
                value: stats.trains,
                label: 'Trains',
                background: TriplyColors.peach.withValues(alpha: 0.6),
                foreground: TriplyNoticePalette.warning.icon,
              ),
            ),
            const SizedBox(width: TriplySpacing.sm),
            Expanded(
              child: _StatTile(
                icon: Icons.directions_bus_rounded,
                value: stats.buses,
                label: 'Buses',
                background: TriplyNoticePalette.success.background,
                foreground: TriplyNoticePalette.success.icon,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CountText extends StatelessWidget {
  const _CountText({required this.value, required this.style});

  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: TriplyMotion.of(context, const Duration(milliseconds: 600)),
      curve: TriplyMotion.curve,
      builder: (context, v, _) => Text('$v', style: style),
    );
  }
}

class _TotalTile extends StatelessWidget {
  const _TotalTile({required this.total});

  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$total total trips',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(TriplySpacing.md),
        decoration: BoxDecoration(
          borderRadius: TriplyRadii.controlRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              TriplyColors.skyTint,
              TriplyColors.sky.withValues(alpha: 0.55),
            ],
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: TriplyColors.surface,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.luggage_outlined,
                size: TriplyIconSize.lg - 2,
                color: TriplyColors.skyDeep,
              ),
            ),
            const SizedBox(width: TriplySpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CountText(value: total, style: TriplyType.display),
                  Text(
                    'Total trips',
                    style: TriplyType.bodySm.copyWith(
                      color: TriplyColors.inkMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final int value;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$value ${label.toLowerCase()}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: TriplyRadii.controlRadius,
        ),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: TriplyColors.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: TriplyIconSize.sm + 2, color: foreground),
            ),
            const SizedBox(height: TriplySpacing.xs),
            _CountText(
              value: value,
              style: TriplyType.title.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: TriplyType.caption),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyStats extends StatelessWidget {
  const _EmptyStats({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: TriplyColors.canvas,
        borderRadius: TriplyRadii.controlRadius,
      ),
      child: Column(
        children: [
          const ProfileIconBadge(icon: Icons.luggage_outlined, size: 52),
          const SizedBox(height: TriplySpacing.sm),
          Text('No journeys yet', style: TriplyType.label),
          const SizedBox(height: 2),
          Text(
            'Scan a ticket to add your first trip and your stats will appear here.',
            textAlign: TextAlign.center,
            style: TriplyType.caption,
          ),
        ],
      ),
    );
  }
}

class _StatsSkeleton extends StatelessWidget {
  const _StatsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading travel stats',
      child: const Column(
        children: [
          ProfileSkeleton(height: 84),
          SizedBox(height: TriplySpacing.sm),
          Row(
            children: [
              Expanded(child: ProfileSkeleton(height: 100)),
              SizedBox(width: TriplySpacing.sm),
              Expanded(child: ProfileSkeleton(height: 100)),
              SizedBox(width: TriplySpacing.sm),
              Expanded(child: ProfileSkeleton(height: 100)),
            ],
          ),
        ],
      ),
    );
  }
}
