import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';
import 'ticket_models.dart';

/// The "Review your trip details" form.
///
/// Shows only the fields that make sense for the ticket's transport, lets the
/// user fix anything the scan got wrong (including the transport itself), and
/// writes every edit straight into [draft]. The parent decides what to do with
/// the draft (validate, save).
class TicketReviewForm extends StatefulWidget {
  const TicketReviewForm({
    required this.draft,
    required this.errors,
    required this.onEdited,
    super.key,
  });

  final TicketDraft draft;

  /// Validation messages by field key (`date` and `time` for the pickers).
  final Map<String, String> errors;

  /// Called with the field key whenever the user changes something, so the
  /// parent can clear that field's error.
  final ValueChanged<String> onEdited;

  @override
  State<TicketReviewForm> createState() => _TicketReviewFormState();
}

class _TicketReviewFormState extends State<TicketReviewForm> {
  final Map<String, TextEditingController> _controllers = {};
  late final TextEditingController _dateController;
  late final TextEditingController _timeController;

  TicketDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    for (final key in TicketDraft.textKeys) {
      _controllers[key] = TextEditingController(text: _draft.values[key] ?? '');
    }
    _dateController = TextEditingController(
      text: _draft.date == null ? '' : formatTicketDate(_draft.date!),
    );
    _timeController = TextEditingController(
      text: _draft.time?.format12() ?? '',
    );
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _dateController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  void _edited(String key) {
    widget.onEdited(key);
    setState(() {});
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _draft.date ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(math.min(now.year, initial.year) - 5),
      lastDate: DateTime(math.max(now.year, initial.year) + 5, 12, 31),
      helpText: 'Departure date',
    );
    if (picked == null || !mounted) return;
    _draft.date = DateTime(picked.year, picked.month, picked.day);
    _dateController.text = formatTicketDate(_draft.date!);
    _edited('date');
  }

  Future<void> _pickTime() async {
    final current = _draft.time;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: current?.hour ?? 9,
        minute: current?.minute ?? 0,
      ),
      helpText: 'Departure time',
    );
    if (picked == null || !mounted) return;
    _draft.time = ClockTime(picked.hour, picked.minute);
    _timeController.text = _draft.time!.format12();
    _edited('time');
  }

  void _setTransport(TicketTransport transport) {
    if (transport == _draft.transport) return;
    _draft.transport = transport;
    _edited('transport');
  }

  @override
  Widget build(BuildContext context) {
    final fields = _draft.fields;
    List<TicketFieldSpec> inSection(TicketSection section) =>
        fields.where((field) => field.section == section).toList();

    final extras = _draft.extras;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSummaryNotice(),
        const SizedBox(height: TriplySpacing.md),
        _TransportPicker(selected: _draft.transport, onSelected: _setTransport),
        const SizedBox(height: TriplySpacing.md),
        _RouteSummary(draft: _draft),
        _SectionTitle(TicketSection.route.title),
        ..._routeFields(inSection(TicketSection.route)),
        const _SectionTitle('Schedule'),
        _padded(
          _pickerField(
            controller: _dateController,
            label: 'Departure date',
            icon: Icons.calendar_today_outlined,
            onTap: _pickDate,
            error: widget.errors['date'],
            helper: _dateHelper(),
          ),
        ),
        _padded(
          _pickerField(
            controller: _timeController,
            label: 'Departure time',
            icon: Icons.schedule_rounded,
            onTap: _pickTime,
            error: widget.errors['time'],
            helper: _draft.time == null ? 'Not found on your ticket' : null,
          ),
        ),
        ..._section(TicketSection.service, inSection(TicketSection.service)),
        ..._section(
          TicketSection.passenger,
          inSection(TicketSection.passenger),
        ),
        if (extras.isNotEmpty) ...[
          const _SectionTitle('Also on your ticket'),
          Text(
            'For reference. These aren’t saved with the trip.',
            style: TriplyType.caption,
          ),
          const SizedBox(height: TriplySpacing.xs),
          Wrap(
            spacing: TriplySpacing.xs,
            runSpacing: TriplySpacing.xs,
            children: [for (final extra in extras) _ExtraChip(extra: extra)],
          ),
        ],
      ],
    );
  }

  String? _dateHelper() {
    if (_draft.date != null) return null;
    final hint = _draft.departureHint;
    if (hint != null) {
      return 'Your ticket shows “$hint” without a year. Please choose the date.';
    }
    return 'Not found on your ticket';
  }

  Widget _buildSummaryNotice() {
    final missing = _draft.missingEssentials;
    if (missing.isEmpty) {
      return _Notice(
        colors: TriplyNoticePalette.success,
        icon: Icons.check_rounded,
        text:
            'We found ${_draft.foundCount} details on your ticket. '
            'Check they’re right, then save.',
      );
    }
    return _Notice(
      colors: TriplyNoticePalette.warning,
      icon: Icons.edit_note_rounded,
      text:
          'We couldn’t find the ${_joinWords(missing)}. '
          'Please add ${missing.length == 1 ? 'it' : 'them'} below.',
    );
  }

  List<Widget> _routeFields(List<TicketFieldSpec> specs) {
    final byKey = {for (final spec in specs) spec.key: spec};
    final widgets = <Widget>[];
    for (final spec in specs) {
      // Codes sit beside their city, so they are drawn together with it.
      if (spec.key == 'origin_code' || spec.key == 'destination_code') {
        continue;
      }
      final codeKey = switch (spec.key) {
        'origin' => 'origin_code',
        'destination' => 'destination_code',
        _ => null,
      };
      final codeSpec = codeKey == null ? null : byKey[codeKey];

      if (codeSpec == null) {
        widgets.add(_padded(_textField(spec)));
      } else {
        widgets.add(
          _padded(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _textField(spec)),
                const SizedBox(width: TriplySpacing.sm),
                Expanded(flex: 2, child: _textField(codeSpec)),
              ],
            ),
          ),
        );
      }
    }
    return widgets;
  }

  List<Widget> _section(TicketSection section, List<TicketFieldSpec> specs) {
    if (specs.isEmpty) return const [];
    return [
      _SectionTitle(section.title),
      for (final spec in specs) _padded(_textField(spec)),
    ];
  }

  Widget _padded(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: TriplySpacing.sm),
    child: child,
  );

  Widget _textField(TicketFieldSpec spec) {
    final controller = _controllers[spec.key]!;
    final missing =
        spec.required &&
        !_draft.foundOnTicket(spec.key) &&
        controller.text.trim().isEmpty;

    return TextField(
      controller: controller,
      style: TriplyType.body,
      textInputAction: TextInputAction.next,
      textCapitalization: switch (spec.textCase) {
        TicketTextCase.none => TextCapitalization.none,
        TicketTextCase.words => TextCapitalization.words,
        TicketTextCase.characters => TextCapitalization.characters,
      },
      onChanged: (value) {
        _draft.values[spec.key] = value;
        _edited(spec.key);
      },
      decoration: InputDecoration(
        labelText: spec.label,
        hintText: spec.hint,
        errorText: widget.errors[spec.key],
        helperText: missing ? 'Not found on your ticket' : null,
        suffixIcon: const Icon(Icons.edit_outlined, size: TriplyIconSize.sm),
      ),
    );
  }

  Widget _pickerField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    String? error,
    String? helper,
  }) {
    return TextField(
      controller: controller,
      readOnly: true,
      onTap: onTap,
      style: TriplyType.body,
      decoration: InputDecoration(
        labelText: label,
        errorText: error,
        helperText: helper,
        helperMaxLines: 3,
        suffixIcon: Icon(icon, size: TriplyIconSize.sm),
      ),
    );
  }
}

