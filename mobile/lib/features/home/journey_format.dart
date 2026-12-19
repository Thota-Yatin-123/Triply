/// Display text for journey legs. Pure Dart, no Flutter imports.
library;

import 'journey_planner.dart';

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

/// "06:05" (24-hour, matching the rest of the app).
String formatTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// "Today", "Tomorrow", "Yesterday", or "Sun 20 Dec" (year added when it
/// differs from [now]'s).
String formatDay(DateTime t, DateTime now) {
  // UTC dates so a daylight-saving change can't skew the day difference.
  final days = DateTime.utc(
    t.year,
    t.month,
    t.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days == -1) return 'Yesterday';
  final base = '${_weekdays[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}';
  return t.year == now.year ? base : '$base ${t.year}';
}

/// "Tomorrow, 06:00".
String formatWhen(DateTime t, DateTime now) =>
    '${formatDay(t, now)}, ${formatTime(t)}';

/// "Flight · IndiGo · 6E 512", "Train · 20607", or just "Bus". Only fields
/// that exist are included.
String legMeta(JourneyLeg leg) =>
    [leg.transport.label, ?leg.carrier, ?leg.serviceNumber].join(' · ');
