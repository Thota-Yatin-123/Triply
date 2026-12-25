import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/triply_tokens.dart';
import 'train_insights_screen.dart';
import 'flight_insights_screen.dart';

class PersonalTripDetailScreen extends StatelessWidget {
  const PersonalTripDetailScreen({required this.trip, super.key});

  final Map<String, dynamic> trip;

  String _value(String key, [String fallback = '']) {
    final value = trip[key] ?? trip[fallback];
    return value?.toString().trim() ?? '';
  }

  String _titleCase(String value) {
    if (value.isEmpty) return '';
    return value
        .split(RegExp(r'[\s_-]+'))
        .where((part) => part.isNotEmpty)
        .map(
          (part) =>
              '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  DateTime get _departure {
    final value = trip['departure'];
    if (value is DateTime) return value;
    return DateTime.parse(value.toString()).toLocal();
  }

  String _date(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String _displayClock(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(value.trim());
    if (match == null) return value;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return value;
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$hour12:${minute.toString().padLeft(2, '0')} ${hour < 12 ? 'AM' : 'PM'}';
  }

  String _time(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    return '$hour:${date.minute.toString().padLeft(2, '0')} ${date.hour >= 12 ? 'PM' : 'AM'}';
  }

  Widget _detail(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TriplyType.bodySm.copyWith(
                color: TriplyColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    final visible = children.where((child) => child is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: TriplyColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TriplyType.title.copyWith(color: TriplyColors.ink),
          ),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final departure = _departure;
    final transport = _titleCase(_value('transport'));
    final origin = _value('origin', 'from');
    final destination = _value('destination', 'to');
    final originCode = _value('from_code');
    final destinationCode = _value('to_code');
    final carrier = _value('carrier');
    final service = _value('service_number');
    final passenger = _value('passenger');
    final booking = _value('booking_reference');
    final status = _titleCase(_value('status'));
    final isCompleted = _value('status').toLowerCase() == 'completed';
    final attachmentPath = _value('ticket_file_path');
    final attachmentName = _value('ticket_file_name');
    final attachmentType = _value('ticket_file_type');

    final hasPassengerDetails = passenger.isNotEmpty || booking.isNotEmpty;

    final showTrainInsights =
        !isCompleted &&
        transport.toLowerCase() == 'train' &&
        service.isNotEmpty;

    return Scaffold(
      backgroundColor: TriplyColors.canvas,
      appBar: AppBar(
        title: Text(isCompleted ? 'Travel History' : 'Ticket details'),
        backgroundColor: TriplyColors.canvas,
        foregroundColor: TriplyColors.ink,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: TriplyColors.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: TriplyColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      transport == 'Flight'
                          ? Icons.flight_rounded
                          : transport == 'Train'
                          ? Icons.train_rounded
                          : transport == 'Bus'
                          ? Icons.directions_bus_rounded
                          : Icons.confirmation_number_outlined,
                      color: TriplyColors.skyDeep,
                      size: 21,
                    ),
                    const SizedBox(width: 9),
                    Text(
                      transport,
                      style: TriplyType.label.copyWith(
                        color: TriplyColors.skyDeep,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      status,
                      style: TriplyType.caption.copyWith(
                        color: TriplyColors.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 30),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            originCode.isNotEmpty ? originCode : 'FROM',
                            style: TriplyType.caption.copyWith(
                              color: TriplyColors.skyDeep,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            origin.isEmpty ? 'Origin unavailable' : origin,
                            style: TriplyType.title.copyWith(
                              color: TriplyColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                        top: 12,
                        left: 8,
                        right: 8,
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: TriplyColors.skyDeep,
                        size: 25,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            destinationCode.isNotEmpty ? destinationCode : 'TO',
                            style: TriplyType.caption.copyWith(
                              color: TriplyColors.skyDeep,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            destination.isEmpty
                                ? 'Destination unavailable'
                                : destination,
                            textAlign: TextAlign.end,
                            style: TriplyType.title.copyWith(
                              color: TriplyColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 25),
                const Divider(height: 1),
                const SizedBox(height: 17),
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 17,
                      color: TriplyColors.inkMuted,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        _date(departure),
                        style: TriplyType.bodySm.copyWith(
                          color: TriplyColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      _time(departure),
                      style: TriplyType.bodySm.copyWith(
                        color: TriplyColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (isCompleted)
            _section('Journey Completed', [
              _detail('Travel Date', _date(departure)),
              _detail('Operator', carrier),
              _detail('Service', service),
              const Text(
                'This journey has been marked as completed.',
                style: TextStyle(color: TriplyColors.inkMuted),
              ),
            ]),
          if (!isCompleted && _value('id').isNotEmpty)
            _MarkJourneyComplete(tripId: _value('id')),
          if (isCompleted || !showTrainInsights)
            _section(isCompleted ? 'Travel Record' : 'Journey', [
              _detail('Carrier / Operator', carrier),
              _detail('Service Number', service),
            ]),
          if (!isCompleted &&
              transport.toLowerCase() == 'flight' &&
              service.isNotEmpty)
            FlightInsightsScreen(
              flightNumber: service,
              departureDate: departure,
            ),
          if (showTrainInsights)
            TrainInsightsScreen(
              tripId: _value('id'),
              trainNumber: service,
              journeyDate: departure.toIso8601String().split('T').first,
              stationCode: _value('from_code').isNotEmpty
                  ? _value('from_code')
                  : _value('boarding_point').isNotEmpty
                  ? _value('boarding_point')
                  : _value('origin').toUpperCase().contains('KATPAD')
                  ? 'KPD'
                  : '',
              coach: _value('coach'),
              pnr: booking,
              originName: origin,
              originCode: originCode,
              destinationName: destination,
              destinationCode: destinationCode,
              carrierName: carrier,
              passenger: passenger,
              seat: _value('seat'),
              reservationStatus: _value('reservation_status'),
            ),
          if (showTrainInsights) const SizedBox(height: 14),
          if (!showTrainInsights)
            _section('Passenger & Booking', [
              _detail('Passenger', passenger),
              _detail(
                transport == 'Train' ? 'PNR' : 'Booking reference',
                booking,
              ),
              if (!hasPassengerDetails)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'Passenger and booking details were not saved with this ticket.',
                    style: TriplyType.bodySm.copyWith(
                      color: TriplyColors.inkMuted,
                    ),
                  ),
                ),
            ]),
          _section('Additional Details', [
            if (!showTrainInsights) ...[
              _detail('Seat / Berth', _value('seat')),
              _detail('Boarding Point', _value('boarding_point')),
            ],
            _detail('Dropping Point', _value('dropping_point')),
            _detail('Boarding Time', _displayClock(_value('boarding_time'))),
            _detail('Arrival Time', _displayClock(_value('arrival_time'))),
            _detail('Travel Class', _value('travel_class')),
          ]),
          if (attachmentPath.isNotEmpty)
            _section('Original Ticket', [
              _TicketAttachment(
                path: attachmentPath,
                fileName: attachmentName,
                contentType: attachmentType,
              ),
            ]),
        ],
      ),
    );
  }
}

class _MarkJourneyComplete extends StatefulWidget {
  const _MarkJourneyComplete({required this.tripId});

  final String tripId;

  @override
  State<_MarkJourneyComplete> createState() => _MarkJourneyCompleteState();
}

class _MarkJourneyCompleteState extends State<_MarkJourneyComplete> {
  bool _saving = false;

  Future<void> _complete() async {
    if (_saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Complete this journey?'),
        content: const Text(
          'This will move the trip into Travel History and turn off live tracking.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Yes, complete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please sign in again to update this trip.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final updated = await client
          .from('trips')
          .update({'status': 'completed'})
          .eq('id', widget.tripId)
          .eq('user_id', user.id)
          .select('id')
          .maybeSingle();

      if (updated == null) {
        throw StateError('The trip could not be updated.');
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Journey moved to Travel History.')),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not complete this journey. Please try again.'),
        ),
      );
      debugPrint('Trip completion failed: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _saving ? null : _complete,
          icon: _saving
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_circle_outline),
          label: Text(_saving ? 'Updating...' : 'Mark Journey Complete'),
        ),
      ),
    );
  }
}

class _TicketAttachment extends StatefulWidget {
  const _TicketAttachment({
    required this.path,
    required this.fileName,
    required this.contentType,
  });

  final String path;
  final String fileName;
  final String contentType;

  @override
  State<_TicketAttachment> createState() => _TicketAttachmentState();
}

class _TicketAttachmentState extends State<_TicketAttachment> {
  late Future<Uint8List> _fileFuture;

  @override
  void initState() {
    super.initState();
    _fileFuture = _download();
  }

  @override
  void didUpdateWidget(covariant _TicketAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _fileFuture = _download();
    }
  }

  Future<Uint8List> _download() {
    return Supabase.instance.client.storage
        .from('trip-tickets')
        .download(widget.path);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _fileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 180,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Could not load the original ticket. Check your connection and try again.',
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
          );
        }

        final bytes = snapshot.data!;
        final isPdf =
            widget.contentType == 'application/pdf' ||
            widget.fileName.toLowerCase().endsWith('.pdf');

        if (isPdf) {
          return SizedBox(
            height: 560,
            child: PdfViewer.data(
              bytes,
              sourceName: widget.fileName.isEmpty
                  ? 'ticket.pdf'
                  : widget.fileName,
            ),
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Image.memory(
              bytes,
              width: double.infinity,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Padding(
                padding: EdgeInsets.all(16),
                child: Text('This ticket image could not be displayed.'),
              ),
            ),
          ),
        );
      },
    );
  }
}