/// "a", "a and b", "a, b and c".
String _joinWords(List<String> words) {
  if (words.length <= 1) return words.join();
  return '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        top: TriplySpacing.md,
        bottom: TriplySpacing.sm,
      ),
      child: Text(
        title,
        style: TriplyType.label.copyWith(color: TriplyColors.navy),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.colors, required this.icon, required this.text});

  final TriplyNoticeColors colors;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(TriplySpacing.sm + 2),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(TriplyRadii.control),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: TriplyIconSize.md, color: colors.icon),
          const SizedBox(width: TriplySpacing.sm),
          Expanded(
            child: Text(
              text,
              style: TriplyType.bodySm.copyWith(color: colors.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransportPicker extends StatelessWidget {
  const _TransportPicker({required this.selected, required this.onSelected});

  final TicketTransport selected;
  final ValueChanged<TicketTransport> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ticket type', style: TriplyType.caption),
        const SizedBox(height: TriplySpacing.xs),
        Wrap(
          spacing: TriplySpacing.xs,
          runSpacing: TriplySpacing.xs,
          children: [
            for (final transport in TicketTransport.values)
              ChoiceChip(
                label: Text(transport.label),
                selected: transport == selected,
                showCheckmark: false,
                selectedColor: TriplyColors.skyTint,
                backgroundColor: TriplyColors.surface,
                side: BorderSide(
                  color: transport == selected
                      ? TriplyColors.skyDeep
                      : TriplyColors.outline,
                ),
                labelStyle: TriplyType.bodySm.copyWith(
                  color: TriplyColors.navy,
                  fontWeight: transport == selected
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
                onSelected: (_) => onSelected(transport),
              ),
          ],
        ),
      ],
    );
  }
}

/// The trip at a glance: from → to, when, and who runs it. Updates live as
/// the user edits the fields below.
class _RouteSummary extends StatelessWidget {
  const _RouteSummary({required this.draft});

  final TicketDraft draft;

  IconData get _icon => switch (draft.transport) {
    TicketTransport.flight => Icons.flight_takeoff_rounded,
    TicketTransport.train => Icons.train_outlined,
    TicketTransport.bus => Icons.directions_bus_outlined,
    TicketTransport.other => Icons.arrow_forward_rounded,
  };

  @override
  Widget build(BuildContext context) {
    String value(String key) => (draft.values[key] ?? '').trim();

    final date = draft.date;
    final time = draft.time;
    final when = [
      if (date != null) formatTicketDate(date),
      if (time != null) time.format12(),
    ].join(' · ');
    final service = [
      value('carrier'),
      value('service_number'),
    ].where((part) => part.isNotEmpty).join(' · ');

    return Container(
      padding: const EdgeInsets.all(TriplySpacing.md),
      decoration: BoxDecoration(
        color: TriplyColors.navy,
        borderRadius: BorderRadius.circular(TriplyRadii.control + 4),
        boxShadow: TriplyShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Endpoint(
                  code: value('origin_code'),
                  place: value('origin'),
                  alignEnd: false,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TriplySpacing.sm,
                ),
                child: Icon(_icon, color: TriplyColors.sky),
              ),
              Expanded(
                child: _Endpoint(
                  code: value('destination_code'),
                  place: value('destination'),
                  alignEnd: true,
                ),
              ),
            ],
          ),
          if (when.isNotEmpty || service.isNotEmpty) ...[
            const SizedBox(height: TriplySpacing.sm),
            Divider(color: Colors.white.withValues(alpha: 0.18), height: 1),
            const SizedBox(height: TriplySpacing.sm),
            if (when.isNotEmpty)
              Text(
                when,
                style: TriplyType.bodySm.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (service.isNotEmpty)
              Text(
                service,
                style: TriplyType.caption.copyWith(
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Endpoint extends StatelessWidget {
  const _Endpoint({
    required this.code,
    required this.place,
    required this.alignEnd,
  });

  final String code;
  final String place;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final primary = code.isNotEmpty ? code : place;
    final secondary = code.isNotEmpty ? place : '';
    final align = alignEnd ? TextAlign.end : TextAlign.start;

    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          primary.isEmpty ? 'Not set' : primary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: TriplyType.headline.copyWith(
            color: primary.isEmpty
                ? Colors.white.withValues(alpha: 0.5)
                : Colors.white,
            fontSize: primary.length > 8 ? 18 : 26,
          ),
        ),
        if (secondary.isNotEmpty)
          Text(
            secondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: TriplyType.caption.copyWith(
              color: Colors.white.withValues(alpha: 0.78),
            ),
          ),
      ],
    );
  }
}

class _ExtraChip extends StatelessWidget {
  const _ExtraChip({required this.extra});

  final TicketExtra extra;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: TriplySpacing.sm + 2,
        vertical: TriplySpacing.xs,
      ),
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${extra.label}  ',
              style: TriplyType.caption.copyWith(color: TriplyColors.inkMuted),
            ),
            TextSpan(
              text: extra.value,
              style: TriplyType.bodySm.copyWith(
                color: TriplyColors.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
