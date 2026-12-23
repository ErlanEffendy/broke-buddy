import 'dart:async';
import 'dart:convert';

import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/notification_gateway.dart';
import 'package:broke_buddy/data/reminder_coordinator.dart';
import 'package:broke_buddy/data/reminder_settings.dart';
import 'package:broke_buddy/domain/reminder_plan.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records every gateway interaction so tests can assert ordering and ids.
class FakeNotificationGateway implements NotificationGateway {
  bool initializeThrows = false;
  int initializeCalls = 0;

  bool permission = false;
  bool permissionRequestResult = true;
  int hasPermissionCalls = 0;
  int requestPermissionCalls = 0;

  final List<PlannedNotification> scheduled = [];
  final List<int> cancelled = [];
  final List<String> events = [];
  final Set<int> failScheduleIds = {};
  Completer<void>? scheduleGate;

  String? launchPayload;
  final StreamController<String> payloadController =
      StreamController<String>.broadcast();

  @override
  Future<void> initialize() async {
    initializeCalls++;
    events.add('initialize');
    if (initializeThrows) throw StateError('init failed');
  }

  @override
  Future<bool> hasPermission() async {
    hasPermissionCalls++;
    return permission;
  }

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls++;
    permission = permissionRequestResult;
    return permission;
  }

  @override
  Future<void> cancelIds(Iterable<int> ids) async {
    for (final id in ids) {
      events.add('cancel:$id');
      cancelled.add(id);
    }
  }

  @override
  Future<void> schedule(PlannedNotification notification) async {
    final gate = scheduleGate;
    if (gate != null) await gate.future;
    events.add('schedule:${notification.id}');
    if (failScheduleIds.contains(notification.id)) {
      throw StateError('schedule failed');
    }
    scheduled.add(notification);
  }

  @override
  Future<String?> takeLaunchPayload() async {
    final payload = launchPayload;
    launchPayload = null;
    return payload;
  }

  @override
  Stream<String> get payloads => payloadController.stream;

  void clearLog() {
    scheduled.clear();
    cancelled.clear();
    events.clear();
  }
}

const _enabledSettings = ReminderSettings(
  enabled: true,
  reminderTime: '09:00',
  dailyCheckinEnabled: true,
  dailyCheckinTime: '20:00',
  weeklyRecapEnabled: true,
  weeklyRecapDay: 1,
  weeklyRecapTime: '08:00',
);

/// Wednesday, 16 December 2026, 10:00 local.
final _now = DateTime(2026, 12, 16, 10, 0);
final _createdAt = DateTime(2026, 12, 1, 8, 0);

Future<String> _registry(AppDatabase db) async =>
    (await db.getSetting(ReminderKeys.scheduleIds)) ?? '';

Future<List<int>> _registryIds(AppDatabase db) async {
  final raw = await _registry(db);
  return (jsonDecode(raw) as List).cast<int>();
}

