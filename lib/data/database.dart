import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

/// Expense groups are user-defined envelopes with their own schedule.
class ExpenseGroups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get emoji => text().withDefault(const Constant(''))();
  IntColumn get colorValue => integer().withDefault(const Constant(0xFF2F6B4F))();

  /// `monthly` or `fixed`.
  TextColumn get scheduleType => text()();

  /// Anchor cycle start date (`yyyy-MM-dd`) for `monthly` groups. Periods
  /// repeat from this date with automatic end dates.
  TextColumn get cycleStartDate => text().nullable()();

  /// Key of a bundled SVG icon under `assets/icons/groups/`. Null falls back
  /// to the group's initial-letter tile.
  TextColumn get iconKey => text().nullable()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GroupAlias')
class GroupAliases extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text()();

  /// Normalized lowercase alias used by the chat parser.
  TextColumn get alias => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {groupId, alias},
      ];
}

class GroupPeriods extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text()();

  /// Inclusive local calendar date keys (`yyyy-MM-dd`).
  TextColumn get startDate => text()();
  TextColumn get endDate => text()();

  /// Null means the period has no budget.
  IntColumn get budgetAmount => integer().nullable()();

  /// True for a one-off bridge period created when a monthly group's cycle
  /// changes while existing periods must stay untouched.
  BoolColumn get isTransition => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {groupId, startDate},
      ];
}

/// Actual expense and income transactions. Group/period are only set for
/// expenses; income is global.
class LedgerEntries extends Table {
  TextColumn get id => text()();

  /// `expense` or `income`.
  TextColumn get kind => text()();
  IntColumn get amount => integer()();
  TextColumn get groupId => text().nullable()();
  TextColumn get periodId => text().nullable()();
  TextColumn get occurredOn => text()();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// `chat` or `form`.
  TextColumn get source => text().withDefault(const Constant('form'))();
  TextColumn get sourceChatId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local files attached to expense entries.
class EntryAttachments extends Table {
  TextColumn get id => text()();
  TextColumn get entryId => text()();
  TextColumn get fileName => text()();
  TextColumn get relativePath => text()();
  TextColumn get mimeType => text().nullable()();
  IntColumn get sizeBytes => integer()();
  IntColumn get width => integer().nullable()();
  IntColumn get height => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Person')
class People extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get normalizedName => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {normalizedName},
      ];
}

/// One debt ledger per person + direction. Balances are always derived from
/// debt ledger entries, never stored as a mutable number.
class Debts extends Table {
  TextColumn get id => text()();
  TextColumn get personId => text()();

  /// `i_owe` or `owed_to_me`.
  TextColumn get direction => text()();
  TextColumn get openedOn => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {personId, direction},
      ];
}

class DebtLedgerEntries extends Table {
  TextColumn get id => text()();

  /// `borrow`, `repay`, `lend`, `collect`.
  TextColumn get kind => text()();
  TextColumn get debtId => text()();
  IntColumn get amount => integer()();
  TextColumn get occurredOn => text()();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// Set on opening `borrow`/`lend` entries created by an expense marked as a
  /// debt. Null for standalone debts and for settlement entries.
  TextColumn get expenseId => text().nullable()();

