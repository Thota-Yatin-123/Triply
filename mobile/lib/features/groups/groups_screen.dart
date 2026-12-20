import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/triply_tokens.dart';
import 'group_member_profile_screen.dart';
import 'group_service.dart';
import 'group_widgets.dart';

// ===========================================================================
// Groups list (the Groups tab)
// ===========================================================================

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _service = GroupService();
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _incomingInvitations = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// [silent] refreshes in the background without swapping the list for a
  /// loading state, so returning from a group never flashes.
  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final groups = await _service.getGroups();
      List<Map<String, dynamic>> incoming = [];
      try {
        incoming = await _service.getMyInvitations();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _incomingInvitations = incoming;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent || _groups.isEmpty) {
        setState(() => _error = groupErrorText(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respondToIncoming(
    Map<String, dynamic> invitation,
    bool accept,
  ) async {
    final id = invitation['invitation_id'].toString();
    try {
      if (accept) {
        await _service.acceptTriplyInvitation(id);
      } else {
        await _service.declineTriplyInvitation(id);
      }
      await _load(silent: true);
      if (mounted) {
        showGroupSnack(
          context,
          accept ? 'You joined the group' : 'Invitation declined',
        );
      }
    } catch (e) {
      if (mounted) {
        showGroupSnack(
          context,
          'Could not respond: ${groupErrorText(e)}',
          error: true,
        );
      }
    }
  }

  Widget _incomingInvitationSection() {
    if (_incomingInvitations.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupSectionHeader(
          title: 'Group invitations',
          subtitle: 'Invitations sent to your Triply account.',
          trailing: GroupChip(label: '${_incomingInvitations.length}'),
        ),
        GroupSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < _incomingInvitations.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _incomingInvitations[i]['group_name']?.toString() ??
                            'Triply group',
                        style: TriplyType.title,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Invited by ${_incomingInvitations[i]['invited_by_name'] ?? 'a group member'}',
                        style: TriplyType.bodySm.copyWith(
                          color: TriplyColors.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () => _respondToIncoming(
                                _incomingInvitations[i],
                                true,
                              ),
                              child: const Text('Accept'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _respondToIncoming(
                                _incomingInvitations[i],
                                false,
                              ),
                              child: const Text('Decline'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: TriplySpacing.lg),
      ],
    );
  }

  Future<void> _createGroup() async {
    final created = await showGroupFormSheet(
      context,
      icon: Icons.group_add_rounded,
      title: 'Create a group',
      subtitle: 'Groups are private. Only people you invite can join.',
      submitLabel: 'Create group',
      fields: const [
        GroupFieldSpec(
          label: 'Group name',
          hint: 'e.g. Family',
          maxLength: 80,
          required: true,
          requiredMessage: 'Give your group a name',
          capitalization: TextCapitalization.words,
        ),
        GroupFieldSpec(
          label: 'Description (optional)',
          maxLength: 500,
          maxLines: 3,
          capitalization: TextCapitalization.sentences,
        ),
      ],
      onSubmit: (values) async {
        await _service.createGroup(values[0], values[1]);
      },
    );
    if (!created || !mounted) return;
    await _load(silent: true);
    if (mounted) showGroupSnack(context, 'Group created');
  }

  Future<void> _openGroup(Map<String, dynamic> group) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => GroupDetailScreen(group: group)),
    );
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: groupPagePadding(context, top: 4, bottom: 24),
        children: _children(),
      ),
    );
  }

  List<Widget> _children() {
    if (_loading && _groups.isEmpty) {
      return [
        const _GroupsIntro(),
        const SizedBox(height: TriplySpacing.lg),
        const GroupSkeletonList(count: 3, height: 92),
      ];
    }

    if (_error != null && _groups.isEmpty) {
      return [
        GroupStatePanel(
          icon: Icons.cloud_off_outlined,
          title: 'Couldn’t load your groups',
          message: _error!,
          primaryLabel: 'Try again',
          onPrimary: _load,
          isError: true,
        ),
      ];
    }

    if (_groups.isEmpty) {
      return [
        const _GroupsIntro(),
        const SizedBox(height: TriplySpacing.lg),
        _incomingInvitationSection(),
        GroupStatePanel(
          icon: Icons.groups_2_outlined,
          title: 'No groups yet',
          message:
              'Create a private group for your family or travel circle, '
              'then invite members to join.',
          primaryLabel: 'Create a group',
          onPrimary: _createGroup,
        ),
      ];
    }

    final me = SupabaseUser.currentId;
    return [
      const _GroupsIntro(),
      const SizedBox(height: TriplySpacing.lg),
      _incomingInvitationSection(),
      const SizedBox(height: TriplySpacing.md),
      GroupSectionHeader(
        title: 'Your groups',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_groups.length}',
              style: TriplyType.label.copyWith(color: TriplyColors.inkMuted),
            ),
            const SizedBox(width: TriplySpacing.sm),
            TextButton.icon(
              onPressed: _createGroup,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Create'),
            ),
          ],
        ),
      ),
      for (final group in _groups)
        Padding(
          padding: const EdgeInsets.only(bottom: TriplySpacing.sm),
          child: _GroupCard(
            group: group,
            isOwner: group['owner_id']?.toString() == me,
            onTap: () => _openGroup(group),
          ),
        ),
    ];
  }
}

