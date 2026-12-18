import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.name,
    required this.email,
    required this.tripCount,
  });

  final String? name;
  final String email;
  final int tripCount;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _supabase = Supabase.instance.client;
  bool _saving = false;

  Map<String, dynamic> get _metadata {
    return Map<String, dynamic>.from(
      _supabase.auth.currentUser?.userMetadata ?? {},
    );
  }

  String _value(String key) => (_metadata[key] ?? '').toString();

  String get _fullName {
    final first = _value('first_name').trim();
    final last = _value('last_name').trim();
    final combined = '$first $last'.trim();

    if (combined.isNotEmpty) return combined;
    if (widget.name?.trim().isNotEmpty == true) return widget.name!.trim();
    return 'Triply User';
  }

  Future<void> _saveMetadata(Map<String, dynamic> updates) async {
    setState(() => _saving = true);

    try {
      final metadata = _metadata..addAll(updates);
      await _supabase.auth.updateUser(UserAttributes(data: metadata));

      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save changes: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editPersonalDetails() async {
    final firstController = TextEditingController(text: _value('first_name'));
    final lastController = TextEditingController(text: _value('last_name'));
    final phoneController = TextEditingController(text: _value('phone'));

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Personal details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: firstController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'First name'),
              ),
              TextField(
                controller: lastController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Last name'),
              ),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone number'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _saveMetadata({
        'first_name': firstController.text.trim(),
        'last_name': lastController.text.trim(),
        'full_name':
            '${firstController.text.trim()} ${lastController.text.trim()}'
                .trim(),
        'phone': phoneController.text.trim(),
      });
    }

    firstController.dispose();
    lastController.dispose();
    phoneController.dispose();
  }

  Future<void> _resetPassword() async {
    try {
      await _supabase.auth.resetPasswordForEmail(widget.email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password reset email sent')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not send reset email: $error')),
      );
    }
  }

  Future<void> _deleteAccount() async {
    debugPrint('TRIPLY DELETE: confirmation requested');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This permanently deletes your Triply account and saved trips. '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final session = _supabase.auth.currentSession;
    if (session == null) {
      debugPrint('TRIPLY DELETE: no active session');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active session. Please sign in again.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    debugPrint('TRIPLY DELETE: testing Flutter connection');

    try {
      final probe = await http
          .get(Uri.parse('http://127.0.0.1:8001/docs'))
          .timeout(const Duration(seconds: 10));

      debugPrint('TRIPLY NETWORK TEST: HTTP ${probe.statusCode}');

      if (probe.statusCode != 200) {
        throw Exception('Backend connectivity test failed.');
      }

      debugPrint('TRIPLY DELETE: sending request');
      final response = await http
          .delete(
            Uri.parse('http://127.0.0.1:8001/account/me'),
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
          )
          .timeout(const Duration(seconds: 20));

      debugPrint('TRIPLY DELETE: HTTP ${response.statusCode}');
      debugPrint('TRIPLY DELETE: response ${response.body}');

      if (response.statusCode != 200) {
        throw Exception(
          'Server returned ${response.statusCode}: ${response.body}',
        );
      }

      debugPrint('TRIPLY DELETE: server confirmed deletion');

      await _supabase.auth.signOut(scope: SignOutScope.local);
      debugPrint('TRIPLY DELETE: local sign-out complete');
    } catch (error, stackTrace) {
      debugPrint('TRIPLY DELETE ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete account: $error'),
          duration: const Duration(seconds: 8),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signOut() async {
    try {
      await _supabase.auth.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not sign out: $error')));
    }
  }

  Widget _section(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10, top: 22),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF263653),
            ),
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE8ECF2)),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _item({
    required IconData icon,
    required String title,
    String? value,
    VoidCallback? onTap,
    bool showArrow = true,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      leading: Icon(icon, color: const Color(0xFF526783)),
      title: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF263653),
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      subtitle: value == null || value.isEmpty
          ? null
          : Text(value, style: const TextStyle(color: Color(0xFF77849A))),
      trailing: showArrow
          ? const Icon(Icons.chevron_right, color: Color(0xFF9AA5B5))
          : null,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider =
        (_supabase.auth.currentUser?.appMetadata['provider'] ?? 'email')
            .toString();

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
          children: [
            const SizedBox(height: 8),
            Center(
              child: CircleAvatar(
                radius: 42,
                backgroundColor: const Color(0xFFDCEBFA),
                child: Text(
                  _fullName == 'Triply User'
                      ? 'T'
                      : _fullName.trim().substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF263653),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _fullName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Color(0xFF263653),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              widget.email,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF77849A)),
            ),
            const SizedBox(height: 5),
            Text(
              '${provider == 'google' ? 'Google' : 'Email'} account',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xFF8B96A7)),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: _statCard(
                    value: widget.tripCount.toString(),
                    label: 'Total trips',
                  ),
                ),
              ],
            ),
            _section('Personal information', [
              _item(
                icon: Icons.person_outline,
                title: 'Personal details',
                value: 'Name and phone number',
                onTap: _editPersonalDetails,
              ),
              const Divider(height: 1, indent: 56),
              _item(
                icon: Icons.email_outlined,
                title: 'Email address',
                value: widget.email,
                showArrow: false,
              ),
            ]),
            _section('Account and security', [
              _item(
                icon: Icons.lock_outline,
                title: 'Reset password',
                value: 'Send a reset link to your email',
                onTap: _resetPassword,
              ),
              const Divider(height: 1, indent: 56),
              _item(
                icon: Icons.delete_forever_outlined,
                title: 'Delete account',
                value: 'Permanently delete your account and trips',
                onTap: _deleteAccount,
              ),
              const Divider(height: 1, indent: 56),
              _item(
                icon: Icons.logout,
                title: 'Sign out',
                onTap: _signOut,
                showArrow: false,
              ),
            ]),
            const SizedBox(height: 24),
            const Center(
              child: Text(
                'Triply',
                style: TextStyle(
                  color: Color(0xFF9AA5B5),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (_saving)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }

  Widget _statCard({required String value, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8ECF2)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Color(0xFF263653),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF77849A)),
          ),
        ],
      ),
    );
  }
}