  /// Strictly increasing insertion order used to allocate settlements FIFO
  /// even when timestamps land in the same second.
  IntColumn get orderKey => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class ChatMessages extends Table {
  TextColumn get id => text()();

  /// `user` or `buddy`.
  TextColumn get role => text()();

  /// `text`, `draft`, `receipt`, `parse_error`, `cancelled`.
  TextColumn get kind => text()();
  TextColumn get body => text().withDefault(const Constant(''))();
  TextColumn get payload => text().nullable()();

  /// Strictly increasing insertion order so windowed/paginated chat queries
  /// stay deterministic when timestamps share a second.
  IntColumn get orderKey => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    ExpenseGroups,
    GroupAliases,
    GroupPeriods,
    LedgerEntries,
    EntryAttachments,
    People,
    Debts,
    DebtLedgerEntries,
    ChatMessages,
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // Pre-release clean cut. v1 monthly groups used a 1-28 start-day
            // field; no real monthly data exists, so reset the test database
            // and let startup re-seed the starter groups with cycle anchors.
            const tables = [
              'chat_messages',
              'debt_ledger_entries',
              'debts',
              'people',
              'entry_attachments',
              'ledger_entries',
              'group_periods',
              'group_aliases',
              'expense_groups',
              'app_settings',
            ];
            for (final table in tables) {
              await customStatement('DROP TABLE IF EXISTS $table');
            }
            await m.createAll();
          } else {
            if (from < 3) {
              await m.addColumn(
                debtLedgerEntries,
                debtLedgerEntries.expenseId,
              );
              await m.addColumn(
                debtLedgerEntries,
                debtLedgerEntries.orderKey,
              );
            }
            if (from < 4) {
              await m.addColumn(expenseGroups, expenseGroups.iconKey);
              await m.addColumn(chatMessages, chatMessages.orderKey);
              await m.createTable(entryAttachments);
            }
          }
        },
      );

  // -------------------------------------------------------------------------
  // Watchers (all reactive for the UI)
  // -------------------------------------------------------------------------

  Stream<List<ExpenseGroup>> watchGroups() {
    return (select(expenseGroups)
          ..orderBy([
            (t) => OrderingTerm(expression: t.sortOrder),
            (t) => OrderingTerm(expression: t.createdAt),
          ]))
        .watch();
  }

  Stream<List<GroupAlias>> watchAliases() => select(groupAliases).watch();

  Stream<List<GroupPeriod>> watchPeriods() {
    return (select(groupPeriods)
          ..orderBy([
            (t) => OrderingTerm(expression: t.startDate),
          ]))
        .watch();
  }

  Stream<List<LedgerEntry>> watchLedgerEntries() {
    return (select(ledgerEntries)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm(expression: t.occurredOn, mode: OrderingMode.desc),
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
          ]))
        .watch();
  }

  Stream<List<LedgerEntry>> watchAllLedgerEntries() {
    return (select(ledgerEntries)
          ..orderBy([
            (t) => OrderingTerm(expression: t.occurredOn, mode: OrderingMode.desc),
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
          ]))
        .watch();
  }

  Stream<List<Person>> watchPeople() {
    return (select(people)
          ..orderBy([(t) => OrderingTerm(expression: t.name)]))
        .watch();
  }

  Stream<List<Debt>> watchDebts() => select(debts).watch();

  Stream<List<DebtLedgerEntry>> watchDebtLedgerEntries() {
    return (select(debtLedgerEntries)
          ..orderBy([
            (t) => OrderingTerm(expression: t.occurredOn, mode: OrderingMode.desc),
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
            (t) => OrderingTerm(
                  expression: t.orderKey,
                  mode: OrderingMode.desc,
                ),
          ]))
        .watch();
  }

  Stream<List<ChatMessage>> watchChatMessages() {
    return (select(chatMessages)
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt),
            (t) => OrderingTerm(expression: t.orderKey),
          ]))
        .watch();
  }

  /// Latest [limit] chat messages in chronological (oldest-first) order.
  Stream<List<ChatMessage>> watchRecentChatMessages(int limit) {
    return (select(chatMessages)
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
            (t) => OrderingTerm(expression: t.orderKey, mode: OrderingMode.desc),
          ])
          ..limit(limit))
        .watch()
        .map((rows) => rows.reversed.toList(growable: false));
  }

  Stream<List<EntryAttachment>> watchEntryAttachments() {
    return (select(entryAttachments)
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt),
            (t) => OrderingTerm(expression: t.id),
          ]))
        .watch();
  }

  Stream<List<AppSetting>> watchSettings() => select(appSettings).watch();

  // -------------------------------------------------------------------------
  // Small helpers used by the service and restore
  // -------------------------------------------------------------------------

  Future<int> countGroups() async {
    final countExp = expenseGroups.id.count();
    final query = selectOnly(expenseGroups)..addColumns([countExp]);
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  Future<String?> getSetting(String key) async {
    final row = await (select(appSettings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> upsertSetting(String key, String value) {
    return into(appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: key, value: value),
    );
  }

  Future<void> deleteAllData() async {
    await batch((b) {
      b.deleteAll(chatMessages);
      b.deleteAll(debtLedgerEntries);
      b.deleteAll(debts);
      b.deleteAll(people);
      b.deleteAll(entryAttachments);
      b.deleteAll(ledgerEntries);
      b.deleteAll(groupPeriods);
      b.deleteAll(groupAliases);
      b.deleteAll(expenseGroups);
      b.deleteAll(appSettings);
    });
  }
}

/// Opens the on-device SQLite database in the app support directory.
LazyDatabase openAppDatabase() {
  return LazyDatabase(() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'broke_buddy.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
