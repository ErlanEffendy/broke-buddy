import 'dart:math' as math;

import '../core/date_keys.dart';
import '../data/database.dart';
import 'period_math.dart';

/// Deterministic, read-only insight calculations over existing Drift rows.
///
/// All amounts are integer rupiah. Calendar dates are local `yyyy-MM-dd` keys
/// and date-only comparisons are performed on calendar days (not elapsed
/// hours) so daylight-saving transitions cannot shift day counts.
///
/// None of these functions read the new reminder/debt scheduling columns on
/// `Debt`; callers build reminder inputs separately.

String _todayKey(DateTime date) => dateKey(dateOnly(date));

/// Whole calendar days from [from] to [to] (negative when [to] is earlier).
int _calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

bool _isLiveExpense(LedgerEntry entry) =>
    entry.kind == 'expense' && entry.deletedAt == null;

bool _isLiveCashflow(LedgerEntry entry) =>
    entry.deletedAt == null &&
    (entry.kind == 'expense' || entry.kind == 'income');

/// Whether [a] is "later" than [b] for choosing a deterministic period when
/// malformed/overlapping data covers the same day.
bool _isLaterPeriod(GroupPeriod a, GroupPeriod b) {
  final byStart = a.startDate.compareTo(b.startDate);
  if (byStart != 0) return byStart > 0;
  final byEnd = a.endDate.compareTo(b.endDate);
  if (byEnd != 0) return byEnd > 0;
  return a.id.compareTo(b.id) < 0;
}

/// Picks the budgeted period of [groupId] covering [todayKey]. If more than
/// one period covers the day, the latest `startDate` wins (then `endDate`,
/// then smallest `id`).
GroupPeriod? _currentBudgetedPeriod(
  String groupId,
  List<GroupPeriod> periods,
  String todayKey,
) {
  GroupPeriod? best;
  for (final period in periods) {
    if (period.groupId != groupId) continue;
    if (period.budgetAmount == null) continue;
    if (todayKey.compareTo(period.startDate) < 0 ||
        todayKey.compareTo(period.endDate) > 0) {
      continue;
    }
    if (best == null || _isLaterPeriod(period, best)) {
      best = period;
    }
  }
  return best;
}

/// Sum of non-deleted expense entries for [groupId] whose `occurredOn` falls
/// inside the inclusive calendar range [startDate]..[endDate].
///
/// Uses `occurredOn` (not `periodId`) so backfilled or moved entries count
/// against the period in which they actually occurred.
int _spentInRange({
  required List<LedgerEntry> entries,
  required String groupId,
  required String startDate,
  required String endDate,
}) {
  var total = 0;
  for (final entry in entries) {
    if (!_isLiveExpense(entry)) continue;
    if (entry.groupId != groupId) continue;
    if (!keyInRange(entry.occurredOn, startDate, endDate)) continue;
    total += entry.amount;
  }
  return total;
}

/// Largest expense by amount, breaking ties with the smallest entry id.
LedgerEntry? _biggestExpense(Iterable<LedgerEntry> expenses) {
  LedgerEntry? best;
  for (final entry in expenses) {
    if (best == null) {
      best = entry;
      continue;
    }
    if (entry.amount > best.amount) {
      best = entry;
    } else if (entry.amount == best.amount &&
        entry.id.compareTo(best.id) < 0) {
      best = entry;
    }
  }
  return best;
}

// ---------------------------------------------------------------------------
// 1. Safe-to-spend
// ---------------------------------------------------------------------------

/// Per-group spending allowance for the rest of the current period.
class GroupSafeToSpend {
  final String groupId;

  /// Budget of the current period.
  final int budget;

  /// Non-deleted expenses in the current period.
  final int spent;

  /// `max(0, budget - spent)`.
  final int remaining;

  /// Inclusive days from today through the period end (>= 1 for a current
  /// period).
  final int daysLeft;

  /// `remaining ~/ daysLeft` (floored whole rupiah).
  final int dailyAmount;

