import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_feedback.dart';
import '../../core/common/triply_feedback.dart';
import '../../main.dart' show supabase;
import '../../core/theme/triply_tokens.dart';
import '../../core/common/triply_backdrop.dart';
import '../../core/common/triply_brand.dart';
import '../../core/common/triply_buttons.dart';
import '../../core/common/triply_text_field.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({required this.onComplete, super.key});

  final VoidCallback onComplete;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _busy = false;
  bool _submitted = false;

  // Set when the server rejects the new password (too weak, same as old).
  String? _passwordServerError;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  AutovalidateMode get _autovalidate => _submitted
      ? AutovalidateMode.onUserInteraction
      : AutovalidateMode.disabled;

  Future<void> _updatePassword() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _submitted = true;
      _passwordServerError = null;
    });
    if (!_formKey.currentState!.validate()) return;

    // Grab before any await so the toast still works if this screen is gone.
    final notify = TriplyFeedback.of(context);

    setState(() => _busy = true);

    try {
      await supabase.auth.updateUser(
        UserAttributes(password: _passwordController.text),
      );

      notify.showAuth(AuthMessages.passwordUpdated);
      if (!mounted) return;
      widget.onComplete();
    } catch (error) {
      final feedback = describeAuthError(error, flow: AuthFlow.updatePassword);

      if (mounted && feedback.field == AuthField.password) {
        setState(() => _passwordServerError = feedback.message);
        _formKey.currentState?.validate();
      } else {
        notify.showAuth(feedback);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: TriplyBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(
                horizontal: TriplySpacing.pageGutter,
                vertical: TriplySpacing.lg,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: TriplySpacing.maxContentWidth,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TriplyBrandHeader(),
                      const SizedBox(height: TriplySpacing.xl),
                      Semantics(
                        header: true,
                        child: Text(
                          'Choose a new password',
                          textAlign: TextAlign.center,
                          style: textTheme.headlineMedium,
                        ),
                      ),
                      const SizedBox(height: TriplySpacing.xs),
                      Text(
                        'Use at least 8 characters',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: TriplyColors.inkMuted,
                        ),
                      ),
                      const SizedBox(height: TriplySpacing.lg),
                      TriplyPasswordField(
                        controller: _passwordController,
                        label: 'New password',
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.newPassword],
                        autovalidateMode: _autovalidate,
                        onChanged: (_) {
                          if (_passwordServerError != null) {
                            setState(() => _passwordServerError = null);
                          }
                        },
                        validator: (value) {
                          if (_passwordServerError != null) {
                            return _passwordServerError;
                          }
                          if (value == null || value.length < 8) {
                            return 'Use at least 8 characters';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: TriplySpacing.md),
                      TriplyPasswordField(
                        controller: _confirmController,
                        label: 'Confirm new password',
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _updatePassword(),
                        autofillHints: const [AutofillHints.newPassword],
                        autovalidateMode: _autovalidate,
                        validator: (value) {
                          if (value != _passwordController.text) {
                            return 'Passwords do not match';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: TriplySpacing.lg),
                      TriplyPrimaryButton(
                        label: 'Update password',
                        loading: _busy,
                        onPressed: _updatePassword,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
