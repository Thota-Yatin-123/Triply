import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';
import 'group_service.dart';
import 'group_widgets.dart';

/// The six profile fields a person can share with a group, in display order.
/// The keys are the contract with the backend and must not change.
const Map<String, String> kGroupProfileFields = {
  'date_of_birth': 'Date of birth',
  'blood_group': 'Blood group',
  'allergies': 'Allergies',
  'medical_notes': 'Medical notes',
  'emergency_contacts': 'Emergency contacts',
  'identity_documents': 'Identity document details',
};

class _FieldMeta {
  const _FieldMeta(this.icon, this.summary, {this.sensitive = false});

  final IconData icon;
  final String summary;
  final bool sensitive;
}

const Map<String, _FieldMeta> _fieldMeta = {
  'date_of_birth': _FieldMeta(Icons.cake_outlined, 'Your full date of birth'),
  'blood_group': _FieldMeta(Icons.bloodtype_outlined, 'Your blood group'),
  'allergies': _FieldMeta(
    Icons.warning_amber_rounded,
    'The allergies you have listed',
  ),
  'medical_notes': _FieldMeta(
    Icons.medical_information_outlined,
    'Your free-text medical notes',
    sensitive: true,
  ),
  'emergency_contacts': _FieldMeta(
    Icons.contact_phone_outlined,
    'Names and phone numbers of your emergency contacts',
  ),
  'identity_documents': _FieldMeta(
    Icons.badge_outlined,
    'Document types and numbers',
    sensitive: true,
  ),
};

const _bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// One editable pair of values (for example name + phone). Keeps any other
/// keys the saved entry already had, so nothing stored is ever dropped.
class _RowDraft {
  _RowDraft({
    required this.keyA,
    required this.keyB,
    Map<String, dynamic>? original,
  }) : original = original ?? <String, dynamic>{},
       first = TextEditingController(text: _text(original?[keyA])),
       second = TextEditingController(text: _text(original?[keyB]));

  static String _text(Object? value) => value?.toString() ?? '';

  final String keyA;
  final String keyB;
  final Map<String, dynamic> original;
  final TextEditingController first;
  final TextEditingController second;

  bool get isEmpty => first.text.trim().isEmpty && second.text.trim().isEmpty;
  bool get isComplete =>
      first.text.trim().isNotEmpty && second.text.trim().isNotEmpty;

  Map<String, dynamic> toMap() => {
    ...original,
    keyA: first.text.trim(),
    keyB: second.text.trim(),
  };

  void dispose() {
    first.dispose();
    second.dispose();
  }
}

/// Lets the group screen follow the privacy editor it embeds: it shows a
/// sticky Save / Discard bar and asks before leaving with unsaved changes.
/// The editor owns all state and logic; this only mirrors it outward.
class GroupPrivacyController extends ChangeNotifier {
  bool _dirty = false;
  bool _showSaveBar = false;
  bool _saving = false;
  Future<void> Function()? _onSave;
  VoidCallback? _onDiscard;

  /// There are edits that have not been saved.
  bool get dirty => _dirty;

  /// The editor is showing its form and has something to save.
  bool get showSaveBar => _showSaveBar;
  bool get saving => _saving;

  Future<void> save() async => _onSave?.call();
  void discard() => _onDiscard?.call();

  void _attach(Future<void> Function() onSave, VoidCallback onDiscard) {
    _onSave = onSave;
    _onDiscard = onDiscard;
  }

  void _detach() {
    _onSave = null;
    _onDiscard = null;
    _dirty = false;
    _showSaveBar = false;
    _saving = false;
  }

  void _sync({
    required bool dirty,
    required bool showSaveBar,
    required bool saving,
  }) {
    if (_dirty == dirty && _showSaveBar == showSaveBar && _saving == saving) {
      return;
    }
    _dirty = dirty;
    _showSaveBar = showSaveBar;
    _saving = saving;
    notifyListeners();
  }
}

