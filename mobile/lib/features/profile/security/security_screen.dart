import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/common/triply_feedback.dart';
import '../../../core/theme/triply_tokens.dart';
import '../profile_helpers.dart';
import '../profile_identity.dart';
import '../widgets/change_email_sheet.dart';
import '../widgets/change_password_sheet.dart';
import '../widgets/delete_account_dialog.dart';
import '../widgets/profile_common.dart';

/// Email, Google, password and account deletion.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({
    super.key,
    required this.identity,
    required this.onSendResetLink,
    required this.onChangePassword,
    required this.onChangeEmail,
    required this.onLinkGoogleAccount,
    required this.onDeleteAccount,
  });

  /// Read on every build so the page reflects the latest user.
  final ProfileIdentity Function() identity;

  /// Each returns null on success, or a user-facing error message.
  final Future<String?> Function() onSendResetLink;
  final Future<String?> Function(String newPassword) onChangePassword;
  final Future<String?> Function(String email) onChangeEmail;
  final Future<String?> Function() onLinkGoogleAccount;
  final Future<String?> Function() onDeleteAccount;

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  late final StreamSubscription<AuthState> _auth;
  bool _passwordOpen = false;
  bool _sendingReset = false;
  bool _linking = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _auth = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (!mounted) return;
      if (state.event == AuthChangeEvent.signedOut) {
        // AuthGate sits below this page, so return to it.
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        setState(() {});
      }
    }, onError: (Object error) => debugPrint('Auth stream error: $error'));
  }

  @override
  void dispose() {
    _auth.cancel();
    super.dispose();
  }

  Future<void> _changeEmail(String current) async {
    final feedback = context.feedback;
    final sent = await showChangeEmailSheet(
      context,
      currentEmail: current,
      onSubmit: widget.onChangeEmail,
    );
    if (sent == true) {
      feedback.info(
        'Check your inbox and follow the instructions to finish the change.',
        title: 'Confirm your email',
      );
    }
  }

  Future<void> _changePassword() async {
    final feedback = context.feedback;
    final updated = await showChangePasswordSheet(
      context,
      onSubmit: widget.onChangePassword,
    );
    if (updated == true) feedback.success('Password updated.');
  }

  Future<void> _sendReset(String email) async {
    if (_sendingReset) return;
    final feedback = context.feedback;
    setState(() => _sendingReset = true);
    final error = await widget.onSendResetLink();
    error == null
        ? feedback.success('Reset link sent to $email.')
        : feedback.error(error);
    if (mounted) setState(() => _sendingReset = false);
  }

  Future<void> _linkGoogle() async {
    if (_linking) return;
    final feedback = context.feedback;
    setState(() => _linking = true);
    final error = await widget.onLinkGoogleAccount();
    error == null
        ? feedback.success(
            'Google account linked. Your previous sign-in still works.',
          )
        : feedback.error(error);
    if (mounted) setState(() => _linking = false);
  }

  Future<void> _manageGoogle() async {
    final feedback = context.feedback;
    final ok = await openExternalLink(
      Uri.https('myaccount.google.com', '/security'),
    );
    if (!ok) feedback.error('Could not open that link.');
  }

  Future<void> _delete() async {
    if (_deleting || !await showDeleteAccountDialog(context)) return;
    if (!mounted) return;
    final feedback = context.feedback;
    final navigator = Navigator.of(context);
    setState(() => _deleting = true);
    final error = await widget.onDeleteAccount();
    if (error != null) {
      feedback.error(error);
      if (mounted) setState(() => _deleting = false);
    } else {
      navigator.popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.identity();
    const external = Icon(Icons.open_in_new_rounded, size: TriplyIconSize.sm);

    return PopScope(
      canPop: !_deleting,
      child: Stack(
        children: [
          Scaffold(
            appBar: AppBar(title: const Text('Sign-in & security')),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: TriplySpacing.maxContentWidth + 48,
                  ),
                  child: ListView(
                    padding: const EdgeInsets.all(TriplySpacing.pageGutter),
                    children: [
                      ProfileMenu(
                        children: [
                          ProfileMenuRow(
                            icon: Icons.mail_outline_rounded,
                            title: 'Email',
                            value: id.email.isEmpty ? null : id.email,
                            onTap: () => _changeEmail(id.email),
                          ),
                          ProfileMenuRow(
                            icon: Icons.account_circle_outlined,
                            title: id.usesGoogle
                                ? 'Add Google account'
                                : 'Link Google account',
                            trailing: _linking ? const ProfileSpinner() : null,
                            onTap: _linking ? null : _linkGoogle,
                          ),
                          if (id.usesGoogle && id.usesPassword)
                            ProfileMenuRow(
                              icon: Icons.manage_accounts_outlined,
                              title: 'Manage Google Account',
                              trailing: external,
                              onTap: _manageGoogle,
                            ),
                        ],
                      ),
                      const SizedBox(height: TriplySpacing.md),
                      if (id.usesPassword)
                        _passwordCard(context, id.email)
                      else
                        ProfileMenu(
                          children: [
                            ProfileMenuRow(
                              icon: Icons.lock_outline_rounded,
                              title: 'Password',
                              value: id.usesGoogle
                                  ? 'Managed by Google'
                                  : 'Managed by your sign-in provider',
                              trailing: id.usesGoogle ? external : null,
                              onTap: id.usesGoogle ? _manageGoogle : null,
                            ),
                          ],
                        ),
                      const SizedBox(height: TriplySpacing.xl),
                      ProfileMenu(
                        children: [
                          ProfileMenuRow(
                            icon: Icons.delete_forever_outlined,
                            title: 'Delete account',
                            danger: true,
                            onTap: _delete,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_deleting) ...[
            ModalBarrier(
              dismissible: false,
              color: TriplyColors.ink.withValues(alpha: 0.4),
            ),
            Center(
              child: Semantics(
                liveRegion: true,
                child: ProfileCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: TriplySpacing.md),
                      Text('Deleting your account…', style: TriplyType.title),
                      Text('Keep the app open.', style: TriplyType.caption),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _passwordCard(BuildContext context, String email) {
    return ProfileCard(
      padding: const EdgeInsets.symmetric(vertical: TriplySpacing.xxs),
      child: AnimatedSize(
        duration: TriplyMotion.of(context),
        curve: TriplyMotion.curve,
        alignment: Alignment.topCenter,
        child: Column(
          children: [
            ProfileMenuRow(
              icon: Icons.lock_outline_rounded,
              title: 'Password',
              trailing: AnimatedRotation(
                turns: _passwordOpen ? 0.5 : 0,
                duration: TriplyMotion.of(context),
                child: const Icon(Icons.expand_more_rounded),
              ),
              onTap: () => setState(() => _passwordOpen = !_passwordOpen),
            ),
            if (_passwordOpen) ...[
              const Divider(indent: 68, endIndent: TriplySpacing.md),
              ProfileMenuRow(
                icon: Icons.password_rounded,
                title: 'Change password',
                onTap: _changePassword,
              ),
              ProfileMenuRow(
                icon: Icons.forward_to_inbox_rounded,
                title: 'Email reset link',
                trailing: _sendingReset ? const ProfileSpinner() : null,
                onTap: _sendingReset ? null : () => _sendReset(email),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
