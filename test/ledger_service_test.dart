import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/domain/period_math.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerService service;
  late DateTime clock;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    clock = DateTime(2026, 12, 21, 10);
    db = AppDatabase(NativeDatabase.memory());
    service = LedgerService(db, clock: () => clock);
    await service.ensureSeeded(languageCode: 'id');
  });

  tearDown(() async {
    await db.close();
  });

  ExpenseGroup groupByName(List<ExpenseGroup> groups, String name) =>
      groups.firstWhere((g) => g.name == name);

  EntryDraft draft({
    EntryType type = EntryType.expense,
    int amount = 25000,
    String? groupId,
    String note = '',
    String occurredOn = '2026-12-21',
    String? personName,
  }) {
    return EntryDraft(
      id: 'draft-${type.key}-$amount-${DateTime.now().microsecondsSinceEpoch}',
      type: type,
      amount: amount,
      occurredOn: occurredOn,
      groupId: groupId,
      note: note,
      personName: personName,
      source: 'form',
    );
  }

  test('monthly period math handles calendar and custom start day', () {
    final calendar = monthlyPeriodRange(DateTime(2026, 12, 21), 1);
    expect(calendar.startKey, '2026-12-01');
    expect(calendar.endKey, '2026-12-31');

    final payday = monthlyPeriodRange(DateTime(2026, 12, 21), 25);
    expect(payday.startKey, '2026-11-25');
    expect(payday.endKey, '2026-12-24');

    final next = monthlyPeriodRange(DateTime(2027, 1, 25), 25);
    expect(next.startKey, '2027-01-25');
    expect(next.endKey, '2027-02-24');
  });

  test('seeds starter groups, periods and no budgets', () async {
    final groups = await service.allGroups();
    expect(groups.length, 5);
    final periods = await db.select(db.groupPeriods).get();
    expect(periods.length, 5);
    expect(periods.every((p) => p.budgetAmount == null), isTrue);
    expect(periods.every((p) => p.startDate == '2026-12-01'), isTrue);
  });

  test('monthly period copies previous budget and keeps history', () async {
    final groups = await service.allGroups();
    final food = groupByName(groups, 'Makan');
    final dec = await service.ensurePeriodForDate(food, DateTime(2026, 12, 21));
    await service.updatePeriod(dec.id, budgetAmount: 1500000);

    clock = DateTime(2027, 1, 5);
    await service.ensureMonthlyPeriods();
    final jan = await service.ensurePeriodForDate(food, DateTime(2027, 1, 5));
    expect(jan.id, isNot(dec.id));
    expect(jan.startDate, '2027-01-01');
    expect(jan.budgetAmount, 1500000);

    final oldDec = await service.getPeriod(dec.id);
    expect(oldDec!.budgetAmount, 1500000);
  });

  test('saves expense and returns receipt with budget snapshot', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final period =
        await service.ensurePeriodForDate(food, DateTime(2026, 12, 21));
    await service.updatePeriod(period.id, budgetAmount: 1500000);

    final receipts = await service.saveDrafts([
      draft(groupId: food.id, amount: 25000, note: 'nasi padang'),
      draft(groupId: food.id, amount: 50000, note: 'kopi'),
    ]);
    expect(receipts.length, 2);
    expect(receipts.last.groupName, 'Makan');
    expect(receipts.last.budgetAmount, 1500000);
    expect(receipts.last.periodSpent, 75000);

    final entries = await db.select(db.ledgerEntries).get();
    expect(entries.length, 2);
    expect(entries.every((e) => e.periodId == period.id), isTrue);
  });

  test('missing group and out-of-period fixed dates are invalid', () async {
    final missing = await service.validateDraft(draft());
    expect(
      missing.issues.map((i) => i.code),
      contains(DraftIssueCode.groupMissing),
    );

    final trip = await service.createGroup(
      name: 'Liburan',
      emoji: '🏝️',
      colorValue: 0xFF123456,
      scheduleType: scheduleFixed,
      startDate: '2026-12-10',
      endDate: '2026-12-17',
      budgetAmount: 1000000,
    );
    final valid = await service.validateDraft(
      draft(groupId: trip.id, occurredOn: '2026-12-12'),
    );
    expect(valid.isValid, isTrue);
    expect(valid.periodStart, '2026-12-10');

    final outside = await service.validateDraft(
      draft(groupId: trip.id, occurredOn: '2026-12-18'),
    );
    expect(
      outside.issues.map((i) => i.code),
      contains(DraftIssueCode.periodMissing),
    );
  });

  test('fixed periods cannot overlap', () async {
    final trip = await service.createGroup(
      name: 'Liburan',
      emoji: '🏝️',
      colorValue: 0xFF123456,
      scheduleType: scheduleFixed,
      startDate: '2026-12-10',
      endDate: '2026-12-17',
    );
    expect(
      () => service.addFixedPeriod(
        trip.id,
        startDate: '2026-12-17',
        endDate: '2026-12-20',
      ),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'periodOverlap'),
      ),
    );
    final second = await service.addFixedPeriod(
      trip.id,
      startDate: '2026-12-18',
      endDate: '2026-12-20',
    );
    expect(second.endDate, '2026-12-20');
  });

  test('period dates cannot exclude existing transactions', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final period =
        await service.ensurePeriodForDate(food, DateTime(2026, 12, 21));
    await service.saveDrafts(
      [draft(groupId: food.id, occurredOn: '2026-12-21')],
    );
    expect(
      () => service.updatePeriod(
        period.id,
        startDate: '2026-12-25',
        endDate: '2026-12-31',
        budgetAmount: null,
      ),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'entriesOutsideRange'),
      ),
    );
  });

  test('income and debt ledger flows', () async {
    final income = await service.saveDrafts([
      draft(type: EntryType.income, amount: 500000, note: 'uang bulanan'),
    ]);
    expect(income.single.type, EntryType.income);

    final borrow = await service.saveDrafts([
      draft(
        type: EntryType.debtBorrow,
        amount: 200000,
        personName: 'Cici',
        note: 'pinjam',
      ),
    ]);
    expect(borrow.single.personName, 'Cici');
    expect(borrow.single.balanceAfter, 200000);

    final overpay = await service.validateDraft(
      draft(type: EntryType.debtRepay, amount: 250000, personName: 'cici'),
    );
    expect(
      overpay.issues.map((i) => i.code),
      contains(DraftIssueCode.overpay),
    );

    final repay = await service.saveDrafts([
      draft(type: EntryType.debtRepay, amount: 150000, personName: 'cici'),
    ]);
    expect(repay.single.balanceAfter, 50000);

    final borrowEntry = (await db.select(db.debtLedgerEntries).get())
        .firstWhere((e) => e.kind == DebtKeys.borrow);
    expect(
      () => service.deleteDebtEntry(borrowEntry.id),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'wouldNegativeBalance'),
      ),
    );
  });

  test('edit and soft delete ledger entry recalculates period spent', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    await service.saveDrafts([
      draft(groupId: food.id, amount: 25000, note: 'nasi'),
    ]);
    final entry = (await db.select(db.ledgerEntries).get()).single;
    await service.updateLedgerEntry(
      entry.id,
      draft(groupId: food.id, amount: 40000, note: 'nasi + telur'),
    );
    final updated = (await db.select(db.ledgerEntries).get()).single;
    expect(updated.amount, 40000);
    expect(updated.note, 'nasi + telur');

    await service.deleteLedgerEntry(entry.id);
    final visible = await db.watchLedgerEntries().first;
    expect(visible, isEmpty);
  });

  test('group alias conflicts are rejected across all groups', () async {
    expect(
      () => service.createGroup(
        name: 'Makanan',
        emoji: '🍽️',
        colorValue: 0xFF000000,
        scheduleType: scheduleMonthly,
        monthlyStartDay: 1,
        aliases: const ['makan'],
      ),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'aliasConflict'),
      ),
    );
  });

  test('monthly group with custom start day 25', () async {
    final group = await service.createGroup(
      name: 'Gajian',
      emoji: '💰',
      colorValue: 0xFF123456,
      scheduleType: scheduleMonthly,
      monthlyStartDay: 25,
      budgetAmount: 500000,
      aliases: const ['gajian'],
    );
    final first = (await db.select(db.groupPeriods).get())
        .firstWhere((p) => p.groupId == group.id);
    expect(first.startDate, '2026-11-25');
    expect(first.endDate, '2026-12-24');
    expect(first.budgetAmount, 500000);

    clock = DateTime(2026, 12, 25);
    final next = await service.ensurePeriodForDate(group, clock);
    expect(next.startDate, '2026-12-25');
    expect(next.endDate, '2027-01-24');
    expect(next.budgetAmount, 500000);
  });

  test('lending and collecting uses the same balance math', () async {
    final lend = await service.saveDrafts([
      draft(
        type: EntryType.debtLend,
        amount: 100000,
        personName: 'Budi',
      ),
    ]);
    expect(lend.single.balanceAfter, 100000);

    final over = await service.validateDraft(
      draft(type: EntryType.debtCollect, amount: 150000, personName: 'budi'),
    );
    expect(over.issues.map((i) => i.code), contains(DraftIssueCode.overpay));

    final collect = await service.saveDrafts([
      draft(type: EntryType.debtCollect, amount: 40000, personName: 'budi'),
    ]);
    expect(collect.single.balanceAfter, 60000);
  });

  test('CSV export escapes commas and quotes', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 25000,
        note: 'nasi, "enak"',
      ),
    ]);
    final csv = await service.exportCsv();
    expect(csv, startsWith('date,type,group,amount,note,source'));
    expect(csv, contains('"nasi, ""enak"""'));
  });

  test('invalid backup is rejected without wiping data', () async {
    final before = (await service.allGroups()).length;
    await expectLater(
      service.restoreBackupJson('{not valid json'),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'backupInvalid'),
      ),
    );
    expect((await service.allGroups()).length, before);
  });

  test('backup export and restore round-trips data', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    await service.saveDrafts([
      draft(groupId: food.id, amount: 30000, note: 'bakso'),
    ]);
    await service.saveDrafts([
      draft(type: EntryType.debtBorrow, amount: 100000, personName: 'Anton'),
    ]);
    final json = await service.exportBackupJson();
    expect(json, contains('broke_buddy'));

    final otherDb = AppDatabase(NativeDatabase.memory());
    addTearDown(otherDb.close);
    final other = LedgerService(otherDb, clock: () => clock);
    await other.restoreBackupJson(json);
    expect((await other.allGroups()).length, 5);
    expect((await otherDb.select(otherDb.ledgerEntries).get()).length, 1);
    expect((await otherDb.select(otherDb.debtLedgerEntries).get()).length, 1);
    expect(await otherDb.getSetting('seeded'), 'true');
  });
}