class GroupMemberProfileScreen extends StatefulWidget {
  const GroupMemberProfileScreen({
    required this.groupId,
    required this.memberId,
    required this.memberName,
    required this.isSelf,
    this.groupName,
    this.role,
    this.avatarUrl,
    this.embedded = false,
    this.controller,
    this.onTripSharingChanged,
    super.key,
  });

  final String groupId;
  final String memberId;
  final String memberName;
  final bool isSelf;

  /// Display-only context. Optional so existing callers keep working.
  final String? groupName;
  final String? role;
  final String? avatarUrl;
  final bool embedded;

  /// Optional. When given to an embedded editor, the parent shows the save
  /// bar instead of the editor drawing its own.
  final GroupPrivacyController? controller;
  final Future<void> Function()? onTripSharingChanged;

  @override
  State<GroupMemberProfileScreen> createState() =>
      _GroupMemberProfileScreenState();
}

class _GroupMemberProfileScreenState extends State<GroupMemberProfileScreen> {
  final _service = GroupService();

  // Editable private details (own profile only).
  String? _dobValue;
  String? _blood;
  final List<String> _allergies = [];
  final _allergyInput = TextEditingController();
  final _notes = TextEditingController();
  final List<_RowDraft> _contacts = [];
  final List<_RowDraft> _documents = [];
  String _baseline = '';

  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _shared = {};
  Set<String> _sharing = {};
  final Set<String> _pending = {};

  int _tab = 0; // 0 = Sharing, 1 = My details
  bool _loading = true;
  bool _saving = false;
  bool _autoShareTrips = false;
  bool _autoShareTripsPending = false;
  String? _error;

