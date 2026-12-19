/// Journey grouping and countdown selection for the Home carousel.
///
/// This file is deliberately pure Dart (no Flutter imports) so it can be unit
/// tested without a widget tree.
///
/// ## What the data allows
///
/// A trip row only has an origin, a destination, a *departure* time, a
/// transport type and a status. There is no arrival time and no journey-group
/// id. So nothing in here ever treats a departure time as an arrival time or
/// invents one. Instead, whether two legs belong to the same connecting
/// journey is a heuristic over what we do have:
///
///  1. **Places must match.** The previous leg's destination must be the next
///     leg's origin, by code or name ([LocationMatch.exact]), or by a looser
///     word-level match such as "Chennai Central" -> "Chennai"
///     ([LocationMatch.fuzzy]).
///  2. **Time must be plausible.** The gap between the two *departures* must be
///     at least a minimum for the previous transport (a leg takes some time)
///     and at most a maximum (travel time + a sensible layover). Fuzzy place
///     matches get a tighter maximum.
///  3. **Status must be consistent.** A later leg can't be further along than
///     an earlier one (e.g. completed after upcoming).
///  4. **No loops.** A leg that returns to a place the journey already visited
///     (including its start) is treated as a separate trip, e.g. a same-day
///     return.
///
/// When any rule is unsure the legs stay separate: a missing connection is
/// less misleading than a wrong one.
///
/// Limits of the heuristic: it cannot know real arrival times, it can't tell a
/// connection from two unrelated bookings that happen to chain by place and
/// time, and place matching is text-based (see [JourneyPlanner.matchPlaces]).
/// The thresholds live in [JourneyPlannerConfig].
library;

/// How a leg is travelled.
enum LegTransport {
  flight,
  train,
  bus,
  other;

  static LegTransport parse(Object? raw) {
    if (raw is! String) return LegTransport.other;
    return switch (raw.trim().toLowerCase()) {
      'flight' => LegTransport.flight,
      'train' => LegTransport.train,
      'bus' => LegTransport.bus,
      _ => LegTransport.other,
    };
  }

  /// Short human label. Never empty.
  String get label => switch (this) {
    LegTransport.flight => 'Flight',
    LegTransport.train => 'Train',
    LegTransport.bus => 'Bus',
    LegTransport.other => 'Trip',
  };
}

/// Status as stored in the database. Declaration order is progress order, so
/// [index] can be compared.
enum LegStatus {
  completed,
  ongoing,
  upcoming;

  static LegStatus parse(Object? raw) {
    if (raw is! String) return LegStatus.upcoming;
    return switch (raw.trim().toLowerCase()) {
      'completed' => LegStatus.completed,
      'ongoing' => LegStatus.ongoing,
      _ => LegStatus.upcoming,
    };
  }
}

/// A leg's state *at a given moment*, derived from [LegStatus] and the
/// scheduled departure. Only scheduled times are used; nothing is live.
enum LegPhase {
  /// Marked completed.
  completed,

  /// Marked ongoing.
  ongoing,

  /// Marked upcoming and the scheduled departure is still in the future.
  upcoming,

  /// Still marked upcoming but the scheduled departure has passed (the status
  /// was never updated), or marked ongoing for implausibly long. It is not a
  /// countdown target and not shown as completed.
  lapsed,
}

enum LocationMatch { none, fuzzy, exact }

/// One end of a leg: a place name and/or code (at least one is present).
class LegPlace {
  LegPlace({String? name, String? code}) : this._(_clean(name), _clean(code));

  LegPlace._(this.name, this.code)
    : _keys = {
        for (final v in [name, code])
          if (v != null && _normalise(v).isNotEmpty) _normalise(v),
      },
      _core = _coreTokens(name ?? code ?? '');

  final String? name;
  final String? code;
  final Set<String> _keys;
  final List<String> _core;

  /// Short text to show big: the code when there is one, else the name.
  String get label => code ?? name ?? '';

  /// A secondary line (the name under a code), or null when it adds nothing.
  String? get detail {
    final n = name;
    final c = code;
    if (n == null || c == null) return null;
    return _normalise(n) == _normalise(c) ? null : n;
  }

  bool get isEmpty => label.isEmpty;
}

/// One bookable leg of travel.
class JourneyLeg {
  JourneyLeg({
    required this.from,
    required this.to,
    required this.departure,
    required this.transport,
    required this.status,
    String? carrier,
    String? serviceNumber,
  }) : carrier = _clean(carrier),
       serviceNumber = _clean(serviceNumber);

  final LegPlace from;
  final LegPlace to;
  final DateTime departure;
  final LegTransport transport;
  final LegStatus status;
  final String? carrier;
  final String? serviceNumber;

