import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';
import 'triply_logo.dart';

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
            const TriplyLogoBadge(size: 64),
            const SizedBox(height: TriplySpacing.sm),
            Text('Triply', style: Theme.of(context).textTheme.displaySmall),
          ],
        ),
      ),
    );
  }
}
