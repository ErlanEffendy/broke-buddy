import 'dart:convert';

import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/group_icons.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/domain/parser.dart';
import 'package:broke_buddy/ui/group_helpers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerService service;
  late DateTime clock;
  var seq = 0;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    seq = 0;
    clock = DateTime(2026, 12, 21, 10);
    db = AppDatabase(NativeDatabase.memory());
    service = LedgerService(db, clock: () => clock);
    await service.ensureSeeded(languageCode: 'id');
  });

  tearDown(() async {
    await db.close();
  });

  String nextId() => 'alias-draft-${++seq}';

  Future<Person> createBorrow(String name, {int amount = 100000}) async {
    await service.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.debtBorrow,
        amount: amount,
        occurredOn: '2026-12-21',
        personName: name,
        source: 'form',
      ),
    ]);
    return (await service.findPersonByName(name))!;
  }

  test('setPersonAliases normalizes, dedups, skips own name, replaces, clears',
      () async {
    final budi = await createBorrow('Budi Santoso');

    await service.setPersonAliases(budi.id, [
      ' BUD ',
      'budi-s',
      'Budi Santoso',
      'budi-santoso!',
      'bud',
      '',
      '   ',
      'BUD!!',
      'budi s',
      'budi_s',
    ]);

    final rows = await db.select(db.personAliases).get();
    expect(rows.map((r) => r.alias).toList(), ['bud', 'budi s']);
    for (final row in rows) {
      expect(row.id, isNotEmpty);
      expect(row.personId, budi.id);
      expect(row.createdAt, clock);
    }
    final watched = await db.watchPersonAliases().first;
    expect(watched.map((r) => r.alias).toList(), ['bud', 'budi s']);
    expect((await service.findPersonByName('BUD'))?.id, budi.id);
    expect((await service.findPersonByName('budi_s'))?.id, budi.id);

    // Updating replaces the full alias set.
    clock = clock.add(const Duration(minutes: 5));
    await service.setPersonAliases(budi.id, ['BS']);
    final replaced = await db.select(db.personAliases).get();
    expect(replaced.map((r) => r.alias).toList(), ['bs']);
    expect(replaced.single.createdAt, clock);
    expect(await service.findPersonByName('bud'), isNull);
    expect((await service.findPersonByName('bs'))?.id, budi.id);

    // Clearing removes every alias but keeps canonical resolution.
    await service.setPersonAliases(budi.id, []);
    expect(await db.select(db.personAliases).get(), isEmpty);
    expect(await service.findPersonByName('bs'), isNull);
    expect((await service.findPersonByName('Budi Santoso'))?.id, budi.id);
  });

  test('setPersonAliases validates person existence and alias length', () async {
    await expectLater(
      service.setPersonAliases('missing-person', ['x']),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'personNotFound'),
      ),
    );

    final budi = await createBorrow('Budi Santoso');
    await expectLater(
      service.setPersonAliases(budi.id, ['a' * 61]),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'aliasTooLong'),
      ),
    );
    expect(await db.select(db.personAliases).get(), isEmpty);

    // Exactly 60 normalized characters is allowed.
    await service.setPersonAliases(budi.id, ['a' * 60]);
    expect((await db.select(db.personAliases).get()).single.alias, 'a' * 60);
  });

  test('setPersonAliases rejects canonical and alias collisions normalized',
      () async {
    final budi = await createBorrow('Budi Santoso');
    final siti = await createBorrow('Siti Aminah', amount: 50000);
    await service.setPersonAliases(siti.id, ['Sit']);
    await service.setPersonAliases(budi.id, ['bud']);

    // Collides with Siti's canonical normalized name.
    await expectLater(
      service.setPersonAliases(budi.id, ['Andi', '  SITI   AMINAH! ']),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'aliasConflict')
            .having((e) => e.detail, 'detail', 'siti aminah'),
      ),
    );
    // Collides with Siti's existing alias, reported as the normalized term.
    await expectLater(
      service.setPersonAliases(budi.id, ['baru', '  SIT!! ']),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'aliasConflict')
            .having((e) => e.detail, 'detail', 'sit'),
      ),
    );

    // Rejected writes leave the previous aliases untouched.
    final rows = await db.select(db.personAliases).get();
    expect(
      rows.where((r) => r.personId == budi.id).map((r) => r.alias).toList(),
      ['bud'],
    );
    expect(
      rows.where((r) => r.personId == siti.id).map((r) => r.alias).toList(),
      ['sit'],
    );
  });

  test('aliases resolve debts, repay/borrow, linked expenses, lend and collect',
      () async {
    final budi = await createBorrow('Budi Santoso');
    await service.setPersonAliases(budi.id, ['bud', 'budi s']);
    expect((await service.findPersonByName('BUD'))?.id, budi.id);
    expect((await service.findPersonByName('  Budi   S. '))?.id, budi.id);
    expect((await service.findPersonByName('budi santoso'))?.id, budi.id);

    // Repay using an alias settles the same debt and receipt uses canonical.
    final repay = (await service.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.debtRepay,
        amount: 40000,
        occurredOn: '2026-12-21',
        personName: 'bud',
        source: 'form',
      ),
    ]))
        .single;
    expect(repay.personName, 'Budi Santoso');
    expect(repay.balanceAfter, 60000);
    var debts = await db.select(db.debts).get();
    expect(debts, hasLength(1));
    var entries = await db.select(db.debtLedgerEntries).get();
    expect(entries, hasLength(2));
    final repayRow = entries.firstWhere((e) => e.kind == DebtKeys.repay);
    expect(repayRow.debtId, debts.single.id);
    expect(repayRow.amount, 40000);

    // Parser returns raw person text; saving it resolves through aliases.
    final parsed = parseChatLine(
      'pinjam bud 50000',
      today: clock,
      groups: const [],
    );
    expect(parsed, isA<ParsedLine>());
    final parsedDraft = (parsed as ParsedLine).draft;
    expect(parsedDraft.type, EntryType.debtBorrow);
    expect(parsedDraft.personName, 'bud');
    final borrow = (await service.saveDrafts([parsedDraft])).single;
    expect(borrow.personName, 'Budi Santoso');
    expect(borrow.balanceAfter, 110000);
    expect(await db.select(db.people).get(), hasLength(1));
    expect(await db.select(db.debts).get(), hasLength(1));

    // Linked expense using an alias joins the same person and direction.
    final food = (await service.allGroups()).firstWhere((g) => g.name == 'Makan');
    final linked = (await service.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.expense,
        amount: 25000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'nasi',
        personName: 'Budi S',
        debtDirection: DebtKeys.owedToMe,
        source: 'chat',
      ),
    ]))
        .single;
    expect(linked.personName, 'Budi Santoso');
    expect(linked.debtDirection, DebtKeys.owedToMe);
    debts = await db.select(db.debts).get();
    expect(debts, hasLength(2));
    expect(debts.every((d) => d.personId == budi.id), isTrue);
    expect(await db.select(db.people).get(), hasLength(1));
    entries = await db.select(db.debtLedgerEntries).get();
    final linkedOpening =
        entries.firstWhere((e) => e.expenseId == linked.entryId);
    expect(linkedOpening.kind, DebtKeys.lend);
    expect(linkedOpening.amount, 25000);

    // Updating the linked expense with an alias resolves to the same person.
    await service.updateLedgerEntry(
      linked.entryId!,
      EntryDraft(
        id: linked.entryId!,
        type: EntryType.expense,
        amount: 25000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'nasi goreng',
        personName: 'BUD',
        debtDirection: DebtKeys.owedToMe,
        source: 'form',
      ),
    );
    entries = await db.select(db.debtLedgerEntries).get();
    expect(
      entries.where((e) => e.expenseId == linked.entryId).single.note,
      'nasi goreng',
    );
    expect(await db.select(db.people).get(), hasLength(1));
    expect(await db.select(db.debts).get(), hasLength(2));

    // Lend and collect also resolve aliases on the existing debt.
    final lend = (await service.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.debtLend,
        amount: 15000,
        occurredOn: '2026-12-21',
        personName: 'budi s',
        source: 'form',
      ),
    ]))
        .single;
    expect(lend.personName, 'Budi Santoso');
    expect(lend.balanceAfter, 40000);
    final collect = (await service.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.debtCollect,
        amount: 10000,
        occurredOn: '2026-12-21',
        personName: 'BUD',
        source: 'form',
      ),
    ]))
        .single;
    expect(collect.personName, 'Budi Santoso');
    expect(collect.balanceAfter, 30000);
    expect(await db.select(db.people).get(), hasLength(1));
    expect(await db.select(db.debts).get(), hasLength(2));
  });

  test('locked linked expense accepts alias input and still blocks changes',
      () async {
    final budi = await createBorrow('Budi Santoso');
    await service.setPersonAliases(budi.id, ['bud']);
    final food = (await service.allGroups()).firstWhere((g) => g.name == 'Makan');
    final linked = (await service.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.expense,
        amount: 25000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'nasi',
        personName: 'BUD',
        debtDirection: DebtKeys.owedToMe,
        source: 'form',
      ),
    ]))
        .single;
    // Partially pay the linked opening so edits become locked.
    await service.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.debtCollect,
        amount: 5000,
        occurredOn: '2026-12-21',
        personName: 'bud',
        source: 'form',
      ),
    ]);

    // Same amount/date/direction/person through an alias is still allowed.
    await service.updateLedgerEntry(
      linked.entryId!,
      EntryDraft(
        id: linked.entryId!,
        type: EntryType.expense,
        amount: 25000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'nasi uduk',
        personName: 'BUD',
        debtDirection: DebtKeys.owedToMe,
        source: 'form',
      ),
    );
    var entries = await db.select(db.debtLedgerEntries).get();
    expect(
      entries.where((e) => e.expenseId == linked.entryId).single.note,
      'nasi uduk',
    );

    // Changing the amount is still rejected while the opening is paid.
    await expectLater(
      service.updateLedgerEntry(
        linked.entryId!,
        EntryDraft(
          id: linked.entryId!,
          type: EntryType.expense,
          amount: 30000,
          occurredOn: '2026-12-21',
          groupId: food.id,
          note: 'nasi uduk',
          personName: 'BUD',
          debtDirection: DebtKeys.owedToMe,
          source: 'form',
        ),
      ),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'linkedDebtPaid'),
      ),
    );
    entries = await db.select(db.debtLedgerEntries).get();
    expect(
      entries.where((e) => e.expenseId == linked.entryId).single.amount,
      25000,
    );
    expect(await db.select(db.people).get(), hasLength(1));
    expect(await db.select(db.debts).get(), hasLength(2));
  });

  test('removing an alias stops resolution and new input creates a new person',
      () async {
    final budi = await createBorrow('Budi Santoso');
    await service.setPersonAliases(budi.id, ['bud']);
    expect((await service.findPersonByName('bud'))?.id, budi.id);

    await service.setPersonAliases(budi.id, []);
    expect(await service.findPersonByName('bud'), isNull);

    await service.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.debtBorrow,
        amount: 20000,
        occurredOn: '2026-12-21',
        personName: 'bud',
        source: 'form',
      ),
    ]);
    final newPerson = await service.findPersonByName('bud');
    expect(newPerson, isNotNull);
    expect(newPerson!.id, isNot(budi.id));
    expect(newPerson.name, 'bud');
    expect((await service.findPersonByName('Budi Santoso'))?.id, budi.id);
    final people = await db.select(db.people).get();
    expect(people, hasLength(2));
    expect(await db.select(db.debts).get(), hasLength(2));
    // New people never get automatic aliases.
    expect(await db.select(db.personAliases).get(), isEmpty);
  });

  test('setGroupAliases updates parser terms and preserves group fields',
      () async {
    final food = (await service.allGroups()).firstWhere((g) => g.name == 'Makan');
    final original = (await service.getGroup(food.id))!;

    Future<List<ParserGroup>> parserGroups({bool includeArchived = false}) async {
      return parserGroupsFrom(
        await service.allGroups(),
        await db.select(db.groupAliases).get(),
        includeArchived: includeArchived,
      );
    }

    var parsed = parseChatLine(
      '25rb nasi goreng',
      today: clock,
      groups: await parserGroups(),
    ) as ParsedLine;
    expect(parsed.draft.groupId, isNull);
    expect(parsed.draft.note, 'nasi goreng');

    clock = clock.add(const Duration(minutes: 5));
    await service.setGroupAliases(food.id, ['Makan', 'MKN', 'nasi', 'nasi']);
    final updated = (await service.getGroup(food.id))!;
    expect(updated.name, original.name);
    expect(updated.emoji, original.emoji);
    expect(updated.colorValue, original.colorValue);
    expect(updated.iconKey, original.iconKey);
    expect(updated.scheduleType, original.scheduleType);
    expect(updated.cycleStartDate, original.cycleStartDate);
    expect(updated.sortOrder, original.sortOrder);
    expect(updated.archivedAt, original.archivedAt);
    expect(updated.createdAt, original.createdAt);
    expect(updated.updatedAt, clock);

    var aliases = await db.select(db.groupAliases).get();
    expect(
      aliases.where((a) => a.groupId == food.id).map((a) => a.alias).toSet(),
      {'makan', 'mkn', 'nasi'},
    );
    for (final alias in aliases.where((a) => a.groupId == food.id)) {
      expect(alias.createdAt, clock);
    }

    parsed = parseChatLine(
      '25rb nasi goreng',
      today: clock,
      groups: await parserGroups(),
    ) as ParsedLine;
    expect(parsed.draft.groupId, food.id);
    expect(parsed.draft.note, 'goreng');

    await service.setGroupAliases(food.id, []);
    aliases = await db.select(db.groupAliases).get();
    expect(
      aliases.where((a) => a.groupId == food.id).map((a) => a.alias).toList(),
      ['makan'],
    );
    parsed = parseChatLine(
      '25rb nasi goreng',
      today: clock,
      groups: await parserGroups(),
    ) as ParsedLine;
    expect(parsed.draft.groupId, isNull);
    expect(parsed.draft.note, 'nasi goreng');
    parsed = parseChatLine(
      '25rb makan nasi',
      today: clock,
      groups: await parserGroups(),
    ) as ParsedLine;
    expect(parsed.draft.groupId, food.id);
    expect(parsed.draft.note, 'nasi');

    // Archived state and appearance fields survive alias edits too.
    final kopi = await service.createGroup(
      name: 'Kopi',
      emoji: '☕',
      colorValue: 0xFF123456,
      iconKey: starterIconFood,
      scheduleType: scheduleMonthly,
      cycleStartDate: '2026-12-01',
      aliases: const ['ngopi'],
    );
    await service.setGroupArchived(kopi.id, true);
    final archived = (await service.getGroup(kopi.id))!;
    clock = clock.add(const Duration(minutes: 5));
    await service.setGroupAliases(kopi.id, ['kopi susu']);
    final kopiAfter = (await service.getGroup(kopi.id))!;
    expect(kopiAfter.name, 'Kopi');
    expect(kopiAfter.emoji, '☕');
    expect(kopiAfter.colorValue, 0xFF123456);
    expect(kopiAfter.iconKey, starterIconFood);
    expect(kopiAfter.scheduleType, scheduleMonthly);
    expect(kopiAfter.cycleStartDate, '2026-12-01');
    expect(kopiAfter.sortOrder, kopi.sortOrder);
    expect(kopiAfter.archivedAt, archived.archivedAt);
    expect(kopiAfter.archivedAt, isNotNull);
    expect(kopiAfter.updatedAt, clock);
    // Archived groups are omitted unless explicitly included.
    parsed = parseChatLine(
      '25rb kopi susu enak',
      today: clock,
      groups: await parserGroups(),
    ) as ParsedLine;
    expect(parsed.draft.groupId, isNull);
    parsed = parseChatLine(
      '25rb kopi susu enak',
      today: clock,
      groups: await parserGroups(includeArchived: true),
    ) as ParsedLine;
    expect(parsed.draft.groupId, kopi.id);
    expect(parsed.draft.note, 'enak');
  });

  test('setGroupAliases rejects conflicts and missing groups', () async {
    final food = (await service.allGroups()).firstWhere((g) => g.name == 'Makan');
    final kopi = await service.createGroup(
      name: 'Kopi',
      emoji: '',
      colorValue: 0xFF123456,
      scheduleType: scheduleMonthly,
      cycleStartDate: '2026-12-01',
      aliases: const ['ngopi'],
    );
    final before = (await db.select(db.groupAliases).get())
        .where((a) => a.groupId == food.id)
        .map((a) => a.alias)
        .toSet();

    await expectLater(
      service.setGroupAliases(food.id, ['kopi']),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'aliasConflict')
            .having((e) => e.detail, 'detail', 'kopi'),
      ),
    );
    await expectLater(
      service.setGroupAliases(food.id, ['NGOPI!']),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', 'aliasConflict')
            .having((e) => e.detail, 'detail', 'ngopi'),
      ),
    );
    await expectLater(
      service.setGroupAliases('missing-group', ['x']),
      throwsA(
        isA<LedgerException>().having((e) => e.code, 'code', 'groupNotFound'),
      ),
    );

    final after = (await db.select(db.groupAliases).get())
        .where((a) => a.groupId == food.id)
        .map((a) => a.alias)
        .toSet();
    expect(after, before);
    final kopiAliases = (await db.select(db.groupAliases).get())
        .where((a) => a.groupId == kopi.id)
        .map((a) => a.alias)
        .toSet();
    expect(kopiAliases, {'kopi', 'ngopi'});
  });

  test('v6 backup round-trips person aliases and legacy v5 restores empty',
      () async {
    final budi = await createBorrow('Budi Santoso');
    await service.setPersonAliases(budi.id, ['bud', 'budi s']);
    final json = await service.exportBackupJson();
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    expect(decoded['version'], 6);
    expect(decoded['personAliases'], hasLength(2));

    final restoredDb = AppDatabase(NativeDatabase.memory());
    addTearDown(restoredDb.close);
    final restored = LedgerService(restoredDb, clock: () => clock);
    await restored.restoreBackupJson(json);
    expect((await restored.findPersonByName('BUD'))?.name, 'Budi Santoso');
    final repay = (await restored.saveDrafts([
      EntryDraft(
        id: nextId(),
        type: EntryType.debtRepay,
        amount: 25000,
        occurredOn: '2026-12-21',
        personName: 'bud',
        source: 'form',
      ),
    ]))
        .single;
    expect(repay.personName, 'Budi Santoso');
    expect(repay.balanceAfter, 75000);
    expect(await restoredDb.select(restoredDb.people).get(), hasLength(1));

    // Legacy v5 backups lack personAliases and restore with none.
    final legacyDecoded =
        jsonDecode(json) as Map<String, dynamic>;
    legacyDecoded['version'] = 5;
    legacyDecoded.remove('personAliases');
    final legacyDb = AppDatabase(NativeDatabase.memory());
    addTearDown(legacyDb.close);
    final legacy = LedgerService(legacyDb, clock: () => clock);
    await legacy.restoreBackupJson(jsonEncode(legacyDecoded));
    expect(await legacyDb.select(legacyDb.personAliases).get(), isEmpty);
    expect(await legacy.findPersonByName('bud'), isNull);
    expect((await legacy.findPersonByName('Budi Santoso'))?.name,
        'Budi Santoso');
  });
}
