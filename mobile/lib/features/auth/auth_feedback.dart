import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/common/triply_feedback.dart';

/// Which authentication action was running when something happened.
enum AuthFlow { signIn, signUp, forgotPassword, updatePassword, signOut }

/// A form field a message can be attached to.
enum AuthField { email, password }

/// A human-readable result of an authentication action.
///
/// If [field] is set the message belongs *under that field*; otherwise show
/// it as a toast with [TriplyFeedbackController.showAuth].
@immutable
class AuthFeedback {
  const AuthFeedback({
    required this.title,
    required this.message,
    this.kind = TriplyNoticeKind.error,
    this.field,
  });

  final String title;
  final String message;
  final TriplyNoticeKind kind;
  final AuthField? field;
}

extension AuthFeedbackNotify on TriplyFeedbackController {
  void showAuth(AuthFeedback feedback) =>
      show(feedback.message, kind: feedback.kind, title: feedback.title);
}

/// Success messages (kept together so wording stays consistent).
abstract final class AuthMessages {
  static const accountCreated = AuthFeedback(
    kind: TriplyNoticeKind.success,
    title: 'Account created',
    message: 'Welcome to Triply!',
  );

  static const verificationSent = AuthFeedback(
    kind: TriplyNoticeKind.success,
    title: 'Verify your email',
    message:
        'Registration submitted. Check your email for the verification link.',
  );

  static const resetEmailSent = AuthFeedback(
    kind: TriplyNoticeKind.success,
    title: 'Check your inbox',
    message: 'If an account exists for this email, a password reset link has been sent.',
  );

  static const passwordUpdated = AuthFeedback(
    kind: TriplyNoticeKind.success,
    title: 'Password updated',
    message: 'Your password was changed successfully.',
  );
}

