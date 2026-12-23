import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/template_service.dart';
import 'package:broke_buddy/domain/chat_payload.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerService ledger;
  late TemplateService templates;
  late DateTime clock;
  late ExpenseGroup food;
  late ExpenseGroup transport;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    clock = DateTime(2026, 12, 21, 10);
    db = AppDatabase(NativeDatabase.memory());
    ledger = LedgerService(db, clock: () => clock);
    await ledger.ensureSeeded(languageCode: 'id');
    templates = TemplateService(db, ledger);
    final groups = await ledger.allGroups();
    food = groups.firstWhere((g) => g.name == 'Makan');
    transport = groups.firstWhere((g) => g.name == 'Transport');
  });

  tearDown(() async {
    await db.close();
  });

  Matcher throwsLedger(String code, {String? detail}) {
    return throwsA(
      isA<LedgerException>()
          .having((e) => e.code, 'code', code)
          .having((e) => e.detail, 'detail', detail),
    );
  }

  test('entrySourceTemplate constant is template', () {
    expect(entrySourceTemplate, 'template');
    expect(TemplateService.maxPinnedTemplates, 2);
    expect(TemplateService.maxLabelLength, 40);
  });

  test('createTemplate stores pinned expense template with timestamps',
      () async {
    final t = await templates.createTemplate(
      label: '  Makan siang  ',
      type: EntryType.expense,
      amount: 25000,
      groupId: food.id,
      note: '  Nasi padang  ',
      pin: true,
    );
    expect(t.id, isNotEmpty);
    expect(t.label, 'Makan siang');
    expect(t.kind, 'expense');
    expect(t.amount, 25000);
    expect(t.groupId, food.id);
    expect(t.note, 'Nasi padang');
    expect(t.pinnedAt, clock);
    expect(t.lastUsedAt, isNull);
    expect(t.createdAt, clock);
    expect(t.updatedAt, clock);

    final loaded = await templates.getTemplate(t.id);
    expect(loaded, t);
    expect(await templates.getTemplate('missing'), isNull);
    expect((await templates.allTemplates()).single.id, t.id);

    // Unpinned default keeps pinnedAt and lastUsedAt null.
    final unpinned = await templates.createTemplate(
      label: 'Kopi',
      type: EntryType.expense,
      amount: 15000,
      groupId: food.id,
    );
    expect(unpinned.pinnedAt, isNull);
    expect(unpinned.lastUsedAt, isNull);
    expect(unpinned.note, '');
    expect(unpinned.kind, 'expense');
    expect(unpinned.createdAt, clock);
    expect(unpinned.updatedAt, clock);
  });

  test('allTemplates sorts pinned first, then lastUsedAt, then createdAt, id',
      () async {
    // Created at the same instant: deterministic tie-break by id.
    final a = await templates.createTemplate(
      label: 'A',
      type: EntryType.income,
      amount: 1000,
    );
    final b = await templates.createTemplate(
      label: 'B',
      type: EntryType.income,
      amount: 1000,
    );
    final sameTime = await templates.allTemplates();
    expect(sameTime.map((t) => t.id).toList(), [a.id, b.id]..sort());

    // Newer created comes before older while nothing is pinned or used.
    clock = clock.add(const Duration(minutes: 1));
    final c = await templates.createTemplate(
      label: 'C',
      type: EntryType.income,
      amount: 1000,
    );
    final tail = [a.id, b.id]..sort();
    expect(
      (await templates.allTemplates()).map((t) => t.id).toList(),
      [c.id, ...tail],
    );

    // Pin c at 10:02, then pin b at 10:03: newest pin first.
    clock = clock.add(const Duration(minutes: 1));
    await templates.setPinned(c.id, true);
    clock = clock.add(const Duration(minutes: 1));
    await templates.setPinned(b.id, true);
    expect(
      (await templates.allTemplates()).map((t) => t.id).toList(),
      [b.id, c.id, a.id],
    );

    // Use a at 10:05, then unpin c at 10:06: a (used) beats c (never used).
    clock = clock.add(const Duration(minutes: 2));
    await templates.saveFromTemplate(a.id);
    clock = clock.add(const Duration(minutes: 1));
    await templates.setPinned(c.id, false);
    expect(
      (await templates.allTemplates()).map((t) => t.id).toList(),
      [b.id, a.id, c.id],
    );

    // Touch c at 10:08: c becomes the most recently used unpinned template.
    clock = clock.add(const Duration(minutes: 1));
    await templates.touchTemplate(c.id);
    expect(
      (await templates.allTemplates()).map((t) => t.id).toList(),
      [b.id, c.id, a.id],
    );

    // Unpin b at 10:09: no pinned left, lastUsedAt ordering applies.
    clock = clock.add(const Duration(minutes: 1));
    await templates.setPinned(b.id, false);
    expect(
      (await templates.allTemplates()).map((t) => t.id).toList(),
      [c.id, a.id, b.id],
    );
  });

  test('updateTemplate validates and preserves usage/pin metadata', () async {
    final t = await templates.createTemplate(
      label: 'Kopi',
      type: EntryType.expense,
      amount: 15000,
      groupId: food.id,
      note: 'warung',
      pin: true,
    );
    clock = clock.add(const Duration(minutes: 5));
    await templates.touchTemplate(t.id);
    final usedAt = clock;

    clock = clock.add(const Duration(minutes: 5));
    await templates.updateTemplate(
      t.id,
      label: '  Kopi susu  ',
      amount: 22000,
      groupId: transport.id,
      note: '  kafe  ',
    );
    var updated = (await templates.getTemplate(t.id))!;
    expect(updated.label, 'Kopi susu');
    expect(updated.kind, 'expense');
    expect(updated.amount, 22000);
    expect(updated.groupId, transport.id);
    expect(updated.note, 'kafe');
    expect(updated.createdAt, DateTime(2026, 12, 21, 10));
    expect(updated.pinnedAt, DateTime(2026, 12, 21, 10));
    expect(updated.lastUsedAt, usedAt);
    expect(updated.updatedAt, clock);

    // Switching to income clears the group even when one is passed.
    clock = clock.add(const Duration(minutes: 1));
    await templates.updateTemplate(
      t.id,
      type: EntryType.income,
      groupId: food.id,
    );
    updated = (await templates.getTemplate(t.id))!;
    expect(updated.kind, 'income');
    expect(updated.groupId, isNull);
    expect(updated.lastUsedAt, usedAt);
    expect(updated.pinnedAt, DateTime(2026, 12, 21, 10));
    expect(updated.label, 'Kopi susu');
    expect(updated.note, 'kafe');

    // Unpinning clears pinnedAt and preserves lastUsedAt.
    clock = clock.add(const Duration(minutes: 1));
    await templates.updateTemplate(t.id, pin: false);
    updated = (await templates.getTemplate(t.id))!;
    expect(updated.pinnedAt, isNull);
    expect(updated.lastUsedAt, usedAt);
    expect(updated.updatedAt, clock);

    // Income -> expense requires a group; omitted and null both fail.
    await expectLater(
      templates.updateTemplate(t.id, type: EntryType.expense),
      throwsLedger('groupNotFound'),
    );
    await expectLater(
      templates.updateTemplate(t.id, type: EntryType.expense, groupId: null),
      throwsLedger('groupNotFound'),
    );
    expect((await templates.getTemplate(t.id))!.kind, 'income');

    // Income -> expense with a valid group works.
    clock = clock.add(const Duration(minutes: 1));
    await templates.updateTemplate(
      t.id,
      type: EntryType.expense,
      groupId: food.id,
    );
    updated = (await templates.getTemplate(t.id))!;
    expect(updated.kind, 'expense');
    expect(updated.groupId, food.id);
    expect(updated.lastUsedAt, usedAt);

    await expectLater(
      templates.updateTemplate('missing', label: 'X'),
      throwsLedger('templateNotFound'),
    );
  });

  test('createTemplate income forces null group', () async {
    final t = await templates.createTemplate(
      label: 'Gaji',
      type: EntryType.income,
      amount: 5000000,
      groupId: food.id,
      pin: true,
    );
    expect(t.kind, 'income');
    expect(t.groupId, isNull);
    expect(t.pinnedAt, clock);
    expect(t.lastUsedAt, isNull);
  });

  test('createTemplate validates label, type, amount, group and pin limit',
      () async {
    await expectLater(
      templates.createTemplate(
        label: '   ',
        type: EntryType.expense,
        amount: 1000,
        groupId: food.id,
      ),
      throwsLedger('templateLabelRequired'),
    );
    await expectLater(
      templates.createTemplate(
        label: 'x' * 41,
        type: EntryType.expense,
        amount: 1000,
        groupId: food.id,
      ),
      throwsLedger('templateLabelTooLong'),
    );
    // 40 characters is allowed.
    final forty = await templates.createTemplate(
      label: 'y' * 40,
      type: EntryType.income,
      amount: 1000,
    );
    expect(forty.label, 'y' * 40);

    for (final bad in [0, -1, 1000000000000]) {
      await expectLater(
        templates.createTemplate(
          label: 'Bad',
          type: EntryType.income,
          amount: bad,
        ),
        throwsLedger('templateInvalidAmount'),
      );
    }
    // Max amount is allowed.
    final maxed = await templates.createTemplate(
      label: 'Max',
      type: EntryType.income,
      amount: 999999999999,
    );
    expect(maxed.amount, 999999999999);

    for (final badType in [
      EntryType.debtBorrow,
      EntryType.debtRepay,
      EntryType.debtLend,
      EntryType.debtCollect,
    ]) {
      await expectLater(
        templates.createTemplate(
          label: 'Debt',
          type: badType,
          amount: 1000,
        ),
        throwsLedger('invalidTemplate'),
      );
    }

    // Expense group is required and must exist.
    for (final missing in <String?>[null, '', '   ', 'nope']) {
      await expectLater(
        templates.createTemplate(
          label: 'No group',
          type: EntryType.expense,
          amount: 1000,
          groupId: missing,
        ),
        throwsLedger('groupNotFound'),
      );
    }

    // Archived group is rejected; unarchiving lets creation succeed again.
    await ledger.setGroupArchived(food.id, true);
    await expectLater(
      templates.createTemplate(
        label: 'Archived',
        type: EntryType.expense,
        amount: 1000,
        groupId: food.id,
      ),
      throwsLedger('groupArchived'),
    );
    await ledger.setGroupArchived(food.id, false);
    final restored = await templates.createTemplate(
      label: 'Restored',
      type: EntryType.expense,
      amount: 1000,
      groupId: food.id,
    );
    expect(restored.groupId, food.id);

    // Pin limit: at most two pinned.
    final p1 = await templates.createTemplate(
      label: 'P1',
      type: EntryType.income,
      amount: 1000,
      pin: true,
    );
    final p2 = await templates.createTemplate(
      label: 'P2',
      type: EntryType.income,
      amount: 2000,
      pin: true,
    );
    await expectLater(
      templates.createTemplate(
        label: 'P3',
        type: EntryType.income,
        amount: 3000,
        pin: true,
      ),
      throwsLedger('templatePinLimit'),
    );
    // Failed pinned create leaves nothing behind.
    expect(
      (await templates.allTemplates()).where((t) => t.label == 'P3'),
      isEmpty,
    );

    // Unpinning one allows another to be pinned. Advance the clock so the
    // pinnedAt ordering is unambiguous.
    clock = clock.add(const Duration(minutes: 1));
    await templates.setPinned(p1.id, false);
    final p3 = await templates.createTemplate(
      label: 'P3',
      type: EntryType.income,
      amount: 3000,
      pin: true,
    );
    expect(p3.pinnedAt, clock);
    expect(
      (await templates.pinnedTemplates()).map((t) => t.id).toList(),
      [p3.id, p2.id],
    );

    // setPinned enforces the limit and rejects missing templates.
    await expectLater(
      templates.setPinned(p1.id, true),
      throwsLedger('templatePinLimit'),
    );
    await expectLater(
      templates.setPinned('missing', true),
      throwsLedger('templateNotFound'),
    );
    clock = clock.add(const Duration(minutes: 1));
    await templates.setPinned(p2.id, false);
    await templates.setPinned(p1.id, true);
    expect(
      (await templates.pinnedTemplates()).map((t) => t.id).toList(),
      [p1.id, p3.id],
    );

    // setPinned is idempotent for an already-pinned template.
    final pinnedAt = (await templates.getTemplate(p1.id))!.pinnedAt;
    clock = clock.add(const Duration(minutes: 1));
    await templates.setPinned(p1.id, true);
    expect((await templates.getTemplate(p1.id))!.pinnedAt, pinnedAt);
  });

  test('updateTemplate rejects invalid fields and enforces pin limit',
      () async {
    final t = await templates.createTemplate(
      label: 'Kopi',
      type: EntryType.expense,
      amount: 15000,
      groupId: food.id,
    );
    await expectLater(
      templates.updateTemplate(t.id, label: '   '),
      throwsLedger('templateLabelRequired'),
    );
    await expectLater(
      templates.updateTemplate(t.id, label: 'z' * 41),
      throwsLedger('templateLabelTooLong'),
    );
    await expectLater(
      templates.updateTemplate(t.id, amount: 0),
      throwsLedger('templateInvalidAmount'),
    );
    await expectLater(
      templates.updateTemplate(t.id, amount: -10),
      throwsLedger('templateInvalidAmount'),
    );
    await expectLater(
      templates.updateTemplate(t.id, amount: 1000000000000),
      throwsLedger('templateInvalidAmount'),
    );
    await expectLater(
      templates.updateTemplate(t.id, groupId: null),
      throwsLedger('groupNotFound'),
    );
    await expectLater(
      templates.updateTemplate(t.id, groupId: 'nope'),
      throwsLedger('groupNotFound'),
    );
    await expectLater(
      templates.updateTemplate(t.id, type: EntryType.debtBorrow),
      throwsLedger('invalidTemplate'),
    );

    // Archived group is rejected on update, including for the stored group.
    await ledger.setGroupArchived(transport.id, true);
    await expectLater(
      templates.updateTemplate(t.id, groupId: transport.id),
      throwsLedger('groupArchived'),
    );
    await ledger.setGroupArchived(transport.id, false);
    await ledger.setGroupArchived(food.id, true);
    await expectLater(
      templates.updateTemplate(t.id, label: 'Renamed'),
      throwsLedger('groupArchived'),
    );
    await ledger.setGroupArchived(food.id, false);

    // Nothing changed from the failed updates.
    final unchanged = (await templates.getTemplate(t.id))!;
    expect(unchanged.label, 'Kopi');
    expect(unchanged.amount, 15000);
    expect(unchanged.groupId, food.id);
    expect(unchanged.kind, 'expense');
    expect(unchanged.note, '');
    expect(unchanged.pinnedAt, isNull);
    expect(unchanged.lastUsedAt, isNull);
    expect(unchanged.createdAt, DateTime(2026, 12, 21, 10));
    expect(unchanged.updatedAt, DateTime(2026, 12, 21, 10));

    final p1 = await templates.createTemplate(
      label: 'P1',
      type: EntryType.income,
      amount: 1000,
      pin: true,
    );
    final p2 = await templates.createTemplate(
      label: 'P2',
      type: EntryType.income,
      amount: 2000,
      pin: true,
    );
    await expectLater(
      templates.updateTemplate(t.id, label: 'Should fail', pin: true),
      throwsLedger('templatePinLimit'),
    );
    expect((await templates.getTemplate(t.id))!.label, 'Kopi');

    // Updating an already-pinned template with pin: true still works and
    // preserves its original pinnedAt.
    clock = clock.add(const Duration(minutes: 1));
    await templates.updateTemplate(p1.id, label: 'P1b', pin: true);
    final p1b = (await templates.getTemplate(p1.id))!;
    expect(p1b.label, 'P1b');
    expect(p1b.pinnedAt, DateTime(2026, 12, 21, 10));
    expect(p1b.updatedAt, clock);

    // Unpin one, then pin the previously unpinned template via update.
    await templates.setPinned(p2.id, false);
    clock = clock.add(const Duration(minutes: 1));
    await templates.updateTemplate(t.id, label: 'Kopi baru', pin: true);
    final pinned = (await templates.getTemplate(t.id))!;
    expect(pinned.label, 'Kopi baru');
    expect(pinned.pinnedAt, clock);
    expect(pinned.pinnedAt, isNotNull);
    final p2After = (await templates.getTemplate(p2.id))!;
    expect(p2After.pinnedAt, isNull);
  });

  test('saveFromTemplate expense saves entry, chat receipt, marks used',
      () async {
    final t = await templates.createTemplate(
      label: 'Makan siang',
      type: EntryType.expense,
      amount: 25000,
      groupId: food.id,
      note: '',
    );
    clock = clock.add(const Duration(hours: 2, minutes: 30));

    final receipt = await templates.saveFromTemplate(t.id);
    expect(receipt.type, EntryType.expense);
    expect(receipt.amount, 25000);
    expect(receipt.occurredOn, '2026-12-21');
    expect(receipt.note, 'Makan siang'); // falls back to label
    expect(receipt.groupName, 'Makan');
    expect(receipt.source, entrySourceTemplate);
    expect(receipt.entryId, isNotNull);

    final entries = await db.select(db.ledgerEntries).get();
    final entry = entries.single;
    expect(entry.id, receipt.entryId);
    expect(entry.kind, 'expense');
    expect(entry.amount, 25000);
    expect(entry.groupId, food.id);
    expect(entry.periodId, isNotNull);
    expect(entry.occurredOn, '2026-12-21');
    expect(entry.note, 'Makan siang');
    expect(entry.source, 'template');
    expect(entry.sourceChatId, isNull);
    expect(entry.deletedAt, isNull);

    final chats = await db.select(db.chatMessages).get();
    expect(chats.length, 1);
    expect(chats.single.role, chatRoleBuddy);
    expect(chats.single.kind, chatKindReceipt);
    final payload = ChatReceiptPayload.decode(chats.single.payload);
    expect(payload.items.single.entryId, entry.id);
    expect(payload.items.single.amount, 25000);
    expect(payload.items.single.source, 'template');
    expect(payload.items.single.note, 'Makan siang');
    expect(payload.items.single.occurredOn, '2026-12-21');

    final updated = (await templates.getTemplate(t.id))!;
    expect(updated.lastUsedAt, clock);
    expect(updated.updatedAt, clock);
    expect(updated.createdAt, DateTime(2026, 12, 21, 10));
    expect(updated.pinnedAt, isNull);
    expect(updated.note, '');
  });

  test('saveFromTemplate uses note fallback, noteOverride, and occurredOn',
      () async {
    final withNote = await templates.createTemplate(
      label: 'Kopi',
      type: EntryType.expense,
      amount: 18000,
      groupId: food.id,
      note: 'warung',
    );
    final noNote = await templates.createTemplate(
      label: 'Roti',
      type: EntryType.expense,
      amount: 12000,
      groupId: food.id,
    );

    final r1 = await templates.saveFromTemplate(
      withNote.id,
      occurredOn: '2026-12-20',
    );
    expect(r1.note, 'warung');
    expect(r1.occurredOn, '2026-12-20');
    expect(r1.amount, 18000);
    expect(r1.groupName, 'Makan');

    final r2 = await templates.saveFromTemplate(
      withNote.id,
      noteOverride: 'kafe',
    );
    expect(r2.note, 'kafe');
    expect(r2.occurredOn, '2026-12-21');

    final r3 = await templates.saveFromTemplate(withNote.id, noteOverride: '');
    expect(r3.note, '');

    final r4 = await templates.saveFromTemplate(
      noNote.id,
      noteOverride: 'override',
    );
    expect(r4.note, 'override');

    // Without override, an empty template note falls back to the label.
    final r5 = await templates.saveFromTemplate(noNote.id);
    expect(r5.note, 'Roti');

    final entries = await db.select(db.ledgerEntries).get();
    expect(entries.length, 5);
    LedgerEntry entryFor(ReceiptItem receipt) =>
        entries.singleWhere((e) => e.id == receipt.entryId);
    expect(entryFor(r1).occurredOn, '2026-12-20');
    expect(entryFor(r1).note, 'warung');
    expect(entryFor(r2).note, 'kafe');
    expect(entryFor(r3).note, '');
    expect(entryFor(r4).note, 'override');
    expect(entryFor(r5).note, 'Roti');
    expect((await db.select(db.chatMessages).get()).length, 5);

    // Invalid date is rejected before saving anything or touching usage.
    final before = (await templates.getTemplate(noNote.id))!;
    clock = clock.add(const Duration(minutes: 5));
    await expectLater(
      templates.saveFromTemplate(noNote.id, occurredOn: '2026-13-40'),
      throwsLedger('invalidDraft', detail: 'invalidDate'),
    );
    expect((await db.select(db.ledgerEntries).get()).length, 5);
    expect((await db.select(db.chatMessages).get()).length, 5);
    final after = (await templates.getTemplate(noNote.id))!;
    expect(after.lastUsedAt, before.lastUsedAt);
    expect(after.updatedAt, before.updatedAt);
  });

  test('saveFromTemplate income saves income entry without group', () async {
    final t = await templates.createTemplate(
      label: 'Gaji',
      type: EntryType.income,
      amount: 5000000,
      groupId: food.id,
      pin: true,
    );
    clock = clock.add(const Duration(minutes: 15));

    final receipt = await templates.saveFromTemplate(t.id);
    expect(receipt.type, EntryType.income);
    expect(receipt.amount, 5000000);
    expect(receipt.note, 'Gaji');
    expect(receipt.groupName, isNull);
    expect(receipt.source, entrySourceTemplate);
    expect(receipt.occurredOn, '2026-12-21');
    expect(receipt.entryId, isNotNull);

    final entry = (await db.select(db.ledgerEntries).get()).single;
    expect(entry.id, receipt.entryId);
    expect(entry.kind, 'income');
    expect(entry.amount, 5000000);
    expect(entry.groupId, isNull);
    expect(entry.periodId, isNull);
    expect(entry.note, 'Gaji');
    expect(entry.source, 'template');
    expect(entry.occurredOn, '2026-12-21');
    expect(entry.deletedAt, isNull);

    final chat = (await db.select(db.chatMessages).get()).single;
    expect(chat.kind, chatKindReceipt);
    expect(chat.role, chatRoleBuddy);
    final payload = ChatReceiptPayload.decode(chat.payload);
    expect(payload.items.single.entryId, entry.id);
    expect(payload.items.single.source, 'template');
    expect(payload.items.single.type, EntryType.income);
    expect(payload.items.single.groupName, isNull);

    final used = (await templates.getTemplate(t.id))!;
    expect(used.lastUsedAt, clock);
    expect(used.updatedAt, clock);
    expect(used.pinnedAt, DateTime(2026, 12, 21, 10));
  });

  test('saveFromTemplate rejects archived or missing group without side effects',
      () async {
    final exp = await templates.createTemplate(
      label: 'Makan',
      type: EntryType.expense,
      amount: 20000,
      groupId: food.id,
    );
    final inc = await templates.createTemplate(
      label: 'Bonus',
      type: EntryType.income,
      amount: 100000,
    );

    // Archive after creation.
    await ledger.setGroupArchived(food.id, true);
    clock = clock.add(const Duration(minutes: 10));

    await expectLater(
      templates.saveFromTemplate(exp.id),
      throwsLedger('groupArchived'),
    );
    expect(await db.select(db.ledgerEntries).get(), isEmpty);
    expect(await db.select(db.chatMessages).get(), isEmpty);
    var stored = (await templates.getTemplate(exp.id))!;
    expect(stored.lastUsedAt, isNull);
    expect(stored.updatedAt, DateTime(2026, 12, 21, 10));

    // Unarchive, then delete the group row directly to simulate a missing group.
    await ledger.setGroupArchived(food.id, false);
    await (db.delete(db.expenseGroups)..where((g) => g.id.equals(food.id)))
        .go();
    await expectLater(
      templates.saveFromTemplate(exp.id),
      throwsLedger('groupNotFound'),
    );
    expect(await db.select(db.ledgerEntries).get(), isEmpty);
    expect(await db.select(db.chatMessages).get(), isEmpty);
    stored = (await templates.getTemplate(exp.id))!;
    expect(stored.lastUsedAt, isNull);
    expect(stored.updatedAt, DateTime(2026, 12, 21, 10));

    await expectLater(
      templates.saveFromTemplate('missing'),
      throwsLedger('templateNotFound'),
    );

    // Income templates are unaffected by the missing expense group.
    final incomeReceipt = await templates.saveFromTemplate(inc.id);
    expect(incomeReceipt.type, EntryType.income);
    expect(incomeReceipt.groupName, isNull);
    expect((await db.select(db.ledgerEntries).get()).length, 1);
    expect((await db.select(db.chatMessages).get()).length, 1);
    final used = (await templates.getTemplate(inc.id))!;
    expect(used.lastUsedAt, clock);
    expect(used.updatedAt, clock);
  });

  test('saveFromTemplate widget source flows to entry and chat receipt',
      () async {
    final t = await templates.createTemplate(
      label: 'Parkir',
      type: EntryType.expense,
      amount: 5000,
      groupId: transport.id,
      pin: true,
    );
    clock = clock.add(const Duration(minutes: 5));
    final receipt = await templates.saveFromTemplate(
      t.id,
      source: entrySourceWidget,
    );
    expect(entrySourceWidget, 'widget');
    expect(receipt.source, 'widget');
    expect(receipt.type, EntryType.expense);
    expect(receipt.groupName, 'Transport');
    expect(receipt.amount, 5000);

    final entry = (await db.select(db.ledgerEntries).get()).single;
    expect(entry.source, 'widget');
    expect(entry.groupId, transport.id);
    expect(entry.amount, 5000);
    expect(entry.note, 'Parkir');

    final chat = (await db.select(db.chatMessages).get()).single;
    expect(chat.kind, chatKindReceipt);
    final payload = ChatReceiptPayload.decode(chat.payload);
    expect(payload.items.single.source, 'widget');
    expect(payload.items.single.entryId, entry.id);
    expect((await templates.getTemplate(t.id))!.lastUsedAt, clock);
  });

  test('pinnedTemplates and widgetPinnedTemplates order and skip unusable rows',
      () async {
    final foodTpl = await templates.createTemplate(
      label: 'Alpha',
      type: EntryType.expense,
      amount: 10000,
      groupId: food.id,
      pin: true,
    );
    clock = clock.add(const Duration(minutes: 1));
    final incomeTpl = await templates.createTemplate(
      label: 'beta',
      type: EntryType.income,
      amount: 20000,
      pin: true,
    );
    final transportTpl = await templates.createTemplate(
      label: 'Gamma',
      type: EntryType.expense,
      amount: 30000,
      groupId: transport.id,
    );

    expect(
      (await templates.pinnedTemplates()).map((t) => t.id).toList(),
      [incomeTpl.id, foodTpl.id],
    );
    expect(
      (await templates.widgetPinnedTemplates()).map((t) => t.id).toList(),
      [incomeTpl.id, foodTpl.id],
    );

    // Unpin income, then pin transport later -> newest pin first.
    clock = clock.add(const Duration(minutes: 1));
    await templates.setPinned(incomeTpl.id, false);
    await templates.setPinned(transportTpl.id, true);
    expect(
      (await templates.widgetPinnedTemplates()).map((t) => t.id).toList(),
      [transportTpl.id, foodTpl.id],
    );

    // Archive transport group: pinnedTemplates still lists it, widget filters.
    await ledger.setGroupArchived(transport.id, true);
    expect(
      (await templates.pinnedTemplates()).map((t) => t.id).toList(),
      [transportTpl.id, foodTpl.id],
    );
    expect(
      (await templates.widgetPinnedTemplates()).map((t) => t.id).toList(),
      [foodTpl.id],
    );

    // Unusable pinned template cannot be saved either.
    await expectLater(
      templates.saveFromTemplate(transportTpl.id),
      throwsLedger('groupArchived'),
    );
  });

  test('widgetPinnedTemplates breaks pin-time ties by label case-insensitively',
      () async {
    final zeta = await templates.createTemplate(
      label: 'Zeta',
      type: EntryType.income,
      amount: 1000,
      pin: true,
    );
    final alpha = await templates.createTemplate(
      label: 'alpha',
      type: EntryType.income,
      amount: 2000,
      pin: true,
    );
    // Same fixed clock => same pinnedAt; label order puts lowercase alpha first.
    expect(
      (await templates.widgetPinnedTemplates()).map((t) => t.id).toList(),
      [alpha.id, zeta.id],
    );
    // pinnedTemplates orders by createdAt desc then id, not label.
    final pinned = await templates.pinnedTemplates();
    expect(
      pinned.map((t) => t.id).toList(),
      [alpha.id, zeta.id]..sort(),
    );
  });

  test('explicit clock overrides ledger clock', () async {
    final fixed = DateTime(2027, 1, 1, 9);
    final custom = TemplateService(db, ledger, clock: () => fixed);
    final t = await custom.createTemplate(
      label: 'Custom',
      type: EntryType.income,
      amount: 1000,
    );
    expect(t.createdAt, fixed);
    expect(t.updatedAt, fixed);
    // Ledger clock stays on its own clock.
    expect(ledger.now, DateTime(2026, 12, 21, 10));
  });

  test('deleteTemplate removes template and is a no-op when missing', () async {
    final t = await templates.createTemplate(
      label: 'Hapus',
      type: EntryType.income,
      amount: 5000,
    );
    expect(await templates.getTemplate(t.id), isNotNull);
    await templates.deleteTemplate(t.id);
    expect(await templates.getTemplate(t.id), isNull);
    expect(await templates.allTemplates(), isEmpty);
    await templates.deleteTemplate(t.id);
    await templates.deleteTemplate('never-existed');
    expect(await templates.allTemplates(), isEmpty);
  });

  test('touchTemplate updates lastUsedAt/updatedAt and errors when missing',
      () async {
    final t = await templates.createTemplate(
      label: 'Sentuh',
      type: EntryType.income,
      amount: 5000,
    );
    expect(t.lastUsedAt, isNull);
    clock = clock.add(const Duration(hours: 1));
    await templates.touchTemplate(t.id);
    final touched = (await templates.getTemplate(t.id))!;
    expect(touched.lastUsedAt, clock);
    expect(touched.updatedAt, clock);
    expect(touched.createdAt, DateTime(2026, 12, 21, 10));
    await expectLater(
      templates.touchTemplate('missing'),
      throwsLedger('templateNotFound'),
    );
  });
}
