import '../core/date_keys.dart';

/// Pure debt-plan scheduling math (no database or Flutter dependencies).
///
/// Dates are local calendar date keys (`yyyy-MM-dd`) compared as calendar
/// days, never as elapsed hours, so daylight-saving transitions cannot shift
/// day counts.

/// How a debt's due date relates to today.
enum DebtDueState {
  /// No due date is set, or the stored key is invalid.
  none,

  /// The due date is after today.
  upcoming,

  /// The due date is today.
  today,

  /// The due date is before today.
  overdue,
}

class DebtDueInfo {
  /// Relative state of the due date.
  final DebtDueState state;

  /// Whole calendar days from today to the due date: positive upcoming, `0`
  /// today, negative overdue days. Null when [state] is [DebtDueState.none].
  final int? daysUntil;

  const DebtDueInfo(this.state, this.daysUntil);
}

int _calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// Classifies [dueOn] relative to [today].
///
/// A null or invalid [dueOn] yields [DebtDueState.none] with a null
/// `daysUntil`.
DebtDueInfo debtDueInfo({required String? dueOn, required DateTime today}) {
  if (dueOn == null || !isDateKeyValid(dueOn)) {
    return const DebtDueInfo(DebtDueState.none, null);
  }
  final todayDate = dateOnly(today);
  final dueDate = parseDateKey(dueOn);
  final daysUntil = _calendarDaysBetween(todayDate, dueDate);
  if (daysUntil > 0) {
    return DebtDueInfo(DebtDueState.upcoming, daysUntil);
  }
  if (daysUntil == 0) {
    return const DebtDueInfo(DebtDueState.today, 0);
  }
  return DebtDueInfo(DebtDueState.overdue, daysUntil);
}

/// Upper bound on how many monthly steps one settlement can advance a due
/// date, so malformed far-past plans cannot loop unboundedly.
const int _maxAdvanceMonths = 60;

/// The [anchor] date shifted by [months] calendar months, clamping the day to
/// the last day of shorter months.
///
/// The anchor day is preserved across multi-month jumps within one call
/// (e.g. Jan 31 + 2 months = Mar 31), while the clamped result of a previous
/// call becomes the new anchor on the next call (Feb 28 + 1 month = Mar 28).
DateTime _addMonthsClamped(DateTime anchor, int months) {
  final totalMonths = anchor.year * 12 + (anchor.month - 1) + months;
  final year = totalMonths ~/ 12;
  final month = totalMonths % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = anchor.day < lastDay ? anchor.day : lastDay;
  return DateTime(year, month, day);
}

/// Advances a debt's due date after a settlement for installment plans.
///
/// Returns the new `yyyy-MM-dd` due date, or [dueOn] unchanged when:
/// - [dueOn] is not a valid date key;
/// - [remainingAfter] is `<= 0` (a settled plan is inactive);
/// - [installmentAmount] is null or `<= 0` (no installment plan);
/// - the payment is neither a full installment ([paidAmount] >=
///   [installmentAmount]) nor made on/after the due date ([settledOn] >=
///   [dueOn]).
///
/// Otherwise the due date advances by at least one calendar month, even when a
/// full installment is paid early. It keeps advancing (up to
/// [_maxAdvanceMonths] steps) while the new due date is still on or before
/// [settledOn], so overdue catch-up skips every elapsed due month. The
/// original day-of-month is kept as the anchor within the call with month-end
/// clamping. Once settled ([remainingAfter] `<= 0`) a later call returns the
/// due date unchanged.
String advanceDebtDueOn({
  required String dueOn,
  int? installmentAmount,
  required int remainingAfter,
  required int paidAmount,
  required String settledOn,
}) {
  if (!isDateKeyValid(dueOn)) return dueOn;
  if (remainingAfter <= 0) return dueOn;
  if (installmentAmount == null || installmentAmount <= 0) return dueOn;

  final paidFullInstallment = paidAmount >= installmentAmount;
  final onOrAfterDue = settledOn.compareTo(dueOn) >= 0;
  if (!paidFullInstallment && !onOrAfterDue) return dueOn;

  final anchor = parseDateKey(dueOn);
  var months = 1;
  var candidateKey = dateKey(_addMonthsClamped(anchor, months));
  while (months < _maxAdvanceMonths && candidateKey.compareTo(settledOn) <= 0) {
    months++;
    candidateKey = dateKey(_addMonthsClamped(anchor, months));
  }
  return candidateKey;
}
