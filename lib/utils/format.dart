import 'package:intl/intl.dart';

final _cedis = NumberFormat.currency(symbol: '₵', decimalDigits: 2);
final _clock = DateFormat.jm();

/// "₵45.00"
String cedis(num amount) => _cedis.format(amount);

/// "2:05 PM"
String clockTime(DateTime t) => _clock.format(t.toLocal());

/// "8:00 AM" for 480 minutes after midnight.
String minutesTime(int minutes) => _clock.format(DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60));

/// "4:59" for a countdown; "0:00" once it has passed.
String countdown(Duration left) {
  if (left.isNegative) return '0:00';
  final m = left.inMinutes;
  final s = left.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// "just now", "12 min ago", "2 h ago"
String ago(DateTime t, {DateTime? now}) {
  final n = (now ?? DateTime.now()).toLocal();
  final d = n.difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  // Count calendar days, not 24-hour spans: 11:30 PM two days back is not
  // "yesterday" at 12:30 AM.
  final l = t.toLocal();
  final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(l.year, l.month, l.day)).inDays;
  if (days <= 1) return 'yesterday';
  if (days < 7) return '$days days ago';
  return _date.format(t.toLocal());
}

final _date = DateFormat('d MMM y');
