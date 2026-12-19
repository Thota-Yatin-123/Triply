import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';
import 'journey_carousel.dart';
import 'journey_planner.dart';

class TriplyHomeScreen extends StatefulWidget {
  const TriplyHomeScreen({
    this.name,
    this.trips = const [],
    this.isLoading = false,
    this.loadError,
    this.demoMode = true,
    this.onOpenCalendar,
    super.key,
  });

  final String? name;
  final List<Map<String, dynamic>> trips;
  final bool isLoading;
  final String? loadError;

  /// When there are no saved trips, show a clearly labelled sample journey
  /// instead of the empty state.
  final bool demoMode;
  final VoidCallback? onOpenCalendar;

  @override
  State<TriplyHomeScreen> createState() => _TriplyHomeScreenState();
}

class _TriplyHomeScreenState extends State<TriplyHomeScreen>
    with WidgetsBindingObserver {
  /// Grouping runs only when the trips change, not on every tick.
  List<Journey> _journeys = const [];
  List<bool> _journeyDemoFlags = const [];
  List<JourneySelection> _selections = const [];
  List<bool> _selectionDemoFlags = const [];
  int _activeSelectionIndex = 0;
  DateTime _now = DateTime.now();

  /// One timer, aimed at the next moment anything on screen can change: the
  /// next scheduled departure or the next hour (for the greeting). The
  /// per-second digits are handled inside the countdown tiles.
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rebuildPlan();
    _scheduleRefresh();
  }

  @override
  void didUpdateWidget(TriplyHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.trips, widget.trips) ||
        oldWidget.isLoading != widget.isLoading ||
        oldWidget.loadError != widget.loadError ||
        oldWidget.demoMode != widget.demoMode) {
      _rebuildPlan();
      _scheduleRefresh();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _rebuildPlan() {
    _now = DateTime.now();

    final realLegs = widget.trips
        .map(JourneyLeg.tryFromMap)
        .whereType<JourneyLeg>();
    final realJourneys = JourneyPlanner.group(realLegs);

    final showDemo =
        widget.demoMode && widget.loadError == null && !widget.isLoading;
    final demoJourneys = showDemo
        ? JourneyPlanner.group(JourneyPlanner.demoLegs(_now))
        : <Journey>[];

    _journeys = [...realJourneys, ...demoJourneys];
    _journeyDemoFlags = [
      ...List<bool>.filled(realJourneys.length, false),
      ...List<bool>.filled(demoJourneys.length, true),
    ];

    _activeSelectionIndex = 0;
    _refreshSelections();
  }

  void _refreshSelections() {
    final selections = <JourneySelection>[];
    final demoFlags = <bool>[];

    for (var i = 0; i < _journeys.length; i++) {
      final selection = JourneyPlanner.select([_journeys[i]], _now);
      if (selection != null) {
        selections.add(selection);
        demoFlags.add(_journeyDemoFlags[i]);
      }
    }

    _selections = selections;
    _selectionDemoFlags = demoFlags;

    if (_activeSelectionIndex >= _selections.length) {
      _activeSelectionIndex = _selections.isEmpty ? 0 : _selections.length - 1;
    }
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _now = DateTime.now();
      _refreshSelections();
    });
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, now.hour + 1);
    final departure = JourneyPlanner.nextBoundary(_journeys, now);
    if (departure != null) {
      // A beat after the departure so the leg is definitely in the past.
      final after = departure.add(const Duration(milliseconds: 300));
      if (after.isBefore(target)) target = after;
    }
    var delay = target.difference(now);
    if (delay < const Duration(milliseconds: 300)) {
      delay = const Duration(milliseconds: 300);
    }
    _refreshTimer = Timer(delay, _refresh);
  }

  String _greeting() {
    final hour = _now.hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final parts = widget.name?.trim().split(RegExp(r'\s+')) ?? [];
    final lastName = parts.isEmpty ? '' : parts.last;
    final hasSelections = _selections.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        Text(
          '${_greeting()}, ${lastName.isEmpty ? 'Traveller' : lastName}',
          style: TriplyType.headline,
        ),
        const SizedBox(height: 14),
        if (widget.isLoading)
          _loadingState()
        else if (widget.loadError != null)
          _errorState(widget.loadError!)
        else if (hasSelections)
          JourneyCarousel(
            selection: _selections[_activeSelectionIndex],
            selections: _selections,
            journeyDemoFlags: _selectionDemoFlags,
            now: _now,
            isDemo: _selectionDemoFlags[_activeSelectionIndex],
          )
        else
          _emptyState(),
        const SizedBox(height: 22),
        _quickActions(),
      ],
    );
  }

  Widget _quickActions() {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.65,
      children: [
        _quickActionTile(
          icon: Icons.calendar_month_rounded,
          label: 'Calendar',
          onTap: widget.onOpenCalendar,
        ),
        _quickActionTile(),
        _quickActionTile(),
        _quickActionTile(),
      ],
    );
  }

  Widget _quickActionTile({
    IconData? icon,
    String? label,
    VoidCallback? onTap,
  }) {
    return Material(
      color: TriplyColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: TriplyColors.divider),
          ),
          padding: const EdgeInsets.all(16),
          child: label == null
              ? const SizedBox.expand()
              : Row(
                  children: [
                    Icon(icon, color: TriplyColors.skyDeep, size: 25),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: TriplyType.title.copyWith(fontSize: 15),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: TriplyColors.inkMuted,
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  BoxDecoration get _cardDecoration => BoxDecoration(
    color: TriplyColors.surface,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: TriplyColors.divider),
  );

  Widget _loadingState() {
    return Container(
      height: 176,
      decoration: _cardDecoration,
      child: const Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: TriplyColors.skyDeep,
          ),
        ),
      ),
    );
  }

  Widget _errorState(String message) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: TriplyNoticePalette.error.iconBackground,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.cloud_off_rounded,
              color: TriplyNoticePalette.error.icon,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Could not load your trips',
                  style: TriplyType.title.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: TriplyType.bodySm.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    final noTrips = widget.trips.isEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: TriplyColors.skyTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.luggage_outlined,
              color: TriplyColors.skyDeep,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your next adventure starts here',
                  style: TriplyType.title.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(
                  noTrips
                      ? 'No saved trips yet. Scan a ticket to add your first journey.'
                      : 'No upcoming trips. Past journeys stay in My Trips.',
                  style: TriplyType.bodySm.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
