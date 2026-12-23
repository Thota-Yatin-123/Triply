import 'package:flutter_test/flutter_test.dart';
import 'package:triply/features/trips/train/train_coach_kind.dart';
import 'package:triply/features/trips/train/train_formation.dart';
import 'package:triply/features/trips/train/train_formatters.dart';
import 'package:triply/features/trips/train/train_journey_data.dart';
import 'package:triply/features/trips/train/train_pnr_summary.dart';

void main() {
  group('formatters', () {
    test('station and train names', () {
      expect(formatStationName('CHENNAI CENTRAL'), 'Chennai Central');
      expect(formatStationName('KSR BENGALURU JN'), 'KSR Bengaluru Junction');
      expect(formatStationName('Katpadi Jn'), 'Katpadi Jn');
      expect(formatTrainName('COROMANDEL EXP'), 'Coromandel Express');
    });

    test('times and delays', () {
      expect(formatClockTime('14:35'), '2:35 PM');
      expect(formatClockTime('00:05:00'), '12:05 AM');
      expect(formatClockTime('--'), '');
      expect(formatDelay(0), 'On time');
      expect(formatDelay(12), '12 min late');
      expect(formatDelay(65), '1 h 5 min late');
      expect(formatDelay(null), 'Not available');
    });

    test('updated-at wording', () {
      final now = DateTime(2026, 12, 20, 15);
      expect(
        formatUpdatedAt('2026-12-20T14:56:00', now: now),
        'Updated 4 min ago',
      );
      expect(
        formatUpdatedAt('2026-12-19T12:10:00', now: now),
        'Updated 19 Dec, 12:10 PM',
      );
    });

    test('ordinals and PNR', () {
      expect(ordinal(1), '1st');
      expect(ordinal(12), '12th');
      expect(ordinal(23), '23rd');
      expect(formatPnr('2345678901'), '234-5678901');
    });
  });

  group('reservation status', () {
    test('plain-language titles', () {
      expect(describeReservationStatus('CNF').title, 'Confirmed');
      expect(
        describeReservationStatus('RAC 12').title,
        'Reservation Against Cancellation (position 12)',
      );
      expect(
        describeReservationStatus('GNWL 24/WL 17').title,
        'Waiting list (position 17)',
      );
      expect(
        describeReservationStatus('B2, 34, UB').seatNote,
        'Coach B2, seat 34, upper berth',
      );
    });

    test('summarises passengers and finds flat bookings', () {
      final summary = summarisePnr({
        'chart_status': 'Chart Not Prepared',
        'passengers': [
          {'booking_status': 'GNWL 24', 'current_status': 'WL 17'},
          {'booking_status': 'CNF', 'current_status': 'CNF'},
        ],
      });
      expect(summary.passengers.length, 2);
      expect(summary.chartNote, contains('not been prepared'));
      expect(
        summarisePnr({
          'data': {'status': 'CNF'},
        }).passengers.length,
        1,
      );
    });
  });

  group('formation', () {
    final formation = TrainFormation.fromRake([
      {'code': 'ENG', 'category': 'loco'},
      {'code': 'EOG', 'category': 'eog'},
      {'code': 'S1'},
      {'code': 'S2'},
      {'code': 'B1'},
    ]);

    test('keeps the order and counts carriages only', () {
      expect(formation.units.length, 5);
      expect(formation.carriageCount, 4);
      expect(formation.facing, TrainFacing.left);
      expect(formation.positionAt(0), isNull);
      expect(formation.positionAt(3), 3);
      expect(formation.indexOfCode('b1'), 4);
    });

    test('classifies coaches', () {
      expect(CoachKind.classify(code: 'B1').label, 'Third AC');
      expect(CoachKind.classify(code: 'S5'), CoachKind.sleeper);
      expect(CoachKind.classify(code: 'ZZ9'), CoachKind.other);
      expect(bookedCoachCode('Coach B 2 / 34'), 'B2');
    });
  });

  test('journey data merges schedule and live status', () {
    final data = TrainJourneyData(
      live: {
        'running_status': 'running',
        'delay': 12,
        'days_schedule': [
          {'station_code': 'MAS', 'name': 'CHENNAI CENTRAL'},
          {'station_code': 'AJJ', 'name': 'ARAKKONAM JN', 'curStn': true},
          {
            'station_code': 'KPD',
            'name': 'KATPADI JN',
            'actual_departure_time': '14:22',
            'platform': '3',
            'delay_in_departure': 12,
          },
        ],
      },
      schedule: {
        'stations': [
          {'code': 'MAS', 'name': 'CHENNAI CENTRAL', 'dep_time': '12:00'},
          {'code': 'AJJ', 'name': 'ARAKKONAM JN', 'dep_time': '13:02'},
          {'code': 'KPD', 'name': 'KATPADI JN', 'dep_time': '14:10'},
        ],
      },
      boardingCode: 'kpd',
    );
    expect(data.currentIndex, 1);
    expect(data.stopsToBoarding, 1);
    expect(data.boardingStop?.scheduledTime, '14:10');
    expect(data.boardingStop?.expectedTime, '14:22');
    expect(data.boardingStop?.platform, '3');
    expect(data.nextStop?.name, 'Katpadi Junction');
  });
}
