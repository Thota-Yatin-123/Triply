import 'package:material_ui/material_ui.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_feedback.dart';
import '../../core/common/triply_feedback.dart';
import '../../main.dart' show authRedirectUrl, supabase;
import '../../core/theme/triply_tokens.dart';
import '../../core/common/triply_backdrop.dart';
import '../../core/common/triply_brand.dart';
import '../../core/common/triply_buttons.dart';
import '../../core/common/triply_text_field.dart';

enum AuthMode { signIn, signUp, forgotPassword }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  // Replaced when the mode changes so stale field errors disappear while the
  // typed text (held by the controllers below) is kept.
  GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  AuthMode _mode = AuthMode.signIn;
  bool _busy = false;
  bool _googleInitialized = false;

  // Field errors only start live-updating after the first submit attempt.
  bool _submitted = false;

  // Errors reported by the server for a specific field (for example
  // "password too weak"). Cleared as soon as the user edits that field.
  String? _emailServerError;
  String? _passwordServerError;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  AutovalidateMode get _autovalidate => _submitted
      ? AutovalidateMode.onUserInteraction
      : AutovalidateMode.disabled;

  AuthFlow get _flow => switch (_mode) {
    AuthMode.signIn => AuthFlow.signIn,
    AuthMode.signUp => AuthFlow.signUp,
    AuthMode.forgotPassword => AuthFlow.forgotPassword,
  };

  void _setMode(AuthMode mode) {
    setState(() {
      _mode = mode;
      _submitted = false;
      _emailServerError = null;
      _passwordServerError = null;
      _formKey = GlobalKey<FormState>();
    });
  }

  /// Field-level problems appear under the field; everything else is a toast.
  void _showError(Object error, TriplyFeedbackController notify) {
    final feedback = describeAuthError(error, flow: _flow);

    final canAttachToField =
        mounted &&
        (feedback.field == AuthField.email ||
            (feedback.field == AuthField.password &&
                _mode != AuthMode.forgotPassword));

    if (!canAttachToField) {
      notify.showAuth(feedback);
      return;
    }

    setState(() {
      if (feedback.field == AuthField.email) {
        _emailServerError = feedback.message;
      } else {
        _passwordServerError = feedback.message;
      }
    });
    _formKey.currentState?.validate();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _submitted = true;
      _emailServerError = null;
      _passwordServerError = null;
    });
    if (!_formKey.currentState!.validate()) return;

    // Grab this before any await: it works even if this screen is gone by
    // the time the request finishes.
    final notify = TriplyFeedback.of(context);

    setState(() => _busy = true);

    try {
      final email = _emailController.text.trim().toLowerCase();
      final password = _passwordController.text;

      switch (_mode) {
        case AuthMode.signIn:
          await supabase.auth.signInWithPassword(
            email: email,
            password: password,
          );
          break;

        case AuthMode.signUp:
          final response = await supabase.auth.signUp(
            email: email,
            password: password,
            emailRedirectTo: authRedirectUrl,
            data: {
              'first_name': _firstNameController.text.trim(),
              'last_name': _lastNameController.text.trim(),
              'full_name':
                  '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'
                      .trim(),
            },
          );

          if (response.session != null) {
            // Email confirmation is off: the user is already signed in and
            // the auth gate is about to switch screens.
            notify.showAuth(AuthMessages.accountCreated);
            return;
          }

          notify.showAuth(AuthMessages.verificationSent);
          if (!mounted) return;
          _setMode(AuthMode.signIn);
          return;

        case AuthMode.forgotPassword:
          await supabase.auth.resetPasswordForEmail(
            email,
            redirectTo: authRedirectUrl,
          );

          notify.showAuth(AuthMessages.resetEmailSent);
          if (!mounted) return;
          _setMode(AuthMode.signIn);
          return;
      }
    } catch (error) {
      _showError(error, notify);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();

    final notify = TriplyFeedback.of(context);
    setState(() => _busy = true);

    try {
      const webClientId =
          '364519128255-urjnvfrtdo2t4vb50rbs134fi0j46boq.apps.googleusercontent.com';
      const scopes = ['email', 'profile'];

      final googleSignIn = GoogleSignIn.instance;

      if (!_googleInitialized) {
        await googleSignIn.initialize(serverClientId: webClientId);
        _googleInitialized = true;
      }

      final googleUser = await googleSignIn.authenticate();

      final authorization =
          await googleUser.authorizationClient.authorizationForScopes(scopes) ??
          await googleUser.authorizationClient.authorizeScopes(scopes);

      final idToken = googleUser.authentication.idToken;

      if (idToken == null) {
        throw const AuthException('Google did not provide an ID token.');
      }

      await supabase.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: authorization.accessToken,
      );
    } catch (error) {
      if (mounted) _showError(error, notify);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _title {
    switch (_mode) {
      case AuthMode.signIn:
        return 'Welcome back';
      case AuthMode.signUp:
        return 'Create account';
      case AuthMode.forgotPassword:
        return 'Reset password';
    }
  }

  String get _subtitle {
    switch (_mode) {
      case AuthMode.signIn:
        return 'Sign in to continue';
      case AuthMode.signUp:
        return 'Create your Triply account';
      case AuthMode.forgotPassword:
        return 'Enter your email to receive a reset link';
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isForgot = _mode == AuthMode.forgotPassword;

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
                      AnimatedSwitcher(
                        duration: TriplyMotion.of(context, TriplyMotion.quick),
                        child: Column(
                          key: ValueKey(_mode),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                _title,
                                textAlign: TextAlign.center,
                                style: textTheme.headlineMedium,
                              ),
                            ),
                            const SizedBox(height: TriplySpacing.xs),
                            Text(
                              _subtitle,
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium?.copyWith(
                                color: TriplyColors.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: TriplySpacing.lg),
                      AnimatedSize(
                        duration: TriplyMotion.of(context, TriplyMotion.quick),
                        curve: TriplyMotion.curve,
                        alignment: Alignment.topCenter,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_mode == AuthMode.signUp) ...[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: TriplyTextField(
                                      controller: _firstNameController,
                                      label: 'First name',
                                      textCapitalization:
                                          TextCapitalization.words,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [
                                        AutofillHints.givenName,
                                      ],
                                      autovalidateMode: _autovalidate,
                                      validator: (value) {
                                        if (_mode != AuthMode.signUp)
                                          return null;
                                        if (value == null ||
                                            value.trim().isEmpty) {
                                          return 'Enter first name';
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: TriplySpacing.sm),
                                  Expanded(
                                    child: TriplyTextField(
                                      controller: _lastNameController,
                                      label: 'Last name',
                                      textCapitalization:
                                          TextCapitalization.words,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [
                                        AutofillHints.familyName,
                                      ],
                                      autovalidateMode: _autovalidate,
                                      validator: (value) {
                                        if (_mode != AuthMode.signUp)
                                          return null;
                                        if (value == null ||
                                            value.trim().isEmpty) {
                                          return 'Enter last name';
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: TriplySpacing.md),
                            ],
                            TriplyTextField(
                              controller: _emailController,
                              label: 'Email address',
                              icon: Icons.mail_outline_rounded,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              textInputAction: isForgot
                                  ? TextInputAction.done
                                  : TextInputAction.next,
                              onSubmitted: isForgot ? (_) => _submit() : null,
                              autofillHints: const [AutofillHints.email],
                              autovalidateMode: _autovalidate,
                              onChanged: (_) {
                                if (_emailServerError != null) {
                                  setState(() => _emailServerError = null);
                                }
                              },
                              validator: (value) {
                                if (_emailServerError != null) {
                                  return _emailServerError;
                                }
                                if (value == null || value.trim().isEmpty) {
                                  return 'Enter your email address';
                                }
                                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                    .hasMatch(value.trim())) {
                                  return 'Enter a valid email address';
                                }
                                return null;
                              },
                            ),
                            if (!isForgot) ...[
                              const SizedBox(height: TriplySpacing.md),
                              TriplyPasswordField(
                                controller: _passwordController,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _submit(),
                                autofillHints: [
                                  _mode == AuthMode.signUp
                                      ? AutofillHints.newPassword
                                      : AutofillHints.password,
                                ],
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
                                  if (value == null || value.isEmpty) {
                                    return 'Enter your password';
                                  }
                                  if (_mode == AuthMode.signUp &&
                                      value.length < 8) {
                                    return 'Use at least 8 characters';
                                  }
                                  return null;
                                },
                              ),
                            ],
                            if (_mode == AuthMode.signIn)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _setMode(AuthMode.forgotPassword),
                                  child: const Text('Forgot password?'),
                                ),
                              ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: _mode == AuthMode.signIn
                            ? TriplySpacing.xs
                            : TriplySpacing.lg,
                      ),
                      TriplyPrimaryButton(
                        label: switch (_mode) {
                          AuthMode.signIn => 'Sign in',
                          AuthMode.signUp => 'Create account',
                          AuthMode.forgotPassword => 'Send reset link',
                        },
                        loading: _busy,
                        onPressed: _submit,
                      ),
                      if (!isForgot) ...[
                        const SizedBox(height: TriplySpacing.md),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: TriplySpacing.md,
                              ),
                              child: Text(
                                'OR',
                                style: textTheme.labelSmall?.copyWith(
                                  color: TriplyColors.inkMuted,
                                ),
                              ),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: TriplySpacing.md),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _signInWithGoogle,
                            icon: Image.asset(
                              'assets/branding/google_logo.png',
                              height: 20,
                              width: 20,
                            ),
                            label: const Text('Continue with Google'),
                          ),
                        ),
                        const SizedBox(height: TriplySpacing.md),
                      ],
                      if (!isForgot)
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _mode == AuthMode.signIn
                                  ? "Don't have an account?"
                                  : 'Already have an account?',
                              style: textTheme.bodyMedium?.copyWith(
                                color: TriplyColors.inkMuted,
                              ),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _setMode(
                                      _mode == AuthMode.signIn
                                          ? AuthMode.signUp
                                          : AuthMode.signIn,
                                    ),
                              child: Text(
                                _mode == AuthMode.signIn
                                    ? 'Create account'
                                    : 'Sign in',
                              ),
                            ),
                          ],
                        )
                      else
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _setMode(AuthMode.signIn),
                          child: const Text('Back to sign in'),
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
