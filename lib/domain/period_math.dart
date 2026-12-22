import '../core/date_keys.dart';

class PeriodRange {
  final DateTime start;
  final DateTime end;

  const PeriodRange(this.start, this.end);

  String get startKey => dateKey(start);
  String get endKey => dateKey(end);
}

/// Monthly periods run from [startDay] through the day before the next month's
/// [startDay]. [startDay] is clamped to 1..28 so every month is valid.
///
/// startDay 1  -> 1–31 Dec
/// startDay 25 -> 25 Nov – 24 Dec (when [date] is 21 Dec)
PeriodRange monthlyPeriodRange(DateTime date, int startDay) {
  final clamped = startDay.clamp(1, 28);
  final day = dateOnly(date);
  DateTime start;
  if (day.day >= clamped) {
    start = DateTime(day.year, day.month, clamped);
  } else {
    start = DateTime(day.year, day.month - 1, clamped);
  }
  final end = DateTime(start.year, start.month + 1, start.day - 1);
  return PeriodRange(start, end);
}

/// Inclusive range overlap check on yyyy-MM-dd date keys.
bool periodsOverlap(String startA, String endA, String startB, String endB) {
  return startA.compareTo(endB) <= 0 && endA.compareTo(startB) >= 0;
}

/// Number of days remaining in a period from [todayKey] through the end date,
/// inclusive. Returns 0 when the period has ended; minimum 1 for future dates.
int remainingDaysInPeriod(String endKey, String todayKey) {
  final end = parseDateKey(endKey);
  final today = parseDateKey(todayKey);
  if (end.isBefore(today)) return 0;
  // Calendar-day difference (both parsed as local midnight, no DST in WIB,
  // but round to protect other timezones).
  final diff = end.difference(today).inHours / 24.0;
  return diff.round() + 1;
}
