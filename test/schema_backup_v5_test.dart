import 'dart:convert';
import 'dart:io';

import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// sqlite3 is a transitive dependency of drift and is used only to build a raw
// v4 database fixture for the migration test.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart';

void main() {
  late AppDatabase db;
  late LedgerService service;
  late DateTime clock;

  final t1 = DateTime(2026, 12, 1, 9);
  final t2 = DateTime(2026, 12, 2, 10, 30);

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

  Future<String> seedFrequentUseData() async {
    final food = (await service.allGroups()).firstWhere((g) => g.name == 'Makan');

    await db.into(db.entryTemplates).insert(
          EntryTemplatesCompanion.insert(
            id: 'tpl-1',
            label: 'Kopi',
            kind: 'expense',
            amount: 18000,
            groupId: Value(food.id),
            note: const Value('kopi susu'),
            pinnedAt: Value(t1),
            lastUsedAt: Value(t2),
            createdAt: t1,
            updatedAt: t2,
          ),
        );

    await db.into(db.recurringRules).insert(
          RecurringRulesCompanion.insert(
            id: 'rule-1',
            kind: 'expense',
            amount: 25000,
            groupId: Value(food.id),
            note: const Value('internet'),
            frequency: 'monthly',
            startOn: '2026-12-05',
            endOn: const Value('2027-12-05'),
            nextDueOn: '2027-01-05',
            mode: 'review',
            reminderDaysBefore: const Value(2),
            pausedAt: Value(t2),
            createdAt: t1,
            updatedAt: t2,
          ),
        );

    await db.into(db.recurringOccurrences).insert(
          RecurringOccurrencesCompanion.insert(
            id: 'occ-1',
            ruleId: 'rule-1',
            dueOn: '2027-01-05',
            status: 'pendingReview',
            snapshot: const Value('{"amount":25000}'),
            entryId: const Value('entry-linked'),
            chatMessageId: const Value('chat-linked'),
            createdAt: t1,
            updatedAt: t2,
          ),
        );

    await db.into(db.savingsGoals).insert(
          SavingsGoalsCompanion.insert(
            id: 'goal-1',
            name: 'Liburan',
            targetAmount: 5000000,
            targetDate: const Value('2027-06-30'),
            iconKey: const Value('travel'),
            colorValue: const Value(0xFF123456),
            note: const Value('ke bali'),
            sortOrder: const Value(2),
            createdAt: t1,
            updatedAt: t2,
          ),
        );

    await db.into(db.savingsContributions).insert(
          SavingsContributionsCompanion.insert(
            id: 'contrib-1',
            goalId: 'goal-1',
            kind: 'deposit',
            amount: 250000,
            occurredOn: '2026-12-10',
            note: const Value('gaji'),
            createdAt: t1,
            updatedAt: t2,
          ),
        );

    await db.into(db.trashSnapshots).insert(
          TrashSnapshotsCompanion.insert(
            entryId: 'entry-trash-1',
            linkedDebtJson: const Value('{"debtId":"d1","amount":50000}'),
            createdAt: t1,
          ),
        );

    await service.saveDrafts([
      const EntryDraft(
        id: 'debt-draft',
        type: EntryType.debtBorrow,
        amount: 300000,
        occurredOn: '2026-12-21',
        note: 'pinjam',
        personName: 'Anton',
      ),
    ]);
    final debt = (await db.select(db.debts).get()).single;
    await (db.update(db.debts)..where((t) => t.id.equals(debt.id))).write(
      const DebtsCompanion(
        dueOn: Value('2027-01-15'),
        installmentAmount: Value(50000),
        reminderDaysBefore: Value(3),
      ),
    );
    final person = await db.select(db.people).getSingle();
    await service.setPersonAliases(person.id, ['Anto', 'anton g']);
    return food.id;
  }

  test('export v6 includes new arrays, person aliases, and debt plan fields',
      () async {
    await seedFrequentUseData();
    final json = await service.exportBackupJson();
    final decoded = jsonDecode(json) as Map<String, dynamic>;

    expect(decoded['app'], 'broke_buddy');
    expect(decoded['version'], 6);
    for (final key in const [
      'groups',
      'aliases',
      'periods',
      'ledgerEntries',
      'entryAttachments',
      'people',
      'personAliases',
      'debts',
      'debtEntries',
      'chatMessages',
      'settings',
    ]) {
      expect(decoded[key], isA<List>(), reason: key);
    }
    for (final key in const [
      'templates',
      'recurringRules',
      'recurringOccurrences',
      'savingsGoals',
      'savingsContributions',
      'trashSnapshots',
    ]) {
      expect(decoded[key], isA<List>(), reason: key);
      expect((decoded[key] as List).length, 1, reason: key);
    }

    final debt = (decoded['debts'] as List).single as Map<String, dynamic>;
    expect(debt['dueOn'], '2027-01-15');
    expect(debt['installmentAmount'], 50000);
    expect(debt['reminderDaysBefore'], 3);

    final template =
        (decoded['templates'] as List).single as Map<String, dynamic>;
    expect(template['pinnedAt'], '2026-12-01T09:00:00.000');
    expect(template['lastUsedAt'], '2026-12-02T10:30:00.000');
    expect(template['groupId'], isNotNull);

    final goal = (decoded['savingsGoals'] as List).single
        as Map<String, dynamic>;
    expect(goal.containsKey('archivedAt'), isTrue);
    expect(goal['archivedAt'], isNull);

    final personAliases = decoded['personAliases'] as List;
    expect(personAliases, hasLength(2));
    expect(
      personAliases.map((a) => (a as Map<String, dynamic>)['alias']).toSet(),
      {'anto', 'anton g'},
    );
    for (final alias in personAliases) {
      final map = alias as Map<String, dynamic>;
      expect(map['id'], isA<String>());
      expect(map['personId'], isNotEmpty);
      expect(map['createdAt'], '2026-12-21T10:00:00.000');
    }
  });

  test('v6 backup round-trips every new table, aliases, and debt plan fields',
      () async {
    final foodId = await seedFrequentUseData();
    final json = await service.exportBackupJson();

    final otherDb = AppDatabase(NativeDatabase.memory());
    addTearDown(otherDb.close);
    final other = LedgerService(otherDb, clock: () => clock);
    await other.restoreBackupJson(json);

    final groups = await other.allGroups();
    expect(groups.length, 5);
    expect(groups.any((g) => g.id == foodId && g.name == 'Makan'), isTrue);

    final template = await otherDb.select(otherDb.entryTemplates).getSingle();
    expect(template.id, 'tpl-1');
    expect(template.label, 'Kopi');
    expect(template.kind, 'expense');
    expect(template.amount, 18000);
    expect(template.groupId, foodId);
    expect(template.note, 'kopi susu');
    expect(template.pinnedAt, t1);
    expect(template.lastUsedAt, t2);
    expect(template.createdAt, t1);
    expect(template.updatedAt, t2);

    final rule = await otherDb.select(otherDb.recurringRules).getSingle();
    expect(rule.id, 'rule-1');
    expect(rule.kind, 'expense');
    expect(rule.amount, 25000);
    expect(rule.groupId, foodId);
    expect(rule.note, 'internet');
    expect(rule.frequency, 'monthly');
    expect(rule.startOn, '2026-12-05');
    expect(rule.endOn, '2027-12-05');
    expect(rule.nextDueOn, '2027-01-05');
    expect(rule.mode, 'review');
    expect(rule.reminderDaysBefore, 2);
    expect(rule.pausedAt, t2);
    expect(rule.createdAt, t1);
    expect(rule.updatedAt, t2);

    final occurrence =
        await otherDb.select(otherDb.recurringOccurrences).getSingle();
    expect(occurrence.id, 'occ-1');
    expect(occurrence.ruleId, 'rule-1');
    expect(occurrence.dueOn, '2027-01-05');
    expect(occurrence.status, 'pendingReview');
    expect(occurrence.snapshot, '{"amount":25000}');
    expect(occurrence.entryId, 'entry-linked');
    expect(occurrence.chatMessageId, 'chat-linked');
    expect(occurrence.createdAt, t1);
    expect(occurrence.updatedAt, t2);

    final goal = await otherDb.select(otherDb.savingsGoals).getSingle();
    expect(goal.id, 'goal-1');
    expect(goal.name, 'Liburan');
    expect(goal.targetAmount, 5000000);
    expect(goal.targetDate, '2027-06-30');
    expect(goal.iconKey, 'travel');
    expect(goal.colorValue, 0xFF123456);
    expect(goal.note, 'ke bali');
    expect(goal.sortOrder, 2);
    expect(goal.archivedAt, isNull);
    expect(goal.createdAt, t1);
    expect(goal.updatedAt, t2);

    final contribution =
        await otherDb.select(otherDb.savingsContributions).getSingle();
    expect(contribution.id, 'contrib-1');
    expect(contribution.goalId, 'goal-1');
    expect(contribution.kind, 'deposit');
    expect(contribution.amount, 250000);
    expect(contribution.occurredOn, '2026-12-10');
    expect(contribution.note, 'gaji');
    expect(contribution.createdAt, t1);
    expect(contribution.updatedAt, t2);

    final trash = await otherDb.select(otherDb.trashSnapshots).getSingle();
    expect(trash.entryId, 'entry-trash-1');
    expect(trash.linkedDebtJson, '{"debtId":"d1","amount":50000}');
    expect(trash.createdAt, t1);

    final debt = await otherDb.select(otherDb.debts).getSingle();
    expect(debt.dueOn, '2027-01-15');
    expect(debt.installmentAmount, 50000);
    expect(debt.reminderDaysBefore, 3);
    final restoredPeople = await otherDb.select(otherDb.people).get();
    expect(restoredPeople, hasLength(1));
    final personAliases = await otherDb.select(otherDb.personAliases).get();
    expect(personAliases, hasLength(2));
    expect(
      personAliases.map((a) => a.alias).toSet(),
      {'anto', 'anton g'},
    );
    final anto = personAliases.firstWhere((a) => a.alias == 'anto');
    expect(anto.personId, restoredPeople.single.id);
    expect(anto.createdAt, clock);
    expect(
      (await other.findPersonByName('ANTO'))?.id,
      restoredPeople.single.id,
    );
    expect(await otherDb.getSetting('seeded'), 'true');
  });

  test('legacy v4 backup without new arrays restores with empty defaults',
      () async {
    await service.saveDrafts([
      const EntryDraft(
        id: 'legacy-debt-draft',
        type: EntryType.debtBorrow,
        amount: 120000,
        occurredOn: '2026-12-21',
        note: 'lunch',
        personName: 'Budi',
      ),
    ]);
    final decoded =
        jsonDecode(await service.exportBackupJson()) as Map<String, dynamic>;
    decoded['version'] = 4;
    for (final key in const [
      'templates',
      'recurringRules',
      'recurringOccurrences',
      'savingsGoals',
      'savingsContributions',
      'trashSnapshots',
      'personAliases',
    ]) {
      decoded.remove(key);
    }
    for (final item in decoded['debts'] as List) {
      final debt = item as Map<String, dynamic>;
      debt.remove('dueOn');
      debt.remove('installmentAmount');
      debt.remove('reminderDaysBefore');
    }

    final otherDb = AppDatabase(NativeDatabase.memory());
    addTearDown(otherDb.close);
    final other = LedgerService(otherDb, clock: () => clock);
    await other.restoreBackupJson(jsonEncode(decoded));

    expect((await other.allGroups()).length, 5);
    final debt = await otherDb.select(otherDb.debts).getSingle();
    expect(debt.dueOn, isNull);
    expect(debt.installmentAmount, isNull);
    expect(debt.reminderDaysBefore, isNull);
    expect(await otherDb.select(otherDb.entryTemplates).get(), isEmpty);
    expect(await otherDb.select(otherDb.recurringRules).get(), isEmpty);
    expect(await otherDb.select(otherDb.recurringOccurrences).get(), isEmpty);
    expect(await otherDb.select(otherDb.savingsGoals).get(), isEmpty);
    expect(await otherDb.select(otherDb.savingsContributions).get(), isEmpty);
    expect(await otherDb.select(otherDb.trashSnapshots).get(), isEmpty);
    expect(await otherDb.select(otherDb.personAliases).get(), isEmpty);
    expect(await otherDb.getSetting('seeded'), 'true');
  });

  test('legacy v5 backup without personAliases restores empty defaults',
      () async {
    await seedFrequentUseData();
    final decoded =
        jsonDecode(await service.exportBackupJson()) as Map<String, dynamic>;
    expect(decoded['version'], 6);
    decoded['version'] = 5;
    decoded.remove('personAliases');

    final otherDb = AppDatabase(NativeDatabase.memory());
    addTearDown(otherDb.close);
    final other = LedgerService(otherDb, clock: () => clock);
    await other.restoreBackupJson(jsonEncode(decoded));

    expect((await other.allGroups()).length, 5);
    expect(await otherDb.select(otherDb.people).get(), hasLength(1));
    expect(await otherDb.select(otherDb.personAliases).get(), isEmpty);
    expect(await otherDb.select(otherDb.entryTemplates).get(), hasLength(1));
    expect(await other.findPersonByName('anto'), isNull);
  });

  test('legacy v2 minimal backup still restores', () async {
    final minimalV2 = jsonEncode({
      'app': 'broke_buddy',
      'version': 2,
      'groups': [
        {
          'id': 'legacy-g1',
          'name': 'Legacy Food',
          'scheduleType': 'monthly',
          'cycleStartDate': '2026-12-01',
        },
      ],
      'ledgerEntries': [
        {
          'id': 'legacy-e1',
          'kind': 'expense',
          'amount': 12000,
          'groupId': 'legacy-g1',
          'occurredOn': '2026-12-21',
        },
      ],
      'people': [
        {'id': 'legacy-p1', 'name': 'Budi', 'normalizedName': 'budi'},
      ],
      'debts': [
        {
          'id': 'legacy-d1',
          'personId': 'legacy-p1',
          'direction': 'i_owe',
          'openedOn': '2026-12-01',
        },
      ],
      'debtEntries': [
        {
          'id': 'legacy-de1',
          'kind': 'borrow',
          'debtId': 'legacy-d1',
          'amount': 50000,
          'occurredOn': '2026-12-01',
        },
      ],
    });

    final otherDb = AppDatabase(NativeDatabase.memory());
    addTearDown(otherDb.close);
    final other = LedgerService(otherDb, clock: () => clock);
    await other.restoreBackupJson(minimalV2);

    final groups = await other.allGroups();
    expect(groups.length, 1);
    expect(groups.single.id, 'legacy-g1');
    expect(groups.single.name, 'Legacy Food');
    expect(await otherDb.select(otherDb.ledgerEntries).get(), hasLength(1));
    final debt = await otherDb.select(otherDb.debts).getSingle();
    expect(debt.id, 'legacy-d1');
    expect(debt.dueOn, isNull);
    expect(debt.installmentAmount, isNull);
    expect(debt.reminderDaysBefore, isNull);
    expect(
      await otherDb.select(otherDb.debtLedgerEntries).get(),
      hasLength(1),
    );
    final periods = await otherDb.select(otherDb.groupPeriods).get();
    expect(periods.length, 1);
    expect(periods.single.groupId, 'legacy-g1');
    expect(await otherDb.select(otherDb.entryTemplates).get(), isEmpty);
    expect(await otherDb.select(otherDb.recurringRules).get(), isEmpty);
    expect(await otherDb.select(otherDb.recurringOccurrences).get(), isEmpty);
    expect(await otherDb.select(otherDb.savingsGoals).get(), isEmpty);
    expect(await otherDb.select(otherDb.savingsContributions).get(), isEmpty);
    expect(await otherDb.select(otherDb.trashSnapshots).get(), isEmpty);
    expect(await otherDb.select(otherDb.personAliases).get(), isEmpty);
    expect(await otherDb.getSetting('seeded'), 'true');
  });

  test('v6 watchers expose new tables, person aliases, and soft-deleted entries',
      () async {
    await seedFrequentUseData();
    final food = (await service.allGroups()).firstWhere((g) => g.name == 'Makan');
    final receipts = await service.saveDrafts([
      EntryDraft(
        id: 'watch-e1',
        type: EntryType.expense,
        amount: 10000,
        occurredOn: '2026-12-21',
        groupId: food.id,
      ),
    ]);
    await service.deleteLedgerEntry(receipts.single.entryId!);

    expect(await db.watchEntryTemplates().first, hasLength(1));
    expect(await db.watchRecurringRules().first, hasLength(1));
    expect(await db.watchRecurringOccurrences().first, hasLength(1));
    expect(await db.watchSavingsGoals().first, hasLength(1));
    expect(await db.watchSavingsContributions().first, hasLength(1));
    expect(await db.watchTrashSnapshots().first, hasLength(2));
    final personAliases = await db.watchPersonAliases().first;
    expect(
      personAliases.map((a) => a.alias).toList(),
      ['anto', 'anton g'],
    );
    final deleted = await db.watchDeletedLedgerEntries().first;
    expect(deleted, hasLength(1));
    expect(deleted.single.id, receipts.single.entryId);
    expect(deleted.single.deletedAt, isNotNull);
    expect(await db.watchLedgerEntries().first, isEmpty);
  });

  test('v4 database migrates to v6 with debt plan columns, new tables, and '
      'person aliases', () async {
    final dir = Directory.systemTemp.createTempSync('broke_buddy_v4_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File(p.join(dir.path, 'v4.sqlite'));

    final raw = sqlite3.open(file.path);
    try {
      const statements = [
        '''
        CREATE TABLE expense_groups (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          emoji TEXT NOT NULL DEFAULT '',
          color_value INTEGER NOT NULL DEFAULT 4281297743,
          schedule_type TEXT NOT NULL,
          cycle_start_date TEXT NULL,
          icon_key TEXT NULL,
          sort_order INTEGER NOT NULL DEFAULT 0,
          archived_at INTEGER NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        )
        ''',
        '''
        CREATE TABLE group_aliases (
          id TEXT NOT NULL PRIMARY KEY,
          group_id TEXT NOT NULL,
          alias TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          UNIQUE (group_id, alias)
        )
        ''',
        '''
        CREATE TABLE group_periods (
          id TEXT NOT NULL PRIMARY KEY,
          group_id TEXT NOT NULL,
          start_date TEXT NOT NULL,
          end_date TEXT NOT NULL,
          budget_amount INTEGER NULL,
          is_transition INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          UNIQUE (group_id, start_date)
        )
        ''',
        '''
        CREATE TABLE ledger_entries (
          id TEXT NOT NULL PRIMARY KEY,
          kind TEXT NOT NULL,
          amount INTEGER NOT NULL,
          group_id TEXT NULL,
          period_id TEXT NULL,
          occurred_on TEXT NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          source TEXT NOT NULL DEFAULT 'form',
          source_chat_id TEXT NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          deleted_at INTEGER NULL
        )
        ''',
        '''
        CREATE TABLE entry_attachments (
          id TEXT NOT NULL PRIMARY KEY,
          entry_id TEXT NOT NULL,
          file_name TEXT NOT NULL,
          relative_path TEXT NOT NULL,
          mime_type TEXT NULL,
          size_bytes INTEGER NOT NULL,
          width INTEGER NULL,
          height INTEGER NULL,
          created_at INTEGER NOT NULL
        )
        ''',
        '''
        CREATE TABLE people (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          normalized_name TEXT NOT NULL UNIQUE,
          created_at INTEGER NOT NULL
        )
        ''',
        '''
        CREATE TABLE debts (
          id TEXT NOT NULL PRIMARY KEY,
          person_id TEXT NOT NULL,
          direction TEXT NOT NULL,
          opened_on TEXT NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          UNIQUE (person_id, direction)
        )
        ''',
        '''
        CREATE TABLE debt_ledger_entries (
          id TEXT NOT NULL PRIMARY KEY,
          kind TEXT NOT NULL,
          debt_id TEXT NOT NULL,
          amount INTEGER NOT NULL,
          occurred_on TEXT NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          expense_id TEXT NULL,
          order_key INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL
        )
        ''',
        '''
        CREATE TABLE chat_messages (
          id TEXT NOT NULL PRIMARY KEY,
          role TEXT NOT NULL,
          kind TEXT NOT NULL,
          body TEXT NOT NULL DEFAULT '',
          payload TEXT NULL,
          order_key INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL
        )
        ''',
        '''
        CREATE TABLE app_settings (
          key TEXT NOT NULL PRIMARY KEY,
          value TEXT NOT NULL
        )
        ''',
        "INSERT INTO expense_groups "
            "(id, name, emoji, color_value, schedule_type, cycle_start_date, "
            "sort_order, created_at, updated_at) VALUES "
            "('g1', 'Legacy', '', 4281297743, 'monthly', '2026-12-01', 0, "
            "1790000000, 1790000000)",
        "INSERT INTO people (id, name, normalized_name, created_at) VALUES "
            "('p1', 'Anton', 'anton', 1790000000)",
        "INSERT INTO debts "
            "(id, person_id, direction, opened_on, note, created_at, updated_at) "
            "VALUES ('d1', 'p1', 'i_owe', '2026-12-01', 'legacy debt', "
            "1790000000, 1790000000)",
        'PRAGMA user_version = 4',
      ];
      for (final statement in statements) {
        raw.execute(statement);
      }
    } finally {
      raw.close();
    }

    final migratedDb = AppDatabase(NativeDatabase(file));
    addTearDown(migratedDb.close);

    final versionRow =
        await migratedDb.customSelect('PRAGMA user_version').getSingle();
    expect(versionRow.read<int>('user_version'), 6);

    final legacyGroup =
        await migratedDb.select(migratedDb.expenseGroups).getSingle();
    expect(legacyGroup.id, 'g1');
    final legacyDebt = await migratedDb.select(migratedDb.debts).getSingle();
    expect(legacyDebt.id, 'd1');
    expect(legacyDebt.note, 'legacy debt');
    expect(legacyDebt.dueOn, isNull);
    expect(legacyDebt.installmentAmount, isNull);
    expect(legacyDebt.reminderDaysBefore, isNull);

    await (migratedDb.update(migratedDb.debts)
          ..where((t) => t.id.equals('d1')))
        .write(
      const DebtsCompanion(
        dueOn: Value('2027-01-15'),
        installmentAmount: Value(50000),
        reminderDaysBefore: Value(3),
      ),
    );
    final updatedDebt = await migratedDb.select(migratedDb.debts).getSingle();
    expect(updatedDebt.dueOn, '2027-01-15');
    expect(updatedDebt.installmentAmount, 50000);
    expect(updatedDebt.reminderDaysBefore, 3);

    await migratedDb.into(migratedDb.entryTemplates).insert(
          EntryTemplatesCompanion.insert(
            id: 'tpl-new',
            label: 'Teh',
            kind: 'expense',
            amount: 5000,
            createdAt: t1,
            updatedAt: t1,
          ),
        );
    await migratedDb.into(migratedDb.recurringRules).insert(
          RecurringRulesCompanion.insert(
            id: 'rule-new',
            kind: 'expense',
            amount: 10000,
            frequency: 'weekly',
            startOn: '2026-12-01',
            nextDueOn: '2026-12-08',
            mode: 'auto',
            createdAt: t1,
            updatedAt: t1,
          ),
        );
    await migratedDb.into(migratedDb.recurringOccurrences).insert(
          RecurringOccurrencesCompanion.insert(
            id: 'occ-new',
            ruleId: 'rule-new',
            dueOn: '2026-12-08',
            status: 'posted',
            createdAt: t1,
            updatedAt: t1,
          ),
        );
    await migratedDb.into(migratedDb.savingsGoals).insert(
          SavingsGoalsCompanion.insert(
            id: 'goal-new',
            name: 'Dana darurat',
            targetAmount: 1000000,
            createdAt: t1,
            updatedAt: t1,
          ),
        );
    await migratedDb.into(migratedDb.savingsContributions).insert(
          SavingsContributionsCompanion.insert(
            id: 'contrib-new',
            goalId: 'goal-new',
            kind: 'deposit',
            amount: 100000,
            occurredOn: '2026-12-21',
            createdAt: t1,
            updatedAt: t1,
          ),
        );
    await migratedDb.into(migratedDb.trashSnapshots).insert(
          TrashSnapshotsCompanion.insert(
            entryId: 'entry-new',
            createdAt: t1,
          ),
        );

    final template =
        await migratedDb.select(migratedDb.entryTemplates).getSingle();
    expect(template.note, '');
    final goal =
        await migratedDb.select(migratedDb.savingsGoals).getSingle();
    expect(goal.colorValue, 0xFF2F6B4F);
    expect(goal.note, '');
    expect(goal.sortOrder, 0);
    expect(goal.iconKey, isNull);
    expect(goal.archivedAt, isNull);
    final occurrence =
        await migratedDb.select(migratedDb.recurringOccurrences).getSingle();
    expect(occurrence.snapshot, '');
    final contribution = await migratedDb
        .select(migratedDb.savingsContributions)
        .getSingle();
    expect(contribution.note, '');
    final trash =
        await migratedDb.select(migratedDb.trashSnapshots).getSingle();
    expect(trash.linkedDebtJson, isNull);

    await migratedDb.into(migratedDb.personAliases).insert(
          PersonAliasesCompanion.insert(
            id: 'alias-new',
            personId: 'p1',
            alias: 'anto',
            createdAt: t1,
          ),
        );
    final alias =
        await migratedDb.select(migratedDb.personAliases).getSingle();
    expect(alias.personId, 'p1');
    expect(alias.alias, 'anto');
    expect(alias.createdAt, t1);
  });
}
