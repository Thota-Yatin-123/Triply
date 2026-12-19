import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import 'profile_common.dart';

/// Bottom sheet for changing the password of an email/password account.
/// Resolves to true when the password was updated.
Future<bool?> showChangePasswordSheet(
  BuildContext context, {
  required String email,
  required Future<String?> Function(String newPassword) onSubmit,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: false,
    backgroundColor: TriplyColors.surface,
    constraints: const BoxConstraints(maxWidth: 480),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(TriplyRadii.card),
      ),
    ),
    builder: (_) => _ChangePasswordSheet(email: email, onSubmit: onSubmit),
  );
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet({required this.email, required this.onSubmit});

  final String email;
  final Future<String?> Function(String newPassword) onSubmit;

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  static const int _minLength = 8;

  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _confirmFocus = FocusNode();

  bool _hidePassword = true;
  bool _hideConfirm = true;
  bool _saving = false;
  ProfileMessage? _message;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _message = null;
    });

    final error = await widget.onSubmit(_password.text);
    if (!mounted) return;

    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _message = ProfileMessage.error(error);
      });
    }
  }

  Widget _visibilityToggle(bool hidden, VoidCallback onPressed) {
    return IconButton(
      onPressed: onPressed,
      tooltip: hidden ? 'Show password' : 'Hide password',
      icon: Icon(
        hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: ProfileSectionTitle(
                          title: 'Change password',
                          icon: Icons.lock_outline_rounded,
                        ),
                      ),
                      IconButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(false),
                        tooltip: 'Close',
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: TriplySpacing.xs),
                  Text(
                    'Choose a new password for ${widget.email}. '
                    'Use at least $_minLength characters.',
                    style: TriplyType.bodySm.copyWith(
                      color: TriplyColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: TriplySpacing.md),
                  TextFormField(
                    controller: _password,
                    enabled: !_saving,
                    obscureText: _hidePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.newPassword],
                    onFieldSubmitted: (_) => _confirmFocus.requestFocus(),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Enter a new password';
                      }
                      if (value.length < _minLength) {
                        return 'Use at least $_minLength characters';
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      labelText: 'New password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: _visibilityToggle(
                        _hidePassword,
                        () => setState(() => _hidePassword = !_hidePassword),
                      ),
                    ),
                  ),
                  const SizedBox(height: TriplySpacing.sm),
                  TextFormField(
                    controller: _confirm,
                    focusNode: _confirmFocus,
                    enabled: !_saving,
                    obscureText: _hideConfirm,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    onFieldSubmitted: (_) => _submit(),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Confirm your new password';
                      }
                      if (value != _password.text) {
                        return 'Passwords do not match';
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      labelText: 'Confirm new password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: _visibilityToggle(
                        _hideConfirm,
                        () => setState(() => _hideConfirm = !_hideConfirm),
                      ),
                    ),
                  ),
                  ProfileNoticeSlot(
                    message: _message,
                    onDismissed: () => setState(() => _message = null),
                  ),
                  const SizedBox(height: TriplySpacing.md),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const ProfileSpinner(color: TriplyColors.skyDeep)
                        : const Text('Update password'),
                  ),
                  const SizedBox(height: TriplySpacing.xs),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
