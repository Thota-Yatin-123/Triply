import 'package:material_ui/material_ui.dart';

import '../../../core/common/triply_train_loader.dart';
import '../../../core/theme/triply_tokens.dart';
import 'train_coach_kind.dart';
import 'train_common_widgets.dart';
import 'train_formation.dart';
import 'train_formatters.dart';
import 'train_formation_strip.dart';

/// "Coach position": the booked coach called out in words, then the whole
/// train drawn engine-first so it can be found at a glance.
class TrainFormationCard extends StatelessWidget {
  const TrainFormationCard({
    required this.formation,
    required this.bookedCode,
    required this.loading,
    required this.error,
    required this.reversal,
    required this.onRetry,
    super.key,
  });

  final TrainFormation formation;

  /// Coach saved on the ticket, already reduced to a code such as "B2".
  final String bookedCode;
  final bool loading;
  final String? error;

  /// The coach-position service says the train reverses on its route.
  final bool reversal;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final String key;
    final Widget body;

    if (!formation.isEmpty) {
      key = 'content';
      body = _content();
    } else if (loading) {
      key = 'loading';
      body = const _FormationLoading();
    } else if (error != null) {
      key = 'error';
      body = TrainStateMessage(
        icon: Icons.train_outlined,
        title: 'Coach positions unavailable',
        message: error,
        error: true,
        onRetry: onRetry,
      );
    } else {
      key = 'empty';
      body = const TrainStateMessage(
        icon: Icons.train_outlined,
        title: 'Coach order not available',
        message:
            'The railway has not shared the coach order for this station yet.',
      );
    }

    return TrainSectionCard(
      title: 'Coach position',
      icon: Icons.view_carousel_rounded,
      trailing: TrainRefreshButton(
        tooltip: 'Refresh coach positions',
        loading: loading && !formation.isEmpty,
        onPressed: onRetry,
      ),
      child: TrainContentSwitcher(stateKey: key, child: body),
    );
  }

  Widget _content() {
    final index = formation.indexOfCode(bookedCode);
    final carriages = formation.carriageCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) ...[
          TrainInlineNotice(
            message: 'Could not refresh. Showing the last coach order.',
            onRetry: onRetry,
          ),
          const SizedBox(height: 12),
        ],
        if (index >= 0)
          _BookedCoachBanner(
            code: formation.units[index].code,
            position: formation.positionAt(index) ?? index + 1,
            total: carriages,
            fromEngine: formation.engineAtFront,
            kindLabel: formation.units[index].kind == CoachKind.other
                ? ''
                : formation.units[index].kind.label,
          )
        else
          _MissingCoachNote(bookedCode: bookedCode),
        const SizedBox(height: 14),
        TrainFormationStrip(formation: formation, bookedIndex: index),
        const SizedBox(height: 10),
        TrainFormationLegend(
          kinds: formation.kindsPresent,
          showBooked: index >= 0,
        ),
        const SizedBox(height: 10),
        Text(
          '$carriages ${carriages == 1 ? 'carriage' : 'carriages'}. '
          'The number above each carriage is its place in the train. '
          'Swipe sideways to see all of it.',
          style: TriplyType.caption,
        ),
        if (reversal) ...[
          const SizedBox(height: 6),
          Text(
            'This train changes direction on its route, so the order shown '
            'applies to your boarding station.',
            style: TriplyType.caption,
          ),
        ],
      ],
    );
  }
}

class _FormationLoading extends StatelessWidget {
  const _FormationLoading();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const ExcludeSemantics(child: TriplyTrainLoader(height: 72)),
        const SizedBox(height: 8),
        Text(
          'Finding your coach…',
          style: TriplyType.caption,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _BookedCoachBanner extends StatelessWidget {
  const _BookedCoachBanner({
    required this.code,
    required this.position,
    required this.total,
    required this.fromEngine,
    required this.kindLabel,
  });

  final String code;
  final int position;
  final int total;
  final bool fromEngine;
  final String kindLabel;

  @override
  Widget build(BuildContext context) {
    final where = fromEngine
        ? '${ordinal(position)} coach from the engine'
        : 'Position $position of $total';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: TriplyColors.skyDeep,
              borderRadius: BorderRadius.circular(14),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  code,
                  style: TriplyType.title.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your coach',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.skyDeep,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  where,
                  style: TriplyType.bodySm.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (kindLabel.isNotEmpty)
                  Text(kindLabel, style: TriplyType.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MissingCoachNote extends StatelessWidget {
  const _MissingCoachNote({required this.bookedCode});

  final String bookedCode;

  @override
  Widget build(BuildContext context) {
    return TrainStateMessage(
      icon: Icons.info_outline_rounded,
      title: bookedCode.isEmpty
          ? 'No coach saved on this ticket'
          : 'Coach $bookedCode is not in this formation',
      message: bookedCode.isEmpty
          ? 'Add your coach to the ticket and it will be highlighted here.'
          : 'The railway’s coach order for this station does not list it.',
    );
  }
}
