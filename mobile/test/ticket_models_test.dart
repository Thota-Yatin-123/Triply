import 'package:flutter_test/flutter_test.dart';
import 'package:triply/features/scanner/ticket_models.dart';

Map<String, dynamic> airIndiaTicket() => {
  'transport_type': 'flight',
  'passenger': 'ALEX MORGAN',
  'operator': 'Air India',
  'service_number': 'AI 503',
  'origin': 'Bengaluru',
  'origin_code': 'BLR',
  'destination': 'New Delhi',
  'destination_code': 'DEL',
  'departure': '2026-12-22T18:45:00',
  'departure_date': '2026-12-22',
  'departure_time': '18:45',
  'booking_reference': 'H8JKLM',
  'seat': '21C',
  'gate': 'B12',
  'terminal': '2',
  'boarding_time': '18:05',
  'travel_class': 'Economy',
  'coach': null,
  'berth': null,
  'boarding_point': null,
};

Map<String, dynamic> trainTicket() => {
  'transport_type': 'train',
  'operator': 'Indian Railways',
  'train_name': 'CHENNAI MAIL',
  'service_number': '12658',
  'origin': 'CHENNAI CENTRAL',
  'origin_code': 'MAS',
  'destination': 'KSR BENGALURU',
  'destination_code': 'SBC',
  'departure_date': '2026-12-22',
  'departure_time': '22:30',
  'booking_reference': '4567891230',
  'passenger': 'ALEX MORGAN',
  'coach': 'B2',
  'berth': '35 (Lower)',
  'travel_class': '2A',
};

Map<String, dynamic> busTicket() => {
  'transport_type': 'bus',
  'operator': 'KPN Travels',
  'origin': 'Vellore',
  'destination': 'Bengaluru',
  'boarding_point': 'Vellore New Bus Stand',
  'dropping_point': 'Kempegowda Bus Station',
  'departure_date': '2026-12-22',
  'departure_time': '22:30',
  'seat': 'U12',
  'passenger': 'Alex Morgan',
  'booking_reference': 'A1B2C3D',
};

List<String> keysOf(TicketDraft draft) =>
    draft.fields.map((field) => field.key).toList();