void main() {
  late AppDatabase db;
  late FakeNotificationGateway gateway;
  late ReminderCoordinator coordinator;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    gateway = FakeNotificationGateway();
    coordinator = ReminderCoordinator(db, gateway, clock: () => _now);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> addGroup(String id, String name, {DateTime? archivedAt}) {
    return db
        .into(db.expenseGroups)
        .insert(
          ExpenseGroupsCompanion.insert(
            id: id,
            name: name,
            scheduleType: 'monthly',
            archivedAt: Value(archivedAt),
            createdAt: _createdAt,
            updatedAt: _createdAt,
          ),
        );
  }

  Future<void> addPerson(String id, String name) {
    return db
        .into(db.people)
        .insert(
          PeopleCompanion.insert(
            id: id,
            name: name,
            normalizedName: name.toLowerCase(),
            createdAt: _createdAt,
          ),
        );
  }

  Future<void> addRule({
    required String id,
    String kind = 'expense',
    int amount = 100000,
    String? groupId,
    String note = '',
    String frequency = 'monthly',
    required String startOn,
    String? endOn,
    required String nextDueOn,
    int? reminderDaysBefore,
    DateTime? pausedAt,
  }) {
    return db
        .into(db.recurringRules)
        .insert(
          RecurringRulesCompanion.insert(
            id: id,
            kind: kind,
            amount: amount,
            groupId: Value(groupId),
            note: Value(note),
            frequency: frequency,
            startOn: startOn,
            endOn: Value(endOn),
            nextDueOn: nextDueOn,
            mode: 'review',
            reminderDaysBefore: Value(reminderDaysBefore),
            pausedAt: Value(pausedAt),
            createdAt: _createdAt,
            updatedAt: _createdAt,
          ),
        );
  }

  Future<void> addDebt({
    required String id,
    required String personId,
    String direction = 'i_owe',
    String openedOn = '2026-11-20',
    String? dueOn,
    int? installmentAmount,
    int? reminderDaysBefore,
  }) {
    return db
        .into(db.debts)
        .insert(
          DebtsCompanion.insert(
            id: id,
            personId: personId,
            direction: direction,
            openedOn: openedOn,
            dueOn: Value(dueOn),
            installmentAmount: Value(installmentAmount),
            reminderDaysBefore: Value(reminderDaysBefore),
            createdAt: _createdAt,
            updatedAt: _createdAt,
          ),
        );
  }

  Future<void> addDebtEntry({
    required String id,
    required String debtId,
    required String kind,
    required int amount,
    String occurredOn = '2026-11-20',
  }) {
    return db
        .into(db.debtLedgerEntries)
        .insert(
          DebtLedgerEntriesCompanion.insert(
            id: id,
            kind: kind,
            debtId: debtId,
            amount: amount,
            occurredOn: occurredOn,
            createdAt: _createdAt,
          ),
        );
  }

  Future<void> addLedgerEntry({
    required String id,
    String kind = 'expense',
    int amount = 25000,
    required String occurredOn,
    DateTime? deletedAt,
  }) {
    return db
        .into(db.ledgerEntries)
        .insert(
          LedgerEntriesCompanion.insert(
            id: id,
            kind: kind,
            amount: amount,
            occurredOn: occurredOn,
            createdAt: _createdAt,
            updatedAt: _createdAt,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> seedDefaultData() async {
    await addGroup('g-bills', 'Tagihan');
    await addPerson('p-budi', 'Budi');
    await addRule(
      id: 'bill-1',
      groupId: 'g-bills',
      note: 'Internet',
      amount: 150000,
      startOn: '2026-01-20',
      nextDueOn: '2026-12-20',
      reminderDaysBefore: 2,
    );
    await addDebt(
      id: 'debt-1',
      personId: 'p-budi',
      direction: 'i_owe',
      dueOn: '2026-12-20',
      installmentAmount: 100000,
      reminderDaysBefore: 1,
    );
    await addDebtEntry(
      id: 'dle-1',
      debtId: 'debt-1',
      kind: 'borrow',
      amount: 500000,
    );
  }

  group('ReminderSettings', () {
    test('defaults are opt-in and off', () {
      const d = ReminderSettings.defaults;
      expect(d.enabled, isFalse);
      expect(d.reminderTime, '09:00');
      expect(d.dailyCheckinEnabled, isFalse);
      expect(d.dailyCheckinTime, '20:00');
      expect(d.weeklyRecapEnabled, isFalse);
      expect(d.weeklyRecapDay, 1);
      expect(d.weeklyRecapTime, '08:00');

      final parsed = ReminderSettings.fromMap(const {});
      expect(parsed.enabled, d.enabled);
      expect(parsed.reminderTime, d.reminderTime);
      expect(parsed.dailyCheckinEnabled, d.dailyCheckinEnabled);
      expect(parsed.dailyCheckinTime, d.dailyCheckinTime);
      expect(parsed.weeklyRecapEnabled, d.weeklyRecapEnabled);
      expect(parsed.weeklyRecapDay, d.weeklyRecapDay);
      expect(parsed.weeklyRecapTime, d.weeklyRecapTime);
    });

    test('parses valid values and serializes all keys', () {
      final parsed = ReminderSettings.fromMap(const {
        'notifications_enabled': 'true',
        'reminder_time': ' 7:05 ',
        'daily_checkin_enabled': 'true',
        'daily_checkin_time': '20:30',
        'weekly_recap_enabled': 'TRUE',
        'weekly_recap_day': '7',
        'weekly_recap_time': '06:15',
      });
      expect(parsed.enabled, isTrue);
      expect(parsed.reminderTime, '07:05');
      expect(parsed.dailyCheckinEnabled, isTrue);
      expect(parsed.dailyCheckinTime, '20:30');
      expect(parsed.weeklyRecapEnabled, isTrue);
      expect(parsed.weeklyRecapDay, 7);
      expect(parsed.weeklyRecapTime, '06:15');

      expect(parsed.toSettingsMap(), const {
        ReminderKeys.notificationsEnabled: 'true',
        ReminderKeys.reminderTime: '07:05',
        ReminderKeys.dailyCheckinEnabled: 'true',
        ReminderKeys.dailyCheckinTime: '20:30',
        ReminderKeys.weeklyRecapEnabled: 'true',
        ReminderKeys.weeklyRecapDay: '7',
        ReminderKeys.weeklyRecapTime: '06:15',
      });
    });

    test('falls back on invalid values', () {
      final parsed = ReminderSettings.fromMap(const {
        'notifications_enabled': 'maybe',
        'reminder_time': '25:00',
        'daily_checkin_enabled': 'yes',
        'daily_checkin_time': '8:5',
        'weekly_recap_enabled': '1',
        'weekly_recap_day': '8',
        'weekly_recap_time': 'noon',
      });
      expect(parsed.enabled, isFalse);
      expect(parsed.reminderTime, '09:00');
      expect(parsed.dailyCheckinEnabled, isFalse);
      expect(parsed.dailyCheckinTime, '20:00');
      expect(parsed.weeklyRecapEnabled, isFalse);
      expect(parsed.weeklyRecapDay, 1);
      expect(parsed.weeklyRecapTime, '08:00');

      expect(
        ReminderSettings.fromMap(const {
          'weekly_recap_day': '0',
        }).weeklyRecapDay,
        1,
      );
      expect(
        ReminderSettings.fromMap(const {
          'weekly_recap_day': 'abc',
        }).weeklyRecapDay,
        1,
      );
    });

    test('normalizeTime and hhmm helpers', () {
      expect(ReminderSettings.normalizeTime('7:05', '09:00'), '07:05');
      expect(ReminderSettings.normalizeTime('  23:59 ', '09:00'), '23:59');
      expect(ReminderSettings.normalizeTime('00:00', '09:00'), '00:00');
      expect(ReminderSettings.normalizeTime('24:00', '09:00'), '09:00');
      expect(ReminderSettings.normalizeTime('12:60', '09:00'), '09:00');
      expect(ReminderSettings.normalizeTime('12:5', '09:00'), '09:00');
      expect(ReminderSettings.normalizeTime('bad', '9:00'), '09:00');
      expect(ReminderSettings.normalizeTime('bad', '7:30'), '07:30');
      expect(ReminderSettings.normalizeTime(null, '20:00'), '20:00');
      expect(ReminderSettings.normalizeTime('bad', 'also-bad'), '09:00');
      expect(ReminderSettings.normalizeTime('', ''), '09:00');

      expect(ReminderSettings.hhmm(5, 7), '05:07');
      expect(ReminderSettings.hhmm(0, 0), '00:00');
      expect(ReminderSettings.hhmm(23, 59), '23:59');
    });

    test('copyWith overrides only the requested fields', () {
      final copy = _enabledSettings.copyWith(
        enabled: false,
        weeklyRecapDay: 5,
        weeklyRecapTime: '19:30',
      );
      expect(copy.enabled, isFalse);
      expect(copy.reminderTime, '09:00');
      expect(copy.dailyCheckinEnabled, isTrue);
      expect(copy.dailyCheckinTime, '20:00');
      expect(copy.weeklyRecapEnabled, isTrue);
      expect(copy.weeklyRecapDay, 5);
      expect(copy.weeklyRecapTime, '19:30');
    });
  });

  group('ReminderCoordinator disabled state', () {
    test(
      'disabled by default: cancels previous registry and schedules nothing',
      () async {
        await seedDefaultData();
        await db.upsertSetting(
          ReminderKeys.scheduleIds,
          jsonEncode([1002, 1003, 200001]),
        );

        await coordinator.resync();

        expect(gateway.initializeCalls, 1);
        expect(gateway.scheduled, isEmpty);
        expect(gateway.cancelled, [1002, 1003, 200001]);
        expect(await _registry(db), '[]');

        final settings = await coordinator.loadSettings();
        expect(settings.enabled, isFalse);
        expect(settings.reminderTime, '09:00');
        expect(settings.dailyCheckinEnabled, isFalse);
        expect(settings.weeklyRecapEnabled, isFalse);
      },
    );

    test('tolerates corrupt or mixed-type registry values', () async {
      await db.upsertSetting(ReminderKeys.scheduleIds, '{not-json');
      await coordinator.resync();
      expect(gateway.cancelled, isEmpty);
      expect(await _registry(db), '[]');

      await db.upsertSetting(
        ReminderKeys.scheduleIds,
        jsonEncode([1002, '200001', 3.0, 'oops', null, true]),
      );
      await coordinator.resync();
      expect(gateway.cancelled, [1002, 200001, 3]);
      expect(await _registry(db), '[]');
    });

    test(
      'disabling after being enabled cancels everything and clears registry',
      () async {
        await seedDefaultData();
        await coordinator.updateSettings(_enabledSettings);
        final firstIds = gateway.scheduled.map((n) => n.id).toList();
        expect(firstIds, hasLength(19));

        gateway.clearLog();
        final disabled = (await coordinator.loadSettings()).copyWith(
          enabled: false,
        );
        await coordinator.updateSettings(disabled);

        expect(gateway.scheduled, isEmpty);
        expect(gateway.cancelled.toSet(), firstIds.toSet());
        expect(await _registry(db), '[]');
      },
    );
  });

  group('ReminderCoordinator enabled scheduling', () {
    test('schedules bills, debts, daily check-ins and weekly recap', () async {
      await seedDefaultData();

      await coordinator.updateSettings(_enabledSettings);

      expect(gateway.initializeCalls, 1);
      expect(gateway.scheduled, hasLength(19));

      final byKind = <ReminderKind, List<PlannedNotification>>{};
      for (final n in gateway.scheduled) {
        byKind.putIfAbsent(n.kind, () => []).add(n);
      }
      expect(byKind[ReminderKind.recurring], hasLength(2));
      expect(byKind[ReminderKind.debt], hasLength(1));
      // 14 one-off days + repeating fallback.
      expect(byKind[ReminderKind.dailyCheckin], hasLength(15));
      expect(byKind[ReminderKind.weeklyRecap], hasLength(1));

      final bills = byKind[ReminderKind.recurring]!;
      expect(
        bills
            .map(
              (n) =>
                  '${n.id}|${n.triggerDate}|${n.triggerTime}|${n.payload}|${n.title}|${n.body}',
            )
            .toList(),
        [
          '${recurringNotificationId('bill-1', '2026-12-20')}|2026-12-18|09:00|chat|Pengingat tagihan|Internet jatuh tempo 20 Des · Rp150.000',
          '${recurringNotificationId('bill-1', '2027-01-20')}|2027-01-18|09:00|chat|Pengingat tagihan|Internet jatuh tempo 20 Jan · Rp150.000',
        ],
      );

      final debt = byKind[ReminderKind.debt]!.single;
      expect(debt.id, debtNotificationId('debt-1', '2026-12-20'));
      expect(debt.entityId, 'debt-1');
      expect(debt.triggerDate, '2026-12-19');
      expect(debt.triggerTime, '09:00');
      expect(debt.payload, 'debt:debt-1');
      expect(debt.title, 'Pengingat utang');
      expect(
        debt.body,
        'Cicilan ke Budi · cicilan Rp100.000 (sisa Rp500.000) · jatuh tempo besok',
      );

      final daily = byKind[ReminderKind.dailyCheckin]!;
      expect(daily.first.id, dailyCheckinNotificationId('2026-12-16'));
      expect(daily.first.triggerDate, '2026-12-16');
      expect(daily.first.triggerTime, '20:00');
      expect(daily.first.payload, 'chat');
      expect(daily.first.repeating, isFalse);

      final fallback = daily.last;
      expect(fallback.id, notificationIdDailyFallback);
      expect(fallback.triggerDate, '2026-12-30');
      expect(fallback.triggerTime, '20:00');
      expect(fallback.payload, 'chat');
      expect(fallback.repeating, isTrue);
      expect(fallback.repeatKind, 'daily');

      final weekly = byKind[ReminderKind.weeklyRecap]!.single;
      expect(weekly.id, notificationIdWeeklyRecap);
      expect(weekly.triggerDate, '2026-12-21');
      expect(weekly.triggerTime, '08:00');
      expect(weekly.payload, 'weekly_recap');
      expect(weekly.repeating, isTrue);
      expect(weekly.repeatKind, 'weekly');

      // Registry mirrors every scheduled id, including fallback and weekly.
      final registry = await _registryIds(db);
      expect(registry, gateway.scheduled.map((n) => n.id).toList());
      expect(registry, contains(notificationIdDailyFallback));
      expect(registry, contains(notificationIdWeeklyRecap));
      expect(registry.toSet(), hasLength(registry.length));

      final saved = await coordinator.loadSettings();
      expect(saved.enabled, isTrue);
      expect(saved.reminderTime, '09:00');
      expect(saved.dailyCheckinEnabled, isTrue);
      expect(saved.dailyCheckinTime, '20:00');
      expect(saved.weeklyRecapEnabled, isTrue);
      expect(saved.weeklyRecapDay, 1);
      expect(saved.weeklyRecapTime, '08:00');
    });

    test('resync cancels old ids before scheduling the new plan', () async {
      await seedDefaultData();
      await coordinator.updateSettings(_enabledSettings);
      final firstIds = gateway.scheduled.map((n) => n.id).toList();
      expect(firstIds, hasLength(19));

      gateway.clearLog();
      final next = (await coordinator.loadSettings()).copyWith(
        dailyCheckinEnabled: false,
        weeklyRecapEnabled: false,
      );
      await coordinator.updateSettings(next);

      expect(gateway.cancelled.toSet(), firstIds.toSet());
      expect(gateway.cancelled, hasLength(firstIds.length));
      // Only bills and the debt remain.
      expect(gateway.scheduled, hasLength(3));
      expect(
        gateway.scheduled.every(
          (n) =>
              n.kind == ReminderKind.recurring || n.kind == ReminderKind.debt,
        ),
        isTrue,
      );

      final lastCancel = gateway.events.lastIndexWhere(
        (e) => e.startsWith('cancel:'),
      );
      final firstSchedule = gateway.events.indexWhere(
        (e) => e.startsWith('schedule:'),
      );
      expect(lastCancel, isNonNegative);
      expect(firstSchedule, isNonNegative);
      expect(lastCancel, lessThan(firstSchedule));

      final registry = await _registryIds(db);
      expect(registry, gateway.scheduled.map((n) => n.id).toList());
      expect(registry, isNot(contains(notificationIdWeeklyRecap)));
      expect(registry, isNot(contains(notificationIdDailyFallback)));

      // A following resync stays consistent and initialize is only called once.
      gateway.clearLog();
      await coordinator.resync();
      expect(gateway.initializeCalls, 1);
      expect(gateway.cancelled.toSet(), registry.toSet());
      expect(gateway.scheduled, hasLength(3));
    });

    test('schedules survive a corrupt registry and overwrite it', () async {
      await seedDefaultData();
      await db.upsertSetting(ReminderKeys.scheduleIds, 'not json at all');

      await coordinator.updateSettings(_enabledSettings);

      expect(gateway.scheduled, hasLength(19));
      final registry = await _registryIds(db);
      expect(registry, gateway.scheduled.map((n) => n.id).toList());
    });

    test('skips only the notification that fails to schedule', () async {
      await seedDefaultData();
      final failingId = notificationIdWeeklyRecap;
      gateway.failScheduleIds.add(failingId);

      await coordinator.updateSettings(_enabledSettings);

      expect(gateway.scheduled, hasLength(18));
      expect(gateway.scheduled.map((n) => n.id), isNot(contains(failingId)));
      final registry = await _registryIds(db);
      expect(registry, hasLength(18));
      expect(registry, isNot(contains(failingId)));
      expect(registry, contains(notificationIdDailyFallback));
    });

    test('gateway initialize failure does not crash resync', () async {
      await seedDefaultData();
      gateway.initializeThrows = true;

      await expectLater(
        coordinator.updateSettings(_enabledSettings),
        completes,
      );

      expect(gateway.initializeCalls, 1);
      expect(gateway.scheduled, hasLength(19));
    });

    test('overlapping resync calls are serialized', () async {
      await seedDefaultData();
      await coordinator.updateSettings(_enabledSettings);
      final firstIds = gateway.scheduled.map((n) => n.id).toList();
      expect(firstIds, hasLength(19));
      gateway.clearLog();

      final gate = Completer<void>();
      gateway.scheduleGate = gate;
      final first = coordinator.resync();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Disable notifications in the DB while the first resync is in flight.
      await db.upsertSetting(ReminderKeys.notificationsEnabled, 'false');
      var secondCompleted = false;
      final second = coordinator.resync().then((_) {
        secondCompleted = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(secondCompleted, isFalse);

      gate.complete();
      gateway.scheduleGate = null;
      await first;
      await second;

      expect(secondCompleted, isTrue);
      expect(await _registry(db), '[]');
      // First resync scheduled the full plan, second cancelled those ids.
      expect(gateway.scheduled, hasLength(19));
      expect(gateway.cancelled.toSet(), firstIds.toSet());
      final lastSchedule = gateway.events.lastIndexWhere(
        (e) => e.startsWith('schedule:'),
      );
      final lastCancel = gateway.events.lastIndexWhere(
        (e) => e.startsWith('cancel:'),
      );
      expect(lastCancel, greaterThan(lastSchedule));
    });
  });

  group('ReminderCoordinator daily check-in skip', () {
    test('skips today when a non-deleted expense exists today', () async {
      await seedDefaultData();
      await addLedgerEntry(
        id: 'e-today',
        kind: 'expense',
        occurredOn: '2026-12-16',
      );
      final settings = _enabledSettings.copyWith(weeklyRecapEnabled: false);

      await coordinator.updateSettings(settings);

      final todayId = dailyCheckinNotificationId('2026-12-16');
      final daily = gateway.scheduled
          .where((n) => n.kind == ReminderKind.dailyCheckin)
          .toList();
      expect(daily, hasLength(14)); // 13 one-offs + fallback
      expect(daily.map((n) => n.id), isNot(contains(todayId)));
      expect(daily.first.triggerDate, '2026-12-17');
      final fallback = daily.last;
      expect(fallback.id, notificationIdDailyFallback);
      expect(fallback.triggerDate, '2026-12-30');
      expect(fallback.repeating, isTrue);

      final registry = await _registryIds(db);
      expect(registry, isNot(contains(todayId)));
      expect(registry, contains(notificationIdDailyFallback));
      expect(
        gateway.scheduled.map((n) => n.id).toSet(),
        hasLength(gateway.scheduled.length),
      );
    });

    test(
      'soft-deleted entries and entries on other days do not skip',
      () async {
        await seedDefaultData();
        await addLedgerEntry(
          id: 'e-deleted',
          kind: 'expense',
          occurredOn: '2026-12-16',
          deletedAt: DateTime(2026, 12, 16, 9, 0),
        );
        await addLedgerEntry(
          id: 'e-yesterday',
          kind: 'expense',
          occurredOn: '2026-12-15',
        );
        final settings = _enabledSettings.copyWith(weeklyRecapEnabled: false);

        await coordinator.updateSettings(settings);

        final todayId = dailyCheckinNotificationId('2026-12-16');
        final daily = gateway.scheduled
            .where((n) => n.kind == ReminderKind.dailyCheckin)
            .toList();
        // 14 one-offs + fallback.
        expect(daily, hasLength(15));
        expect(daily.map((n) => n.id), contains(todayId));
        expect(await _registryIds(db), contains(todayId));
      },
    );

    test('a non-deleted income today also skips today check-in', () async {
      await seedDefaultData();
      final settings = _enabledSettings.copyWith(weeklyRecapEnabled: false);
      await coordinator.updateSettings(settings);
      expect(
        await _registryIds(db),
        contains(dailyCheckinNotificationId('2026-12-16')),
      );

      await addLedgerEntry(
        id: 'i-today',
        kind: 'income',
        amount: 500000,
        occurredOn: '2026-12-16',
      );
      gateway.clearLog();
      await coordinator.resync();

      final todayId = dailyCheckinNotificationId('2026-12-16');
      final daily = gateway.scheduled
          .where((n) => n.kind == ReminderKind.dailyCheckin)
          .toList();
      expect(daily, hasLength(14));
      expect(daily.map((n) => n.id), isNot(contains(todayId)));
      expect(daily.first.triggerDate, '2026-12-17');
      expect(await _registryIds(db), isNot(contains(todayId)));
    });
  });

  group('ReminderCoordinator input gathering', () {
    test(
      'filters ineligible rules/debts and resolves labels and balances',
      () async {
        await addGroup('g-bills', 'Tagihan');
        await addGroup('g-archived', 'Arsip', archivedAt: _createdAt);
        await addPerson('p-budi', 'Budi');
        await addPerson('p-sari', 'Sari');
        await addPerson('p-andi', 'Andi');

        // Valid expense rule with blank note -> group name label; endOn stops
        // next month's occurrence.
        await addRule(
          id: 'valid-expense',
          groupId: 'g-bills',
          note: '   ',
          amount: 100000,
          startOn: '2026-12-28',
          endOn: '2026-12-31',
          nextDueOn: '2026-12-28',
          reminderDaysBefore: 3,
        );
        // Valid income rule with blank note -> localized income label.
        await addRule(
          id: 'valid-income',
          kind: 'income',
          amount: 2000000,
          note: '  ',
          startOn: '2026-12-25',
          endOn: '2026-12-31',
          nextDueOn: '2026-12-25',
          reminderDaysBefore: 1,
        );
        // Expense rule with note -> note wins over group name.
        await addRule(
          id: 'note-wins',
          groupId: 'g-bills',
          note: 'Listrik',
          amount: 250000,
          startOn: '2026-12-27',
          endOn: '2026-12-31',
          nextDueOn: '2026-12-27',
          reminderDaysBefore: 1,
        );
        // Ineligible rules.
        await addRule(
          id: 'missing-group',
          groupId: 'does-not-exist',
          startOn: '2026-12-20',
          nextDueOn: '2026-12-20',
          reminderDaysBefore: 1,
        );
        await addRule(
          id: 'archived-group',
          groupId: 'g-archived',
          startOn: '2026-12-20',
          nextDueOn: '2026-12-20',
          reminderDaysBefore: 1,
        );
        await addRule(
          id: 'paused',
          groupId: 'g-bills',
          startOn: '2026-12-20',
          nextDueOn: '2026-12-20',
          reminderDaysBefore: 1,
          pausedAt: _createdAt,
        );
        await addRule(
          id: 'no-lead',
          groupId: 'g-bills',
          startOn: '2026-12-20',
          nextDueOn: '2026-12-20',
        );
        await addRule(
          id: 'beyond-horizon',
          groupId: 'g-bills',
          note: 'Too far',
          startOn: '2027-03-01',
          nextDueOn: '2027-03-01',
          reminderDaysBefore: 1,
        );

        // Valid debt with a partial settlement (balance 200000).
        await addDebt(
          id: 'debt-open',
          personId: 'p-budi',
          direction: 'i_owe',
          dueOn: '2026-12-22',
          installmentAmount: 50000,
          reminderDaysBefore: 2,
        );
        await addDebtEntry(
          id: 'd-open-1',
          debtId: 'debt-open',
          kind: 'borrow',
          amount: 300000,
        );
        await addDebtEntry(
          id: 'd-open-2',
          debtId: 'debt-open',
          kind: 'repay',
          amount: 100000,
          occurredOn: '2026-12-01',
        );
        // Settled debt (balance 0) -> skipped.
        await addDebt(
          id: 'debt-settled',
          personId: 'p-budi',
          direction: 'owed_to_me',
          dueOn: '2026-12-22',
          reminderDaysBefore: 2,
        );
        await addDebtEntry(
          id: 'd-settled-1',
          debtId: 'debt-settled',
          kind: 'lend',
          amount: 100000,
        );
        await addDebtEntry(
          id: 'd-settled-2',
          debtId: 'debt-settled',
          kind: 'collect',
          amount: 100000,
          occurredOn: '2026-12-02',
        );
        // Missing due date or lead -> skipped.
        await addDebt(
          id: 'debt-no-due',
          personId: 'p-sari',
          dueOn: null,
          reminderDaysBefore: 2,
        );
        await addDebtEntry(
          id: 'd-no-due-1',
          debtId: 'debt-no-due',
          kind: 'borrow',
          amount: 50000,
        );
        await addDebt(
          id: 'debt-no-lead',
          personId: 'p-andi',
          dueOn: '2026-12-22',
          reminderDaysBefore: null,
        );
        await addDebtEntry(
          id: 'd-no-lead-1',
          debtId: 'debt-no-lead',
          kind: 'borrow',
          amount: 50000,
        );

        final settings = const ReminderSettings(
          enabled: true,
          reminderTime: '09:00',
          dailyCheckinEnabled: false,
          dailyCheckinTime: '20:00',
          weeklyRecapEnabled: false,
          weeklyRecapDay: 1,
          weeklyRecapTime: '08:00',
        );
        await coordinator.updateSettings(settings);

        expect(gateway.scheduled, hasLength(4));
        final byEntity = {for (final n in gateway.scheduled) n.entityId: n};

        final expense = byEntity['valid-expense']!;
        expect(expense.kind, ReminderKind.recurring);
        expect(expense.triggerDate, '2026-12-25');
        expect(expense.triggerTime, '09:00');
        expect(expense.body, 'Tagihan jatuh tempo 28 Des · Rp100.000');

        final income = byEntity['valid-income']!;
        expect(income.triggerDate, '2026-12-24');
        expect(income.body, 'Pemasukan jatuh tempo besok · Rp2.000.000');

        final noteWins = byEntity['note-wins']!;
        expect(noteWins.triggerDate, '2026-12-26');
        expect(noteWins.body, 'Listrik jatuh tempo besok · Rp250.000');

        final debt = byEntity['debt-open']!;
        expect(debt.kind, ReminderKind.debt);
        expect(debt.triggerDate, '2026-12-20');
        expect(debt.payload, 'debt:debt-open');
        expect(
          debt.body,
          'Cicilan ke Budi · cicilan Rp50.000 (sisa Rp200.000) · jatuh tempo 22 Des',
        );

        expect(byEntity.keys.toSet(), {
          'valid-expense',
          'valid-income',
          'note-wins',
          'debt-open',
        });

        // Locale from the `language` setting switches labels to English.
        gateway.clearLog();
        await db.upsertSetting('language', 'en');
        await coordinator.resync();
        final english = {for (final n in gateway.scheduled) n.entityId: n};
        expect(
          english['valid-income']!.body,
          'Income due tomorrow · Rp2,000,000',
        );
        expect(
          english['valid-expense']!.body,
          'Tagihan due 28 Dec · Rp100,000',
        );
        expect(english['note-wins']!.body, 'Listrik due tomorrow · Rp250,000');
        expect(
          english['debt-open']!.body,
          'You owe Budi · installment Rp50,000 (left Rp200,000) · due 22 Dec',
        );

        // Explicit localeCode overrides the persisted language setting.
        gateway.clearLog();
        await db.upsertSetting('language', 'id');
        await coordinator.resync(localeCode: 'en');
        final overridden = {for (final n in gateway.scheduled) n.entityId: n};
        expect(
          overridden['valid-income']!.body,
          'Income due tomorrow · Rp2,000,000',
        );

        // Unknown language setting defaults to Indonesian; buildPlanForTesting
        // exposes the pure plan with explicit locale.
        gateway.clearLog();
        await (db.delete(
          db.appSettings,
        )..where((t) => t.key.equals('language'))).go();
        await coordinator.resync();
        final indonesian = {for (final n in gateway.scheduled) n.entityId: n};
        expect(
          indonesian['valid-income']!.body,
          'Pemasukan jatuh tempo besok · Rp2.000.000',
        );

        final plan = await coordinator.buildPlanForTesting(localeCode: 'en');
        expect(plan.notifications, hasLength(4));
        final planIncome = plan.notifications.firstWhere(
          (n) => n.entityId == 'valid-income',
        );
        expect(planIncome.body, 'Income due tomorrow · Rp2,000,000');
      },
    );
  });

  group('ReminderCoordinator settings, permissions and payloads', () {
    test(
      'invalid stored settings fall back and normalization applies on save',
      () async {
        await db.upsertSetting(ReminderKeys.notificationsEnabled, 'yes');
        await db.upsertSetting(ReminderKeys.reminderTime, '25:99');
        await db.upsertSetting(ReminderKeys.dailyCheckinEnabled, 'TRUE');
        await db.upsertSetting(ReminderKeys.dailyCheckinTime, '8:5');
        await db.upsertSetting(ReminderKeys.weeklyRecapEnabled, '1');
        await db.upsertSetting(ReminderKeys.weeklyRecapDay, '0');
        await db.upsertSetting(ReminderKeys.weeklyRecapTime, 'noon');

        final loaded = await coordinator.loadSettings();
        expect(loaded.enabled, isFalse);
        expect(loaded.reminderTime, '09:00');
        expect(loaded.dailyCheckinEnabled, isTrue);
        expect(loaded.dailyCheckinTime, '20:00');
        expect(loaded.weeklyRecapEnabled, isFalse);
        expect(loaded.weeklyRecapDay, 1);
        expect(loaded.weeklyRecapTime, '08:00');

        // Nothing is scheduled because the stored notifications_enabled fell back
        // to false.
        await coordinator.resync();
        expect(gateway.scheduled, isEmpty);

        // updateSettings normalizes before persisting.
        await coordinator.updateSettings(
          const ReminderSettings(
            enabled: false,
            reminderTime: '7:05',
            dailyCheckinEnabled: false,
            dailyCheckinTime: 'bad',
            weeklyRecapEnabled: false,
            weeklyRecapDay: 9,
            weeklyRecapTime: '25:00',
          ),
        );
        expect(await db.getSetting(ReminderKeys.notificationsEnabled), 'false');
        expect(await db.getSetting(ReminderKeys.reminderTime), '07:05');
        expect(await db.getSetting(ReminderKeys.dailyCheckinEnabled), 'false');
        expect(await db.getSetting(ReminderKeys.dailyCheckinTime), '20:00');
        expect(await db.getSetting(ReminderKeys.weeklyRecapEnabled), 'false');
        expect(await db.getSetting(ReminderKeys.weeklyRecapDay), '1');
        expect(await db.getSetting(ReminderKeys.weeklyRecapTime), '08:00');
      },
    );

    test(
      'permissions, launch payload and payload stream delegate to gateway',
      () async {
        gateway.permission = false;
        expect(await coordinator.hasPermission(), isFalse);
        expect(gateway.hasPermissionCalls, 1);

        gateway.permissionRequestResult = true;
        expect(await coordinator.requestPermission(), isTrue);
        expect(gateway.requestPermissionCalls, 1);
        expect(await coordinator.hasPermission(), isTrue);
        expect(gateway.hasPermissionCalls, 2);
        // Coordinator initializes the gateway once for all calls.
        expect(gateway.initializeCalls, 1);

        final received = <String>[];
        final subscription = coordinator.payloads.listen(received.add);
        gateway.payloadController.add('debt:debt-1');
        gateway.payloadController.add('chat');
        gateway.payloadController.add('weekly_recap');
        await Future<void>.delayed(Duration.zero);
        expect(received, ['debt:debt-1', 'chat', 'weekly_recap']);

        gateway.launchPayload = 'weekly_recap';
        expect(await coordinator.takeLaunchPayload(), 'weekly_recap');
        expect(await coordinator.takeLaunchPayload(), isNull);
        await subscription.cancel();
        await gateway.payloadController.close();
      },
    );
  });

  group('gateway implementations', () {
    test('NoopNotificationGateway is inert', () async {
      const noop = NoopNotificationGateway();
      await noop.initialize();
      expect(await noop.hasPermission(), isFalse);
      expect(await noop.requestPermission(), isFalse);
      await noop.cancelIds([1, 2]);
      await noop.schedule(
        const PlannedNotification(
          id: 1,
          kind: ReminderKind.dailyCheckin,
          triggerDate: '2026-12-16',
          triggerTime: '20:00',
          payload: 'chat',
          title: 't',
          body: 'b',
        ),
      );
      expect(await noop.takeLaunchPayload(), isNull);
      expect(await noop.payloads.toList(), isEmpty);
    });

    test(
      'FlutterLocalNotificationGateway is a safe no-op off Android',
      () async {
        final real = FlutterLocalNotificationGateway();
        await expectLater(real.initialize(), completes);
        expect(await real.hasPermission(), isFalse);
        expect(await real.requestPermission(), isFalse);
        await expectLater(real.cancelIds([1, 2]), completes);
        expect(await real.takeLaunchPayload(), isNull);
        expect(real.payloads, isA<Stream<String>>());
        await expectLater(
          real.schedule(
            const PlannedNotification(
              id: 2,
              kind: ReminderKind.weeklyRecap,
              triggerDate: '2026-12-21',
              triggerTime: '08:00',
              payload: 'weekly_recap',
              title: 't',
              body: 'b',
              repeating: true,
              repeatKind: 'weekly',
            ),
          ),
          throwsA(isA<StateError>()),
        );
      },
    );
  });
}
