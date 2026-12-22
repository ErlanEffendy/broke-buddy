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

  /// 1..28, only set for monthly groups.
  IntColumn get monthlyStartDay => integer().nullable()();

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
  int get schemaVersion => 1;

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
          ]))
        .watch();
  }

  Stream<List<ChatMessage>> watchChatMessages() {
    return (select(chatMessages)
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt),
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
