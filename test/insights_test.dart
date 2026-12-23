import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/domain/insights.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _stamp = DateTime(2026, 1, 1);

ExpenseGroup _group(String id, {bool archived = false}) => ExpenseGroup(
  id: id,
  name: id,
  emoji: '',
  colorValue: 0,
  scheduleType: 'monthly',
  cycleStartDate: null,
  iconKey: null,
  sortOrder: 0,
  archivedAt: archived ? DateTime(2026, 1, 2) : null,
  createdAt: _stamp,
  updatedAt: _stamp,
);

GroupPeriod _period(
  String id,
  String groupId,
  String startDate,
  String endDate, {
  int? budget,
}) => GroupPeriod(
  id: id,
  groupId: groupId,
  startDate: startDate,
  endDate: endDate,
  budgetAmount: budget,
  isTransition: false,
  createdAt: _stamp,
  updatedAt: _stamp,
);

LedgerEntry _entry(
  String id,
  String kind,
  int amount,
  String occurredOn, {
  String? groupId,
  String? periodId,
  DateTime? deletedAt,
}) => LedgerEntry(
  id: id,
  kind: kind,
  amount: amount,
  groupId: groupId,
  periodId: periodId,
  occurredOn: occurredOn,
  note: '',
  source: 'form',
  sourceChatId: null,
  createdAt: _stamp,
  updatedAt: _stamp,
  deletedAt: deletedAt,
);

Debt _debt(String id, String direction) => Debt(
  id: id,
  personId: 'person_$id',
  direction: direction,
  openedOn: '2026-07-01',
  note: '',
  createdAt: _stamp,
  updatedAt: _stamp,
);

DebtLedgerEntry _debtEntry(
  String id,
  String debtId,
  String kind,
  int amount,
  String occurredOn,
) => DebtLedgerEntry(
  id: id,
  kind: kind,
  debtId: debtId,
  amount: amount,
  occurredOn: occurredOn,
  note: '',
  expenseId: null,
  orderKey: 0,
  createdAt: _stamp,
);