  /// True when [spent] is strictly greater than [budget].
  final bool overspent;

  const GroupSafeToSpend({
    required this.groupId,
    required this.budget,
    required this.spent,
    required this.remaining,
    required this.daysLeft,
    required this.dailyAmount,
    required this.overspent,
  });
}

/// Aggregated safe-to-spend across active, budgeted groups.
class SafeToSpendSummary {
  /// Sum of [GroupSafeToSpend.dailyAmount] across [groups].
  final int totalDaily;

  /// Number of active groups whose current period has a non-null budget.
  final int budgetedGroupCount;

  /// Number of those groups currently over budget.
  final int overspentGroupCount;

  /// Per-group entries, sorted by `dailyAmount` descending then `groupId`
  /// ascending.
  final List<GroupSafeToSpend> groups;

  const SafeToSpendSummary({
    required this.totalDaily,
    required this.budgetedGroupCount,
    required this.overspentGroupCount,
    required this.groups,
  });

  bool get hasBudgetedGroups => groups.isNotEmpty;
}

/// Computes safe-to-spend for every active group with a budgeted period
/// covering [today].
///
/// Rules:
/// - Archived groups, unbudgeted current periods and groups without a period
///   covering today are excluded.
/// - Spending counts non-deleted `expense` entries for the group with
///   `occurredOn` inside the current period's inclusive start/end range.
/// - `remaining = max(0, budget - spent)`, `dailyAmount = remaining ~/ daysLeft`
///   and `overspent = spent > budget`. A zero budget with no spending yields
///   `dailyAmount == 0` and `overspent == false`.
/// - The combined total is the sum of floored per-group daily amounts.
SafeToSpendSummary computeSafeToSpend({
  required List<ExpenseGroup> groups,
  required List<GroupPeriod> periods,
  required List<LedgerEntry> entries,
  required DateTime today,
}) {
  final todayDate = dateOnly(today);
  final todayKey = _todayKey(todayDate);
  final rows = <GroupSafeToSpend>[];

  for (final group in groups) {
    if (group.archivedAt != null) continue;
    final period = _currentBudgetedPeriod(group.id, periods, todayKey);
    if (period == null) continue;
    final budget = period.budgetAmount!;
    final spent = _spentInRange(
      entries: entries,
      groupId: group.id,
      startDate: period.startDate,
      endDate: period.endDate,
    );
    final remaining = math.max(0, budget - spent);
    final rawDaysLeft = remainingDaysInPeriod(period.endDate, todayKey);
    final daysLeft = rawDaysLeft < 1 ? 1 : rawDaysLeft;
    final dailyAmount = remaining ~/ daysLeft;
    rows.add(
      GroupSafeToSpend(
        groupId: group.id,
        budget: budget,
        spent: spent,
        remaining: remaining,
        daysLeft: daysLeft,
        dailyAmount: dailyAmount,
        overspent: spent > budget,
      ),
    );
  }

  rows.sort((a, b) {
    final byDaily = b.dailyAmount.compareTo(a.dailyAmount);
    if (byDaily != 0) return byDaily;
    return a.groupId.compareTo(b.groupId);
  });

  var totalDaily = 0;
  var overspentGroupCount = 0;
  for (final row in rows) {
    totalDaily += row.dailyAmount;
    if (row.overspent) overspentGroupCount++;
  }

  return SafeToSpendSummary(
    totalDaily: totalDaily,
    budgetedGroupCount: rows.length,
    overspentGroupCount: overspentGroupCount,
    groups: List.unmodifiable(rows),
  );
}

// ---------------------------------------------------------------------------
// 2. Burn-rate forecast
// ---------------------------------------------------------------------------

/// Burn-rate projection for one active group's current budgeted period.
class PeriodForecast {
  final String groupId;
  final String periodId;
  final int budget;
  final int spent;

  /// Inclusive days from period start through today, clamped to
  /// `1..totalDays`.
  final int elapsedDays;
  final int totalDays;

  /// `spent / elapsedDays`.
  final double averageDaily;

