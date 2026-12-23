import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';
import 'trip_card_data.dart';

export 'trip_card_data.dart';

/// A ticket-inspired card for one trip.
///
/// * Flights read like a boarding pass (arcing, dashed flight path).
/// * Trains read like a railway ticket (a track line with sleepers).
/// * Buses read like a bus ticket (a dashed road between two stops).
///
/// Every ticket has the same anatomy: a main section (transport, route,
/// carrier) and a stub (date, time, coach, seat) separated by a perforated
/// line with two side notches.
///
/// Optional details (airport codes, carrier, coach, seat) are shown only when
/// [TripCardData] has them. Nothing is ever invented.
///
/// This widget has no knowledge of any screen, so Home and My Trips can both
/// use it. Pass [featured] for the highlighted "next trip" / "currently
/// travelling" look, and [onTap] if the card should be tappable.
class TripCard extends StatelessWidget {
  const TripCard({
    required this.trip,
    this.featured = false,
    this.onTap,
    this.onEdit,
    super.key,
  });

  final TripCardData trip;
  final bool featured;
  final VoidCallback? onTap;

  final VoidCallback? onEdit;
  @override
  Widget build(BuildContext context) {
    // The stub has a fixed height so the notches can be placed exactly. To keep
    // that safe, text is allowed to grow with the system setting, but only up
    // to a point.
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.3,
      child: Builder(builder: _buildTicket),
    );
  }

  Widget _buildTicket(BuildContext context) {
    final style = _ModeStyle.of(trip.transport);
    final now = DateTime.now();
    final textScale = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(1.0, 1.3)
        .toDouble();
    final stubHeight = _kStubHeight * textScale;
    final serviceLine = trip.serviceLine;

    final ticket = SizedBox(
      width: double.infinity,
      child: CustomPaint(
        painter: _TicketPainter(
          stubHeight: stubHeight,
          mainFill: featured ? style.featuredTint : TriplyColors.surface,
          stubFill: featured ? TriplyColors.surface : _kStubTint,
          shadowColor: TriplyColors.skyDeep.withValues(
            alpha: featured ? 0.18 : 0.10,
          ),
          shadowBlur: featured ? 18 : 12,
          shadowOffset: featured ? 8 : 5,
          borderColor: TriplyColors.divider,
          perforationColor: TriplyColors.outline,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(TriplyRadii.card),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(
                        style: style,
                        badge: featured
                            ? (trip.isOngoing
                                  ? 'CURRENTLY TRAVELLING'
                                  : 'YOUR NEXT TRIP')
                            : null,
                        showLiveDot: featured && trip.isOngoing,
                        onEdit: onEdit,
                      ),
                      const SizedBox(height: 18),
                      _RouteRow(trip: trip, style: style, large: featured),
                      if (serviceLine != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          serviceLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TriplyType.caption.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(
                  height: stubHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _Stub(trip: trip, now: now),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      button: onTap != null,
      onTap: onTap,
      label: _semanticLabel(style, now),
      child: ExcludeSemantics(child: ticket),
    );
  }

  String _semanticLabel(_ModeStyle style, DateTime now) {
    String place(String name, String? code) =>
        code == null ? name : '$name ($code)';

    final parts = <String>[
      '${style.name} from ${place(trip.origin, trip.originCode)} '
          'to ${place(trip.destination, trip.destinationCode)}',
      'departs ${_dateLabel(trip.departure, now)} at ${_timeLabel(trip.departure)}',
      ?trip.serviceLine,
      if (trip.transport == TripTransport.train && trip.coach != null)
        'coach ${trip.coach}',
      if (trip.seat != null) 'seat ${trip.seat}',
      if (featured) trip.isOngoing ? 'currently travelling' : 'your next trip',
    ];
    return parts.join(', ');
  }
}

// ---------------------------------------------------------------------------
// Layout constants
// ---------------------------------------------------------------------------

/// Height of the stub at normal text size.
const double _kStubHeight = 64;

/// Radius of the semicircular notches on the perforation.
const double _kNotchRadius = 11;

/// Quiet tint for the stub of a regular (non-featured) ticket.
const Color _kStubTint = Color(0xFFF5FAFD);

// ---------------------------------------------------------------------------
// Per-transport styling. All colours are pastel blues that sit inside the
// Triply palette; only the hue shifts slightly between modes.
// ---------------------------------------------------------------------------

class _ModeStyle {
  const _ModeStyle({
    required this.transport,
    required this.name,
    required this.icon,
    required this.chip,
    required this.featuredTint,
    required this.deep,
  });

  final TripTransport transport;
  final String name;
  final IconData icon;

  /// Fill behind the small transport icon in the header.
  final Color chip;

  /// Main-section fill when the card is featured.
  final Color featuredTint;

  /// Strong accent for the route line and icons.
  final Color deep;

  String get label => name.toUpperCase();

  static _ModeStyle of(TripTransport transport) => switch (transport) {
    TripTransport.flight => const _ModeStyle(
      transport: TripTransport.flight,
      name: 'Flight',
      icon: Icons.flight_rounded,
      chip: Color(0xFFC8E1F3),
      featuredTint: Color(0xFFDDEFF8),
      deep: Color(0xFF34607F),
    ),
    TripTransport.train => const _ModeStyle(
      transport: TripTransport.train,
      name: 'Train',
      icon: Icons.train_rounded,
      chip: Color(0xFFD3DEF4),
      featuredTint: Color(0xFFE1E9F8),
      deep: Color(0xFF3E5E94),
    ),
    TripTransport.bus => const _ModeStyle(
      transport: TripTransport.bus,
      name: 'Bus',
      icon: Icons.directions_bus_rounded,
      chip: Color(0xFFC9E8EC),
      featuredTint: Color(0xFFDCF0F3),
      deep: Color(0xFF2F6B7A),
    ),
    TripTransport.other => const _ModeStyle(
      transport: TripTransport.other,
      name: 'Trip',
      icon: Icons.alt_route_rounded,
      chip: TriplyColors.skyDisabled,
      featuredTint: Color(0xFFE6F0F7),
      deep: TriplyColors.skyDeep,
    ),
  };
}

// ---------------------------------------------------------------------------
// Main section
// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  const _Header({
    required this.style,
    required this.badge,
    required this.showLiveDot,
    this.onEdit,
  });

  final _ModeStyle style;
  final String? badge;
  final bool showLiveDot;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: style.chip,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(style.icon, size: 18, color: style.deep),
        ),
        const SizedBox(width: 10),
        Text(
          style.label,
          style: TriplyType.caption.copyWith(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badge != null)
                  _Badge(text: badge!, showLiveDot: showLiveDot),
                if (onEdit != null) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Edit trip',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: onEdit,
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: TriplyColors.skyDeep,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Small pill used for "YOUR NEXT TRIP" / "CURRENTLY TRAVELLING".
class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.showLiveDot});

  final String text;
  final bool showLiveDot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: TriplyColors.surface.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLiveDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Color(0xFF2F7D5B),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TriplyType.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: TriplyColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({
    required this.trip,
    required this.style,
    required this.large,
  });

  final TripCardData trip;
  final _ModeStyle style;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 10,
          child: _Endpoint(
            code: trip.originCode,
            place: trip.origin,
            alignEnd: false,
            large: large,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(flex: 9, child: _RouteLine(style: style)),
        const SizedBox(width: 6),
        Expanded(
          flex: 10,
          child: _Endpoint(
            code: trip.destinationCode,
            place: trip.destination,
            alignEnd: true,
            large: large,
          ),
        ),
      ],
    );
  }
}

