import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';

/// Triply logo mark and wordmark, used at the top of auth screens.
class TriplyBrandHeader extends StatelessWidget {
  const TriplyBrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      label: 'Triply',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: TriplyColors.sky,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.explore_rounded,
                size: TriplyIconSize.lg,
                color: TriplyColors.ink,
              ),
            ),
            const SizedBox(height: TriplySpacing.sm),
            Text('Triply', style: Theme.of(context).textTheme.displaySmall),
          ],
        ),
      ),
    );
  }
}
