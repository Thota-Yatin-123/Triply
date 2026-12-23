import 'dart:convert';

import 'ticket_models.dart';

/// Decodes supported structured ticket QR payloads into the shared review
/// model. Unknown formats return null and remain available as raw scan data.
class TicketQrParser {
  static TicketDraft? parse(String raw) {
    final original = raw.trim();
    if (original.isEmpty) return null;

    // Keep structured and fixed-width formats completely untouched.
    final jsonTicket = _jsonPayload(original);
    if (jsonTicket != null) return _fromMap(jsonTicket);

    final urlTicket = _urlPayload(original);
    if (urlTicket != null) return _fromMap(urlTicket);

    // Normalize only free-text payloads before extracting ticket fields.
    final value = _normalizePayload(original);
    final irctcTicket = _irctcTextTicket(value);
    if (irctcTicket != null) return TicketDraft.fromApi(irctcTicket);

    return _iataBoardingPass(original) == null
        ? null
        : TicketDraft.fromApi(_iataBoardingPass(original)!);
  }

  /// Normalizes whitespace and separators without changing meaningful
  /// spaces inside passenger, station, operator or train names.
  static String _normalizePayload(String raw) {
    return raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.trim().replaceAll(RegExp(r'[\t ]+'), ' '))
        .where((line) => line.isNotEmpty)
        .join('\n');
  }

  static Map<String, dynamic>? _jsonPayload(String value) {
    if (!value.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map) return null;
      final nested = decoded['ticket'];
      return Map<String, dynamic>.from(nested is Map ? nested : decoded);
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _urlPayload(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.queryParameters.isEmpty) return null;

    final params = <String, dynamic>{...uri.queryParameters};
    final nested = params['ticket'];
    if (nested is String && nested.trim().startsWith('{')) {
      final decoded = _jsonPayload(nested);
      if (decoded != null) return decoded;
    }
    return params;
  }

  static TicketDraft? _fromMap(Map<String, dynamic> source) {
    final data = <String, dynamic>{...source};

    void alias(String target, List<String> candidates) {
      if (ticketText(data[target]) != null) return;
      for (final candidate in candidates) {
        final value = data[candidate];
        if (ticketText(value) != null) {
          data[target] = value;
          return;
        }
      }
    }

    alias('transport_type', ['transport', 'type', 'mode']);
    alias('operator', ['airline', 'carrier', 'bus_operator']);
    alias('train_name', ['train', 'train_name']);
    alias('service_number', ['flight_number', 'train_number', 'bus_number']);
    alias('origin', ['from', 'departure_station', 'source']);
    alias('origin_code', ['from_code', 'origin_airport']);
    alias('destination', ['to', 'arrival_station', 'destination_name']);
    alias('destination_code', ['to_code', 'destination_airport']);
    alias('passenger', ['passenger_name', 'name']);
    alias('booking_reference', ['pnr', 'booking_id', 'reference']);
    alias('departure_date', ['travel_date', 'date']);
    alias('departure_time', ['travel_time', 'time']);
    alias('seat', ['seat_number', 'berth']);
    alias('coach', ['coach_number']);

    final hasTicketFields = [
      'origin',
      'destination',
      'passenger',
      'booking_reference',
      'service_number',
      'departure_date',
    ].any((key) => ticketText(data[key]) != null);

    if (!hasTicketFields) return null;

    data['transport_type'] ??= 'unknown';
    return TicketDraft.fromApi(data);
  }

  /// Parses the plain-text ticket payloads used by IRCTC railway QR codes.
  static Map<String, dynamic>? _irctcTextTicket(String value) {
    String? field(String label) {
      final pattern = RegExp(
        r'(?:^|[\r\n,])\s*' + RegExp.escape(label) + r'\s*:\s*([^,\r\n]+)',
        caseSensitive: false,
        multiLine: true,
      );
      return pattern.firstMatch(value)?.group(1)?.trim();
    }

    final pnr = field('PNR No.');
    final trainNumber = field('Train No.');
    final trainName = field('Train Name');
    final passenger = field('Passenger Name');
    final from = field('From');
    final to = field('To');
    final journeyDate = field('Date Of Journey');
    final scheduledDeparture = field('Scheduled Departure');

    // Require several distinctive IRCTC fields to avoid misclassifying
    // arbitrary text containing a PNR or train number.
    if (pnr == null ||
        trainNumber == null ||
        trainName == null ||
        from == null ||
        to == null ||
        journeyDate == null) {
      return null;
    }

    String stationName(String input) {
      return input.split(RegExp(r'\s+-\s+')).first.trim();
    }

    String? stationCode(String input) {
      final match = RegExp(r'\s+-\s+([A-Z]{2,5})\s*$')
          .firstMatch(input.toUpperCase());
      return match?.group(1);
    }

    final dateMatch = RegExp(r'^(\d{1,2})-([A-Za-z]{3})-(\d{4})$')
        .firstMatch(journeyDate.trim());

    if (dateMatch == null) return null;

    const months = {
      'jan': '01',
      'feb': '02',
      'mar': '03',
      'apr': '04',
      'may': '05',
      'jun': '06',
      'jul': '07',
      'aug': '08',
      'sep': '09',
      'oct': '10',
      'nov': '11',
      'dec': '12',
    };

    final month = months[dateMatch.group(2)!.toLowerCase()];
    if (month == null) return null;

    final day = int.parse(dateMatch.group(1)!);
    final year = int.parse(dateMatch.group(3)!);
    final parsedDate = DateTime.tryParse(
      '$year-$month-${day.toString().padLeft(2, '0')}',
    );
    if (parsedDate == null ||
        parsedDate.year != year ||
        parsedDate.month != int.parse(month) ||
        parsedDate.day != day) {
      return null;
    }

    String? departureTime;
    if (scheduledDeparture != null) {
      final timeMatch = RegExp(r'(\d{1,2}:\d{2})')
          .firstMatch(scheduledDeparture);
      departureTime = timeMatch?.group(1);
    }

    String? coach;
    String? seat;
    String? reservationStatus;
    final status = field('Status');
    if (status != null) {
      final statusMatch = RegExp(
        r'^(CNF|CONFIRMED|RAC|GNWL|RLWL|PQWL|RSWL|TQWL|RLGN|WL|CAN|CANCELLED)(?=\s|[A-Z]\d|/|$)',
        caseSensitive: false,
      ).firstMatch(status.trim());
      reservationStatus = statusMatch?.group(1)?.toUpperCase();

      if (reservationStatus == 'CONFIRMED') {
        reservationStatus = 'CNF';
      }

      final seatMatch = RegExp(
        r'^(?:CNF|CONFIRMED)\s*([A-Z]\d+)\s*/\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(status.trim());

      if (seatMatch != null) {
        coach = seatMatch.group(1)?.toUpperCase();
        final seatDetails = seatMatch.group(2)?.trim() ?? '';
        seat = RegExp(r'^\d+').firstMatch(seatDetails)?.group(0);
      }
    }

    final boardingStation = field('Boarding Station');

    return {
      'transport_type': 'train',
      'operator': 'Indian Railways',
      'train_name': trainName,
      'service_number': trainNumber,
      'passenger': passenger,
      'booking_reference': pnr,
      'origin': stationName(from),
      'origin_code': stationCode(from),
      'destination': stationName(to),
      'destination_code': stationCode(to),
      'boarding_point': boardingStation == null
          ? null
          : stationName(boardingStation),
      'departure_date':
          '${parsedDate.year.toString().padLeft(4, '0')}-$month-'
          '${day.toString().padLeft(2, '0')}',
      'departure_time': departureTime,
      'travel_class': field('Class'),
      'reservation_status': reservationStatus,
      'coach': coach,
      'seat': seat,
    };
  }

  /// Parses the fixed-length mandatory section of an IATA BCBP boarding pass.
  static Map<String, dynamic>? _iataBoardingPass(String value) {
    if (value.length < 58 ||
        value[0] != 'M' ||
        !RegExp(r'^[1-9]$').hasMatch(value[1])) {
      return null;
    }

    try {
      final passengerRaw = value.substring(2, 22).trim();
      final pnr = value.substring(23, 30).trim();
      final origin = value.substring(30, 33).trim();
      final destination = value.substring(33, 36).trim();
      final carrier = value.substring(36, 39).trim();
      final flight = value.substring(39, 44).trim();
      final julianDay = int.parse(value.substring(44, 47));
      final seat = value.substring(48, 52).trim();

      if (origin.isEmpty ||
          destination.isEmpty ||
          carrier.isEmpty ||
          julianDay < 1 ||
          julianDay > 366) {
        return null;
      }

      final now = DateTime.now();
      var year = now.year;
      var date = DateTime(year, 1, 1).add(Duration(days: julianDay - 1));

      // BCBP stores a three-digit day of year, not the year. Choose the
      // closest plausible occurrence to today's date.
      if (date.difference(now).inDays > 183) {
        year--;
      } else if (now.difference(date).inDays > 183) {
        year++;
      }
      date = DateTime(year, 1, 1).add(Duration(days: julianDay - 1));

      final nameParts = passengerRaw.split('/');
      final passenger = nameParts.length > 1
          ? '${nameParts.skip(1).join(' ')} ${nameParts.first}'
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim()
          : passengerRaw;

      final flightNumber = flight.replaceFirst(RegExp(r'^0+'), '');
      return {
        'transport_type': 'flight',
        'passenger': passenger,
        'booking_reference': pnr,
        'origin_code': origin,
        'destination_code': destination,
        'operator': carrier,
        'service_number': '$carrier $flightNumber'.trim(),
        'departure_date':
            '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}',
        'seat': seat,
      };
    } catch (_) {
      return null;
    }
  }
}
