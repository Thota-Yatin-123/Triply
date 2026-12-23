import 'package:material_ui/material_ui.dart';

import '../../../core/common/triply_feedback.dart';
import '../../../core/theme/triply_tokens.dart';
import 'profile_common.dart';

/// Resolves to true when the confirmation was requested.
Future<bool?> showChangeEmailSheet(
  BuildContext context, {
  required String currentEmail,
  required Future<String?> Function(String email) onSubmit,
}) {
  return showProfileSheet<bool>(
    context,
    form: true,
    child: _ChangeEmailSheet(currentEmail: currentEmail, onSubmit: onSubmit),
  );
}

class _ChangeEmailSheet extends StatefulWidget {
  const _ChangeEmailSheet({required this.currentEmail, required this.onSubmit});

  final String currentEmail;
  final Future<String?> Function(String email) onSubmit;

  @override
  State<_ChangeEmailSheet> createState() => _ChangeEmailSheetState();
}

class _ChangeEmailSheetState extends State<_ChangeEmailSheet> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    final email = value?.trim() ?? '';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'Enter a valid email address';
    }
    if (email.toLowerCase() == widget.currentEmail.trim().toLowerCase()) {
      return 'This is already your account email';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final feedback = context.feedback;
    setState(() => _saving = true);
    final error = await widget.onSubmit(_email.text.trim());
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
      title: 'Change email',
      canClose: !_saving,
      children: [
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _email,
            enabled: !_saving,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            validator: _validate,
            onFieldSubmitted: (_) => _submit(),
            decoration: const InputDecoration(labelText: 'New email address'),
          ),
        ),
        const SizedBox(height: TriplySpacing.md),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const ProfileSpinner()
              : const Text('Send confirmation'),
        ),
      ],
    );
  }
}
