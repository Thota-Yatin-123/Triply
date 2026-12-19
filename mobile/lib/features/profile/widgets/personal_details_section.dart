import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import '../profile_identity.dart';
import 'profile_common.dart';

/// Name and phone number, with an inline edit mode (Save / Cancel).
/// Persists through [onSave], which writes to Supabase user metadata.
class PersonalDetailsSection extends StatefulWidget {
  const PersonalDetailsSection({
    super.key,
    required this.identity,
    required this.onSave,
  });

  final ProfileIdentity identity;

  /// Returns null on success, or a user-facing error message.
  final Future<String?> Function(String first, String last, String phone)
  onSave;

  @override
  State<PersonalDetailsSection> createState() => _PersonalDetailsSectionState();
}

class _PersonalDetailsSectionState extends State<PersonalDetailsSection> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _first = TextEditingController();
  late final TextEditingController _last = TextEditingController();
  late final TextEditingController _phone = TextEditingController();
  final _lastFocus = FocusNode();
  final _phoneFocus = FocusNode();

  bool _editing = false;
  bool _saving = false;
  ProfileMessage? _message;

  @override
  void initState() {
    super.initState();
    for (final c in [_first, _last, _phone]) {
      c.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
    _lastFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (_editing && mounted) setState(() {});
  }

  bool get _dirty {
    final id = widget.identity;
    return _first.text.trim() != id.firstName ||
        _last.text.trim() != id.lastName ||
        _phone.text.trim() != id.phone;
  }

  void _beginEdit() {
    final id = widget.identity;
    _first.text = id.firstName;
    _last.text = id.lastName;
    _phone.text = id.phone;
    setState(() {
      _editing = true;
      _message = null;
    });
  }

  void _cancel() {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _editing = false;
      _message = null;
    });
  }

  Future<void> _save() async {
    if (_saving || !_dirty) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _message = null;
    });

    final error = await widget.onSave(
      _first.text.trim(),
      _last.text.trim(),
      _phone.text.trim(),
    );
    if (!mounted) return;

    setState(() {
      _saving = false;
      if (error == null) {
        _editing = false;
        _message = ProfileMessage.success('Your details have been updated.');
      } else {
        _message = ProfileMessage.error(error);
      }
    });
  }

  String? _validatePhone(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7 || digits.length > 15) {
      return 'Enter a valid phone number';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final duration = TriplyMotion.of(context, TriplyMotion.quick);

    return ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: ProfileSectionTitle(
                  title: 'Personal details',
                  icon: Icons.person_outline_rounded,
                ),
              ),
              if (!_editing)
                IconButton(
                  onPressed: _beginEdit,
                  tooltip: 'Edit personal details',
                  style: IconButton.styleFrom(
                    backgroundColor: TriplyColors.skyTint,
                    foregroundColor: TriplyColors.skyDeep,
                    minimumSize: const Size(
                      TriplySizes.minTapTarget,
                      TriplySizes.minTapTarget,
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          const SizedBox(height: TriplySpacing.xs),
          AnimatedSize(
            duration: duration,
            curve: TriplyMotion.curve,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: duration,
              child: _editing ? _form() : _summary(),
            ),
          ),
          ProfileNoticeSlot(
            message: _message,
            onDismissed: () => setState(() => _message = null),
          ),
        ],
      ),
    );
  }

  Widget _summary() {
    final id = widget.identity;
    String valueOrHint(String v) => v.isEmpty ? 'Not added yet' : v;

    return Column(
      key: const ValueKey('summary'),
      children: [
        ProfileRow(
          icon: Icons.badge_outlined,
          title: 'First name',
          subtitle: valueOrHint(id.firstName),
        ),
        const Divider(),
        ProfileRow(
          icon: Icons.badge_outlined,
          title: 'Last name',
          subtitle: valueOrHint(id.lastName),
        ),
        const Divider(),
        ProfileRow(
          icon: Icons.phone_outlined,
          title: 'Phone number',
          subtitle: valueOrHint(id.phone),
        ),
      ],
    );
  }

  Widget _form() {
    return KeyedSubtree(
      key: const ValueKey('form'),
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: TriplySpacing.xs),
              TextFormField(
                controller: _first,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.givenName],
                inputFormatters: [LengthLimitingTextInputFormatter(40)],
                onFieldSubmitted: (_) => _lastFocus.requestFocus(),
                decoration: const InputDecoration(
                  labelText: 'First name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: TriplySpacing.sm),
              TextFormField(
                controller: _last,
                focusNode: _lastFocus,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.familyName],
                inputFormatters: [LengthLimitingTextInputFormatter(40)],
                onFieldSubmitted: (_) => _phoneFocus.requestFocus(),
                decoration: const InputDecoration(
                  labelText: 'Last name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: TriplySpacing.sm),
              TextFormField(
                controller: _phone,
                focusNode: _phoneFocus,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.telephoneNumber],
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s()]')),
                  LengthLimitingTextInputFormatter(24),
                ],
                validator: _validatePhone,
                onFieldSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: TriplySpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : _cancel,
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: TriplySpacing.sm),
                  Expanded(
                    child: FilledButton(
                      onPressed: (_saving || !_dirty) ? null : _save,
                      child: _saving
                          ? const ProfileSpinner(color: TriplyColors.skyDeep)
                          : const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