  /// `(averageDaily * totalDays).round()`.
  final int projectedSpend;

  /// `budget - projectedSpend` (may be negative).
  final int projectedRemaining;

  /// True when `spent > budget`.
  final bool overspentNow;

  /// True when not already overspent and `projectedSpend <= budget`.
  final bool onTrack;

  /// Projected date key on which cumulative spending exceeds the budget.
  ///
  /// Computed as follows when not already overspent, the projection exceeds
  /// the budget and `averageDaily > 0`:
  /// `k = floor((budget - spent) / averageDaily) + 1`, then
  /// `runsOutOn = today + k days`. Only set when that date is on or before
  /// `period.endDate`; otherwise (or if not projected to exceed, or average
  /// daily is zero) it is null. When `spent == budget` and average daily is
  /// positive, `k == 1` (tomorrow).
  final String? runsOutOn;

  const PeriodForecast({
    required this.groupId,
    required this.periodId,
    required this.budget,
    required this.spent,
    required this.elapsedDays,
    required this.totalDays,
    required this.averageDaily,
    required this.projectedSpend,
    required this.projectedRemaining,
    required this.overspentNow,
    required this.onTrack,
    required this.runsOutOn,
  });
}

/// Computes burn-rate forecasts for every active group's budgeted period
/// covering [today].
///
/// Results are sorted by `groupId` ascending for deterministic output.
List<PeriodForecast> computeForecasts({
  required List<ExpenseGroup> groups,
  required List<GroupPeriod> periods,
  required List<LedgerEntry> entries,
  required DateTime today,
}) {
  final todayDate = dateOnly(today);
  final todayKey = _todayKey(todayDate);
  final forecasts = <PeriodForecast>[];

  for (final group in groups) {
    if (group.archivedAt != null) continue;
    final period = _currentBudgetedPeriod(group.id, periods, todayKey);
    if (period == null) continue;

    final start = parseDateKey(period.startDate);
    final end = parseDateKey(period.endDate);
    final totalDays = _calendarDaysBetween(start, end) + 1;
    if (totalDays <= 0) continue;

    final rawElapsed = _calendarDaysBetween(start, todayDate) + 1;
    final elapsedDays = rawElapsed < 1
        ? 1
        : (rawElapsed > totalDays ? totalDays : rawElapsed);
    final budget = period.budgetAmount!;
    final spent = _spentInRange(
      entries: entries,
      groupId: group.id,
      startDate: period.startDate,
      endDate: period.endDate,
    );

    final averageDaily = spent / elapsedDays;
    final projectedSpend = (averageDaily * totalDays).round();
    final projectedRemaining = budget - projectedSpend;
    final overspentNow = spent > budget;
    final onTrack = !overspentNow && projectedSpend <= budget;

    String? runsOutOn;
    if (!overspentNow && projectedSpend > budget && averageDaily > 0) {
      final k = ((budget - spent) / averageDaily).floor() + 1;
      final candidate = addDays(todayDate, k);
      final candidateKey = dateKey(candidate);
      if (candidateKey.compareTo(period.endDate) <= 0) {
        runsOutOn = candidateKey;
      }
    }

    forecasts.add(
      PeriodForecast(
        groupId: group.id,
        periodId: period.id,
        budget: budget,
        spent: spent,
        elapsedDays: elapsedDays,
        totalDays: totalDays,
        averageDaily: averageDaily,
        projectedSpend: projectedSpend,
        projectedRemaining: projectedRemaining,
        overspentNow: overspentNow,
        onTrack: onTrack,
        runsOutOn: runsOutOn,
      ),
    );
  }

  forecasts.sort((a, b) => a.groupId.compareTo(b.groupId));
  return forecasts;
}

// ---------------------------------------------------------------------------
// 3. Period recap
// ---------------------------------------------------------------------------

/// End-of-period (or in-progress) recap for one group period.
class PeriodRecap {
  final String groupId;
  final String periodId;
  final String startDate;
  final String endDate;
  final int spent;