  /// Builds a leg from the Home trip map (see `main.dart`). Returns null when
  /// the row cannot be shown honestly: no usable departure, or a missing
  /// origin or destination.
  static JourneyLeg? tryFromMap(Map<String, dynamic> map) {
    final departure = map['departure'];
    if (departure is! DateTime) return null;
    final from = LegPlace(
      name: _asText(map['from']),
      code: _asText(map['from_code']),
    );
    final to = LegPlace(
      name: _asText(map['to']),
      code: _asText(map['to_code']),
    );
    if (from.isEmpty || to.isEmpty) return null;
    return JourneyLeg(
      from: from,
      to: to,
      departure: departure,
      transport: LegTransport.parse(map['transport']),
      status: LegStatus.parse(map['status']),
      carrier: _asText(map['carrier']),
      serviceNumber: _asText(map['service_number']),
    );
  }
}

/// Legs that plausibly form one connecting journey, in departure order.
class Journey {
  Journey(List<JourneyLeg> legs) : legs = List.unmodifiable(legs);

  final List<JourneyLeg> legs;

  JourneyLeg get first => legs.first;
  JourneyLeg get last => legs.last;
  bool get isMultiLeg => legs.length > 1;

  /// "KPD -> PUNE" style summary of the whole journey.
  String get routeSummary => '${first.from.label} → ${last.to.label}';
}

/// Tunable limits for the grouping heuristic.
///
/// The maximum gaps are between *departures*, so they cover the previous
/// leg's travel time plus the layover. They are intentionally conservative.
class JourneyPlannerConfig {
  const JourneyPlannerConfig({
    this.maxGapAfterFlight = const Duration(hours: 16),
    this.maxGapAfterTrain = const Duration(hours: 24),
    this.maxGapAfterBus = const Duration(hours: 18),
    this.maxGapAfterOther = const Duration(hours: 12),
    this.fuzzyMaxGap = const Duration(hours: 12),
    this.ongoingStaleAfter = const Duration(hours: 72),
  });

  final Duration maxGapAfterFlight;
  final Duration maxGapAfterTrain;
  final Duration maxGapAfterBus;
  final Duration maxGapAfterOther;

  /// Tighter ceiling when places only match loosely.
  final Duration fuzzyMaxGap;

  /// A leg marked `ongoing` whose departure is older than this is treated as
  /// [LegPhase.lapsed], so a status that was never cleared cannot pin the Home
  /// screen to an old trip forever.
  final Duration ongoingStaleAfter;

  /// Shortest believable time between two consecutive departures: the earlier
  /// leg has to take at least this long. Not an arrival estimate.
  Duration minGapAfter(LegTransport t) => switch (t) {
    LegTransport.flight => const Duration(minutes: 45),
    LegTransport.train => const Duration(minutes: 20),
    LegTransport.bus => const Duration(minutes: 20),
    LegTransport.other => const Duration(minutes: 15),
  };

  Duration maxGapAfter(LegTransport t) => switch (t) {
    LegTransport.flight => maxGapAfterFlight,
    LegTransport.train => maxGapAfterTrain,
    LegTransport.bus => maxGapAfterBus,
    LegTransport.other => maxGapAfterOther,
  };
}

/// What the Home carousel should show right now.
class JourneySelection {
  JourneySelection._({
    required this.journey,
    required this.phases,
    required this.activeIndex,
    required this.countdownIndex,
  });

  final Journey journey;

  /// Phase of each leg, same order as [Journey.legs].
  final List<LegPhase> phases;

  /// The leg to highlight: the ongoing leg, else the next upcoming one.
  final int activeIndex;

  /// The leg whose scheduled departure is counted down to, or null when
  /// nothing later is scheduled (e.g. final leg already ongoing).
  final int? countdownIndex;

  JourneyLeg get activeLeg => journey.legs[activeIndex];
  JourneyLeg? get countdownLeg =>
      countdownIndex == null ? null : journey.legs[countdownIndex!];

  bool get hasOngoing => phases.contains(LegPhase.ongoing);
  int get completedCount => phases.where((p) => p == LegPhase.completed).length;

  /// True once any leg has started, i.e. we are mid-journey (including
  /// between connections).
  bool get isInProgress =>
      phases.any((p) => p != LegPhase.upcoming) &&
      phases.any((p) => p == LegPhase.ongoing || p == LegPhase.upcoming);
}

/// Remaining time split for display.
class CountdownParts {
  const CountdownParts({
    required this.days,
    required this.hours,
    required this.minutes,
    required this.seconds,
  });

