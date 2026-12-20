import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/triply_tokens.dart';
import 'group_service.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _service = GroupService();
  List<Map<String, dynamic>> _groups = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final groups = await _service.getGroups();
      if (mounted) setState(() => _groups = groups);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createGroup() async {
    final name = TextEditingController();
    final description = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create a group'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Group name',
                hintText: 'e.g. Family',
              ),
            ),
            TextField(
              controller: description,
              maxLength: 500,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isNotEmpty) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (result != true) return;

    try {
      await _service.createGroup(name.text, description.text);
      await _load();
      if (mounted) _message('Group created');
    } catch (e) {
      if (mounted) _message('Could not create group: $e');
    } finally {
      name.dispose();
      description.dispose();
    }
  }

  Future<void> _acceptInvitation() async {
    final token = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Join a group'),
        content: TextField(
          controller: token,
          decoration: const InputDecoration(
            labelText: 'Invitation code',
            hintText: 'Paste the code you received',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (token.text.trim().isNotEmpty) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Join'),
          ),
        ],
      ),
    );

    if (result != true) {
      token.dispose();
      return;
    }

    try {
      await _service.acceptInvitation(token.text);
      await _load();
      if (mounted) _message('You joined the group');
    } catch (e) {
      if (mounted) _message('Could not join group: $e');
    } finally {
      token.dispose();
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Your groups',
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    color: TriplyColors.navy,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Join with invitation code',
                onPressed: _acceptInvitation,
                icon: const Icon(Icons.group_add_outlined),
              ),
              IconButton(
                tooltip: 'Create group',
                onPressed: _createGroup,
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Keep your family and travel circles connected.',
            style: TextStyle(color: TriplyColors.inkMuted, fontSize: 14),
          ),
          const SizedBox(height: 22),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            _StateMessage(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load groups',
              detail: _error!,
              action: 'Try again',
              onTap: _load,
            )
          else if (_groups.isEmpty)
            _StateMessage(
              icon: Icons.groups_2_outlined,
              title: 'No groups yet',
              detail: 'Create a group for your family or join one with an invitation code.',
              action: 'Create your first group',
              onTap: _createGroup,
            )
          else
            ..._groups.map(
              (group) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _GroupCard(
                  group: group,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => GroupDetailScreen(group: group),
                      ),
                    );
                    _load();
                  },
                ),
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _createGroup,
            icon: const Icon(Icons.add),
            label: const Text('Create a group'),
          ),
        ],
      ),
    );
  }
}

