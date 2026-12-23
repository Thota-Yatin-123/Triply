import 'package:material_ui/material_ui.dart';

import '../../../core/common/triply_feedback.dart';
import '../../../core/config/triply_config.dart';
import '../../../core/theme/triply_tokens.dart';
import '../profile_helpers.dart';
import '../support/support_screen.dart';
import 'profile_common.dart';

/// Resolves to 'change', 'remove' or null.
Future<String?> showPhotoSheet(BuildContext context, {required bool hasPhoto}) {
  return showProfileSheet<String>(
    context,
    child: Builder(
      builder: (sheet) => ProfileSheetBody(
        title: 'Profile photo',
        children: [
          ProfileMenu(
            children: [
              ProfileMenuRow(
                icon: Icons.photo_library_outlined,
                title: hasPhoto ? 'Change photo' : 'Choose photo',
                onTap: () => Navigator.pop(sheet, 'change'),
              ),
              if (hasPhoto)
                ProfileMenuRow(
                  icon: Icons.delete_outline_rounded,
                  title: 'Remove photo',
                  danger: true,
                  onTap: () => Navigator.pop(sheet, 'remove'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> _open(BuildContext context, Uri uri) async {
  final feedback = context.feedback;
  if (!await openExternalLink(uri)) feedback.error('Could not open that link.');
}

/// External link row; disabled when the link is not configured.
Widget _linkRow(BuildContext context, IconData icon, String title, Uri? uri) {
  return ProfileMenuRow(
    icon: icon,
    title: title,
    value: uri == null ? 'Not configured yet' : null,
    trailing: uri == null
        ? null
        : const Icon(Icons.open_in_new_rounded, size: TriplyIconSize.sm),
    onTap: uri == null ? null : () => _open(context, uri),
  );
}

Future<void> showHelpSheet(BuildContext context) async {
  final openTickets = await showProfileSheet<bool>(
    context,
    child: Builder(
      builder: (sheet) => ProfileSheetBody(
        title: 'Help & support',
        children: [
          ProfileMenu(
            children: [
              ProfileMenuRow(
                icon: Icons.confirmation_number_outlined,
                title: 'Support tickets',
                onTap: () => Navigator.pop(sheet, true),
              ),
              _linkRow(
                sheet,
                Icons.mail_outline_rounded,
                'Contact support',
                TriplyConfig.supportUri,
              ),
            ],
          ),
        ],
      ),
    ),
  );
  if (openTickets == true && context.mounted) {
    await Navigator.of(context).push(profileRoute<void>(const SupportScreen()));
  }
}

Future<void> showLegalSheet(BuildContext context) {
  return showProfileSheet<void>(
    context,
    child: Builder(
      builder: (sheet) => ProfileSheetBody(
        title: 'Legal & information',
        children: [
          ProfileMenu(
            children: [
              _linkRow(
                sheet,
                Icons.privacy_tip_outlined,
                'Privacy Policy',
                TriplyConfig.privacyPolicyUri,
              ),
              _linkRow(
                sheet,
                Icons.description_outlined,
                'Terms & Conditions',
                TriplyConfig.termsOfServiceUri,
              ),
              _linkRow(
                sheet,
                Icons.delete_outline_rounded,
                'Account Deletion Information',
                TriplyConfig.deletionPolicyUri,
              ),
            ],
          ),
          const SizedBox(height: TriplySpacing.md),
          Text(
            '${TriplyConfig.appName} ${TriplyConfig.versionLabel}',
            textAlign: TextAlign.center,
            style: TriplyType.caption,
          ),
        ],
      ),
    ),
  );
}
