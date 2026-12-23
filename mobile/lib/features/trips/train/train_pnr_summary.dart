import 'train_formatters.dart';

/// How a reservation status should feel on screen.
enum ReservationTone { confirmed, pending, cancelled, neutral }

/// A reservation status in plain language.
class ReservationStatus {
  const ReservationStatus({
    required this.title,
    required this.tone,
    this.explanation = '',
    this.seatNote = '',
  });

  /// "Confirmed", "Waiting list (position 12)"...
  final String title;
  final ReservationTone tone;

  /// One or two simple sentences about what the status means.
  final String explanation;

  /// "Coach B2, seat 34, Upper berth" when the status carried one.
  final String seatNote;
}

const _waitingListNames = {
  'GNWL': 'General waiting list',
  'RLWL': 'Remote location waiting list',
  'PQWL': 'Pooled quota waiting list',
  'RSWL': 'Roadside station waiting list',
  'TQWL': 'Tatkal quota waiting list',
  'RLGN': 'Remote location general waiting list',
  'WL': 'Waiting list',
};

const _berthNames = {
  'LB': 'Lower berth',
  'MB': 'Middle berth',
  'UB': 'Upper berth',
  'SL': 'Side lower berth',
  'SU': 'Side upper berth',
};

const _waitingExplanation =
    'Your ticket is not confirmed yet. It confirms if enough passengers '
    'ahead of you cancel. If it is still waiting when the final chart is '
    'prepared, you usually cannot travel on it.';

const _racExplanation =
    'You can board and travel, but you share a berth with another '
    'passenger. You get a full berth if someone cancels.';

/// Turns a railway status such as "CNF", "RAC 12" or "GNWL 24/WL 17" into
/// words. Unknown statuses are tidied up and shown as they are.
ReservationStatus describeReservationStatus(String raw) {
  var text = cleanText(raw).toUpperCase();
  if (text.isEmpty) {
    return const ReservationStatus(
      title: 'Not available',
      tone: ReservationTone.neutral,
    );
  }

  // "GNWL 24/WL 17": booked as GNWL 24, currently WL 17. Describe the
  // current part.
  if (text.contains('/')) {
    final parts = text.split('/').map((p) => p.trim()).toList();
    final last = parts.last;
    final isPosition = RegExp(r'^[A-Z]+\s*\d+$').hasMatch(last);
    if (isPosition && RegExp(r'^[A-Z]+\s*\d+$').hasMatch(parts.first)) {
      text = last;
    }
  }

  // A confirmed seat: "B2, 34, UPPER" or "CNF/S5/23/LB".
  final seat = RegExp(
    r'^(?:CNF[,/ ]+)?([A-Z]{1,2}\d{1,2})[,/ ]+(\d{1,3})(?:[,/ ]+([A-Z]{2,5}))?$',
  ).firstMatch(text);
  if (seat != null) {
    final berthRaw = seat.group(3) ?? '';
    final berth = _berthNames[berthRaw] ?? humanizeWords(berthRaw);
    final note = StringBuffer('Coach ${seat.group(1)}, seat ${seat.group(2)}');
    if (berth.isNotEmpty) note.write(', ${berth.toLowerCase()}');
    return ReservationStatus(
      title: 'Confirmed',
      tone: ReservationTone.confirmed,
      seatNote: note.toString(),
    );
  }

  if (text == 'CNF' || text == 'CONFIRMED') {
    return const ReservationStatus(
      title: 'Confirmed',
      tone: ReservationTone.confirmed,
      explanation: 'Your seat or berth is booked.',
    );
  }

  final rac = RegExp(r'^RAC\s*(\d+)?$').firstMatch(text);
  if (rac != null) {
    final position = rac.group(1);
    return ReservationStatus(
      title: position == null
          ? 'Reservation Against Cancellation'
          : 'Reservation Against Cancellation (position $position)',
      tone: ReservationTone.pending,
      explanation: _racExplanation,
    );
  }

  final waiting = RegExp(r'^(GNWL|RLWL|PQWL|RSWL|TQWL|RLGN|WL)\s*(\d+)?$')
      .firstMatch(text);
  if (waiting != null) {
    final name = _waitingListNames[waiting.group(1)] ?? 'Waiting list';
    final position = waiting.group(2);
    return ReservationStatus(
      title: position == null ? name : '$name (position $position)',
      tone: ReservationTone.pending,
      explanation: _waitingExplanation,
    );
  }

  if (text == 'CAN' || text == 'CANCELLED' || text == 'CANCELED') {
    return const ReservationStatus(
      title: 'Cancelled',
      tone: ReservationTone.cancelled,
    );
  }

  return ReservationStatus(
    title: humanizeWords(text),
    tone: ReservationTone.neutral,
  );
}

/// One passenger's line in a PNR check.
class PnrPassengerSummary {
  const PnrPassengerSummary({
    required this.label,
    required this.status,
    this.bookedAs,
  });

