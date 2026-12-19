import 'package:material_ui/material_ui.dart';

import '../../core/theme/triply_tokens.dart';

class TriplyCalendarScreen extends StatefulWidget {
  const TriplyCalendarScreen({required this.trips, super.key});

  final List<Map<String, dynamic>> trips;

  @override
  State<TriplyCalendarScreen> createState() => _TriplyCalendarScreenState();
}

class _TriplyCalendarScreenState extends State<TriplyCalendarScreen> {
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
    final today = DateTime.now();
    month = DateTime(today.year, today.month);
    selected = DateTime(today.year, today.month, today.day);
  }

  DateTime? departure(Map<String, dynamic> trip) {
    final value = trip['departure'];
    if (value is DateTime) return value;
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }

  List<Map<String, dynamic>> tripsOn(DateTime date) {
    return widget.trips.where((trip) {
      final d = departure(trip);
      return d != null &&
          d.year == date.year &&
          d.month == date.month &&
          d.day == date.day;
    }).toList()..sort((a, b) => departure(a)!.compareTo(departure(b)!));
  }

  String time(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    return '$hour:${date.minute.toString().padLeft(2, '0')} ${date.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final selectedTrips = tripsOn(selected);

    return Scaffold(
      backgroundColor: TriplyColors.canvas,
      appBar: AppBar(
        backgroundColor: TriplyColors.canvas,
        foregroundColor: TriplyColors.navy,
        elevation: 0,
        title: const Text('Travel Calendar', style: TriplyType.title),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: TriplyColors.divider),
              boxShadow: TriplyShadows.card,
            ),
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
                      onPressed: () => setState(() {
                        month = DateTime(month.year, month.month - 1);
                        selected = DateTime(month.year, month.month, 1);
                      }),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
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
                    childAspectRatio: 0.88,
                  ),
                  itemBuilder: (context, index) {
                    final day = index - offset + 1;
                    if (day < 1 || day > count) {
                      return const SizedBox.shrink();
                    }

                    final date = DateTime(month.year, month.month, day);
                    final isPreviewDate =
                        widget.trips.isEmpty && const {5, 12, 23}.contains(day);
                    final hasTrips = tripsOn(date).isNotEmpty || isPreviewDate;
                    final isSelected =
                        date.year == selected.year &&
                        date.month == selected.month &&
                        date.day == selected.day;
                    final today =
                        date.year == DateTime.now().year &&
                        date.month == DateTime.now().month &&
                        date.day == DateTime.now().day;

                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => selected = date),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: today && !isSelected
                              ? Border.all(color: TriplyColors.skyDeep)
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 34,
                              height: 34,
                              child: CustomPaint(
                                painter: hasTrips
                                    ? _CrayonCirclePainter()
                                    : null,
                                child: Center(
                                  child: Text(
                                    '$day',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isSelected || today
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: TriplyColors.ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: hasTrips
                                    ? (isSelected
                                          ? Colors.white
                                          : TriplyColors.skyDeep)
                                    : Colors.transparent,
                              ),
                            ),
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
          if (selectedTrips.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: TriplyColors.divider),
              ),
              child: Text(
                'No trips scheduled for this date.',
                style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
              ),
            )
          else
            for (final trip in selectedTrips)
              _CalendarTrip(
                trip: trip,
                departure: departure(trip)!,
                time: time(departure(trip)!),
              ),
        ],
      ),
    );
  }
}

class _CalendarTrip extends StatelessWidget {
  const _CalendarTrip({
    required this.trip,
    required this.departure,
    required this.time,
  });

  final Map<String, dynamic> trip;
  final DateTime departure;
  final String time;

  @override
  Widget build(BuildContext context) {
    final transport = (trip['transport'] ?? 'other').toString();
    final icon = switch (transport.toLowerCase()) {
      'flight' => Icons.flight_rounded,
      'train' => Icons.train_rounded,
      'bus' => Icons.directions_bus_rounded,
      _ => Icons.directions_rounded,
    };

    final details = [
      transport,
      if ((trip['carrier'] ?? '').toString().isNotEmpty)
        trip['carrier'].toString(),
      if ((trip['service_number'] ?? '').toString().isNotEmpty)
        trip['service_number'].toString(),
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F1F7),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: TriplyColors.skyDeep, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${trip['from'] ?? ''} → ${trip['to'] ?? ''}',
                  style: TriplyType.bodySm,
                ),
                const SizedBox(height: 4),
                Text(details, style: TriplyType.caption),
              ],
            ),
          ),
          Text(
            time,
            style: TriplyType.caption.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _CrayonCirclePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFD94B45).withValues(alpha: 0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width * 0.18, size.height * 0.50)
      ..quadraticBezierTo(
        size.width * 0.12,
        size.height * 0.13,
        size.width * 0.51,
        size.height * 0.10,
      )
      ..quadraticBezierTo(
        size.width * 0.91,
        size.height * 0.08,
        size.width * 0.91,
        size.height * 0.49,
      )
      ..quadraticBezierTo(
        size.width * 0.91,
        size.height * 0.88,
        size.width * 0.49,
        size.height * 0.91,
      )
      ..quadraticBezierTo(
        size.width * 0.10,
        size.height * 0.91,
        size.width * 0.18,
        size.height * 0.50,
      );

    canvas.drawPath(path, paint);

    final secondStroke = Paint()
      ..color = const Color(0xFFE45A50).withValues(alpha: 0.48)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    final loosePath = Path()
      ..moveTo(size.width * 0.22, size.height * 0.43)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.04,
        size.width * 0.62,
        size.height * 0.13,
      )
      ..quadraticBezierTo(
        size.width * 0.96,
        size.height * 0.22,
        size.width * 0.85,
        size.height * 0.64,
      )
      ..quadraticBezierTo(
        size.width * 0.75,
        size.height * 0.96,
        size.width * 0.37,
        size.height * 0.84,
      );

    canvas.drawPath(loosePath, secondStroke);
  }

  @override
  bool shouldRepaint(covariant _CrayonCirclePainter oldDelegate) => false;
}