/// One end of the route: a big airport code over the city when a code is
/// known, otherwise just the place name.
class _Endpoint extends StatelessWidget {
  const _Endpoint({
    required this.code,
    required this.place,
    required this.alignEnd,
    required this.large,
  });

  final String? code;
  final String place;
  final bool alignEnd;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final name = place.isEmpty ? '—' : place;
    final alignment = alignEnd ? Alignment.centerRight : Alignment.centerLeft;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: Text(
            code ?? name,
            maxLines: 1,
            style: code != null
                ? TriplyType.headline.copyWith(
                    fontSize: large ? 30 : 26,
                    height: 1.1,
                    letterSpacing: 0.6,
                  )
                : TriplyType.title.copyWith(
                    fontSize: large ? 24 : 20,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
          ),
        ),
        if (code != null) ...[
          const SizedBox(height: 2),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: alignEnd ? TextAlign.end : TextAlign.start,
            style: TriplyType.caption,
          ),
        ],
      ],
    );
  }
}

/// The line between the two endpoints, drawn differently per transport.
class _RouteLine extends StatelessWidget {
  const _RouteLine({required this.style});

  final _ModeStyle style;

  static const double _height = 44;
  static const double _badge = 30;

  /// Vertical position (-1 to 1) of the badge. The flight path arcs, so its
  /// badge sits at the top of the arc; on the other modes it is centred.
  static const double _flightBadgeY = -0.18;