  String get _groupName => widget.groupName ?? 'this group';

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(_save, _discard);
    _load();
  }

  @override
  void dispose() {
    widget.controller?._detach();
    _allergyInput.dispose();
    _notes.dispose();
    for (final draft in [..._contacts, ..._documents]) {
      draft.dispose();
    }
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Loading
  // -------------------------------------------------------------------------

  Future<Map<String, dynamic>> _fetchShared() async {
    final profiles = await _service.getGroupMemberProfiles(widget.groupId);
    for (final entry in profiles) {
      if (entry['user_id'].toString() == widget.memberId) {
        return Map<String, dynamic>.from(entry['profile_data'] as Map? ?? {});
      }
    }
    return {};
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      Map<String, dynamic>? profile;
      Set<String>? sharing;
      bool? autoShareTrips;
      if (widget.isSelf) {
        profile = await _service.getMyPrivateProfile();
      }
      final shared = await _fetchShared();
      if (widget.isSelf) {
        sharing = await _service.getMyGroupProfileSharing(widget.groupId);
        autoShareTrips = await _service.getGroupTripAutoSharing(widget.groupId);
      }
      if (!mounted) return;
      setState(() {
        _shared = shared;
        if (profile != null) _applyProfile(profile);
        if (sharing != null) _sharing = sharing;
        if (autoShareTrips != null) _autoShareTrips = autoShareTrips;
        _error = null;
      });
    } catch (e) {
      // A failed quiet refresh keeps what is on screen instead of replacing
      // the page with an error.
      if (mounted && !silent) setState(() => _error = groupErrorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _resetRows(
    List<_RowDraft> target,
    Object? source,
    String keyA,
    String keyB,
  ) {
    final old = List<_RowDraft>.of(target);
    target.clear();
    if (source is List) {
      for (final item in source) {
        if (item is Map) {
          target.add(
            _RowDraft(
              keyA: keyA,
              keyB: keyB,
              original: Map<String, dynamic>.from(item),
            ),
          );
        }
      }
    }
    // Dispose after the frame so no visible field loses its controller.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final draft in old) {
        draft.dispose();
      }
    });
  }

  void _applyProfile(Map<String, dynamic> profile) {
    _profile = profile;
    final dob = profile['date_of_birth']?.toString() ?? '';
    _dobValue = dob.isEmpty ? null : dob;
    final blood = profile['blood_group']?.toString() ?? '';
    _blood = blood.isEmpty ? null : blood;
    _allergies
      ..clear()
      ..addAll(
        (profile['allergies'] as List? ?? const [])
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty),
      );
    _allergyInput.clear();
    _notes.text = profile['medical_notes']?.toString() ?? '';
    _resetRows(_contacts, profile['emergency_contacts'], 'name', 'phone');
    _resetRows(_documents, profile['identity_documents'], 'type', 'number');
    _baseline = jsonEncode(_draftJson());
  }

  // -------------------------------------------------------------------------
  // Editing state
  // -------------------------------------------------------------------------

  Map<String, dynamic> _draftJson() => {
    'dob': _dobValue,
    'blood': _blood,
    'allergies': _allergies,
    'allergyInput': _allergyInput.text.trim(),
    'notes': _notes.text.trim(),
    'contacts': [
      for (final d in _contacts)
        if (!d.isEmpty) [d.first.text.trim(), d.second.text.trim()],
    ],
    'documents': [
      for (final d in _documents)
        if (!d.isEmpty) [d.first.text.trim(), d.second.text.trim()],
    ],
  };

  bool get _dirty =>
      widget.isSelf &&
      !_loading &&
      _error == null &&
      _baseline.isNotEmpty &&
      jsonEncode(_draftJson()) != _baseline;

  bool _hasSavedValue(String key) {
    final value = _profile[key];
    if (value == null) return false;
    if (value is String) return value.trim().isNotEmpty;
    if (value is List) return value.isNotEmpty;
    return true;
  }

  void _addAllergy() {
    final parts = _allergyInput.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    if (parts.isEmpty) return;
    setState(() {
      for (final part in parts) {
        if (!_allergies.any((a) => a.toLowerCase() == part.toLowerCase())) {
          _allergies.add(part);
        }
      }
      _allergyInput.clear();
    });
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    var initial = DateTime.tryParse(_dobValue ?? '') ?? DateTime(1990);
    if (initial.isAfter(now)) initial = now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (picked == null || !mounted) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() {
      _dobValue =
          '${picked.year.toString().padLeft(4, '0')}-${two(picked.month)}-${two(picked.day)}';
    });
  }

  List<Map<String, dynamic>>? _rowsToMaps(List<_RowDraft> rows) {
    final result = <Map<String, dynamic>>[];
    for (final row in rows) {
      if (row.isEmpty) continue;
      if (!row.isComplete) return null;
      result.add(row.toMap());
    }
    return result;
  }

  Future<void> _save() async {
    if (_allergyInput.text.trim().isNotEmpty) _addAllergy();
    final contacts = _rowsToMaps(_contacts);
    if (contacts == null) {
      showGroupSnack(
        context,
        'Each emergency contact needs both a name and a phone number.',
        error: true,
      );
      return;
    }
    final documents = _rowsToMaps(_documents);
    if (documents == null) {
      showGroupSnack(
        context,
        'Each identity document needs both a type and a number.',
        error: true,
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final notes = _notes.text.trim();
      await _service.saveMyPrivateProfile(
        dateOfBirth: _dobValue,
        bloodGroup: _blood,
        allergies: List<String>.of(_allergies),
        medicalNotes: notes.isEmpty ? null : notes,
        emergencyContacts: contacts,
        identityDocuments: documents,
      );
      if (!mounted) return;
      showGroupSnack(context, 'Private details saved');
      await _load(silent: true);
    } catch (e) {
      if (mounted) {
        showGroupSnack(
          context,
          'Could not save your details: ${groupErrorText(e)}',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _discard() {
    setState(() => _applyProfile(_profile));
  }

  // -------------------------------------------------------------------------
  // Sharing
  // -------------------------------------------------------------------------

  Future<void> _toggleSharing(String field, bool value) async {
    if (_pending.contains(field)) return;
    final label = kGroupProfileFields[field] ?? field;

    if (value && (_fieldMeta[field]?.sensitive ?? false)) {
      final ok = await showGroupConfirm(
        context,
        title: 'Share $label?',
        message:
            'Every member of $_groupName will be able to see '
            '${(_fieldMeta[field]?.summary ?? 'this').toLowerCase()}. It '
            'won’t be shared with any of your other groups, and you can turn '
            'it off at any time.',
        confirmLabel: 'Share',
      );
      if (!ok || !mounted) return;
    }

    final previous = Set<String>.from(_sharing);
    setState(() {
      _pending.add(field);
      if (value) {
        _sharing.add(field);
      } else {
        _sharing.remove(field);
      }
    });

    try {
      await _service.setProfileSharing(widget.groupId, field, value);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sharing = previous;
          _pending.remove(field);
        });
        showGroupSnack(
          context,
          'Could not update sharing: ${groupErrorText(e)}',
          error: true,
        );
      }
      return;
    }

    // Refresh only what other members see. Unsaved edits stay untouched.
    try {
      final shared = await _fetchShared();
      final sharing = await _service.getMyGroupProfileSharing(widget.groupId);
      if (mounted) {
        setState(() {
          _shared = shared;
          _sharing = sharing;
        });
      }
    } catch (_) {
      // The switch already reflects the saved choice; the preview refreshes
      // on the next pull or visit.
    } finally {
      if (mounted) setState(() => _pending.remove(field));
    }
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  bool get _saveBarVisible =>
      widget.isSelf &&
      _tab == 1 &&
      !_loading &&
      _error == null &&
      (_dirty || _saving);

  void _syncController() {
    final controller = widget.controller;
    if (controller == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      controller._sync(
        dirty: _dirty,
        showSaveBar: _saveBarVisible,
        saving: _saving,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    _syncController();
    if (widget.embedded) {
      return _buildEmbedded();
    }

    return PopScope(
      canPop: !_dirty,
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
          title: Text(widget.isSelf ? 'My profile' : 'Member profile'),
        ),
        body: _buildBody(context),
        bottomNavigationBar: _buildSaveBar(),
      ),
    );
  }

  Widget _buildEmbedded() {
    // With a controller, the group screen shows a sticky bar instead.
    final saveBar = widget.controller == null ? _buildSaveBar() : null;

    if (_loading) {
      return const GroupSkeletonList(count: 4, height: 84);
    }

    if (_error != null) {
      return GroupStatePanel(
        icon: Icons.cloud_off_outlined,
        title: 'Couldn’t load this profile',
        message: _error!,
        primaryLabel: 'Try again',
        onPrimary: _load,
        isError: true,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ..._selfChildren(),
        if (saveBar != null) ...[
          const SizedBox(height: TriplySpacing.md),
          saveBar,
        ],
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    final padding = groupPagePadding(context, top: 8, bottom: 40);
    if (_loading) {
      return ListView(
        padding: padding,
        children: const [GroupSkeletonList(count: 4, height: 84)],
      );
    }
    if (_error != null) {
      return ListView(
        padding: padding,
        children: [
          GroupStatePanel(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn’t load this profile',
            message: _error!,
            primaryLabel: 'Try again',
            onPrimary: _load,
            isError: true,
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: () async {
        // Refreshing would overwrite what the person has typed.
        if (_dirty) {
          showGroupSnack(context, 'Save or discard your changes first.');
          return;
        }
        await _load(silent: true);
      },
      child: ListView(
        padding: padding,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: widget.isSelf ? _selfChildren() : _memberChildren(),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Another member's profile
  // -------------------------------------------------------------------------

  List<Widget> _memberChildren() {
    final entries = _sharedEntries();
    return [
      GroupSurface(
        raised: true,
        radius: TriplyRadii.card,
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            MemberAvatar(
              name: widget.memberName,
              avatarUrl: widget.avatarUrl,
              size: 64,
            ),
            const SizedBox(width: TriplySpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.memberName, style: TriplyType.headline),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      RoleChip(role: widget.role ?? 'member', showMember: true),
                      if (widget.groupName != null)
                        GroupChip(
                          label: widget.groupName!,
                          icon: Icons.groups_2_outlined,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: TriplySpacing.lg),
      GroupSectionHeader(
        title: 'Shared with $_groupName',
        subtitle: 'Only what this member chose to share with this group.',
      ),
      if (entries.isEmpty)
        GroupStatePanel(
          icon: Icons.lock_outline_rounded,
          title: 'Nothing shared yet',
          message:
              '${widget.memberName} hasn’t shared any details with '
              '$_groupName. Anything they keep private stays private.',
        )
      else
        _SharedFieldsCard(entries: entries),
      const SizedBox(height: TriplySpacing.md),
      _CaptionRow(
        icon: Icons.lock_outline_rounded,
        text:
            'Visible to members of $_groupName only. ${widget.memberName} '
            'can change this at any time.',
      ),
    ];
  }

  /// Shared values in display order, skipping anything empty.
  List<MapEntry<String, Object?>> _sharedEntries() {
    bool isEmpty(Object? v) =>
        v == null ||
        (v is String && v.trim().isEmpty) ||
        (v is List && v.isEmpty);
    final result = <MapEntry<String, Object?>>[];
    for (final key in kGroupProfileFields.keys) {
      if (_shared.containsKey(key) && !isEmpty(_shared[key])) {
        result.add(MapEntry(key, _shared[key]));
      }
    }
    for (final entry in _shared.entries) {
      if (!kGroupProfileFields.containsKey(entry.key) &&
          !isEmpty(entry.value)) {
        result.add(MapEntry(entry.key, entry.value));
      }
    }
    return result;
  }

  // -------------------------------------------------------------------------
  // My profile
  // -------------------------------------------------------------------------

  List<Widget> _selfChildren() {
    return [
      Text(
        widget.groupName == null
            ? 'Your privacy in this group'
            : 'Your privacy in ${widget.groupName}',
        style: TriplyType.headline,
      ),
      const SizedBox(height: 4),
      Text(
        'You decide exactly what this group can see.',
        style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
      ),
      const SizedBox(height: TriplySpacing.md),
      GroupTabBar(
        index: _tab,
        items: [
          const GroupTabItem(label: 'Sharing', icon: Icons.visibility_outlined),
          GroupTabItem(
            label: 'My details',
            icon: Icons.edit_outlined,
            showDot: _dirty,
          ),
        ],
        onChanged: (index) => setState(() => _tab = index),
      ),
      const SizedBox(height: TriplySpacing.md),
      if (_tab == 0) ..._sharingTab() else ..._detailsTab(),
    ];
  }

  Future<void> _toggleAutoShareTrips(bool enabled) async {
    if (_autoShareTripsPending) return;

    setState(() => _autoShareTripsPending = true);
    try {
      await _service.setGroupTripAutoSharing(widget.groupId, enabled);
      if (!mounted) return;

      setState(() => _autoShareTrips = enabled);
      await widget.onTripSharingChanged?.call();

      if (!mounted) return;
      showGroupSnack(
        context,
        enabled
            ? 'Automatic trip sharing enabled. Your existing trips are now shared, except trips you opted out of.'
            : 'Automatic trip sharing disabled. Existing shared trips remain visible.',
      );
    } catch (e) {
      if (mounted) {
        showGroupSnack(context, groupErrorText(e));
      }
    } finally {
      if (mounted) {
        setState(() => _autoShareTripsPending = false);
      }
    }
  }

  List<Widget> _sharingTab() {
    final keys = kGroupProfileFields.keys.toList();
    return [
      GroupSectionHeader(
        title: 'Trip sharing',
        subtitle: 'Choose how your trips are shared with this group.',
      ),
      GroupSurface(
        padding: EdgeInsets.zero,
        child: SwitchListTile.adaptive(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          secondary: GroupIconTile(
            icon: Icons.flight_takeoff_rounded,
            size: 40,
            background: TriplyColors.skyTint,
            foreground: TriplyColors.skyDeep,
          ),
          title: Text(
            'Automatically share trips',
            style: TriplyType.body.copyWith(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Share existing and future trips with $_groupName. You can still hide individual trips.',
            style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
          ),
          value: _autoShareTrips,
          onChanged: _autoShareTripsPending || _loading
              ? null
              : _toggleAutoShareTrips,
        ),
      ),
      const SizedBox(height: TriplySpacing.lg),
      GroupBanner(
        icon: Icons.lock_outline_rounded,
        message:
            'Only you can see your saved details. A field becomes visible to '
            'members of $_groupName only while its switch is on, and each '
            'group has its own switches.',
      ),
      const SizedBox(height: TriplySpacing.lg),
      GroupSectionHeader(
        title: 'Share with $_groupName',
        subtitle: 'Everything starts private.',
      ),
      GroupSurface(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < keys.length; i++) ...[
              if (i > 0) const Divider(indent: 70),
              _shareRow(keys[i]),
            ],
          ],
        ),
      ),
      const SizedBox(height: TriplySpacing.md),
      const _CaptionRow(
        icon: Icons.person_outline_rounded,
        text:
            'To see exactly what other members see, open your own entry '
            'under Members.',
      ),
    ];
  }

  Widget _shareRow(String key) {
    final meta = _fieldMeta[key];
    final label = kGroupProfileFields[key] ?? key;
    final shared = _sharing.contains(key);
    final pending = _pending.contains(key);
    final success = TriplyNoticePalette.success;
    final warning = TriplyNoticePalette.warning;
    final hasValue = _hasSavedValue(key);
    final status = pending
        ? 'Updating…'
        : shared
        ? 'Visible to $_groupName'
        : 'Private';

    return MergeSemantics(
      child: InkWell(
        onTap: pending ? null : () => _toggleSharing(key, !shared),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              GroupIconTile(
                icon: meta?.icon ?? Icons.info_outline_rounded,
                size: 40,
                background: shared
                    ? success.iconBackground
                    : TriplyColors.skyTint,
                foreground: shared ? success.icon : TriplyColors.skyDeep,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: Text(label, style: TriplyType.label)),
                        if (meta?.sensitive ?? false) ...[
                          const SizedBox(width: 6),
                          GroupChip(
                            label: 'Sensitive',
                            background: warning.background,
                            foreground: warning.text,
                            border: warning.border,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasValue
                          ? (meta?.summary ?? '')
                          : 'Nothing saved yet. Add it under My details.',
                      style: TriplyType.caption,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (pending)
                          const GroupInlineSpinner(size: 14)
                        else
                          Icon(
                            shared
                                ? Icons.visibility_outlined
                                : Icons.lock_outline_rounded,
                            size: 14,
                            color: shared
                                ? success.icon
                                : TriplyColors.inkMuted,
                          ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            status,
                            style: TriplyType.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: shared
                                  ? success.text
                                  : TriplyColors.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Switch(
                value: shared,
                onChanged: pending ? null : (v) => _toggleSharing(key, v),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // My details (private editor)
  // -------------------------------------------------------------------------

  List<Widget> _detailsTab() {
    return [
      const GroupBanner(
        icon: Icons.lock_outline_rounded,
        message:
            'Saved once and used across all your groups. Nothing here is '
            'visible to a group until you turn it on under Sharing.',
      ),
      const SizedBox(height: TriplySpacing.md),
      _FormCard(
        title: 'Basics',
        children: [_dobField(), const SizedBox(height: 20), _bloodGroupField()],
      ),
      const SizedBox(height: TriplySpacing.md),
      _FormCard(
        title: 'Health',
        children: [
          _allergiesField(),
          const SizedBox(height: 20),
          TextField(
            controller: _notes,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Medical notes',
              hintText: 'Anything a companion should know in an emergency',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
      const SizedBox(height: TriplySpacing.md),
      _FormCard(
        title: 'Emergency contacts',
        children: [
          _rowEditor(
            rows: _contacts,
            keyA: 'name',
            keyB: 'phone',
            labelA: 'Name',
            labelB: 'Phone number',
            emptyText: 'No emergency contacts saved.',
            addLabel: 'Add a contact',
            phone: true,
          ),
        ],
      ),
      const SizedBox(height: TriplySpacing.md),
      _FormCard(
        title: 'Identity documents',
        children: [
          _rowEditor(
            rows: _documents,
            keyA: 'type',
            keyB: 'number',
            labelA: 'Document type',
            labelB: 'Document number',
            hintA: 'e.g. Passport',
            emptyText: 'No identity documents saved.',
            addLabel: 'Add a document',
          ),
        ],
      ),
    ];
  }

  Widget _dobField() {
    final value = _dobValue;
    return InkWell(
      borderRadius: TriplyRadii.controlRadius,
      onTap: _pickDob,
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: 'Date of birth',
          suffixIcon: value == null
              ? const Icon(Icons.calendar_today_outlined)
              : IconButton(
                  tooltip: 'Clear date of birth',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _dobValue = null),
                ),
        ),
        child: Text(
          value == null ? '' : formatCalendarDate(value),
          style: TriplyType.body,
        ),
      ),
    );
  }

  Widget _bloodGroupField() {
    final options = [
      if (_blood != null && !_bloodGroups.contains(_blood)) _blood!,
      ..._bloodGroups,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Blood group', style: TriplyType.label),
        const SizedBox(height: 2),
        Text('Tap again to clear.', style: TriplyType.caption),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              _OptionPill(
                label: option,
                selected: _blood == option,
                onTap: () =>
                    setState(() => _blood = _blood == option ? null : option),
              ),
          ],
        ),
      ],
    );
  }

  Widget _allergiesField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Allergies', style: TriplyType.label),
        const SizedBox(height: 10),
        if (_allergies.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final allergy in _allergies)
                _RemovableChip(
                  label: allergy,
                  onRemove: () => setState(() => _allergies.remove(allergy)),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _allergyInput,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _addAllergy(),
          decoration: InputDecoration(
            labelText: 'Add an allergy',
            hintText: 'e.g. Peanuts',
            suffixIcon: IconButton(
              tooltip: 'Add allergy',
              icon: const Icon(Icons.add_circle_outline_rounded),
              onPressed: _addAllergy,
            ),
          ),
        ),
      ],
    );
  }

  Widget _rowEditor({
    required List<_RowDraft> rows,
    required String keyA,
    required String keyB,
    required String labelA,
    required String labelB,
    required String emptyText,
    required String addLabel,
    String? hintA,
    bool phone = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(emptyText, style: TriplyType.bodySm),
          ),
        for (final row in rows)
          Container(
            key: ObjectKey(row),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: TriplyColors.canvas,
              borderRadius: TriplyRadii.controlRadius,
              border: Border.all(color: TriplyColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: row.first,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: labelA,
                    hintText: hintA,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: row.second,
                  keyboardType: phone ? TextInputType.phone : null,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: labelB),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: TriplyColors.fieldError,
                    ),
                    onPressed: () {
                      setState(() => rows.remove(row));
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => row.dispose(),
                      );
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Remove'),
                  ),
                ),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: () =>
              setState(() => rows.add(_RowDraft(keyA: keyA, keyB: keyB))),
          icon: const Icon(Icons.add_rounded),
          label: Text(addLabel),
        ),
      ],
    );
  }

  Widget? _buildSaveBar() {
    if (!_saveBarVisible) return null;
    return GroupSaveBar(saving: _saving, onSave: _save, onDiscard: _discard);
  }
}

// ---------------------------------------------------------------------------
// Presentation widgets
// ---------------------------------------------------------------------------

class _FormCard extends StatelessWidget {
  const _FormCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GroupSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TriplyType.title),
          const SizedBox(height: TriplySpacing.md),
          ...children,
        ],
      ),
    );
  }
}