  factory CountdownParts.fromDuration(Duration d) {
    final t = d.isNegative ? Duration.zero : d;
    return CountdownParts(
      days: t.inDays,
      hours: t.inHours.remainder(24),
      minutes: t.inMinutes.remainder(60),
      seconds: t.inSeconds.remainder(60),
    );
  }

  final int days;
  final int hours;
  final int minutes;
  final int seconds;

  bool get hasDays => days > 0;
  bool get isZero => days == 0 && hours == 0 && minutes == 0 && seconds == 0;

  @override
  bool operator ==(Object other) =>
      other is CountdownParts &&
      other.days == days &&
      other.hours == hours &&
      other.minutes == minutes &&
      other.seconds == seconds;

  @override
  int get hashCode => Object.hash(days, hours, minutes, seconds);
}

abstract final class JourneyPlanner {
  /// Splits [legs] into journeys. Input order does not matter.
  static List<Journey> group(
    Iterable<JourneyLeg> legs, {
    JourneyPlannerConfig config = const JourneyPlannerConfig(),
  }) {
    final all = legs.toList();
    final order = List<int>.generate(all.length, (i) => i)
      ..sort((a, b) {
        final c = all[a].departure.compareTo(all[b].departure);
        return c != 0 ? c : a.compareTo(b); // stable on ties
      });

    final chains = <List<JourneyLeg>>[];
    for (final i in order) {
      final leg = all[i];
      List<JourneyLeg>? best;
      Duration? bestGap;
      for (final chain in chains) {
        final gap = _connectionGap(chain, leg, config);
        if (gap == null) continue;
        if (bestGap == null || gap < bestGap) {
          best = chain;
          bestGap = gap;
        }
      }
      if (best != null) {
        best.add(leg);
      } else {
        chains.add([leg]);
      }
    }
    return [for (final c in chains) Journey(c)];
  }

  /// Gap between departures when [next] may follow [chain], else null.
  static Duration? _connectionGap(
    List<JourneyLeg> chain,
    JourneyLeg next,
    JourneyPlannerConfig config,
  ) {
    final prev = chain.last;
    final gap = next.departure.difference(prev.departure);
    if (gap < config.minGapAfter(prev.transport)) return null;

    final match = matchPlaces(prev.to, next.from);
    if (match == LocationMatch.none) return null;

    var limit = config.maxGapAfter(prev.transport);
    if (match == LocationMatch.fuzzy && config.fuzzyMaxGap < limit) {
      limit = config.fuzzyMaxGap;
    }
    if (gap > limit) return null;

    if (next.status.index < prev.status.index) return null;

    // Never loop back to somewhere the journey already visited.
    for (final leg in chain) {
      if (matchPlaces(next.to, leg.from) != LocationMatch.none) return null;
      if (matchPlaces(next.to, leg.to) != LocationMatch.none) return null;
    }
    return gap;
  }

  /// How well two places match. Empty values never match.
  static LocationMatch matchPlaces(LegPlace a, LegPlace b) {
    if (a._keys.intersection(b._keys).isNotEmpty) return LocationMatch.exact;
    final x = a._core;
    final y = b._core;
    if (x.isEmpty || y.isEmpty) return LocationMatch.none;
    final shorter = x.length <= y.length ? x : y;
    final longer = identical(shorter, x) ? y : x;
    for (var i = 0; i < shorter.length; i++) {
      if (shorter[i] != longer[i]) return LocationMatch.none;
    }
    if (shorter.length == 1 && shorter.first.length < 3) {
      return LocationMatch.none;
    }
    return LocationMatch.fuzzy;
  }

  static LegPhase phaseOf(
    JourneyLeg leg,
    DateTime now, {
    JourneyPlannerConfig config = const JourneyPlannerConfig(),
  }) {
    switch (leg.status) {
      case LegStatus.completed:
        return LegPhase.completed;
      case LegStatus.ongoing:
        return now.difference(leg.departure) > config.ongoingStaleAfter
            ? LegPhase.lapsed
            : LegPhase.ongoing;
      case LegStatus.upcoming:
        return leg.departure.isAfter(now) ? LegPhase.upcoming : LegPhase.lapsed;
    }
  }

