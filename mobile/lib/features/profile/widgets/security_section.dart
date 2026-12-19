import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import '../profile_helpers.dart';
import '../profile_identity.dart';
import 'change_password_sheet.dart';
import 'profile_common.dart';

/// Email, sign-in method, and password tools. Password actions only appear
/// for accounts that actually have an email/password login; Google-only
/// accounts get a clear explanation instead.
class SecuritySection extends StatefulWidget {
  const SecuritySection({
    super.key,
    required this.identity,
    required this.onSendResetLink,
    required this.onChangePassword,
  });

  final ProfileIdentity identity;

  /// Each returns null on success, or a user-facing error message.
  final Future<String?> Function() onSendResetLink;
  final Future<String?> Function(String newPassword) onChangePassword;

  @override
  State<SecuritySection> createState() => _SecuritySectionState();
}

class _SecuritySectionState extends State<SecuritySection> {
  bool _sendingReset = false;
  ProfileMessage? _message;

  Future<void> _sendReset() async {
    if (_sendingReset) return;
    setState(() {
      _sendingReset = true;
      _message = null;
    });
    final error = await widget.onSendResetLink();
    if (!mounted) return;
    setState(() {
      _sendingReset = false;
      _message = error == null
          ? ProfileMessage.success(
              'Reset link sent to ${widget.identity.email}. Check your inbox.',
            )
          : ProfileMessage.error(error);
    });
  }

  Future<void> _changePassword() async {
    setState(() => _message = null);
    final updated = await showChangePasswordSheet(
      context,
      email: widget.identity.email,
      onSubmit: widget.onChangePassword,
    );
    if (updated == true && mounted) {
      setState(
        () => _message = ProfileMessage.success(
          'Your password has been updated.',
        ),
      );
    }
  }

  Future<void> _openGoogleAccount() async {
    final ok = await openExternalLink(
      Uri.https('myaccount.google.com', '/security'),
    );
    if (!ok && mounted) {
      setState(
        () => _message = ProfileMessage.error('Could not open that link.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.identity;

    return ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ProfileSectionTitle(
            title: 'Security',
            icon: Icons.shield_outlined,
          ),
          const SizedBox(height: TriplySpacing.xs),
          ProfileRow(
            icon: Icons.mail_outline_rounded,
            title: 'Account email',
            subtitle: id.email.isEmpty ? 'Not available' : id.email,
          ),
          const Divider(),
          ProfileRow(
            icon: Icons.login_rounded,
            title: 'Sign-in method',
            subtitle: id.providerLabel,
          ),
          const Divider(),
          const SizedBox(height: TriplySpacing.xs),
          if (id.usesPassword)
            ..._passwordActions(id)
          else
            ..._externalAuth(id),
          ProfileNoticeSlot(
            message: _message,
            onDismissed: () => setState(() => _message = null),
          ),
        ],
      ),
    );
  }

  List<Widget> _passwordActions(ProfileIdentity id) {
    return [
      ProfileRow(
        icon: Icons.password_rounded,
        title: 'Change password',
        subtitle: 'Choose a new password for this account',
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _changePassword,
      ),
      const Divider(),
      ProfileRow(
        icon: Icons.forward_to_inbox_rounded,
        title: 'Email me a reset link',
        subtitle: 'Forgot your password? We will email ${id.email}',
        trailing: _sendingReset
            ? const ProfileSpinner(color: TriplyColors.skyDeep)
            : const Icon(Icons.chevron_right_rounded),
        onTap: _sendingReset ? null : _sendReset,
      ),
      if (id.usesGoogle) ...[
        const SizedBox(height: TriplySpacing.sm),
        Text(
          'Your Google Account manages your password. You can change it in your Google Account settings, not in Triply.',
          style: TriplyType.caption,
        ),
      ],
    ];
  }

  List<Widget> _externalAuth(ProfileIdentity id) {
    final provider = id.usesGoogle ? 'Google' : 'your sign-in provider';
    return [
      ProfileNoticeBox(
        message: ProfileMessage.info(
          'Your password is managed by $provider and cannot be changed inside Triply.',
        ),
      ),
      if (id.usesGoogle) ...[
        const SizedBox(height: TriplySpacing.xs),
        ProfileRow(
          icon: Icons.manage_accounts_outlined,
          title: 'Manage Google Account',
          subtitle: 'Opens your Google security settings',
          trailing: const Icon(
            Icons.open_in_new_rounded,
            size: TriplyIconSize.sm,
          ),
          onTap: _openGoogleAccount,
        ),
      ],
    ];
  }
}
