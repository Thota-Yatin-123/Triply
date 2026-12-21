import 'package:material_ui/material_ui.dart';

import '../../../core/config/triply_config.dart';
import '../../../core/theme/triply_tokens.dart';
import '../profile_helpers.dart';
import 'profile_common.dart';

/// Compact About block. Links come from [TriplyConfig]; any that are not
/// configured are shown as "Not configured yet" and are not tappable.
class AboutSection extends StatefulWidget {
  const AboutSection({super.key});

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  ProfileMessage? _message;

  Future<void> _open(Uri uri) async {
    setState(() => _message = null);
    final ok = await openExternalLink(uri);
    if (!ok && mounted) {
      setState(
        () => _message = ProfileMessage.error('Could not open that link.'),
      );
    }
  }

  Widget _linkRow(
    IconData icon,
    String title,
    Uri? uri,
    String configuredHint,
  ) {
    return ProfileRow(
      icon: icon,
      title: title,
      subtitle: uri == null ? 'Not configured yet' : configuredHint,
      trailing: uri == null
          ? null
          : const Icon(Icons.open_in_new_rounded, size: TriplyIconSize.sm),
      onTap: uri == null ? null : () => _open(uri),
    );
  }

  @override
  Widget build(BuildContext context) {
    final support = TriplyConfig.supportUri;
    final supportHint = support?.scheme == 'mailto'
        ? 'Email ${support!.path}'
        : 'Get help with Triply';

    return ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ProfileSectionTitle(
            title: 'About Triply',
            icon: Icons.info_outline_rounded,
          ),
          const SizedBox(height: TriplySpacing.xs),
          ProfileRow(
            icon: Icons.flight_takeoff_rounded,
            title: TriplyConfig.appName,
            subtitle: TriplyConfig.versionLabel,
          ),
          const Divider(),
          _linkRow(
            Icons.privacy_tip_outlined,
            'Privacy policy',
            TriplyConfig.privacyPolicyUri,
            'How we handle your data',
          ),
          const Divider(),
          _linkRow(
            Icons.description_outlined,
            'Terms of service',
            TriplyConfig.termsOfServiceUri,
            'The rules for using Triply',
          ),
          const Divider(),
          _linkRow(
            Icons.delete_outline_rounded,
            'Account deletion policy',
            TriplyConfig.deletionPolicyUri,
            'How to request account and data deletion',
          ),
          const Divider(),
          _linkRow(
            Icons.support_agent_rounded,
            'Contact support',
            support,
            supportHint,
          ),
          ProfileNoticeSlot(
            message: _message,
            onDismissed: () => setState(() => _message = null),
          ),
        ],
      ),
    );
  }
}
