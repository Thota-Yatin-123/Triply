import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';

/// Explicit, two-step confirmation for permanent account deletion.
/// Resolves to true only when the user ticks the box and confirms.
Future<bool> showDeleteAccountDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => const _DeleteAccountDialog(),
  );
  return result == true;
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _understood = false;

  @override
  Widget build(BuildContext context) {
    final error = TriplyNoticePalette.error;

    return Dialog(
      backgroundColor: TriplyColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: TriplyRadii.cardRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: error.iconBackground,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    size: 30,
                    color: error.icon,
                  ),
                ),
              ),
              const SizedBox(height: TriplySpacing.md),
              Semantics(
                header: true,
                child: Text(
                  'Delete your account?',
                  textAlign: TextAlign.center,
                  style: TriplyType.headline.copyWith(fontSize: 22),
                ),
              ),
              const SizedBox(height: TriplySpacing.sm),
              Container(
                padding: const EdgeInsets.all(TriplySpacing.sm + 2),
                decoration: BoxDecoration(
                  color: error.background,
                  borderRadius: TriplyRadii.controlRadius,
                  border: Border.all(color: error.border),
                ),
                child: Text(
                  'This is permanent and cannot be undone. Your account and all '
                  'of your saved trips will be deleted, and you will be signed out.',
                  style: TriplyType.bodySm.copyWith(
                    color: error.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: TriplySpacing.sm),
              CheckboxListTile(
                tileColor: Colors.transparent,
                value: _understood,
                onChanged: (v) => setState(() => _understood = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'I understand that my account and trips cannot be recovered.',
                  style: TriplyType.bodySm,
                ),
              ),
              const SizedBox(height: TriplySpacing.sm),
              FilledButton(
                autofocus: true,
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Keep my account'),
              ),
              const SizedBox(height: TriplySpacing.xs),
              OutlinedButton(
                onPressed: _understood
                    ? () => Navigator.of(context).pop(true)
                    : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: TriplyColors.fieldError,
                  disabledForegroundColor: TriplyColors.inkFaint,
                  side: BorderSide(
                    color: _understood
                        ? TriplyColors.fieldError
                        : TriplyColors.divider,
                    width: 1.5,
                  ),
                ),
                child: const Text('Delete permanently'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