  /// The period's budget, or null when it has none.
  final int? budget;

  /// Spending in the immediately preceding period of the same group, or null
  /// when no earlier period exists.
  final int? previousSpent;

  /// `spent - previousSpent`, or null when [previousSpent] is null.
  final int? deltaFromPrevious;

  /// Count of non-deleted expense entries in this period.
  final int transactionCount;

  /// Largest expense entry by amount (ties: smallest id), or null when there
  /// are no expenses.
  final LedgerEntry? biggestExpense;

  /// Zero-spend days within the elapsed part of the period.
  ///
  /// For completed periods (`endDate < today`) the whole period is counted.
  /// For active periods, days from `startDate` through today are counted.
  /// A period that starts after today yields 0.
  final int noSpendDays;

  /// `budget - spent` when [budget] is non-null (may be negative).
  final int? remainingBudget;

  /// True when a budget exists and `spent > budget`.
  final bool overBudget;

  const PeriodRecap({
    required this.groupId,
    required this.periodId,
    required this.startDate,
    required this.endDate,
    required this.spent,
    required this.budget,
    required this.previousSpent,
    required this.deltaFromPrevious,
    required this.transactionCount,
    required this.biggestExpense,
    required this.noSpendDays,
    required this.remainingBudget,
    required this.overBudget,
  });
}

/// Builds a recap for [period] of [group].
///
/// The previous period is the period for the same group (excluding [period]
/// itself) with the greatest `endDate` (then greatest `startDate`, then
/// smallest id) whose `endDate` is strictly before `period.startDate`. It need
/// not be contiguous. Only non-deleted `expense` entries for [group] with
/// `occurredOn` inside the period dates are counted.
PeriodRecap computePeriodRecap({
  required ExpenseGroup group,
  required GroupPeriod period,
  required List<GroupPeriod> allPeriodsForGroup,
  required List<LedgerEntry> entries,
  required DateTime today,
}) {
  final todayDate = dateOnly(today);
  final todayKey = _todayKey(todayDate);

  final periodExpenses = <LedgerEntry>[];
  var spent = 0;
  for (final entry in entries) {
    if (!_isLiveExpense(entry)) continue;
    if (entry.groupId != group.id) continue;
    if (!keyInRange(entry.occurredOn, period.startDate, period.endDate)) {
      continue;
    }
    periodExpenses.add(entry);
    spent += entry.amount;
  }

  GroupPeriod? previous;
  for (final candidate in allPeriodsForGroup) {
    if (candidate.id == period.id) continue;
    if (candidate.groupId != group.id) continue;
    if (candidate.endDate.compareTo(period.startDate) >= 0) continue;
    if (previous == null) {
      previous = candidate;
      continue;
    }
    final byEnd = candidate.endDate.compareTo(previous.endDate);
    if (byEnd > 0) {
      previous = candidate;
    } else if (byEnd == 0) {
      final byStart = candidate.startDate.compareTo(previous.startDate);
      if (byStart > 0 ||
          (byStart == 0 && candidate.id.compareTo(previous.id) < 0)) {
        previous = candidate;
      }
    }
  }

  int? previousSpent;
  if (previous != null) {
    previousSpent = _spentInRange(
      entries: entries,
      groupId: group.id,
      startDate: previous.startDate,
      endDate: previous.endDate,
    );
  }

  final effectiveEndKey =
      period.endDate.compareTo(todayKey) <= 0 ? period.endDate : todayKey;
  var noSpendDays = 0;
  if (period.startDate.compareTo(effectiveEndKey) <= 0) {
    final elapsed =
        _calendarDaysBetween(
          parseDateKey(period.startDate),
          parseDateKey(effectiveEndKey),
        ) +
        1;
    final spendDays = <String>{};
    for (final entry in periodExpenses) {
      if (entry.occurredOn.compareTo(effectiveEndKey) <= 0) {
        spendDays.add(entry.occurredOn);
      }
    }
    noSpendDays = elapsed - spendDays.length;
    if (noSpendDays < 0) noSpendDays = 0;
  }

  final budget = period.budgetAmount;
  return PeriodRecap(
    groupId: group.id,
    periodId: period.id,
    startDate: period.startDate,
    endDate: period.endDate,
    spent: spent,
    budget: budget,
    previousSpent: previousSpent,
    deltaFromPrevious: previousSpent == null ? null : spent - previousSpent,
    transactionCount: periodExpenses.length,
    biggestExpense: _biggestExpense(periodExpenses),
    noSpendDays: noSpendDays,
    remainingBudget: budget == null ? null : budget - spent,
    overBudget: budget != null && spent > budget,
  );
}