/// Turns any error thrown by an auth call into friendly wording.
///
/// Raw exception text is never shown to the user; it is only logged with
/// [debugPrint]. Matching is on the message text and HTTP status, which is
/// what the original code did, so it keeps working across Supabase versions.
AuthFeedback describeAuthError(Object error, {required AuthFlow flow}) {
  final AuthException? authError = error is AuthException ? error : null;
  final raw = authError?.message ?? error.toString();
  final lower = raw.toLowerCase();
  final status = authError?.statusCode;
  final typeName = error.runtimeType.toString().toLowerCase();

  // Connection problems (SocketException, ClientException, timeouts, ...).
  if (_looksOffline(typeName, lower)) {
    return const AuthFeedback(
      kind: TriplyNoticeKind.warning,
      title: 'No connection',
      message: 'Check your internet connection and try again.',
    );
  }

  if (lower.contains('email not confirmed')) {
    return const AuthFeedback(
      kind: TriplyNoticeKind.warning,
      title: 'Email not verified',
      message: 'Please verify your email before signing in. Check your inbox for the link.',
    );
  }

  if (lower.contains('invalid login credentials')) {
    return const AuthFeedback(
      title: "Couldn't sign in",
      message: 'Incorrect email or password. Please try again.',
    );
  }

  if (status == '429' ||
      lower.contains('rate limit') ||
      lower.contains('for security purposes') ||
      lower.contains('too many')) {
    final seconds = RegExp(r'(\d+)\s*seconds?').firstMatch(lower)?.group(1);
    return AuthFeedback(
      kind: TriplyNoticeKind.warning,
      title: 'Slow down a little',
      message: seconds != null
          ? 'Please wait $seconds seconds before trying again.'
          : 'Too many attempts. Please wait a minute and try again.',
    );
  }

  if (lower.contains('already registered') ||
      lower.contains('already been registered') ||
      lower.contains('already exists')) {
    return const AuthFeedback(
      title: 'Email already in use',
      message: 'An account with this email already exists. Try signing in.',
      field: AuthField.email,
    );
  }

  if (lower.contains('password') &&
      lower.contains('different') &&
      (lower.contains('old') || lower.contains('same'))) {
    return const AuthFeedback(
      title: 'Choose a new password',
      message: 'Choose a password different from your current one.',
      field: AuthField.password,
    );
  }

  if (lower.contains('password') &&
      (lower.contains('at least') ||
          lower.contains('should contain') ||
          lower.contains('weak') ||
          lower.contains('characters'))) {
    return AuthFeedback(
      title: 'Password too weak',
      message: _weakPasswordMessage(raw),
      field: AuthField.password,
    );
  }

  if (lower.contains('unable to validate email') ||
      (lower.contains('email') && lower.contains('invalid'))) {
    return const AuthFeedback(
      title: 'Invalid email',
      message: 'Enter a valid email address.',
      field: AuthField.email,
    );
  }

  if (lower.contains('signups not allowed') ||
      lower.contains('signup is disabled') ||
      lower.contains('signups are disabled') ||
      lower.contains('sign ups are disabled')) {
    return const AuthFeedback(
      title: 'Sign-ups are off',
      message: 'New accounts can’t be created right now.',
    );
  }

  if (lower.contains('banned')) {
    return const AuthFeedback(
      title: "Can't sign in",
      message: 'This account isn’t allowed to sign in.',
    );
  }

  if (lower.contains('code verifier') || lower.contains('pkce')) {
    return const AuthFeedback(
      kind: TriplyNoticeKind.warning,
      title: "Link couldn't be verified",
      message: 'Open the link on the same device where you made the request, or request a new one.',
    );
  }

  if (lower.contains('session missing') ||
      lower.contains('session_not_found') ||
      lower.contains('has expired') ||
      lower.contains('invalid or has expired') ||
      lower.contains('jwt expired') ||
      lower.contains('invalid jwt')) {
    return flow == AuthFlow.updatePassword
        ? const AuthFeedback(
            kind: TriplyNoticeKind.warning,
            title: 'Link expired',
            message: 'This reset link has expired or was already used. Request a new one from the sign-in screen.',
          )
        : const AuthFeedback(
            kind: TriplyNoticeKind.warning,
            title: 'Session expired',
            message: 'Please sign in again.',
          );
  }

  // Unknown: log the details for developers, show something kind.
  debugPrint('Auth error ($flow): $error');
  return switch (flow) {
    AuthFlow.signIn => const AuthFeedback(
      title: "Couldn't sign in",
      message: 'Something went wrong. Please try again.',
    ),
    AuthFlow.signUp => const AuthFeedback(
      title: "Couldn't create account",
      message: 'Something went wrong. Please try again.',
    ),
    AuthFlow.forgotPassword => const AuthFeedback(
      title: "Couldn't send email",
      message: 'Something went wrong. Please try again.',
    ),
    AuthFlow.updatePassword => const AuthFeedback(
      title: "Couldn't update password",
      message: 'Something went wrong. Please try again.',
    ),
    AuthFlow.signOut => const AuthFeedback(
      title: "Couldn't sign out",
      message: 'Something went wrong. Please try again.',
    ),
  };
}

bool _looksOffline(String typeName, String lowerMessage) {
  const typeHints = [
    'socketexception',
    'clientexception',
    'retryablefetch',
    'timeoutexception',
  ];
  const messageHints = [
    'failed host lookup',
    'network',
    'connection refused',
    'connection closed',
    'connection reset',
    'connection timed out',
    'no address associated',
    'xmlhttprequest error',
  ];
  return typeHints.any(typeName.contains) ||
      messageHints.any(lowerMessage.contains);
}

String _weakPasswordMessage(String raw) {
  final lower = raw.toLowerCase();

  final minLength = RegExp(r'at least (\d+) characters').firstMatch(lower);
  if (minLength != null) {
    return 'Use at least ${minLength.group(1)} characters.';
  }

  if (lower.contains('known to be weak') || lower.contains('easy to guess')) {
    return 'That password is too easy to guess. Try a different one.';
  }

  final needs = <String>[
    if (raw.contains('abcdefghijklmnopqrstuvwxyz')) 'a lowercase letter',
    if (raw.contains('ABCDEFGHIJKLMNOPQRSTUVWXYZ')) 'an uppercase letter',
    if (raw.contains('0123456789')) 'a number',
    if (raw.contains('!@#')) 'a symbol',
  ];
  if (needs.isNotEmpty) {
    final list = needs.length == 1
        ? needs.first
        : '${needs.sublist(0, needs.length - 1).join(', ')} and ${needs.last}';
    return 'Include $list.';
  }

  return 'Choose a stronger password.';
}
