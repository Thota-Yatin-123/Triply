import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';
import 'group_widgets.dart';
import 'group_service.dart';

class GroupCalendarView extends StatefulWidget {
  const GroupCalendarView({
    required this.trips,
    required this.loading,
    super.key,
  });

  final List<Map<String, dynamic>> trips;
  final bool loading;

  @override
  State<GroupCalendarView> createState() => _GroupCalendarViewState();
}

class _GroupCalendarViewState extends State<GroupCalendarView> {
  static const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  late DateTime month;
  late DateTime selected;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    month = DateTime(now.year, now.month);
    selected = DateTime(now.year, now.month, now.day);
  }

  DateTime? _departure(Map<String, dynamic> trip) {
    final value = trip['departure'];
    if (value is DateTime) return value.toLocal();
    return DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<Map<String, dynamic>> _tripsOn(DateTime date) {
    return widget.trips.where((trip) {
      final departure = _departure(trip);
      return departure != null && _sameDay(departure, date);
    }).toList()..sort((a, b) => _departure(a)!.compareTo(_departure(b)!));
  }

  String _time(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    return '$hour:${date.minute.toString().padLeft(2, '0')} '
        '${date.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final selectedTrips = _tripsOn(selected);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupSectionHeader(title: 'Group calendar'),
        GroupSurface(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${months[month.month - 1]} ${month.year}',
                      style: TriplyType.title,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: () => setState(() {
                      month = DateTime(month.year, month.month - 1);
                      selected = DateTime(month.year, month.month, 1);
                    }),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: () => setState(() {
                      month = DateTime(month.year, month.month + 1);
                      selected = DateTime(month.year, month.month, 1);
                    }),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final day in weekdays)
                    Expanded(
                      child: Center(
                        child: Text(
                          day,
                          style: TriplyType.caption.copyWith(
                            color: TriplyColors.inkMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 42,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 5,
                  crossAxisSpacing: 3,
                  childAspectRatio: 0.9,
                ),
                itemBuilder: (context, index) {
                  final day = index - offset + 1;
                  if (day < 1 || day > count) {
                    return const SizedBox.shrink();
                  }

                  final date = DateTime(month.year, month.month, day);
                  final hasTrips = _tripsOn(date).isNotEmpty;
                  final isSelected = _sameDay(date, selected);
                  final now = DateTime.now();
                  final isToday = _sameDay(date, now);

                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => selected = date),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? TriplyColors.skyTint
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: isToday && !isSelected
                            ? Border.all(color: TriplyColors.skyDeep)
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$day',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected || isToday
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: TriplyColors.navy,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (hasTrips)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 16,
                                  minHeight: 16,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: TriplyColors.skyDeep,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${_tripsOn(date).length}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                          else
                            const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text(
          '${selected.day} ${months[selected.month - 1]}',
          style: TriplyType.title,
        ),
        const SizedBox(height: 12),
        if (widget.loading)
          const Center(child: GroupInlineSpinner())
        else if (selectedTrips.isEmpty)
          GroupSurface(
            padding: const EdgeInsets.all(20),
            child: Text(
              'No shared trips on this date.',
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
          )
        else
          for (final trip in selectedTrips)
            _GroupCalendarTripTile(trip: trip, time: _time(_departure(trip)!)),
      ],
    );
  }
}

class _GroupCalendarTripTile extends StatelessWidget {
  const _GroupCalendarTripTile({required this.trip, required this.time});

  final Map<String, dynamic> trip;
  final String time;

  @override
  Widget build(BuildContext context) {
    final name = (trip['shared_by_name'] ?? 'Group member').toString();
    final avatar = trip['shared_by_avatar_url']?.toString();
    final origin = (trip['origin'] ?? 'Origin').toString();
    final destination = (trip['destination'] ?? 'Destination').toString();
    final originCode = (trip['from_code'] ?? '').toString();
    final destinationCode = (trip['to_code'] ?? '').toString();
    final transport = (trip['transport'] ?? 'Other').toString();
    final type = transport.toLowerCase();
    final carrier = (trip['carrier'] ?? '').toString();
    final service = (trip['service_number'] ?? '').toString();

    final departure = DateTime.tryParse(trip['departure']?.toString() ?? '')
        ?.toLocal();

    final IconData transportIcon;
    final String transportLabel;

    if (type.contains('flight') || type.contains('air')) {
      transportIcon = Icons.flight_rounded;
      transportLabel = 'FLIGHT';
    } else if (type.contains('train') || type.contains('rail')) {
      transportIcon = Icons.train_rounded;
      transportLabel = 'TRAIN';
    } else if (type.contains('bus')) {
      transportIcon = Icons.directions_bus_rounded;
      transportLabel = 'BUS';
    } else if (type.contains('car') || type.contains('road')) {
      transportIcon = Icons.directions_car_rounded;
      transportLabel = 'ROAD TRIP';
    } else {
      transportIcon = Icons.travel_explore_rounded;
      transportLabel = transport.toUpperCase();
    }

    const monthNames = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    final dateLabel = departure == null
        ? ''
        : '${departure.weekday == 1
                  ? 'Mon'
                  : departure.weekday == 2
                  ? 'Tue'
                  : departure.weekday == 3
                  ? 'Wed'
                  : departure.weekday == 4
                  ? 'Thu'
                  : departure.weekday == 5
                  ? 'Fri'
                  : departure.weekday == 6
                  ? 'Sat'
                  : 'Sun'}, '
              '${departure.day} ${monthNames[departure.month - 1]} ${departure.year}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GroupSurface(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: TriplyColors.skyTint,
                  foregroundImage: avatar != null && avatar.isNotEmpty
                      ? NetworkImage(avatar)
                      : null,
                  child: avatar == null || avatar.isEmpty
                      ? Text(
                          name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: const TextStyle(
                            color: TriplyColors.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    style: TriplyType.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: TriplyColors.navy,
                    ),
                  ),
                ),
                Text(
                  time,
                  style: TriplyType.title.copyWith(color: TriplyColors.navy),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(transportIcon, size: 17, color: TriplyColors.skyDeep),
                const SizedBox(width: 7),
                Text(
                  transportLabel,
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.skyDeep,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const Spacer(),
                if (dateLabel.isNotEmpty)
                  Text(
                    dateLabel,
                    style: TriplyType.caption.copyWith(
                      color: TriplyColors.inkMuted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (originCode.isNotEmpty)
                        Text(
                          originCode.toUpperCase(),
                          style: TriplyType.title.copyWith(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      Text(
                        origin,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TriplyType.bodySm.copyWith(
                          color: TriplyColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    color: TriplyColors.skyDeep,
                    size: 22,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (destinationCode.isNotEmpty)
                        Text(
                          destinationCode.toUpperCase(),
                          style: TriplyType.title.copyWith(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      Text(
                        destination,
                        maxLines: 2,
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: TriplyType.bodySm.copyWith(
                          color: TriplyColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (carrier.isNotEmpty || service.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 11),
              Row(
                children: [
                  Icon(
                    Icons.confirmation_number_outlined,
                    size: 16,
                    color: TriplyColors.inkMuted,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      [
                        if (carrier.isNotEmpty) carrier,
                        if (service.isNotEmpty) service,
                      ].join(' · '),
                      style: TriplyType.bodySm.copyWith(
                        color: TriplyColors.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class GroupTripsView extends StatelessWidget {
  const GroupTripsView({
    required this.groupId,
    required this.sharedTrips,
    required this.loading,
    this.onChanged,
    super.key,
  });

  final String groupId;
  final List<Map<String, dynamic>> sharedTrips;
  final bool loading;
  final Future<void> Function()? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupSectionHeader(title: 'Shared trips'),
        if (loading)
          const Center(child: GroupInlineSpinner())
        else if (sharedTrips.isEmpty)
          GroupSurface(
            padding: const EdgeInsets.all(20),
            child: Text(
              'No trips have been shared with this group yet.',
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
          )
        else
          for (final trip in sharedTrips)
            _SharedTripTile(trip: trip, showMember: true),
        const SizedBox(height: 24),
        GroupSectionHeader(
          title: 'Manage shared trips',
          subtitle: 'Choose which of your trips this group can see.',
        ),
        GroupTripSharingManager(groupId: groupId, onChanged: onChanged),
      ],
    );
  }
}

class _SharedTripTile extends StatelessWidget {
  const _SharedTripTile({required this.trip, this.showMember = false});

  final Map<String, dynamic> trip;
  final bool showMember;

  @override
  Widget build(BuildContext context) {
    final departure = DateTime.tryParse(trip['departure']?.toString() ?? '')
        ?.toLocal();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GroupSurface(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.flight_takeoff_rounded,
                  color: TriplyColors.navy,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${trip['origin'] ?? ''} → ${trip['destination'] ?? ''}',
                    style: TriplyType.title,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              [
                    if (departure != null)
                      '${departure.day}/${departure.month}/${departure.year}',
                    trip['transport']?.toString() ?? '',
                    if ((trip['carrier'] ?? '').toString().isNotEmpty)
                      trip['carrier'].toString(),
                    if ((trip['service_number'] ?? '').toString().isNotEmpty)
                      trip['service_number'].toString(),
                  ]
                  .whereType<String>()
                  .where((value) => value.isNotEmpty)
                  .join(' · '),
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
            if (showMember) ...[
              const SizedBox(height: 8),
              Text(
                'Shared by ${trip['shared_by_name'] ?? 'Triply member'}',
                style: TriplyType.caption.copyWith(
                  color: TriplyColors.inkMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class GroupTripSharingManager extends StatefulWidget {
  const GroupTripSharingManager({
    super.key,
    required this.groupId,
    this.onChanged,
  });

  final String groupId;
  final Future<void> Function()? onChanged;

  @override
  State<GroupTripSharingManager> createState() =>
      _GroupTripSharingManagerState();
}

class _GroupTripSharingManagerState extends State<GroupTripSharingManager> {
  final GroupService _service = GroupService();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _trips = [];
  final Set<String> _selected = {};
  String _status = 'all';
  String _query = '';
  String? _busyId;
  int _offset = 0;
  bool _loading = true;
  bool _bulkBusy = false;
  bool _hasNext = false;
  String? _error;

  static const int _pageSize = 25;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading && !reset) return;

    if (reset) {
      _offset = 0;
      _selected.clear();
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final rows = await _service.getMyGroupTripSharingTrips(
        groupId: widget.groupId,
        query: _query,
        status: _status,
        limit: _pageSize,
        offset: _offset,
      );

      if (!mounted) return;
      setState(() {
        _trips = rows;
        _hasNext = rows.length == _pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _setSharing(String tripId, bool shared) async {
    if (_busyId != null || _bulkBusy) return;

    setState(() => _busyId = tripId);
    try {
      await _service.setTripSharing(widget.groupId, tripId, shared);
      if (!mounted) return;
      _selected.remove(tripId);
      await _load();
      await widget.onChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shared
                ? 'Trip shared with this group'
                : 'Trip hidden from this group',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update trip sharing: $e')),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _bulkSharing(bool shared) async {
    if (_selected.isEmpty || _bulkBusy || _busyId != null) return;

    final ids = _selected.toList();
    setState(() => _bulkBusy = true);

    try {
      for (final id in ids) {
        await _service.setTripSharing(widget.groupId, id, shared);
      }
      if (!mounted) return;
      _selected.clear();
      await _load();
      await widget.onChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${ids.length} trips ${shared ? 'shared' : 'hidden'}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Some trips could not be updated: $e')),
      );
      await _load();
    } finally {
      if (mounted) setState(() => _bulkBusy = false);
    }
  }

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Date unavailable';
    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _selected.length;

    return GroupSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Manage shared trips',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Choose which of your trips this group can see. Hidden trips stay hidden even when automatic sharing is on.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (value) {
              _query = value.trim();
              _load(reset: true);
            },
            decoration: InputDecoration(
              hintText: 'Search destination or carrier',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Search',
                icon: const Icon(Icons.arrow_forward),
                onPressed: () {
                  _query = _searchController.text.trim();
                  _load(reset: true);
                },
              ),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final item in [
                ('all', 'All'),
                ('shared', 'Shared'),
                ('hidden', 'Hidden'),
              ])
                ChoiceChip(
                  label: Text(item.$2),
                  selected: _status == item.$1,
                  onSelected: _loading || _bulkBusy
                      ? null
                      : (_) {
                          setState(() => _status = item.$1);
                          _load(reset: true);
                        },
                ),
            ],
          ),
          if (selectedCount > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '$selectedCount selected',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const Spacer(),
                TextButton(
                  onPressed: _bulkBusy || _busyId != null
                      ? null
                      : () => _bulkSharing(false),
                  child: const Text('Hide'),
                ),
                TextButton(
                  onPressed: _bulkBusy || _busyId != null
                      ? null
                      : () => _bulkSharing(true),
                  child: const Text('Share'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Could not load your trips.\n$_error'),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ],
            )
          else if (_trips.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No trips found.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            )
          else
            ..._trips.map((trip) {
              final id = trip['id']?.toString() ?? '';
              final shared = trip['is_shared'] == true;
              final selected = _selected.contains(id);
              final route =
                  '${trip['origin'] ?? 'Unknown'} → ${trip['destination'] ?? 'Unknown'}';

              return Column(
                children: [
                  ListTile(
                    tileColor: Colors.transparent,
                    contentPadding: EdgeInsets.zero,
                    leading: Checkbox(
                      value: selected,
                      onChanged: _bulkBusy || _busyId != null
                          ? null
                          : (value) {
                              setState(() {
                                if (value == true) {
                                  _selected.add(id);
                                } else {
                                  _selected.remove(id);
                                }
                              });
                            },
                    ),
                    title: Text(route),
                    subtitle: Text(
                      [
                        _dateLabel(trip['departure']),
                        if ((trip['carrier'] ?? '').toString().isNotEmpty)
                          trip['carrier'].toString(),
                        if ((trip['service_number'] ?? '')
                            .toString()
                            .isNotEmpty)
                          trip['service_number'].toString(),
                        shared ? 'Shared with group' : 'Hidden from group',
                      ].join(' · '),
                    ),
                    trailing: Switch.adaptive(
                      value: shared,
                      onChanged: _bulkBusy || _busyId != null
                          ? null
                          : (value) => _setSharing(id, value),
                    ),
                  ),
                  const Divider(height: 1),
                ],
              );
            }),
          if (!_loading && _trips.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton.icon(
                  onPressed: _offset == 0 || _loading || _bulkBusy
                      ? null
                      : () {
                          setState(
                            () => _offset = (_offset - _pageSize).clamp(
                              0,
                              1 << 30,
                            ),
                          );
                          _load();
                        },
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Previous'),
                ),
                const Spacer(),
                Text('Page ${(_offset ~/ _pageSize) + 1}'),
                const Spacer(),
                TextButton.icon(
                  onPressed: !_hasNext || _loading || _bulkBusy
                      ? null
                      : () {
                          setState(() => _offset += _pageSize);
                          _load();
                        },
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('Next'),
                  iconAlignment: IconAlignment.end,
                ),
              ],
            ),
          ],
          if (_bulkBusy) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}
