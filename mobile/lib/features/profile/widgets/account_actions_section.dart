import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import 'delete_account_dialog.dart';
import 'profile_common.dart';

/// Sign out, plus a visually separate danger zone for account deletion.
class AccountActionsSection extends StatefulWidget {
  const AccountActionsSection({
    super.key,
    required this.isDeleting,
    required this.onSignOut,
    required this.onDeleteAccount,
  });

  /// True while the parent is running the deletion request.
  final bool isDeleting;

  /// Each returns null on success, or a user-facing error message.
  final Future<String?> Function() onSignOut;
  final Future<String?> Function() onDeleteAccount;

  @override
  State<AccountActionsSection> createState() => _AccountActionsSectionState();
}

class _AccountActionsSectionState extends State<AccountActionsSection> {
  bool _signingOut = false;
  ProfileMessage? _signOutMessage;
  ProfileMessage? _deleteMessage;

  bool get _busy => _signingOut || widget.isDeleting;

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() {
      _signingOut = true;
      _signOutMessage = null;
    });
    final error = await widget.onSignOut();
    if (!mounted) return;
    setState(() {
      _signingOut = false;
      if (error != null) _signOutMessage = ProfileMessage.error(error);
    });
  }

  Future<void> _delete() async {
    if (_busy) return;
    final confirmed = await showDeleteAccountDialog(context);
    if (!confirmed || !mounted) return;

    setState(() => _deleteMessage = null);
    final error = await widget.onDeleteAccount();
    if (!mounted) return;
    if (error != null) {
      setState(() => _deleteMessage = ProfileMessage.error(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final danger = TriplyNoticePalette.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ProfileSectionTitle(
                title: 'Account',
                icon: Icons.manage_accounts_outlined,
              ),
              const SizedBox(height: TriplySpacing.md),
              OutlinedButton.icon(
                onPressed: _busy ? null : _signOut,
                icon: _signingOut
                    ? const ProfileSpinner(color: TriplyColors.skyDeep)
                    : const Icon(Icons.logout_rounded),
                label: const Text('Sign out'),
              ),
              ProfileNoticeSlot(
                message: _signOutMessage,
                onDismissed: () => setState(() => _signOutMessage = null),
              ),
            ],
          ),
        ),
        const SizedBox(height: TriplySpacing.lg),
        ProfileCard(
          color: danger.background,
          borderColor: danger.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: ProfileIconBadge(
                        icon: Icons.warning_amber_rounded,
                        background: danger.iconBackground,
                        foreground: danger.icon,
                      ),
                    ),
                    const SizedBox(width: TriplySpacing.sm),
                    Expanded(
                      child: Text(
                        'Delete account',
                        style: TriplyType.title.copyWith(color: danger.text),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TriplySpacing.sm),
              Text(
                'Permanently deletes your Triply account and all of your saved '
                'trips. This cannot be undone.',
                style: TriplyType.bodySm.copyWith(color: danger.text),
              ),
              ProfileNoticeSlot(
                message: _deleteMessage,
                onDismissed: () => setState(() => _deleteMessage = null),
              ),
              const SizedBox(height: TriplySpacing.md),
              OutlinedButton.icon(
                onPressed: _busy ? null : _delete,
                style: OutlinedButton.styleFrom(
                  foregroundColor: TriplyColors.fieldError,
                  disabledForegroundColor: TriplyColors.inkFaint,
                  side: BorderSide(
                    color: _busy
                        ? TriplyColors.divider
                        : TriplyColors.fieldError,
                    width: 1.5,
                  ),
                ),
                icon: const Icon(Icons.delete_forever_outlined),
                label: const Text('Delete account'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
