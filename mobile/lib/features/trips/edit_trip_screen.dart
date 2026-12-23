import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/triply_tokens.dart';
import '../../core/common/triply_feedback.dart';

import '../scanner/ticket_models.dart';
import '../scanner/ticket_review_form.dart';

class EditTripScreen extends StatefulWidget {
  const EditTripScreen({required this.trip, super.key});

  final Map<String, dynamic> trip;

  @override
  State<EditTripScreen> createState() => _EditTripScreenState();
}

class _EditTripScreenState extends State<EditTripScreen> {
  late final TicketDraft _draft;
  Map<String, String> _errors = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft = TicketDraft.fromTripRow(widget.trip);
  }

  void _edited(String key) {
    if (_errors.containsKey(key)) {
      setState(() => _errors = Map.of(_errors)..remove(key));
    }
  }

  Future<void> _save() async {
    if (_saving) return;

    final errors = _draft.validate();
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    final id = widget.trip['id'];

    if (user == null || id == null) {
      context.feedback.error('Could not identify this saved trip.');
      return;
    }

    setState(() => _saving = true);

    try {
      final values = _draft.toTripRow(userId: user.id, now: DateTime.now());

      values
        ..remove('user_id')
        ..remove('status')
        ..['updated_at'] = DateTime.now().toUtc().toIso8601String();

      final updated = await client
          .from('trips')
          .update(values)
          .eq('id', id.toString())
          .eq('user_id', user.id)
          .select('id')
          .maybeSingle();

      if (updated == null) {
        throw StateError(
          'No trip was updated. Check that the ticket still exists '
          'and belongs to the signed-in account.',
        );
      }

      if (!mounted) return;

      context.feedback.success(
        'Your trip details have been updated.',
        title: 'Trip updated',
      );
      Navigator.of(context).pop(true);
    } catch (error, stackTrace) {
      debugPrint('Trip update failed: $error');
      debugPrint(stackTrace.toString());

      if (!mounted) return;

      context.feedback.error(error.toString(), title: 'Update failed');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TriplyColors.canvas,
      appBar: AppBar(title: const Text('Edit trip')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Update your ticket details',
              style: TriplyType.title.copyWith(color: TriplyColors.navy),
            ),
            const SizedBox(height: 6),
            Text(
              'Your saved details are prefilled. Make your changes below.',
              style: TriplyType.caption.copyWith(color: TriplyColors.inkMuted),
            ),
            const SizedBox(height: 20),
            TicketReviewForm(draft: _draft, errors: _errors, onEdited: _edited),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
