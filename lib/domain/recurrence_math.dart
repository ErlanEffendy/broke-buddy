import '../core/date_keys.dart';
import 'period_math.dart';

/// How often a recurring rule (or installment schedule) repeats.
enum RecurrenceFrequency { monthly, weekly }

/// Parse a stored frequency key. Anything unrecognized falls back to monthly.
RecurrenceFrequency recurrenceFrequencyFromKey(String key) {
  switch (key.trim().toLowerCase()) {
    case 'weekly':
      return RecurrenceFrequency.weekly;
    default:
      return RecurrenceFrequency.monthly;
  }
}

/// Stable storage key for [frequency].
String recurrenceFrequencyKey(RecurrenceFrequency frequency) {
  return switch (frequency) {
    RecurrenceFrequency.monthly => 'monthly',
    RecurrenceFrequency.weekly => 'weekly',
  };
}

/// First occurrence for a rule starting on [startOn].
///
/// Both monthly and weekly rules start on the anchor date itself; the returned
/// key is normalized to `yyyy-MM-dd`. Throws [FormatException] when [startOn]
/// is not a valid normalized date key.
String firstRecurrenceOn(String startOn, RecurrenceFrequency frequency) {
  final parsed = _requireDateKey(startOn, 'startOn');
  return dateKey(parsed);
}

/// Next occurrence strictly after [afterKey], or null when it would fall past
/// [endOn] (inclusive bound).
///
/// Monthly rules advance one calendar month and clamp the day to the target
/// month's end. [anchorDay] is the rule's original anchor day-of-month (from
/// its `startOn`); when omitted the day of [afterKey] is used. Pass the
/// original anchor day when chaining month-end rules, otherwise a clamped date
/// such as Feb 28 would become the new anchor:
///
/// ```dart
/// nextRecurrenceOn('2026-01-31', monthly, anchorDay: 31); // 2026-02-28
/// nextRecurrenceOn('2026-02-28', monthly, anchorDay: 31); // 2026-03-31
/// nextRecurrenceOn('2026-02-28', monthly);                // 2026-03-28
/// ```
///
/// Weekly rules add 7 days and ignore [anchorDay]. [anchorDay] is clamped to
/// 1..31. Invalid date keys throw [FormatException].
String? nextRecurrenceOn(
  String afterKey,
  RecurrenceFrequency frequency, {
  int? anchorDay,
  String? endOn,
}) {
  final after = _requireDateKey(afterKey, 'afterKey');
  final end = endOn == null ? null : _requireDateKey(endOn, 'endOn');

  final DateTime next = switch (frequency) {
    RecurrenceFrequency.weekly => addDays(after, 7),
    RecurrenceFrequency.monthly => _monthlyOccurrenceDate(
      after,
      1,
      _clampAnchorDay(anchorDay ?? after.day),
    ),
  };

  if (end != null && next.isAfter(end)) return null;
  return dateKey(next);
}

/// All due dates from [nextDueOn] through [todayKey], inclusive, bounded by
/// [endOn] (inclusive) and [maxIterations] (default 600).
///
/// [nextDueOn] is always the first returned date when it is due (not after
/// [todayKey] and not after [endOn]). Later monthly dates are computed by
/// offsetting from [nextDueOn]'s month using a fixed [anchorDay], so a clamped
/// occurrence never permanently shrinks the schedule's day-of-month:
///
/// ```dart
/// dueRecurrenceDates(
///   nextDueOn: '2026-02-28',
///   frequency: monthly,
///   todayKey: '2026-04-30',
///   anchorDay: 31,
/// ); // [2026-02-28, 2026-03-31, 2026-04-30]
/// ```
///
/// Pass `anchorDay` = day of the rule's original `startOn` for monthly rules.
/// When omitted it defaults to the day of [nextDueOn]; that is sufficient when
/// `nextDueOn` is the first occurrence, but for an already-clamped later due
/// date the original anchor day must be supplied. Weekly rules add 7 days per
/// step and ignore [anchorDay]. [maxIterations] <= 0 returns an empty list.
/// Invalid date keys throw [FormatException].
List<String> dueRecurrenceDates({
  required String nextDueOn,
  required RecurrenceFrequency frequency,
  required String todayKey,
  String? endOn,
  int? anchorDay,
  int maxIterations = 600,
}) {
  final nextDue = _requireDateKey(nextDueOn, 'nextDueOn');
  final today = _requireDateKey(todayKey, 'todayKey');
  final end = endOn == null ? null : _requireDateKey(endOn, 'endOn');

  if (maxIterations <= 0) return <String>[];
  if (nextDue.isAfter(today)) return <String>[];
  if (end != null && nextDue.isAfter(end)) return <String>[];

  final anchor = _clampAnchorDay(anchorDay ?? nextDue.day);
  final dates = <String>[];
  for (var index = 0; dates.length < maxIterations; index++) {
    final DateTime occurrence;
    if (index == 0) {
      occurrence = nextDue;
    } else if (frequency == RecurrenceFrequency.weekly) {
      occurrence = addDays(nextDue, 7 * index);
    } else {
      occurrence = _monthlyOccurrenceDate(nextDue, index, anchor);
    }
    if (occurrence.isAfter(today)) break;
    if (end != null && occurrence.isAfter(end)) break;
    dates.add(dateKey(occurrence));
  }
  return dates;
}

/// Adds [months] calendar months to [dateKey], clamping the day to the target
/// month's end while preserving the anchor day from [dateKey] when possible.
///
/// For example Jan 31 + 1 month is Feb 28 (or Feb 29 in a leap year), while
/// Jan 31 + 2 months is Mar 31 again. Throws [FormatException] when [dateKey]
/// is not a valid normalized `yyyy-MM-dd` key.
String addMonthsClamped(String key, int months) {
  final parsed = _requireDateKey(key, 'dateKey');
  return dateKey(cycleOccurrence(parsed, months));
}

DateTime _requireDateKey(String key, String name) {
  final parsed = parseDateKey(key);
  if (dateKey(parsed) != key) {
    throw FormatException('Invalid $name date key: $key');
  }
  return parsed;
}

int _clampAnchorDay(int day) {
  if (day < 1) return 1;
  if (day > 31) return 31;
  return day;
}

/// The date [monthOffset] calendar months after [baseMonth]'s month, using
/// [anchorDay] clamped to the target month's length.
///
/// Reuses [cycleOccurrence] with a valid 31-day anchor date (January 2000) so
/// the anchor day is never normalized away before clamping.
DateTime _monthlyOccurrenceDate(
  DateTime baseMonth,
  int monthOffset,
  int anchorDay,
) {
  final anchor = DateTime(2000, 1, anchorDay);
  final index =
      (baseMonth.year - anchor.year) * 12 +
      (baseMonth.month - anchor.month) +
      monthOffset;
  return cycleOccurrence(anchor, index);
}
