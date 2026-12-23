import 'train_formatters.dart';

/// One station on the train's route, merged from the schedule (planned
/// times) and the live status (expected times and delays).
class TrainStop {
  const TrainStop({
    required this.code,
    required this.name,
    this.scheduledArrival = '',
    this.scheduledDeparture = '',
    this.expectedArrival = '',
    this.expectedDeparture = '',
    this.platform = '',
    this.delayMinutes,
    this.arrivalDelayMinutes,
  });

  final String code;
  final String name;
  final String scheduledArrival;
  final String scheduledDeparture;
  final String expectedArrival;
  final String expectedDeparture;
  final String platform;
  final num? delayMinutes;
  final num? arrivalDelayMinutes;

  /// Departure is what matters to someone boarding; arrival is the fallback
  /// (for example at the last station).
  String get scheduledTime =>
      scheduledDeparture.isNotEmpty ? scheduledDeparture : scheduledArrival;

  String get expectedTime =>
      expectedDeparture.isNotEmpty ? expectedDeparture : expectedArrival;

  bool get scheduledIsDeparture => scheduledDeparture.isNotEmpty;
}

/// Everything the train sections need, derived once from the raw Loko
/// responses. Nothing here is invented: a value is either in a response or
/// it is empty / null.
class TrainJourneyData {
  TrainJourneyData({
    required this.live,
    required this.schedule,
    required this.boardingCode,
    this.destinationCode = '',
  }) {
    stops = _buildStops();
    currentIndex = _findCurrentIndex();
    boardingIndex = _indexOf(boardingCode);
    destinationIndex = _indexOf(destinationCode);
  }

  final Map<String, dynamic>? live;
  final Map<String, dynamic>? schedule;
  final String boardingCode;
  final String destinationCode;

  late final List<TrainStop> stops;

  /// Index into [stops] of the train's current station, or -1 when unknown.
  late final int currentIndex;
  late final int boardingIndex;
  late final int destinationIndex;

  bool get hasLive => live != null;
  bool get hasSchedule => schedule != null && stops.isNotEmpty;

  String get trainName {
    final fromSchedule = cleanText(schedule?['train_name']);
    final raw = fromSchedule.isNotEmpty
        ? fromSchedule
        : cleanText(live?['train_name']);
    return formatTrainName(raw);
  }

  /// Where the train starts and ends its whole run.
  TrainStop? get routeStart => stops.isEmpty ? null : stops.first;
  TrainStop? get routeEnd => stops.isEmpty ? null : stops.last;

  String get routeStartName {
    final name = formatStationName(cleanText(schedule?['from_stn']));
    return name.isNotEmpty ? name : (routeStart?.name ?? '');
  }

  String get routeEndName {
    final name = formatStationName(cleanText(schedule?['to_stn']));
    return name.isNotEmpty ? name : (routeEnd?.name ?? '');
  }

  TrainStop? get boardingStop =>
      boardingIndex >= 0 ? stops[boardingIndex] : null;

  TrainStop? get destinationStop =>
      destinationIndex >= 0 ? stops[destinationIndex] : null;

  TrainStop? get currentStop => currentIndex >= 0 && currentIndex < stops.length
      ? stops[currentIndex]
      : null;

  TrainStop? get nextStop {
    final pitstop = live?['pitstop_next_to_curstn'];
    if (pitstop is Map) {
      final index = _indexOf(cleanText(pitstop['station_code']));
      if (index >= 0) return stops[index];
    }
    final next = currentIndex + 1;
    if (currentIndex >= 0 && next < stops.length) return stops[next];
    return null;
  }

  /// Delay reported for the whole train, in minutes.
  num? get trainDelay => num.tryParse(cleanText(live?['delay']));

  String get rawStatus => cleanText(live?['running_status']).toLowerCase();

  String get lastUpdated => cleanText(live?['lastUpdated']);

  /// Number of stops between the train's current position and the boarding
  /// station (negative once the train has gone past it). `null` if either
  /// position is unknown.
  int? get stopsToBoarding {
    if (currentIndex < 0 || boardingIndex < 0) return null;
    return boardingIndex - currentIndex;
  }

  bool get passedBoarding => (stopsToBoarding ?? 0) < 0;

  /// Whether a stop has already been passed.
  bool isPassed(int index) => currentIndex >= 0 && index < currentIndex;

  int _indexOf(String code) {
    final wanted = code.trim().toUpperCase();
    if (wanted.isEmpty) return -1;
    return stops.indexWhere((s) => s.code.toUpperCase() == wanted);
  }

  List<Map<String, dynamic>> _maps(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Map<String, dynamic>? _liveStopFor(
    String code,
    List<Map<String, dynamic>> l,
  ) {
    for (final stop in l) {
      if (cleanText(stop['station_code']).toUpperCase() == code.toUpperCase()) {
        return stop;
      }
    }
    return null;
  }

  List<TrainStop> _buildStops() {
    final liveStops = _maps(live?['days_schedule']);
    final planned = _maps(schedule?['stations']);

    if (planned.isNotEmpty) {
      return planned.map((stop) {
        final code = cleanText(stop['code']);
        final liveStop = _liveStopFor(code, liveStops);
        return TrainStop(
          code: code,
          name: _name(cleanText(stop['name']), code),
          scheduledArrival: cleanText(stop['arr_time']),
          scheduledDeparture: cleanText(stop['dep_time']),
          expectedArrival: cleanText(liveStop?['actual_arrival_time']),
          expectedDeparture: cleanText(liveStop?['actual_departure_time']),
          platform: cleanText(liveStop?['platform']).isNotEmpty
              ? cleanText(liveStop?['platform'])
              : cleanText(stop['platform']),
          arrivalDelayMinutes: num.tryParse(
            cleanText(liveStop?['delay_in_arrival']),
          ),
          delayMinutes: num.tryParse(
            cleanText(
              liveStop?['delay_in_departure'] ?? liveStop?['delay_in_arrival'],
            ),
          ),
        );
      }).toList();
    }

    return liveStops.map((stop) {
      final code = cleanText(stop['station_code']);
      return TrainStop(
        code: code,
        name: _name(cleanText(stop['name']), code),
        expectedArrival: cleanText(stop['actual_arrival_time']),
        expectedDeparture: cleanText(stop['actual_departure_time']),
        platform: cleanText(stop['platform']),
        delayMinutes: num.tryParse(
          cleanText(stop['delay_in_departure'] ?? stop['delay_in_arrival']),
        ),
      );
    }).toList();
  }

  String _name(String raw, String code) {
    final name = formatStationName(raw);
    return name.isNotEmpty ? name : code;
  }

  int _findCurrentIndex() {
    final liveStops = _maps(live?['days_schedule']);
    var code = '';
    for (final stop in liveStops) {
      if (stop['curStn'] == true) {
        code = cleanText(stop['station_code']);
        break;
      }
    }
    if (code.isEmpty) code = cleanText(live?['curStn']);
    return _indexOf(code);
  }
}