class _GroupsIntro extends StatelessWidget {
  const _GroupsIntro();

  @override
  Widget build(BuildContext context) {
    return Text(
      'Private circles for family and travel companions. Each group is '
      'separate: what you share in one is never shared with another.',
      style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.isOwner,
    required this.onTap,
  });

  final Map<String, dynamic> group;
  final bool isOwner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = group['name'].toString();
    final description = group['description']?.toString() ?? '';
    final created = formatGroupDate(group['created_at']);

    return GroupSurface(
      raised: true,
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          GroupAvatar(
            name: name,
            seed: group['id'].toString(),
            imagePath: group['image_path']?.toString(),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TriplyType.title,
                      ),
                    ),
                    if (isOwner) ...[
                      const SizedBox(width: 8),
                      const RoleChip(role: 'owner'),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  description.isNotEmpty
                      ? description
                      : (created.isNotEmpty
                            ? 'Created $created'
                            : 'Private group'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TriplyType.bodySm.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, color: TriplyColors.inkFaint),
        ],
      ),
    );
  }
}

// ===========================================================================
// Group detail
// ===========================================================================

class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({required this.group, super.key});

  final Map<String, dynamic> group;

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  final _service = GroupService();
  late final Map<String, dynamic> _group = Map<String, dynamic>.from(
    widget.group,
  );
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _invitations = [];
  bool _loading = true;
  String? _error;
  int _selectedTab = 0;

  String get _groupId => _group['id'].toString();
  String get _groupName => _group['name'].toString();
  String get _currentUserId => SupabaseUser.currentId;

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

  bool _isAdminFor(List<Map<String, dynamic>> members) {
    final member = members.where(
      (m) => m['user_id'].toString() == _currentUserId,
    );
    return member.isNotEmpty &&
        ['owner', 'admin'].contains(member.first['role']);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final members = await _service.getMembers(_groupId);
      final invitations = _isAdminFor(members)
          ? await _service.getInvitations(_groupId)
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _members = members;
        _invitations = invitations;
        _error = null;
      });
    } catch (e) {
      if (mounted && (!silent || _members.isEmpty)) {
        setState(() => _error = groupErrorText(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  Future<void> _invite() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: TriplyColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _GroupInvitationManager(
        service: _service,
        groupId: _groupId,
        groupName: _groupName,
        initialInvitations: _invitations,
        onChanged: () => _load(silent: true),
      ),
    );
    if (mounted) await _load(silent: true);
  }

  Future<void> _pickGroupPhoto() async {
    if (!_isOwner) return;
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
        showGroupSnack(context, 'Choose a JPG, PNG or WebP image', error: true);
        return;
      }
      final contentType = extension == 'png'
          ? 'image/png'
          : extension == 'webp'
          ? 'image/webp'
          : 'image/jpeg';
      final oldPath = _group['image_path']?.toString();
      final path = await _service.uploadGroupPhoto(
        _groupId,
        await picked.readAsBytes(),
        extension == 'jpeg' ? 'jpg' : extension,
        contentType,
      );
      if (!mounted) return;
      setState(() => _group['image_path'] = path);
      if (oldPath != null && oldPath != path) {
        await Supabase.instance.client.storage.from('group-photos').remove([
          oldPath,
        ]);
      }
      if (mounted) showGroupSnack(context, 'Group photo updated');
    } catch (e) {
      if (mounted) {
        showGroupSnack(
          context,
          'Could not update photo: ${groupErrorText(e)}',
          error: true,
        );
      }
    }
  }

  Future<void> _removeGroupPhoto() async {
    if (!_isOwner) return;
    final oldPath = _group['image_path']?.toString();
    if (oldPath == null || oldPath.isEmpty) return;
    final confirmed = await showGroupConfirm(
      context,
      title: 'Remove group photo?',
      message: 'The group will return to its initials avatar.',
      confirmLabel: 'Remove photo',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _service.removeGroupPhoto(_groupId, oldPath);
      if (mounted) {
        setState(() => _group['image_path'] = null);
        showGroupSnack(context, 'Group photo removed');
      }
    } catch (e) {
      if (mounted) {
        showGroupSnack(
          context,
          'Could not remove photo: ${groupErrorText(e)}',
          error: true,
        );
      }
    }
  }

  Future<void> _editGroup() async {
    var newName = _groupName;
    var newDescription = '';
    final saved = await showGroupFormSheet(
      context,
      icon: Icons.edit_outlined,
      title: 'Edit group',
      submitLabel: 'Save changes',
      fields: [
        GroupFieldSpec(
          label: 'Group name',
          initial: _groupName,
          maxLength: 80,
          required: true,
          requiredMessage: 'Give your group a name',
          capitalization: TextCapitalization.words,
        ),
        GroupFieldSpec(
          label: 'Description (optional)',
          initial: _group['description']?.toString() ?? '',
          maxLength: 500,
          maxLines: 3,
          capitalization: TextCapitalization.sentences,
        ),
      ],
      onSubmit: (values) async {
        await _service.updateGroup(_groupId, values[0], values[1]);
        newName = values[0];
        newDescription = values[1];
      },
    );
    if (!saved || !mounted) return;
    setState(() {
      _group['name'] = newName;
      _group['description'] = newDescription.isEmpty ? null : newDescription;
    });
    showGroupSnack(context, 'Group updated');
  }

  Future<void> _deleteGroup() async {
    final confirmed = await showGroupConfirm(
      context,
      title: 'Delete “$_groupName”?',
      message:
          'This removes the group and its membership for everyone. It does '
          'not delete anyone’s account or trips. This can’t be undone.',
      confirmLabel: 'Delete group',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _service.deleteGroup(_groupId);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        showGroupSnack(
          context,
          'Could not delete group: ${groupErrorText(e)}',
          error: true,
        );
      }
    }
  }

  Future<void> _leaveGroup() async {
    final confirmed = await showGroupConfirm(
      context,
      title: 'Leave this group?',
      message:
          'You’ll lose access to $_groupName and its members. To rejoin, an '
          'admin will need to invite you again.',
      confirmLabel: 'Leave group',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _service.leaveGroup(_groupId);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        showGroupSnack(
          context,
          'Could not leave group: ${groupErrorText(e)}',
          error: true,
        );
      }
    }
  }

  Future<void> _groupMenu(String action) async {
    switch (action) {
      case 'delete':
        await _deleteGroup();
      case 'leave':
        await _leaveGroup();
    }
  }

  /// The actions the current person may take on [member]. The rules mirror
  /// what the backend enforces: only the owner manages admins and ownership,
  /// and admins may remove regular members.
  List<GroupAction> _actionsFor(Map<String, dynamic> member) {
    final userId = member['user_id'].toString();
    final role = member['role'].toString();
    if (userId == _currentUserId) return const [];

    const remove = GroupAction(
      value: 'remove',
      icon: Icons.person_remove_outlined,
      label: 'Remove from group',
      description: 'They’ll lose access to this group.',
      destructive: true,
    );
    const transfer = GroupAction(
      value: 'transfer',
      icon: Icons.workspace_premium_outlined,
      label: 'Transfer ownership',
      description: 'They become the owner and you become an admin.',
    );

    if (_isOwner) {
      if (role == 'member') {
        return const [
          GroupAction(
            value: 'admin',
            icon: Icons.admin_panel_settings_outlined,
            label: 'Make admin',
            description: 'Admins can invite and remove members.',
          ),
          transfer,
          remove,
        ];
      }
      if (role == 'admin') {
        return const [
          GroupAction(
            value: 'member',
            icon: Icons.person_outline_rounded,
            label: 'Remove admin role',
            description: 'They’ll become a regular member.',
          ),
          transfer,
        ];
      }
      return const [];
    }
    if (_isAdmin && role == 'member') return const [remove];
    return const [];
  }

  Future<void> _manageMember(Map<String, dynamic> member) async {
    final actions = _actionsFor(member);
    if (actions.isEmpty) return;
    final userId = member['user_id'].toString();
    final name = member['display_name']?.toString() ?? 'Triply member';

    final action = await showGroupActionSheet(
      context,
      title: name,
      subtitle: groupRoleLabel(member['role'].toString()),
      actions: actions,
    );
    if (action == null || !mounted) return;

    try {
      String message;
      switch (action) {
        case 'admin':
          await _service.setAdmin(_groupId, userId, true);
          message = '$name is now an admin';
        case 'member':
          await _service.setAdmin(_groupId, userId, false);
          message = '$name is no longer an admin';
        case 'transfer':
          final ok = await showGroupConfirm(
            context,
            title: 'Transfer ownership to $name?',
            message:
                'They’ll become the owner and you’ll become an admin. You '
                'can’t undo this yourself; only the new owner can transfer '
                'ownership again.',
            confirmLabel: 'Transfer ownership',
          );
          if (!ok || !mounted) return;
          await _service.transferOwnership(_groupId, userId);
          message = '$name is now the owner';
        case 'remove':
          final ok = await showGroupConfirm(
            context,
            title: 'Remove $name?',
            message: '$name will lose access to $_groupName.',
            confirmLabel: 'Remove',
            destructive: true,
          );
          if (!ok || !mounted) return;
          await _service.removeMember(_groupId, userId);
          message = '$name was removed';
        default:
          return;
      }
      await _load(silent: true);
      if (mounted) showGroupSnack(context, message);
    } catch (e) {
      if (mounted) {
        showGroupSnack(
          context,
          'Action failed: ${groupErrorText(e)}',
          error: true,
        );
      }
    }
  }

  Future<void> _openProfile(Map<String, dynamic> member) async {
    final userId = member['user_id'].toString();
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => GroupMemberProfileScreen(
          groupId: _groupId,
          memberId: userId,
          memberName: member['display_name']?.toString() ?? 'Triply member',
          isSelf: false,
          groupName: _groupName,
          role: member['role']?.toString(),
          avatarUrl: member['avatar_url']?.toString(),
        ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  List<Map<String, dynamic>> get _sortedMembers {
    int rank(Map<String, dynamic> m) {
      switch (m['role'].toString()) {
        case 'owner':
          return 0;
        case 'admin':
          return 1;
        default:
          return 2;
      }
    }

    String name(Map<String, dynamic> m) =>
        (m['display_name']?.toString() ?? '').toLowerCase();

    return [..._members]..sort((a, b) {
      final byRole = rank(a).compareTo(rank(b));
      return byRole != 0 ? byRole : name(a).compareTo(name(b));
    });
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, {
    bool destructive = false,
    bool enabled = true,
    String? note,
  }) {
    final color = !enabled
        ? TriplyColors.inkFaint
        : destructive
        ? TriplyColors.fieldError
        : TriplyColors.ink;
    return PopupMenuItem<String>(
      value: value,
      enabled: enabled,
      child: Row(
        children: [
          Icon(icon, size: TriplyIconSize.md, color: color),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TriplyType.label.copyWith(color: color)),
                if (note != null) Text(note, style: TriplyType.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TriplyColors.canvas,
      appBar: AppBar(
        title: const Text('Group'),
        actions: [
          if (!_loading && _error == null && _isAdmin)
            IconButton(
              tooltip: 'Invitations',
              onPressed: _invite,
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
          if (!_loading && _error == null)
            PopupMenuButton<String>(
              tooltip: 'Group options',
              icon: const Icon(Icons.more_horiz_rounded),
              color: TriplyColors.surface,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: TriplyRadii.controlRadius,
              ),
              onSelected: _groupMenu,
              itemBuilder: (context) => [
                if (_isOwner) ...[
                  _menuItem(
                    'leave',
                    Icons.logout_rounded,
                    'Leave group',
                    enabled: false,
                    note: 'Transfer ownership first',
                  ),
                  _menuItem(
                    'delete',
                    Icons.delete_outline_rounded,
                    'Delete group',
                    destructive: true,
                  ),
                ] else
                  _menuItem(
                    'leave',
                    Icons.logout_rounded,
                    'Leave group',
                    destructive: true,
                  ),
              ],
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final padding = groupPagePadding(context, top: 4, bottom: 40);

    if (_loading) {
      return ListView(
        padding: padding,
        children: const [
          GroupSkeleton(height: 168, radius: TriplyRadii.card),
          SizedBox(height: TriplySpacing.lg),
          GroupSkeletonList(count: 3, height: 68),
        ],
      );
    }

    if (_error != null) {
      return ListView(
        padding: padding,
        children: [
          GroupStatePanel(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn’t load this group',
            message: _error!,
            primaryLabel: 'Try again',
            onPrimary: _load,
            isError: true,
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: [
          _hero(),
          const SizedBox(height: TriplySpacing.lg),
          _groupTabs(),
          const SizedBox(height: TriplySpacing.lg),
          if (_selectedTab == 0)
            _membersSection()
          else if (_selectedTab == 1)
            _calendarSection()
          else if (_selectedTab == 2)
            _tripsSection()
          else if (_selectedTab == 3)
            _albumsSection()
          else
            GroupMemberProfileScreen(
              key: ValueKey('group-privacy-$_groupId'),
              groupId: _groupId,
              memberId: _currentUserId,
              memberName: 'You',
              groupName: _groupName,
              isSelf: true,
              role: _myRole,
              embedded: true,
            ),
        ],
      ),
    );
  }

  Widget _groupTabs() {
    return GroupSurface(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _groupTab(
            index: 0,
            label: 'Members',
            icon: Icons.people_alt_outlined,
          ),
          _groupTab(
            index: 1,
            label: 'Calendar',
            icon: Icons.calendar_month_outlined,
          ),
          _groupTab(
            index: 2,
            label: 'Trips',
            icon: Icons.flight_takeoff_outlined,
          ),
          _groupTab(
            index: 3,
            label: 'Albums',
            icon: Icons.photo_library_outlined,
          ),
          _groupTab(index: 4, label: 'Privacy', icon: Icons.shield_outlined),
        ],
      ),
    );
  }

  Widget _groupTab({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final selected = _selectedTab == index;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          decoration: BoxDecoration(
            color: selected ? TriplyColors.canvas : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? TriplyColors.ink : TriplyColors.inkMuted,
              ),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TriplyType.label.copyWith(
                    color: selected ? TriplyColors.ink : TriplyColors.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tripsSection() {
    return _groupFeaturePlaceholder(
      title: 'Group trips',
      subtitle: 'Travel plans shared by everyone in this group.',
      icon: Icons.flight_takeoff_outlined,
      message: 'Shared trips will appear here',
      detail:
          'When a member shares a trip with this group, '
          'you will find their destination, travel dates and shared '
          'tickets here.',
    );
  }

  Widget _albumsSection() {
    return _groupFeaturePlaceholder(
      title: 'Group albums',
      subtitle: 'Photos and videos shared by everyone in this group.',
      icon: Icons.photo_library_outlined,
      message: 'Your shared memories start here',
      detail:
          'Create albums for family trips and occasions. '
          'Everyone in the group will be able to contribute and '
          'revisit shared memories.',
    );
  }

  Widget _groupFeaturePlaceholder({
    required String title,
    required String subtitle,
    required IconData icon,
    required String message,
    required String detail,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupSectionHeader(title: title, subtitle: subtitle),
        GroupSurface(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              GroupIconTile(icon: icon, size: 52),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TriplyType.title,
              ),
              const SizedBox(height: 8),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _calendarSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupSectionHeader(
          title: 'Group calendar',
          subtitle: 'Travel plans shared by everyone in this group.',
        ),
        GroupSurface(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const GroupIconTile(
                icon: Icons.calendar_month_outlined,
                size: 52,
              ),
              const SizedBox(height: 16),
              Text(
                'Your group calendar starts here',
                textAlign: TextAlign.center,
                style: TriplyType.title,
              ),
              const SizedBox(height: 8),
              Text(
                'Trips shared by group members will appear here, '
                'so everyone can see upcoming travel plans in one place.',
                textAlign: TextAlign.center,
                style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _hero() {
    final description = _group['description']?.toString() ?? '';
    final created = formatGroupDate(_group['created_at']);
    final count = _members.length;

    return GroupSurface(
      raised: true,
      radius: TriplyRadii.card,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: _isOwner ? _pickGroupPhoto : null,
                onLongPress:
                    _isOwner &&
                        (_group['image_path']?.toString().isNotEmpty ?? false)
                    ? _removeGroupPhoto
                    : null,
                child: Stack(
                  children: [
                    GroupAvatar(
                      name: _groupName,
                      seed: _groupId,
                      size: 60,
                      imagePath: _group['image_path']?.toString(),
                    ),
                    if (_isOwner)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: TriplyColors.navy,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: TriplySpacing.md),
              Expanded(
                child: Text(
                  _groupName,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TriplyType.headline,
                ),
              ),
              if (_isOwner)
                IconButton(
                  tooltip: 'Edit group',
                  onPressed: _editGroup,
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              description,
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GroupChip(
                label: count == 1 ? '1 member' : '$count members',
                icon: Icons.people_outline_rounded,
              ),
              RoleChip(role: _myRole, showMember: true),
              if (created.isNotEmpty)
                GroupChip(
                  label: 'Created $created',
                  icon: Icons.calendar_today_outlined,
                  background: TriplyColors.canvas,
                  foreground: TriplyColors.inkMuted,
                  border: TriplyColors.divider,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _membersSection() {
    final members = _sortedMembers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupSectionHeader(
          title: 'Members',
          subtitle: 'Tap a member to see what they share with this group.',
          trailing: Text(
            '${members.length}',
            style: TriplyType.label.copyWith(color: TriplyColors.inkMuted),
          ),
        ),
        GroupSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < members.length; i++) ...[
                if (i > 0) const Divider(indent: 72),
                _MemberRow(
                  member: members[i],
                  isSelf: members[i]['user_id'].toString() == _currentUserId,
                  hasActions: _actionsFor(members[i]).isNotEmpty,
                  onTap: () => _openProfile(members[i]),
                  onManage: () => _manageMember(members[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Rows
// ===========================================================================

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.isSelf,
    required this.hasActions,
    required this.onTap,
    required this.onManage,
  });

  final Map<String, dynamic> member;
  final bool isSelf;
  final bool hasActions;
  final VoidCallback onTap;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final name = member['display_name']?.toString() ?? 'Triply member';
    final role = member['role'].toString();
    final joined = formatGroupDate(member['joined_at']);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, hasActions ? 4 : 16, 10),
        child: Row(
          children: [
            MemberAvatar(
              name: name,
              avatarUrl: member['avatar_url']?.toString(),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: name,
                      children: [
                        if (isSelf)
                          TextSpan(
                            text: '  You',
                            style: TriplyType.caption.copyWith(
                              color: TriplyColors.skyDeep,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TriplyType.label,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (role == 'owner' || role == 'admin') ...[
                        RoleChip(role: role),
                        const SizedBox(width: 8),
                      ],
                      if (joined.isNotEmpty)
                        Flexible(
                          child: Text(
                            'Joined $joined',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TriplyType.caption,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasActions)
              IconButton(
                tooltip: 'Manage $name',
                icon: const Icon(Icons.more_horiz_rounded),
                onPressed: onManage,
              )
            else
              const Icon(
                Icons.chevron_right_rounded,
                color: TriplyColors.inkFaint,
              ),
          ],
        ),
      ),
    );
  }
}

/// Reads the signed-in user's id. Kept as a small public helper so the id
/// comes from one place.
class SupabaseUser {
  static String get currentId => Supabase.instance.client.auth.currentUser!.id;
}

class _GroupInvitationManager extends StatefulWidget {
  const _GroupInvitationManager({
    required this.service,
    required this.groupId,
    required this.groupName,
    required this.initialInvitations,
    required this.onChanged,
  });

  final GroupService service;
  final String groupId;
  final String groupName;
  final List<Map<String, dynamic>> initialInvitations;
  final VoidCallback onChanged;

  @override
  State<_GroupInvitationManager> createState() =>
      _GroupInvitationManagerState();
}

class _GroupInvitationManagerState extends State<_GroupInvitationManager> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  List<Map<String, dynamic>> _invitations = [];
  bool _searching = false;
  bool _loadingInvitations = false;
  bool _showPast = false;
  String? _searchError;
  String? _busyUserId;
  String? _revokingId;

  @override
  void initState() {
    super.initState();
    _invitations = List<Map<String, dynamic>>.from(widget.initialInvitations);
    _refreshInvitations();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query.length < 2) {
      setState(() {
        _results = [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _searchAccounts(query);
    });
  }

  Future<void> _searchAccounts(String query) async {
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final results = await widget.service.searchTriplyAccounts(
        widget.groupId,
        query,
      );
      if (!mounted || _controller.text.trim() != query) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } catch (error) {
      if (!mounted || _controller.text.trim() != query) return;
      setState(() {
        _searching = false;
        _searchError = groupErrorText(error);
      });
    }
  }

  Future<void> _refreshInvitations() async {
    setState(() => _loadingInvitations = true);
    try {
      final rows = await widget.service.getInvitations(widget.groupId);
      if (!mounted) return;
      setState(() => _invitations = rows);
    } catch (error) {
      if (mounted) {
        showGroupSnack(context, groupErrorText(error), error: true);
      }
    } finally {
      if (mounted) setState(() => _loadingInvitations = false);
    }
  }

  Future<void> _invite(Map<String, dynamic> account) async {
    final userId = account['user_id']?.toString();
    if (userId == null || userId.isEmpty) return;
    setState(() => _busyUserId = userId);
    try {
      await widget.service.inviteTriplyAccount(widget.groupId, userId);
      if (!mounted) return;
      showGroupSnack(context, 'Invitation sent.');
      setState(() {
        _results.removeWhere((row) => row['user_id']?.toString() == userId);
      });
      await _refreshInvitations();
      widget.onChanged();
    } catch (error) {
      if (mounted) {
        showGroupSnack(context, groupErrorText(error), error: true);
      }
    } finally {
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  Future<void> _revoke(Map<String, dynamic> invitation) async {
    final id = invitation['invitation_id']?.toString();
    if (id == null || id.isEmpty) return;
    setState(() => _revokingId = id);
    try {
      await widget.service.revokeInvitation(id);
      if (!mounted) return;
      showGroupSnack(context, 'Invitation revoked.');
      await _refreshInvitations();
      widget.onChanged();
    } catch (error) {
      if (mounted) {
        showGroupSnack(context, groupErrorText(error), error: true);
      }
    } finally {
      if (mounted) setState(() => _revokingId = null);
    }
  }

  String _displayName(Map<String, dynamic> account) {
    final name = account['display_name']?.toString().trim() ?? '';
    return name.isEmpty ? 'Triply member' : name;
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final pending = _invitations
        .where((row) => row['invitation_status'] == 'pending')
        .toList();
    final past = _invitations
        .where((row) => row['invitation_status'] != 'pending')
        .toList();

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.86,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: TriplyColors.divider,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Manage invitations', style: TriplyType.headline),
                        const SizedBox(height: 3),
                        Text(
                          'Invite registered Triply accounts to ${widget.groupName}.',
                          style: TriplyType.caption.copyWith(
                            color: TriplyColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                onChanged: _onQueryChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search by name',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searching
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          onPressed: () {
                            _controller.clear();
                            _onQueryChanged('');
                          },
                          icon: const Icon(Icons.close),
                        ),
                  filled: true,
                  fillColor: TriplyColors.canvas,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              if (_searchError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _searchError!,
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.fieldError,
                  ),
                ),
              ],
              if (_controller.text.trim().length < 2) ...[
                const SizedBox(height: 12),
                Text(
                  'Enter at least 2 characters to search.',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
              ] else if (!_searching &&
                  _results.isEmpty &&
                  _searchError == null) ...[
                const SizedBox(height: 12),
                Text(
                  'No matching accounts found.',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
              ],
              if (_results.isNotEmpty)
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _results.length,
                    separatorBuilder: (_, _) =>
                        Divider(color: TriplyColors.divider, height: 1),
                    itemBuilder: (context, index) {
                      final account = _results[index];
                      final name = _displayName(account);
                      final userId = account['user_id']?.toString();
                      final busy = userId != null && _busyUserId == userId;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: TriplyColors.canvas,
                          backgroundImage:
                              (account['avatar_url']?.toString().isNotEmpty ??
                                  false)
                              ? NetworkImage(account['avatar_url'].toString())
                              : null,
                          child:
                              (account['avatar_url']?.toString().isNotEmpty ??
                                  false)
                              ? null
                              : Text(_initials(name)),
                        ),
                        title: Text(name, style: TriplyType.body),
                        trailing: TextButton(
                          onPressed: busy ? null : () => _invite(account),
                          child: busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Invite'),
                        ),
                      );
                    },
                  ),
                )
              else
                const SizedBox(height: 12),
              Divider(color: TriplyColors.divider),
              Row(
                children: [
                  Expanded(
                    child: Text('Pending invitations', style: TriplyType.title),
                  ),
                  Text(
                    '${pending.length}',
                    style: TriplyType.label.copyWith(
                      color: TriplyColors.inkMuted,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh invitations',
                    onPressed: _loadingInvitations ? null : _refreshInvitations,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              if (_loadingInvitations && _invitations.isEmpty)
                const Center(child: CircularProgressIndicator())
              else if (pending.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No pending invitations.',
                    style: TriplyType.caption.copyWith(
                      color: TriplyColors.inkMuted,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final invitation in pending)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            invitation['invited_name']?.toString() ??
                                'Triply member',
                            style: TriplyType.body,
                          ),
                          subtitle: Text(
                            'Expires ${groupExpiryLabel(invitation['expires_at'])}',
                            style: TriplyType.caption.copyWith(
                              color: TriplyColors.inkMuted,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed:
                                _revokingId ==
                                    invitation['invitation_id']?.toString()
                                ? null
                                : () => _revoke(invitation),
                            child:
                                _revokingId ==
                                    invitation['invitation_id']?.toString()
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Revoke'),
                          ),
                        ),
                    ],
                  ),
                ),
              if (past.isNotEmpty) ...[
                TextButton.icon(
                  onPressed: () => setState(() => _showPast = !_showPast),
                  icon: Icon(_showPast ? Icons.expand_less : Icons.expand_more),
                  label: Text('Previous invitations (${past.length})'),
                ),
                if (_showPast)
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final invitation in past)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              invitation['invited_name']?.toString() ??
                                  'Triply member',
                              style: TriplyType.body,
                            ),
                            subtitle: Text(
                              (invitation['invitation_status'] ?? 'unknown')
                                  .toString()
                                  .toUpperCase(),
                              style: TriplyType.caption.copyWith(
                                color: TriplyColors.inkMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
