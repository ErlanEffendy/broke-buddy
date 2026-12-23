import 'dart:convert';

import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/debt_plan_service.dart';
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

  test('backup excludes the schedule registry and restore preserves it for '
      'the next reminder resync', () async {
    await db.upsertSetting('reminder_schedule_ids', '["1002","1003"]');
    final exported = await service.exportBackupJson();
    final decoded = jsonDecode(exported) as Map<String, dynamic>;
    final settings = (decoded['settings'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    expect(
      settings.any((s) => s['key'] == 'reminder_schedule_ids'),
      isFalse,
    );

    // A backup containing an old/foreign registry must merge with the
    // device's current registry so old alarms get cancelled on resync.
    settings.add({
      'key': 'reminder_schedule_ids',
      'value': '["200001"]',
    });
    decoded['settings'] = settings;
    await service.restoreBackupJson(jsonEncode(decoded));
    final restored = jsonDecode(
      (await db.getSetting('reminder_schedule_ids'))!,
    ) as List;
    expect(restored.toSet(), {1002, 1003, 200001});

    // A backup without a registry still keeps the device's current one.
    final clean = jsonDecode(exported) as Map<String, dynamic>;
    clean['version'] = 4;
    await service.restoreBackupJson(jsonEncode(clean));
    final kept = jsonDecode(
      (await db.getSetting('reminder_schedule_ids'))!,
    ) as List;
    expect(kept.toSet(), containsAll({1002, 1003, 200001}));
  });

  test('linked-debt trash snapshot restores the debt payment plan', () async {
    final food = (await service.allGroups()).firstWhere((g) => g.name == 'Makan');
    final receipt = await service.saveDrafts([
      EntryDraft(
        id: 'linked-plan',
        type: EntryType.expense,
        amount: 300000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'beli bareng',
        personName: 'Budi',
        debtDirection: DebtKeys.iOwe,
        source: 'form',
      ),
    ]);
    final entryId = receipt.single.entryId!;
    final debt = await db.select(db.debts).getSingle();
    final plans = DebtPlanService(db, service, clock: () => clock);
    await plans.setPlan(
      debtId: debt.id,
      dueOn: '2027-01-10',
      installmentAmount: 100000,
      reminderDaysBefore: 1,
    );

    await service.deleteLedgerEntry(entryId);
    expect(await db.select(db.debts).get(), isEmpty);
    expect(await db.select(db.debtLedgerEntries).get(), isEmpty);

    await service.restoreLedgerEntry(entryId);
    final restoredDebt = await db.select(db.debts).getSingle();
    expect(restoredDebt.dueOn, '2027-01-10');
    expect(restoredDebt.installmentAmount, 100000);
    expect(restoredDebt.reminderDaysBefore, 1);
    expect(await plans.balanceForDebt(restoredDebt.id), 300000);
  });

  test('permanent purge tombstones legacy receipts without entryId',
      () async {
    final food = (await service.allGroups()).firstWhere((g) => g.name == 'Makan');
    final message = await service.appendBuddyMessage(
      kind: chatKindReceipt,
      payload: ChatReceiptPayload(
        items: [
          ReceiptItem(
            type: EntryType.expense,
            amount: 25000,
            occurredOn: '2026-12-21',
            note: 'lunch',
            source: 'chat',
          ),
        ],
      ).encode(),
    );
    final receipts = await service.saveDrafts(
      [
        EntryDraft(
          id: 'legacy-entry',
          type: EntryType.expense,
          amount: 25000,
          occurredOn: '2026-12-21',
          groupId: food.id,
          note: 'lunch',
          source: 'chat',
        ),
      ],
      sourceChatId: message.id,
    );
    final entryId = receipts.single.entryId!;
    await service.deleteLedgerEntry(entryId);
    await service.permanentlyDeleteLedgerEntry(entryId);

    final row = await (db.select(db.chatMessages)
          ..where((t) => t.id.equals(message.id)))
        .getSingle();
    final payload = ChatReceiptPayload.decode(row.payload);
    expect(payload.items.single.entryId, isNull);
    expect(payload.items.single.deletedAt, isNotNull);
    expect(await db.select(db.ledgerEntries).get(), isEmpty);
  });
}