  @override
  Widget build(BuildContext context) {
    final isFlight = style.transport == TripTransport.flight;

    Widget icon = Icon(style.icon, size: 17, color: style.deep);
    if (isFlight) {
      // The plane glyph points up; turn it to face along the route.
      icon = Transform.rotate(angle: math.pi / 2, child: icon);
    }

    return SizedBox(
      height: _height,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _RoutePainter(
                transport: style.transport,
                color: style.deep,
              ),
            ),
          ),
          Align(
            alignment: Alignment(0, isFlight ? _flightBadgeY : 0),
            child: Container(
              width: _badge,
              height: _badge,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: TriplyColors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: style.deep.withValues(alpha: 0.25),
                  width: 1.2,
                ),
              ),
              child: icon,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter({required this.transport, required this.color});

  final TripTransport transport;
  final Color color;

  static const double _end = 5; // inset + radius of the end markers

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final solid = Paint()..color = color;
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    const left = _end;
    final right = size.width - _end;

    switch (transport) {
      case TripTransport.flight:
        // A gentle arc: ring at take-off, filled dot at landing.
        final y = size.height * 0.77;
        final arc = Path()
          ..moveTo(left, y)
          ..quadraticBezierTo(size.width / 2, size.height * 0.05, right, y);
        _drawDashed(canvas, arc, line);
        canvas.drawCircle(Offset(left, y), 4, ring);
        canvas.drawCircle(Offset(right, y), 4, solid);
      case TripTransport.train:
        // A track: solid rail with evenly spaced sleepers.
        final y = size.height / 2;
        canvas.drawLine(Offset(left, y), Offset(right, y), line);
        final sleeper = Paint()
          ..color = color.withValues(alpha: 0.30)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round;
        for (var x = left + 8; x < right - 4; x += 9) {
          canvas.drawLine(Offset(x, y - 4.5), Offset(x, y + 4.5), sleeper);
        }
        canvas.drawCircle(Offset(left, y), 4, solid);
        canvas.drawCircle(Offset(right, y), 4, solid);
      case TripTransport.bus:
        // A dashed road from a boarding dot to a drop-off stop.
        final y = size.height / 2;
        _drawDashed(
          canvas,
          Path()
            ..moveTo(left, y)
            ..lineTo(right, y),
          line,
        );
        canvas.drawCircle(Offset(left, y), 4, solid);
        canvas.drawCircle(Offset(right, y), 5, ring);
        canvas.drawCircle(Offset(right, y), 2, solid);
      case TripTransport.other:
        final y = size.height / 2;
        _drawDashed(
          canvas,
          Path()
            ..moveTo(left, y)
            ..lineTo(right, y),
          line,
        );
        canvas.drawCircle(Offset(left, y), 4, solid);
        canvas.drawCircle(Offset(right, y), 4, solid);
    }
  }

  static void _drawDashed(
    Canvas canvas,
    Path path,
    Paint paint, {
    double dash = 5,
    double gap = 5,
  }) {
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.transport != transport || old.color != color;
}

// ---------------------------------------------------------------------------
// Stub
// ---------------------------------------------------------------------------

class _Stub extends StatelessWidget {
  const _Stub({required this.trip, required this.now});

