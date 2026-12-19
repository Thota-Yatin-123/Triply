import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';
import 'journey_format.dart';
import 'journey_planner.dart';

/// Collapsed height of both cards at normal text size. Both pages share it so
/// the swipe never changes the carousel's height.
const double _kCardHeight = 176;

/// Chrome (header, progress bar, footer, padding) around the leg list in the
/// expanded itinerary, and the height of one leg row. Both at normal text size.
const double _kLegRowHeight = 56;

const double _kCardRadius = 24;

/// The Home journey carousel: a countdown card and a journey overview card.
///
/// It owns only presentation state (page, expanded). Which journey and leg to
/// show comes from [selection], computed by [JourneyPlanner].
class JourneyCarousel extends StatefulWidget {
  const JourneyCarousel({
    required this.selection,
    required this.now,
    this.selections = const [],
    this.journeyDemoFlags = const [],
    this.isDemo = false,
    super.key,
  });

  final JourneySelection selection;
  final List<JourneySelection> selections;
  final List<bool> journeyDemoFlags;

  /// Used for relative day labels ("Today", "Tomorrow"). The per-second
  /// countdown does not depend on it.
  final DateTime now;

  final bool isDemo;

  @override
  State<JourneyCarousel> createState() => _JourneyCarouselState();
}

class _JourneyCarouselState extends State<JourneyCarousel> {
  final PageController _controller = PageController(viewportFraction: 0.92);
  int _page = 0;
  bool _expanded = false;
  int _journeyIndex = 0;

