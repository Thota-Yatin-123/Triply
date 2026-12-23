/// Models for the ticket review flow.
///
/// This file has no Flutter imports on purpose: everything here is plain
/// Dart, so the rules for "which fields does a flight / train / bus show" and
/// "what exactly gets saved" can be unit tested without a device.
library;

/// How a trip is travelled.
enum TicketTransport {
  flight('flight', 'Flight'),
  train('train', 'Train'),
  bus('bus', 'Bus'),
  other('other', 'Other');

  const TicketTransport(this.dbValue, this.label);

  /// Value stored in the `trips.transport` column.
  final String dbValue;

  /// Name shown to the user.
  final String label;

  /// Reads the backend's `transport_type` ("flight", "train", "bus" or
  /// "unknown"). Anything else is [other].
  static TicketTransport fromApi(Object? raw) {
    if (raw is! String) return TicketTransport.other;
    return switch (raw.trim().toLowerCase()) {
      'flight' => TicketTransport.flight,
      'train' => TicketTransport.train,
      'bus' => TicketTransport.bus,
      _ => TicketTransport.other,
    };
  }
}

/// A time of day, without Flutter's `TimeOfDay`.
class ClockTime {
  const ClockTime(this.hour, this.minute);

  final int hour;
  final int minute;

  /// Parses "HH:mm" (a trailing ":ss" is ignored). Returns null if invalid.
  static ClockTime? tryParse(Object? raw) {
    if (raw is! String) return null;
    final match = RegExp(r'^\s*(\d{1,2}):(\d{2})').firstMatch(raw);
    if (match == null) return null;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return null;
    return ClockTime(hour, minute);
  }