void main() {
  group('computeSafeToSpend', () {
    test('floors daily amounts, excludes non-budgeted/archived/future', () {
      final today = DateTime(2026, 12, 10);
      final groups = [
        _group('food'),
        _group('transport'),
        _group('zero'),
        _group('nobudget'),
        _group('archived', archived: true),
        _group('future'),
      ];
      final periods = [
        _period('p_food', 'food', '2026-12-01', '2026-12-31', budget: 310000),
        _period(
          'p_transport',
          'transport',
          '2026-12-01',
          '2026-12-31',
          budget: 100000,
        ),
        _period('p_zero', 'zero', '2026-12-01', '2026-12-31', budget: 0),
        _period('p_nobudget', 'nobudget', '2026-12-01', '2026-12-31'),
        _period(
          'p_archived',
          'archived',
          '2026-12-01',
          '2026-12-31',
          budget: 500000,
        ),
        _period(
          'p_future',
          'future',
          '2027-01-01',
          '2027-01-31',
          budget: 500000,
        ),
      ];
      final entries = [
        _entry('f1', 'expense', 100000, '2026-12-05', groupId: 'food', periodId: 'p_food'),
        _entry('f2', 'expense', 50000, '2026-12-10', groupId: 'food', periodId: 'p_food'),
        // Restored/edited entry pointing at another period still counts by date.
        _entry('f3', 'expense', 70000, '2026-12-07', groupId: 'food', periodId: 'legacy'),
        _entry('f4', 'expense', 999999, '2026-12-05', groupId: 'food', periodId: 'p_food', deletedAt: _stamp),
        _entry('f5', 'income', 20000, '2026-12-05', groupId: 'food', periodId: 'p_food'),
        _entry('f6', 'expense', 30000, '2026-11-30', groupId: 'food', periodId: 'p_food'),
        _entry('f7', 'expense', 40000, '2027-01-01', groupId: 'food', periodId: 'p_food'),
        _entry('t1', 'expense', 120000, '2026-12-03', groupId: 'transport'),
        _entry('o1', 'expense', 25000, '2026-12-06', groupId: 'zero'),
      ];

      final summary = computeSafeToSpend(
        groups: groups,
        periods: periods,
        entries: entries,
        today: today,
      );

      expect(summary.hasBudgetedGroups, isTrue);
      expect(summary.budgetedGroupCount, 3);
      expect(summary.overspentGroupCount, 2);
      expect(summary.groups.map((g) => g.groupId), ['food', 'transport', 'zero']);
      expect(summary.totalDaily, 4090);

      final food = summary.groups.first;
      expect(food.budget, 310000);
      expect(food.spent, 220000);
      expect(food.remaining, 90000);
      expect(food.daysLeft, 22);
      expect(food.dailyAmount, 4090);
      expect(food.overspent, isFalse);

      final transport = summary.groups[1];
      expect(transport.spent, 120000);
      expect(transport.remaining, 0);
      expect(transport.daysLeft, 22);
      expect(transport.dailyAmount, 0);
      expect(transport.overspent, isTrue);

      // Budget 0 with any spending is overspent (zero spend is covered below).
      final zero = summary.groups[2];
      expect(zero.budget, 0);
      expect(zero.spent, 25000);
      expect(zero.remaining, 0);
      expect(zero.dailyAmount, 0);
      expect(zero.overspent, isTrue);
    });

    test('zero budget with zero spend is not overspent', () {
      final summary = computeSafeToSpend(
        groups: [_group('free')],
        periods: [
          _period('p', 'free', '2026-12-01', '2026-12-31', budget: 0),
        ],
        entries: const [],
        today: DateTime(2026, 12, 10),
      );
      expect(summary.groups, hasLength(1));
      final row = summary.groups.single;
      expect(row.budget, 0);
      expect(row.spent, 0);
      expect(row.remaining, 0);
      expect(row.dailyAmount, 0);
      expect(row.overspent, isFalse);
      expect(summary.overspentGroupCount, 0);
    });

    test('last day of period uses one remaining day; spent == budget is not overspent', () {
      final summary = computeSafeToSpend(
        groups: [_group('exact'), _group('leftover')],
        periods: [
          _period('p_exact', 'exact', '2026-12-01', '2026-12-31', budget: 50000),
          _period('p_leftover', 'leftover', '2026-12-01', '2026-12-31', budget: 10000),
        ],
        entries: [
          _entry('e1', 'expense', 50000, '2026-12-20', groupId: 'exact'),
          _entry('e2', 'expense', 3000, '2026-12-21', groupId: 'leftover'),
        ],
        today: DateTime(2026, 12, 31),
      );
      expect(summary.groups.map((g) => g.groupId), ['leftover', 'exact']);
      final exact = summary.groups[1];
      expect(exact.daysLeft, 1);
      expect(exact.remaining, 0);
      expect(exact.dailyAmount, 0);
      expect(exact.overspent, isFalse);
      final leftover = summary.groups[0];
      expect(leftover.daysLeft, 1);
      expect(leftover.remaining, 7000);
      expect(leftover.dailyAmount, 7000);
      expect(summary.totalDaily, 7000);
    });

    test('empty inputs return an empty summary', () {
      final summary = computeSafeToSpend(
        groups: const [],
        periods: const [],
        entries: const [],
        today: DateTime(2026, 12, 10),
      );
      expect(summary.totalDaily, 0);
      expect(summary.budgetedGroupCount, 0);
      expect(summary.overspentGroupCount, 0);
      expect(summary.groups, isEmpty);
      expect(summary.hasBudgetedGroups, isFalse);
    });
  });

  group('computeForecasts', () {
    test('projects spend and finds the projected run-out date', () {
      final today = DateTime(2026, 12, 10);
      final groups = [
        _group('onpace'),
        _group('burn'),
        _group('atbudget'),
        _group('over'),
        _group('zero'),
        _group('nobudget'),
        _group('archived', archived: true),
        _group('outside'),
      ];
      final periods = [
        _period('p_onpace', 'onpace', '2026-12-01', '2026-12-31', budget: 310000),
        _period('p_burn', 'burn', '2026-12-01', '2026-12-31', budget: 100000),
        _period('p_atbudget', 'atbudget', '2026-12-01', '2026-12-31', budget: 50000),
        _period('p_over', 'over', '2026-12-01', '2026-12-31', budget: 50000),
        _period('p_zero', 'zero', '2026-12-01', '2026-12-31', budget: 100000),
        _period('p_nobudget', 'nobudget', '2026-12-01', '2026-12-31'),
        _period('p_archived', 'archived', '2026-12-01', '2026-12-31', budget: 100000),
        _period('p_outside', 'outside', '2027-01-01', '2027-01-31', budget: 100000),
      ];
      final entries = [
        _entry('a1', 'expense', 60000, '2026-12-05', groupId: 'onpace'),
        _entry('a2', 'expense', 40000, '2026-12-09', groupId: 'onpace'),
        _entry('a3', 'expense', 88888, '2026-12-09', groupId: 'onpace', deletedAt: _stamp),
        _entry('a4', 'income', 99999, '2026-12-09', groupId: 'onpace'),
        _entry('b1', 'expense', 50000, '2026-12-05', groupId: 'burn'),
        _entry('c1', 'expense', 20000, '2026-12-02', groupId: 'atbudget'),
        _entry('c2', 'expense', 30000, '2026-12-05', groupId: 'atbudget'),
        _entry('d1', 'expense', 60000, '2026-12-05', groupId: 'over'),
        _entry('arch', 'expense', 50000, '2026-12-05', groupId: 'archived'),
        _entry('out', 'expense', 50000, '2027-01-05', groupId: 'outside'),
      ];

      final forecasts = computeForecasts(
        groups: groups,
        periods: periods,
        entries: entries,
        today: today,
      );

      expect(
        forecasts.map((f) => f.groupId),
        ['atbudget', 'burn', 'onpace', 'over', 'zero'],
      );

      final atBudget = forecasts[0];
      expect(atBudget.periodId, 'p_atbudget');
      expect(atBudget.budget, 50000);
      expect(atBudget.spent, 50000);
      expect(atBudget.elapsedDays, 10);
      expect(atBudget.totalDays, 31);
      expect(atBudget.averageDaily, 5000);
      expect(atBudget.projectedSpend, 155000);
      expect(atBudget.projectedRemaining, -105000);
      expect(atBudget.overspentNow, isFalse);
      expect(atBudget.onTrack, isFalse);
      // spent == budget with positive burn: k = floor(0/5000) + 1 = 1 day.
      expect(atBudget.runsOutOn, '2026-12-11');

      final burn = forecasts[1];
      expect(burn.spent, 50000);
      expect(burn.averageDaily, 5000);
      expect(burn.projectedSpend, 155000);
      expect(burn.projectedRemaining, -55000);
      expect(burn.overspentNow, isFalse);
      expect(burn.onTrack, isFalse);
      // k = floor((100000 - 50000) / 5000) + 1 = 11 -> 2026-12-21.
      expect(burn.runsOutOn, '2026-12-21');

      final onPace = forecasts[2];
      expect(onPace.budget, 310000);
      expect(onPace.spent, 100000);
      expect(onPace.elapsedDays, 10);
      expect(onPace.totalDays, 31);
      expect(onPace.averageDaily, closeTo(10000, 0.000001));
      expect(onPace.projectedSpend, 310000);
      expect(onPace.projectedRemaining, 0);
      expect(onPace.overspentNow, isFalse);
      expect(onPace.onTrack, isTrue);
      expect(onPace.runsOutOn, isNull);

      final over = forecasts[3];
      expect(over.spent, 60000);
      expect(over.projectedSpend, 186000);
      expect(over.projectedRemaining, -136000);
      expect(over.overspentNow, isTrue);
      expect(over.onTrack, isFalse);
      expect(over.runsOutOn, isNull);

      final zero = forecasts[4];
      expect(zero.averageDaily, 0);
      expect(zero.projectedSpend, 0);
      expect(zero.projectedRemaining, 100000);
      expect(zero.overspentNow, isFalse);
      expect(zero.onTrack, isTrue);
      expect(zero.runsOutOn, isNull);
    });

    test('rounds projected spend and caps elapsed on the last day', () {
      final today = DateTime(2026, 12, 3);
      final forecasts = computeForecasts(
        groups: [_group('rounding')],
        periods: [
          _period('p', 'rounding', '2026-12-01', '2026-12-05', budget: 1000),
        ],
        entries: [
          _entry('e', 'expense', 100, '2026-12-02', groupId: 'rounding'),
        ],
        today: today,
      );
      final forecast = forecasts.single;
      expect(forecast.elapsedDays, 3);
      expect(forecast.totalDays, 5);
      expect(forecast.averageDaily, closeTo(100 / 3, 0.000001));
      expect(forecast.projectedSpend, 167);
      expect(forecast.projectedRemaining, 833);
      expect(forecast.onTrack, isTrue);
      expect(forecast.runsOutOn, isNull);

      final lastDay = computeForecasts(
        groups: [_group('last')],
        periods: [
          _period('p_last', 'last', '2026-12-01', '2026-12-31', budget: 100000),
        ],
        entries: [
          _entry('l1', 'expense', 100000, '2026-12-31', groupId: 'last'),
        ],
        today: DateTime(2026, 12, 31),
      ).single;
      expect(lastDay.elapsedDays, 31);
      expect(lastDay.totalDays, 31);
      expect(lastDay.projectedSpend, 100000);
      expect(lastDay.projectedRemaining, 0);
      expect(lastDay.overspentNow, isFalse);
      expect(lastDay.onTrack, isTrue);
      expect(lastDay.runsOutOn, isNull);
    });
  });

  group('computePeriodRecap', () {
    test('computes active-period recap with previous period and elapsed no-spend days', () {
      final today = DateTime(2026, 12, 15);
      final food = _group('food');
      final dec = _period('p_dec', 'food', '2026-12-01', '2026-12-31', budget: 300000);
      final periods = [
        _period('p_oct', 'food', '2026-10-01', '2026-10-31', budget: 100000),
        _period('p_nov', 'food', '2026-11-01', '2026-11-30', budget: 200000),
        dec,
        _period('p_jan', 'food', '2027-01-01', '2027-01-31', budget: 100000),
      ];
      final entries = [
        _entry('d1', 'expense', 100000, '2026-12-02', groupId: 'food'),
        _entry('d2', 'expense', 40000, '2026-12-02', groupId: 'food'),
        _entry('d3', 'expense', 80000, '2026-12-10', groupId: 'food'),
        // Future-dated entry inside the period still counts in spent/count.
        _entry('d4', 'expense', 25000, '2026-12-20', groupId: 'food'),
        _entry('d5', 'expense', 999999, '2026-12-05', groupId: 'food', deletedAt: _stamp),
        _entry('d6', 'expense', 50000, '2026-12-03', groupId: 'transport'),
        _entry('d7', 'income', 50000, '2026-12-06', groupId: 'food'),
        // Previous month entries.
        _entry('n1', 'expense', 50000, '2026-11-15', groupId: 'food'),
        _entry('n2', 'expense', 70000, '2026-11-20', groupId: 'food'),
        _entry('o1', 'expense', 90000, '2026-10-25', groupId: 'food'),
      ];

      final recap = computePeriodRecap(
        group: food,
        period: dec,
        allPeriodsForGroup: periods,
        entries: entries,
        today: today,
      );

      expect(recap.groupId, 'food');
      expect(recap.periodId, 'p_dec');
      expect(recap.startDate, '2026-12-01');
      expect(recap.endDate, '2026-12-31');
      expect(recap.spent, 245000);
      expect(recap.budget, 300000);
      expect(recap.previousSpent, 120000);
      expect(recap.deltaFromPrevious, 125000);
      expect(recap.transactionCount, 4);
      expect(recap.biggestExpense?.id, 'd1');
      expect(recap.biggestExpense?.amount, 100000);
      // Dec 1..15 elapsed = 15 days; spending days Dec 2 and Dec 10 = 2.
      expect(recap.noSpendDays, 13);
      expect(recap.remainingBudget, 55000);
      expect(recap.overBudget, isFalse);
    });

    test('completed period counts every day', () {
      final today = DateTime(2026, 12, 15);
      final food = _group('food');
      final nov = _period('p_nov', 'food', '2026-11-01', '2026-11-30', budget: 200000);
      final periods = [
        _period('p_oct', 'food', '2026-10-01', '2026-10-31', budget: 100000),
        nov,
      ];
      final entries = [
        _entry('n1', 'expense', 50000, '2026-11-15', groupId: 'food'),
        _entry('n2', 'expense', 70000, '2026-11-20', groupId: 'food'),
        _entry('o1', 'expense', 90000, '2026-10-25', groupId: 'food'),
      ];

      final recap = computePeriodRecap(
        group: food,
        period: nov,
        allPeriodsForGroup: periods,
        entries: entries,
        today: today,
      );

      expect(recap.spent, 120000);
      expect(recap.previousSpent, 90000);
      expect(recap.deltaFromPrevious, 30000);
      expect(recap.transactionCount, 2);
      expect(recap.noSpendDays, 28);
      expect(recap.remainingBudget, 80000);
      expect(recap.overBudget, isFalse);
    });

    test('future period yields zero elapsed no-spend days and no previous when none', () {
      final today = DateTime(2026, 12, 15);
      final travel = _group('travel');
      final jan = _period('p_jan', 'travel', '2027-01-01', '2027-01-31', budget: 100000);

      final recap = computePeriodRecap(
        group: travel,
        period: jan,
        allPeriodsForGroup: [jan],
        entries: const [],
        today: today,
      );

      expect(recap.spent, 0);
      expect(recap.previousSpent, isNull);
      expect(recap.deltaFromPrevious, isNull);
      expect(recap.transactionCount, 0);
      expect(recap.biggestExpense, isNull);
      expect(recap.noSpendDays, 0);
      expect(recap.remainingBudget, 100000);
      expect(recap.overBudget, isFalse);
    });

    test('unbudgeted and over-budget periods, tie-break on smallest entry id', () {
      final today = DateTime(2026, 12, 15);
      final travel = _group('travel');
      final noBudget = _period('p_nb', 'travel', '2026-12-01', '2026-12-15');
      final entries = [
        _entry('t2', 'expense', 60000, '2026-12-03', groupId: 'travel'),
        _entry('t1', 'expense', 60000, '2026-12-04', groupId: 'travel'),
      ];

      final unbudgeted = computePeriodRecap(
        group: travel,
        period: noBudget,
        allPeriodsForGroup: [noBudget],
        entries: entries,
        today: today,
      );
      expect(unbudgeted.spent, 120000);
      expect(unbudgeted.budget, isNull);
      expect(unbudgeted.remainingBudget, isNull);
      expect(unbudgeted.overBudget, isFalse);
      expect(unbudgeted.biggestExpense?.id, 't1');
      expect(unbudgeted.noSpendDays, 13);

      final budgeted = _period(
        'p_b',
        'travel',
        '2026-12-01',
        '2026-12-15',
        budget: 100000,
      );
      final over = computePeriodRecap(
        group: travel,
        period: budgeted,
        allPeriodsForGroup: [budgeted],
        entries: entries,
        today: today,
      );
      expect(over.remainingBudget, -20000);
      expect(over.overBudget, isTrue);
      expect(over.previousSpent, isNull);
      expect(over.deltaFromPrevious, isNull);
    });

    test('previous period may be non-contiguous', () {
      final today = DateTime(2026, 12, 15);
      final food = _group('food');
      final gapPrev = _period('p_prev', 'food', '2026-09-01', '2026-09-30', budget: 100000);
      final current = _period('p_cur', 'food', '2026-12-01', '2026-12-31', budget: 100000);
      final recap = computePeriodRecap(
        group: food,
        period: current,
        allPeriodsForGroup: [gapPrev, current],
        entries: [
          _entry('s1', 'expense', 45000, '2026-09-10', groupId: 'food'),
        ],
        today: today,
      );
      expect(recap.previousSpent, 45000);
      expect(recap.deltaFromPrevious, -45000);
      expect(recap.spent, 0);
    });
  });

  group('weekly recap', () {
    test('weekStartKey and previousWeekStartKey normalize to Monday', () {
      expect(weekStartKey(DateTime(2026, 12, 16)), '2026-12-14');
      expect(weekStartKey(DateTime(2026, 12, 14)), '2026-12-14');
      expect(weekStartKey(DateTime(2026, 12, 20)), '2026-12-14');
      expect(previousWeekStartKey(DateTime(2026, 12, 16)), '2026-12-07');
      expect(previousWeekStartKey(DateTime(2026, 12, 14)), '2026-12-07');
      expect(weekStartKey(DateTime(2027, 1, 1)), '2026-12-28');
      expect(previousWeekStartKey(DateTime(2027, 1, 1)), '2026-12-21');
    });

    test('aggregates the Monday-Sunday week and previous week baseline', () {
      final entries = [
        _entry('e1', 'expense', 70000, '2026-12-16', groupId: 'transport'),
        _entry('e2', 'expense', 70000, '2026-12-17', groupId: 'food'),
        _entry('e3', 'expense', 50000, '2026-12-14', groupId: 'food'),
        _entry('e4', 'expense', 30000, '2026-12-14', groupId: 'food'),
        _entry('e5', 'income', 500000, '2026-12-15'),
        _entry('e6', 'expense', 999999, '2026-12-15', groupId: 'food', deletedAt: _stamp),
        _entry('e7', 'expense', 40000, '2026-12-13', groupId: 'food'),
        _entry('e8', 'income', 10000, '2026-12-12'),
        _entry('e9', 'expense', 25000, '2026-12-21', groupId: 'food'),
        _entry('e10', 'debt_borrow', 100000, '2026-12-16'),
        _entry('e11', 'expense', 45000, '2026-12-09', groupId: 'transport'),
      ];

      final recap = computeWeeklyRecap(
        entries: entries,
        anchorDate: DateTime(2026, 12, 16),
      );

      expect(recap.weekStart, '2026-12-14');
      expect(recap.weekEnd, '2026-12-20');
      expect(recap.spent, 220000);
      expect(recap.income, 500000);
      expect(recap.net, 280000);
      expect(recap.transactionCount, 5);
      expect(recap.noSpendDays, 4);
      expect(recap.biggestExpense?.id, 'e1');
      expect(recap.topGroupId, 'food');
      expect(recap.topGroupSpent, 150000);
      expect(recap.previousWeekStart, '2026-12-07');
      expect(recap.previousSpent, 85000);
      expect(recap.deltaFromPrevious, 135000);
    });

    test('top group tie uses smallest group id', () {
      final recap = computeWeeklyRecap(
        entries: [
          _entry('x1', 'expense', 10000, '2026-12-22', groupId: 'beta'),
          _entry('x2', 'expense', 10000, '2026-12-21', groupId: 'alpha'),
          _entry('p1', 'expense', 5000, '2026-12-14', groupId: 'beta'),
        ],
        anchorDate: DateTime(2026, 12, 23),
      );
      expect(recap.weekStart, '2026-12-21');
      expect(recap.weekEnd, '2026-12-27');
      expect(recap.spent, 20000);
      expect(recap.topGroupId, 'alpha');
      expect(recap.topGroupSpent, 10000);
      expect(recap.previousSpent, 5000);
      expect(recap.deltaFromPrevious, 15000);
      expect(recap.noSpendDays, 5);
    });

    test('empty week counts seven no-spend days', () {
      final recap = computeWeeklyRecap(
        entries: const [],
        anchorDate: DateTime(2026, 12, 16),
      );
      expect(recap.spent, 0);
      expect(recap.income, 0);
      expect(recap.net, 0);
      expect(recap.transactionCount, 0);
      expect(recap.noSpendDays, 7);
      expect(recap.biggestExpense, isNull);
      expect(recap.topGroupId, isNull);
      expect(recap.topGroupSpent, 0);
      expect(recap.previousWeekStart, '2026-12-07');
      expect(recap.previousSpent, 0);
      expect(recap.deltaFromPrevious, 0);
    });

    test('income-only week has no spend days and no top group; unattributed expenses count as spend', () {
      final incomeOnly = computeWeeklyRecap(
        entries: [_entry('i1', 'income', 100000, '2026-12-15')],
        anchorDate: DateTime(2026, 12, 16),
      );
      expect(incomeOnly.spent, 0);
      expect(incomeOnly.income, 100000);
      expect(incomeOnly.net, 100000);
      expect(incomeOnly.transactionCount, 1);
      expect(incomeOnly.noSpendDays, 7);
      expect(incomeOnly.topGroupId, isNull);

      final unattributed = computeWeeklyRecap(
        entries: [_entry('u1', 'expense', 50000, '2026-12-14')],
        anchorDate: DateTime(2026, 12, 16),
      );
      expect(unattributed.spent, 50000);
      expect(unattributed.transactionCount, 1);
      expect(unattributed.noSpendDays, 6);
      expect(unattributed.biggestExpense?.id, 'u1');
      expect(unattributed.topGroupId, isNull);
      expect(unattributed.topGroupSpent, 0);
    });
  });

  group('computeGoalSuggestion', () {
    test('future target uses 30-day months and ceils monthly amount', () {
      final dec1 = DateTime(2026, 12, 1);
      final thirty = computeGoalSuggestion(
        targetAmount: 1000000,
        savedAmount: 250000,
        targetDate: '2026-12-31',
        today: dec1,
      );
      expect(thirty.remaining, 750000);
      expect(thirty.daysLeft, 30);
      expect(thirty.monthsLeft, 1);
      expect(thirty.monthlyAmount, 750000);
      expect(thirty.overdue, isFalse);

      final thirtyOne = computeGoalSuggestion(
        targetAmount: 1000000,
        savedAmount: 250000,
        targetDate: '2027-01-01',
        today: dec1,
      );
      expect(thirtyOne.daysLeft, 31);
      expect(thirtyOne.monthsLeft, 2);
      expect(thirtyOne.monthlyAmount, 375000);
      expect(thirtyOne.overdue, isFalse);

      final sixtyOne = computeGoalSuggestion(
        targetAmount: 1000000,
        savedAmount: 250000,
        targetDate: '2027-01-31',
        today: dec1,
      );
      expect(sixtyOne.daysLeft, 61);
      expect(sixtyOne.monthsLeft, 3);
      expect(sixtyOne.monthlyAmount, 250000);
      expect(sixtyOne.overdue, isFalse);

      final uneven = computeGoalSuggestion(
        targetAmount: 100000,
        savedAmount: 0,
        targetDate: '2027-01-31', // 61 days -> 3 months
        today: dec1,
      );
      expect(uneven.monthsLeft, 3);
      expect(uneven.monthlyAmount, 33334);
    });

    test('target today is due now but not overdue; past target is overdue only with remaining', () {
      final today = DateTime(2026, 12, 16);
      final dueToday = computeGoalSuggestion(
        targetAmount: 500000,
        savedAmount: 100000,
        targetDate: '2026-12-16',
        today: today,
      );
      expect(dueToday.remaining, 400000);
      expect(dueToday.daysLeft, 0);
      expect(dueToday.monthsLeft, 0);
      expect(dueToday.monthlyAmount, 400000);
      expect(dueToday.overdue, isFalse);

      final overdue = computeGoalSuggestion(
        targetAmount: 500000,
        savedAmount: 100000,
        targetDate: '2026-12-10',
        today: today,
      );
      expect(overdue.remaining, 400000);
      expect(overdue.daysLeft, 0);
      expect(overdue.monthsLeft, 0);
      expect(overdue.monthlyAmount, 400000);
      expect(overdue.overdue, isTrue);

      final pastButFunded = computeGoalSuggestion(
        targetAmount: 500000,
        savedAmount: 500000,
        targetDate: '2026-12-10',
        today: today,
      );
      expect(pastButFunded.remaining, 0);
      expect(pastButFunded.monthlyAmount, 0);
      expect(pastButFunded.overdue, isFalse);
    });

    test('null or invalid target date yields null schedule; funded future goal has zero monthly', () {
      final today = DateTime(2026, 12, 16);
      final noTarget = computeGoalSuggestion(
        targetAmount: 500000,
        savedAmount: 600000,
        targetDate: null,
        today: today,
      );
      expect(noTarget.remaining, 0);
      expect(noTarget.monthsLeft, isNull);
      expect(noTarget.monthlyAmount, isNull);
      expect(noTarget.daysLeft, isNull);
      expect(noTarget.overdue, isFalse);

      final invalid = computeGoalSuggestion(
        targetAmount: 500000,
        savedAmount: 0,
        targetDate: 'not-a-date',
        today: today,
      );
      expect(invalid.monthsLeft, isNull);
      expect(invalid.monthlyAmount, isNull);
      expect(invalid.overdue, isFalse);

      final funded = computeGoalSuggestion(
        targetAmount: 500000,
        savedAmount: 600000,
        targetDate: '2027-01-15',
        today: today,
      );
      expect(funded.remaining, 0);
      expect(funded.daysLeft, 30);
      expect(funded.monthsLeft, 1);
      expect(funded.monthlyAmount, 0);
      expect(funded.overdue, isFalse);
    });
  });

  group('computeNetDebtSeries', () {
    test('builds six monthly points with correct debt directions and deltas', () {
      final debts = [
        _debt('d1', 'i_owe'),
        _debt('d2', 'owed_to_me'),
        _debt('d3', 'i_owe'),
      ];
      final entries = [
        _debtEntry('e1', 'd1', 'borrow', 100000, '2026-07-10'),
        _debtEntry('e2', 'd1', 'repay', 30000, '2026-09-05'),
        _debtEntry('e3', 'd1', 'borrow', 20000, '2026-12-15'),
        _debtEntry('e4', 'd1', 'repay', 10000, '2026-12-16'), // after today
        _debtEntry('e5', 'd2', 'lend', 200000, '2026-08-15'),
        _debtEntry('e6', 'd2', 'collect', 50000, '2026-11-01'),
        _debtEntry('e7', 'unknown', 'borrow', 999999, '2026-07-01'),
      ];

      final series = computeNetDebtSeries(
        debts: debts,
        debtEntries: entries,
        today: DateTime(2026, 12, 15),
      );

      expect(series.points.map((p) => p.date).toList(), [
        '2026-07-31',
        '2026-08-31',
        '2026-09-30',
        '2026-10-31',
        '2026-11-30',
        '2026-12-15',
      ]);
      expect(series.points.map((p) => p.owed).toList(), [
        100000,
        100000,
        70000,
        70000,
        70000,
        90000,
      ]);
      expect(series.points.map((p) => p.receivable).toList(), [
        0,
        200000,
        200000,
        200000,
        150000,
        150000,
      ]);
      expect(series.points.map((p) => p.net).toList(), [
        100000,
        -100000,
        -130000,
        -130000,
        -80000,
        -60000,
      ]);
      expect(series.owedNow, 90000);
      expect(series.receivableNow, 150000);
      expect(series.netNow, -60000);
    });

    test('supports a custom month count and crosses year boundaries', () {
      final series = computeNetDebtSeries(
        debts: [_debt('d1', 'i_owe')],
        debtEntries: [
          _debtEntry('e1', 'd1', 'borrow', 50000, '2025-09-30'),
        ],
        today: DateTime(2026, 2, 10),
      );
      expect(series.points.map((p) => p.date).toList(), [
        '2025-09-30',
        '2025-10-31',
        '2025-11-30',
        '2025-12-31',
        '2026-01-31',
        '2026-02-10',
      ]);

      final three = computeNetDebtSeries(
        debts: [_debt('d1', 'i_owe')],
        debtEntries: [
          _debtEntry('e1', 'd1', 'borrow', 50000, '2026-10-31'),
        ],
        today: DateTime(2026, 12, 15),
        months: 3,
      );
      expect(three.points.map((p) => p.date).toList(), [
        '2026-10-31',
        '2026-11-30',
        '2026-12-15',
      ]);
      expect(three.points.first.owed, 50000);

      final one = computeNetDebtSeries(
        debts: const [],
        debtEntries: const [],
        today: DateTime(2026, 12, 15),
        months: 1,
      );
      expect(one.points.map((p) => p.date).toList(), ['2026-12-15']);
      expect(one.owedNow, 0);
      expect(one.receivableNow, 0);
      expect(one.netNow, 0);
    });

    test('handles leap-year month ends, date boundaries and negative balance clamping', () {
      final leap = computeNetDebtSeries(
        debts: const [],
        debtEntries: const [],
        today: DateTime(2024, 3, 15),
        months: 2,
      );
      expect(leap.points.map((p) => p.date).toList(), [
        '2024-02-29',
        '2024-03-15',
      ]);

      final boundary = computeNetDebtSeries(
        debts: [_debt('d1', 'i_owe')],
        debtEntries: [
          _debtEntry('b1', 'd1', 'borrow', 10000, '2026-11-30'),
          _debtEntry('r1', 'd1', 'repay', 4000, '2026-12-01'),
          _debtEntry('b2', 'd1', 'borrow', 1000, '2026-12-31'),
        ],
        today: DateTime(2026, 12, 31),
        months: 2,
      );
      expect(boundary.points.map((p) => p.date).toList(), [
        '2026-11-30',
        '2026-12-31',
      ]);
      expect(boundary.points[0].owed, 10000);
      expect(boundary.points[1].owed, 7000);
      expect(boundary.owedNow, 7000);

      final clamped = computeNetDebtSeries(
        debts: [_debt('dneg', 'i_owe'), _debt('dpos', 'owed_to_me')],
        debtEntries: [
          _debtEntry('x1', 'dneg', 'repay', 5000, '2026-07-01'),
          _debtEntry('x2', 'dpos', 'collect', 3000, '2026-07-01'),
          _debtEntry('x3', 'dpos', 'lend', 8000, '2026-07-02'),
        ],
        today: DateTime(2026, 7, 31),
        months: 1,
      );
      expect(clamped.owedNow, 0);
      expect(clamped.receivableNow, 5000);
      expect(clamped.netNow, -5000);
    });
  });
}
