import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/triply_tokens.dart';
import 'group_member_profile_screen.dart';
import 'group_service.dart';
import 'group_trip_views.dart';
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
  String? _respondingId;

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
    if (_respondingId != null) return;
    final id = invitation['invitation_id'].toString();
    final groupName = invitation['group_name']?.toString();
    setState(() => _respondingId = id);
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
          accept
              ? (groupName == null
                    ? 'You joined the group'
                    : 'You joined $groupName')
              : 'Invitation declined',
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
    } finally {
      if (mounted) setState(() => _respondingId = null);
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
        for (final invitation in _incomingInvitations)
          Padding(
            padding: const EdgeInsets.only(bottom: TriplySpacing.sm),
            child: _IncomingInvitationCard(
              invitation: invitation,
              busy: _respondingId == invitation['invitation_id'].toString(),
              disabled: _respondingId != null,
              onRespond: (accept) => _respondToIncoming(invitation, accept),
            ),
          ),
        const SizedBox(height: TriplySpacing.md),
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
    final subtitle = description.isNotEmpty
        ? description
        : (created.isNotEmpty ? 'Created $created' : 'Private group');

    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label: isOwner
          ? '$name, you own this group. $subtitle'
          : '$name. $subtitle',
      child: GroupSurface(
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
                    subtitle,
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

/// One invitation sent to the signed-in account.
class _IncomingInvitationCard extends StatelessWidget {
  const _IncomingInvitationCard({
    required this.invitation,
    required this.busy,
    required this.disabled,
    required this.onRespond,
  });

  final Map<String, dynamic> invitation;
  final bool busy;
  final bool disabled;
  final ValueChanged<bool> onRespond;

  @override
  Widget build(BuildContext context) {
    final groupName = invitation['group_name']?.toString() ?? 'Triply group';
    final inviter =
        invitation['invited_by_name']?.toString() ?? 'a group member';

    return GroupSurface(
      raised: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GroupAvatar(
                name: groupName,
                seed: invitation['invitation_id'].toString(),
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      groupName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TriplyType.title,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Invited by $inviter',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TriplyType.bodySm.copyWith(
                        color: TriplyColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: disabled ? null : () => onRespond(false),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: disabled ? null : () => onRespond(true),
                  child: busy
                      ? const GroupInlineSpinner(size: 20)
                      : const Text('Accept'),
                ),
              ),
            ],
          ),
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
  List<Map<String, dynamic>> _sharedTrips = [];
  bool _loadingGroupTrips = false;
  String? _groupTripsError;

  final _privacy = GroupPrivacyController();
  bool _loading = true;
  String? _error;
  int _selectedTab = 0;

  /// The Privacy tab is built the first time it is opened and then kept alive,
  /// so unsaved edits survive a visit to another tab.
  bool _privacyVisited = false;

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

  int get _pendingInviteCount =>
      _invitations.where((row) => row['invitation_status'] == 'pending').length;

  void _onPrivacyChanged() {
    if (mounted) setState(() {});
  }

  bool _isAdminFor(List<Map<String, dynamic>> members) {
    final current = members.where(
      (member) => member['user_id'].toString() == _currentUserId,
    );
    if (current.isEmpty) return false;
    final role = current.first['role'].toString();
    return role == 'owner' || role == 'admin';
  }

  @override
  void initState() {
    super.initState();
    _privacy.addListener(_onPrivacyChanged);
    _load();
    _loadGroupTrips();
  }

  @override
  void dispose() {
    _privacy.removeListener(_onPrivacyChanged);
    _privacy.dispose();
    super.dispose();
  }

  Future<void> _loadGroupTrips() async {
    if (mounted) {
      setState(() {
        _loadingGroupTrips = true;
        _groupTripsError = null;
      });
    }

    try {
      final sharedTrips = await _service.getGroupSharedTrips(_groupId);

      if (!mounted) return;
      setState(() {
        _sharedTrips = sharedTrips;
        _groupTripsError = null;
        _loadingGroupTrips = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _groupTripsError = groupErrorText(error);
        _loadingGroupTrips = false;
      });
    }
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
    await showGroupSheet<void>(
      context,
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

  /// Owners tap the avatar: with no photo yet it opens the gallery, otherwise
  /// it offers to change or remove the current one.
  Future<void> _photoOptions() async {
    if (!_isOwner) return;
    final hasPhoto = _group['image_path']?.toString().isNotEmpty ?? false;
    if (!hasPhoto) {
      await _pickGroupPhoto();
      return;
    }
    final action = await showGroupActionSheet(
      context,
      title: 'Group photo',
      actions: const [
        GroupAction(
          value: 'change',
          icon: Icons.photo_library_outlined,
          label: 'Choose a new photo',
        ),
        GroupAction(
          value: 'remove',
          icon: Icons.delete_outline_rounded,
          label: 'Remove photo',
          description: 'The group goes back to its initial.',
          destructive: true,
        ),
      ],
    );
    if (!mounted) return;
    if (action == 'change') {
      await _pickGroupPhoto();
    } else if (action == 'remove') {
      await _removeGroupPhoto();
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
          remove,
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
    return PopScope(
      canPop: !_privacy.dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final leave = await showGroupConfirm(
          context,
          title: 'Discard changes?',
          message: 'You have unsaved changes to your private details.',
          confirmLabel: 'Discard',
          cancelLabel: 'Keep editing',
          destructive: true,
        );
        if (leave && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: TriplyColors.canvas,
        appBar: AppBar(
          title: const Text('Group'),
          actions: [
            if (!_loading && _error == null && _isAdmin)
              IconButton(
                tooltip: _pendingInviteCount > 0
                    ? 'Invitations, $_pendingInviteCount pending'
                    : 'Invitations',
                onPressed: _invite,
                icon: _CountBadgeIcon(
                  icon: Icons.person_add_alt_1_rounded,
                  count: _pendingInviteCount,
                ),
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
        bottomNavigationBar: _selectedTab == 4 && _privacy.showSaveBar
            ? GroupSaveBar(
                saving: _privacy.saving,
                onSave: _privacy.save,
                onDiscard: _privacy.discard,
              )
            : null,
      ),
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
          const SizedBox(height: TriplySpacing.md),
          _tabContent(context),
        ],
      ),
    );
  }

  Widget _groupTabs() {
    return GroupUnderlineTabs(
      index: _selectedTab,
      onChanged: (index) => setState(() {
        _selectedTab = index;
        if (index == 4) _privacyVisited = true;
      }),
      items: [
        const GroupTabItem(label: 'Members', icon: Icons.people_alt_outlined),
        const GroupTabItem(
          label: 'Calendar',
          icon: Icons.calendar_month_outlined,
        ),
        const GroupTabItem(label: 'Trips', icon: Icons.flight_takeoff_outlined),
        const GroupTabItem(label: 'Albums', icon: Icons.photo_library_outlined),
        GroupTabItem(
          label: 'Privacy',
          icon: Icons.shield_outlined,
          showDot: _privacy.dirty,
        ),
      ],
    );
  }

  Widget _tabBody() {
    switch (_selectedTab) {
      case 0:
        return _membersSection();
      case 1:
        return _calendarSection();
      case 2:
        return _tripsSection();
      case 3:
        return _albumsSection();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _tabContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSwitcher(
          duration: TriplyMotion.of(context, TriplyMotion.quick),
          switchInCurve: TriplyMotion.curve,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            fit: StackFit.passthrough,
            children: [...previous, ?current],
          ),
          child: KeyedSubtree(
            key: ValueKey<int>(_selectedTab),
            child: _tabBody(),
          ),
        ),
        if (_privacyVisited)
          Offstage(
            offstage: _selectedTab != 4,
            child: GroupMemberProfileScreen(
              key: ValueKey('group-privacy-$_groupId'),
              groupId: _groupId,
              memberId: _currentUserId,
              memberName: 'You',
              groupName: _groupName,
              isSelf: true,
              role: _myRole,
              embedded: true,
              controller: _privacy,
              onTripSharingChanged: _loadGroupTrips,
            ),
          ),
      ],
    );
  }

  Widget _tripsSection() {
    if (_groupTripsError != null && !_loadingGroupTrips) {
      return GroupStatePanel(
        title: 'Could not load group trips',
        message: _groupTripsError!,
        icon: Icons.error_outline_rounded,
        primaryLabel: 'Try again',
        onPrimary: _loadGroupTrips,
      );
    }

    return GroupTripsView(
      groupId: _groupId,
      sharedTrips: _sharedTrips,
      loading: _loadingGroupTrips,
      onChanged: _loadGroupTrips,
    );
  }

  Widget _albumsSection() {
    return _groupFeaturePlaceholder(
      title: 'Group albums',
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
    required IconData icon,
    required String message,
    required String detail,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupSectionHeader(title: title),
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
    if (_groupTripsError != null && !_loadingGroupTrips) {
      return GroupStatePanel(
        title: 'Could not load group calendar',
        message: _groupTripsError!,
        icon: Icons.error_outline_rounded,
        primaryLabel: 'Try again',
        onPrimary: _loadGroupTrips,
      );
    }

    return GroupCalendarView(trips: _sharedTrips, loading: _loadingGroupTrips);
  }

  Widget _heroAvatar() {
    final avatar = Stack(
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
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: TriplyColors.navy,
                shape: BoxShape.circle,
                border: Border.all(color: TriplyColors.surface, width: 2),
              ),
              child: const Icon(
                Icons.camera_alt_rounded,
                size: 12,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
    if (!_isOwner) return avatar;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Change group photo',
      onTap: _photoOptions,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _photoOptions,
        child: avatar,
      ),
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
              _heroAvatar(),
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
        if (members.length == 1 && _isAdmin) ...[
          const SizedBox(height: TriplySpacing.md),
          GroupSurface(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  'Just you so far',
                  textAlign: TextAlign.center,
                  style: TriplyType.title,
                ),
                const SizedBox(height: 4),
                Text(
                  'Invite family or travel companions who have a Triply '
                  'account. They only see what you choose to share.',
                  textAlign: TextAlign.center,
                  style: TriplyType.bodySm.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
                const SizedBox(height: TriplySpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _invite,
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Invite someone'),
                  ),
                ),
              ],
            ),
          ),
        ],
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

/// An icon with a small count badge, used for the invitations action.
class _CountBadgeIcon extends StatelessWidget {
  const _CountBadgeIcon({required this.icon, required this.count});

  final IconData icon;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon),
        if (count > 0)
          Positioned(
            right: -7,
            top: -5,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: TriplyColors.navy,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: TriplyType.caption.copyWith(
                  color: Colors.white,
                  fontSize: 10,
                  height: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ===========================================================================
// Invitation manager (admins)
// ===========================================================================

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
    // Show progress straight away so the list never flashes "no results"
    // while the search is still waiting to start.
    setState(() {
      _searching = true;
      _searchError = null;
    });
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _searchAccounts(query);
    });
  }

  Future<void> _searchAccounts(String query) async {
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
    if (userId == null || userId.isEmpty || _busyUserId != null) return;
    final name = _displayName(account);
    setState(() => _busyUserId = userId);
    try {
      await widget.service.inviteTriplyAccount(widget.groupId, userId);
      if (!mounted) return;
      showGroupSnack(context, 'Invitation sent to $name');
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
    if (id == null || id.isEmpty || _revokingId != null) return;
    final name = _invitedName(invitation);
    setState(() => _revokingId = id);
    try {
      await widget.service.revokeInvitation(id);
      if (!mounted) return;
      showGroupSnack(context, 'Invitation to $name revoked');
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

  String _invitedName(Map<String, dynamic> invitation) {
    final name = invitation['invited_name']?.toString().trim() ?? '';
    return name.isEmpty ? 'Triply member' : name;
  }

  List<Widget> _searchResults() {
    final query = _controller.text.trim();
    if (query.length < 2) return const [];
    if (_searchError != null) {
      return [
        GroupBanner(
          icon: Icons.error_outline_rounded,
          message: _searchError!,
          palette: TriplyNoticePalette.error,
        ),
      ];
    }
    if (_searching && _results.isEmpty) {
      return const [GroupSkeletonList(count: 2, height: 64)];
    }
    if (_results.isEmpty) {
      return [
        _HintRow(
          icon: Icons.search_off_rounded,
          text:
              'No Triply accounts match “$query”. Check the spelling. '
              'Invitations can only go to registered accounts.',
        ),
      ];
    }
    return [
      for (final account in _results)
        _InviteRow(
          name: _displayName(account),
          avatarUrl: account['avatar_url']?.toString(),
          trailing: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(84, 40),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: _busyUserId != null ? null : () => _invite(account),
            child: _busyUserId == account['user_id']?.toString()
                ? const GroupInlineSpinner(size: 16)
                : const Text('Invite'),
          ),
        ),
    ];
  }

  Widget _pendingSection(List<Map<String, dynamic>> pending) {
    final Widget body;
    if (_loadingInvitations && _invitations.isEmpty) {
      body = const GroupSkeletonList(count: 1, height: 64);
    } else if (pending.isEmpty) {
      body = const _HintRow(
        icon: Icons.mark_email_unread_outlined,
        text: 'No pending invitations right now.',
      );
    } else {
      body = Column(
        children: [
          for (final invitation in pending)
            _InviteRow(
              name: _invitedName(invitation),
              avatarUrl: invitation['avatar_url']?.toString(),
              subtitle: groupExpiryLabel(invitation['expires_at']).isEmpty
                  ? 'Waiting for a response'
                  : groupExpiryLabel(invitation['expires_at']),
              trailing: Tooltip(
                message: 'Revoke invitation for ${_invitedName(invitation)}',
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: TriplyColors.fieldError,
                    minimumSize: const Size(64, 44),
                  ),
                  onPressed: _revokingId != null
                      ? null
                      : () => _revoke(invitation),
                  child: _revokingId == invitation['invitation_id']?.toString()
                      ? const GroupInlineSpinner(size: 16)
                      : const Text('Revoke'),
                ),
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupSectionHeader(
          title: 'Pending invitations',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pending.isNotEmpty) GroupChip(label: '${pending.length}'),
              IconButton(
                tooltip: 'Refresh invitations',
                onPressed: _loadingInvitations ? null : _refreshInvitations,
                icon: _loadingInvitations
                    ? const GroupInlineSpinner()
                    : const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        body,
      ],
    );
  }

  Widget _pastSection(List<Map<String, dynamic>> past) {
    final success = TriplyNoticePalette.success;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _showPast = !_showPast),
          icon: Icon(
            _showPast ? Icons.expand_less_rounded : Icons.expand_more_rounded,
          ),
          label: Text('Previous invitations (${past.length})'),
        ),
        AnimatedSize(
          duration: TriplyMotion.of(context, TriplyMotion.quick),
          curve: TriplyMotion.curve,
          alignment: Alignment.topCenter,
          child: !_showPast
              ? const SizedBox(width: double.infinity)
              : Column(
                  children: [
                    for (final invitation in past)
                      _InviteRow(
                        name: _invitedName(invitation),
                        avatarUrl: invitation['avatar_url']?.toString(),
                        trailing: invitation['invitation_status'] == 'accepted'
                            ? GroupChip(
                                label: groupInvitationStatusLabel(
                                  invitation['invitation_status'],
                                ),
                                background: success.background,
                                foreground: success.text,
                                border: success.border,
                              )
                            : GroupChip(
                                label: groupInvitationStatusLabel(
                                  invitation['invitation_status'],
                                ),
                                background: TriplyColors.canvas,
                                foreground: TriplyColors.inkMuted,
                                border: TriplyColors.divider,
                              ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final pending = _invitations
        .where((row) => row['invitation_status'] == 'pending')
        .toList();
    final past = _invitations
        .where((row) => row['invitation_status'] != 'pending')
        .toList();
    final shortQuery = _controller.text.trim().length < 2;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: (media.size.height - media.viewInsets.bottom) * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Invite people', style: TriplyType.headline),
                        const SizedBox(height: 4),
                        Text(
                          'Invite registered Triply accounts to '
                          '${widget.groupName}.',
                          style: TriplyType.bodySm.copyWith(
                            color: TriplyColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              child: TextField(
                controller: _controller,
                onChanged: _onQueryChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'Search by name',
                  helperText: shortQuery
                      ? 'Enter at least 2 characters to search.'
                      : null,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searching
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: GroupInlineSpinner(),
                        )
                      : (_controller.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _controller.clear();
                                  _onQueryChanged('');
                                },
                                icon: const Icon(Icons.close_rounded),
                              )),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                children: [
                  ..._searchResults(),
                  const SizedBox(height: TriplySpacing.lg),
                  _pendingSection(pending),
                  if (past.isNotEmpty) _pastSection(past),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A person with an optional subtitle and trailing action, used for search
/// results and invitations. No card or divider: it sits on the sheet.
class _InviteRow extends StatelessWidget {
  const _InviteRow({
    required this.name,
    this.avatarUrl,
    this.subtitle,
    this.trailing,
  });

  final String name;
  final String? avatarUrl;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            MemberAvatar(name: name, avatarUrl: avatarUrl),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TriplyType.label,
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TriplyType.caption,
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

class _HintRow extends StatelessWidget {
  const _HintRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: TriplyIconSize.md, color: TriplyColors.inkMuted),
          const SizedBox(width: TriplySpacing.sm),
          Expanded(
            child: Text(
              text,
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}
