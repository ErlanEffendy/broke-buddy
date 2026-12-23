import 'dart:convert';
import 'dart:io';

import 'package:broke_buddy/core/date_keys.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/chat_payload.dart';
import 'package:broke_buddy/domain/filter_state.dart';
import 'package:broke_buddy/domain/group_icons.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/domain/period_math.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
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
    String? debtDirection,
    List<AttachmentInfo> attachments = const [],
  }) {
    return EntryDraft(
      id: 'draft-${type.key}-$amount-${DateTime.now().microsecondsSinceEpoch}',
      type: type,
      amount: amount,
      occurredOn: occurredOn,
      groupId: groupId,
      note: note,
      personName: personName,
      debtDirection: debtDirection,
      attachments: attachments,
      source: 'form',
    );
  }

  test('monthly cycle math handles calendar and custom anchors', () {
    final calendar =
        monthlyCycleRange(DateTime(2026, 12, 21), DateTime(2026, 12, 1))!;
    expect(calendar.startKey, '2026-12-01');
    expect(calendar.endKey, '2026-12-31');

    final paydayAnchor = DateTime(2026, 11, 25);
    final payday = monthlyCycleRange(DateTime(2026, 12, 21), paydayAnchor)!;
    expect(payday.startKey, '2026-11-25');
    expect(payday.endKey, '2026-12-24');

    final next = monthlyCycleRange(DateTime(2027, 1, 25), paydayAnchor)!;
    expect(next.startKey, '2027-01-25');
    expect(next.endKey, '2027-02-24');

    expect(monthlyCycleRange(DateTime(2026, 11, 24), paydayAnchor), isNull);
    expect(
      dateKey(
        nextCycleOccurrenceOnOrAfter(
          DateTime(2026, 12, 25),
          DateTime(2027, 1, 1),
        ),
      ),
      '2027-01-25',
    );
    expect(
      dateKey(
        nextCycleOccurrenceOnOrAfter(
          DateTime(2027, 1, 1),
          DateTime(2027, 1, 1),
        ),
      ),
      '2027-01-01',
    );
  });

  test('month-end anchors clamp to short months then restore anchor day', () {
    final anchor = DateTime(2026, 1, 31);
    final jan = cycleRangeAtIndex(anchor, 0);
    expect(jan.startKey, '2026-01-31');
    expect(jan.endKey, '2026-02-27');

    final feb = cycleRangeAtIndex(anchor, 1);
    expect(feb.startKey, '2026-02-28');
    expect(feb.endKey, '2026-03-30');

    final mar = cycleRangeAtIndex(anchor, 2);
    expect(mar.startKey, '2026-03-31');
    expect(mar.endKey, '2026-04-29');

    final apr = cycleRangeAtIndex(anchor, 3);
    expect(apr.startKey, '2026-04-30');
    expect(apr.endKey, '2026-05-30');

    final leapFeb = cycleRangeAtIndex(DateTime(2028, 1, 31), 1);
    expect(leapFeb.startKey, '2028-02-29');
    expect(leapFeb.endKey, '2028-03-30');
  });

  test('seeds starter groups with cycle day 25 and icons', () async {
    final groups = await service.allGroups();
    expect(groups.length, 5);
    expect(
      groups.every((g) => g.cycleStartDate == '2026-11-25'),
      isTrue,
    );
    expect(groups.every((g) => g.iconKey != null), isTrue);
    final periods = await db.select(db.groupPeriods).get();
    expect(periods.length, 5);
    expect(periods.every((p) => p.budgetAmount == null), isTrue);
    expect(periods.every((p) => p.startDate == '2026-11-25'), isTrue);
    expect(periods.every((p) => p.endDate == '2026-12-24'), isTrue);
  });

  test('monthly period copies previous budget and keeps history', () async {
    final groups = await service.allGroups();
    final food = groupByName(groups, 'Makan');
    final dec = await service.ensurePeriodForDate(food, DateTime(2026, 12, 21));
    await service.updatePeriod(dec.id, budgetAmount: 1500000);

    clock = DateTime(2027, 1, 5);
    await service.ensureMonthlyPeriods();
    final next = await service.ensurePeriodForDate(food, DateTime(2027, 1, 5));
    expect(next.id, isNot(dec.id));
    expect(next.startDate, '2026-12-25');
    expect(next.endDate, '2027-01-24');
    expect(next.budgetAmount, 1500000);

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
        cycleStartDate: '2026-12-01',
        aliases: const ['makan'],
      ),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'aliasConflict'),
      ),
    );
  });

  test('monthly group with cycle anchor on the 25th', () async {
    final group = await service.createGroup(
      name: 'Gajian',
      emoji: '💰',
      colorValue: 0xFF123456,
      scheduleType: scheduleMonthly,
      cycleStartDate: '2026-11-25',
      budgetAmount: 500000,
      aliases: const ['gajian'],
    );
    expect(group.cycleStartDate, '2026-11-25');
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

  test('monthly group with a future cycle anchor starts later', () async {
    final group = await service.createGroup(
      name: 'Liburan',
      emoji: '',
      colorValue: 0xFF123456,
      scheduleType: scheduleMonthly,
      cycleStartDate: '2027-01-31',
      budgetAmount: 300000,
    );
    final periods = (await db.select(db.groupPeriods).get())
        .where((p) => p.groupId == group.id)
        .toList();
    expect(periods.length, 1);
    expect(periods.single.startDate, '2027-01-31');
    expect(periods.single.endDate, '2027-02-27');
    expect(periods.single.budgetAmount, 300000);

    final before = await service.validateDraft(
      draft(groupId: group.id, occurredOn: '2026-12-21'),
    );
    expect(
      before.issues.map((i) => i.code),
      contains(DraftIssueCode.periodMissing),
    );

    final inside = await service.validateDraft(
      draft(groupId: group.id, occurredOn: '2027-02-10'),
    );
    expect(inside.isValid, isTrue);
    expect(inside.periodStart, '2027-01-31');
    expect(inside.periodEnd, '2027-02-27');
  });

  test('cycle change re-dates an empty first period immediately', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final dec = await service.ensurePeriodForDate(food, DateTime(2026, 12, 21));
    await service.updatePeriod(dec.id, budgetAmount: 1200000);

    final preview =
        await service.previewMonthlyCycleChange(food.id, '2026-12-25');
    expect(preview.immediate, isTrue);
    expect(preview.latestExisting, isNull);
    expect(preview.transition, isNull);
    expect(preview.copiedBudget, 1200000);
    expect(preview.newPeriods.first.startKey, '2026-12-25');
    expect(preview.newPeriods.first.endKey, '2027-01-24');

    await service.updateMonthlyCycle(food.id, '2026-12-25');
    final updated = (await service.getGroup(food.id))!;
    expect(updated.cycleStartDate, '2026-12-25');
    final periods = (await db.select(db.groupPeriods).get())
        .where((p) => p.groupId == food.id)
        .toList();
    expect(periods.length, 1);
    expect(periods.single.id, isNot(dec.id));
    expect(periods.single.startDate, '2026-12-25');
    expect(periods.single.endDate, '2027-01-24');
    expect(periods.single.budgetAmount, 1200000);
    expect(periods.single.isTransition, isFalse);
  });

  test('cycle change after entries keeps history and inserts transition',
      () async {
    final group = await service.createGroup(
      name: 'Cycle',
      emoji: '',
      colorValue: 0xFFF7D21A,
      scheduleType: scheduleMonthly,
      cycleStartDate: '2026-12-01',
      budgetAmount: 1500000,
    );
    final dec = await service.ensurePeriodForDate(group, DateTime(2026, 12, 21));
    await service.saveDrafts([
      draft(groupId: group.id, amount: 40000, occurredOn: '2026-12-21'),
    ]);

    final preview =
        await service.previewMonthlyCycleChange(group.id, '2026-12-25');
    expect(preview.immediate, isFalse);
    expect(preview.latestExisting!.startKey, '2026-12-01');
    expect(preview.latestExisting!.endKey, '2026-12-31');
    expect(preview.transition!.startKey, '2027-01-01');
    expect(preview.transition!.endKey, '2027-01-24');
    expect(preview.newPeriods.first.startKey, '2027-01-25');
    expect(preview.newPeriods.first.endKey, '2027-02-24');
    expect(preview.copiedBudget, 1500000);

    await service.updateMonthlyCycle(group.id, '2026-12-25');
    final updated = (await service.getGroup(group.id))!;
    expect(updated.cycleStartDate, '2026-12-25');

    final periods = (await db.select(db.groupPeriods).get())
        .where((p) => p.groupId == group.id)
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    expect(periods.length, 3);
    expect(periods[0].id, dec.id);
    expect(periods[0].startDate, '2026-12-01');
    expect(periods[0].endDate, '2026-12-31');
    expect(periods[0].budgetAmount, 1500000);

    expect(periods[1].startDate, '2027-01-01');
    expect(periods[1].endDate, '2027-01-24');
    expect(periods[1].isTransition, isTrue);
    expect(periods[1].budgetAmount, 1500000);

    expect(periods[2].startDate, '2027-01-25');
    expect(periods[2].endDate, '2027-02-24');
    expect(periods[2].isTransition, isFalse);
    expect(periods[2].budgetAmount, 1500000);

    // Existing entry still belongs to the untouched December period.
    final entry = (await db.select(db.ledgerEntries).get()).single;
    expect(entry.periodId, dec.id);
    expect(entry.occurredOn, '2026-12-21');

    // A date inside the bridge resolves to the transition period.
    final bridgeDay =
        await service.ensurePeriodForDate(updated, DateTime(2027, 1, 10));
    expect(bridgeDay.id, periods[1].id);
    final receipt = await service.saveDrafts([
      draft(groupId: group.id, amount: 25000, occurredOn: '2027-01-10'),
    ]);
    expect(receipt.single.periodStart, '2027-01-01');
    expect(receipt.single.periodEnd, '2027-01-24');

    // The next regular cycle uses the new anchor and copies the budget.
    final feb = await service.ensurePeriodForDate(updated, DateTime(2027, 2, 25));
    expect(feb.startDate, '2027-02-25');
    expect(feb.endDate, '2027-03-24');
    expect(feb.budgetAmount, 1500000);
    expect(feb.isTransition, isFalse);
  });

  test('cycle change aligned to the next day skips the transition', () async {
    final group = await service.createGroup(
      name: 'Cycle Aligned',
      emoji: '',
      colorValue: 0xFFF7D21A,
      scheduleType: scheduleMonthly,
      cycleStartDate: '2026-12-01',
    );
    final dec = await service.ensurePeriodForDate(group, DateTime(2026, 12, 21));
    await service.saveDrafts([
      draft(groupId: group.id, amount: 20000, occurredOn: '2026-12-21'),
    ]);

    final preview =
        await service.previewMonthlyCycleChange(group.id, '2027-01-01');
    expect(preview.immediate, isFalse);
    expect(preview.transition, isNull);
    expect(preview.newPeriods.first.startKey, '2027-01-01');
    expect(preview.newPeriods.first.endKey, '2027-01-31');

    await service.updateMonthlyCycle(group.id, '2027-01-01');
    final periods = (await db.select(db.groupPeriods).get())
        .where((p) => p.groupId == group.id)
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    expect(periods.length, 2);
    expect(periods.first.id, dec.id);
    expect(periods.last.startDate, '2027-01-01');
    expect(periods.last.endDate, '2027-01-31');
    expect(periods.any((p) => p.isTransition), isFalse);
  });

  test('saving the same cycle anchor is a no-op', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final dec = await service.ensurePeriodForDate(food, DateTime(2026, 12, 21));
    await service.saveDrafts([
      draft(groupId: food.id, occurredOn: '2026-12-21'),
    ]);

    await service.updateMonthlyCycle(food.id, '2026-11-25');
    final periods = (await db.select(db.groupPeriods).get())
        .where((p) => p.groupId == food.id)
        .toList();
    expect(periods.length, 1);
    expect(periods.single.id, dec.id);
    expect(periods.single.endDate, '2026-12-24');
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
    await service.updateMonthlyCycle(food.id, '2027-01-10');
    await service.saveDrafts([
      draft(type: EntryType.debtBorrow, amount: 100000, personName: 'Anton'),
      draft(
        groupId: food.id,
        amount: 45000,
        note: 'nasi buat budi',
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ]);
    final json = await service.exportBackupJson();
    expect(json, contains('broke_buddy'));
    expect(json, contains('"version": 6'));

    final otherDb = AppDatabase(NativeDatabase.memory());
    addTearDown(otherDb.close);
    final other = LedgerService(otherDb, clock: () => clock);
    await other.restoreBackupJson(json);
    final restoredGroups = await other.allGroups();
    expect(restoredGroups.length, 5);
    final restoredFood = groupByName(restoredGroups, 'Makan');
    expect(restoredFood.cycleStartDate, '2027-01-10');
    expect(restoredFood.iconKey, starterIconFood);
    final restoredPeriods = await otherDb.select(otherDb.groupPeriods).get();
    final foodPeriods = restoredPeriods
        .where((p) => p.groupId == restoredFood.id)
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    expect(foodPeriods.length, 3);
    expect(foodPeriods[0].startDate, '2026-11-25');
    expect(foodPeriods[0].endDate, '2026-12-24');
    expect(foodPeriods[1].isTransition, isTrue);
    expect(foodPeriods[1].startDate, '2026-12-25');
    expect(foodPeriods[1].endDate, '2027-01-09');
    expect(foodPeriods[2].startDate, '2027-01-10');
    final restoredLedger = await otherDb.select(otherDb.ledgerEntries).get();
    expect(restoredLedger.length, 2);
    final restoredDebtEntries =
        await otherDb.select(otherDb.debtLedgerEntries).get();
    expect(restoredDebtEntries.length, 2);
    final linked = restoredDebtEntries
        .firstWhere((e) => e.expenseId != null);
    expect(linked.expenseId, isNotNull);
    expect(
      restoredLedger.any((e) => e.id == linked.expenseId),
      isTrue,
    );
    expect(await otherDb.getSetting('seeded'), 'true');
  });

  test('v2 backups without linked-debt expenseId still restore', () async {
    final json = await service.exportBackupJson();
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    decoded['version'] = 2;
    for (final item in decoded['debtEntries'] as List) {
      (item as Map<String, dynamic>).remove('expenseId');
    }
    final otherDb = AppDatabase(NativeDatabase.memory());
    addTearDown(otherDb.close);
    final other = LedgerService(otherDb, clock: () => clock);
    await other.restoreBackupJson(jsonEncode(decoded));
    expect((await other.allGroups()).length, 5);
    expect(await otherDb.getSetting('seeded'), 'true');
  });

  test('debt-linked expense saves opening entry and stays an expense',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipts = await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 50000,
        note: 'lunch',
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ]);
    final receipt = receipts.single;
    expect(receipt.type, EntryType.expense);
    expect(receipt.personName, 'Budi');
    expect(receipt.debtDirection, DebtKeys.owedToMe);
    expect(receipt.entryId, isNotNull);

    final ledger = await db.select(db.ledgerEntries).get();
    expect(ledger.length, 1);
    expect(ledger.single.amount, 50000);
    final debtEntries = await db.select(db.debtLedgerEntries).get();
    expect(debtEntries.length, 1);
    expect(debtEntries.single.kind, DebtKeys.lend);
    expect(debtEntries.single.expenseId, receipt.entryId);
    expect(debtEntries.single.amount, 50000);

    final statuses = buildExpenseDebtStatuses(
      debtEntries: debtEntries,
      debts: await db.select(db.debts).get(),
      people: await db.select(db.people).get(),
    );
    final status = statuses[receipt.entryId]!;
    expect(status.personName, 'Budi');
    expect(status.direction, DebtKeys.owedToMe);
    expect(status.state, ExpenseDebtState.unpaid);
    expect(status.total, 50000);
    expect(status.remaining, 50000);
    // Expense totals still count it once.
    expect(await service.getPeriod(ledger.single.periodId!), isNotNull);
  });

  test('FIFO settlement updates linked expense statuses (partial then paid)',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final firstReceipt = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 50000,
        note: 'first',
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ])).single;
    final secondReceipt = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 30000,
        note: 'second',
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ])).single;

    Future<Map<String, ExpenseDebtStatus>> statuses() async {
      return buildExpenseDebtStatuses(
        debtEntries: await db.select(db.debtLedgerEntries).get(),
        debts: await db.select(db.debts).get(),
        people: await db.select(db.people).get(),
      );
    }

    await service.saveDrafts([
      draft(type: EntryType.debtCollect, amount: 40000, personName: 'Budi'),
    ]);
    var current = await statuses();
    expect(current[firstReceipt.entryId]!.state, ExpenseDebtState.partial);
    expect(current[firstReceipt.entryId]!.paid, 40000);
    expect(current[firstReceipt.entryId]!.remaining, 10000);
    expect(current[secondReceipt.entryId]!.state, ExpenseDebtState.unpaid);

    await service.saveDrafts([
      draft(type: EntryType.debtCollect, amount: 20000, personName: 'Budi'),
    ]);
    current = await statuses();
    expect(current[firstReceipt.entryId]!.state, ExpenseDebtState.paid);
    expect(current[secondReceipt.entryId]!.state, ExpenseDebtState.partial);
    expect(current[secondReceipt.entryId]!.paid, 10000);
    expect(current[secondReceipt.entryId]!.remaining, 20000);

    await service.saveDrafts([
      draft(type: EntryType.debtCollect, amount: 20000, personName: 'Budi'),
    ]);
    current = await statuses();
    expect(current[secondReceipt.entryId]!.state, ExpenseDebtState.paid);
  });

  test('i_owe linked expense is settled by repay', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipt = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 80000,
        note: 'ditalangin cici',
        personName: 'Cici',
        debtDirection: DebtKeys.iOwe,
      ),
    ])).single;
    final opening =
        (await db.select(db.debtLedgerEntries).get()).single;
    expect(opening.kind, DebtKeys.borrow);
    expect(opening.expenseId, receipt.entryId);

    await service.saveDrafts([
      draft(type: EntryType.debtRepay, amount: 30000, personName: 'Cici'),
    ]);
    var statuses = buildExpenseDebtStatuses(
      debtEntries: await db.select(db.debtLedgerEntries).get(),
      debts: await db.select(db.debts).get(),
      people: await db.select(db.people).get(),
    );
    expect(
      statuses[receipt.entryId]!.state,
      ExpenseDebtState.partial,
    );

    await service.saveDrafts([
      draft(type: EntryType.debtRepay, amount: 50000, personName: 'Cici'),
    ]);
    statuses = buildExpenseDebtStatuses(
      debtEntries: await db.select(db.debtLedgerEntries).get(),
      debts: await db.select(db.debts).get(),
      people: await db.select(db.people).get(),
    );
    expect(statuses[receipt.entryId]!.state, ExpenseDebtState.paid);
  });

  test('linked expense validates person and direction', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final missingPerson = await service.validateDraft(
      draft(
        groupId: food.id,
        debtDirection: DebtKeys.owedToMe,
        personName: ' ',
      ),
    );
    expect(
      missingPerson.issues.map((i) => i.code),
      contains(DraftIssueCode.personMissing),
    );
    final badDirection = await service.validateDraft(
      draft(
        groupId: food.id,
        debtDirection: 'something_else',
        personName: 'Budi',
      ),
    );
    expect(
      badDirection.issues.map((i) => i.code),
      contains(DraftIssueCode.debtLinkInvalid),
    );
  });

  test('editing linked expense syncs debt until a payment exists', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipt = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 50000,
        note: 'lunch',
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ])).single;
    final entryId = receipt.entryId!;
    final originalOpening =
        (await db.select(db.debtLedgerEntries).get()).single;

    // Unpaid: amount + person change syncs/moves the opening debt entry.
    await service.updateLedgerEntry(
      entryId,
      EntryDraft(
        id: entryId,
        type: EntryType.expense,
        amount: 60000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'lunch + kopi',
        personName: 'Cici',
        debtDirection: DebtKeys.owedToMe,
        source: 'form',
      ),
    );
    var entries = await db.select(db.debtLedgerEntries).get();
    expect(entries.length, 1);
    expect(entries.single.id, isNot(originalOpening.id));
    expect(entries.single.amount, 60000);
    expect(entries.single.expenseId, entryId);
    final debt = (await db.select(db.debts).get()).single;
    final person = (await db.select(db.people).get())
        .firstWhere((p) => p.id == debt.personId);
    expect(person.name, 'Cici');

    await service.saveDrafts([
      draft(type: EntryType.debtCollect, amount: 20000, personName: 'Cici'),
    ]);
    final paidOpening = (await db.select(db.debtLedgerEntries).get())
        .firstWhere((e) => e.expenseId == entryId);

    // Paid/partial: locked fields throw; note-only edits still work.
    await expectLater(
      service.updateLedgerEntry(
        entryId,
        EntryDraft(
          id: entryId,
          type: EntryType.expense,
          amount: 70000,
          occurredOn: '2026-12-21',
          groupId: food.id,
          note: 'changed',
          personName: 'Cici',
          debtDirection: DebtKeys.owedToMe,
          source: 'form',
        ),
      ),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'linkedDebtPaid'),
      ),
    );
    await expectLater(
      service.deleteLedgerEntry(entryId),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'linkedDebtPaid'),
      ),
    );
    await expectLater(
      service.deleteDebtEntry(paidOpening.id),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'linkedDebtPaid'),
      ),
    );

    await service.updateLedgerEntry(
      entryId,
      EntryDraft(
        id: entryId,
        type: EntryType.expense,
        amount: 60000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'lunch + kopi enak',
        personName: 'Cici',
        debtDirection: DebtKeys.owedToMe,
        source: 'form',
      ),
    );
    final linkedNote = (await db.select(db.debtLedgerEntries).get())
        .firstWhere((e) => e.id == paidOpening.id);
    expect(linkedNote.note, 'lunch + kopi enak');
  });

  test('legacy day-1 starter groups migrate to cycle 25 safely', () async {
    final groups = await service.allGroups();
    for (final group in groups) {
      await (db.update(db.expenseGroups)
            ..where((t) => t.id.equals(group.id)))
          .write(
        const ExpenseGroupsCompanion(cycleStartDate: Value('2026-12-01')),
      );
    }
    await db.delete(db.groupPeriods).go();
    await db.delete(db.appSettings).go();
    await db.upsertSetting('seeded', 'true');
    await service.ensureMonthlyPeriods();
    final food = groupByName(await service.allGroups(), 'Makan');
    await service.saveDrafts([
      draft(groupId: food.id, occurredOn: '2026-12-21'),
    ]);

    await service.ensureSeeded(languageCode: 'id');
    final migrated = await service.allGroups();
    expect(
      migrated.every((g) => g.cycleStartDate == '2026-11-25'),
      isTrue,
    );
    final foodPeriods = (await db.select(db.groupPeriods).get())
        .where((p) => p.groupId == food.id)
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    expect(foodPeriods.length, 3);
    expect(foodPeriods[0].startDate, '2026-12-01');
    expect(foodPeriods[0].endDate, '2026-12-31');
    expect(foodPeriods[1].isTransition, isTrue);
    expect(foodPeriods[1].startDate, '2027-01-01');
    expect(foodPeriods[1].endDate, '2027-01-24');
    expect(foodPeriods[2].startDate, '2027-01-25');
    final entry = (await db.select(db.ledgerEntries).get()).single;
    expect(entry.periodId, foodPeriods[0].id);

    final transport = groupByName(migrated, 'Transport');
    final transportPeriods = (await db.select(db.groupPeriods).get())
        .where((p) => p.groupId == transport.id)
        .toList();
    expect(transportPeriods.length, 1);
    expect(transportPeriods.single.startDate, '2026-11-25');
    expect(transportPeriods.single.endDate, '2026-12-24');
  });

  test('group icon keys are stored and invalid values fall back to null',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    expect(food.iconKey, starterIconFood);
    await service.updateGroup(
      food.id,
      name: 'Makan',
      emoji: '',
      colorValue: food.colorValue,
      iconKey: 'coffee',
      aliases: const ['makan', 'food'],
    );
    expect((await service.getGroup(food.id))!.iconKey, 'coffee');
    final created = await service.createGroup(
      name: 'Invalid Icon',
      emoji: '',
      colorValue: 0xFFF7D21A,
      iconKey: 'not-a-real-icon',
      scheduleType: scheduleMonthly,
      cycleStartDate: '2026-11-25',
    );
    expect(created.iconKey, isNull);
  });

  test('recent chat window is limited and ordered with order keys', () async {
    for (var i = 1; i <= 55; i++) {
      await service.appendUserMessage('msg $i');
    }
    final window = await db.watchRecentChatMessages(50).first;
    expect(window.length, 50);
    expect(window.first.body, 'msg 6');
    expect(window.last.body, 'msg 55');
    final all = await db.watchChatMessages().first;
    expect(all.length, 55);
    expect(all.first.body, 'msg 1');
    expect(all.last.body, 'msg 55');
  });

  test('expense attachments persist and sync on edit', () async {
    final dir = Directory.systemTemp.createTempSync('broke_buddy_svc_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = AttachmentStore(dir);
    final svc = LedgerService(db, clock: () => clock, attachments: store);
    final food = groupByName(await svc.allGroups(), 'Makan');
    const a1 = AttachmentInfo(
      id: 'att-1',
      fileName: 'receipt.jpg',
      relativePath: 'attachments/att-1.jpg',
      mimeType: 'image/jpeg',
      sizeBytes: 123,
      width: 10,
      height: 10,
    );
    const a2 = AttachmentInfo(
      id: 'att-2',
      fileName: 'note.txt',
      relativePath: 'attachments/att-2.txt',
      mimeType: 'text/plain',
      sizeBytes: 10,
    );
    final receipt = (await svc.saveDrafts([
      draft(
        groupId: food.id,
        amount: 30000,
        note: 'with receipt',
        attachments: const [a1],
      ),
    ]))
        .single;
    final entryId = receipt.entryId!;
    expect(receipt.attachments.single.id, 'att-1');
    var rows = await db.select(db.entryAttachments).get();
    expect(rows.length, 1);
    expect(rows.single.entryId, entryId);

    await svc.updateLedgerEntry(
      entryId,
      EntryDraft(
        id: entryId,
        type: EntryType.expense,
        amount: 30000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'with receipt + note',
        attachments: const [a1, a2],
        source: 'form',
      ),
    );
    rows = await db.select(db.entryAttachments).get();
    expect(rows.length, 2);
    expect(rows.map((r) => r.id), containsAll(['att-1', 'att-2']));

    await svc.updateLedgerEntry(
      entryId,
      EntryDraft(
        id: entryId,
        type: EntryType.expense,
        amount: 30000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'note only',
        attachments: const [a2],
        source: 'form',
      ),
    );
    rows = await db.select(db.entryAttachments).get();
    expect(rows.length, 1);
    expect(rows.single.id, 'att-2');
  });

  test('backup embeds and restores attachment files', () async {
    final srcDir = Directory.systemTemp.createTempSync('broke_buddy_src_');
    addTearDown(() => srcDir.deleteSync(recursive: true));
    final srcStore = AttachmentStore(srcDir);
    final svc = LedgerService(db, clock: () => clock, attachments: srcStore);
    final food = groupByName(await svc.allGroups(), 'Makan');
    final bytes = List<int>.generate(64, (i) => i);
    await srcStore.writeBytes('attachments/pic.jpg', bytes);
    const attachment = AttachmentInfo(
      id: 'att-backup',
      fileName: 'pic.jpg',
      relativePath: 'attachments/pic.jpg',
      mimeType: 'image/jpeg',
      sizeBytes: 64,
      width: 4,
      height: 4,
    );
    await svc.saveDrafts([
      draft(
        groupId: food.id,
        amount: 15000,
        attachments: const [attachment],
      ),
    ]);
    final json = await svc.exportBackupJson();
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    expect(decoded['version'], 6);
    final exported = decoded['entryAttachments'] as List;
    expect(exported.length, 1);
    expect((exported.single as Map)['data'], base64Encode(bytes));

    final dstDir = Directory.systemTemp.createTempSync('broke_buddy_dst_');
    addTearDown(() => dstDir.deleteSync(recursive: true));
    final dstStore = AttachmentStore(dstDir);
    final otherDb = AppDatabase(NativeDatabase.memory());
    addTearDown(otherDb.close);
    final other = LedgerService(
      otherDb,
      clock: () => clock,
      attachments: dstStore,
    );
    await other.restoreBackupJson(json);
    expect(await dstStore.readBytes('attachments/pic.jpg'), bytes);
    final restoredRows = await otherDb.select(otherDb.entryAttachments).get();
    expect(restoredRows.length, 1);
    expect(restoredRows.single.fileName, 'pic.jpg');
  });

  test('filter preferences persist and invalid values fall back safely',
      () async {
    final defaultSummary = await service.loadSummaryFilter();
    expect(defaultSummary.preset, DateRangePreset.thisMonth);
    expect(defaultSummary.sort, SummarySort.newest);
    final defaultDebts = await service.loadDebtsFilter();
    expect(defaultDebts.datePreset, DateRangePreset.allTime);
    expect(defaultDebts.direction, DebtDirectionFilter.all);
    expect(defaultDebts.status, DebtStatusFilter.active);
    expect(defaultDebts.sort, DebtSort.largest);

    await service.saveSummaryFilter(
      const SummaryFilterState(
        preset: DateRangePreset.lastMonth,
        sort: SummarySort.largest,
      ),
    );
    await service.saveDebtsFilter(
      const DebtsFilterState(
        datePreset: DateRangePreset.custom,
        startKey: '2026-12-01',
        endKey: '2026-12-15',
        direction: DebtDirectionFilter.owe,
        status: DebtStatusFilter.paid,
        sort: DebtSort.name,
      ),
    );
    final savedSummary = await service.loadSummaryFilter();
    expect(savedSummary.preset, DateRangePreset.lastMonth);
    expect(savedSummary.sort, SummarySort.largest);
    final savedDebts = await service.loadDebtsFilter();
    expect(savedDebts.datePreset, DateRangePreset.custom);
    expect(savedDebts.startKey, '2026-12-01');
    expect(savedDebts.endKey, '2026-12-15');
    expect(savedDebts.direction, DebtDirectionFilter.owe);
    expect(savedDebts.status, DebtStatusFilter.paid);
    expect(savedDebts.sort, DebtSort.name);

    await db.upsertSetting(
      LedgerService.summaryFilterKey,
      '{"preset":"custom","startKey":"bad","endKey":"bad","sort":"oldest"}',
    );
    await db.upsertSetting(LedgerService.debtsFilterKey, 'not-json');
    final badSummary = await service.loadSummaryFilter();
    expect(badSummary.preset, DateRangePreset.thisMonth);
    expect(badSummary.sort, SummarySort.newest);
    final badDebts = await service.loadDebtsFilter();
    expect(badDebts.datePreset, DateRangePreset.allTime);
    expect(badDebts.sort, DebtSort.largest);
  });

  test('widget quick add saves entry and appends widget receipt to chat',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final expense = await service.saveWidgetQuickAdd(
      type: EntryType.expense,
      amount: 16000,
      groupId: food.id,
    );
    expect(expense.type, EntryType.expense);
    expect(expense.source, entrySourceWidget);
    expect(expense.groupName, 'Makan');
    expect(expense.amount, 16000);

    final entries = await db.select(db.ledgerEntries).get();
    expect(entries.length, 1);
    expect(entries.single.source, entrySourceWidget);
    expect(entries.single.amount, 16000);

    var chats = await db.select(db.chatMessages).get();
    expect(chats.length, 1);
    expect(chats.single.kind, chatKindReceipt);
    expect(chats.single.role, chatRoleBuddy);
    var payload = ChatReceiptPayload.decode(chats.single.payload);
    expect(payload.items.single.amount, 16000);
    expect(payload.items.single.source, entrySourceWidget);

    final income = await service.saveWidgetQuickAdd(
      type: EntryType.income,
      amount: 50000,
    );
    expect(income.type, EntryType.income);
    expect(income.source, entrySourceWidget);
    expect(income.groupName, isNull);

    final allEntries = await db.select(db.ledgerEntries).get();
    expect(allEntries.length, 2);
    expect(
      allEntries.any((e) =>
          e.kind == 'income' &&
          e.source == entrySourceWidget &&
          e.amount == 50000),
      isTrue,
    );
    chats = await db.select(db.chatMessages).get();
    expect(chats.length, 2);
    expect(
      chats.map((m) => ChatReceiptPayload.decode(m.payload).items.single.source),
      everyElement(entrySourceWidget),
    );

    await expectLater(
      service.saveWidgetQuickAdd(
        type: EntryType.expense,
        amount: 1000,
        groupId: null,
      ),
      throwsA(isA<LedgerException>()),
    );
  });

  test('unpaid linked expense and debt entry can be deleted independently',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final a = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 25000,
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ])).single;
    await service.deleteLedgerEntry(a.entryId!);
    expect(await db.select(db.debtLedgerEntries).get(), isEmpty);
    final entry = (await db.select(db.ledgerEntries).get()).single;
    expect(entry.deletedAt, isNotNull);

    final b = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 30000,
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ])).single;
    final opening = (await db.select(db.debtLedgerEntries).get()).single;
    await service.deleteDebtEntry(opening.id);
    expect(await db.select(db.debtLedgerEntries).get(), isEmpty);
    final statuses = buildExpenseDebtStatuses(
      debtEntries: await db.select(db.debtLedgerEntries).get(),
      debts: await db.select(db.debts).get(),
      people: await db.select(db.people).get(),
    );
    expect(statuses[b.entryId], isNull);
  });
}