// ---------------------------------------------------------------------------
// 4. Weekly recap
// ---------------------------------------------------------------------------

/// Monday `yyyy-MM-dd` date key of the week containing [date].
String weekStartKey(DateTime date) {
  final day = dateOnly(date);
  final monday = addDays(day, -(day.weekday - DateTime.monday));
  return dateKey(monday);
}

/// Monday `yyyy-MM-dd` date key of the week before the one containing [date].
String previousWeekStartKey(DateTime date) {
  final day = dateOnly(date);
  final monday = addDays(day, -(day.weekday - DateTime.monday));
  return dateKey(addDays(monday, -7));
}

/// Monday-to-Sunday spending recap.
class WeeklyRecap {
  /// Monday `yyyy-MM-dd`.
  final String weekStart;

  /// Sunday `yyyy-MM-dd`.
  final String weekEnd;
  final int spent;
  final int income;

  /// `income - spent`.
  final int net;

  /// Number of non-deleted expense + income entries in the week.
  final int transactionCount;

  /// Days in the Monday-Sunday week with no expense (income does not count as
  /// spending).
  final int noSpendDays;

  /// Largest expense entry by amount (ties: smallest id), or null.
  final LedgerEntry? biggestExpense;

  /// Group with the highest expense total in the week (ties: smallest
  /// `groupId`). Null when there are no group-attributed expenses.
  final String? topGroupId;
  final int topGroupSpent;

  /// Monday of the previous week (always populated).
  final String? previousWeekStart;

  /// Total expenses in the previous week (0 when it had none).
  final int? previousSpent;

  /// `spent - previousSpent` (always populated).
  final int? deltaFromPrevious;

  const WeeklyRecap({
    required this.weekStart,
    required this.weekEnd,
    required this.spent,
    required this.income,
    required this.net,
    required this.transactionCount,
    required this.noSpendDays,
    required this.biggestExpense,
    required this.topGroupId,
    required this.topGroupSpent,
    required this.previousWeekStart,
    required this.previousSpent,
    required this.deltaFromPrevious,
  });
}

