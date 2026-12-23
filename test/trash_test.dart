import 'dart:convert';
import 'dart:io';

import 'package:broke_buddy/core/date_keys.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/chat_payload.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerService service;
  late DateTime clock;
  var draftSeq = 0;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    draftSeq = 0;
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
    draftSeq++;
    return EntryDraft(
      id: 'trash-draft-$draftSeq',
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

  test('soft delete hides entry, restore brings it back, and errors are coded',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipts = await service.saveDrafts([
      draft(groupId: food.id, amount: 25000, note: 'nasi'),
      draft(type: EntryType.income, amount: 100000, note: 'gaji'),
    ]);
    final expenseId = receipts[0].entryId!;
    final incomeId = receipts[1].entryId!;

    expect(await db.watchLedgerEntries().first, hasLength(2));
    expect(await db.watchDeletedLedgerEntries().first, isEmpty);

    await service.deleteLedgerEntry(expenseId);
    var active = await db.watchLedgerEntries().first;
    expect(active.map((e) => e.id), [incomeId]);
    var deleted = await db.watchDeletedLedgerEntries().first;
    expect(deleted.map((e) => e.id), [expenseId]);
    final snapshot = await (db.select(db.trashSnapshots)
          ..where((t) => t.entryId.equals(expenseId)))
        .getSingle();
    expect(snapshot.linkedDebtJson, isNull);
    expect(snapshot.createdAt, clock);

    await service.restoreLedgerEntry(expenseId);
    active = await db.watchLedgerEntries().first;
    expect(active.map((e) => e.id), containsAll([expenseId, incomeId]));
    expect(active.fold<int>(0, (sum, e) => sum + e.amount), 125000);
    expect(await db.watchDeletedLedgerEntries().first, isEmpty);
    expect(await db.select(db.trashSnapshots).get(), isEmpty);
    final restored = await (db.select(db.ledgerEntries)
          ..where((t) => t.id.equals(expenseId)))
        .getSingle();
    expect(restored.deletedAt, isNull);
    expect(restored.periodId, isNotNull);

    await service.deleteLedgerEntry(incomeId);
    expect(
      (await db.watchDeletedLedgerEntries().first).map((e) => e.id),
      [incomeId],
    );
    await service.restoreLedgerEntry(incomeId);
    final income = await (db.select(db.ledgerEntries)
          ..where((t) => t.id.equals(incomeId)))
        .getSingle();
    expect(income.deletedAt, isNull);
    expect(income.periodId, isNull);
    active = await db.watchLedgerEntries().first;
    expect(active.map((e) => e.id), containsAll([expenseId, incomeId]));

    await expectLater(
      service.restoreLedgerEntry(incomeId),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'entryNotDeleted'),
      ),
    );
    await expectLater(
      service.restoreLedgerEntry('missing-entry'),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'entryNotFound'),
      ),
    );
  });

  test('deleting unpaid linked expense snapshots debt and restore recreates it',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipt = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 50000,
        note: 'lunch',
        personName: 'Budi',
        debtDirection: DebtKeys.iOwe,
      ),
    ]))
        .single;
    final entryId = receipt.entryId!;
    final opening = (await db.select(db.debtLedgerEntries).get()).single;
    final debt = (await db.select(db.debts).get()).single;
    final person = (await db.select(db.people).get()).single;

    await service.deleteLedgerEntry(entryId);
    expect(await db.select(db.debtLedgerEntries).get(), isEmpty);
    expect(await db.select(db.debts).get(), isEmpty);
    final snapshot = (await db.select(db.trashSnapshots).get()).single;
    expect(snapshot.entryId, entryId);
    expect(snapshot.createdAt, clock);
    final decoded =
        jsonDecode(snapshot.linkedDebtJson!) as Map<String, dynamic>;
    final debtJson = decoded['debt'] as Map<String, dynamic>;
    final personJson = decoded['person'] as Map<String, dynamic>;
    final openingJson = decoded['opening'] as Map<String, dynamic>;
    expect(debtJson['id'], debt.id);
    expect(debtJson['personId'], person.id);
    expect(debtJson['direction'], DebtKeys.iOwe);
    expect(debtJson['openedOn'], '2026-12-21');
    expect(personJson['id'], person.id);
    expect(personJson['name'], 'Budi');
    expect(personJson['normalizedName'], 'budi');
    expect(openingJson['id'], opening.id);
    expect(openingJson['kind'], DebtKeys.borrow);
    expect(openingJson['debtId'], debt.id);
    expect(openingJson['amount'], 50000);
    expect(openingJson['occurredOn'], '2026-12-21');
    expect(openingJson['expenseId'], entryId);
    expect(openingJson['orderKey'], opening.orderKey);

    // Simulate the person having been pruned as well.
    await db.delete(db.people).go();
    expect(await db.select(db.people).get(), isEmpty);

    await service.restoreLedgerEntry(entryId);
    expect(await db.select(db.trashSnapshots).get(), isEmpty);
    final restoredEntry = (await db.select(db.ledgerEntries).get()).single;
    expect(restoredEntry.deletedAt, isNull);
    expect(restoredEntry.periodId, isNotNull);

    final restoredPerson = (await db.select(db.people).get()).single;
    expect(restoredPerson.id, person.id);
    expect(restoredPerson.name, 'Budi');
    expect(restoredPerson.normalizedName, 'budi');
    final restoredDebt = (await db.select(db.debts).get()).single;
    expect(restoredDebt.id, debt.id);
    expect(restoredDebt.personId, person.id);
    expect(restoredDebt.direction, DebtKeys.iOwe);
    final restoredOpening =
        (await db.select(db.debtLedgerEntries).get()).single;
    expect(restoredOpening.id, opening.id);
    expect(restoredOpening.kind, DebtKeys.borrow);
    expect(restoredOpening.debtId, debt.id);
    expect(restoredOpening.amount, 50000);
    expect(restoredOpening.expenseId, entryId);
    expect(restoredOpening.orderKey, opening.orderKey);
    expect(restoredOpening.occurredOn, '2026-12-21');

    final debtEntries = await db.select(db.debtLedgerEntries).get();
    final statuses = buildExpenseDebtStatuses(
      debtEntries: debtEntries,
      debts: await db.select(db.debts).get(),
      people: await db.select(db.people).get(),
    );
    expect(computeDebtBalance(debtEntries), 50000);
    expect(statuses[entryId], isNotNull);
    expect(statuses[entryId]!.total, 50000);
    expect(statuses[entryId]!.paid, 0);
    expect(statuses[entryId]!.direction, DebtKeys.iOwe);
    expect(statuses[entryId]!.personName, 'Budi');
  });

  test('restore linked expense merges into retained debt correctly', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final a = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 50000,
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ]))
        .single;
    await service.saveDrafts([
      draft(type: EntryType.debtCollect, amount: 20000, personName: 'Budi'),
    ]);
    final b = (await service.saveDrafts([
      draft(
        groupId: food.id,
        amount: 30000,
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ]))
        .single;
    final bOpening = (await db.select(db.debtLedgerEntries).get())
        .firstWhere((e) => e.expenseId == b.entryId);
    final debtBefore = (await db.select(db.debts).get()).single;
    expect(
      computeDebtBalance(await db.select(db.debtLedgerEntries).get()),
      60000,
    );

    await service.deleteLedgerEntry(b.entryId!);
    expect(await db.select(db.debts).get(), hasLength(1));
    final afterDelete = await db.select(db.debtLedgerEntries).get();
    expect(afterDelete, hasLength(2));
    expect(computeDebtBalance(afterDelete), 30000);
    var statuses = buildExpenseDebtStatuses(
      debtEntries: afterDelete,
      debts: await db.select(db.debts).get(),
      people: await db.select(db.people).get(),
    );
    expect(statuses[b.entryId], isNull);
    expect(statuses[a.entryId]!.paid, 20000);
    expect(statuses[a.entryId]!.state, ExpenseDebtState.partial);

    await service.restoreLedgerEntry(b.entryId!);
    final debtAfter = (await db.select(db.debts).get()).single;
    expect(debtAfter.id, debtBefore.id);
    final entries = await db.select(db.debtLedgerEntries).get();
    expect(entries, hasLength(3));
    final restored = entries.firstWhere((e) => e.expenseId == b.entryId);
    expect(restored.id, bOpening.id);
    expect(restored.debtId, debtBefore.id);
    expect(restored.orderKey, bOpening.orderKey);
    expect(restored.amount, 30000);
    expect(computeDebtBalance(entries), 60000);
    statuses = buildExpenseDebtStatuses(
      debtEntries: entries,
      debts: await db.select(db.debts).get(),
      people: await db.select(db.people).get(),
    );
    expect(statuses[a.entryId]!.paid, 20000);
    expect(statuses[b.entryId]!.paid, 0);
    expect(statuses[b.entryId]!.total, 30000);
    expect(statuses[b.entryId]!.state, ExpenseDebtState.unpaid);
  });

  test('permanent delete tombstones receipt items only for the purged entry',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipts = await service.saveDrafts([
      draft(groupId: food.id, amount: 20000, note: 'first'),
      draft(groupId: food.id, amount: 30000, note: 'second'),
    ]);
    final firstId = receipts[0].entryId!;
    final secondId = receipts[1].entryId!;
    await service.appendBuddyMessage(
      kind: chatKindReceipt,
      payload: ChatReceiptPayload(items: receipts).encode(),
    );
    await service.deleteLedgerEntry(firstId);

    // Soft delete leaves the receipt payload untouched so the live Deleted
    // pill can come from the ledger row and restore stays automatic.
    var messages = await db.select(db.chatMessages).get();
    var payload = ChatReceiptPayload.decode(messages.single.payload);
    expect(payload.items.first.deletedAt, isNull);
    expect(payload.items.last.deletedAt, isNull);

    final deletedEntry = await (db.select(db.ledgerEntries)
          ..where((t) => t.id.equals(firstId)))
        .getSingle();
    await service.permanentlyDeleteLedgerEntry(firstId);

    expect(
      await (db.select(db.ledgerEntries)
            ..where((t) => t.id.equals(firstId)))
          .getSingleOrNull(),
      isNull,
    );
    expect(
      await (db.select(db.ledgerEntries)
            ..where((t) => t.id.equals(secondId)))
          .getSingleOrNull(),
      isNotNull,
    );
    expect(await db.select(db.trashSnapshots).get(), isEmpty);

    messages = await db.select(db.chatMessages).get();
    payload = ChatReceiptPayload.decode(messages.single.payload);
    expect(
      payload.items.first.deletedAt,
      deletedEntry.deletedAt!.toUtc().toIso8601String(),
    );
    expect(payload.items.last.deletedAt, isNull);

    await expectLater(
      service.permanentlyDeleteLedgerEntry(secondId),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'entryNotDeleted'),
      ),
    );
    await expectLater(
      service.permanentlyDeleteLedgerEntry('missing-entry'),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'entryNotFound'),
      ),
    );
  });

  test('permanent delete removes attachment rows and files', () async {
    final dir = Directory.systemTemp.createTempSync('broke_buddy_trash_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = AttachmentStore(dir);
    final svc = LedgerService(db, clock: () => clock, attachments: store);
    final food = groupByName(await svc.allGroups(), 'Makan');
    await store.writeBytes('attachments/att-1.jpg', [1, 2, 3, 4]);
    const info = AttachmentInfo(
      id: 'att-1',
      fileName: 'receipt.jpg',
      relativePath: 'attachments/att-1.jpg',
      mimeType: 'image/jpeg',
      sizeBytes: 4,
    );
    final receipt = (await svc.saveDrafts([
      draft(groupId: food.id, amount: 12000, attachments: const [info]),
    ]))
        .single;
    final entryId = receipt.entryId!;
    expect(await store.fileFor('attachments/att-1.jpg').exists(), isTrue);
    expect(await db.select(db.entryAttachments).get(), hasLength(1));

    await svc.deleteLedgerEntry(entryId);
    expect(await store.fileFor('attachments/att-1.jpg').exists(), isTrue);
    expect(await db.select(db.entryAttachments).get(), hasLength(1));

    await svc.permanentlyDeleteLedgerEntry(entryId);
    expect(await store.fileFor('attachments/att-1.jpg').exists(), isFalse);
    expect(await db.select(db.entryAttachments).get(), isEmpty);
    expect(await db.select(db.ledgerEntries).get(), isEmpty);
  });

  test('purgeOldTrash removes entries past retention and keeps recent ones',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final oldReceipt = (await service.saveDrafts([
      draft(groupId: food.id, amount: 10000),
    ]))
        .single;
    await service.deleteLedgerEntry(oldReceipt.entryId!);
    final oldDeletedAt = clock;

    clock = clock.add(const Duration(days: 31));
    final recentReceipt = (await service.saveDrafts([
      draft(groupId: food.id, amount: 20000, occurredOn: '2027-01-21'),
    ]))
        .single;
    await service.deleteLedgerEntry(recentReceipt.entryId!);
    expect(await db.select(db.trashSnapshots).get(), hasLength(2));

    final purged = await service.purgeOldTrash();
    expect(purged, 1);
    final remaining = await db.select(db.ledgerEntries).get();
    expect(remaining.map((e) => e.id), [recentReceipt.entryId]);
    expect(remaining.single.deletedAt, clock);
    final snapshots = await db.select(db.trashSnapshots).get();
    expect(snapshots.map((s) => s.entryId), [recentReceipt.entryId]);

    // The old row is gone; the recent one is still within retention.
    expect(
      await (db.select(db.ledgerEntries)
            ..where((t) => t.id.equals(oldReceipt.entryId!)))
          .getSingleOrNull(),
      isNull,
    );
    expect(oldDeletedAt.isBefore(clock), isTrue);
    expect(await service.purgeOldTrash(), 0);
  });

  test('emptyTrash permanently deletes every soft-deleted entry', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipts = await service.saveDrafts([
      draft(groupId: food.id, amount: 11000),
      draft(groupId: food.id, amount: 22000),
      draft(type: EntryType.income, amount: 33000),
    ]);
    await service.deleteLedgerEntry(receipts[0].entryId!);
    await service.deleteLedgerEntry(receipts[2].entryId!);

    expect(await service.emptyTrash(), 2);
    final remaining = await db.select(db.ledgerEntries).get();
    expect(remaining.map((e) => e.id), [receipts[1].entryId]);
    expect(await db.select(db.trashSnapshots).get(), isEmpty);
    expect(await service.emptyTrash(), 0);
  });

  test('restore rejects archived group and rolls back cleanly', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipt = (await service.saveDrafts([
      draft(groupId: food.id, amount: 15000),
    ]))
        .single;
    final entryId = receipt.entryId!;
    await service.deleteLedgerEntry(entryId);
    await service.setGroupArchived(food.id, true);

    await expectLater(
      service.restoreLedgerEntry(entryId),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'groupArchived'),
      ),
    );
    final stillDeleted = await (db.select(db.ledgerEntries)
          ..where((t) => t.id.equals(entryId)))
        .getSingle();
    expect(stillDeleted.deletedAt, isNotNull);
    expect(await db.select(db.trashSnapshots).get(), hasLength(1));

    await service.setGroupArchived(food.id, false);
    await service.restoreLedgerEntry(entryId);
    final restored = await (db.select(db.ledgerEntries)
          ..where((t) => t.id.equals(entryId)))
        .getSingle();
    expect(restored.deletedAt, isNull);
    expect(await db.select(db.trashSnapshots).get(), isEmpty);
  });

  test('restore throws groupNotFound when expense group was removed', () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipt = (await service.saveDrafts([
      draft(groupId: food.id, amount: 16000),
    ]))
        .single;
    final entryId = receipt.entryId!;
    await service.deleteLedgerEntry(entryId);
    await (db.delete(db.expenseGroups)..where((t) => t.id.equals(food.id)))
        .go();

    await expectLater(
      service.restoreLedgerEntry(entryId),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'groupNotFound'),
      ),
    );
    final stillDeleted = await (db.select(db.ledgerEntries)
          ..where((t) => t.id.equals(entryId)))
        .getSingle();
    expect(stillDeleted.deletedAt, isNotNull);
    expect(await db.select(db.trashSnapshots).get(), hasLength(1));
  });

  test('restore throws periodMissing for fixed group with deleted period',
      () async {
    final trip = await service.createGroup(
      name: 'Liburan',
      emoji: '🏝️',
      colorValue: 0xFF123456,
      scheduleType: scheduleFixed,
      startDate: '2026-12-10',
      endDate: '2026-12-17',
    );
    final receipt = (await service.saveDrafts([
      draft(groupId: trip.id, amount: 40000, occurredOn: '2026-12-12'),
    ]))
        .single;
    final entryId = receipt.entryId!;
    final periodId = (await db.select(db.ledgerEntries).get()).single.periodId!;
    await service.deleteLedgerEntry(entryId);
    await service.deletePeriod(periodId);

    await expectLater(
      service.restoreLedgerEntry(entryId),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'periodMissing'),
      ),
    );
    final stillDeleted = (await db.select(db.ledgerEntries).get()).single;
    expect(stillDeleted.deletedAt, isNotNull);
    expect(await db.select(db.trashSnapshots).get(), hasLength(1));
  });

  test('restore recreates a deleted monthly period for a trashed expense',
      () async {
    final food = groupByName(await service.allGroups(), 'Makan');
    final receipt = (await service.saveDrafts([
      draft(groupId: food.id, amount: 18000, occurredOn: '2026-12-21'),
    ]))
        .single;
    final entryId = receipt.entryId!;
    final original = (await db.select(db.ledgerEntries).get()).single;
    final oldPeriod = await service.getPeriod(original.periodId!);
    expect(oldPeriod, isNotNull);
    await service.deleteLedgerEntry(entryId);
    await service.deletePeriod(oldPeriod!.id);
    expect(await service.getPeriod(oldPeriod.id), isNull);

    await service.restoreLedgerEntry(entryId);
    final restored = (await db.select(db.ledgerEntries).get()).single;
    expect(restored.deletedAt, isNull);
    expect(restored.periodId, isNot(oldPeriod.id));
    final newPeriod = await service.getPeriod(restored.periodId!);
    expect(newPeriod, isNotNull);
    expect(newPeriod!.groupId, food.id);
    expect(
      keyInRange(restored.occurredOn, newPeriod.startDate, newPeriod.endDate),
      isTrue,
    );
    expect(await db.select(db.trashSnapshots).get(), isEmpty);
  });
}
