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

/// User-editable chat aliases for people. Aliases are stored normalized and
/// globally unique across people so chat input resolves to one person.
@DataClassName('PersonAlias')
class PersonAliases extends Table {
  TextColumn get id => text()();
  TextColumn get personId => text()();

  /// Normalized lowercase alias used by the chat parser.
  TextColumn get alias => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {personId, alias},
        {alias},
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
  TextColumn get dueOn => text().nullable()();
  IntColumn get installmentAmount => integer().nullable()();
  IntColumn get reminderDaysBefore => integer().nullable()();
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

/// Saved frequent-entry templates for quick add and chat suggestions.
class EntryTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get label => text()();

  /// `expense` or `income`.
  TextColumn get kind => text()();
  IntColumn get amount => integer()();
  TextColumn get groupId => text().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get pinnedAt => dateTime().nullable()();
  DateTimeColumn get lastUsedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Recurring expense/income rules (monthly or weekly).
class RecurringRules extends Table {
  TextColumn get id => text()();

  /// `expense` or `income`.
  TextColumn get kind => text()();
  IntColumn get amount => integer()();
  TextColumn get groupId => text().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// `monthly` or `weekly`.
  TextColumn get frequency => text()();
  TextColumn get startOn => text()();
  TextColumn get endOn => text().nullable()();
  TextColumn get nextDueOn => text()();

  /// `auto` or `review`.
  TextColumn get mode => text()();
  IntColumn get reminderDaysBefore => integer().nullable()();
  DateTimeColumn get pausedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class RecurringOccurrences extends Table {
  TextColumn get id => text()();
  TextColumn get ruleId => text()();
  TextColumn get dueOn => text()();

  /// `pendingReview`, `posted`, or `skipped`.
  TextColumn get status => text()();
  TextColumn get snapshot => text().withDefault(const Constant(''))();
  TextColumn get entryId => text().nullable()();
  TextColumn get chatMessageId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {ruleId, dueOn},
      ];
}

class SavingsGoals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get targetAmount => integer()();
  TextColumn get targetDate => text().nullable()();
  TextColumn get iconKey => text().nullable()();
  IntColumn get colorValue => integer().withDefault(const Constant(0xFF2F6B4F))();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class SavingsContributions extends Table {
  TextColumn get id => text()();
  TextColumn get goalId => text()();

  /// `deposit` or `withdraw`.
  TextColumn get kind => text()();
  IntColumn get amount => integer()();
  TextColumn get occurredOn => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class TrashSnapshots extends Table {
  TextColumn get entryId => text()();
  TextColumn get linkedDebtJson => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {entryId};
}

@DriftDatabase(
  tables: [
    ExpenseGroups,
    GroupAliases,
    GroupPeriods,
    LedgerEntries,
    EntryAttachments,
    People,
    PersonAliases,
    Debts,
    DebtLedgerEntries,
    ChatMessages,
    AppSettings,
    EntryTemplates,
    RecurringRules,
    RecurringOccurrences,
    SavingsGoals,
    SavingsContributions,
    TrashSnapshots,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 6;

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
              'trash_snapshots',
              'savings_contributions',
              'savings_goals',
              'recurring_occurrences',
              'recurring_rules',
              'entry_templates',
              'chat_messages',
              'debt_ledger_entries',
              'debts',
              'person_aliases',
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
            if (from < 5) {
              await m.addColumn(debts, debts.dueOn);
              await m.addColumn(debts, debts.installmentAmount);
              await m.addColumn(debts, debts.reminderDaysBefore);
              await m.createTable(entryTemplates);
              await m.createTable(recurringRules);
              await m.createTable(recurringOccurrences);
              await m.createTable(savingsGoals);
              await m.createTable(savingsContributions);
              await m.createTable(trashSnapshots);
            }
            if (from < 6) {
              await m.createTable(personAliases);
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

  Stream<List<PersonAlias>> watchPersonAliases() {
    return (select(personAliases)
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt),
            (t) => OrderingTerm(expression: t.alias),
          ]))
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

  Stream<List<EntryTemplate>> watchEntryTemplates() {
    return (select(entryTemplates)
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt),
          ]))
        .watch();
  }

  Stream<List<RecurringRule>> watchRecurringRules() {
    return (select(recurringRules)
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt),
          ]))
        .watch();
  }

  Stream<List<RecurringOccurrence>> watchRecurringOccurrences() {
    return (select(recurringOccurrences)
          ..orderBy([
            (t) => OrderingTerm(expression: t.dueOn),
            (t) => OrderingTerm(expression: t.createdAt),
          ]))
        .watch();
  }

  Stream<List<SavingsGoal>> watchSavingsGoals() {
    return (select(savingsGoals)
          ..orderBy([
            (t) => OrderingTerm(expression: t.sortOrder),
            (t) => OrderingTerm(expression: t.createdAt),
          ]))
        .watch();
  }

  Stream<List<SavingsContribution>> watchSavingsContributions() {
    return (select(savingsContributions)
          ..orderBy([
            (t) => OrderingTerm(expression: t.occurredOn),
            (t) => OrderingTerm(expression: t.createdAt),
          ]))
        .watch();
  }

  Stream<List<TrashSnapshot>> watchTrashSnapshots() {
    return select(trashSnapshots).watch();
  }

  Stream<List<LedgerEntry>> watchDeletedLedgerEntries() {
    return (select(ledgerEntries)
          ..where((t) => t.deletedAt.isNotNull())
          ..orderBy([
            (t) => OrderingTerm(expression: t.deletedAt, mode: OrderingMode.desc),
          ]))
        .watch();
  }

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
      b.deleteAll(trashSnapshots);
      b.deleteAll(savingsContributions);
      b.deleteAll(savingsGoals);
      b.deleteAll(recurringOccurrences);
      b.deleteAll(recurringRules);
      b.deleteAll(entryTemplates);
      b.deleteAll(chatMessages);
      b.deleteAll(debtLedgerEntries);
      b.deleteAll(debts);
      b.deleteAll(personAliases);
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
