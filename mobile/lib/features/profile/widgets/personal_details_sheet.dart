import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/common/triply_feedback.dart';
import '../../../core/theme/triply_tokens.dart';
import '../profile_identity.dart';
import 'profile_common.dart';

Future<void> showPersonalDetailsSheet(
  BuildContext context, {
  required ProfileIdentity identity,
  required Future<String?> Function(String first, String last, String phone)
  onSave,
}) {
  return showProfileSheet<void>(
    context,
    form: true,
    child: _DetailsSheet(identity: identity, onSave: onSave),
  );
}

class _DetailsSheet extends StatefulWidget {
  const _DetailsSheet({required this.identity, required this.onSave});

  final ProfileIdentity identity;
  final Future<String?> Function(String, String, String) onSave;

  @override
  State<_DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends State<_DetailsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _first = TextEditingController(text: widget.identity.firstName);
  late final _last = TextEditingController(text: widget.identity.lastName);
  late final _phone = TextEditingController(text: widget.identity.phone);
  bool _saving = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _first.text.trim() != widget.identity.firstName ||
      _last.text.trim() != widget.identity.lastName ||
      _phone.text.trim() != widget.identity.phone;

  Future<void> _save() async {
    if (_saving || !_dirty) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final feedback = context.feedback;
    setState(() => _saving = true);
    final error = await widget.onSave(
      _first.text.trim(),
      _last.text.trim(),
      _phone.text.trim(),
    );
    if (error == null) {
      feedback.success('Details updated.');
      if (mounted) Navigator.of(context).pop();
    } else {
      feedback.error(error);
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(TextEditingController controller, String label, String hint) {
    return Padding(
      padding: const EdgeInsets.only(bottom: TriplySpacing.sm),
      child: TextFormField(
        controller: controller,
        enabled: !_saving,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: [hint],
        inputFormatters: [LengthLimitingTextInputFormatter(40)],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ProfileSheetBody(
      title: 'Personal details',
      canClose: !_saving,
      children: [
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(_first, 'First name', AutofillHints.givenName),
                _field(_last, 'Last name', AutofillHints.familyName),
                TextFormField(
                  controller: _phone,
                  enabled: !_saving,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s()]')),
                    LengthLimitingTextInputFormatter(24),
                  ],
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.isEmpty) return null;
                    final digits = text.replaceAll(RegExp(r'\D'), '').length;
                    return digits < 7 || digits > 15
                        ? 'Enter a valid phone number'
                        : null;
                  },
                  onChanged: (_) => setState(() {}),
                  onFieldSubmitted: (_) => _save(),
                  decoration: const InputDecoration(labelText: 'Phone number'),
                ),
                const SizedBox(height: TriplySpacing.md),
                FilledButton(
                  onPressed: _saving || !_dirty ? null : _save,
                  child: _saving ? const ProfileSpinner() : const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
