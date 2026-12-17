import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';

/// Full-width primary action with a built-in loading state.
///
/// Size, colours and shape come from the theme's `FilledButtonTheme`.
/// For secondary and tertiary actions use the plain `OutlinedButton` and
/// `TextButton` widgets; the theme styles them to match.
class TriplyPrimaryButton extends StatelessWidget {
  const TriplyPrimaryButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Shows a spinner, ignores taps, and keeps the normal (not greyed) look.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: loading
            ? const ButtonStyle(
                backgroundColor: WidgetStatePropertyAll(TriplyColors.sky),
                foregroundColor: WidgetStatePropertyAll(TriplyColors.ink),
              )
            : null,
        child: loading
            ? const SizedBox(
                height: TriplyIconSize.md,
                width: TriplyIconSize.md,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: TriplyColors.ink,
                  semanticsLabel: 'Please wait',
                ),
              )
            : Text(label),
      ),
    );
  }
}