  final TripCardData trip;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final cells = <_StubCell>[
      _StubCell(label: 'DATE', value: _dateLabel(trip.departure, now), flex: 3),
      _StubCell(label: 'DEPARTS', value: _timeLabel(trip.departure), flex: 2),
      if (trip.transport == TripTransport.train && trip.coach != null)
        _StubCell(label: 'COACH', value: trip.coach!, flex: 2),
      if (trip.seat != null)
        _StubCell(label: 'SEAT', value: trip.seat!, flex: 2),
    ];

    return Row(
      children: [
        for (var i = 0; i < cells.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(flex: cells[i].flex, child: cells[i]),
        ],
      ],
    );
  }
}

class _StubCell extends StatelessWidget {
  const _StubCell({
    required this.label,
    required this.value,
    required this.flex,
  });

  final String label;
  final String value;
  final int flex;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          style: TriplyType.caption.copyWith(
            fontSize: 10.5,
            height: 1.2,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.9,
            color: TriplyColors.inkFaint,
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: TriplyType.label.copyWith(
              fontSize: 15,
              height: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Date and time
// ---------------------------------------------------------------------------

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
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

/// "Sat, 20 Dec", with the year added only when it isn't the current year.
String _dateLabel(DateTime date, DateTime now) {
  final base =
      '${_weekdays[date.weekday - 1]}, ${date.day} ${_months[date.month - 1]}';
  return date.year == now.year ? base : '$base ${date.year}';
}

/// 12-hour time, for example "6:15 AM".
String _timeLabel(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final period = date.hour < 12 ? 'AM' : 'PM';
  return '$hour:$minute $period';
}

// ---------------------------------------------------------------------------
// Ticket shape
// ---------------------------------------------------------------------------

/// Paints the soft shadow, the notched ticket body, its outline and the
/// perforated line. Children are laid out on top of it.
class _TicketPainter extends CustomPainter {
  const _TicketPainter({
    required this.stubHeight,
    required this.mainFill,
    required this.stubFill,
    required this.shadowColor,
    required this.shadowBlur,
    required this.shadowOffset,
    required this.borderColor,
    required this.perforationColor,
  });

  final double stubHeight;
  final Color mainFill;
  final Color stubFill;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowOffset;
  final Color borderColor;
  final Color perforationColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const r = TriplyRadii.card;
    const n = _kNotchRadius;
    final seam = h - stubHeight;

    // Clockwise outline with a half-circle bitten out of each side at the seam.
    final body = Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
      ..lineTo(w, seam - n)
      ..arcToPoint(
        Offset(w, seam + n),
        radius: const Radius.circular(n),
        clockwise: false,
      )
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
      ..lineTo(0, seam + n)
      ..arcToPoint(
        Offset(0, seam - n),
        radius: const Radius.circular(n),
        clockwise: false,
      )
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..close();

    // Shadow.
    canvas.drawPath(
      body.shift(Offset(0, shadowOffset)),
      Paint()
        ..color = shadowColor
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowBlur / 2),
    );

    // Body: main section, then stub, both clipped to the ticket outline.
    canvas.save();
    canvas.clipPath(body);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, seam), Paint()..color = mainFill);
    canvas.drawRect(
      Rect.fromLTWH(0, seam, w, stubHeight),
      Paint()..color = stubFill,
    );
    canvas.restore();

    // Outline.
    canvas.drawPath(
      body,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Perforation between the notches.
    final perforation = Paint()
      ..color = perforationColor.withValues(alpha: 0.8)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    const dash = 5.0;
    const gap = 4.0;
    for (var x = n + 8; x < w - n - 8; x += dash + gap) {
      canvas.drawLine(
        Offset(x, seam),
        Offset(math.min(x + dash, w - n - 8), seam),
        perforation,
      );
    }
  }

  @override
  bool shouldRepaint(_TicketPainter old) =>
      old.stubHeight != stubHeight ||
      old.mainFill != mainFill ||
      old.stubFill != stubFill ||
      old.shadowColor != shadowColor ||
      old.shadowBlur != shadowBlur ||
      old.shadowOffset != shadowOffset ||
      old.borderColor != borderColor ||
      old.perforationColor != perforationColor;
}
