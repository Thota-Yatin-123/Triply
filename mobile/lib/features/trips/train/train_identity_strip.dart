import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';

/// Which train this is. Shown directly under the "My journey" card.
///
/// The train's own end-to-end route appears here only when it differs from
/// the passenger's trip, as a quiet secondary line labelled "Train route",
/// so it can never be mistaken for a second journey.
class TrainIdentityStrip extends StatelessWidget {
  const TrainIdentityStrip({
    required this.trainNumber,
    required this.trainName,
    this.routeFrom = '',
    this.routeTo = '',
    super.key,
  });

  final String trainNumber;
  final String trainName;

  /// Where the train starts and ends. Leave empty to hide the route line.
  final String routeFrom;
  final String routeTo;

  @override
  Widget build(BuildContext context) {
    final title = trainName.isEmpty
        ? 'Train $trainNumber'
        : '$trainNumber · $trainName';
    final showRoute = routeFrom.isNotEmpty && routeTo.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: TriplyColors.surface,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.train_rounded,
              size: 20,
              color: TriplyColors.skyDeep,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TriplyType.bodySm.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (showRoute)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Train route · $routeFrom to $routeTo',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TriplyType.caption,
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