  @override
  void didUpdateWidget(JourneyCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.selection.journey, widget.selection.journey)) {
      _expanded = false;
      _journeyIndex = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goToPage(int page) {
    _controller.animateToPage(
      page,
      duration: TriplyMotion.of(context),
      curve: TriplyMotion.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.2,
      child: Builder(builder: _buildBody),
    );
  }

  Widget _buildBody(BuildContext context) {
    final allSelections = widget.selections.isEmpty
        ? [widget.selection]
        : widget.selections;
    final index = _journeyIndex.clamp(0, allSelections.length - 1);
    final selection = allSelections[index];
    final demoFlags = widget.journeyDemoFlags;
    final currentIsDemo = index < demoFlags.length
        ? demoFlags[index]
        : widget.isDemo;
    final nextIndex = (index + 1) % allSelections.length;
    final nextIsDemo = nextIndex < demoFlags.length
        ? demoFlags[nextIndex]
        : false;
    final switchLabel = nextIsDemo ? 'Demo journey' : 'Your trip';

    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.2);
    final heightScale = 1 + (scale - 1) * 0.75;
    final collapsed = _kCardHeight * heightScale;
    final rowHeight = _kLegRowHeight * heightScale;
    final showExpanded =
        _expanded && _page == 1 && selection.journey.isMultiLeg;

    return Column(
      children: [
        AnimatedContainer(
          duration: TriplyMotion.of(context, TriplyMotion.quick),
          curve: TriplyMotion.curve,
          height: collapsed,
          child: PageView(
            controller: _controller,
            padEnds: false,
            onPageChanged: (index) => setState(() {
              _page = index;
              if (index != 1) _expanded = false;
            }),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    height: collapsed,
                    child: _CountdownCard(
                      selection: selection,
                      now: widget.now,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _OverviewCard(
                  selection: selection,
                  now: widget.now,
                  expanded: showExpanded,
                  rowHeight: rowHeight,
                  showSwitch: allSelections.length > 1,
                  switchLabel: switchLabel,
                  onToggle: () => setState(() => _expanded = !_expanded),
                  onSwitchJourney: () => setState(() {
                    _journeyIndex = nextIndex;
                    _expanded = false;
                  }),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _IndicatorRow(page: _page, isDemo: currentIsDemo, onSelect: _goToPage),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Indicator + swipe affordance
// ---------------------------------------------------------------------------

class _IndicatorRow extends StatelessWidget {
  const _IndicatorRow({
    required this.page,
    required this.isDemo,
    required this.onSelect,
  });

  final int page;
  final bool isDemo;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final onFirst = page == 0;
    return Row(
      children: [
        for (var i = 0; i < 2; i++)
          AnimatedContainer(
            duration: TriplyMotion.of(context, TriplyMotion.quick),
            margin: const EdgeInsets.only(right: 4),
            width: page == i ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: page == i
                  ? TriplyColors.skyDeep
                  : TriplyColors.skyDisabled,
              borderRadius: BorderRadius.circular(TriplyRadii.chip),
            ),
          ),
        const Spacer(),
        if (isDemo) ...[
          const _Pill(
            label: 'DEMO DATA',
            foreground: Color(0xFF355B78),
            background: Color(0xFFE8F1F7),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onSelect(onFirst ? 1 : 0),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!onFirst)
                      const Icon(
                        Icons.chevron_left_rounded,
                        size: 18,
                        color: TriplyColors.skyDeep,
                      ),
                    Flexible(
                      child: Text(
                        onFirst ? 'Journey' : 'Countdown',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TriplyType.caption.copyWith(
                          color: TriplyColors.skyDeep,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (onFirst)
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: TriplyColors.skyDeep,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Page 1: countdown
// ---------------------------------------------------------------------------

class _CountdownCard extends StatelessWidget {
  const _CountdownCard({required this.selection, required this.now});

  final JourneySelection selection;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final target = selection.countdownLeg;
    final leg = target ?? selection.activeLeg;
    final index = selection.countdownIndex ?? selection.activeIndex;
    final legCount = selection.journey.legs.length;
    final accent = _accent(leg.transport);
    final connecting = selection.isInProgress;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: TriplyColors.navy,
        borderRadius: BorderRadius.circular(_kCardRadius),
        boxShadow: TriplyShadows.card,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _transportIcon(leg.transport),
                  size: 14,
                  color: accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  legMeta(leg),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TriplyType.caption.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (legCount > 1) ...[
                const SizedBox(width: 8),
                _Pill(
                  label: 'LEG ${index + 1} OF $legCount',
                  foreground: Colors.white,
                  background: Colors.white.withValues(alpha: 0.14),
                ),
              ],
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                flex: 3,
                child: _Endpoint(
                  place: leg.from,
                  alignEnd: false,
                  primary: Colors.white,
                  secondary: Colors.white70,
                ),
              ),
              Expanded(
                flex: 2,
                child: _RouteLine(transport: leg.transport, accent: accent),
              ),
              Flexible(
                flex: 3,
                child: _Endpoint(
                  place: leg.to,
                  alignEnd: true,
                  primary: Colors.white,
                  secondary: Colors.white70,
                ),
              ),
            ],
          ),
          if (target != null)
            _CountdownBlock(
              target: target.departure,
              label: connecting ? 'CONNECTION DEPARTS IN' : 'DEPARTS IN',
              when: formatWhen(target.departure, now),
            )
          else
            _InProgressBlock(leg: leg),
        ],
      ),
    );
  }
}

class _Endpoint extends StatelessWidget {
  const _Endpoint({
    required this.place,
    required this.alignEnd,
    required this.primary,
    required this.secondary,
  });

  final LegPlace place;
  final bool alignEnd;
  final Color primary;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    final label = place.label;
    final detail = place.detail;
    // Short codes read big; long station names step down instead of being cut.
    final size = label.length <= 4 ? 26.0 : (label.length <= 9 ? 20.0 : 16.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.end : TextAlign.start,
          style: TriplyType.display.copyWith(
            fontSize: size,
            height: 1.15,
            color: primary,
          ),
        ),
        if (detail != null)
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: alignEnd ? TextAlign.end : TextAlign.start,
            style: TriplyType.caption.copyWith(fontSize: 12, color: secondary),
          ),
      ],
    );
  }
}

/// The line between origin and destination. Its style follows the transport:
/// dashed with a plane, ticked rails with a train, dotted road with a bus.
class _RouteLine extends StatelessWidget {
  const _RouteLine({required this.transport, required this.accent});

  final LegTransport transport;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final lineColor = Colors.white.withValues(alpha: 0.35);
    Widget icon = Icon(_transportIcon(transport), size: 18, color: accent);
    if (transport == LegTransport.flight) {
      icon = RotatedBox(quarterTurns: 1, child: icon);
    }
    return SizedBox(
      height: 30,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Expanded(
              child: _Stroke(transport: transport, color: lineColor),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: icon,
            ),
            Expanded(
              child: _Stroke(transport: transport, color: lineColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stroke extends StatelessWidget {
  const _Stroke({required this.transport, required this.color});

  final LegTransport transport;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (!width.isFinite || width <= 0) return const SizedBox.shrink();

        // dash width, gap, thickness, height of each mark
        final (dash, gap, thickness) = switch (transport) {
          LegTransport.flight => (6.0, 4.0, 2.0),
          LegTransport.bus => (3.0, 5.0, 3.0),
          LegTransport.train => (2.0, 6.0, 8.0),
          LegTransport.other => (6.0, 4.0, 2.0),
        };
        final count = ((width + gap) / (dash + gap)).floor().clamp(1, 60);

        final marks = Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < count; i++)
              Container(
                width: transport == LegTransport.train ? 2 : dash,
                height: thickness,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(thickness),
                ),
              ),
          ],
        );
        if (transport != LegTransport.train) return marks;
        // Rails: a continuous line with sleepers across it.
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(height: 2, color: color),
            marks,
          ],
        );
      },
    );
  }
}