  /// Picks the journey and legs the carousel should show at [now], or null
  /// when nothing is ongoing or upcoming.
  ///
  /// Priority: a journey with an ongoing leg; else one that has already
  /// started (a completed or lapsed leg) and still has a future leg, i.e. we
  /// are between connections; else the journey departing soonest. Within the
  /// chosen journey, the countdown targets the next future leg after the
  /// ongoing one, never an unrelated trip.
  static JourneySelection? select(
    List<Journey> journeys,
    DateTime now, {
    JourneyPlannerConfig config = const JourneyPlannerConfig(),
  }) {
    JourneySelection? ongoing;
    DateTime? ongoingDeparture;
    JourneySelection? midJourney;
    DateTime? midNext;
    JourneySelection? upcoming;
    DateTime? upcomingNext;

    for (final journey in journeys) {
      final phases = [
        for (final leg in journey.legs) phaseOf(leg, now, config: config),
      ];
      final ongoingIndex = phases.lastIndexOf(LegPhase.ongoing);
      final nextIndex = phases.indexWhere(
        (p) => p == LegPhase.upcoming,
        ongoingIndex + 1,
      );
      if (ongoingIndex < 0 && nextIndex < 0) continue;

      final selection = JourneySelection._(
        journey: journey,
        phases: phases,
        activeIndex: ongoingIndex >= 0 ? ongoingIndex : nextIndex,
        countdownIndex: nextIndex >= 0 ? nextIndex : null,
      );

      if (ongoingIndex >= 0) {
        final dep = journey.legs[ongoingIndex].departure;
        if (ongoingDeparture == null || dep.isAfter(ongoingDeparture)) {
          ongoing = selection;
          ongoingDeparture = dep;
        }
        continue;
      }

      final next = journey.legs[nextIndex].departure;
      final started = phases.any(
        (p) => p == LegPhase.completed || p == LegPhase.lapsed,
      );
      if (started) {
        if (midNext == null || next.isBefore(midNext)) {
          midJourney = selection;
          midNext = next;
        }
      } else if (upcomingNext == null || next.isBefore(upcomingNext)) {
        upcoming = selection;
        upcomingNext = next;
      }
    }
    return ongoing ?? midJourney ?? upcoming;
  }

  /// The earliest future scheduled departure, i.e. the next moment the
  /// selection can change on its own. Null when there is none.
  static DateTime? nextBoundary(
    List<Journey> journeys,
    DateTime now, {
    JourneyPlannerConfig config = const JourneyPlannerConfig(),
  }) {
    DateTime? best;
    for (final journey in journeys) {
      for (final leg in journey.legs) {
        if (phaseOf(leg, now, config: config) != LegPhase.upcoming) continue;
        if (best == null || leg.departure.isBefore(best)) best = leg.departure;
      }
    }
    return best;
  }

  /// Sample legs for demo mode. Clearly sample data: two days from [now].
  static List<JourneyLeg> demoLegs(DateTime now) {
    return [
      JourneyLeg(
        from: LegPlace(name: 'Chennai Central', code: 'MAS'),
        to: LegPlace(name: 'Bengaluru City', code: 'SBC'),
        departure: now.subtract(const Duration(hours: 4)),
        transport: LegTransport.train,
        status: LegStatus.completed,
        carrier: 'Indian Railways',
        serviceNumber: '12657',
      ),
      JourneyLeg(
        from: LegPlace(name: 'Bengaluru', code: 'BLR'),
        to: LegPlace(name: 'Mumbai', code: 'BOM'),
        departure: now.subtract(const Duration(hours: 2)),
        transport: LegTransport.flight,
        status: LegStatus.ongoing,
        carrier: 'IndiGo',
        serviceNumber: '6E 512',
      ),
      JourneyLeg(
        from: LegPlace(name: 'Mumbai', code: 'BOM'),
        to: LegPlace(name: 'Pune', code: 'PNQ'),
        departure: now.add(const Duration(hours: 3)),
        transport: LegTransport.bus,
        status: LegStatus.upcoming,
        carrier: 'Intercity AC Bus',
        serviceNumber: 'DEMO-301',
      ),
    ];
  }
}

// -- helpers ----------------------------------------------------------------

String? _asText(Object? value) => value is String ? value : null;

String? _clean(String? value) {
  final t = value?.trim();
  if (t == null || t.isEmpty) return null;
  final lower = t.toLowerCase();
  if (lower == 'null' || lower == 'none' || lower == 'unknown') return null;
  return t;
}

final RegExp _nonWord = RegExp(r'[^\p{L}\p{N}]', unicode: true);

String _normalise(String value) => value.toLowerCase().replaceAll(_nonWord, '');

const Set<String> _genericWords = {
  'station',
  'junction',
  'jn',
  'central',
  'cantt',
  'cantonment',
  'terminus',
  'terminal',
  'airport',
  'international',
  'intl',
  'domestic',
  'bus',
  'stand',
  'stop',
  'railway',
  'rly',
  'depot',
};

List<String> _coreTokens(String value) {
  final tokens = value
      .toLowerCase()
      .split(_nonWord)
      .where((t) => t.isNotEmpty)
      .toList();
  final core = tokens.where((t) => !_genericWords.contains(t)).toList();
  return core.isEmpty ? tokens : core;
}