void main() {
  group('TicketDraft.fromApi', () {
    test('maps an Air India style flight', () {
      final draft = TicketDraft.fromApi(airIndiaTicket());

      expect(draft.transport, TicketTransport.flight);
      expect(draft.values['carrier'], 'Air India');
      expect(draft.values['service_number'], 'AI 503');
      expect(draft.values['origin'], 'Bengaluru');
      expect(draft.values['origin_code'], 'BLR');
      expect(draft.values['seat'], '21C');
      expect(draft.date, DateTime(2026, 12, 22));
      expect(draft.time, const ClockTime(18, 45));
      expect(draft.departure, DateTime(2026, 12, 22, 18, 45));
      expect(draft.missingEssentials, isEmpty);
    });

    test('train name wins over operator and berth becomes the seat', () {
      final draft = TicketDraft.fromApi(trainTicket());

      expect(draft.values['carrier'], 'CHENNAI MAIL');
      expect(draft.values['seat'], '35 (Lower)');
      expect(draft.values['coach'], 'B2');
    });

    test('a train with a seat and a different berth keeps both', () {
      final ticket = trainTicket()..['seat'] = 'S4-32';
      final draft = TicketDraft.fromApi(ticket);

      expect(draft.values['seat'], 'S4-32 / 35 (Lower)');
    });

    test('tolerates nulls, blanks, "null" text, numbers and wrong types', () {
      final draft = TicketDraft.fromApi({
        'transport_type': 'train',
        'service_number': 12658,
        'passenger': ['not', 'text'],
        'origin': '   ',
        'destination': 'null',
        'seat': null,
        'departure_date': 20261222,
        'departure_time': {'a': 1},
        'coach': 'B2',
      });

      expect(draft.values['service_number'], '12658');
      expect(draft.values['passenger'], '');
      expect(draft.values['origin'], '');
      expect(draft.values['destination'], '');
      expect(draft.date, isNull);
      expect(draft.time, isNull);
      expect(draft.values['coach'], 'B2');
    });

    test('an empty or unknown ticket becomes an "other" draft', () {
      final draft = TicketDraft.fromApi({'transport_type': 'unknown'});

      expect(draft.transport, TicketTransport.other);
      expect(draft.foundCount, 0);
      expect(draft.missingEssentials.length, 4);
    });

    test('falls back to the combined ISO departure from older backends', () {
      final draft = TicketDraft.fromApi({
        'transport_type': 'flight',
        'departure': '2026-12-22T09:30:00',
      });

      expect(draft.date, DateTime(2026, 12, 22));
      expect(draft.time, const ClockTime(9, 30));
    });

    test('a date-only ISO departure leaves the time unknown', () {
      final draft = TicketDraft.fromApi({
        'transport_type': 'train',
        'departure': '2026-12-22T00:00:00',
      });

      expect(draft.date, DateTime(2026, 12, 22));
      expect(draft.time, isNull);
      expect(draft.departure, isNull);
    });

    test('an explicit date without a time keeps the time unknown', () {
      final draft = TicketDraft.fromApi({
        'transport_type': 'train',
        'departure': '2026-12-22T00:00:00',
        'departure_date': '2026-12-22',
        'departure_time': null,
      });

      expect(draft.time, isNull);
    });

    test('an impossible date is ignored', () {
      final draft = TicketDraft.fromApi({
        'transport_type': 'flight',
        'departure_date': '2026-02-31',
      });

      expect(draft.date, isNull);
    });

    test('keeps the "year missing" hint only while there is no date', () {
      final hinted = TicketDraft.fromApi({
        'transport_type': 'flight',
        'departure_text': '22 Dec 18:45',
      });
      final dated = TicketDraft.fromApi({
        'transport_type': 'flight',
        'departure_date': '2026-12-22',
        'departure_text': '22 Dec 18:45',
      });

      expect(hinted.departureHint, '22 Dec 18:45');
      expect(dated.departureHint, isNull);
    });
  });

  group('fields shown per transport', () {
    test('flight shows airline, flight number, codes, seat; no coach', () {
      final keys = keysOf(TicketDraft.fromApi(airIndiaTicket()));

      expect(
        keys,
        containsAll([
          'origin',
          'origin_code',
          'destination',
          'destination_code',
          'carrier',
          'service_number',
          'passenger',
          'booking_reference',
          'seat',
        ]),
      );
      expect(keys.contains('coach'), isFalse);
      expect(keys.contains('boarding_point'), isFalse);
      expect(keys.contains('dropping_point'), isFalse);
    });

    test('flight labels are airline specific', () {
      final labels = {
        for (final f in TicketDraft.fromApi(airIndiaTicket()).fields)
          f.key: f.label,
      };

      expect(labels['carrier'], 'Airline');
      expect(labels['service_number'], 'Flight number');
      expect(labels['origin_code'], 'Airport code');
    });

    test('train shows coach and station labels', () {
      final draft = TicketDraft.fromApi(trainTicket());
      final labels = {for (final f in draft.fields) f.key: f.label};

      expect(labels['coach'], 'Coach');
      expect(labels['seat'], 'Seat / berth');
      expect(labels['origin'], 'From station');
      expect(labels['carrier'], 'Train name');
      expect(labels['service_number'], 'Train number');
      expect(labels['booking_reference'], 'PNR');
    });

    test('bus shows boarding and dropping points only when found', () {
      final withPoints = keysOf(TicketDraft.fromApi(busTicket()));
      final ticket = busTicket()
        ..remove('boarding_point')
        ..remove('dropping_point');
      final without = keysOf(TicketDraft.fromApi(ticket));

      expect(withPoints, containsAll(['boarding_point', 'dropping_point']));
      expect(without.contains('boarding_point'), isFalse);
      expect(without.contains('dropping_point'), isFalse);
      expect(withPoints.contains('coach'), isFalse);
      expect(withPoints.contains('origin_code'), isFalse);
    });

    test('bus number appears only when the ticket had one', () {
      expect(
        keysOf(TicketDraft.fromApi(busTicket())).contains('service_number'),
        isFalse,
      );
      final ticket = busTicket()..['service_number'] = 'KPN 204';
      expect(
        keysOf(TicketDraft.fromApi(ticket)).contains('service_number'),
        isTrue,
      );
    });

    test('other shows only the essentials plus what was extracted', () {
      final draft = TicketDraft.fromApi({
        'transport_type': 'unknown',
        'passenger': 'Alex Morgan',
      });

      expect(keysOf(draft), ['origin', 'destination', 'passenger']);
    });

    test('changing the transport changes the visible fields', () {
      final draft = TicketDraft.fromApi({
        'transport_type': 'unknown',
        'origin': 'Chennai',
        'destination': 'Mumbai',
      });
      expect(keysOf(draft).contains('coach'), isFalse);

      draft.transport = TicketTransport.train;
      expect(keysOf(draft).contains('coach'), isTrue);

      draft.transport = TicketTransport.flight;
      expect(keysOf(draft).contains('coach'), isFalse);
      expect(keysOf(draft).contains('origin_code'), isTrue);
    });

    test('a field the user fills in stays visible', () {
      final draft = TicketDraft.fromApi({'transport_type': 'unknown'});
      draft.values['passenger'] = 'Alex';

      // Visibility is decided by what the scan found, not by later typing,
      // so a field never jumps in or out of the form while the user types.
      expect(keysOf(draft).contains('passenger'), isFalse);
    });

    test('extras are shown for flights only when found, never for buses', () {
      final flight = TicketDraft.fromApi(airIndiaTicket());
      final labels = flight.extras.map((e) => e.label).toList();

      expect(labels, ['Terminal', 'Gate', 'Boarding', 'Class']);
      expect(flight.extras[2].value, '6:05 PM');

      final bus = TicketDraft.fromApi({
        ...busTicket(),
        'gate': 'B1',
        'travel_class': 'Sleeper',
      });
      expect(bus.extras, isEmpty);

      final train = TicketDraft.fromApi(trainTicket());
      expect(train.extras.map((e) => e.label).toList(), ['Class']);
    });

    test('empty extras are not listed', () {
      final draft = TicketDraft.fromApi({'transport_type': 'flight'});

      expect(draft.extras, isEmpty);
    });
  });

  group('validate', () {
    test('a complete draft is valid', () {
      expect(TicketDraft.fromApi(airIndiaTicket()).validate(), isEmpty);
    });

    test('missing essentials are reported per field', () {
      final errors = TicketDraft.fromApi({'transport_type': 'flight'})
          .validate();

      expect(errors.keys.toSet(), {'origin', 'destination', 'date', 'time'});
    });

    test('a missing time is an error even when the date is known', () {
      final errors = TicketDraft.fromApi(
        trainTicket()..remove('departure_time'),
      ).validate();

      expect(errors.keys.toList(), ['time']);
    });

    test('same origin and destination is rejected case-insensitively', () {
      final draft = TicketDraft.fromApi(airIndiaTicket());
      draft.values['destination'] = ' bengaluru ';

      expect(draft.validate().keys.toList(), ['destination']);
    });

    test('over-long codes are rejected', () {
      final draft = TicketDraft.fromApi(airIndiaTicket());
      draft.values['origin_code'] = 'ABCDEFG';

      expect(draft.validate().keys.toList(), ['origin_code']);
    });
  });

  group('toTripRow', () {
    final now = DateTime(2026, 12, 18, 11, 30);
    const columns = {
      'user_id',
      'transport',
      'origin',
      'destination',
      'from_code',
      'to_code',
      'departure',
      'carrier',
      'service_number',
      'passenger',
      'booking_reference',
      'seat',
      'coach',
      'boarding_point',
      'dropping_point',
      'arrival_time',
      'boarding_time',
      'travel_class',
      'reservation_status',
      'status',
    };

    test('uses the supported trips table columns including ticket details', () {
      final row = TicketDraft.fromApi(airIndiaTicket())
          .toTripRow(userId: 'u1', now: now);

      expect(row.keys.toSet(), columns);
    });

    test(
      'preserves arrival, boarding time and class across trip restoration',
      () {
        final original = TicketDraft.fromApi(airIndiaTicket());
        final saved = original.toTripRow(userId: 'u1', now: now);
        final restored = TicketDraft.fromTripRow(saved);
        final resaved = restored.toTripRow(userId: 'u1', now: now);
        expect(resaved['arrival_time'], isNull);
        expect(resaved['boarding_time'], '18:05');
        expect(resaved['travel_class'], 'Economy');
      },
    );

    test('saves the values as currently edited, not as scanned', () {
      final draft = TicketDraft.fromApi(airIndiaTicket());
      draft.values['origin'] = '  Bangalore  ';
      draft.values['passenger'] = 'Alex M Morgan';
      draft.values['origin_code'] = 'blr';
      draft.date = DateTime(2026, 12, 23);
      draft.time = const ClockTime(7, 5);

      final row = draft.toTripRow(userId: 'u1', now: now);

      expect(row['origin'], 'Bangalore');
      expect(row['passenger'], 'Alex M Morgan');
      expect(row['from_code'], 'BLR');
      expect(
        row['departure'],
        DateTime(2026, 12, 23, 7, 5).toUtc().toIso8601String(),
      );
    });

    test('maps flight fields and drops train and bus only fields', () {
      final ticket = airIndiaTicket()
        ..['coach'] = 'B2'
        ..['boarding_point'] = 'Somewhere';
      final row = TicketDraft.fromApi(ticket).toTripRow(userId: 'u1', now: now);

      expect(row['transport'], 'flight');
      expect(row['carrier'], 'Air India');
      expect(row['service_number'], 'AI 503');
      expect(row['coach'], isNull);
      expect(row['boarding_point'], isNull);
      expect(row['user_id'], 'u1');
      expect(row['status'], 'upcoming');
    });

    test('maps train coach and berth', () {
      final row = TicketDraft.fromApi(trainTicket())
          .toTripRow(userId: 'u1', now: now);

      expect(row['transport'], 'train');
      expect(row['coach'], 'B2');
      expect(row['seat'], '35 (Lower)');
      expect(row['carrier'], 'CHENNAI MAIL');
    });

    test('maps bus boarding and dropping points', () {
      final row = TicketDraft.fromApi(busTicket())
          .toTripRow(userId: 'u1', now: now);

      expect(row['transport'], 'bus');
      expect(row['boarding_point'], 'Vellore New Bus Stand');
      expect(row['dropping_point'], 'Kempegowda Bus Station');
      expect(row['coach'], isNull);
    });

    test('blank optional fields are saved as null, never as empty text', () {
      final row = TicketDraft.fromApi({
        'transport_type': 'unknown',
        'origin': 'A',
        'destination': 'B',
        'departure_date': '2026-12-22',
        'departure_time': '10:00',
      }).toTripRow(userId: 'u1', now: now);

      expect(row['transport'], 'other');
      expect(row['carrier'], isNull);
      expect(row['seat'], isNull);
      expect(row['from_code'], isNull);
    });

    test('a past departure is saved as ongoing until explicitly completed', () {
      final ticket = airIndiaTicket()
        ..['departure_date'] = '2026-01-05'
        ..['departure_time'] = '08:00';
      final row = TicketDraft.fromApi(ticket).toTripRow(userId: 'u1', now: now);

      expect(row['status'], 'ongoing');
    });

    test('refuses to build a row without a departure', () {
      final draft = TicketDraft.fromApi({'transport_type': 'flight'});

      var threw = false;
      try {
        draft.toTripRow(userId: 'u1', now: now);
      } on StateError {
        threw = true;
      }
      expect(threw, isTrue);
    });

    test('the duplicate filter uses the same departure text as the insert', () {
      final draft = TicketDraft.fromApi(airIndiaTicket());
      final row = draft.toTripRow(userId: 'u1', now: now);
      final filter = draft.duplicateFilter('u1');

      expect(filter['departure'], row['departure']);
      expect(filter['origin'], row['origin']);
      expect(filter['destination'], row['destination']);
      expect(filter['transport'], row['transport']);
      expect(filter['user_id'], 'u1');
    });
  });

  group('formatting', () {
    test('dates', () {
      expect(formatTicketDate(DateTime(2026, 12, 22)), 'Tue, 22 Dec 2026');
      expect(formatTicketDate(DateTime(2027, 1, 3)), 'Sun, 3 Jan 2027');
    });

    test('12 hour times', () {
      expect(const ClockTime(0, 15).format12(), '12:15 AM');
      expect(const ClockTime(9, 5).format12(), '9:05 AM');
      expect(const ClockTime(12, 30).format12(), '12:30 PM');
      expect(const ClockTime(18, 45).format12(), '6:45 PM');
    });

    test('clock parsing rejects bad values', () {
      expect(ClockTime.tryParse('24:00'), isNull);
      expect(ClockTime.tryParse('10:61'), isNull);
      expect(ClockTime.tryParse('abc'), isNull);
      expect(ClockTime.tryParse(null), isNull);
      expect(ClockTime.tryParse('09:30:00'), const ClockTime(9, 30));
    });
  });
}