/// Computes the Monday-Sunday recap for the week containing [anchorDate].
///
/// Only non-deleted ledger entries with `kind` `expense` or `income` are
/// counted; debt kinds are excluded. The previous week is always the calendar
/// week immediately before (baseline 0 when it has no expenses), so
/// [WeeklyRecap.previousSpent] and [WeeklyRecap.deltaFromPrevious] are always
/// populated even for far-past weeks. Expense entries without a `groupId` do
/// not participate in the top-group calculation.
WeeklyRecap computeWeeklyRecap({
  required List<LedgerEntry> entries,
  required DateTime anchorDate,
}) {
  final startKey = weekStartKey(anchorDate);
  final startDate = parseDateKey(startKey);
  final endKey = dateKey(addDays(startDate, 6));
  final prevStartKey = dateKey(addDays(startDate, -7));
  final prevEndKey = dateKey(addDays(startDate, -1));

  final weekExpenses = <LedgerEntry>[];
  final spendDays = <String>{};
  final groupTotals = <String, int>{};
  var spent = 0;
  var income = 0;
  var transactionCount = 0;
  var previousSpent = 0;

  for (final entry in entries) {
    if (!_isLiveCashflow(entry)) continue;
    if (keyInRange(entry.occurredOn, prevStartKey, prevEndKey)) {
      if (entry.kind == 'expense') previousSpent += entry.amount;
      continue;
    }
    if (!keyInRange(entry.occurredOn, startKey, endKey)) continue;
    transactionCount++;
    if (entry.kind == 'expense') {
      spent += entry.amount;
      spendDays.add(entry.occurredOn);
      weekExpenses.add(entry);
      final groupId = entry.groupId;
      if (groupId != null) {
        groupTotals[groupId] = (groupTotals[groupId] ?? 0) + entry.amount;
      }
    } else {
      income += entry.amount;
    }
  }

  String? topGroupId;
  var topGroupSpent = 0;
  for (final entry in groupTotals.entries) {
    if (topGroupId == null ||
        entry.value > topGroupSpent ||
        (entry.value == topGroupSpent && entry.key.compareTo(topGroupId) < 0)) {
      topGroupId = entry.key;
      topGroupSpent = entry.value;
    }
  }

  final noSpendDays = math.max(0, 7 - spendDays.length);
  return WeeklyRecap(
    weekStart: startKey,
    weekEnd: endKey,
    spent: spent,
    income: income,
    net: income - spent,
    transactionCount: transactionCount,
    noSpendDays: noSpendDays,
    biggestExpense: _biggestExpense(weekExpenses),
    topGroupId: topGroupId,
    topGroupSpent: topGroupSpent,
    previousWeekStart: prevStartKey,
    previousSpent: previousSpent,
    deltaFromPrevious: spent - previousSpent,
  );
}

// ---------------------------------------------------------------------------
// 5. Sinking fund suggestion
// ---------------------------------------------------------------------------

/// Monthly saving suggestion toward a goal.
class GoalSuggestion {
  /// `max(0, targetAmount - savedAmount)`.
  final int remaining;

  /// Whole "30-day months" left until the target date (at least 1 for future
  /// dates; 0 when due today or overdue); null when no (valid) target date.
  final int? monthsLeft;

  /// Suggested monthly amount. Null when no target date; 0 when nothing
  /// remains for a future date; for due-today/overdue goals it equals
  /// [remaining] (the full amount is due now).
  final int? monthlyAmount;

  /// Calendar days until the target date (0 when due today or overdue); null
  /// when no target date.
  final int? daysLeft;

  /// True when the target date is before today and [remaining] > 0.
  final bool overdue;

  const GoalSuggestion({
    required this.remaining,
    required this.monthsLeft,
    required this.monthlyAmount,
    required this.daysLeft,
    required this.overdue,
  });
}

/// Suggests a monthly sinking-fund amount for a savings goal.
///
/// Deterministic month approximation documented for the UI: future dates use
/// `monthsLeft = max(1, ceil(daysLeft / 30))` and
/// `monthlyAmount = ceil(remaining / monthsLeft)`. If the target date is today
/// or in the past, `monthsLeft = 0`, `monthlyAmount = remaining`, and
/// `daysLeft = 0`; [GoalSuggestion.overdue] is true only for a past date with
/// money still remaining. A null or invalid [targetDate] yields null
/// scheduling fields and `overdue == false`.
GoalSuggestion computeGoalSuggestion({
  required int targetAmount,
  required int savedAmount,
  required String? targetDate,
  required DateTime today,
}) {
  final rawRemaining = targetAmount - savedAmount;
  final remaining = rawRemaining > 0 ? rawRemaining : 0;

  if (targetDate == null || !isDateKeyValid(targetDate)) {
    return GoalSuggestion(
      remaining: remaining,
      monthsLeft: null,
      monthlyAmount: null,
      daysLeft: null,
      overdue: false,
    );
  }

  final todayDate = dateOnly(today);
  final target = parseDateKey(targetDate);
  final days = _calendarDaysBetween(todayDate, target);

  if (days <= 0) {
    return GoalSuggestion(
      remaining: remaining,
      monthsLeft: 0,
      monthlyAmount: remaining,
      daysLeft: 0,
      overdue: remaining > 0 && days < 0,
    );
  }

  final monthsLeft = math.max(1, (days + 29) ~/ 30);
  final monthlyAmount = remaining <= 0
      ? 0
      : (remaining + monthsLeft - 1) ~/ monthsLeft;
  return GoalSuggestion(
    remaining: remaining,
    monthsLeft: monthsLeft,
    monthlyAmount: monthlyAmount,
    daysLeft: days,
    overdue: false,
  );
}