class _CountdownBlock extends StatelessWidget {
  const _CountdownBlock({
    required this.target,
    required this.label,
    required this.when,
  });

  final DateTime target;
  final String label;
  final String when;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: kTriplyFontFamily,
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              when,
              maxLines: 1,
              style: TriplyType.caption.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _CountdownTiles(target: target),
      ],
    );
  }
}

/// The ticking digits. It owns its own one-second timer so only these tiles
/// rebuild each second, and cancels it on dispose.
class _CountdownTiles extends StatefulWidget {
  const _CountdownTiles({required this.target});

  final DateTime target;

  @override
  State<_CountdownTiles> createState() => _CountdownTilesState();
}

class _CountdownTilesState extends State<_CountdownTiles> {
  Timer? _timer;
  late CountdownParts _parts;

  CountdownParts _compute() =>
      CountdownParts.fromDuration(widget.target.difference(DateTime.now()));

  @override
  void initState() {
    super.initState();
    _parts = _compute();
    _start();
  }

  @override
  void didUpdateWidget(_CountdownTiles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target) {
      _parts = _compute();
      _start();
    }
  }

  void _start() {
    _timer?.cancel();
    if (_parts.isZero) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = _compute();
      if (next != _parts) setState(() => _parts = next);
      if (next.isZero) _timer?.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final values = [
      if (_parts.hasDays) (_parts.days, 'd'),
      (_parts.hours, 'h'),
      (_parts.minutes, 'm'),
      (_parts.seconds, 's'),
    ];
    final spoken = [
      if (_parts.hasDays) '${_parts.days} days',
      '${_parts.hours} hours',
      '${_parts.minutes} minutes',
    ].join(', ');

    return Semantics(
      label: 'Departs in $spoken',
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Container(
                  height: 38,
                  margin: EdgeInsets.only(
                    right: i == values.length - 1 ? 0 : 6,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text.rich(
                    TextSpan(
                      text: values[i].$1.toString().padLeft(2, '0'),
                      style: const TextStyle(
                        fontFamily: kTriplyFontFamily,
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                      children: [
                        TextSpan(
                          text: ' ${values[i].$2}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shown instead of a countdown when the ongoing leg is the last one saved.
class _InProgressBlock extends StatelessWidget {
  const _InProgressBlock({required this.leg});

  final JourneyLeg leg;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'TRIP IN PROGRESS',
          style: TextStyle(
            fontFamily: kTriplyFontFamily,
            color: Colors.white70,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Scheduled departure ${formatTime(leg.departure)} · no later legs saved',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TriplyType.caption.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Page 2: journey overview
// ---------------------------------------------------------------------------

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.selection,
    required this.now,
    required this.expanded,
    required this.rowHeight,
    required this.onToggle,
    required this.showSwitch,
    required this.switchLabel,
    required this.onSwitchJourney,
  });

  final JourneySelection selection;
  final DateTime now;
  final bool expanded;
  final double rowHeight;
  final VoidCallback onToggle;
  final bool showSwitch;
  final String switchLabel;
  final VoidCallback onSwitchJourney;

  @override
  Widget build(BuildContext context) {
    final journey = selection.journey;
    final legs = journey.legs;
    final multi = journey.isMultiLeg;
    final done = selection.completedCount;

    final status = selection.isInProgress
        ? const _PillStyle('IN PROGRESS', TriplyNoticePalette.warning)
        : const _PillStyle('UPCOMING', TriplyNoticePalette.info);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      decoration: BoxDecoration(
        color: TriplyColors.surface,
        borderRadius: BorderRadius.circular(_kCardRadius),
        border: Border.all(color: TriplyColors.divider),
        boxShadow: TriplyShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  multi ? journey.routeSummary : 'Your trip',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TriplyType.title.copyWith(
                    fontSize: 16,
                    height: 22 / 16,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _Pill(
                label: status.label,
                foreground: status.colors.text,
                background: status.colors.background,
              ),
            ],
          ),
          if (multi) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < legs.length; i++)
                        Expanded(
                          child: Container(
                            height: 5,
                            margin: EdgeInsets.only(
                              right: i == legs.length - 1 ? 0 : 3,
                            ),
                            decoration: BoxDecoration(
                              color: _segmentColor(
                                selection.phases[i],
                                i == selection.activeIndex,
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$done of ${legs.length} done',
                  style: TriplyType.caption.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Expanded(
            child: expanded
                ? _LegList(selection: selection, now: now, rowHeight: rowHeight)
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: rowHeight,
                          child: _LegRow(
                            leg: selection.activeLeg,
                            phase: selection.phases[selection.activeIndex],
                            now: now,
                            isFirst: true,
                            isLast: true,
                            previousDone: false,
                            highlighted: true,
                          ),
                        ),
                        if (!multi) _namesLine(selection.activeLeg),
                      ],
                    ),
                  ),
          ),
          if (multi || showSwitch)
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  if (multi)
                    Expanded(
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: onToggle,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  expanded
                                      ? 'Journey overview'
                                      : 'View all ${legs.length} legs',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TriplyType.bodySm.copyWith(
                                    color: TriplyColors.skyDeep,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              Icon(
                                expanded
                                    ? Icons.arrow_back_rounded
                                    : Icons.arrow_forward_rounded,
                                size: 19,
                                color: TriplyColors.skyDeep,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (multi && showSwitch) const SizedBox(width: 12),
                  if (showSwitch)
                    Expanded(
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: onSwitchJourney,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Flexible(
                                child: Text(
                                  switchLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TriplyType.bodySm.copyWith(
                                    color: TriplyColors.inkMuted,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 3),
                              const Icon(
                                Icons.swap_horiz_rounded,
                                size: 18,
                                color: TriplyColors.inkMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            )
          else
            const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// "Chennai → Mumbai" under a single trip, only when the big labels are
  /// codes and names exist.
  Widget _namesLine(JourneyLeg leg) {
    final from = leg.from.detail;
    final to = leg.to.detail;
    if (from == null && to == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        '${from ?? leg.from.label} → ${to ?? leg.to.label}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TriplyType.caption,
      ),
    );
  }
}

/// All legs in order, scrolling inside the card if the card is height-capped.
class _LegList extends StatefulWidget {
  const _LegList({
    required this.selection,
    required this.now,
    required this.rowHeight,
  });

  final JourneySelection selection;
  final DateTime now;
  final double rowHeight;

  @override
  State<_LegList> createState() => _LegListState();
}

class _LegListState extends State<_LegList> {
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    // Start with the active leg in view when the list has to scroll.
    final start = (widget.selection.activeIndex - 1).clamp(0, 99);
    _scroll = ScrollController(initialScrollOffset: start * widget.rowHeight);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selection = widget.selection;
    final legs = selection.journey.legs;
    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.zero,
      itemCount: legs.length,
      itemExtent: widget.rowHeight,
      itemBuilder: (context, i) => _LegRow(
        leg: legs[i],
        phase: selection.phases[i],
        now: widget.now,
        isFirst: i == 0,
        isLast: i == legs.length - 1,
        previousDone: i > 0 && selection.phases[i - 1] == LegPhase.completed,
        highlighted: i == selection.activeIndex,
      ),
    );
  }
}

class _LegRow extends StatelessWidget {
  const _LegRow({
    required this.leg,
    required this.phase,
    required this.now,
    required this.isFirst,
    required this.isLast,
    required this.previousDone,
    required this.highlighted,
  });

  final JourneyLeg leg;
  final LegPhase phase;
  final DateTime now;
  final bool isFirst;
  final bool isLast;

  /// The leg before this one is completed (colours the rail above).
  final bool previousDone;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final style = _phaseStyle(phase, highlighted);
    final done = phase == LegPhase.completed;
    final railDone = TriplyNoticePalette.success.icon.withValues(alpha: 0.55);
    const railIdle = TriplyColors.divider;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: highlighted
          ? BoxDecoration(
              color: TriplyColors.skyTint.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(14),
            )
          : null,
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Expanded(
                  child: isFirst
                      ? const SizedBox.shrink()
                      : Center(
                          child: Container(
                            width: 2,
                            color: previousDone ? railDone : railIdle,
                          ),
                        ),
                ),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: style.fill,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    style.icon(leg.transport),
                    size: 16,
                    color: style.foreground,
                  ),
                ),
                Expanded(
                  child: isLast
                      ? const SizedBox.shrink()
                      : Center(
                          child: Container(
                            width: 2,
                            color: done ? railDone : railIdle,
                          ),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${leg.from.label} → ${leg.to.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TriplyType.bodySm.copyWith(
                    fontWeight: FontWeight.w700,
                    color:
                        phase == LegPhase.upcoming || phase == LegPhase.ongoing
                        ? TriplyColors.ink
                        : TriplyColors.inkMuted,
                  ),
                ),
                Text(
                  '${formatWhen(leg.departure, now)} · ${legMeta(leg)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TriplyType.caption.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          if (style.pill != null) ...[
            const SizedBox(width: 8),
            _Pill(
              label: style.pill!,
              foreground: style.pillColors.text,
              background: style.pillColors.background,
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared bits
// ---------------------------------------------------------------------------

class _PillStyle {
  const _PillStyle(this.label, this.colors);
  final String label;
  final TriplyNoticeColors colors;
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TriplyType.caption.copyWith(
          color: foreground,
          fontSize: 10,
          height: 14 / 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _LegVisual {
  const _LegVisual({
    required this.fill,
    required this.foreground,
    required this.icon,
    this.pill,
    this.pillColors = TriplyNoticePalette.info,
  });

  final Color fill;
  final Color foreground;
  final IconData Function(LegTransport) icon;
  final String? pill;
  final TriplyNoticeColors pillColors;
}

const _neutralPill = TriplyNoticeColors(
  background: Color(0xFFEAF0F5),
  border: TriplyColors.divider,
  iconBackground: TriplyColors.divider,
  icon: TriplyColors.inkMuted,
  text: TriplyColors.inkMuted,
);

/// Completed = green check, ongoing = amber, next = sky; later legs stay
/// neutral and lapsed ones are muted with a clock.
_LegVisual _phaseStyle(LegPhase phase, bool highlighted) {
  switch (phase) {
    case LegPhase.completed:
      return _LegVisual(
        fill: TriplyNoticePalette.success.iconBackground,
        foreground: TriplyNoticePalette.success.icon,
        icon: (_) => Icons.check_rounded,
        pill: 'DONE',
        pillColors: TriplyNoticePalette.success,
      );
    case LegPhase.ongoing:
      return _LegVisual(
        fill: TriplyNoticePalette.warning.iconBackground,
        foreground: TriplyNoticePalette.warning.icon,
        icon: _transportIcon,
        pill: 'ONGOING',
        pillColors: TriplyNoticePalette.warning,
      );
    case LegPhase.upcoming:
      return highlighted
          ? _LegVisual(
              fill: TriplyNoticePalette.info.iconBackground,
              foreground: TriplyColors.skyDeep,
              icon: _transportIcon,
              pill: 'NEXT',
              pillColors: TriplyNoticePalette.info,
            )
          : _LegVisual(
              fill: TriplyColors.canvas,
              foreground: TriplyColors.inkFaint,
              icon: _transportIcon,
            );
    case LegPhase.lapsed:
      return _LegVisual(
        fill: TriplyColors.canvas,
        foreground: TriplyColors.inkFaint,
        icon: (_) => Icons.schedule_rounded,
        pill: 'PAST',
        pillColors: _neutralPill,
      );
  }
}

Color _segmentColor(LegPhase phase, bool active) {
  switch (phase) {
    case LegPhase.completed:
      return TriplyNoticePalette.success.icon;
    case LegPhase.ongoing:
      return TriplyNoticePalette.warning.icon;
    case LegPhase.upcoming:
      return active ? TriplyColors.skyDeep : TriplyColors.divider;
    case LegPhase.lapsed:
      return TriplyColors.outline;
  }
}

IconData _transportIcon(LegTransport transport) => switch (transport) {
  LegTransport.flight => Icons.flight_rounded,
  LegTransport.train => Icons.train_rounded,
  LegTransport.bus => Icons.directions_bus_rounded,
  LegTransport.other => Icons.directions_rounded,
};

/// Per-transport accent on the navy card, all from the existing palette:
/// flights sky, trains peach, buses mint.
Color _accent(LegTransport transport) => switch (transport) {
  LegTransport.flight => TriplyColors.sky,
  LegTransport.train => TriplyColors.peach,
  LegTransport.bus => TriplyNoticePalette.success.iconBackground,
  LegTransport.other => Colors.white70,
};
