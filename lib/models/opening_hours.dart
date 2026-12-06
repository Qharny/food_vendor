/// One day's span, in minutes after midnight. A close at or before the
/// open time runs past midnight (open 18:00, close 02:00).
class DayHours {
  const DayHours(this.open, this.close);

  final int open;
  final int close;

  bool get overnight => close <= open;

  static int? _parse(Object? v) {
    if (v is! String) return null;
    final m = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(v);
    if (m == null) return null;
    final h = int.parse(m[1]!), min = int.parse(m[2]!);
    return h < 24 && min < 60 ? h * 60 + min : null;
  }

  static String _format(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  Map<String, String> toJson() => {'open': _format(open), 'close': _format(close)};

  @override
  bool operator ==(Object other) => other is DayHours && other.open == open && other.close == close;

  @override
  int get hashCode => Object.hash(open, close);
}

/// A store's week, in Ghana time, as stores.opening_hours holds it:
/// {"mon": {"open": "08:00", "close": "21:00"}, "tue": null, ...}.
/// The rules match the backend's _hours_open_at().
class OpeningHours {
  const OpeningHours(this.days);

  /// Keyed by [DateTime.weekday] (1 = Monday); missing or null is closed.
  final Map<int, DayHours?> days;

  static const keys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

  /// A sensible start for a shop setting hours for the first time.
  static const starter = OpeningHours({
    1: DayHours(8 * 60, 21 * 60),
    2: DayHours(8 * 60, 21 * 60),
    3: DayHours(8 * 60, 21 * 60),
    4: DayHours(8 * 60, 21 * 60),
    5: DayHours(8 * 60, 21 * 60),
    6: DayHours(8 * 60, 21 * 60),
    7: null,
  });

  static OpeningHours? fromJson(Object? json) {
    if (json is! Map) return null;
    final days = <int, DayHours?>{};
    for (var i = 0; i < keys.length; i++) {
      final span = json[keys[i]];
      if (span is Map) {
        final open = DayHours._parse(span['open']), close = DayHours._parse(span['close']);
        days[i + 1] = open != null && close != null ? DayHours(open, close) : null;
      }
    }
    return OpeningHours(days);
  }

  Map<String, Object?> toJson() => {for (var i = 0; i < keys.length; i++) keys[i]: days[i + 1]?.toJson()};

  DayHours? on(int weekday) => days[weekday];

  bool get anyOpenDay => days.values.any((d) => d != null);

  OpeningHours withDay(int weekday, DayHours? hours) => OpeningHours({...days, weekday: hours});

  /// Whether [at] (a Ghana-time clock reading) falls within the hours.
  bool isOpenAt(DateTime at) {
    final t = at.hour * 60 + at.minute;
    final today = days[at.weekday];
    if (today != null) {
      if (!today.overnight && t >= today.open && t < today.close) return true;
      if (today.overnight && t >= today.open) return true;
    }
    final yesterday = days[at.weekday == 1 ? 7 : at.weekday - 1];
    return yesterday != null && yesterday.overnight && t < yesterday.close;
  }

  /// The next opening or closing after [at], within a week: when the
  /// schedule will next flip the store.
  ({DateTime at, bool opens})? nextChange(DateTime at) {
    final now = isOpenAt(at);
    var t = DateTime(at.year, at.month, at.day, at.hour, at.minute).add(const Duration(minutes: 1));
    // Step to each candidate boundary rather than every minute.
    final end = at.add(const Duration(days: 8));
    while (t.isBefore(end)) {
      if (isOpenAt(t) != now) return (at: t, opens: !now);
      t = _nextBoundary(t);
    }
    return null;
  }

  DateTime _nextBoundary(DateTime t) {
    // Calendar construction, not elapsed time: on a 23- or 25-hour day
    // (a device in a daylight-saving zone) adding hours lands on the wrong
    // wall-clock time, and the next midnight could fail to move forward.
    final candidates = <DateTime>[DateTime(t.year, t.month, t.day + 1)];
    final today = days[t.weekday];
    final yesterday = days[t.weekday == 1 ? 7 : t.weekday - 1];
    final times = [
      if (today != null) ...[today.open, if (!today.overnight) today.close],
      // Last night's span ends this morning.
      if (yesterday != null && yesterday.overnight) yesterday.close,
    ];
    for (final m in times) {
      final c = DateTime(t.year, t.month, t.day, m ~/ 60, m % 60);
      if (c.isAfter(t)) candidates.add(c);
    }
    candidates.sort();
    return candidates.first;
  }
}