// ---------------------------------------------------------------------------
// 6. Net debt series
// ---------------------------------------------------------------------------

/// Net debt position as of one date.
class NetDebtPoint {
  /// As-of date `yyyy-MM-dd` (month end for past months, today for the
  /// current month).
  final String date;

  /// Outstanding `i_owe` balance as of the end of [date].
  final int owed;

  /// Outstanding `owed_to_me` balance as of the end of [date].
  final int receivable;

  const NetDebtPoint({
    required this.date,
    required this.owed,
    required this.receivable,
  });

  /// Positive means net debt; negative means net receivable.
  int get net => owed - receivable;
}

/// Monthly net debt history ending with today's position.
class NetDebtSeries {
  /// Oldest to newest month points.
  final List<NetDebtPoint> points;
  final int owedNow;
  final int receivableNow;

  const NetDebtSeries({
    required this.points,
    required this.owedNow,
    required this.receivableNow,
  });

  int get netNow => owedNow - receivableNow;
}

int _debtDelta(DebtLedgerEntry entry) {
  switch (entry.kind) {
    case 'borrow':
    case 'lend':
      return entry.amount;
    default:
      return -entry.amount;
  }
}

/// Builds a monthly net-debt series ending in the current month.
///
/// The list has [months] points (default 6, clamped to at least 1), oldest
/// first: prior months use their last calendar day as the as-of date and the
/// current month uses [today]. For each as-of date, every debt's balance is
/// the sum of its ledger deltas (`borrow`/`lend` add, `repay`/`collect`
/// subtract) for entries with `occurredOn <= asOf`. Negative per-debt balances
/// are clamped to zero and unknown debt ids are ignored. `i_owe` balances sum
/// into `owed`; `owed_to_me` balances sum into `receivable`.
NetDebtSeries computeNetDebtSeries({
  required List<Debt> debts,
  required List<DebtLedgerEntry> debtEntries,
  required DateTime today,
  int months = 6,
}) {
  final count = months < 1 ? 1 : months;
  final todayDate = dateOnly(today);

  final entriesByDebt = <String, List<DebtLedgerEntry>>{};
  for (final entry in debtEntries) {
    entriesByDebt.putIfAbsent(entry.debtId, () => []).add(entry);
  }

  final points = <NetDebtPoint>[];
  for (var offset = count - 1; offset >= 0; offset--) {
    final DateTime asOf;
    if (offset == 0) {
      asOf = todayDate;
    } else {
      final monthStart = DateTime(todayDate.year, todayDate.month - offset, 1);
      asOf = DateTime(monthStart.year, monthStart.month + 1, 0);
    }
    final asOfKey = dateKey(asOf);

    var owed = 0;
    var receivable = 0;
    for (final debt in debts) {
      final entries = entriesByDebt[debt.id];
      if (entries == null) continue;
      var balance = 0;
      for (final entry in entries) {
        if (entry.occurredOn.compareTo(asOfKey) > 0) continue;
        balance += _debtDelta(entry);
      }
      if (balance <= 0) continue;
      if (debt.direction == 'i_owe') {
        owed += balance;
      } else if (debt.direction == 'owed_to_me') {
        receivable += balance;
      }
    }
    points.add(
      NetDebtPoint(date: asOfKey, owed: owed, receivable: receivable),
    );
  }

  final last = points.last;
  return NetDebtSeries(
    points: List.unmodifiable(points),
    owedNow: last.owed,
    receivableNow: last.receivable,
  );
}
