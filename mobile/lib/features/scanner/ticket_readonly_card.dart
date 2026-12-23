import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';
import 'ticket_models.dart';
import 'ticket_motion.dart';

/// One label and value on the read-only ticket.
typedef _Detail = ({String label, String value});

/// The recognised ticket at a glance: the journey first, then everything else
/// grouped underneath. Presentation only; it never changes [draft].
class TicketReadonlyCard extends StatelessWidget {
  const TicketReadonlyCard({
    required this.draft,
    this.onEdit,
    this.arrival,
    super.key,
  });

  final TicketDraft draft;

  /// Shows a pencil beside the heading when provided.
  final VoidCallback? onEdit;

  /// Extra journey information drawn under the departure, inside the same
  /// panel.
  final Widget? arrival;

  String _value(String key) => (draft.values[key] ?? '').trim();

  List<_Detail> _details(Map<String, String> entries) => [
    for (final entry in entries.entries)
      if (entry.value.trim().isNotEmpty)
        (label: entry.key, value: entry.value.trim()),
  ];

  IconData get _transportIcon => switch (draft.transport) {
    TicketTransport.flight => Icons.flight_takeoff_rounded,
    TicketTransport.train => Icons.train_outlined,
    TicketTransport.bus => Icons.directions_bus_outlined,
    TicketTransport.other => Icons.confirmation_number_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final date = draft.date == null ? null : formatTicketDate(draft.date!);
    final time = draft.time?.format12();

    final stops = _details({
      'Boarding point': _value('boarding_point'),
      'Dropping point': _value('dropping_point'),
    });
    final service = _details({
      'Carrier / operator': _value('carrier'),
      'Service number': _value('service_number'),
    });
    final passenger = _details({
      'Passenger': _value('passenger'),
      draft.transport == TicketTransport.train ? 'PNR' : 'Booking reference':
          _value('booking_reference'),
      'Coach': _value('coach'),
      'Seat / berth': _value('seat'),
    });
    final extras = <_Detail>[
      for (final extra in draft.extras)
        if (extra.value.trim().isNotEmpty)
          (label: extra.label, value: extra.value),
    ];

    return Card(
      margin: EdgeInsets.zero,
      color: TriplyColors.surface,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: TriplyColors.inkMuted.withValues(alpha: 0.18)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(TriplySpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeading(),
            FadeSlideIn(child: _buildJourney(date, time)),
            if (stops.isNotEmpty)
              FadeSlideIn(order: 1, child: _Section(details: stops)),
            if (service.isNotEmpty)
              FadeSlideIn(
                order: 1,
                child: _Section(title: 'Service', details: service),
              ),
            if (passenger.isNotEmpty)
              FadeSlideIn(
                order: 2,
                child: _Section(
                  title: 'Passenger & booking',
                  details: passenger,
                ),
              ),
            if (extras.isNotEmpty)
              FadeSlideIn(
                order: 3,
                child: _Section(title: 'Additional details', details: extras),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeading() {
    return Padding(
      padding: const EdgeInsets.only(left: TriplySpacing.xxs),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TriplySizes.minTapTarget),
        child: Row(
          children: [
            const Icon(
              Icons.confirmation_number_outlined,
              color: TriplyColors.navy,
            ),
            const SizedBox(width: TriplySpacing.xs),
            Expanded(
              child: Text(
                '${draft.transport.label} ticket',
                style: const TextStyle(
                  color: TriplyColors.navy,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (onEdit != null)
              PressScale(
                child: IconButton(
                  onPressed: onEdit,
                  tooltip: 'Edit ticket details',
                  icon: const Icon(Icons.edit_outlined),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.only(right: TriplySpacing.xxs),
                child: Icon(
                  Icons.verified_outlined,
                  color: TriplyColors.inkMuted,
                  size: 19,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildJourney(String? date, String? time) {
    final origin = _value('origin');
    final originCode = _value('origin_code');
    final destination = _value('destination');
    final destinationCode = _value('destination_code');
    final hasRoute = [
      origin,
      originCode,
      destination,
      destinationCode,
    ].any((part) => part.isNotEmpty);

    final blocks = <Widget>[
      if (hasRoute)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Endpoint(
                role: 'From',
                place: origin,
                code: originCode,
                alignEnd: false,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: TriplySpacing.xs,
                vertical: TriplySpacing.xxs,
              ),
              child: Icon(_transportIcon, color: TriplyColors.skyDeep),
            ),
            Expanded(
              child: _Endpoint(
                role: 'To',
                place: destination,
                code: destinationCode,
                alignEnd: true,
              ),
            ),
          ],
        ),
      if (date != null || time != null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  draft.transport == TicketTransport.flight
                      ? Icons.flight_takeoff_rounded
                      : draft.transport == TicketTransport.train
                      ? Icons.train_rounded
                      : draft.transport == TicketTransport.bus
                      ? Icons.directions_bus_rounded
                      : Icons.trip_origin_rounded,
                  size: TriplyIconSize.sm,
                  color: TriplyColors.skyDeep,
                ),
                const SizedBox(width: TriplySpacing.xs),
                Text(
                  'Scheduled departure',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: TriplySpacing.xs),
            Row(
              children: [
                if (date != null)
                  Expanded(
                    child: _IconValue(
                      icon: Icons.calendar_today_outlined,
                      label: 'Departure date',
                      value: date,
                    ),
                  ),
                if (time != null)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _IconValue(
                        icon: Icons.schedule_rounded,
                        label: 'Departure time',
                        value: time,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ?arrival,
    ];

    if (blocks.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(TriplySpacing.sm),
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(TriplySpacing.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, block) in blocks.indexed) ...[
            if (index > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: TriplySpacing.sm),
                child: Divider(color: TriplyColors.sky),
              ),
            block,
          ],
        ],
      ),
    );
  }
}

/// A city (or station) with its code. The code leads when there is one.
class _Endpoint extends StatelessWidget {
  const _Endpoint({
    required this.role,
    required this.place,
    required this.code,
    required this.alignEnd,
  });

  final String role;
  final String place;
  final String code;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final primary = code.isNotEmpty ? code : place;
    final secondary = code.isNotEmpty ? place : '';
    final align = alignEnd ? TextAlign.end : TextAlign.start;

    return Semantics(
      label: role,
      child: Column(
        crossAxisAlignment: alignEnd
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(
            primary.isEmpty ? '—' : primary,
            textAlign: align,
            style: primary.length > 8
                ? TriplyType.title.copyWith(color: TriplyColors.navy)
                : TriplyType.headline.copyWith(color: TriplyColors.navy),
          ),
          if (secondary.isNotEmpty)
            Text(secondary, textAlign: align, style: TriplyType.caption),
        ],
      ),
    );
  }
}

/// A value introduced by an icon instead of a written label.
class _IconValue extends StatelessWidget {
  const _IconValue({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: TriplyIconSize.sm, color: TriplyColors.skyDeep),
          const SizedBox(width: TriplySpacing.xs),
          Flexible(
            child: Text(
              value,
              style: TriplyType.bodySm.copyWith(
                color: TriplyColors.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A group of details in two columns. Long values, and large system text,
/// take the full width so nothing is cut off.
class _Section extends StatelessWidget {
  const _Section({required this.details, this.title});

  final String? title;
  final List<_Detail> details;

  static const int _longValue = 18;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TriplySpacing.xxs,
        TriplySpacing.md,
        TriplySpacing.xxs,
        TriplySpacing.xxs,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final full = constraints.maxWidth;
          final half = (full - TriplySpacing.md) / 2;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Text(
                  title!.toUpperCase(),
                  style: const TextStyle(
                    color: TriplyColors.inkMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: TriplySpacing.xs),
              ],
              Wrap(
                spacing: TriplySpacing.md,
                runSpacing: TriplySpacing.sm,
                children: [
                  for (final detail in details)
                    SizedBox(
                      width: largeText || detail.value.length > _longValue
                          ? full
                          : half,
                      child: MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              detail.label,
                              style: const TextStyle(
                                color: TriplyColors.inkMuted,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              detail.value,
                              style: const TextStyle(
                                color: TriplyColors.navy,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