class _OptionPill extends StatelessWidget {
  const _OptionPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 52, minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? TriplyColors.skyTint : TriplyColors.surface,
            borderRadius: BorderRadius.circular(TriplyRadii.chip),
            border: Border.all(
              color: selected ? TriplyColors.skyDeep : TriplyColors.outline,
              width: selected ? 2 : 1.5,
            ),
          ),
          child: Text(
            label,
            style: TriplyType.label.copyWith(
              color: selected ? TriplyColors.skyDeep : TriplyColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _RemovableChip extends StatelessWidget {
  const _RemovableChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(label, style: TriplyType.bodySm)),
          IconButton(
            tooltip: 'Remove $label',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: const Icon(Icons.close_rounded),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _CaptionRow extends StatelessWidget {
  const _CaptionRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: TriplyColors.inkMuted),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: TriplyType.caption)),
      ],
    );
  }
}

/// Read-only list of shared fields. Used for another member's profile and for
/// the "what the group sees now" preview on your own.
class _SharedFieldsCard extends StatelessWidget {
  const _SharedFieldsCard({required this.entries});

  final List<MapEntry<String, Object?>> entries;

  @override
  Widget build(BuildContext context) {
    return GroupSurface(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const Divider(indent: 70),
            _SharedFieldRow(fieldKey: entries[i].key, value: entries[i].value),
          ],
        ],
      ),
    );
  }
}

