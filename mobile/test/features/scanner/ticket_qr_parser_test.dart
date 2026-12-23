import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:triply/features/scanner/ticket_models.dart';
import 'package:triply/features/scanner/ticket_qr_parser.dart';

void main() {
  group('TicketQrParser', () {
    test('parses structured flight JSON', () {
      final draft = TicketQrParser.parse(
        jsonEncode({
          'transport_type': 'flight',
          'passenger': 'Alex Morgan',
          'airline': 'Air India',
          'flight_number': 'AI 503',
          'from': 'Bengaluru',
          'from_code': 'BLR',
          'to': 'New Delhi',
          'to_code': 'DEL',
          'departure_date': '2026-12-24',
          'departure_time': '18:45',
          'pnr': 'H8JKLM',
          'seat_number': '21C',
        }),
      );

      expect(draft, isNotNull);
      expect(draft!.transport, TicketTransport.flight);
      expect(draft.values['passenger'], 'Alex Morgan');
      expect(draft.values['carrier'], 'Air India');
      expect(draft.values['service_number'], 'AI 503');
      expect(draft.values['origin'], 'Bengaluru');
      expect(draft.values['destination'], 'New Delhi');
      expect(draft.values['booking_reference'], 'H8JKLM');
      expect(draft.values['seat'], '21C');
      expect(draft.date, DateTime(2026, 12, 24));
      expect(draft.time, const ClockTime(18, 45));
    });

    test('parses a structured ticket URL', () {
      final draft = TicketQrParser.parse(
        'https://tickets.example/boarding?transport=train'
        '&from=Chennai&to=Bengaluru&pnr=1234567890'
        '&date=2026-12-24&time=22%3A30',
      );

      expect(draft, isNotNull);
      expect(draft!.transport, TicketTransport.train);
      expect(draft.values['origin'], 'Chennai');
      expect(draft.values['destination'], 'Bengaluru');
      expect(draft.values['booking_reference'], '1234567890');
    });

    test('parses a JSON ticket nested under ticket', () {
      final draft = TicketQrParser.parse(
        jsonEncode({
          'ticket': {
            'transport_type': 'bus',
            'from': 'Vellore',
            'to': 'Bengaluru',
            'operator': 'KPN Travels',
            'date': '2026-12-24',
          },
        }),
      );

      expect(draft, isNotNull);
      expect(draft!.transport, TicketTransport.bus);
      expect(draft.values['carrier'], 'KPN Travels');
    });

    test('parses a synthetic IRCTC train ticket', () {
      const payload = '''
PNR No.:1234567890,
TXN ID:100000000000001,
Passenger Name:TEST PASSENGER,
Gender:Male,
Age:30,
Status:CNFS2/45,
Quota:GENERAL (GN),
Train No.:12785,
Train Name:KACHEGUDA ASHOKAPURAM EXP,
Scheduled Departure:19:05 15-Jan-2027,
Date Of Journey:15-Jan-2027,
Boarding Station:KACHEGUDA - KCG,
Class:SLEEPER (SL),
From:KACHEGUDA - KCG,
To:ASHOKAPURAM - AP
''';

      final draft = TicketQrParser.parse(payload);

      expect(draft, isNotNull);
      expect(draft!.transport, TicketTransport.train);
      expect(draft.values['passenger'], 'TEST PASSENGER');
      expect(draft.values['booking_reference'], '1234567890');
      expect(draft.values['carrier'], 'KACHEGUDA ASHOKAPURAM EXP');
      expect(draft.values['service_number'], '12785');
      expect(draft.values['origin'], 'KACHEGUDA');
      expect(draft.values['origin_code'], 'KCG');
      expect(draft.values['destination'], 'ASHOKAPURAM');
      expect(draft.values['destination_code'], 'AP');
      expect(draft.values['boarding_point'], 'KACHEGUDA');
      expect(draft.values['coach'], 'S2');
      expect(draft.values['seat'], '45');
      expect(draft.date, DateTime(2027, 1, 15));
      expect(draft.time, const ClockTime(19, 5));
      expect(draft.extras.map((e) => e.value), contains('SLEEPER (SL)'));
    });

    test('returns null for unrecognised QR content', () {
      expect(TicketQrParser.parse('https://example.com/'), isNull);
      expect(TicketQrParser.parse('random text'), isNull);
      expect(TicketQrParser.parse(''), isNull);
    });
  });
}