class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({required this.group, super.key});

  final Map<String, dynamic> group;

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  final _service = GroupService();
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _invitations = [];
  bool _loading = true;
  String? _error;

  String get _groupId => widget.group['id'].toString();
  String get _currentUserId => _serviceUserId;

  String get _serviceUserId => SupabaseUser.currentId;

  String get _myRole {
    final member = _members.where(
      (m) => m['user_id'].toString() == _currentUserId,
    );
    return member.isEmpty ? 'member' : member.first['role'].toString();
  }

  bool get _isAdmin => _myRole == 'owner' || _myRole == 'admin';
  bool get _isOwner => _myRole == 'owner';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final members = await _service.getMembers(_groupId);
      final invitations = _isAdminFor(members)
          ? await _service.getInvitations(_groupId)
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _members = members;
        _invitations = invitations;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isAdminFor(List<Map<String, dynamic>> members) {
    final member = members.where(
      (m) => m['user_id'].toString() == _currentUserId,
    );
    return member.isNotEmpty &&
        ['owner', 'admin'].contains(member.first['role']);
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _invite() async {
    final email = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Invite someone'),
        content: TextField(
          controller: email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Their email address'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (email.text.trim().contains('@')) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Create invitation'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      email.dispose();
      return;
    }

    try {
      final token = await _service.inviteMember(_groupId, email.text);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Invitation code created'),
          content: SelectableText(
            'Share this code securely with ${email.text.trim()}.\n\n'
            '$token\n\n'
            'They must sign in using that confirmed email address and enter this code under Groups.',
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: token));
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Copy code'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      await _load();
    } catch (e) {
      if (mounted) _message('Could not create invitation: $e');
    } finally {
      email.dispose();
    }
  }

  Future<void> _memberAction(Map<String, dynamic> member) async {
    final userId = member['user_id'].toString();
    final role = member['role'].toString();
    final isSelf = userId == _currentUserId;
    final isTargetAdmin = role == 'admin' || role == 'owner';

    if (!_isOwner && (isTargetAdmin || isSelf)) {
      if (isSelf && role == 'member') {
        await _confirmMemberRemoval(userId, 'Leave this group?');
      }
      return;
    }

    if (!_isOwner && role != 'member') return;
    if (_isOwner && role == 'owner') return;

    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            if (_isOwner && role == 'member')
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: const Text('Make admin'),
                onTap: () => Navigator.pop(context, 'admin'),
              ),
            if (_isOwner && role == 'admin')
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Remove admin role'),
                onTap: () => Navigator.pop(context, 'member'),
              ),
            if (_isOwner && !isSelf)
              ListTile(
                leading: const Icon(Icons.workspace_premium_outlined),
                title: const Text('Transfer ownership'),
                onTap: () => Navigator.pop(context, 'transfer'),
              ),
            if (!isTargetAdmin)
              ListTile(
                leading: const Icon(Icons.person_remove_outlined),
                title: const Text('Remove from group'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );

    if (action == null) return;

    try {
      if (action == 'admin' || action == 'member') {
        await _service.setAdmin(_groupId, userId, action == 'admin');
      } else if (action == 'remove') {
        await _service.removeMember(_groupId, userId);
      } else if (action == 'transfer') {
        final confirm = await _confirm(
          'Transfer ownership?',
          'You will become an admin. This action cannot be undone by you alone.',
        );
        if (confirm) {
          await _service.transferOwnership(_groupId, userId);
        } else {
          return;
        }
      }
      await _load();
    } catch (e) {
      if (mounted) _message('Action failed: $e');
    }
  }

  Future<void> _confirmMemberRemoval(String userId, String title) async {
    if (!await _confirm(title, 'You will lose access to this group.')) return;
    try {
      await _service.removeMember(_groupId, userId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _message('Could not leave group: $e');
    }
  }

  Future<bool> _confirm(String title, String detail) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(detail),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Confirm'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _groupMenu(String action) async {
    try {
      if (action == 'edit') {
        final name = TextEditingController(text: widget.group['name']);
        final description = TextEditingController(
          text: widget.group['description']?.toString() ?? '',
        );
        final save = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Edit group'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                TextField(
                  controller: description,
                  maxLength: 500,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(context, name.text.trim().isNotEmpty),
                child: const Text('Save'),
              ),
            ],
          ),
        );
        if (save == true) {
          await _service.updateGroup(_groupId, name.text, description.text);
          if (mounted) setState(() {});
        }
        name.dispose();
        description.dispose();
      } else if (action == 'delete') {
        if (await _confirm(
          'Delete this group?',
          'This removes the group and its membership. It does not delete anyone’s account or trips.',
        )) {
          await _service.deleteGroup(_groupId);
          if (mounted) Navigator.pop(context);
        }
      } else if (action == 'leave') {
        await _confirmMemberRemoval(_currentUserId, 'Leave this group?');
      }
    } catch (e) {
      if (mounted) _message('Action failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TriplyColors.canvas,
      appBar: AppBar(
        backgroundColor: TriplyColors.canvas,
        title: Text(
          widget.group['name'].toString(),
          style: const TextStyle(
            color: TriplyColors.navy,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (_isAdmin)
            IconButton(
              tooltip: 'Invite member',
              onPressed: _invite,
              icon: const Icon(Icons.person_add_alt_1),
            ),
          PopupMenuButton<String>(
            onSelected: _groupMenu,
            itemBuilder: (context) => [
              if (_isOwner)
                const PopupMenuItem(value: 'edit', child: Text('Edit group')),
              if (_isOwner)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete group'),
                ),
              if (!_isOwner)
                const PopupMenuItem(value: 'leave', child: Text('Leave group')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: Text('Could not load group: $_error'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    widget.group['description']?.toString().isNotEmpty == true
                        ? widget.group['description'].toString()
                        : 'Your private group on Triply.',
                    style: const TextStyle(
                      color: TriplyColors.inkMuted,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Members',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: TriplyColors.navy,
                          ),
                        ),
                      ),
                      Text(
                        '${_members.length}',
                        style: const TextStyle(color: TriplyColors.inkMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ..._members.map(
                    (member) => _MemberTile(
                      member: member,
                      isSelf: member['user_id'].toString() == _currentUserId,
                      canManage: _isAdmin,
                      onTap: () => _memberAction(member),
                    ),
                  ),
                  if (_isAdmin) ...[
                    const SizedBox(height: 28),
                    const Text(
                      'Invitations',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: TriplyColors.navy,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_invitations.isEmpty)
                      const Text(
                        'No invitations yet.',
                        style: TextStyle(color: TriplyColors.inkMuted),
                      ),
                    ..._invitations.map((invitation) {
                      final pending =
                          invitation['invitation_status'] == 'pending';
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.mail_outline),
                          title: Text(invitation['invited_email'].toString()),
                          subtitle: Text(
                            invitation['invitation_status'].toString(),
                          ),
                          trailing: pending
                              ? IconButton(
                                  tooltip: 'Revoke invitation',
                                  icon: const Icon(Icons.close),
                                  onPressed: () async {
                                    try {
                                      await _service.revokeInvitation(
                                        invitation['invitation_id'].toString(),
                                      );
                                      await _load();
                                    } catch (e) {
                                      _message('Could not revoke: $e');
                                    }
                                  },
                                )
                              : null,
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.onTap});

  final Map<String, dynamic> group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: TriplyColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: TriplyColors.divider),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 12,
        ),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: TriplyColors.skyTint,
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.groups_2_rounded, color: TriplyColors.navy),
        ),
        title: Text(
          group['name'].toString(),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: TriplyColors.navy,
          ),
        ),
        subtitle: Text(
          group['description']?.toString().isNotEmpty == true
              ? group['description'].toString()
              : 'Private group',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.member,
    required this.isSelf,
    required this.canManage,
    required this.onTap,
  });

  final Map<String, dynamic> member;
  final bool isSelf;
  final bool canManage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = member['display_name']?.toString() ?? 'Triply member';
    final role = member['role'].toString();
    final avatar = member['avatar_url']?.toString();

    return Card(
      elevation: 0,
      color: TriplyColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: TriplyColors.divider),
      ),
      child: ListTile(
        onTap: canManage ? onTap : null,
        leading: CircleAvatar(
          backgroundColor: TriplyColors.skyTint,
          foregroundImage: avatar != null && avatar.isNotEmpty
              ? NetworkImage(avatar)
              : null,
          child: avatar == null || avatar.isEmpty
              ? const Icon(Icons.person_outline, color: TriplyColors.navy)
              : null,
        ),
        title: Text(
          isSelf ? '$name (You)' : name,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: TriplyColors.navy,
          ),
        ),
        subtitle: Text(role[0].toUpperCase() + role.substring(1)),
        trailing: canManage && role != 'owner'
            ? const Icon(Icons.more_horiz)
            : null,
      ),
    );
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.icon,
    required this.title,
    required this.detail,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        children: [
          Icon(icon, size: 42, color: TriplyColors.skyDeep),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: TriplyColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(color: TriplyColors.inkMuted),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: onTap, child: Text(action)),
        ],
      ),
    );
  }
}

class SupabaseUser {
  static String get currentId => Supabase.instance.client.auth.currentUser!.id;
}
