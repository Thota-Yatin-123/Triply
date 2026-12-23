import 'package:material_ui/material_ui.dart';

import '../../../core/common/triply_feedback.dart';
import '../../../core/theme/triply_tokens.dart';
import 'profile_common.dart';

/// Resolves to true when the password was updated.
Future<bool?> showChangePasswordSheet(
  BuildContext context, {
  required Future<String?> Function(String newPassword) onSubmit,
}) {
  return showProfileSheet<bool>(
    context,
    form: true,
    child: _ChangePasswordSheet(onSubmit: onSubmit),
  );
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet({required this.onSubmit});

  final Future<String?> Function(String newPassword) onSubmit;

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  static const _minLength = 8;

  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _hidden = true;
  bool _saving = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final feedback = context.feedback;
    setState(() => _saving = true);
    final error = await widget.onSubmit(_password.text);
    if (error == null) {
      if (mounted) Navigator.of(context).pop(true);
    } else {
      feedback.error(error);
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ProfileSheetBody(
      title: 'Change password',
      canClose: !_saving,
      children: [
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _password,
                  enabled: !_saving,
                  obscureText: _hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) => (v ?? '').length < _minLength
                      ? 'Use at least $_minLength characters'
                      : null,
                  decoration: InputDecoration(
                    labelText: 'New password',
                    helperText: 'At least $_minLength characters',
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _hidden = !_hidden),
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: TriplySpacing.sm),
                TextFormField(
                  controller: _confirm,
                  enabled: !_saving,
                  obscureText: _hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.newPassword],
                  onFieldSubmitted: (_) => _submit(),
                  validator: (v) =>
                      v != _password.text ? 'Passwords do not match' : null,
                  decoration: const InputDecoration(
                    labelText: 'Confirm new password',
                  ),
                ),
                const SizedBox(height: TriplySpacing.md),
                FilledButton(
                  onPressed: _saving ? null : _submit,
                  child: _saving
                      ? const ProfileSpinner()
                      : const Text('Update password'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
