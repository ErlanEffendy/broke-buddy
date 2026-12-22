import 'dart:math' as math;

import '../core/date_keys.dart';

class PeriodRange {
  final DateTime start;
  final DateTime end;

  const PeriodRange(this.start, this.end);

  String get startKey => dateKey(start);
  String get endKey => dateKey(end);
}

/// The [index]-th monthly occurrence anchored on [anchor] (0 = anchor month).
///
/// Days 29-31 clamp to the last day of shorter months; the original anchor
/// day is restored whenever a later month has it.
DateTime cycleOccurrence(DateTime anchor, int index) {
  final a = dateOnly(anchor);
  final totalMonths = a.year * 12 + (a.month - 1) + index;
  final year = totalMonths ~/ 12;
  final month = totalMonths % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, math.min(a.day, lastDay));
}

PeriodRange cycleRangeAtIndex(DateTime anchor, int index) {
  final start = cycleOccurrence(anchor, index);
  final end = addDays(cycleOccurrence(anchor, index + 1), -1);
  return PeriodRange(start, end);
}

int _cycleIndexForDate(DateTime anchor, DateTime date) {
  final a = dateOnly(anchor);
  final d = dateOnly(date);
  final diff = (d.year - a.year) * 12 + (d.month - a.month);
  if (diff <= 0) return 0;
  return cycleOccurrence(a, diff).isAfter(d) ? diff - 1 : diff;
}

/// The monthly cycle containing [date], or null when [date] is before the
/// first occurrence [anchor].
PeriodRange? monthlyCycleRange(DateTime date, DateTime anchor) {
  final a = dateOnly(anchor);
  final d = dateOnly(date);
  if (d.isBefore(a)) return null;
  return cycleRangeAtIndex(a, _cycleIndexForDate(a, d));
}

/// The first cycle occurrence on or after [target]. If [target] is on or
/// before the anchor itself, the anchor is returned.
DateTime nextCycleOccurrenceOnOrAfter(DateTime anchor, DateTime target) {
  final a = dateOnly(anchor);
  final t = dateOnly(target);
  if (!t.isAfter(a)) return a;
  final diff = (t.year - a.year) * 12 + (t.month - a.month);
  var candidate = cycleOccurrence(a, math.max(0, diff));
  if (candidate.isBefore(t)) {
    candidate = cycleOccurrence(a, math.max(0, diff) + 1);
  }
  return candidate;
}

const int defaultCycleStartDay = 25;

/// The most recent occurrence of monthly [day] on or before [today]. Used for
/// seeded starter groups and new-group defaults so the current period covers
/// today.
DateTime mostRecentMonthlyAnchor(DateTime today, int day) {
  final d = dateOnly(today);
  final clamped = day.clamp(1, 31);
  DateTime candidate(int year, int month) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, math.min(clamped, lastDay));
  }

  final thisMonth = candidate(d.year, d.month);
  if (!thisMonth.isAfter(d)) return thisMonth;
  return candidate(d.year, d.month - 1);
}

/// Preview of cycles as they will appear for a monthly group: the cycle
/// covering [today], or the first upcoming cycle if the anchor is in the
/// future, followed by [count] - 1 later cycles.
List<PeriodRange> previewMonthlyCycles(
  DateTime anchor,
  DateTime today, {
  int count = 3,
}) {
  final a = dateOnly(anchor);
  final d = dateOnly(today);
  final firstIndex = d.isBefore(a) ? 0 : _cycleIndexForDate(a, d);
  return [
    for (var i = 0; i < count; i++) cycleRangeAtIndex(a, firstIndex + i),
  ];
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
  final diff = end.difference(today).inHours / 24.0;
  return diff.round() + 1;
}
