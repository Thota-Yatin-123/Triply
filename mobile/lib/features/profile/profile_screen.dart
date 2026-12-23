import 'package:image_picker/image_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/google_sign_in_service.dart';
import '../../core/common/triply_feedback.dart';
import '../../core/theme/triply_tokens.dart';
import 'profile_account_api.dart';
import 'profile_helpers.dart';
import 'profile_identity.dart';
import 'security/security_screen.dart';
import 'travel_stats.dart';
import 'widgets/personal_details_sheet.dart';
import 'widgets/profile_common.dart';
import 'widgets/profile_header.dart';
import 'widgets/profile_sheets.dart';

/// Profile tab: the traveller's pass, a short menu and sign out.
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
  bool _updatingPhoto = false;
  bool _signingOut = false;

  String get _email => _supabase.auth.currentUser?.email ?? widget.email;

  // ---- Profile photo ------------------------------------------------------

  Future<void> _showPhotoOptions() async {
    if (_updatingPhoto) return;

    final user = _supabase.auth.currentUser;
    if (user == null) return;

    final hasPhoto = (user.userMetadata?['profile_photo_path'] ?? '')
        .toString()
        .isNotEmpty;

    final choice = await showPhotoSheet(context, hasPhoto: hasPhoto);

    if (!mounted) return;

    if (choice == 'change') {
      await _pickProfilePhoto();
    } else if (choice == 'remove') {
      await _removeProfilePhoto();
    }
  }

  Future<void> _pickProfilePhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (picked == null || !mounted) return;

      final extension = picked.name.split('.').last.toLowerCase();
      if (!['jpg', 'jpeg', 'png', 'webp'].contains(extension)) {
        context.feedback.warning('Choose a JPG, PNG or WebP image.');
        return;
      }

      final contentType = switch (extension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };

      setState(() => _updatingPhoto = true);

      final user = _supabase.auth.currentUser;
      if (user == null) throw Exception('Please sign in again.');

      final oldPath = user.userMetadata?['profile_photo_path']?.toString();

      final path =
          '${user.id}/profile_${DateTime.now().millisecondsSinceEpoch}.'
          '${extension == 'jpeg' ? 'jpg' : extension}';

      await _supabase.storage
          .from('profile-photos')
          .uploadBinary(
            path,
            await picked.readAsBytes(),
            fileOptions: FileOptions(upsert: false, contentType: contentType),
          );

      try {
        final metadata = Map<String, dynamic>.from(user.userMetadata ?? {})
          ..addAll({
            'profile_photo_path': path,
            'avatar_url': _supabase.storage
                .from('profile-photos')
                .getPublicUrl(path),
          });

        await _supabase.auth.updateUser(UserAttributes(data: metadata));
      } catch (_) {
        await _supabase.storage.from('profile-photos').remove([path]);
        rethrow;
      }

      if (oldPath != null && oldPath.isNotEmpty) {
        try {
          await _supabase.storage.from('profile-photos').remove([oldPath]);
        } catch (error) {
          debugPrint('Old profile photo cleanup failed: $error');
        }
      }

      if (!mounted) return;

      setState(() => _updatingPhoto = false);
      context.feedback.success('Profile photo updated.');
    } catch (error) {
      debugPrint('Profile photo upload failed: $error');
      if (!mounted) return;

      setState(() => _updatingPhoto = false);
      context.feedback.error(
        profileErrorMessage(
          error,
          fallback: 'Could not update your profile photo.',
        ),
      );
    }
  }

  Future<void> _removeProfilePhoto() async {
    if (_updatingPhoto) return;

    final user = _supabase.auth.currentUser;
    if (user == null) return;

    final path = user.userMetadata?['profile_photo_path']?.toString();

    if (path == null || path.isEmpty) return;

    setState(() => _updatingPhoto = true);

    try {
      final metadata = Map<String, dynamic>.from(user.userMetadata ?? {})
        ..addAll({'profile_photo_path': null, 'avatar_url': null});

      await _supabase.auth.updateUser(UserAttributes(data: metadata));

      try {
        await _supabase.storage.from('profile-photos').remove([path]);
      } catch (error) {
        debugPrint('Profile photo cleanup failed: $error');
      }

      if (!mounted) return;

      setState(() => _updatingPhoto = false);
      context.feedback.success('Profile photo removed.');
    } catch (error) {
      debugPrint('Profile photo removal failed: $error');
      if (!mounted) return;

      setState(() => _updatingPhoto = false);
      context.feedback.error(
        profileErrorMessage(
          error,
          fallback: 'Could not remove your profile photo.',
        ),
      );
    }
  }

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

  Future<String?> _changeEmail(String newEmail) async {
    try {
      await _supabase.auth.updateUser(
        UserAttributes(email: newEmail),
        emailRedirectTo: widget.passwordResetRedirectUrl,
      );
      return null;
    } catch (error) {
      debugPrint('Email change request failed: $error');
      return profileErrorMessage(
        error,
        fallback: 'Could not request an email change. Please try again.',
      );
    }
  }

  Future<String?> _linkGoogleAccount() async {
    final originalUser = _supabase.auth.currentUser;
    if (originalUser == null) {
      return 'Your Triply session has expired. Sign in again and retry.';
    }

    final originalUserId = originalUser.id;

    try {
      await TriplyGoogleSignIn.ensureInitialized();
      final googleSignIn = GoogleSignIn.instance;

      // Signs out only from the Google SDK, not from Triply/Supabase.
      await googleSignIn.signOut();

      final googleUser = await googleSignIn.authenticate(
        scopeHint: const ['email', 'profile'],
      );

      final authorization =
          await googleUser.authorizationClient.authorizationForScopes(const [
            'email',
            'profile',
          ]) ??
          await googleUser.authorizationClient.authorizeScopes(const [
            'email',
            'profile',
          ]);

      final idToken = googleUser.authentication.idToken;
      if (idToken == null) {
        return 'Google did not provide an ID token. Please try again.';
      }

      final response = await _supabase.auth.linkIdentityWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: authorization.accessToken,
      );

      if (response.user?.id != originalUserId) {
        return 'Google linking did not preserve your Triply account. No existing identity was removed.';
      }

      final identities = await _supabase.auth.getUserIdentities();
      final selectedEmail = googleUser.email.trim().toLowerCase();

      final isLinked = identities.any((identity) {
        if (identity.provider != 'google') return false;

        final email = (identity.identityData?['email'] ?? '')
            .toString()
            .trim()
            .toLowerCase();

        return email == selectedEmail;
      });

      if (!isLinked) {
        return 'The new Google identity could not be verified. Your previous sign-in remains available.';
      }

      if (mounted) setState(() {});
      return null;
    } catch (error) {
      debugPrint('Google identity linking failed: $error');
      return profileErrorMessage(
        error,
        fallback: 'Could not link that Google account. Your existing sign-in remains available.',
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
    return result;
  }

  // ---- Navigation ---------------------------------------------------------

  ProfileIdentity _identity() => ProfileIdentity.fromUser(
    _supabase.auth.currentUser,
    fallbackName: widget.name,
    fallbackEmail: widget.email,
  );

  Future<void> _openSecurity() async {
    await Navigator.of(context).push(
      profileRoute<void>(
        SecurityScreen(
          identity: _identity,
          onSendResetLink: _sendResetLink,
          onChangePassword: _changePassword,
          onChangeEmail: _changeEmail,
          onLinkGoogleAccount: _linkGoogleAccount,
          onDeleteAccount: _deleteAccount,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _handleSignOut() async {
    if (_signingOut) return;
    final feedback = context.feedback;
    setState(() => _signingOut = true);
    final error = await _signOut();
    if (error != null) feedback.error(error);
    if (mounted) setState(() => _signingOut = false);
  }

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final identity = _identity();

    final sections = <Widget>[
      ProfileHeader(
        identity: identity,
        stats: TravelStats.fromTrips(widget.trips),
        isLoadingTrips: widget.isLoadingTrips,
        tripLoadError: widget.tripLoadError,
        onRetryTrips: widget.onRetryTrips,
        isUpdatingPhoto: _updatingPhoto,
        onPhotoTap: _showPhotoOptions,
        onEdit: () => showPersonalDetailsSheet(
          context,
          identity: identity,
          onSave: _saveDetails,
        ),
      ),
      ProfileMenu(
        children: [
          ProfileMenuRow(
            icon: Icons.person_outline_rounded,
            title: 'Personal details',
            onTap: () => showPersonalDetailsSheet(
              context,
              identity: identity,
              onSave: _saveDetails,
            ),
          ),
          ProfileMenuRow(
            icon: Icons.shield_outlined,
            title: 'Sign-in & security',
            onTap: _openSecurity,
          ),
          ProfileMenuRow(
            icon: Icons.support_agent_rounded,
            title: 'Help & support',
            onTap: () => showHelpSheet(context),
          ),
          ProfileMenuRow(
            icon: Icons.info_outline_rounded,
            title: 'Legal & information',
            onTap: () => showLegalSheet(context),
          ),
        ],
      ),
      Center(
        child: TextButton.icon(
          onPressed: _signingOut ? null : _handleSignOut,
          icon: _signingOut
              ? const ProfileSpinner()
              : const Icon(Icons.logout_rounded),
          label: const Text('Sign out'),
        ),
      ),
    ];

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth:
              TriplySpacing.maxContentWidth + 2 * TriplySpacing.pageGutter,
        ),
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(
            TriplySpacing.pageGutter,
            TriplySpacing.sm,
            TriplySpacing.pageGutter,
            TriplySpacing.xl,
          ),
          itemCount: sections.length,
          separatorBuilder: (_, _) => const SizedBox(height: TriplySpacing.md),
          itemBuilder: (context, index) =>
              ProfileReveal(index: index, child: sections[index]),
        ),
      ),
    );
  }
}