  final String label;
  final ReservationStatus status;

  /// Original status when it differs from the current one, in words
  /// ("Waiting list (position 24)").
  final String? bookedAs;
}

class PnrSummary {
  const PnrSummary({required this.passengers, this.chartNote = ''});

  final List<PnrPassengerSummary> passengers;

  /// "Final chart prepared" / "Final chart not prepared yet", if reported.
  final String chartNote;

  bool get isEmpty => passengers.isEmpty;
}

String _norm(String key) => key.toLowerCase().replaceAll(RegExp('[^a-z]'), '');

/// Finds the passengers in a PNR response without relying on one exact
/// layout: the first list of objects that carry a status wins.
PnrSummary summarisePnr(Map<String, dynamic> data) {
  final rows =
      _findStatusRows(data, 0, allowFlat: false) ??
      _findStatusRows(data, 0, allowFlat: true);
  final passengers = <PnrPassengerSummary>[];

  if (rows != null) {
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final current = _pick(row, const [
        'currentstatus',
        'currentstatusdetails',
        'status',
      ]);
      final booking = _pick(row, const [
        'bookingstatus',
        'bookingstatusdetails',
      ]);
      final primary = current.isNotEmpty ? current : booking;
      if (primary.isEmpty) continue;

      final described = describeReservationStatus(primary);
      String? bookedAs;
      if (booking.isNotEmpty && current.isNotEmpty && booking != current) {
        bookedAs = describeReservationStatus(booking).title;
      }

      // Coach and berth reported next to the status.
      final coach = _pick(row, const ['coach', 'coachposition', 'coachnumber']);
      final berth = _pick(row, const [
        'berth',
        'berthnumber',
        'seat',
        'seatnumber',
      ]);
      var status = described;
      if (described.seatNote.isEmpty &&
          described.tone == ReservationTone.confirmed &&
          (coach.isNotEmpty || berth.isNotEmpty)) {
        final bits = [
          if (coach.isNotEmpty) 'Coach ${coach.toUpperCase()}',
          if (berth.isNotEmpty) 'seat ${berth.toUpperCase()}',
        ];
        status = ReservationStatus(
          title: described.title,
          tone: described.tone,
          explanation: described.explanation,
          seatNote: bits.join(', '),
        );
      }

      passengers.add(
        PnrPassengerSummary(
          label: rows.length > 1 ? 'Passenger ${i + 1}' : 'Your booking',
          status: status,
          bookedAs: bookedAs,
        ),
      );
    }
  }

  return PnrSummary(passengers: passengers, chartNote: _chartNote(data, 0));
}

String _pick(Map<String, dynamic> row, List<String> keys) {
  for (final wanted in keys) {
    for (final entry in row.entries) {
      if (_norm(entry.key) == wanted) {
        final value = cleanText(entry.value);
        if (value.isNotEmpty) return value;
      }
    }
  }
  return '';
}

List<Map<String, dynamic>>? _findStatusRows(
  Object? node,
  int depth, {
  required bool allowFlat,
}) {
  if (depth > 4) return null;
  if (node is List) {
    final maps = node
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final hasStatus = maps.any(
      (m) => m.keys.any((k) => _norm(k).contains('status')),
    );
    if (!allowFlat && maps.isNotEmpty && hasStatus) return maps;
    for (final item in node) {
      final found = _findStatusRows(item, depth + 1, allowFlat: allowFlat);
      if (found != null) return found;
    }
  } else if (node is Map) {
    final self = Map<String, dynamic>.from(node);
    for (final value in self.values) {
      final found = _findStatusRows(value, depth + 1, allowFlat: allowFlat);
      if (found != null) return found;
    }
    // A single, flat booking: the map itself carries the status.
    if (allowFlat && _hasOwnStatus(self)) return [self];
  }
  return null;
}

bool _hasOwnStatus(Map<String, dynamic> map) {
  return map.entries.any((entry) {
    final key = _norm(entry.key);
    return key.contains('status') &&
        !key.contains('chart') &&
        cleanText(entry.value).isNotEmpty;
  });
}

String _chartNote(Object? node, int depth) {
  if (depth > 2 || node is! Map) return '';
  for (final entry in node.entries) {
    final key = _norm(entry.key.toString());
    if (key == 'chartstatus' || key == 'chartprepared') {
      final value = entry.value;
      if (value is bool) {
        return value
            ? 'The final chart has been prepared.'
            : 'The final chart has not been prepared yet.';
      }
      final text = cleanText(value).toLowerCase();
      if (text.isEmpty) return '';
      if (text.contains('not')) {
        return 'The final chart has not been prepared yet.';
      }
      if (text.contains('prepared')) {
        return 'The final chart has been prepared.';
      }
    }
  }
  for (final value in node.values) {
    final found = _chartNote(value, depth + 1);
    if (found.isNotEmpty) return found;
  }
  return '';
}