  /// "6:45 PM"
  String format12() {
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    final suffix = hour < 12 ? 'AM' : 'PM';
    return '$hour12:${minute.toString().padLeft(2, '0')} $suffix';
  }

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => 'ClockTime($hour:${minute.toString().padLeft(2, '0')})';
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Tue, 22 Dec 2026"
String formatTicketDate(DateTime date) =>
    '${_weekdays[date.weekday - 1]}, ${date.day} '
    '${_months[date.month - 1]} ${date.year}';

/// Trimmed text, or null when the value is missing, blank, a literal "null",
/// or not a simple value. Numbers are accepted (a numeric train number).
String? ticketText(Object? value) {
  if (value is num) return value.toString();
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final lower = trimmed.toLowerCase();
  if (lower == 'null' || lower == 'none' || lower == 'n/a') return null;
  return trimmed;
}

DateTime? _parseDateOnly(Object? raw) {
  if (raw is! String) return null;
  final match = RegExp(r'^\s*(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final date = DateTime(year, month, day);
  // DateTime rolls 31 Feb over into March; reject that.
  if (date.month != month || date.day != day) return null;
  return date;
}

/// Where a field sits on the review screen.
enum TicketSection {
  route('Route'),
  service('Service'),
  passenger('Passenger & booking');

  const TicketSection(this.title);
  final String title;
}

enum TicketTextCase { none, words, characters }

/// One editable text field on the review screen.
class TicketFieldSpec {
  const TicketFieldSpec(
    this.key,
    this.label,
    this.section, {
    this.hint,
    this.textCase = TicketTextCase.words,
    this.required = false,
  });

  final String key;
  final String label;
  final TicketSection section;
  final String? hint;
  final TicketTextCase textCase;
  final bool required;
}

/// A read-only detail found on the ticket that the trips table has no column
/// for (gate, terminal ...). Shown for reference only.
class TicketExtra {
  const TicketExtra(this.label, this.value);
  final String label;
  final String value;
}

/// The values on the review screen, and the rules around them.
class TicketDraft {
  TicketDraft({
    required this.transport,
    required Map<String, String> values,
    this.date,
    this.time,
    Map<String, String> extraValues = const {},
    this.departureHint,
  }) : values = Map<String, String>.of(values),
       _extraValues = Map<String, String>.of(extraValues),
       _found = {
         for (final entry in values.entries)
           if (entry.value.trim().isNotEmpty) entry.key,
       },
       foundCount =
           values.values.where((v) => v.trim().isNotEmpty).length +
           (date != null ? 1 : 0) +
           (time != null ? 1 : 0);

  /// Every text field key the screen may need a controller for.
  static const textKeys = <String>[
    'origin',
    'origin_code',
    'destination',
    'destination_code',
    'boarding_point',
    'dropping_point',
    'carrier',
    'service_number',
    'passenger',
    'booking_reference',
    'coach',
    'seat',
  ];

  TicketTransport transport;

  /// Current text of each field (kept in sync with the screen's controllers).
  final Map<String, String> values;

  DateTime? date;
  ClockTime? time;

  /// What the ticket printed for the date when it had no year ("22 Dec").
  final String? departureHint;

  /// How many details the scan found (before the user edited anything).
  final int foundCount;

  final Map<String, String> _extraValues;
  final Set<String> _found;

  /// Builds a draft from the backend's `ticket` object. Tolerates missing
  /// keys, nulls, numbers and wrong types; nothing here ever throws.
  factory TicketDraft.fromTripRow(Map<String, dynamic> row) {
    return TicketDraft.fromApi({
      'transport_type': row['transport'],
      'origin': row['origin'],
      'origin_code': row['from_code'],
      'destination': row['destination'],
      'destination_code': row['to_code'],
      'boarding_point': row['boarding_point'],
      'dropping_point': row['dropping_point'],
      'operator': row['carrier'],
      'train_name': row['carrier'],
      'service_number': row['service_number'],
      'passenger': row['passenger'],
      'booking_reference': row['booking_reference'],
      'coach': row['coach'],
      'seat': row['seat'],
      'arrival_time': row['arrival_time'],
      'boarding_time': row['boarding_time'],
      'travel_class': row['travel_class'],
      'reservation_status': row['reservation_status'],
      'departure': row['departure'] is DateTime
          ? (row['departure'] as DateTime).toIso8601String()
          : row['departure'],
    });
  }

  factory TicketDraft.fromApi(Map<String, dynamic> ticket) {
    final transport = TicketTransport.fromApi(ticket['transport_type']);
    String text(String key) => ticketText(ticket[key]) ?? '';

    final operator = text('operator');
    final trainName = text('train_name');
    final carrier = transport == TicketTransport.train
        ? (trainName.isNotEmpty ? trainName : operator)
        : (operator.isNotEmpty ? operator : trainName);

    // Trains print a berth where flights and buses print a seat.
    final seatText = text('seat');
    final berth = text('berth');
    var seat = seatText;
    if (seat.isEmpty) {
      seat = berth;
    } else if (berth.isNotEmpty && berth != seat && !seat.contains(berth)) {
      seat = '$seat / $berth';
    }

    var date = _parseDateOnly(ticket['departure_date']);
    var time = ClockTime.tryParse(ticket['departure_time']);
    if (date == null) {
      // Older backends only sent the combined ISO value.
      final iso = ticketText(ticket['departure']);
      final parsed = iso == null ? null : DateTime.tryParse(iso);
      if (parsed != null) {
        date = DateTime(parsed.year, parsed.month, parsed.day);
        if (time == null && (parsed.hour != 0 || parsed.minute != 0)) {
          time = ClockTime(parsed.hour, parsed.minute);
        }
      }
    }

    return TicketDraft(
      transport: transport,
      values: {
        'origin': text('origin'),
        'origin_code': text('origin_code').toUpperCase(),
        'destination': text('destination'),
        'destination_code': text('destination_code').toUpperCase(),
        'boarding_point': text('boarding_point'),
        'dropping_point': text('dropping_point'),
        'carrier': carrier,
        'service_number': text('service_number'),
        'passenger': text('passenger'),
        'booking_reference': text('booking_reference'),
        'coach': text('coach'),
        'seat': seat,
      },
      date: date,
      time: time,
      extraValues: {
        'gate': text('gate'),
        'terminal': text('terminal'),
        'boarding_time': text('boarding_time'),
        'arrival_time': text('arrival_time'),
        'travel_class': text('travel_class'),
        'reservation_status': text('reservation_status'),
      },
      departureHint: date == null ? ticketText(ticket['departure_text']) : null,
    );
  }

  /// Whether the scan found a value for [key] (before any editing).
  bool foundOnTicket(String key) => _found.contains(key);

  /// The editable text fields to show for the current [transport].
  ///
  /// Core fields for the transport are always shown (empty ones are the
  /// "please fill this in" ones). Situational fields appear only when the
  /// ticket actually contained them, so nothing irrelevant is ever shown.
  List<TicketFieldSpec> get fields {
    final flight = transport == TicketTransport.flight;
    final train = transport == TicketTransport.train;
    final bus = transport == TicketTransport.bus;
    final other = transport == TicketTransport.other;

    // Core fields are always shown; anything else only if it was found.
    bool show(String key, {bool core = false}) => core || foundOnTicket(key);

    final specs = <TicketFieldSpec>[
      TicketFieldSpec(
        'origin',
        train ? 'From station' : 'From',
        TicketSection.route,
        hint: flight ? 'City' : null,
        required: true,
      ),
      if (show('origin_code', core: flight))
        TicketFieldSpec(
          'origin_code',
          flight ? 'Airport code' : 'Code',
          TicketSection.route,
          hint: flight ? 'e.g. BLR' : null,
          textCase: TicketTextCase.characters,
        ),
      TicketFieldSpec(
        'destination',
        train ? 'To station' : 'To',
        TicketSection.route,
        hint: flight ? 'City' : null,
        required: true,
      ),
      if (show('destination_code', core: flight))
        TicketFieldSpec(
          'destination_code',
          flight ? 'Airport code' : 'Code',
          TicketSection.route,
          hint: flight ? 'e.g. DEL' : null,
          textCase: TicketTextCase.characters,
        ),
      if (!flight && show('boarding_point'))
        TicketFieldSpec(
          'boarding_point',
          train ? 'Boarding station' : 'Boarding point',
          TicketSection.route,
        ),
      if (!flight && show('dropping_point'))
        TicketFieldSpec(
          'dropping_point',
          train ? 'Dropping station' : 'Dropping point',
          TicketSection.route,
        ),
      if (show('carrier', core: flight || train || bus))
        TicketFieldSpec('carrier', switch (transport) {
          TicketTransport.flight => 'Airline',
          TicketTransport.train => 'Train name',
          _ => 'Operator',
        }, TicketSection.service),
      if (show('service_number', core: flight || train))
        TicketFieldSpec(
          'service_number',
          switch (transport) {
            TicketTransport.flight => 'Flight number',
            TicketTransport.train => 'Train number',
            TicketTransport.bus => 'Bus number',
            TicketTransport.other => 'Service number',
          },
          TicketSection.service,
          textCase: TicketTextCase.characters,
        ),
      if (show('passenger', core: !other))
        const TicketFieldSpec(
          'passenger',
          'Passenger',
          TicketSection.passenger,
        ),
      if (show('booking_reference', core: !other))
        TicketFieldSpec(
          'booking_reference',
          switch (transport) {
            TicketTransport.flight => 'Booking reference (PNR)',
            TicketTransport.train => 'PNR',
            _ => 'Booking reference',
          },
          TicketSection.passenger,
          textCase: TicketTextCase.characters,
        ),
      if (train)
        const TicketFieldSpec(
          'coach',
          'Coach',
          TicketSection.passenger,
          textCase: TicketTextCase.characters,
        ),
      if (show('seat', core: !other))
        TicketFieldSpec(
          'seat',
          train ? 'Seat / berth' : 'Seat',
          TicketSection.passenger,
          textCase: TicketTextCase.characters,
        ),
    ];
    return specs;
  }

  /// Read-only details for reference, relevant to the current [transport].
  List<TicketExtra> get extras {
    String? extra(String key) {
      final value = (_extraValues[key] ?? '').trim();
      if (value.isEmpty) return null;
      if (key == 'boarding_time' || key == 'arrival_time') {
        return ClockTime.tryParse(value)?.format12() ?? value;
      }
      return value;
    }

    final flight = transport == TicketTransport.flight;
    final bus = transport == TicketTransport.bus;
    final result = <TicketExtra>[];
    void add(String label, String? value) {
      if (value != null) result.add(TicketExtra(label, value));
    }

    if (flight || transport == TicketTransport.other) {
      add('Terminal', extra('terminal'));
      add('Gate', extra('gate'));
      add('Boarding', extra('boarding_time'));
      add('Arrival', extra('arrival_time'));
    }
    if (!bus) add('Class', extra('travel_class'));
    if (transport == TicketTransport.train) {
      add('Reservation status', extra('reservation_status'));
    }
    return result;
  }

  /// The combined departure, or null while the date or time is missing.
  DateTime? get departure {
    final date = this.date;
    final time = this.time;
    if (date == null || time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  String _value(String key) => (values[key] ?? '').trim();

  /// Problems that stop the trip being saved, by field key (`date` and `time`
  /// for the pickers). Empty when the draft is valid.
  Map<String, String> validate() {
    final errors = <String, String>{};
    final origin = _value('origin');
    final destination = _value('destination');

    if (origin.isEmpty) errors['origin'] = 'Enter where the trip starts.';
    if (destination.isEmpty) {
      errors['destination'] = 'Enter where the trip ends.';
    } else if (origin.isNotEmpty &&
        origin.toLowerCase() == destination.toLowerCase()) {
      errors['destination'] = 'From and To can’t be the same place.';
    }
    if (date == null) errors['date'] = 'Choose the departure date.';
    if (time == null) errors['time'] = 'Choose the departure time.';

    for (final key in const ['origin_code', 'destination_code']) {
      if (_value(key).length > 5) errors[key] = 'Codes have 2 to 5 letters.';
    }
    return errors;
  }

  /// Labels of the essentials the scan did not find.
  List<String> get missingEssentials => [
    if (!foundOnTicket('origin')) 'origin',
    if (!foundOnTicket('destination')) 'destination',
    if (date == null) 'departure date',
    if (time == null) 'departure time',
  ];

  /// The row inserted into the `trips` table.
  ///
  /// Only columns the table already has are used. Fields that do not belong
  /// to the chosen transport (a coach on a flight) are never saved.
  Map<String, dynamic> toTripRow({
    required String userId,
    required DateTime now,
  }) {
    final departure = this.departure;
    if (departure == null) {
      throw StateError('Cannot save a trip without a departure.');
    }
    String? nullable(String key) {
      final text = _value(key);
      return text.isEmpty ? null : text;
    }

    String? nullableExtra(String key) {
      final text = (_extraValues[key] ?? '').trim();
      return text.isEmpty ? null : text;
    }

    final flight = transport == TicketTransport.flight;
    final train = transport == TicketTransport.train;

    return {
      'user_id': userId,
      'transport': transport.dbValue,
      'origin': _value('origin'),
      'destination': _value('destination'),
      'from_code': nullable('origin_code')?.toUpperCase(),
      'to_code': nullable('destination_code')?.toUpperCase(),
      'departure': departure.toUtc().toIso8601String(),
      'carrier': nullable('carrier'),
      'service_number': nullable('service_number'),
      'passenger': nullable('passenger'),
      'booking_reference': nullable('booking_reference'),
      'seat': nullable('seat'),
      'coach': train ? nullable('coach') : null,
      'boarding_point': flight ? null : nullable('boarding_point'),
      'dropping_point': flight ? null : nullable('dropping_point'),
      'arrival_time': nullableExtra('arrival_time'),
      'boarding_time': nullableExtra('boarding_time'),
      'travel_class': nullableExtra('travel_class'),
      'reservation_status': nullableExtra('reservation_status'),
      'status': departure.isAfter(now) ? 'upcoming' : 'ongoing',
    };
  }

  /// Column filters that identify "the same trip" for the duplicate check.
  Map<String, Object> duplicateFilter(String userId) {
    final departure = this.departure;
    return {
      'user_id': userId,
      'transport': transport.dbValue,
      'origin': _value('origin'),
      'destination': _value('destination'),
      if (departure != null) 'departure': departure.toUtc().toIso8601String(),
    };
  }
}
