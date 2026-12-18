import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';
import '../calendar/triply_calendar_screen.dart';

class TriplyHomeScreen extends StatefulWidget {
  const TriplyHomeScreen({
    this.name,
    this.trips = const [],
    this.isLoading = false,
    this.loadError,
    super.key,
  });

  final String? name;
  final List<Map<String, dynamic>> trips;
  final bool isLoading;
  final String? loadError;

  @override
  State<TriplyHomeScreen> createState() => _TriplyHomeScreenState();
}

class _TriplyHomeScreenState extends State<TriplyHomeScreen> {
  DateTime now = DateTime.now();
  Timer? _clock;
  final PageController _controller = PageController(viewportFraction: 0.92);
  int _page = 0;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _controller.dispose();
    super.dispose();
  }

  bool get isDemo =>
      widget.trips.isEmpty && widget.loadError == null && !widget.isLoading;

  List<_Journey> get journeys {
    final trips = widget.trips.map(_Trip.fromMap).toList()
      ..sort((a, b) => a.departure.compareTo(b.departure));

    if (trips.isEmpty && isDemo) {
      final date = DateTime(now.year, now.month, now.day + 2);
      return [
        _Journey([
          _Trip(
            from: 'KPD',
            to: 'MAS',
            departure: DateTime(date.year, date.month, date.day, 6),
            transport: 'train',
            status: 'upcoming',
            carrier: 'Indian Railways',
            serviceNumber: '20607',
          ),
          _Trip(
            from: 'MAS',
            to: 'BOM',
            departure: DateTime(date.year, date.month, date.day, 11),
            transport: 'flight',
            status: 'upcoming',
            carrier: 'IndiGo',
            serviceNumber: '6E 512',
          ),
          _Trip(
            from: 'BOM',
            to: 'PUNE',
            departure: DateTime(date.year, date.month, date.day, 15, 30),
            transport: 'bus',
            status: 'upcoming',
            carrier: 'Intercity AC Bus',
          ),
        ]),
      ];
    }

    final result = <_Journey>[];
    for (final trip in trips) {
      if (result.isEmpty) {
        result.add(_Journey([trip]));
        continue;
      }

      final previous = result.last.legs.last;
      final gap = trip.departure.difference(previous.departure);
      final connects =
          _locationsConnect(previous.to, trip.from) &&
          !gap.isNegative &&
          gap <= const Duration(hours: 8);

      if (connects) {
        result.last.legs.add(trip);
      } else {
        result.add(_Journey([trip]));
      }
    }
    return result;
  }

  bool _locationsConnect(String destination, String origin) {
    final to = _normalise(destination);
    final from = _normalise(origin);

    if (to == from) return true;

    const chennaiLocations = {
      'mgr chennai central',
      'chennai central',
      'mas',
      'chennai airport',
      'chennai international airport',
      'maa',
    };

    return chennaiLocations.contains(to) && chennaiLocations.contains(from);
  }

  String _normalise(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  _Journey? get priorityJourney {
    final all = journeys;
    for (final journey in all) {
      if (journey.legs.any((leg) => leg.status == 'ongoing')) {
        return journey;
      }
    }
    for (final journey in all) {
      if (journey.legs.any(
        (leg) => leg.status == 'upcoming' && leg.departure.isAfter(now),
      )) {
        return journey;
      }
    }
    return null;
  }

  int get activeIndex {
    final journey = priorityJourney;
    if (journey == null) return 0;

    final ongoing = journey.legs.indexWhere((leg) => leg.status == 'ongoing');
    if (ongoing >= 0) return ongoing;

    return journey.legs
        .indexWhere(
          (leg) => leg.status == 'upcoming' && leg.departure.isAfter(now),
        )
        .clamp(0, journey.legs.length - 1);
  }

  _Trip? get countdownTrip {
    final journey = priorityJourney;
    if (journey == null) return null;

    final ongoing = journey.legs.indexWhere((leg) => leg.status == 'ongoing');
    if (ongoing >= 0) {
      for (var i = ongoing + 1; i < journey.legs.length; i++) {
        final leg = journey.legs[i];
        if (leg.status == 'upcoming' && leg.departure.isAfter(now)) {
          return leg;
        }
      }
      return null;
    }

    for (final leg in journey.legs) {
      if (leg.status == 'upcoming' && leg.departure.isAfter(now)) {
        return leg;
      }
    }
    return null;
  }

  IconData _icon(String transport) {
    switch (transport.toLowerCase()) {
      case 'flight':
        return Icons.flight_rounded;
      case 'train':
        return Icons.train_rounded;
      case 'bus':
        return Icons.directions_bus_rounded;
      default:
        return Icons.directions_rounded;
    }
  }

  String _greeting() {
    final hour = now.hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final parts = widget.name?.trim().split(RegExp(r'\s+')) ?? [];
    final lastName = parts.isEmpty ? '' : parts.last;
    final journey = priorityJourney;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Text(
          '${_greeting()}, ${lastName.isEmpty ? 'Traveller' : lastName}',
          style: TriplyType.headline,
        ),
        const SizedBox(height: 24),
        if (widget.isLoading)
          const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (widget.loadError != null)
          _errorState()
        else if (journey != null)
          _carousel(journey)
        else
          _emptyState(),
        const SizedBox(height: 20),
        _quickAccessGrid(context),
        if (journey != null && isDemo) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _pill(
              'DEMO MODE · SAMPLE JOURNEY',
              const Color(0xFF355B78),
              const Color(0xFFE8F1F7),
            ),
          ),
        ],
      ],
    );
  }

  Widget _quickAccessGrid(BuildContext context) {
    Widget emptyTile() => Container(
      height: 108,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TriplyColors.divider),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Quick access', style: TriplyType.title),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TriplyCalendarScreen(trips: widget.trips),
                    ),
                  ),
                  child: Container(
                    height: 108,
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: TriplyColors.divider),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.calendar_month_rounded,
                          size: 25,
                          color: TriplyColors.skyDeep,
                        ),
                        const SizedBox(height: 9),
                        const Text('Travel Calendar', style: TriplyType.bodySm),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: emptyTile()),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: emptyTile()),
            const SizedBox(width: 12),
            Expanded(child: emptyTile()),
          ],
        ),
      ],
    );
  }

  Widget _carousel(_Journey journey) {
    return Column(
      children: [
        SizedBox(
          height: 470,
          child: PageView(
            controller: _controller,
            onPageChanged: (index) => setState(() => _page = index),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _countdownCard(journey),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Your journey',
                              style: TriplyType.title,
                            ),
                          ),
                          _pill(
                            journey.legs.any((leg) => leg.status == 'ongoing')
                                ? 'IN PROGRESS'
                                : 'UPCOMING',
                            const Color(0xFF966515),
                            const Color(0xFFFFF1D5),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _journeyCard(journey),
                      const SizedBox(height: 14),
                      _progressCard(journey),
                      const SizedBox(height: 10),
                      Text(
                        'Journey grouping is estimated from matching locations and departure times.',
                        textAlign: TextAlign.center,
                        style: TriplyType.caption.copyWith(
                          color: TriplyColors.inkFaint,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 11),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(2, (index) {
            final selected = _page == index;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: selected ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: selected
                    ? TriplyColors.skyDeep
                    : TriplyColors.skyDisabled,
                borderRadius: BorderRadius.circular(20),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _countdownCard(_Journey journey) {
    final target = countdownTrip;
    final ongoing = journey.legs.any((leg) => leg.status == 'ongoing');

    final remaining = target?.departure.difference(now);
    final values = remaining == null
        ? <int>[0, 0, 0, 0]
        : [
            remaining.inDays,
            remaining.inHours % 24,
            remaining.inMinutes % 60,
            remaining.inSeconds % 60,
          ];
    const labels = ['DAYS', 'HOURS', 'MINS', 'SECS'];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: TriplyColors.navy,
        borderRadius: BorderRadius.circular(24),
        boxShadow: TriplyShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'YOUR NEXT DEPARTURE',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ),
              const Icon(
                Icons.schedule_rounded,
                color: Colors.white70,
                size: 19,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            target == null
                ? ongoing
                      ? 'Journey in progress'
                      : 'No upcoming departure'
                : 'Next leg begins in',
            style: TriplyType.title.copyWith(color: Colors.white),
          ),
          if (target != null) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                for (var i = 0; i < values.length; i++)
                  Expanded(
                    child: Container(
                      margin: EdgeInsets.only(
                        right: i == values.length - 1 ? 0 : 7,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Column(
                        children: [
                          Text(
                            values[i].toString().padLeft(2, '0'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            labels[i],
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              ongoing
                  ? 'No later connecting leg is saved yet.'
                  : 'Add a future trip to see its countdown here.',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
          const Spacer(),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: 12),
          if (target != null)
            Row(
              children: [
                Icon(_icon(target.transport), color: Colors.white, size: 19),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '${target.from} → ${target.to}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                Text(
                  _dateTime(target.departure),
                  style: TriplyType.caption.copyWith(color: Colors.white70),
                ),
              ],
            )
          else
            Text(
              journey.legs.last.to,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Widget _errorState() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 38),
          const SizedBox(height: 12),
          const Text('Could not load your trips', style: TriplyType.title),
          const SizedBox(height: 7),
          Text(
            widget.loadError!,
            textAlign: TextAlign.center,
            style: TriplyType.bodySm,
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Column(
        children: [
          Icon(Icons.luggage_outlined, size: 42, color: TriplyColors.skyDeep),
          const SizedBox(height: 14),
          const Text(
            'Your next adventure starts here',
            style: TriplyType.title,
          ),
          const SizedBox(height: 7),
          Text(
            widget.trips.isEmpty
                ? 'You have no saved trips yet. Scan a ticket to start tracking your journey.'
                : 'There are no upcoming trips. Your completed journeys will be available in My Trips.',
            textAlign: TextAlign.center,
            style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
          ),
        ],
      ),
    );
  }

  Widget _journeyCard(_Journey journey) {
    final current = journey.legs[activeIndex];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: TriplyColors.divider),
        boxShadow: TriplyShadows.card,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        current.status == 'ongoing'
                            ? 'CURRENTLY TRAVELLING'
                            : 'YOUR NEXT ${current.transport.toUpperCase()}',
                        style: TriplyType.caption,
                      ),
                    ),
                    _pill(
                      current.status == 'ongoing' ? 'Ongoing' : 'Upcoming',
                      const Color(0xFF966515),
                      const Color(0xFFFFF1D5),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: _location(current.from, false)),
                    Icon(
                      _icon(current.transport),
                      size: 27,
                      color: TriplyColors.skyDeep,
                    ),
                    Expanded(child: _location(current.to, true)),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  [
                    current.transport,
                    if (current.carrier?.isNotEmpty == true) current.carrier!,
                    if (current.serviceNumber?.isNotEmpty == true)
                      current.serviceNumber!,
                  ].join(' · '),
                  style: TriplyType.bodySm.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Departs ${_dateTime(current.departure)}',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: TriplyColors.divider),
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _expanded ? 'Hide itinerary' : 'View complete itinerary',
                      style: TriplyType.bodySm.copyWith(
                        color: TriplyColors.skyDeep,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${journey.legs.length} legs',
                    style: TriplyType.caption,
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                    child: Column(
                      children: [
                        for (var i = 0; i < journey.legs.length; i++)
                          _legRow(journey.legs[i]),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _progressCard(_Journey journey) {
    final done = journey.legs.where((leg) => leg.status == 'completed').length;
    final total = journey.legs.length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Journey progress', style: TriplyType.title),
              ),
              Text('$done/$total legs completed', style: TriplyType.caption),
            ],
          ),
          const SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 8,
              backgroundColor: TriplyColors.skyDisabled,
              valueColor: const AlwaysStoppedAnimation(Color(0xFF48A477)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legRow(_Trip leg) {
    final done = leg.status == 'completed';
    final active = leg.status == 'ongoing';
    final color = done
        ? const Color(0xFF287A54)
        : active
        ? const Color(0xFF966515)
        : TriplyColors.inkMuted;
    final fill = done
        ? const Color(0xFFE3F4EA)
        : active
        ? const Color(0xFFFFF1D5)
        : const Color(0xFFF0F4F7);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
            child: Icon(
              done
                  ? Icons.check_rounded
                  : active
                  ? Icons.arrow_forward_rounded
                  : Icons.circle_outlined,
              color: color,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${leg.from} → ${leg.to}',
                  style: TriplyType.bodySm.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${leg.transport} · ${_dateTime(leg.departure)}',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          _pill(
            done
                ? 'Completed'
                : active
                ? 'Ongoing'
                : 'Upcoming',
            color,
            fill,
          ),
        ],
      ),
    );
  }

  Widget _location(String value, bool end) {
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TriplyType.display.copyWith(
            fontSize: 27,
            color: TriplyColors.navy,
          ),
        ),
      ],
    );
  }

  String _dateTime(DateTime value) {
    const months = [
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
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '${value.day} ${months[value.month - 1]} · $hour:$minute';
  }

  Widget _pill(String label, Color foreground, Color background) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TriplyType.caption.copyWith(
          color: foreground,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Journey {
  _Journey(this.legs);
  final List<_Trip> legs;
}

class _Trip {
  _Trip({
    required this.from,
    required this.to,
    required this.departure,
    required this.transport,
    required this.status,
    this.carrier,
    this.serviceNumber,
  });

  final String from;
  final String to;
  final DateTime departure;
  final String transport;
  final String status;
  final String? carrier;
  final String? serviceNumber;

  factory _Trip.fromMap(Map<String, dynamic> data) {
    return _Trip(
      from: (data['from_code']?.toString().trim().isNotEmpty == true)
          ? data['from_code'].toString()
          : data['from']?.toString() ?? 'Unknown',
      to: (data['to_code']?.toString().trim().isNotEmpty == true)
          ? data['to_code'].toString()
          : data['to']?.toString() ?? 'Unknown',
      departure: data['departure'] as DateTime,
      transport: data['transport']?.toString() ?? 'other',
      status: data['status']?.toString() ?? 'upcoming',
      carrier: data['carrier']?.toString(),
      serviceNumber: data['service_number']?.toString(),
    );
  }
}
