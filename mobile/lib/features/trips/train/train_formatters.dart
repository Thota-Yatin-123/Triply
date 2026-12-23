/// Pure formatting helpers for the train screens.
///
/// Nothing in here touches Flutter, so every function can be unit tested
/// with plain Dart. All of them are forgiving: unknown input comes back
/// tidied up rather than throwing.
library;

const _shortMonths = [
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

/// Placeholders the data providers use for "no value".
const _emptyMarkers = {'', '-', '--', '---', 'NA', 'N/A', 'NULL', 'NONE'};

/// Trimmed text for any JSON value. Maps and lists give an empty string so
/// raw structures can never leak onto the screen.
String cleanText(Object? value) {
  if (value == null || value is Map || value is List) return '';
  final text = value.toString().trim();
  return _emptyMarkers.contains(text.toUpperCase()) ? '' : text;
}

/// "CHENNAI CENTRAL" -> "Chennai Central", "KSR BENGALURU JN" ->
/// "KSR Bengaluru Junction". Text that already has lower-case letters is
/// assumed to be formatted and is returned unchanged.
String formatStationName(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';
  if (text != text.toUpperCase()) return text;
  return text.split(RegExp(r'\s+')).map(_titleToken).join(' ');
}

/// Train names get the same treatment as stations ("COROMANDEL EXP" ->
/// "Coromandel Express").
String formatTrainName(String raw) => formatStationName(raw);

String _titleToken(String token) {
  final upper = token.toUpperCase();
  final bare = upper.replaceAll('.', '');
  if (bare == 'JN') return 'Junction';
  if (bare == 'EXP') return 'Express';
  if (bare == 'SPL') return 'Special';
  // Short all-consonant tokens are initialisms (KSR, MGR, SF): keep them.
  if (bare.length <= 3 &&
      bare.isNotEmpty &&
      !RegExp('[AEIOU]').hasMatch(bare)) {
    return upper;
  }
  return upper
      .split('-')
      .map((part) {
        if (part.isEmpty) return part;
        return '${part[0]}${part.substring(1).toLowerCase()}';
      })
      .join('-');
}

/// Whether two stations are the same place. Compares codes when both are
/// known, otherwise falls back to comparing the letters of the names.
bool sameStation({
  required String codeA,
  required String nameA,
  required String codeB,
  required String nameB,
}) {
  final a = codeA.trim().toUpperCase();
  final b = codeB.trim().toUpperCase();
  if (a.isNotEmpty && b.isNotEmpty) return a == b;
  String letters(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  final x = letters(nameA);
  final y = letters(nameB);
  return x.isNotEmpty && x == y;
}

/// "2:35 PM". Accepts "14:35", "14:35:00" and full date-times. Anything
/// that is not recognisably a time is returned as it came.
String formatClockTime(String raw) {
  final text = cleanText(raw);
  if (text.isEmpty) return '';

  final plain = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(text);
  if (plain != null) {
    return _twelveHour(int.parse(plain.group(1)!), int.parse(plain.group(2)!));
  }

  final parsed = DateTime.tryParse(text);
  if (parsed != null) {
    final local = parsed.isUtc ? parsed.toLocal() : parsed;
    return _twelveHour(local.hour, local.minute);
  }

  final inside = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(text);
  if (inside != null) {
    return _twelveHour(
      int.parse(inside.group(1)!),
      int.parse(inside.group(2)!),
    );
  }
  return text;
}

String _twelveHour(int hour24, int minute) {
  final hour = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final suffix = hour24 % 24 >= 12 ? 'PM' : 'AM';
  return '$hour:${minute.toString().padLeft(2, '0')} $suffix';
}

/// "On time", "12 min late", "1 h 5 min late". Early or on-time running
/// both read as "On time", matching the rest of the app.
String formatDelay(num? minutes) {
  if (minutes == null) return 'Not available';
  if (minutes <= 0) return 'On time';
  final total = minutes.round();
  if (total < 60) return '$total min late';
  final hours = total ~/ 60;
  final rest = total % 60;
  return rest == 0 ? '$hours h late' : '$hours h $rest min late';
}

/// "Updated just now", "Updated 4 min ago", "Updated at 2:35 PM" or
/// "Updated 19 Dec, 2:35 PM". Unparseable values are shown as given.
String formatUpdatedAt(String raw, {DateTime? now}) {
  final text = cleanText(raw);
  if (text.isEmpty) return 'Update time unavailable';

  DateTime? when;
  final number = num.tryParse(text);
  if (number != null) {
    if (number > 1e12) {
      when = DateTime.fromMillisecondsSinceEpoch(number.round());
    } else if (number > 1e9) {
      when = DateTime.fromMillisecondsSinceEpoch(number.round() * 1000);
    }
  } else {
    final parsed = DateTime.tryParse(text);
    if (parsed != null) when = parsed.isUtc ? parsed.toLocal() : parsed;
  }
  if (when == null) return 'Updated $text';

  final current = now ?? DateTime.now();
  final diff = current.difference(when);
  if (diff.isNegative || diff.inSeconds < 60) return 'Updated just now';
  if (diff.inMinutes < 60) return 'Updated ${diff.inMinutes} min ago';

  final sameDay =
      when.year == current.year &&
      when.month == current.month &&
      when.day == current.day;
  return sameDay
      ? 'Updated at ${_twelveHour(when.hour, when.minute)}'
      : 'Updated ${_dayAndTime(when)}';
}

String _dayAndTime(DateTime when) =>
    '${when.day} ${_shortMonths[when.month - 1]}, '
    '${_twelveHour(when.hour, when.minute)}';

/// 1 -> "1st", 2 -> "2nd", 11 -> "11th", 23 -> "23rd".
String ordinal(int n) {
  final lastTwo = n % 100;
  if (lastTwo >= 11 && lastTwo <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// "2345678901" -> "234-5678901". Anything that is not a 10-digit PNR is
/// returned unchanged.
String formatPnr(String raw) {
  final text = raw.trim();
  if (!RegExp(r'^\d{10}$').hasMatch(text)) return text;
  return '${text.substring(0, 3)}-${text.substring(3)}';
}

/// "running" / "not_started" -> "Running" / "Not started".
String humanizeWords(String raw) {
  final text = raw.trim().replaceAll(RegExp(r'[_\-]+'), ' ');
  if (text.isEmpty) return '';
  final lower = text.toLowerCase();
  return '${lower[0].toUpperCase()}${lower.substring(1)}';
}
