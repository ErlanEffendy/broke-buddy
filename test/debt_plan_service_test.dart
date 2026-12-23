import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/debt_plan_service.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/chat_payload.dart';
import 'package:broke_buddy/domain/debt_plan_math.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerService ledger;
  late DebtPlanService plans;
  late DateTime clock;
  var draftSeq = 0;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    clock = DateTime(2026, 12, 21, 10);
    draftSeq = 0;
    db = AppDatabase(NativeDatabase.memory());
    ledger = LedgerService(db, clock: () => clock);
    await ledger.ensureSeeded(languageCode: 'id');
    plans = DebtPlanService(db, ledger);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> saveDebt({
    required EntryType type,
    required int amount,
    required String personName,
    String occurredOn = '2026-12-01',
    String note = '',
  }) async {
    await ledger.saveDrafts([
      EntryDraft(
        id: 'draft-${draftSeq++}',
        type: type,
        amount: amount,
        occurredOn: occurredOn,
        note: note,
        personName: personName,
        source: 'form',
      ),
    ]);
  }

  Future<Debt> debtFor(String personName, String direction) async {
    final person = await ledger.findPersonByName(personName);
    expect(person, isNotNull, reason: 'missing person $personName');
    final debts = await (db.select(db.debts)
          ..where((t) => t.personId.equals(person!.id)))
        .get();
    return debts.singleWhere((d) => d.direction == direction);
  }

  Future<void> expectLedgerError(
    Future<dynamic> Function() action,
    String code, {
    String? detail,
  }) {
    return expectLater(
      action(),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', code)
            .having((e) => e.detail, 'detail', detail),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Pure math
  // -------------------------------------------------------------------------

  group('debtDueInfo', () {
    test('classifies none, upcoming, today and overdue by calendar day', () {
      final today = DateTime(2026, 12, 21, 23, 59);
      final none = debtDueInfo(dueOn: null, today: today);
      expect(none.state, DebtDueState.none);
      expect(none.daysUntil, isNull);

      final invalid = debtDueInfo(dueOn: '2026-02-30', today: today);
      expect(invalid.state, DebtDueState.none);
      expect(invalid.daysUntil, isNull);

      final upcoming = debtDueInfo(dueOn: '2026-12-25', today: today);
      expect(upcoming.state, DebtDueState.upcoming);
      expect(upcoming.daysUntil, 4);

      final onDay = debtDueInfo(
        dueOn: '2026-12-21',
        today: DateTime(2026, 12, 21, 0, 1),
      );
      expect(onDay.state, DebtDueState.today);
      expect(onDay.daysUntil, 0);

      final overdue = debtDueInfo(dueOn: '2026-12-20', today: today);
      expect(overdue.state, DebtDueState.overdue);
      expect(overdue.daysUntil, -1);

      final crossYear = debtDueInfo(
        dueOn: '2027-01-01',
        today: DateTime(2026, 12, 31, 20),
      );
      expect(crossYear.state, DebtDueState.upcoming);
      expect(crossYear.daysUntil, 1);
    });
  });

  group('advanceDebtDueOn', () {
    test('full installment paid early advances one month', () {
      expect(
        advanceDebtDueOn(
          dueOn: '2027-01-10',
          installmentAmount: 100000,
          remainingAfter: 200000,
          paidAmount: 100000,
          settledOn: '2026-12-21',
        ),
        '2027-02-10',
      );
      expect(
        advanceDebtDueOn(
          dueOn: '2027-01-10',
          installmentAmount: 100000,
          remainingAfter: 200000,
          paidAmount: 150000,
          settledOn: '2026-12-21',
        ),
        '2027-02-10',
      );
    });

    test('partial payment before due date leaves due date unchanged', () {
      expect(
        advanceDebtDueOn(
          dueOn: '2027-01-10',
          installmentAmount: 100000,
          remainingAfter: 250000,
          paidAmount: 50000,
          settledOn: '2026-12-21',
        ),
        '2027-01-10',
      );
    });

    test('partial payment on or after due date advances one month', () {
      expect(
        advanceDebtDueOn(
          dueOn: '2026-12-10',
          installmentAmount: 100000,
          remainingAfter: 250000,
          paidAmount: 50000,
          settledOn: '2026-12-21',
        ),
        '2027-01-10',
      );
      expect(
        advanceDebtDueOn(
          dueOn: '2026-12-21',
          installmentAmount: 100000,
          remainingAfter: 250000,
          paidAmount: 50000,
          settledOn: '2026-12-21',
        ),
        '2027-01-21',
      );
    });

    test('overdue catch-up advances through elapsed due months', () {
      expect(
        advanceDebtDueOn(
          dueOn: '2026-09-10',
          installmentAmount: 100000,
          remainingAfter: 150000,
          paidAmount: 50000,
          settledOn: '2026-12-21',
        ),
        '2027-01-10',
      );
      // Landing exactly on a due date still advances past it.
      expect(
        advanceDebtDueOn(
          dueOn: '2026-09-10',
          installmentAmount: 100000,
          remainingAfter: 250000,
          paidAmount: 100000,
          settledOn: '2026-12-10',
        ),
        '2027-01-10',
      );
    });

    test('settled plan keeps its due date', () {
      expect(
        advanceDebtDueOn(
          dueOn: '2026-09-10',
          installmentAmount: 100000,
          remainingAfter: 0,
          paidAmount: 100000,
          settledOn: '2026-12-21',
        ),
        '2026-09-10',
      );
      expect(
        advanceDebtDueOn(
          dueOn: '2026-09-10',
          installmentAmount: 100000,
          remainingAfter: -500,
          paidAmount: 200000,
          settledOn: '2026-12-21',
        ),
        '2026-09-10',
      );
    });

    test('no installment plan keeps its due date', () {
      expect(
        advanceDebtDueOn(
          dueOn: '2026-09-10',
          installmentAmount: null,
          remainingAfter: 500000,
          paidAmount: 500000,
          settledOn: '2026-12-21',
        ),
        '2026-09-10',
      );
      expect(
        advanceDebtDueOn(
          dueOn: '2026-09-10',
          installmentAmount: 0,
          remainingAfter: 500000,
          paidAmount: 500000,
          settledOn: '2026-12-21',
        ),
        '2026-09-10',
      );
      expect(
        advanceDebtDueOn(
          dueOn: '2026-09-10',
          installmentAmount: -1000,
          remainingAfter: 500000,
          paidAmount: 500000,
          settledOn: '2026-12-21',
        ),
        '2026-09-10',
      );
    });

    test('invalid due date is returned unchanged', () {
      expect(
        advanceDebtDueOn(
          dueOn: 'not-a-date',
          installmentAmount: 100000,
          remainingAfter: 100000,
          paidAmount: 100000,
          settledOn: '2026-12-21',
        ),
        'not-a-date',
      );
    });

    test('month-end due dates clamp to shorter months', () {
      // Single step from Jan 31 clamps to Feb 28.
      expect(
        advanceDebtDueOn(
          dueOn: '2026-01-31',
          installmentAmount: 100000,
          remainingAfter: 100000,
          paidAmount: 100000,
          settledOn: '2026-01-15',
        ),
        '2026-02-28',
      );
      // The clamped result becomes the next call's anchor (day 28), because
      // only the due date key is persisted between calls.
      expect(
        advanceDebtDueOn(
          dueOn: '2026-02-28',
          installmentAmount: 100000,
          remainingAfter: 100000,
          paidAmount: 100000,
          settledOn: '2026-02-10',
        ),
        '2026-03-28',
      );
      expect(
        advanceDebtDueOn(
          dueOn: '2028-01-31',
          installmentAmount: 100000,
          remainingAfter: 100000,
          paidAmount: 100000,
          settledOn: '2028-01-10',
        ),
        '2028-02-29',
      );
    });

    test('multi-month catch-up preserves the original anchor day', () {
      // Feb 28 is still on/before Mar 15, so the second step restores day 31.
      expect(
        advanceDebtDueOn(
          dueOn: '2026-01-31',
          installmentAmount: 100000,
          remainingAfter: 400000,
          paidAmount: 100000,
          settledOn: '2026-03-15',
        ),
        '2026-03-31',
      );
      expect(
        advanceDebtDueOn(
          dueOn: '2026-01-31',
          installmentAmount: 100000,
          remainingAfter: 400000,
          paidAmount: 100000,
          settledOn: '2026-03-31',
        ),
        '2026-04-30',
      );
    });

    test('advances across year boundaries', () {
      expect(
        advanceDebtDueOn(
          dueOn: '2026-12-15',
          installmentAmount: 50000,
          remainingAfter: 50000,
          paidAmount: 50000,
          settledOn: '2026-12-01',
        ),
        '2027-01-15',
      );
      expect(
        advanceDebtDueOn(
          dueOn: '2026-11-30',
          installmentAmount: 50000,
          remainingAfter: 50000,
          paidAmount: 25000,
          settledOn: '2027-02-01',
        ),
        '2027-02-28',
      );
    });

    test('advance is bounded for far overdue plans', () {
      expect(
        advanceDebtDueOn(
          dueOn: '2020-01-15',
          installmentAmount: 100000,
          remainingAfter: 500000,
          paidAmount: 50000,
          settledOn: '2030-01-01',
        ),
        '2025-01-15',
      );
    });
  });

  // -------------------------------------------------------------------------
  // Service reads and plan columns
  // -------------------------------------------------------------------------

  test('reads debt, balance, entries and person from the ledger', () async {
    await saveDebt(
      type: EntryType.debtBorrow,
      amount: 300000,
      personName: 'Cici',
      note: 'pinjam',
    );
    final debt = await debtFor('Cici', DebtKeys.iOwe);

    expect((await plans.getDebt(debt.id))!.id, debt.id);
    expect(await plans.getDebt('missing'), isNull);
    expect(await plans.balanceForDebt(debt.id), 300000);
    expect(await plans.balanceForDebt('missing'), 0);

    final person = await plans.personForDebt(debt.id);
    expect(person?.name, 'Cici');
    expect(person?.id, debt.personId);
    expect(await plans.personForDebt('missing'), isNull);

    final entries = await plans.entriesForDebt(debt.id);
    expect(entries, hasLength(1));
    expect(entries.single.kind, DebtKeys.borrow);
    expect(entries.single.amount, 300000);
    expect(entries.single.note, 'pinjam');
  });

  test('setPlan updates only provided fields and clearPlan resets all',
      () async {
    await saveDebt(
      type: EntryType.debtBorrow,
      amount: 300000,
      personName: 'Cici',
    );
    final debt = await debtFor('Cici', DebtKeys.iOwe);
    expect(debt.dueOn, isNull);
    expect(debt.installmentAmount, isNull);
    expect(debt.reminderDaysBefore, isNull);

    clock = DateTime(2026, 12, 22, 9);
    await plans.setPlan(debtId: debt.id, dueOn: '2027-01-10');
    var updated = (await plans.getDebt(debt.id))!;
    expect(updated.dueOn, '2027-01-10');
    expect(updated.installmentAmount, isNull);
    expect(updated.reminderDaysBefore, isNull);
    expect(updated.createdAt, debt.createdAt);
    expect(updated.updatedAt, clock);

    clock = DateTime(2026, 12, 23, 9);
    await plans.setPlan(
      debtId: debt.id,
      installmentAmount: 150000,
      reminderDaysBefore: 3,
    );
    updated = (await plans.getDebt(debt.id))!;
    expect(updated.dueOn, '2027-01-10');
    expect(updated.installmentAmount, 150000);
    expect(updated.reminderDaysBefore, 3);
    expect(updated.updatedAt, clock);

    clock = DateTime(2026, 12, 24, 9);
    await plans.setPlan(
      debtId: debt.id,
      dueOn: '2027-02-10',
      reminderDaysBefore: 0,
    );
    updated = (await plans.getDebt(debt.id))!;
    expect(updated.dueOn, '2027-02-10');
    expect(updated.installmentAmount, 150000);
    expect(updated.reminderDaysBefore, 0);
    expect(updated.updatedAt, clock);

    clock = DateTime(2026, 12, 25, 9);
    await plans.clearPlan(debt.id);
    updated = (await plans.getDebt(debt.id))!;
    expect(updated.dueOn, isNull);
    expect(updated.installmentAmount, isNull);
    expect(updated.reminderDaysBefore, isNull);
    expect(updated.updatedAt, clock);
  });

  test('setPlan validates input and leaves the row untouched on failure',
      () async {
    await saveDebt(
      type: EntryType.debtBorrow,
      amount: 100000,
      personName: 'Cici',
    );
    final debt = await debtFor('Cici', DebtKeys.iOwe);

    await expectLedgerError(
      () => plans.setPlan(debtId: 'missing', dueOn: '2027-01-01'),
      'debtNotFound',
    );
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, dueOn: '2026-02-30'),
      'invalidDate',
    );
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, dueOn: ''),
      'invalidDate',
    );
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, installmentAmount: 0),
      'invalidInstallment',
    );
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, installmentAmount: -1),
      'invalidInstallment',
    );
    await expectLedgerError(
      () => plans.setPlan(
        debtId: debt.id,
        installmentAmount: 1000000000000,
      ),
      'invalidInstallment',
    );
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, reminderDaysBefore: -1),
      'invalidReminder',
    );
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, reminderDaysBefore: 31),
      'invalidReminder',
    );
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, installmentAmount: 50000),
      'dueDateRequired',
    );
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, reminderDaysBefore: 1),
      'dueDateRequired',
    );
    await expectLedgerError(
      () => plans.clearPlan('missing'),
      'debtNotFound',
    );

    var stored = (await plans.getDebt(debt.id))!;
    expect(stored.dueOn, isNull);
    expect(stored.installmentAmount, isNull);
    expect(stored.reminderDaysBefore, isNull);

    // Boundary values are accepted.
    await plans.setPlan(
      debtId: debt.id,
      dueOn: '2027-01-10',
      installmentAmount: 999999999999,
      reminderDaysBefore: 30,
    );
    stored = (await plans.getDebt(debt.id))!;
    expect(stored.dueOn, '2027-01-10');
    expect(stored.installmentAmount, 999999999999);
    expect(stored.reminderDaysBefore, 30);

    // Clearing the due date while an installment remains is rejected.
    await expectLedgerError(
      () => plans.setPlan(debtId: debt.id, dueOn: null),
      'dueDateRequired',
    );

    // Clearing the due date while a reminder also remains is rejected.
    await expectLedgerError(
      () => plans.setPlan(
        debtId: debt.id,
        dueOn: null,
        installmentAmount: null,
      ),
      'dueDateRequired',
    );

    // Clearing due date, installment, and reminder together is allowed.
    await plans.setPlan(
      debtId: debt.id,
      dueOn: null,
      installmentAmount: null,
      reminderDaysBefore: null,
    );
    stored = (await plans.getDebt(debt.id))!;
    expect(stored.dueOn, isNull);
    expect(stored.installmentAmount, isNull);
    expect(stored.reminderDaysBefore, isNull);
  });

  // -------------------------------------------------------------------------
  // Quick settle
  // -------------------------------------------------------------------------

  test('quickSettle partial i_owe repayment records receipt and chat card',
      () async {
    await saveDebt(
      type: EntryType.debtBorrow,
      amount: 300000,
      personName: 'Cici',
    );
    final debt = await debtFor('Cici', DebtKeys.iOwe);

    final receipt = await plans.quickSettle(
      debtId: debt.id,
      amount: 100000,
      note: '  cicilan 1  ',
    );
    expect(receipt.type, EntryType.debtRepay);
    expect(receipt.amount, 100000);
    expect(receipt.occurredOn, '2026-12-21');
    expect(receipt.note, 'cicilan 1');
    expect(receipt.personName, 'Cici');
    expect(receipt.balanceAfter, 200000);
    expect(receipt.source, 'form');

    expect(await plans.balanceForDebt(debt.id), 200000);
    final entries = await plans.entriesForDebt(debt.id);
    expect(entries, hasLength(2));
    expect(entries.first.kind, DebtKeys.repay);
    expect(entries.first.amount, 100000);
    expect(entries.first.note, 'cicilan 1');
    expect(entries.first.occurredOn, '2026-12-21');
    expect(entries.last.kind, DebtKeys.borrow);

    final messages = await db.select(db.chatMessages).get();
    expect(messages, hasLength(1));
    expect(messages.single.role, 'buddy');
    expect(messages.single.kind, chatKindReceipt);
    expect(messages.single.body, '');
    final payload = ChatReceiptPayload.decode(messages.single.payload);
    expect(payload.items, hasLength(1));
    expect(payload.items.single.type, EntryType.debtRepay);
    expect(payload.items.single.amount, 100000);
    expect(payload.items.single.personName, 'Cici');
    expect(payload.items.single.balanceAfter, 200000);
    expect(payload.items.single.occurredOn, '2026-12-21');
  });

  test('quickSettle without amount settles the full remaining balance',
      () async {
    await saveDebt(
      type: EntryType.debtBorrow,
      amount: 250000,
      personName: 'Cici',
    );
    final debt = await debtFor('Cici', DebtKeys.iOwe);

    final receipt = await plans.quickSettle(debtId: debt.id, note: 'lunas');
    expect(receipt.type, EntryType.debtRepay);
    expect(receipt.amount, 250000);
    expect(receipt.note, 'lunas');
    expect(receipt.balanceAfter, 0);
    expect(await plans.balanceForDebt(debt.id), 0);

    // A settled debt is no longer offered for settlement.
    await expectLedgerError(
      () => plans.quickSettle(debtId: debt.id),
      'debtNotFound',
    );
    final entries = await plans.entriesForDebt(debt.id);
    expect(entries, hasLength(2));
    expect(await db.select(db.chatMessages).get(), hasLength(1));
  });

  test('quickSettle rejects overpay and invalid amounts without side effects',
      () async {
    await saveDebt(
      type: EntryType.debtBorrow,
      amount: 200000,
      personName: 'Cici',
    );
    final debt = await debtFor('Cici', DebtKeys.iOwe);

    await expectLedgerError(
      () => plans.quickSettle(debtId: debt.id, amount: 250000),
      'overpay',
      detail: '200000',
    );
    for (final bad in [0, -1000, 1000000000000]) {
      await expectLedgerError(
        () => plans.quickSettle(debtId: debt.id, amount: bad),
        'invalidDraft',
        detail: 'amountInvalid',
      );
    }
    await expectLedgerError(
      () => plans.quickSettle(debtId: 'missing'),
      'debtNotFound',
    );

    expect(await plans.balanceForDebt(debt.id), 200000);
    expect(await plans.entriesForDebt(debt.id), hasLength(1));
    expect(await db.select(db.chatMessages).get(), isEmpty);
  });

  test('quickSettle owed_to_me records collect receipts in chat', () async {
    await saveDebt(
      type: EntryType.debtLend,
      amount: 150000,
      personName: 'Budi',
    );
    final debt = await debtFor('Budi', DebtKeys.owedToMe);

    final first = await plans.quickSettle(debtId: debt.id, amount: 50000);
    expect(first.type, EntryType.debtCollect);
    expect(first.personName, 'Budi');
    expect(first.amount, 50000);
    expect(first.balanceAfter, 100000);
    expect(first.source, 'form');

    // Overpay after the partial settlement uses the current balance.
    await expectLedgerError(
      () => plans.quickSettle(debtId: debt.id, amount: 100001),
      'overpay',
      detail: '100000',
    );

    final full = await plans.quickSettle(debtId: debt.id);
    expect(full.type, EntryType.debtCollect);
    expect(full.amount, 100000);
    expect(full.balanceAfter, 0);
    expect(await plans.balanceForDebt(debt.id), 0);

    final entries = await plans.entriesForDebt(debt.id);
    expect(entries, hasLength(3));
    expect(entries.where((e) => e.kind == DebtKeys.collect), hasLength(2));
    expect(entries.where((e) => e.kind == DebtKeys.lend), hasLength(1));

    final messages = await db.select(db.chatMessages).get();
    expect(messages, hasLength(2));
    expect(messages.every((m) => m.kind == chatKindReceipt), isTrue);
    expect(messages.every((m) => m.role == 'buddy'), isTrue);
    final firstPayload = ChatReceiptPayload.decode(messages.first.payload);
    expect(firstPayload.items.single.type, EntryType.debtCollect);
    expect(firstPayload.items.single.amount, 50000);
    final secondPayload = ChatReceiptPayload.decode(messages.last.payload);
    expect(secondPayload.items.single.type, EntryType.debtCollect);
    expect(secondPayload.items.single.amount, 100000);
    expect(secondPayload.items.single.balanceAfter, 0);
  });

  test('quickSettle uses the ledger clock for the settlement date', () async {
    await saveDebt(
      type: EntryType.debtBorrow,
      amount: 100000,
      personName: 'Cici',
    );
    final debt = await debtFor('Cici', DebtKeys.iOwe);
    clock = DateTime(2027, 1, 5, 8, 30);

    final receipt = await plans.quickSettle(debtId: debt.id, amount: 40000);
    expect(receipt.occurredOn, '2027-01-05');
    final entries = await plans.entriesForDebt(debt.id);
    expect(entries.first.occurredOn, '2027-01-05');
  });

  test('quickSettle advances an installment plan due date via the ledger hook',
      () async {
    await saveDebt(
      type: EntryType.debtBorrow,
      amount: 300000,
      personName: 'Cici',
    );
    final debt = await debtFor('Cici', DebtKeys.iOwe);
    await plans.setPlan(
      debtId: debt.id,
      dueOn: '2026-12-21',
      installmentAmount: 100000,
      reminderDaysBefore: 1,
    );

    // Paying a full installment on the due date rolls the plan one month.
    final first = await plans.quickSettle(debtId: debt.id, amount: 100000);
    expect(first.balanceAfter, 200000);
    var after = (await plans.getDebt(debt.id))!;
    expect(after.dueOn, '2027-01-21');
    expect(after.installmentAmount, 100000);
    expect(after.reminderDaysBefore, 1);

    // A partial payment before the new due date leaves it unchanged.
    clock = DateTime(2026, 12, 22, 9);
    await plans.quickSettle(debtId: debt.id, amount: 50000);
    after = (await plans.getDebt(debt.id))!;
    expect(after.dueOn, '2027-01-21');
    expect(await plans.balanceForDebt(debt.id), 150000);

    // Settling the remaining balance leaves the due date as-is (plan done).
    final last = await plans.quickSettle(debtId: debt.id);
    expect(last.amount, 150000);
    expect(last.balanceAfter, 0);
    after = (await plans.getDebt(debt.id))!;
    expect(after.dueOn, '2027-01-21');
    expect(await plans.balanceForDebt(debt.id), 0);
  });

  test('linked expense debt can be planned and settled', () async {
    final food = (await ledger.allGroups()).firstWhere((g) => g.name == 'Makan');
    final saved = await ledger.saveDrafts([
      EntryDraft(
        id: 'linked-expense-${draftSeq++}',
        type: EntryType.expense,
        amount: 50000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'nasi buat dewi',
        personName: 'Dewi',
        debtDirection: DebtKeys.iOwe,
        source: 'form',
      ),
    ]);
    final expenseReceipt = saved.single;
    final debt = await debtFor('Dewi', DebtKeys.iOwe);

    final entries = await plans.entriesForDebt(debt.id);
    expect(entries, hasLength(1));
    expect(entries.single.kind, DebtKeys.borrow);
    expect(entries.single.expenseId, expenseReceipt.entryId);
    expect(await plans.balanceForDebt(debt.id), 50000);

    await plans.setPlan(
      debtId: debt.id,
      dueOn: '2026-12-28',
      installmentAmount: 25000,
      reminderDaysBefore: 1,
    );
    final receipt = await plans.quickSettle(debtId: debt.id, amount: 20000);
    expect(receipt.type, EntryType.debtRepay);
    expect(receipt.personName, 'Dewi');
    expect(receipt.balanceAfter, 30000);
    expect(await plans.balanceForDebt(debt.id), 30000);
    expect((await plans.getDebt(debt.id))!.dueOn, '2026-12-28');
  });
}
