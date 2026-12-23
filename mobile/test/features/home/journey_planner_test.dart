import 'package:flutter_test/flutter_test.dart';
import 'package:triply/features/home/journey_format.dart';
import 'package:triply/features/home/journey_planner.dart';

// A fixed "now" keeps every test deterministic: Wed 16 Dec 2026, 09:00.
final _now = DateTime(2026, 12, 16, 9);

DateTime _at(int hour, [int minute = 0, int dayOffset = 0]) =>
    DateTime(2026, 12, 16 + dayOffset, hour, minute);

JourneyLeg _leg(
  String from,
  String to,
  DateTime departure, {
  LegTransport transport = LegTransport.train,
  LegStatus status = LegStatus.upcoming,
  String? fromCode,
  String? toCode,
  String? carrier,
  String? serviceNumber,
}) {
  return JourneyLeg(
    from: LegPlace(name: from, code: fromCode),
    to: LegPlace(name: to, code: toCode),
    departure: departure,
    transport: transport,
    status: status,
    carrier: carrier,
    serviceNumber: serviceNumber,
  );
}

List<List<String>> _shape(List<Journey> journeys) => [
  for (final j in journeys)
    [for (final l in j.legs) '${l.from.label}>${l.to.label}'],
];

void main() {
  group('grouping', () {
    test('connects matching legs in chronological order', () {
      final journeys = JourneyPlanner.group([
        _leg('B', 'C', _at(14), transport: LegTransport.bus),
        _leg('A', 'B', _at(10), transport: LegTransport.train),
      ]);
      expect(_shape(journeys), [
        ['A>B', 'B>C'],
      ]);
    });

    test('supports mixed transport: train, flight, bus', () {
      final journeys = JourneyPlanner.group([
        _leg('Katpadi', 'Chennai', _at(6, 0, 1), transport: LegTransport.train),
        _leg(
          'Chennai',
          'Mumbai',
          _at(11, 0, 1),
          transport: LegTransport.flight,
        ),
        _leg('Mumbai', 'Pune', _at(15, 30, 1), transport: LegTransport.bus),
      ]);
      expect(journeys, hasLength(1));
      expect(journeys.single.legs, hasLength(3));
    });

    test(
      'matching places alone is not enough: far-apart legs stay separate',
      () {
        final journeys = JourneyPlanner.group([
          _leg('A', 'B', _at(8)),
          _leg('B', 'C', _at(8, 0, 3)), // three days later
        ]);
        expect(journeys, hasLength(2));
      },
    );

    test('same date and place but different cities are not grouped', () {
      final journeys = JourneyPlanner.group([
        _leg('Delhi', 'Agra', _at(8)),
        _leg('Mumbai', 'Pune', _at(12)),
      ]);
      expect(journeys, hasLength(2));
    });

    test(
      'a leg departing too soon after the previous one is not a connection',
      () {
        final journeys = JourneyPlanner.group([
          _leg('A', 'B', _at(10), transport: LegTransport.flight),
          _leg('B', 'C', _at(10, 20), transport: LegTransport.bus),
        ]);
        expect(journeys, hasLength(2));
      },
    );

    test('window depends on the previous transport', () {
      final busThenTrain = JourneyPlanner.group([
        _leg('A', 'B', _at(0, 0, 0), transport: LegTransport.bus),
        _leg('B', 'C', _at(17), transport: LegTransport.train), // 17h gap
      ]);
      expect(busThenTrain, hasLength(1)); // bus limit is 18h

      final flightThenTrain = JourneyPlanner.group([
        _leg('A', 'B', _at(0), transport: LegTransport.flight),
        _leg('B', 'C', _at(17), transport: LegTransport.train), // 17h gap
      ]);
      expect(flightThenTrain, hasLength(2)); // flight limit is 16h
    });

    test('loose place matches use the tighter window', () {
      // "Chennai Central" -> "Chennai" is only a fuzzy match.
      final within = JourneyPlanner.group([
        _leg('Katpadi', 'Chennai Central', _at(6)),
        _leg('Chennai', 'Mumbai', _at(15), transport: LegTransport.flight),
      ]);
      expect(within, hasLength(1)); // 9h <= 12h

      final beyond = JourneyPlanner.group([
        _leg('Katpadi', 'Chennai Central', _at(6)),
        _leg('Chennai', 'Mumbai', _at(21), transport: LegTransport.flight),
      ]);
      expect(beyond, hasLength(2)); // 15h > 12h fuzzy cap

      final exact = JourneyPlanner.group([
        _leg('Katpadi', 'Chennai', _at(6)),
        _leg('Chennai', 'Mumbai', _at(21), transport: LegTransport.flight),
      ]);
      expect(exact, hasLength(1)); // exact match allows up to 24h after a train
    });

    test('codes match even when names differ', () {
      final journeys = JourneyPlanner.group([
        _leg('Somewhere', 'Chennai Central', _at(6), toCode: 'MAS'),
        _leg('Chennai Station', 'Goa', _at(10), fromCode: 'mas'),
      ]);
      expect(journeys, hasLength(1));
    });

    test('unrelated places with a shared prefix do not match', () {
      expect(
        JourneyPlanner.matchPlaces(
          LegPlace(name: 'Goa'),
          LegPlace(name: 'Goalpara'),
        ),
        LocationMatch.none,
      );
      expect(
        JourneyPlanner.matchPlaces(
          LegPlace(name: 'Mumbai CSMT'),
          LegPlace(name: 'Mumbai'),
        ),
        LocationMatch.fuzzy,
      );
    });

    test('a return to the start is a separate trip, not a connection', () {
      final journeys = JourneyPlanner.group([
        _leg('A', 'B', _at(8), transport: LegTransport.bus),
        _leg('B', 'A', _at(17), transport: LegTransport.bus),
      ]);
      expect(journeys, hasLength(2));
    });

    test('interleaved unrelated bookings do not break a real connection', () {
      final journeys = JourneyPlanner.group([
        _leg('A', 'B', _at(8)),
        _leg('X', 'Y', _at(9)),
        _leg('B', 'C', _at(11), transport: LegTransport.bus),
      ]);
      expect(_shape(journeys), [
        ['A>B', 'B>C'],
        ['X>Y'],
      ]);
    });

    test('a leg only continues one journey; the closer departure wins', () {
      final journeys = JourneyPlanner.group([
        _leg('A', 'B', _at(6)),
        _leg('A2', 'B', _at(9)),
        _leg('B', 'C', _at(11), transport: LegTransport.bus),
      ]);
      expect(_shape(journeys), [
        ['A>B'],
        ['A2>B', 'B>C'],
      ]);
    });

    test('inconsistent statuses are not joined', () {
      final journeys = JourneyPlanner.group([
        _leg('A', 'B', _at(6), status: LegStatus.upcoming),
        _leg('B', 'C', _at(10), status: LegStatus.completed),
      ]);
      expect(journeys, hasLength(2));
    });

    test('empty or missing places never match', () {
      expect(
        JourneyPlanner.matchPlaces(LegPlace(name: ''), LegPlace(name: '')),
        LocationMatch.none,
      );
      expect(
        JourneyPlanner.matchPlaces(
          LegPlace(name: 'null'),
          LegPlace(name: 'null'),
        ),
        LocationMatch.none,
      );
    });

    test('equal departures keep input order', () {
      final journeys = JourneyPlanner.group([
        _leg('P', 'Q', _at(8)),
        _leg('R', 'S', _at(8)),
      ]);
      expect(_shape(journeys), [
        ['P>Q'],
        ['R>S'],
      ]);
    });

    test('empty input gives no journeys', () {
      expect(JourneyPlanner.group(const []), isEmpty);
    });
  });

  group('parsing trip maps', () {
    test('reads the Home trip map and trims text', () {
      final leg = JourneyLeg.tryFromMap({
        'from': ' Chennai ',
        'to': 'Mumbai',
        'departure': _at(11),
        'transport': 'Flight',
        'from_code': 'MAA',
        'to_code': null,
        'carrier': '  ',
        'service_number': '6E 512',
        'status': 'ongoing',
      });
      expect(leg, isNotNull);
      expect(leg!.from.label, 'MAA');
      expect(leg.from.detail, 'Chennai');
      expect(leg.to.label, 'Mumbai');
      expect(leg.to.detail, isNull);
      expect(leg.transport, LegTransport.flight);
      expect(leg.status, LegStatus.ongoing);
      expect(leg.carrier, isNull);
      expect(leg.serviceNumber, '6E 512');
    });

    test('rows without a usable route or departure are skipped', () {
      expect(
        JourneyLeg.tryFromMap({'from': '', 'to': 'X', 'departure': _at(8)}),
        isNull,
      );
      expect(
        JourneyLeg.tryFromMap({'from': 'X', 'to': null, 'departure': _at(8)}),
        isNull,
      );
      expect(
        JourneyLeg.tryFromMap({'from': 'X', 'to': 'Y', 'departure': 'soon'}),
        isNull,
      );
    });

    test('unknown transport and status fall back safely', () {
      final leg = JourneyLeg.tryFromMap({
        'from': 'X',
        'to': 'Y',
        'departure': _at(8),
        'transport': 'ferry',
        'status': 'weird',
      })!;
      expect(leg.transport, LegTransport.other);
      expect(leg.status, LegStatus.upcoming);
    });
  });

  group('countdown selection', () {
    JourneySelection? select(List<JourneyLeg> legs, [DateTime? at]) =>
        JourneyPlanner.select(JourneyPlanner.group(legs), at ?? _now);

    test('counts down to the first future leg of an upcoming journey', () {
      final s = select([
        _leg('A', 'B', _at(12)),
        _leg('B', 'C', _at(16), transport: LegTransport.bus),
      ])!;
      expect(s.activeIndex, 0);
      expect(s.countdownLeg!.from.label, 'A');
      expect(s.hasOngoing, isFalse);
    });

    test('ongoing leg: countdown targets the next connecting leg', () {
      final s = select([
        _leg('A', 'B', _at(7), status: LegStatus.ongoing),
        _leg('B', 'C', _at(12), transport: LegTransport.bus),
      ])!;
      expect(s.activeIndex, 0);
      expect(s.countdownLeg!.from.label, 'B');
      expect(s.isInProgress, isTrue);
    });

    test('completed first leg: advances to the next incomplete leg', () {
      final s = select([
        _leg('A', 'B', _at(6), status: LegStatus.completed),
        _leg('B', 'C', _at(12), transport: LegTransport.bus),
      ])!;
      expect(s.activeIndex, 1);
      expect(s.countdownIndex, 1);
      expect(s.completedCount, 1);
      expect(s.isInProgress, isTrue);
    });

    test('between connecting legs beats an unrelated sooner trip', () {
      final s = select([
        _leg('A', 'B', _at(6), status: LegStatus.completed),
        _leg('B', 'C', _at(20), transport: LegTransport.bus),
        _leg('X', 'Y', _at(10)), // unrelated, departs sooner
      ])!;
      expect(s.journey.legs.first.from.label, 'A');
      expect(s.countdownLeg!.from.label, 'B');
    });

    test('final leg ongoing: no countdown target', () {
      final s = select([
        _leg('A', 'B', _at(6), status: LegStatus.completed),
        _leg(
          'B',
          'C',
          _at(8),
          status: LegStatus.ongoing,
          transport: LegTransport.bus,
        ),
      ])!;
      expect(s.activeIndex, 1);
      expect(s.countdownLeg, isNull);
    });

    test('fully completed journey hands over to the next upcoming journey', () {
      final s = select([
        _leg('A', 'B', _at(1), status: LegStatus.completed),
        _leg(
          'B',
          'C',
          _at(5),
          status: LegStatus.completed,
          transport: LegTransport.bus,
        ),
        _leg('X', 'Y', _at(20, 0, 1)),
      ])!;
      expect(s.journey.legs.single.from.label, 'X');
      expect(s.countdownLeg!.from.label, 'X');
    });

    test('earliest upcoming journey is chosen', () {
      final s = select([
        _leg('P', 'Q', _at(20, 0, 2)),
        _leg('X', 'Y', _at(20, 0, 1)),
      ])!;
      expect(s.activeLeg.from.label, 'X');
    });

    test('no upcoming trips gives null', () {
      expect(
        select([_leg('A', 'B', _at(1), status: LegStatus.completed)]),
        isNull,
      );
      expect(select(const []), isNull);
    });

    test('upcoming leg whose time has passed is lapsed, not counted', () {
      final legs = [
        _leg('A', 'B', _at(7)), // marked upcoming, 07:00 < now
        _leg('B', 'C', _at(13), transport: LegTransport.bus),
      ];
      final s = select(legs)!;
      expect(s.phases.first, LegPhase.lapsed);
      expect(s.activeIndex, 1);
      expect(s.countdownLeg!.from.label, 'B');
      expect(select([legs.first]), isNull);
    });

    test('a stale ongoing status does not pin the screen forever', () {
      final s = select([
        _leg('A', 'B', _at(8, 0, -6), status: LegStatus.ongoing),
        _leg('X', 'Y', _at(20)),
      ])!;
      expect(s.activeLeg.from.label, 'X');
    });

    test('selection advances once the departure passes', () {
      final legs = [
        _leg('A', 'B', _at(12)),
        _leg('B', 'C', _at(16), transport: LegTransport.bus),
      ];
      final before = select(legs, _at(11, 59))!;
      expect(before.countdownLeg!.from.label, 'A');
      final after = select(
        legs,
        _at(12, 0, 0).add(const Duration(seconds: 1)),
      )!;
      expect(after.countdownLeg!.from.label, 'B');
    });

    test('nextBoundary is the earliest future scheduled departure', () {
      final journeys = JourneyPlanner.group([
        _leg('A', 'B', _at(7)), // past
        _leg('B', 'C', _at(13), transport: LegTransport.bus),
        _leg('X', 'Y', _at(11)),
      ]);
      expect(JourneyPlanner.nextBoundary(journeys, _now), _at(11));
      expect(JourneyPlanner.nextBoundary(const [], _now), isNull);
    });

    test('demo journey contains completed, ongoing and upcoming legs', () {
      final journeys = JourneyPlanner.group(JourneyPlanner.demoLegs(_now));
      expect(journeys, hasLength(1));
      expect(journeys.single.legs, hasLength(3));

      final selection = JourneyPlanner.select(journeys, _now)!;
      expect(selection.phases, [
        LegPhase.completed,
        LegPhase.ongoing,
        LegPhase.upcoming,
      ]);
      expect(selection.activeIndex, 1);
      expect(selection.countdownIndex, 2);
    });
  });

  group('countdown parts', () {
    test('splits a duration', () {
      final p = CountdownParts.fromDuration(
        const Duration(days: 2, hours: 5, minutes: 12, seconds: 8),
      );
      expect([p.days, p.hours, p.minutes, p.seconds], [2, 5, 12, 8]);
      expect(p.hasDays, isTrue);
    });

    test('negative durations clamp to zero', () {
      final p = CountdownParts.fromDuration(const Duration(seconds: -5));
      expect(p.isZero, isTrue);
      expect(p, CountdownParts.fromDuration(Duration.zero));
    });
  });

  group('formatting', () {
    test('day labels are relative then absolute', () {
      expect(formatDay(_at(6), _now), 'Today');
      expect(formatDay(_at(6, 0, 1), _now), 'Tomorrow');
      expect(formatDay(_at(6, 0, -1), _now), 'Yesterday');
      expect(formatDay(_at(6, 0, 4), _now), 'Sun 20 Dec');
      expect(formatDay(DateTime(2027, 1, 3, 6), _now), 'Sun 3 Jan 2027');
    });

    test('time uses 12-hour format with AM/PM', () {
      expect(formatTime(DateTime(2026, 12, 16, 0, 5)), '12:05 AM');
      expect(formatTime(DateTime(2026, 12, 16, 6, 5)), '6:05 AM');
      expect(formatTime(DateTime(2026, 12, 16, 12, 0)), '12:00 PM');
      expect(formatTime(DateTime(2026, 12, 16, 15, 30)), '3:30 PM');
      expect(formatWhen(_at(15, 30, 1), _now), 'Tomorrow, 3:30 PM');
    });

    test('leg meta only includes fields that exist', () {
      expect(
        legMeta(
          _leg(
            'A',
            'B',
            _at(8),
            carrier: 'IndiGo',
            serviceNumber: '6E 512',
            transport: LegTransport.flight,
          ),
        ),
        'Flight · IndiGo · 6E 512',
      );
      expect(
        legMeta(_leg('A', 'B', _at(8), serviceNumber: '20607')),
        'Train · 20607',
      );
      expect(
        legMeta(_leg('A', 'B', _at(8), transport: LegTransport.bus)),
        'Bus',
      );
    });
  });
}
