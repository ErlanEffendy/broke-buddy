import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/recurring_service.dart';
import 'package:broke_buddy/domain/chat_payload.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/domain/recurrence_math.dart';
import 'package:broke_buddy/domain/recurring_payload.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher throwsLedger(String code, {String? detail}) {
  final base = isA<LedgerException>().having((e) => e.code, 'code', code);
  return throwsA(
    detail == null ? base : base.having((e) => e.detail, 'detail', detail),
  );
}

void main() {
  late AppDatabase db;
  late LedgerService ledger;
  late RecurringService recurring;
  late DateTime clock;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    clock = DateTime(2026, 12, 21, 10);
    db = AppDatabase(NativeDatabase.memory());
    ledger = LedgerService(db, clock: () => clock);
    recurring = RecurringService(db, ledger);
    await ledger.ensureSeeded(languageCode: 'id');
  });

  tearDown(() async {
    await db.close();
  });

  Future<ExpenseGroup> groupNamed(String name) async =>
      (await ledger.allGroups()).firstWhere((g) => g.name == name);

  Future<ExpenseGroup> createMonthlyGroup({
    String name = 'Langganan',
    String cycleStartDate = '2026-01-01',
  }) {
    return ledger.createGroup(
      name: name,
      emoji: '',
      colorValue: 0xFF123456,
      scheduleType: scheduleMonthly,
      cycleStartDate: cycleStartDate,
    );
  }

  Future<ExpenseGroup> createFixedGroup({
    String name = 'Liburan',
    String startDate = '2026-12-10',
    String endDate = '2026-12-17',
  }) {
    return ledger.createGroup(
      name: name,
      emoji: '',
      colorValue: 0xFF123456,
      scheduleType: scheduleFixed,
      startDate: startDate,
      endDate: endDate,
      budgetAmount: 1000000,
    );
  }

  group('payload', () {
    test(
      'snapshot and due payload round-trip and tolerate malformed input',
      () {
        const snapshot = RecurringSnapshot(
          mode: recurringModeReview,
          kind: 'expense',
          amount: 25000,
          groupId: 'g1',
          note: 'nasi',
          dueOn: '2026-12-20',
          frequency: 'monthly',
        );
        final decodedSnapshot = RecurringSnapshot.decode(snapshot.encode())!;
        expect(decodedSnapshot.mode, recurringModeReview);
        expect(decodedSnapshot.kind, 'expense');
        expect(decodedSnapshot.amount, 25000);
        expect(decodedSnapshot.groupId, 'g1');
        expect(decodedSnapshot.note, 'nasi');
        expect(decodedSnapshot.dueOn, '2026-12-20');
        expect(decodedSnapshot.frequency, 'monthly');
        expect(RecurringSnapshot.decode(null), isNull);
        expect(RecurringSnapshot.decode(''), isNull);
        expect(RecurringSnapshot.decode('not-json'), isNull);
        expect(RecurringSnapshot.decode('[]'), isNull);

        const payload = RecurringDuePayload(
          occurrenceId: 'o1',
          ruleId: 'r1',
          dueOn: '2026-12-20',
          kind: 'expense',
          amount: 25000,
          groupId: 'g1',
          note: 'nasi',
          mode: recurringModeReview,
          status: recurringStatusPendingReview,
        );
        final decoded = RecurringDuePayload.decode(payload.encode())!;
        expect(decoded.occurrenceId, 'o1');
        expect(decoded.ruleId, 'r1');
        expect(decoded.dueOn, '2026-12-20');
        expect(decoded.kind, 'expense');
        expect(decoded.amount, 25000);
        expect(decoded.groupId, 'g1');
        expect(decoded.note, 'nasi');
        expect(decoded.mode, recurringModeReview);
        expect(decoded.status, recurringStatusPendingReview);

        final skipped = decoded.copyWith(status: recurringStatusSkipped);
        expect(skipped.status, recurringStatusSkipped);
        expect(skipped.occurrenceId, 'o1');
        expect(skipped.amount, 25000);

        final fromSnapshot = RecurringDuePayload.fromSnapshot(
          occurrenceId: 'o2',
          ruleId: 'r2',
          snapshot: snapshot,
        );
        expect(fromSnapshot.occurrenceId, 'o2');
        expect(fromSnapshot.ruleId, 'r2');
        expect(fromSnapshot.dueOn, '2026-12-20');
        expect(fromSnapshot.amount, 25000);
        expect(fromSnapshot.note, 'nasi');
        expect(fromSnapshot.status, recurringStatusPendingReview);

        expect(RecurringDuePayload.decode(null), isNull);
        expect(RecurringDuePayload.decode('nope'), isNull);
        expect(RecurringDuePayload.decode('[]'), isNull);
        final tolerant = RecurringDuePayload.decode('{}')!;
        expect(tolerant.occurrenceId, '');
        expect(tolerant.amount, 0);
        expect(tolerant.status, recurringStatusPendingReview);
      },
    );
  });

  group('rule CRUD and validation', () {
    test(
      'createRule validates inputs and stores normalized defaults',
      () async {
        final food = await groupNamed('Makan');
        final first = await recurring.createRule(
          type: EntryType.expense,
          amount: 25000,
          groupId: food.id,
          note: '  Kopi pagi  ',
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
        );
        expect(first.id, isNotEmpty);
        expect(first.kind, 'expense');
        expect(first.amount, 25000);
        expect(first.groupId, food.id);
        expect(first.note, 'Kopi pagi');
        expect(first.frequency, 'monthly');
        expect(first.startOn, '2026-12-20');
        expect(first.endOn, isNull);
        expect(first.nextDueOn, '2026-12-20');
        expect(first.mode, recurringModeAuto);
        expect(first.reminderDaysBefore, isNull);
        expect(first.pausedAt, isNull);
        expect(first.createdAt, clock);
        expect(first.updatedAt, clock);

        clock = DateTime(2026, 12, 21, 11);
        final second = await recurring.createRule(
          type: EntryType.income,
          amount: 500000,
          groupId: food.id,
          note: '  gaji  ',
          frequency: RecurrenceFrequency.weekly,
          startOn: '2026-12-21',
          endOn: '2026-12-21',
          mode: recurringModeReview,
          reminderDaysBefore: 30,
        );
        expect(second.kind, 'income');
        expect(second.groupId, isNull);
        expect(second.note, 'gaji');
        expect(second.frequency, 'weekly');
        expect(second.endOn, '2026-12-21');
        expect(second.reminderDaysBefore, 30);
        expect(second.mode, recurringModeReview);
        expect(second.createdAt, clock);

        final rules = await recurring.allRules();
        expect(rules.map((r) => r.id).toList(), [second.id, first.id]);

        await expectLater(
          recurring.createRule(
            type: EntryType.debtBorrow,
            amount: 10000,
            groupId: food.id,
            frequency: RecurrenceFrequency.monthly,
            startOn: '2026-12-20',
          ),
          throwsLedger('invalidRule', detail: 'typeInvalid'),
        );
        for (final bad in [0, -5, 1000000000000]) {
          await expectLater(
            recurring.createRule(
              type: EntryType.expense,
              amount: bad,
              groupId: food.id,
              frequency: RecurrenceFrequency.monthly,
              startOn: '2026-12-20',
            ),
            throwsLedger('invalidDraft', detail: 'amountInvalid'),
          );
        }
        await expectLater(
          recurring.createRule(
            type: EntryType.expense,
            amount: 10000,
            frequency: RecurrenceFrequency.monthly,
            startOn: '2026-12-20',
          ),
          throwsLedger('groupNotFound'),
        );
        await expectLater(
          recurring.createRule(
            type: EntryType.expense,
            amount: 10000,
            groupId: 'missing-group',
            frequency: RecurrenceFrequency.monthly,
            startOn: '2026-12-20',
          ),
          throwsLedger('groupNotFound'),
        );
        final transport = await groupNamed('Transport');
        await ledger.setGroupArchived(transport.id, true);
        await expectLater(
          recurring.createRule(
            type: EntryType.expense,
            amount: 10000,
            groupId: transport.id,
            frequency: RecurrenceFrequency.monthly,
            startOn: '2026-12-20',
          ),
          throwsLedger('groupArchived'),
        );
        for (final badStart in ['', 'not-a-date', '2026-02-30', '2026-2-1']) {
          await expectLater(
            recurring.createRule(
              type: EntryType.expense,
              amount: 10000,
              groupId: food.id,
              frequency: RecurrenceFrequency.monthly,
              startOn: badStart,
            ),
            throwsLedger('invalidStartOn'),
          );
        }
        for (final badEnd in ['2026-12-19', 'not-a-date', '2026-02-30']) {
          await expectLater(
            recurring.createRule(
              type: EntryType.expense,
              amount: 10000,
              groupId: food.id,
              frequency: RecurrenceFrequency.monthly,
              startOn: '2026-12-20',
              endOn: badEnd,
            ),
            throwsLedger('invalidEndOn'),
          );
        }
        await expectLater(
          recurring.createRule(
            type: EntryType.expense,
            amount: 10000,
            groupId: food.id,
            frequency: RecurrenceFrequency.monthly,
            startOn: '2026-12-20',
            mode: 'sometimes',
          ),
          throwsLedger('invalidMode'),
        );
        for (final badReminder in [-1, 31]) {
          await expectLater(
            recurring.createRule(
              type: EntryType.expense,
              amount: 10000,
              groupId: food.id,
              frequency: RecurrenceFrequency.monthly,
              startOn: '2026-12-20',
              reminderDaysBefore: badReminder,
            ),
            throwsLedger('invalidReminder'),
          );
        }
        // reminder 0 and 30 are inclusive bounds; both are accepted.
        final zeroReminder = await recurring.createRule(
          type: EntryType.expense,
          amount: 10000,
          groupId: food.id,
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          reminderDaysBefore: 0,
        );
        expect(zeroReminder.reminderDaysBefore, 0);
        expect((await recurring.allRules()).length, 3);
      },
    );

    test(
      'updateRule validates effective values and clears nullable fields',
      () async {
        final food = await groupNamed('Makan');
        final transport = await groupNamed('Transport');
        final created = await recurring.createRule(
          type: EntryType.expense,
          amount: 25000,
          groupId: food.id,
          note: 'lama',
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          mode: recurringModeReview,
          reminderDaysBefore: 2,
        );

        clock = DateTime(2026, 12, 21, 11);
        var updated = await recurring.updateRule(
          created.id,
          amount: 30000,
          groupId: transport.id,
          note: '  baru  ',
          mode: recurringModeAuto,
          reminderDaysBefore: null,
          endOn: '2027-01-20',
        );
        expect(updated.kind, 'expense');
        expect(updated.amount, 30000);
        expect(updated.groupId, transport.id);
        expect(updated.note, 'baru');
        expect(updated.mode, recurringModeAuto);
        expect(updated.reminderDaysBefore, isNull);
        expect(updated.endOn, '2027-01-20');
        expect(updated.frequency, 'monthly');
        expect(updated.startOn, '2026-12-20');
        expect(updated.nextDueOn, '2026-12-20');
        expect(updated.pausedAt, isNull);
        expect(updated.createdAt, created.createdAt);
        expect(updated.updatedAt, clock);

        updated = await recurring.updateRule(created.id, reminderDaysBefore: 5);
        expect(updated.reminderDaysBefore, 5);
        expect(updated.amount, 30000);
        expect(updated.note, 'baru');
        expect(updated.groupId, transport.id);

        updated = await recurring.updateRule(created.id, endOn: null);
        expect(updated.endOn, isNull);

        updated = await recurring.updateRule(
          created.id,
          type: EntryType.income,
        );
        expect(updated.kind, 'income');
        expect(updated.groupId, isNull);

        await expectLater(
          recurring.updateRule(created.id, type: EntryType.expense),
          throwsLedger('groupNotFound'),
        );
        updated = await recurring.updateRule(
          created.id,
          type: EntryType.expense,
          groupId: food.id,
        );
        expect(updated.kind, 'expense');
        expect(updated.groupId, food.id);

        await expectLater(
          recurring.updateRule('missing-rule', amount: 1000),
          throwsLedger('ruleNotFound'),
        );
        await expectLater(
          recurring.updateRule(created.id, amount: 0),
          throwsLedger('invalidDraft', detail: 'amountInvalid'),
        );
        await expectLater(
          recurring.updateRule(created.id, mode: 'weird'),
          throwsLedger('invalidMode'),
        );
        await expectLater(
          recurring.updateRule(created.id, reminderDaysBefore: 31),
          throwsLedger('invalidReminder'),
        );
        await expectLater(
          recurring.updateRule(created.id, endOn: '2026-12-19'),
          throwsLedger('invalidEndOn'),
        );
        await expectLater(
          recurring.updateRule(created.id, endOn: '2026-02-30'),
          throwsLedger('invalidEndOn'),
        );

        // Failed updates left the rule untouched.
        final stored = (await recurring.getRule(created.id))!;
        expect(stored.amount, 30000);
        expect(stored.mode, recurringModeAuto);
        expect(stored.reminderDaysBefore, 5);
        expect(stored.endOn, isNull);
      },
    );

    test(
      'pending cards keep frozen snapshots while future ones use edits',
      () async {
        final food = await groupNamed('Makan');
        final rule = await recurring.createRule(
          type: EntryType.expense,
          amount: 25000,
          groupId: food.id,
          note: 'lama',
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          mode: recurringModeReview,
        );
        expect(await recurring.processDue(), 1);
        final pending = (await recurring.occurrencesForRule(rule.id)).single;
        expect(pending.status, recurringStatusPendingReview);
        var snapshot = RecurringSnapshot.decode(pending.snapshot)!;
        expect(snapshot.amount, 25000);
        expect(snapshot.note, 'lama');

        clock = DateTime(2026, 12, 21, 11);
        final updated = await recurring.updateRule(
          rule.id,
          amount: 40000,
          note: 'baru',
          endOn: '2027-01-31',
        );
        expect(updated.amount, 40000);
        expect(updated.note, 'baru');
        expect(updated.startOn, '2026-12-20');
        expect(updated.frequency, 'monthly');
        expect(updated.nextDueOn, '2027-01-20');

        var occurrences = await recurring.occurrencesForRule(rule.id);
        expect(occurrences.length, 1);
        expect(occurrences.single.id, pending.id);
        expect(occurrences.single.status, recurringStatusPendingReview);
        snapshot = RecurringSnapshot.decode(occurrences.single.snapshot)!;
        expect(snapshot.amount, 25000);
        expect(snapshot.note, 'lama');

        final receipt = await recurring.confirmOccurrence(pending.id);
        expect(receipt.amount, 25000);
        expect(receipt.note, 'lama');

        clock = DateTime(2027, 1, 21, 10);
        expect(await recurring.processDue(), 1);
        occurrences = await recurring.occurrencesForRule(rule.id);
        expect(occurrences.map((o) => o.dueOn).toList(), [
          '2026-12-20',
          '2027-01-20',
        ]);
        final janSnapshot = RecurringSnapshot.decode(
          occurrences.last.snapshot,
        )!;
        expect(janSnapshot.amount, 40000);
        expect(janSnapshot.note, 'baru');

        var current = (await recurring.getRule(rule.id))!;
        expect(current.nextDueOn, '2027-02-20');
        // An endOn earlier than nextDueOn is allowed and simply ends future
        // materialization.
        current = await recurring.updateRule(rule.id, endOn: '2027-01-31');
        expect(current.endOn, '2027-01-31');
        expect(current.nextDueOn, '2027-02-20');
        clock = DateTime(2027, 3, 21, 10);
        expect(await recurring.processDue(), 0);
        expect((await recurring.occurrencesForRule(rule.id)).length, 2);
      },
    );

    test('setPaused pauses and resumes with timestamps', () async {
      final food = await groupNamed('Makan');
      final rule = await recurring.createRule(
        type: EntryType.expense,
        amount: 25000,
        groupId: food.id,
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-20',
      );
      await expectLater(
        recurring.setPaused('missing', true),
        throwsLedger('ruleNotFound'),
      );
      await recurring.setPaused(rule.id, true);
      var stored = (await recurring.getRule(rule.id))!;
      expect(stored.pausedAt, clock);
      expect(stored.updatedAt, clock);

      expect(await recurring.processDue(), 0);
      expect(await recurring.occurrencesForRule(rule.id), isEmpty);
      expect(await db.select(db.ledgerEntries).get(), isEmpty);
      expect((await recurring.getRule(rule.id))!.nextDueOn, '2026-12-20');

      clock = DateTime(2026, 12, 21, 10, 30);
      await recurring.setPaused(rule.id, false);
      stored = (await recurring.getRule(rule.id))!;
      expect(stored.pausedAt, isNull);
      expect(stored.updatedAt, clock);

      expect(await recurring.processDue(), 1);
      expect(await db.select(db.ledgerEntries).get(), hasLength(1));
      expect((await recurring.getRule(rule.id))!.nextDueOn, '2027-01-20');
    });

    test(
      'deleteRule removes pending cards and keeps posted receipts',
      () async {
        final food = await groupNamed('Makan');
        final rule = await recurring.createRule(
          type: EntryType.expense,
          amount: 25000,
          groupId: food.id,
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          mode: recurringModeReview,
        );
        expect(await recurring.processDue(), 1);
        final decOcc = (await recurring.occurrencesForRule(rule.id)).single;
        final receipt = await recurring.confirmOccurrence(decOcc.id);
        final receiptMessageId = decOcc.chatMessageId!;

        clock = DateTime(2027, 1, 21, 10);
        expect(await recurring.processDue(), 1);
        final before = await recurring.occurrencesForRule(rule.id);
        expect(before.length, 2);
        final janOcc = before.last;
        expect(janOcc.dueOn, '2027-01-20');
        final pendingMessageId = janOcc.chatMessageId!;
        expect(await db.select(db.chatMessages).get(), hasLength(2));

        await recurring.deleteRule(rule.id);
        expect(await recurring.getRule(rule.id), isNull);
        final remaining = await recurring.occurrencesForRule(rule.id);
        expect(remaining.length, 1);
        expect(remaining.single.id, decOcc.id);
        expect(remaining.single.status, recurringStatusPosted);
        expect(remaining.single.chatMessageId, receiptMessageId);
        expect(await recurring.pendingOccurrences(), isEmpty);
        expect(await db.select(db.recurringOccurrences).get(), hasLength(1));

        final chats = await db.select(db.chatMessages).get();
        expect(chats.length, 1);
        expect(chats.single.id, receiptMessageId);
        expect(chats.single.id, isNot(pendingMessageId));
        expect(chats.single.kind, chatKindReceipt);
        final receiptPayload = ChatReceiptPayload.decode(chats.single.payload);
        expect(receiptPayload.items.single.entryId, receipt.entryId);

        final entries = await db.select(db.ledgerEntries).get();
        expect(entries.length, 1);
        expect(entries.single.id, receipt.entryId);

        // Deleting a missing rule is a no-op.
        await recurring.deleteRule(rule.id);
        await recurring.deleteRule('missing');
      },
    );
  });

  group('processDue auto rules', () {
    test('auto monthly expense posts due entry and is idempotent', () async {
      final food = await groupNamed('Makan');
      final decPeriod = await ledger.ensurePeriodForDate(
        food,
        DateTime(2026, 12, 21),
      );
      final rule = await recurring.createRule(
        type: EntryType.expense,
        amount: 25000,
        groupId: food.id,
        note: 'langganan',
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-20',
      );

      expect(await recurring.processDue(), 1);
      var stored = (await recurring.getRule(rule.id))!;
      expect(stored.nextDueOn, '2027-01-20');

      var occurrences = await recurring.occurrencesForRule(rule.id);
      expect(occurrences.length, 1);
      var occurrence = occurrences.single;
      expect(occurrence.dueOn, '2026-12-20');
      expect(occurrence.status, recurringStatusPosted);
      expect(occurrence.entryId, isNotNull);
      expect(occurrence.chatMessageId, isNotNull);
      final snapshot = RecurringSnapshot.decode(occurrence.snapshot)!;
      expect(snapshot.mode, recurringModeAuto);
      expect(snapshot.kind, 'expense');
      expect(snapshot.amount, 25000);
      expect(snapshot.groupId, food.id);
      expect(snapshot.note, 'langganan');
      expect(snapshot.dueOn, '2026-12-20');
      expect(snapshot.frequency, 'monthly');

      var entries = await db.select(db.ledgerEntries).get();
      expect(entries.length, 1);
      var entry = entries.single;
      expect(entry.id, occurrence.entryId);
      expect(entry.kind, 'expense');
      expect(entry.amount, 25000);
      expect(entry.groupId, food.id);
      expect(entry.periodId, decPeriod.id);
      expect(entry.occurredOn, '2026-12-20');
      expect(entry.note, 'langganan');
      expect(entry.source, entrySourceRecurring);

      var chats = await db.select(db.chatMessages).get();
      expect(chats.length, 1);
      final chat = chats.single;
      expect(chat.id, occurrence.chatMessageId);
      expect(chat.kind, chatKindReceipt);
      expect(chat.role, chatRoleBuddy);
      final payload = ChatReceiptPayload.decode(chat.payload);
      expect(payload.items.length, 1);
      expect(payload.items.single.source, entrySourceRecurring);
      expect(payload.items.single.amount, 25000);
      expect(payload.items.single.occurredOn, '2026-12-20');
      expect(payload.items.single.groupName, 'Makan');
      expect(payload.items.single.entryId, entry.id);

      // Calling again does not duplicate anything.
      expect(await recurring.processDue(), 0);
      expect(await db.select(db.ledgerEntries).get(), hasLength(1));
      expect(await db.select(db.chatMessages).get(), hasLength(1));
      expect(await recurring.occurrencesForRule(rule.id), hasLength(1));
      expect((await recurring.getRule(rule.id))!.nextDueOn, '2027-01-20');

      clock = DateTime(2027, 1, 21, 10);
      expect(await recurring.processDue(), 1);
      stored = (await recurring.getRule(rule.id))!;
      expect(stored.nextDueOn, '2027-02-20');
      occurrences = await recurring.occurrencesForRule(rule.id);
      expect(occurrences.map((o) => o.dueOn).toList(), [
        '2026-12-20',
        '2027-01-20',
      ]);
      expect(
        occurrences.every((o) => o.status == recurringStatusPosted),
        isTrue,
      );

      entries = await db.select(db.ledgerEntries).get();
      entries.sort((a, b) => a.occurredOn.compareTo(b.occurredOn));
      expect(entries.map((e) => e.occurredOn).toList(), [
        '2026-12-20',
        '2027-01-20',
      ]);
      expect(entries.every((e) => e.source == entrySourceRecurring), isTrue);
      expect(entries.every((e) => e.periodId != null), isTrue);
      expect(entries.last.periodId, isNot(decPeriod.id));

      chats = await db.select(db.chatMessages).get();
      expect(chats.length, 2);
      expect(chats.every((m) => m.kind == chatKindReceipt), isTrue);
      expect(
        chats.every(
          (m) =>
              ChatReceiptPayload.decode(m.payload).items.single.source ==
              entrySourceRecurring,
        ),
        isTrue,
      );
      expect(await recurring.processDue(), 0);
    });

    test('month-end anchor restores day 31 across short months', () async {
      clock = DateTime(2026, 3, 31, 10);
      final group = await createMonthlyGroup(
        name: 'Langganan',
        cycleStartDate: '2026-01-01',
      );
      final rule = await recurring.createRule(
        type: EntryType.expense,
        amount: 50000,
        groupId: group.id,
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-01-31',
      );

      expect(await recurring.processDue(), 3);
      var stored = (await recurring.getRule(rule.id))!;
      expect(stored.nextDueOn, '2026-04-30');

      final occurrences = await recurring.occurrencesForRule(rule.id);
      expect(occurrences.map((o) => o.dueOn).toList(), [
        '2026-01-31',
        '2026-02-28',
        '2026-03-31',
      ]);
      expect(
        occurrences.every((o) => o.status == recurringStatusPosted),
        isTrue,
      );

      final entries = await db.select(db.ledgerEntries).get();
      entries.sort((a, b) => a.occurredOn.compareTo(b.occurredOn));
      expect(entries.map((e) => e.occurredOn).toList(), [
        '2026-01-31',
        '2026-02-28',
        '2026-03-31',
      ]);
      expect(entries.every((e) => e.periodId != null), isTrue);
      expect(entries.map((e) => e.periodId).toSet().length, 3);
      expect(await db.select(db.chatMessages).get(), hasLength(3));

      expect(await recurring.processDue(), 0);

      clock = DateTime(2026, 4, 30, 10);
      expect(await recurring.processDue(), 1);
      stored = (await recurring.getRule(rule.id))!;
      expect(stored.nextDueOn, '2026-05-31');
    });

    test(
      'processDue asOf catches up missed months with the clock unchanged',
      () async {
        final food = await groupNamed('Makan');
        final rule = await recurring.createRule(
          type: EntryType.expense,
          amount: 12000,
          groupId: food.id,
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
        );

        expect(await recurring.processDue(asOf: DateTime(2027, 3, 21)), 4);
        final stored = (await recurring.getRule(rule.id))!;
        expect(stored.nextDueOn, '2027-04-20');

        final entries = await db.select(db.ledgerEntries).get();
        entries.sort((a, b) => a.occurredOn.compareTo(b.occurredOn));
        expect(entries.map((e) => e.occurredOn).toList(), [
          '2026-12-20',
          '2027-01-20',
          '2027-02-20',
          '2027-03-20',
        ]);
        expect(entries.every((e) => e.periodId != null), isTrue);
        expect(await db.select(db.chatMessages).get(), hasLength(4));
        expect(await recurring.occurrencesForRule(rule.id), hasLength(4));
        expect(await recurring.processDue(asOf: DateTime(2027, 3, 21)), 0);
      },
    );

    test('auto income rule posts income without group or period', () async {
      final food = await groupNamed('Makan');
      final rule = await recurring.createRule(
        type: EntryType.income,
        amount: 500000,
        groupId: food.id,
        note: 'gaji',
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-20',
      );
      expect(rule.kind, 'income');
      expect(rule.groupId, isNull);

      expect(await recurring.processDue(), 1);
      final entries = await db.select(db.ledgerEntries).get();
      expect(entries.length, 1);
      final entry = entries.single;
      expect(entry.kind, 'income');
      expect(entry.amount, 500000);
      expect(entry.groupId, isNull);
      expect(entry.periodId, isNull);
      expect(entry.occurredOn, '2026-12-20');
      expect(entry.note, 'gaji');
      expect(entry.source, entrySourceRecurring);

      final occurrence = (await recurring.occurrencesForRule(rule.id)).single;
      expect(occurrence.status, recurringStatusPosted);
      expect(occurrence.entryId, entry.id);
      expect(occurrence.chatMessageId, isNotNull);

      final message = (await db.select(db.chatMessages).get()).single;
      expect(message.kind, chatKindReceipt);
      final payload = ChatReceiptPayload.decode(message.payload);
      expect(payload.items.single.type, EntryType.income);
      expect(payload.items.single.source, entrySourceRecurring);
      expect(payload.items.single.groupName, isNull);
      expect((await recurring.getRule(rule.id))!.nextDueOn, '2027-01-20');
    });

    test(
      'endOn bounds occurrences inclusively and stops materialization',
      () async {
        final food = await groupNamed('Makan');
        final rule = await recurring.createRule(
          type: EntryType.expense,
          amount: 20000,
          groupId: food.id,
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          endOn: '2027-01-20',
        );

        expect(await recurring.processDue(), 1);
        expect((await recurring.getRule(rule.id))!.nextDueOn, '2027-01-20');

        clock = DateTime(2027, 2, 21, 10);
        expect(await recurring.processDue(), 1);
        var stored = (await recurring.getRule(rule.id))!;
        expect(stored.nextDueOn, '2027-02-20');

        final entries = await db.select(db.ledgerEntries).get();
        entries.sort((a, b) => a.occurredOn.compareTo(b.occurredOn));
        expect(entries.map((e) => e.occurredOn).toList(), [
          '2026-12-20',
          '2027-01-20',
        ]);
        expect(await recurring.occurrencesForRule(rule.id), hasLength(2));

        clock = DateTime(2027, 3, 21, 10);
        expect(await recurring.processDue(), 0);
        expect(await db.select(db.ledgerEntries).get(), hasLength(2));
        expect(await recurring.occurrencesForRule(rule.id), hasLength(2));
      },
    );

    test('weekly recurrence creates each due week and catches up', () async {
      final food = await groupNamed('Makan');
      final rule = await recurring.createRule(
        type: EntryType.expense,
        amount: 15000,
        groupId: food.id,
        note: 'mingguan',
        frequency: RecurrenceFrequency.weekly,
        startOn: '2026-12-06',
      );

      expect(await recurring.processDue(), 3);
      var stored = (await recurring.getRule(rule.id))!;
      expect(stored.frequency, 'weekly');
      expect(stored.nextDueOn, '2026-12-27');

      var entries = await db.select(db.ledgerEntries).get();
      entries.sort((a, b) => a.occurredOn.compareTo(b.occurredOn));
      expect(entries.map((e) => e.occurredOn).toList(), [
        '2026-12-06',
        '2026-12-13',
        '2026-12-20',
      ]);
      expect(
        (await recurring.occurrencesForRule(
          rule.id,
        )).map((o) => o.dueOn).toList(),
        ['2026-12-06', '2026-12-13', '2026-12-20'],
      );

      clock = DateTime(2027, 1, 4, 10);
      expect(await recurring.processDue(), 2);
      stored = (await recurring.getRule(rule.id))!;
      expect(stored.nextDueOn, '2027-01-10');

      entries = await db.select(db.ledgerEntries).get();
      entries.sort((a, b) => a.occurredOn.compareTo(b.occurredOn));
      expect(entries.map((e) => e.occurredOn).toList(), [
        '2026-12-06',
        '2026-12-13',
        '2026-12-20',
        '2026-12-27',
        '2027-01-03',
      ]);
      expect(await db.select(db.chatMessages).get(), hasLength(5));
      expect(await recurring.processDue(), 0);
    });

    test(
      'archived group pauses rules and resume processes pending due date',
      () async {
        final transport = await groupNamed('Transport');
        final autoRule = await recurring.createRule(
          type: EntryType.expense,
          amount: 20000,
          groupId: transport.id,
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
        );
        final reviewRule = await recurring.createRule(
          type: EntryType.expense,
          amount: 15000,
          groupId: transport.id,
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          mode: recurringModeReview,
        );

        await ledger.setGroupArchived(transport.id, true);
        expect(await recurring.processDue(), 0);
        var autoStored = (await recurring.getRule(autoRule.id))!;
        var reviewStored = (await recurring.getRule(reviewRule.id))!;
        expect(autoStored.pausedAt, clock);
        expect(autoStored.updatedAt, clock);
        expect(autoStored.nextDueOn, '2026-12-20');
        expect(reviewStored.pausedAt, clock);
        expect(reviewStored.nextDueOn, '2026-12-20');
        expect(await db.select(db.recurringOccurrences).get(), isEmpty);
        expect(await db.select(db.ledgerEntries).get(), isEmpty);
        expect(await db.select(db.chatMessages).get(), isEmpty);
        expect(await recurring.processDue(), 0);

        await ledger.setGroupArchived(transport.id, false);
        clock = DateTime(2026, 12, 21, 10, 30);
        await recurring.setPaused(autoRule.id, false);
        expect(await recurring.processDue(), 1);
        autoStored = (await recurring.getRule(autoRule.id))!;
        expect(autoStored.nextDueOn, '2027-01-20');
        expect(autoStored.pausedAt, isNull);
        reviewStored = (await recurring.getRule(reviewRule.id))!;
        expect(reviewStored.pausedAt, isNotNull);
        expect(await db.select(db.ledgerEntries).get(), hasLength(1));

        await recurring.setPaused(reviewRule.id, false);
        expect(await recurring.processDue(), 1);
        expect(await recurring.pendingOccurrences(), hasLength(1));
        expect(await db.select(db.ledgerEntries).get(), hasLength(1));
        expect(await db.select(db.chatMessages).get(), hasLength(2));

        clock = DateTime(2027, 1, 21, 10);
        await ledger.setGroupArchived(transport.id, true);
        expect(await recurring.processDue(), 0);
        autoStored = (await recurring.getRule(autoRule.id))!;
        reviewStored = (await recurring.getRule(reviewRule.id))!;
        expect(autoStored.pausedAt, clock);
        expect(autoStored.nextDueOn, '2027-01-20');
        expect(reviewStored.pausedAt, clock);
        expect(reviewStored.nextDueOn, '2027-01-20');
        expect(await db.select(db.ledgerEntries).get(), hasLength(1));
        expect(await recurring.processDue(), 0);

        await ledger.setGroupArchived(transport.id, false);
        await recurring.setPaused(autoRule.id, false);
        expect(await recurring.processDue(), 1);
        autoStored = (await recurring.getRule(autoRule.id))!;
        expect(autoStored.nextDueOn, '2027-02-20');
        final autoEntries = await db.select(db.ledgerEntries).get();
        autoEntries.sort((a, b) => a.occurredOn.compareTo(b.occurredOn));
        expect(autoEntries.map((e) => e.occurredOn).toList(), [
          '2026-12-20',
          '2027-01-20',
        ]);
      },
    );

    test('fixed group failure pauses rule, rolls back, then resumes', () async {
      final trip = await createFixedGroup();
      final rule = await recurring.createRule(
        type: EntryType.expense,
        amount: 100000,
        groupId: trip.id,
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-20',
      );

      // 2026-12-20 falls outside the fixed period 2026-12-10..2026-12-17.
      expect(await recurring.processDue(), 0);
      var stored = (await recurring.getRule(rule.id))!;
      expect(stored.pausedAt, clock);
      expect(stored.nextDueOn, '2026-12-20');
      expect(await db.select(db.recurringOccurrences).get(), isEmpty);
      expect(await recurring.pendingOccurrences(), isEmpty);
      expect(await db.select(db.ledgerEntries).get(), isEmpty);
      expect(await db.select(db.chatMessages).get(), isEmpty);

      await ledger.addFixedPeriod(
        trip.id,
        startDate: '2026-12-18',
        endDate: '2026-12-25',
        budgetAmount: 500000,
      );
      await recurring.setPaused(rule.id, false);
      expect(await recurring.processDue(), 1);
      final entries = await db.select(db.ledgerEntries).get();
      expect(entries.length, 1);
      expect(entries.single.occurredOn, '2026-12-20');
      expect(entries.single.groupId, trip.id);
      expect(entries.single.periodId, isNotNull);
      expect(entries.single.source, entrySourceRecurring);
      expect(await db.select(db.chatMessages).get(), hasLength(1));
      expect(await recurring.pendingOccurrences(), isEmpty);

      clock = DateTime(2027, 1, 21, 10);
      expect(await recurring.processDue(), 0);
      stored = (await recurring.getRule(rule.id))!;
      expect(stored.pausedAt, clock);
      expect(stored.nextDueOn, '2027-01-20');
      expect(await db.select(db.ledgerEntries).get(), hasLength(1));
      expect(await db.select(db.recurringOccurrences).get(), hasLength(1));
    });

    test('recovers a pending auto occurrence without duplicating', () async {
      final food = await groupNamed('Makan');
      final rule = await recurring.createRule(
        type: EntryType.expense,
        amount: 25000,
        groupId: food.id,
        note: 'pulih',
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-20',
      );
      final snapshot = RecurringSnapshot(
        mode: recurringModeAuto,
        kind: 'expense',
        amount: 25000,
        groupId: food.id,
        note: 'pulih',
        dueOn: '2026-12-20',
        frequency: 'monthly',
      );
      await db
          .into(db.recurringOccurrences)
          .insert(
            RecurringOccurrencesCompanion.insert(
              id: 'occ-recover',
              ruleId: rule.id,
              dueOn: '2026-12-20',
              status: recurringStatusPendingReview,
              snapshot: Value(snapshot.encode()),
              entryId: const Value<String?>(null),
              chatMessageId: const Value<String?>(null),
              createdAt: clock,
              updatedAt: clock,
            ),
          );

      expect(await recurring.processDue(), 0);
      final occurrence = (await recurring.occurrencesForRule(rule.id)).single;
      expect(occurrence.id, 'occ-recover');
      expect(occurrence.status, recurringStatusPosted);
      expect(occurrence.entryId, isNotNull);
      expect(occurrence.chatMessageId, isNotNull);

      final entries = await db.select(db.ledgerEntries).get();
      expect(entries.length, 1);
      expect(entries.single.note, 'pulih');
      expect(entries.single.amount, 25000);
      expect(entries.single.occurredOn, '2026-12-20');
      expect(entries.single.source, entrySourceRecurring);

      final chats = await db.select(db.chatMessages).get();
      expect(chats.length, 1);
      expect(chats.single.id, occurrence.chatMessageId);
      expect(chats.single.kind, chatKindReceipt);

      final stored = (await recurring.getRule(rule.id))!;
      expect(stored.nextDueOn, '2027-01-20');
      expect(stored.pausedAt, isNull);

      expect(await recurring.processDue(), 0);
      expect(await db.select(db.ledgerEntries).get(), hasLength(1));
      expect(await db.select(db.recurringOccurrences).get(), hasLength(1));
      expect(await db.select(db.chatMessages).get(), hasLength(1));
    });
  });

  group('review occurrences', () {
    test(
      'review mode creates pending card and confirm converts to receipt',
      () async {
        final food = await groupNamed('Makan');
        final rule = await recurring.createRule(
          type: EntryType.expense,
          amount: 30000,
          groupId: food.id,
          note: 'internet',
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          mode: recurringModeReview,
        );

        expect(await recurring.processDue(), 1);
        final occurrence = (await recurring.occurrencesForRule(rule.id)).single;
        expect(occurrence.status, recurringStatusPendingReview);
        expect(occurrence.entryId, isNull);
        expect(occurrence.chatMessageId, isNotNull);
        final snapshot = RecurringSnapshot.decode(occurrence.snapshot)!;
        expect(snapshot.mode, recurringModeReview);
        expect(snapshot.kind, 'expense');
        expect(snapshot.amount, 30000);
        expect(snapshot.groupId, food.id);
        expect(snapshot.note, 'internet');
        expect(snapshot.dueOn, '2026-12-20');
        expect(snapshot.frequency, 'monthly');
        expect(await db.select(db.ledgerEntries).get(), isEmpty);
        expect(await recurring.pendingOccurrences(), hasLength(1));

        var chats = await db.select(db.chatMessages).get();
        expect(chats.length, 1);
        var message = chats.single;
        final messageId = message.id;
        expect(message.id, occurrence.chatMessageId);
        expect(message.kind, chatKindRecurringDue);
        expect(message.role, chatRoleBuddy);
        final duePayload = RecurringDuePayload.decode(message.payload)!;
        expect(duePayload.occurrenceId, occurrence.id);
        expect(duePayload.ruleId, rule.id);
        expect(duePayload.dueOn, '2026-12-20');
        expect(duePayload.kind, 'expense');
        expect(duePayload.amount, 30000);
        expect(duePayload.groupId, food.id);
        expect(duePayload.note, 'internet');
        expect(duePayload.mode, recurringModeReview);
        expect(duePayload.status, recurringStatusPendingReview);
        final originalOrderKey = message.orderKey;
        final originalCreatedAt = message.createdAt;

        clock = DateTime(2026, 12, 21, 11);
        final receipt = await recurring.confirmOccurrence(occurrence.id);
        expect(receipt.type, EntryType.expense);
        expect(receipt.amount, 30000);
        expect(receipt.occurredOn, '2026-12-20');
        expect(receipt.note, 'internet');
        expect(receipt.groupName, 'Makan');
        expect(receipt.source, entrySourceRecurring);
        expect(receipt.entryId, isNotNull);

        final entries = await db.select(db.ledgerEntries).get();
        expect(entries.length, 1);
        final entry = entries.single;
        expect(entry.id, receipt.entryId);
        expect(entry.occurredOn, '2026-12-20');
        expect(entry.kind, 'expense');
        expect(entry.amount, 30000);
        expect(entry.groupId, food.id);
        expect(entry.periodId, isNotNull);
        expect(entry.note, 'internet');
        expect(entry.source, entrySourceRecurring);

        final posted = (await recurring.occurrencesForRule(rule.id)).single;
        expect(posted.status, recurringStatusPosted);
        expect(posted.entryId, receipt.entryId);
        expect(posted.chatMessageId, messageId);
        expect(posted.updatedAt, clock);
        expect(await recurring.pendingOccurrences(), isEmpty);

        chats = await db.select(db.chatMessages).get();
        expect(chats.length, 1);
        message = chats.single;
        expect(message.id, messageId);
        expect(message.kind, chatKindReceipt);
        expect(message.orderKey, originalOrderKey);
        expect(message.createdAt, originalCreatedAt);
        final receiptPayload = ChatReceiptPayload.decode(message.payload);
        expect(receiptPayload.items.length, 1);
        expect(receiptPayload.items.single.entryId, receipt.entryId);
        expect(receiptPayload.items.single.source, entrySourceRecurring);
        expect(receiptPayload.items.single.amount, 30000);
        expect(receiptPayload.items.single.occurredOn, '2026-12-20');

        await expectLater(
          recurring.confirmOccurrence(occurrence.id),
          throwsLedger('occurrenceNotPending'),
        );
        await expectLater(
          recurring.skipOccurrence(occurrence.id),
          throwsLedger('occurrenceNotPending'),
        );
        await expectLater(
          recurring.confirmOccurrence('missing'),
          throwsLedger('occurrenceNotFound'),
        );
        await expectLater(
          recurring.skipOccurrence('missing'),
          throwsLedger('occurrenceNotFound'),
        );
        expect(await recurring.processDue(), 0);
        expect(await db.select(db.ledgerEntries).get(), hasLength(1));
        expect(await db.select(db.chatMessages).get(), hasLength(1));
      },
    );

    test(
      'skipOccurrence marks skipped and updates payload without entry',
      () async {
        final food = await groupNamed('Makan');
        final rule = await recurring.createRule(
          type: EntryType.expense,
          amount: 30000,
          groupId: food.id,
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          mode: recurringModeReview,
        );
        expect(await recurring.processDue(), 1);
        final occurrence = (await recurring.occurrencesForRule(rule.id)).single;
        final messageId = occurrence.chatMessageId!;

        clock = DateTime(2026, 12, 21, 10, 5);
        await recurring.skipOccurrence(occurrence.id);
        final skipped = (await recurring.occurrencesForRule(rule.id)).single;
        expect(skipped.status, recurringStatusSkipped);
        expect(skipped.entryId, isNull);
        expect(skipped.chatMessageId, messageId);
        expect(skipped.updatedAt, clock);

        final message = (await db.select(db.chatMessages).get()).single;
        expect(message.id, messageId);
        expect(message.kind, chatKindRecurringDue);
        final payload = RecurringDuePayload.decode(message.payload)!;
        expect(payload.status, recurringStatusSkipped);
        expect(payload.occurrenceId, occurrence.id);
        expect(payload.ruleId, rule.id);
        expect(payload.dueOn, '2026-12-20');
        expect(payload.amount, 30000);
        expect(payload.mode, recurringModeReview);
        expect(await db.select(db.ledgerEntries).get(), isEmpty);

        await expectLater(
          recurring.confirmOccurrence(occurrence.id),
          throwsLedger('occurrenceNotPending'),
        );
        await expectLater(
          recurring.skipOccurrence(occurrence.id),
          throwsLedger('occurrenceNotPending'),
        );
      },
    );

    test(
      'confirmOccurrence on archived group fails and leaves pending',
      () async {
        final food = await groupNamed('Makan');
        final rule = await recurring.createRule(
          type: EntryType.expense,
          amount: 30000,
          groupId: food.id,
          frequency: RecurrenceFrequency.monthly,
          startOn: '2026-12-20',
          mode: recurringModeReview,
        );
        expect(await recurring.processDue(), 1);
        final occurrence = (await recurring.occurrencesForRule(rule.id)).single;
        final messageId = occurrence.chatMessageId!;

        await ledger.setGroupArchived(food.id, true);
        await expectLater(
          recurring.confirmOccurrence(occurrence.id),
          throwsLedger('groupArchived'),
        );
        var current = (await recurring.occurrencesForRule(rule.id)).single;
        expect(current.status, recurringStatusPendingReview);
        expect(current.entryId, isNull);
        expect(await db.select(db.ledgerEntries).get(), isEmpty);
        var message = (await db.select(db.chatMessages).get()).single;
        expect(message.id, messageId);
        expect(message.kind, chatKindRecurringDue);
        expect(
          RecurringDuePayload.decode(message.payload)!.status,
          recurringStatusPendingReview,
        );
        expect(await recurring.pendingOccurrences(), hasLength(1));

        await ledger.setGroupArchived(food.id, false);
        final receipt = await recurring.confirmOccurrence(occurrence.id);
        expect(receipt.source, entrySourceRecurring);
        expect(receipt.occurredOn, '2026-12-20');
        current = (await recurring.occurrencesForRule(rule.id)).single;
        expect(current.status, recurringStatusPosted);
        expect(current.entryId, receipt.entryId);
        message = (await db.select(db.chatMessages).get()).single;
        expect(message.id, messageId);
        expect(message.kind, chatKindReceipt);
        expect(
          ChatReceiptPayload.decode(message.payload).items.single.entryId,
          receipt.entryId,
        );
      },
    );

    test('confirmOccurrence period missing fails and leaves pending', () async {
      final trip = await createFixedGroup();
      final rule = await recurring.createRule(
        type: EntryType.expense,
        amount: 30000,
        groupId: trip.id,
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-20',
        mode: recurringModeReview,
      );
      // Review card materializes without touching the ledger.
      expect(await recurring.processDue(), 1);
      final occurrence = (await recurring.occurrencesForRule(rule.id)).single;

      await expectLater(
        recurring.confirmOccurrence(occurrence.id),
        throwsLedger('invalidDraft', detail: 'periodMissing'),
      );
      final current = (await recurring.occurrencesForRule(rule.id)).single;
      expect(current.status, recurringStatusPendingReview);
      expect(current.entryId, isNull);
      expect(await db.select(db.ledgerEntries).get(), isEmpty);
      final message = (await db.select(db.chatMessages).get()).single;
      expect(message.kind, chatKindRecurringDue);
      expect(
        RecurringDuePayload.decode(message.payload)!.status,
        recurringStatusPendingReview,
      );
      expect(await recurring.pendingOccurrences(), hasLength(1));
    });
  });
}
