import 'package:broke_buddy/core/date_keys.dart';
import 'package:broke_buddy/domain/reminder_plan.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> _signature(ReminderPlan plan) => [
  for (final n in plan.notifications)
    '${n.triggerDate} ${n.triggerTime} ${n.id} ${n.kind.name}',
];

void main() {
  // Wednesday, 16 December 2026.
  final wednesday = DateTime(2026, 12, 16, 10, 0);

  group('notification ids', () {
    test('are stable, deterministic and inside their disjoint ranges', () {
      final r1 = recurringNotificationId('rule-1', '2027-01-05');
      final r1Again = recurringNotificationId('rule-1', '2027-01-05');
      final r2 = recurringNotificationId('rule-1', '2027-02-05');
      final r3 = recurringNotificationId('rule-2', '2027-01-05');
      expect(r1, r1Again);
      expect(r1, inInclusiveRange(recurringNotificationIdMin, recurringNotificationIdMax));
      expect(r2, inInclusiveRange(recurringNotificationIdMin, recurringNotificationIdMax));
      expect(r3, inInclusiveRange(recurringNotificationIdMin, recurringNotificationIdMax));
      expect({r1, r2, r3}, hasLength(3));

      final d1 = debtNotificationId('debt-1', '2027-01-05');
      final d2 = debtNotificationId('debt-1', '2027-02-05');
      final d3 = debtNotificationId('debt-2', '2027-01-05');
      expect(d1, debtNotificationId('debt-1', '2027-01-05'));
      expect(d1, inInclusiveRange(debtNotificationIdMin, debtNotificationIdMax));
      expect(d2, inInclusiveRange(debtNotificationIdMin, debtNotificationIdMax));
      expect(d3, inInclusiveRange(debtNotificationIdMin, debtNotificationIdMax));
      expect({d1, d2, d3}, hasLength(3));

      final recurIds = <int>{
        for (var i = 0; i < 12; i++)
          recurringNotificationId('r$i', '2027-01-0${(i % 9) + 1}'),
      };
      expect(recurIds, hasLength(12));
      expect(
        recurIds.every(
          (id) => id >= recurringNotificationIdMin && id <= recurringNotificationIdMax,
        ),
        isTrue,
      );

      final debtIds = <int>{
        for (var i = 0; i < 12; i++)
          debtNotificationId('d$i', '2027-01-0${(i % 9) + 1}'),
      };
      expect(debtIds, hasLength(12));
      expect(
        debtIds.every((id) => id >= debtNotificationIdMin && id <= debtNotificationIdMax),
        isTrue,
      );

      final dailyIds = <int>[
        for (var offset = 0; offset < 12; offset++)
          dailyCheckinNotificationId(dateKey(DateTime(2026, 12, 16 + offset))),
      ];
      expect(dailyIds.toSet(), hasLength(12));
      expect(dailyIds.first, dailyCheckinNotificationId('2026-12-16'));
      expect(
        dailyIds.every(
          (id) => id >= dailyCheckinNotificationIdMin && id <= dailyCheckinNotificationIdMax,
        ),
        isTrue,
      );
    });

    test('ranges are contiguous and separate from fixed ids', () {
      expect(recurringNotificationIdMin, 200000);
      expect(recurringNotificationIdMax, 499999);
      expect(debtNotificationIdMin, 500000);
      expect(debtNotificationIdMax, 799999);
      expect(dailyCheckinNotificationIdMin, 800000);
      expect(dailyCheckinNotificationIdMax, 999999);
      expect(recurringNotificationIdMax + 1, debtNotificationIdMin);
      expect(debtNotificationIdMax + 1, dailyCheckinNotificationIdMin);
      expect({notificationIdDailyCheckin, notificationIdWeeklyRecap, notificationIdDailyFallback}, hasLength(3));
      expect(notificationIdWeeklyRecap, 1002);
      expect(notificationIdDailyFallback, 1003);
      expect(notificationIdDailyFallback, lessThan(recurringNotificationIdMin));
    });
  });

  group('global disable', () {
    test('returns an empty plan and no fallback when notifications are off', () {
      final plan = buildReminderPlan(
        now: wednesday,
        localeCode: 'id',
        notificationsEnabled: false,
        reminderTime: '09:00',
        dailyCheckinEnabled: true,
        dailyCheckinTime: '20:00',
        weeklyRecapEnabled: true,
        weeklyRecapDay: 1,
        weeklyRecapTime: '19:00',
        recurringRules: const [
          RecurringReminderInput(
            ruleId: 'r1',
            label: 'Internet',
            frequency: 'monthly',
            startOn: '2026-01-20',
            nextDueOn: '2026-12-20',
            reminderDaysBefore: 1,
          ),
        ],
        debtPlans: const [
          DebtReminderInput(
            debtId: 'd1',
            personName: 'Budi',
            direction: 'i_owe',
            balance: 100000,
            dueOn: '2026-12-20',
            reminderDaysBefore: 1,
          ),
        ],
      );
      expect(plan.notifications, isEmpty);
      expect(plan.isEmpty, isTrue);
      expect(plan.isNotEmpty, isFalse);
      expect(plan.dailyFallbackRepeating, isFalse);
      expect(plan.dailyFallbackStartDate, isNull);
      expect(plan.dailyFallbackTime, isNull);
    });
  });

  group('recurring reminders', () {
    ReminderPlan planWith({
      required List<RecurringReminderInput> rules,
      DateTime? now,
      String locale = 'id',
      String reminderTime = '09:00',
    }) => buildReminderPlan(
      now: now ?? DateTime(2026, 12, 16, 10, 0),
      localeCode: locale,
      notificationsEnabled: true,
      reminderTime: reminderTime,
      dailyCheckinEnabled: false,
      dailyCheckinTime: '20:00',
      weeklyRecapEnabled: false,
      weeklyRecapDay: 1,
      weeklyRecapTime: '19:00',
      recurringRules: rules,
      debtPlans: const [],
    );

    test('monthly rule uses lead days and stops at the 60-day horizon', () {
      final plan = planWith(
        rules: const [
          RecurringReminderInput(
            ruleId: 'rent',
            label: 'Sewa Kos',
            frequency: 'monthly',
            startOn: '2026-01-25',
            nextDueOn: '2026-12-25',
            reminderDaysBefore: 3,
          ),
        ],
      );

      // Dec 25 and Jan 25 are due within today+60 (Feb 14); Feb 25 is not.
      expect(plan.notifications, hasLength(2));
      final first = plan.notifications[0];
      expect(first.id, recurringNotificationId('rent', '2026-12-25'));
      expect(first.kind, ReminderKind.recurring);
      expect(first.entityId, 'rent');
      expect(first.dueOn, '2026-12-25');
      expect(first.triggerDate, '2026-12-22');
      expect(first.triggerTime, '09:00');
      expect(first.payload, 'chat');
      expect(first.title, 'Pengingat tagihan');
      expect(first.body, 'Sewa Kos jatuh tempo 25 Des');
      expect(first.repeating, isFalse);
      expect(first.repeatKind, isNull);

      final second = plan.notifications[1];
      expect(second.id, recurringNotificationId('rent', '2027-01-25'));
      expect(second.dueOn, '2027-01-25');
      expect(second.triggerDate, '2027-01-22');
      expect(second.body, 'Sewa Kos jatuh tempo 25 Jan');
    });

    test('lead 0 includes today when later and uses hari ini; past triggers are skipped', () {
      final rule = RecurringReminderInput(
        ruleId: 'net',
        label: 'Internet',
        frequency: 'monthly',
        startOn: '2026-01-16',
        nextDueOn: '2026-12-16',
        endOn: '2026-12-31',
        reminderDaysBefore: 0,
        amount: 150000,
      );
      final later = planWith(
        rules: [rule],
        now: DateTime(2026, 12, 16, 8, 0),
        reminderTime: '09:00',
      );
      expect(later.notifications, hasLength(1));
      final n = later.notifications.single;
      expect(n.dueOn, '2026-12-16');
      expect(n.triggerDate, '2026-12-16');
      expect(n.body, 'Internet jatuh tempo hari ini · Rp150.000');

      final passed = planWith(
        rules: [rule],
        now: DateTime(2026, 12, 16, 10, 0),
        reminderTime: '09:00',
      );
      expect(passed.notifications, isEmpty);
    });

    test('lead 1 uses besok/tomorrow', () {
      final plan = planWith(
        rules: const [
          RecurringReminderInput(
            ruleId: 'net',
            label: 'Internet',
            frequency: 'monthly',
            startOn: '2026-10-17',
            nextDueOn: '2026-12-17',
            endOn: '2026-12-31',
            reminderDaysBefore: 1,
            amount: 150000,
          ),
        ],
        now: DateTime(2026, 12, 16, 8, 0),
        reminderTime: '09:00',
      );
      expect(plan.notifications, hasLength(1));
      final n = plan.notifications.single;
      expect(n.triggerDate, '2026-12-16');
      expect(n.dueOn, '2026-12-17');
      expect(n.body, 'Internet jatuh tempo besok · Rp150.000');

      final english = planWith(
        rules: const [
          RecurringReminderInput(
            ruleId: 'net',
            label: 'Internet',
            frequency: 'monthly',
            startOn: '2026-10-17',
            nextDueOn: '2026-12-17',
            endOn: '2026-12-31',
            reminderDaysBefore: 1,
            amount: 1500000,
          ),
        ],
        now: DateTime(2026, 12, 16, 8, 0),
        reminderTime: '09:00',
        locale: 'en',
      );
      expect(english.notifications.single.title, 'Bill reminder');
      expect(english.notifications.single.body, 'Internet due tomorrow · Rp1,500,000');
    });

    test('english date formatting and grouping', () {
      final plan = planWith(
        rules: const [
          RecurringReminderInput(
            ruleId: 'net',
            label: 'Internet',
            frequency: 'monthly',
            startOn: '2026-01-20',
            nextDueOn: '2026-12-20',
            endOn: '2026-12-31',
            reminderDaysBefore: 2,
            amount: 1500000,
          ),
        ],
        now: DateTime(2026, 12, 16, 8, 0),
        locale: 'en',
      );
      expect(plan.notifications.single.body, 'Internet due 20 Dec · Rp1,500,000');
      expect(plan.notifications.single.triggerDate, '2026-12-18');
    });

    test('past occurrences are skipped and endOn stops generation', () {
      final plan = planWith(
        rules: const [
          RecurringReminderInput(
            ruleId: 'old',
            label: 'Old bill',
            frequency: 'weekly',
            startOn: '2026-12-10',
            nextDueOn: '2026-12-10',
            endOn: '2026-12-15',
            reminderDaysBefore: 0,
          ),
          RecurringReminderInput(
            ruleId: 'ended',
            label: 'Ended',
            frequency: 'monthly',
            startOn: '2026-01-25',
            nextDueOn: '2026-12-25',
            endOn: '2026-12-31',
            reminderDaysBefore: 0,
          ),
        ],
      );
      // 'old' has only Dec 10 (trigger past) before endOn Dec 15 -> none.
      // 'ended' yields Dec 25 only; Jan 25 is after endOn Dec 31.
      expect(plan.notifications, hasLength(1));
      expect(plan.notifications.single.entityId, 'ended');
      expect(plan.notifications.single.dueOn, '2026-12-25');
    });

    test('weekly frequency generates every week within the horizon', () {
      final plan = planWith(
        rules: const [
          RecurringReminderInput(
            ruleId: 'weekly',
            label: 'Maid',
            frequency: 'weekly',
            startOn: '2026-12-18',
            nextDueOn: '2026-12-18',
            reminderDaysBefore: 0,
          ),
        ],
        now: DateTime(2026, 12, 16, 8, 0),
        reminderTime: '09:00',
      );
      expect(plan.notifications.map((n) => n.dueOn).toList(), [
        '2026-12-18',
        '2026-12-25',
        '2027-01-01',
        '2027-01-08',
        '2027-01-15',
        '2027-01-22',
        '2027-01-29',
        '2027-02-05',
        '2027-02-12',
      ]);
      expect(plan.notifications.map((n) => n.id).toSet(), hasLength(9));
      expect(plan.notifications.every((n) => n.kind == ReminderKind.recurring), isTrue);
    });

    test('monthly anchor clamps to short months and restores day 31', () {
      final plan = planWith(
        rules: const [
          RecurringReminderInput(
            ruleId: 'anchor',
            label: 'Kartu',
            frequency: 'monthly',
            startOn: '2027-01-31',
            nextDueOn: '2027-01-31',
            reminderDaysBefore: 0,
          ),
        ],
        now: DateTime(2027, 2, 1, 8, 0),
        reminderTime: '09:00',
      );
      expect(plan.notifications.map((n) => n.dueOn).toList(), [
        '2027-02-28',
        '2027-03-31',
      ]);
      expect(plan.notifications.map((n) => n.triggerDate).toList(), [
        '2027-02-28',
        '2027-03-31',
      ]);
    });

    test('null or invalid leads, frequencies and dates are skipped', () {
      final plan = planWith(
        rules: const [
          RecurringReminderInput(
            ruleId: 'a',
            label: 'A',
            frequency: 'monthly',
            startOn: '2026-01-20',
            nextDueOn: '2026-12-20',
          ),
          RecurringReminderInput(
            ruleId: 'b',
            label: 'B',
            frequency: 'monthly',
            startOn: '2026-01-20',
            nextDueOn: '2026-12-20',
            reminderDaysBefore: -1,
          ),
          RecurringReminderInput(
            ruleId: 'c',
            label: 'C',
            frequency: 'monthly',
            startOn: '2026-01-20',
            nextDueOn: '2026-12-20',
            reminderDaysBefore: 31,
          ),
          RecurringReminderInput(
            ruleId: 'd',
            label: 'D',
            frequency: 'yearly',
            startOn: '2026-01-20',
            nextDueOn: '2026-12-20',
            reminderDaysBefore: 1,
          ),
          RecurringReminderInput(
            ruleId: 'e',
            label: 'E',
            frequency: 'monthly',
            startOn: '2026-01-20',
            nextDueOn: 'not-a-date',
            reminderDaysBefore: 1,
          ),
        ],
      );
      expect(plan.notifications, isEmpty);
    });
  });

  group('debt reminders', () {
    ReminderPlan planWith({
      required List<DebtReminderInput> debts,
      DateTime? now,
      String locale = 'id',
      String reminderTime = '09:00',
    }) => buildReminderPlan(
      now: now ?? DateTime(2026, 12, 16, 10, 0),
      localeCode: locale,
      notificationsEnabled: true,
      reminderTime: reminderTime,
      dailyCheckinEnabled: false,
      dailyCheckinTime: '20:00',
      weeklyRecapEnabled: false,
      weeklyRecapDay: 1,
      weeklyRecapTime: '19:00',
      recurringRules: const [],
      debtPlans: debts,
    );

    test('filters ineligible debts and localizes directions and installments', () {
      final plan = planWith(
        debts: const [
          DebtReminderInput(
            debtId: 'd1',
            personName: 'Budi',
            direction: 'i_owe',
            balance: 500000,
            dueOn: '2026-12-20',
            installmentAmount: 100000,
            reminderDaysBefore: 2,
          ),
          DebtReminderInput(
            debtId: 'd2',
            personName: 'Sari',
            direction: 'owed_to_me',
            balance: 300000,
            dueOn: '2026-12-18',
            reminderDaysBefore: 1,
          ),
          // Trigger time (09:00) is before now (10:00) -> skipped.
          DebtReminderInput(
            debtId: 'd3',
            personName: 'Andi',
            direction: 'i_owe',
            balance: 200000,
            dueOn: '2026-12-16',
            reminderDaysBefore: 0,
          ),
          // Zero balance, missing lead, invalid date, invalid lead, unknown direction.
          DebtReminderInput(
            debtId: 'd4',
            personName: 'Rina',
            direction: 'owed_to_me',
            balance: 0,
            dueOn: '2026-12-20',
            reminderDaysBefore: 2,
          ),
          DebtReminderInput(
            debtId: 'd5',
            personName: 'Joko',
            direction: 'i_owe',
            balance: 100000,
            dueOn: '2026-12-20',
          ),
          DebtReminderInput(
            debtId: 'd6',
            personName: 'Tono',
            direction: 'i_owe',
            balance: 100000,
            dueOn: 'bad-date',
            reminderDaysBefore: 1,
          ),
          DebtReminderInput(
            debtId: 'd7',
            personName: 'Tono',
            direction: 'owed_to_me',
            balance: 100000,
            dueOn: '2026-12-25',
            reminderDaysBefore: 31,
          ),
          DebtReminderInput(
            debtId: 'd8',
            personName: 'Tono',
            direction: 'other',
            balance: 100000,
            dueOn: '2026-12-20',
            reminderDaysBefore: 1,
          ),
        ],
      );

      expect(plan.notifications, hasLength(2));
      // Sorted by trigger date: d2 (Dec 17) before d1 (Dec 18).
      final sari = plan.notifications[0];
      expect(sari.id, debtNotificationId('d2', '2026-12-18'));
      expect(sari.kind, ReminderKind.debt);
      expect(sari.entityId, 'd2');
      expect(sari.dueOn, '2026-12-18');
      expect(sari.triggerDate, '2026-12-17');
      expect(sari.triggerTime, '09:00');
      expect(sari.payload, 'debt:d2');
      expect(sari.title, 'Pengingat utang');
      expect(sari.body, 'Tagihan ke Sari · sisa Rp300.000 · jatuh tempo besok');
      expect(sari.repeating, isFalse);

      final budi = plan.notifications[1];
      expect(budi.id, debtNotificationId('d1', '2026-12-20'));
      expect(budi.triggerDate, '2026-12-18');
      expect(budi.payload, 'debt:d1');
      expect(budi.title, 'Pengingat utang');
      expect(
        budi.body,
        'Cicilan ke Budi · cicilan Rp100.000 (sisa Rp500.000) · jatuh tempo 20 Des',
      );
    });

    test('english wording, due today, due tomorrow and no installment', () {
      final plan = planWith(
        debts: const [
          DebtReminderInput(
            debtId: 'e1',
            personName: 'Budi',
            direction: 'i_owe',
            balance: 500000,
            dueOn: '2026-12-16',
            installmentAmount: 100000,
            reminderDaysBefore: 0,
          ),
          DebtReminderInput(
            debtId: 'e2',
            personName: 'Sari',
            direction: 'owed_to_me',
            balance: 300000,
            dueOn: '2026-12-16',
            reminderDaysBefore: 0,
          ),
          DebtReminderInput(
            debtId: 'e3',
            personName: 'Dewi',
            direction: 'owed_to_me',
            balance: 100000,
            dueOn: '2026-12-17',
            reminderDaysBefore: 1,
          ),
        ],
        locale: 'en',
        reminderTime: '12:00',
      );

      expect(plan.notifications, hasLength(3));
      PlannedNotification byId(String id) =>
          plan.notifications.firstWhere((n) => n.entityId == id);

      final e1 = byId('e1');
      expect(e1.title, 'Debt reminder');
      expect(e1.triggerDate, '2026-12-16');
      expect(e1.triggerTime, '12:00');
      expect(
        e1.body,
        'You owe Budi · installment Rp100,000 (left Rp500,000) · due today',
      );

      final e2 = byId('e2');
      expect(e2.body, 'Sari owes you · Rp300,000 left · due today');

      final e3 = byId('e3');
      expect(e3.triggerDate, '2026-12-16');
      expect(e3.body, 'Dewi owes you · Rp100,000 left · due tomorrow');
    });

    test('debt trigger in the past is skipped', () {
      final plan = planWith(
        debts: const [
          DebtReminderInput(
            debtId: 'd1',
            personName: 'Budi',
            direction: 'i_owe',
            balance: 500000,
            dueOn: '2026-12-16',
            reminderDaysBefore: 0,
          ),
        ],
        reminderTime: '09:00',
      );
      expect(plan.notifications, isEmpty);
    });
  });

  group('daily check-in', () {
    ReminderPlan planWith({
      DateTime? now,
      bool enabled = true,
      String time = '20:00',
      int horizon = 14,
      Set<String> skip = const {},
      String locale = 'id',
    }) => buildReminderPlan(
      now: now ?? wednesday,
      localeCode: locale,
      notificationsEnabled: true,
      reminderTime: '09:00',
      dailyCheckinEnabled: enabled,
      dailyCheckinTime: time,
      weeklyRecapEnabled: false,
      weeklyRecapDay: 1,
      weeklyRecapTime: '19:00',
      recurringRules: const [],
      debtPlans: const [],
      dailyHorizonDays: horizon,
      skipDailyCheckinDates: skip,
    );

    test('creates one-offs for the horizon plus a repeating fallback', () {
      final plan = planWith();
      expect(plan.notifications, hasLength(15));
      expect(plan.dailyFallbackRepeating, isTrue);
      expect(plan.dailyFallbackStartDate, '2026-12-30');
      expect(plan.dailyFallbackTime, '20:00');

      final expectedDates = [
        for (var offset = 0; offset < 14; offset++)
          dateKey(DateTime(2026, 12, 16 + offset)),
      ];
      final oneOffs = plan.notifications.where((n) => !n.repeating).toList();
      final fallbacks = plan.notifications.where((n) => n.repeating).toList();
      expect(oneOffs.map((n) => n.triggerDate).toList(), expectedDates);
      expect(oneOffs.first.id, dailyCheckinNotificationId('2026-12-16'));
      expect(oneOffs.last.id, dailyCheckinNotificationId('2026-12-29'));

      final first = oneOffs.first;
      expect(first.kind, ReminderKind.dailyCheckin);
      expect(first.entityId, isNull);
      expect(first.dueOn, '2026-12-16');
      expect(first.triggerDate, '2026-12-16');
      expect(first.triggerTime, '20:00');
      expect(first.payload, 'chat');
      expect(first.title, 'Catat pengeluaran hari ini');
      expect(first.body, 'Yuk catat pengeluaranmu bareng Broke Buddy.');
      expect(first.repeating, isFalse);
      expect(first.repeatKind, isNull);

      final fallback = fallbacks.single;
      expect(fallback.id, notificationIdDailyFallback);
      expect(fallback.kind, ReminderKind.dailyCheckin);
      expect(fallback.triggerDate, '2026-12-30');
      expect(fallback.triggerTime, '20:00');
      expect(fallback.payload, 'chat');
      expect(fallback.title, 'Catat pengeluaran hari ini');
      expect(fallback.body, 'Yuk catat pengeluaranmu bareng Broke Buddy.');
      expect(fallback.repeating, isTrue);
      expect(fallback.repeatKind, 'daily');
      expect(fallback.entityId, isNull);
      expect(fallback.dueOn, isNull);
    });

    test('skips today when its time already passed', () {
      final plan = planWith(now: DateTime(2026, 12, 16, 21, 0), time: '20:00');
      final oneOffs = plan.notifications.where((n) => !n.repeating).toList();
      expect(oneOffs, hasLength(13));
      expect(oneOffs.first.triggerDate, '2026-12-17');
      expect(oneOffs.last.triggerDate, '2026-12-29');
      expect(plan.notifications, hasLength(14));
      expect(plan.dailyFallbackStartDate, '2026-12-30');
    });

    test('honours skipDailyCheckinDates without moving the fallback', () {
      final plan = planWith(skip: const {'2026-12-16', '2026-12-20'});
      final oneOffs = plan.notifications.where((n) => !n.repeating).toList();
      expect(oneOffs, hasLength(12));
      final dates = oneOffs.map((n) => n.triggerDate).toSet();
      expect(dates.contains('2026-12-16'), isFalse);
      expect(dates.contains('2026-12-20'), isFalse);
      expect(dates.contains('2026-12-17'), isTrue);
      expect(dates.contains('2026-12-29'), isTrue);
      expect(plan.dailyFallbackStartDate, '2026-12-30');
      expect(plan.notifications, hasLength(13));
    });

    test('custom horizon moves the fallback start', () {
      final plan = planWith(horizon: 3);
      final oneOffs = plan.notifications.where((n) => !n.repeating).toList();
      expect(oneOffs.map((n) => n.triggerDate).toList(), [
        '2026-12-16',
        '2026-12-17',
        '2026-12-18',
      ]);
      expect(plan.notifications.last.repeating, isTrue);
      expect(plan.notifications.last.id, notificationIdDailyFallback);
      expect(plan.notifications.last.triggerDate, '2026-12-19');
      expect(plan.dailyFallbackStartDate, '2026-12-19');
      expect(plan.dailyFallbackTime, '20:00');
    });

    test('disabled daily check-in produces no notifications or fallback', () {
      final plan = planWith(enabled: false);
      expect(plan.notifications, isEmpty);
      expect(plan.dailyFallbackRepeating, isFalse);
      expect(plan.dailyFallbackStartDate, isNull);
      expect(plan.dailyFallbackTime, isNull);
    });

    test('english localization', () {
      final plan = planWith(locale: 'en', horizon: 1);
      expect(plan.notifications, hasLength(2));
      expect(plan.notifications.first.title, "Log today's spending");
      expect(
        plan.notifications.first.body,
        'Take a moment to log your spending with Broke Buddy.',
      );
      expect(plan.notifications.last.id, notificationIdDailyFallback);
    });
  });

  group('weekly recap', () {
    ReminderPlan planWith({
      required int day,
      required String time,
      DateTime? now,
      bool enabled = true,
      String locale = 'id',
    }) => buildReminderPlan(
      now: now ?? wednesday,
      localeCode: locale,
      notificationsEnabled: true,
      reminderTime: '09:00',
      dailyCheckinEnabled: false,
      dailyCheckinTime: '20:00',
      weeklyRecapEnabled: enabled,
      weeklyRecapDay: day,
      weeklyRecapTime: time,
      recurringRules: const [],
      debtPlans: const [],
    );

    test('schedules the next weekly occurrence as a repeating weekly spec', () {
      final plan = planWith(day: 1, time: '19:00');
      expect(plan.notifications, hasLength(1));
      final n = plan.notifications.single;
      expect(n.id, notificationIdWeeklyRecap);
      expect(n.kind, ReminderKind.weeklyRecap);
      expect(n.entityId, isNull);
      expect(n.dueOn, isNull);
      expect(n.triggerDate, '2026-12-21');
      expect(n.triggerTime, '19:00');
      expect(n.payload, 'weekly_recap');
      expect(n.title, 'Rekap mingguan');
      expect(n.body, 'Lihat ringkasan pengeluaranmu minggu ini.');
      expect(n.repeating, isTrue);
      expect(n.repeatKind, 'weekly');
      expect(plan.dailyFallbackRepeating, isFalse);
    });

    test('same weekday later today uses today; earlier or equal uses next week', () {
      // Wednesday = 3.
      final laterToday = planWith(day: 3, time: '19:00', locale: 'en');
      expect(laterToday.notifications.single.triggerDate, '2026-12-16');
      expect(laterToday.notifications.single.title, 'Weekly recap');
      expect(
        laterToday.notifications.single.body,
        'See your spending summary for the week.',
      );

      final earlier = planWith(day: 3, time: '09:00');
      expect(earlier.notifications.single.triggerDate, '2026-12-23');

      final equal = planWith(day: 3, time: '10:00');
      expect(equal.notifications.single.triggerDate, '2026-12-23');
    });

    test('disabled weekly recap produces nothing', () {
      final plan = planWith(day: 1, time: '19:00', enabled: false);
      expect(plan.notifications, isEmpty);
    });
  });

  group('plan ordering and determinism', () {
    test('sorts by trigger date, time, then id and is repeatable', () {
      ReminderPlan build() => buildReminderPlan(
        now: wednesday,
        localeCode: 'id',
        notificationsEnabled: true,
        reminderTime: '12:00',
        dailyCheckinEnabled: true,
        dailyCheckinTime: '20:00',
        weeklyRecapEnabled: true,
        weeklyRecapDay: 5, // Friday
        weeklyRecapTime: '18:00',
        dailyHorizonDays: 3,
        recurringRules: const [
          RecurringReminderInput(
            ruleId: 'rent',
            label: 'Sewa',
            frequency: 'monthly',
            startOn: '2026-01-20',
            nextDueOn: '2026-12-20',
            endOn: '2026-12-31',
            reminderDaysBefore: 2,
          ),
        ],
        debtPlans: const [
          DebtReminderInput(
            debtId: 'd1',
            personName: 'Budi',
            direction: 'i_owe',
            balance: 100000,
            dueOn: '2026-12-17',
            reminderDaysBefore: 1,
          ),
        ],
      );

      final first = build();
      final second = build();
      expect(_signature(first), _signature(second));
      expect(first.notifications, hasLength(7));
      expect(first.notifications.map((n) => n.id).toSet(), hasLength(7));

      expect(
        first.notifications
            .map((n) => '${n.triggerDate} ${n.triggerTime} ${n.kind.name}')
            .toList(),
        [
          '2026-12-16 12:00 debt',
          '2026-12-16 20:00 dailyCheckin',
          '2026-12-17 20:00 dailyCheckin',
          '2026-12-18 12:00 recurring',
          '2026-12-18 18:00 weeklyRecap',
          '2026-12-18 20:00 dailyCheckin',
          '2026-12-19 20:00 dailyCheckin',
        ],
      );
      expect(first.notifications.last.id, notificationIdDailyFallback);
      expect(first.notifications.last.repeating, isTrue);
      expect(first.dailyFallbackStartDate, '2026-12-19');
    });
  });
}