class _SharedFieldRow extends StatelessWidget {
  const _SharedFieldRow({required this.fieldKey, required this.value});

  final String fieldKey;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    final meta = _fieldMeta[fieldKey];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GroupIconTile(
            icon: meta?.icon ?? Icons.info_outline_rounded,
            size: 40,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kGroupProfileFields[fieldKey] ?? fieldKey,
                  style: TriplyType.caption.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                _valueFor(fieldKey, value),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _valueFor(String key, Object? value) {
    switch (key) {
      case 'date_of_birth':
        return Text(
          formatCalendarDate(value.toString()),
          style: TriplyType.body,
        );
      case 'blood_group':
        return GroupChip(
          label: value.toString(),
          icon: Icons.bloodtype_outlined,
          background: TriplyColors.peach,
          foreground: TriplyColors.navy,
        );
      case 'allergies':
        if (value is List) {
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in value)
                GroupChip(label: item.toString(), foreground: TriplyColors.ink),
            ],
          );
        }
        return Text(value.toString(), style: TriplyType.body);
      case 'emergency_contacts':
        if (value is List) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < value.length; i++)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                  child: _contactLine(value[i]),
                ),
            ],
          );
        }
        return Text(value.toString(), style: TriplyType.body);
      case 'identity_documents':
        if (value is List) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < value.length; i++)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                  child: _IdentityDocTile(item: value[i]),
                ),
            ],
          );
        }
        return Text(value.toString(), style: TriplyType.body);
      default:
        return Text(value.toString(), style: TriplyType.body);
    }
  }

  static Widget _contactLine(Object? item) {
    if (item is Map) {
      final name = item['name']?.toString() ?? '';
      final phone = item['phone']?.toString() ?? '';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (name.isNotEmpty)
            Text(
              name,
              style: TriplyType.body.copyWith(fontWeight: FontWeight.w600),
            ),
          if (phone.isNotEmpty)
            SelectableText(
              phone,
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
          if (name.isEmpty && phone.isEmpty)
            Text(item.toString(), style: TriplyType.body),
        ],
      );
    }
    return Text(item.toString(), style: TriplyType.body);
  }
}

