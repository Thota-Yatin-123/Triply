import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/triply_tokens.dart';
import 'profile_account_api.dart';
import 'profile_helpers.dart';
import 'profile_identity.dart';
import 'travel_stats.dart';
import 'widgets/about_section.dart';
import 'widgets/account_actions_section.dart';
import 'widgets/personal_details_section.dart';
import 'widgets/profile_common.dart';
import 'widgets/profile_header.dart';
import 'widgets/security_section.dart';
import 'widgets/travel_stats_section.dart';

/// Profile tab. Shows the signed-in user's identity, travel stats (computed
/// from the trips already loaded by the parent), editable personal details,
/// security, About, and account actions.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.name,
    required this.email,
    required this.trips,
    this.isLoadingTrips = false,
    this.tripLoadError,
    this.onRetryTrips,
    this.passwordResetRedirectUrl,
  });

  /// Display-name fallback supplied by the parent.
  final String? name;
  final String email;

  /// The user's loaded trips (each has a `transport` key).
  final List<Map<String, dynamic>> trips;
  final bool isLoadingTrips;
  final String? tripLoadError;
  final VoidCallback? onRetryTrips;

  /// Deep link the password-reset email should return to.
  final String? passwordResetRedirectUrl;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;
  bool _deleting = false;

  String get _email => _supabase.auth.currentUser?.email ?? widget.email;

  // ---- Personal details (Supabase user metadata) --------------------------

  Future<String?> _saveDetails(String first, String last, String phone) async {
    try {
      final metadata =
          Map<String, dynamic>.from(
            _supabase.auth.currentUser?.userMetadata ?? {},
          )..addAll({
            'first_name': first,
            'last_name': last,
            'full_name': '$first $last'.trim(),
            'phone': phone,
          });
      await _supabase.auth.updateUser(UserAttributes(data: metadata));
      if (mounted) setState(() {});
      return null;
    } catch (error) {
      debugPrint('Profile save failed: $error');
      return profileErrorMessage(
        error,
        fallback: 'Could not save your details. Please try again.',
      );
    }
  }

  // ---- Security -----------------------------------------------------------

  Future<String?> _sendResetLink() async {
    try {
      await _supabase.auth.resetPasswordForEmail(
        _email,
        redirectTo: widget.passwordResetRedirectUrl,
      );
      return null;
    } catch (error) {
      debugPrint('Reset email failed: $error');
      return profileErrorMessage(
        error,
        fallback: 'Could not send the reset email. Please try again.',
      );
    }
  }

  Future<String?> _changePassword(String newPassword) async {
    try {
      await _supabase.auth.updateUser(UserAttributes(password: newPassword));
      return null;
    } catch (error) {
      debugPrint('Password change failed: $error');
      return profileErrorMessage(
        error,
        fallback: 'Could not update your password. Please try again.',
      );
    }
  }

  // ---- Account actions ----------------------------------------------------

  Future<String?> _signOut() async {
    try {
      await _supabase.auth.signOut();
      return null;
    } catch (error) {
      debugPrint('Sign out failed: $error');
      return profileErrorMessage(
        error,
        fallback: 'Could not sign out. Please try again.',
      );
    }
  }

  Future<String?> _deleteAccount() async {
    final current = _supabase.auth.currentSession;
    if (current == null) return 'No active session. Please sign in again.';

    setState(() => _deleting = true);

    try {
      var session = current;
      if (session.isExpired) {
        try {
          final refreshed = await _supabase.auth.refreshSession();
          session = refreshed.session ?? session;
        } catch (error) {
          debugPrint('TRIPLY DELETE: session refresh failed: $error');
        }
      }
      await ProfileAccountApi.deleteAccount(accessToken: session.accessToken);
    } catch (error) {
      debugPrint('TRIPLY DELETE ERROR: $error');
      if (mounted) setState(() => _deleting = false);
      return error is AccountDeletionException
          ? error.message
          : 'Could not delete your account. Please try again.';
    }

    // The server confirmed deletion: end the local session.
    String? result;
    try {
      await _supabase.auth.signOut(scope: SignOutScope.local);
    } catch (error) {
      debugPrint('TRIPLY DELETE: local sign-out failed: $error');
      result = 'Your account was deleted, but we could not sign you out on this device. Please close and reopen Triply.';
    }
    if (mounted) setState(() => _deleting = false);
    return result;
  }

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final identity = ProfileIdentity.fromUser(
      _supabase.auth.currentUser,
      fallbackName: widget.name,
      fallbackEmail: widget.email,
    );
    final stats = TravelStats.fromTrips(widget.trips);

    final sections = <Widget>[
      ProfileHeader(identity: identity),
      TravelStatsSection(
        stats: stats,
        isLoading: widget.isLoadingTrips,
        errorMessage: widget.tripLoadError,
        onRetry: widget.onRetryTrips,
      ),
      PersonalDetailsSection(identity: identity, onSave: _saveDetails),
      SecuritySection(
        identity: identity,
        onSendResetLink: _sendResetLink,
        onChangePassword: _changePassword,
      ),
      const AboutSection(),
      AccountActionsSection(
        isDeleting: _deleting,
        onSignOut: _signOut,
        onDeleteAccount: _deleteAccount,
      ),
    ];

    return PopScope(
      canPop: !_deleting,
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth:
                      TriplySpacing.maxContentWidth +
                      2 * TriplySpacing.pageGutter,
                ),
                child: ListView.separated(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    TriplySpacing.pageGutter,
                    TriplySpacing.sm,
                    TriplySpacing.pageGutter,
                    TriplySpacing.xl + TriplySpacing.md,
                  ),
                  itemCount: sections.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: TriplySpacing.md),
                  itemBuilder: (context, index) =>
                      ProfileReveal(index: index, child: sections[index]),
                ),
              ),
            ),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: TriplyMotion.of(context, TriplyMotion.quick),
                child: _deleting
                    ? const _DeletingOverlay(key: ValueKey('deleting'))
                    : const SizedBox.shrink(key: ValueKey('idle')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Blocks the screen while the account is being deleted.
class _DeletingOverlay extends StatelessWidget {
  const _DeletingOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ModalBarrier(
          dismissible: false,
          color: TriplyColors.ink.withValues(alpha: 0.4),
        ),
        Center(
          child: Semantics(
            liveRegion: true,
            container: true,
            label: 'Deleting your account. Please wait.',
            child: ProfileCard(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(strokeWidth: 3.2),
                  ),
                  const SizedBox(height: TriplySpacing.md),
                  Text('Deleting your account…', style: TriplyType.title),
                  const SizedBox(height: TriplySpacing.xxs),
                  Text('Please keep the app open.', style: TriplyType.caption),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