/// An identity document shared with the group. The number is masked until the
/// viewer chooses to reveal it, so it is not exposed to a glance over the
/// shoulder.
class _IdentityDocTile extends StatefulWidget {
  const _IdentityDocTile({required this.item});

  final Object? item;

  @override
  State<_IdentityDocTile> createState() => _IdentityDocTileState();
}

class _IdentityDocTileState extends State<_IdentityDocTile> {
  bool _revealed = false;

  String _mask(String number) {
    if (number.length <= 4) return '••••';
    return '•••• ${number.substring(number.length - 4)}';
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    if (item is! Map) {
      return Text(item.toString(), style: TriplyType.body);
    }
    final type = item['type']?.toString() ?? '';
    final number = item['number']?.toString() ?? '';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (type.isNotEmpty)
                Text(
                  type,
                  style: TriplyType.body.copyWith(fontWeight: FontWeight.w600),
                ),
              if (number.isNotEmpty)
                Text(
                  _revealed ? number : _mask(number),
                  style: TriplyType.bodySm.copyWith(
                    color: TriplyColors.inkMuted,
                    letterSpacing: _revealed ? 0.3 : 1,
                  ),
                ),
            ],
          ),
        ),
        if (number.isNotEmpty)
          IconButton(
            tooltip: _revealed ? 'Hide number' : 'Show number',
            icon: Icon(
              _revealed
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
            onPressed: () => setState(() => _revealed = !_revealed),
          ),
      ],
    );
  }
}
