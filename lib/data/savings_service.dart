import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/date_keys.dart';
import '../domain/models.dart';
import 'database.dart';

const Uuid _uuid = Uuid();
const Object _unset = Object();
const int _maxAmount = 999999999999;
const int _maxNameLength = 80;

/// Savings goals and their deposit/withdraw contributions.
///
/// Balances are always derived from contribution rows; no mutable balance is
/// stored. Archived goals reject new contributions but keep their history.
class SavingsService {
  final AppDatabase db;
  final DateTime Function() _clock;

  SavingsService(this.db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  DateTime get now => _clock();

  // -------------------------------------------------------------------------
  // Validation helpers
  // -------------------------------------------------------------------------

  String _validatedName(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) throw const LedgerException('nameRequired');
    if (clean.length > _maxNameLength) {
      throw const LedgerException('nameTooLong');
    }
    return clean;
  }

  void _validateTargetAmount(int amount) {
    if (amount < 1 || amount > _maxAmount) {
      throw const LedgerException('invalidTargetAmount');
    }
  }

  void _validateTargetDate(String? key) {
    if (key != null && !isDateKeyValid(key)) {
      throw const LedgerException('invalidDate');
    }
  }

  String? _cleanIconKey(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  // -------------------------------------------------------------------------
  // Goals
  // -------------------------------------------------------------------------

  /// All goals ordered by `sortOrder` then `createdAt`, both ascending.
  /// Archived goals are included only when [includeArchived] is true.
  Future<List<SavingsGoal>> allGoals({bool includeArchived = false}) {
    final query = db.select(db.savingsGoals);
    if (!includeArchived) {
      query.where((t) => t.archivedAt.isNull());
    }
    query.orderBy([
      (t) => OrderingTerm(expression: t.sortOrder),
      (t) => OrderingTerm(expression: t.createdAt),
    ]);
    return query.get();
  }

  Future<SavingsGoal?> getGoal(String id) {
    return (db.select(db.savingsGoals)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<int> _nextSortOrder() async {
    final rows = await db.select(db.savingsGoals).get();
    var max = -1;
    for (final row in rows) {
      if (row.sortOrder > max) max = row.sortOrder;
    }
    return max + 1;
  }

  Future<SavingsGoal> createGoal({
    required String name,
    required int targetAmount,
    String? targetDate,
    String? iconKey,
    int colorValue = 0xFF2F6B4F,
    String note = '',
  }) async {
    final cleanName = _validatedName(name);
    _validateTargetAmount(targetAmount);
    _validateTargetDate(targetDate);

    final id = _uuid.v4();
    final timestamp = now;
    final sortOrder = await _nextSortOrder();
    await db.into(db.savingsGoals).insert(
          SavingsGoalsCompanion.insert(
            id: id,
            name: cleanName,
            targetAmount: targetAmount,
            targetDate: Value(targetDate),
            iconKey: Value(_cleanIconKey(iconKey)),
            colorValue: Value(colorValue),
            note: Value(note.trim()),
            sortOrder: Value(sortOrder),
            createdAt: timestamp,
            updatedAt: timestamp,
          ),
        );
    return (await getGoal(id))!;
  }

  /// Updates only the provided fields. Omit `targetDate`/`iconKey` to leave
  /// them unchanged; pass null explicitly to clear them.
  Future<void> updateGoal(
    String id, {
    String? name,
    int? targetAmount,
    Object? targetDate = _unset,
    Object? iconKey = _unset,
    int? colorValue,
    String? note,
  }) async {
    final goal = await getGoal(id);
    if (goal == null) throw const LedgerException('goalNotFound');

    final cleanName = name == null ? null : _validatedName(name);
    if (targetAmount != null) _validateTargetAmount(targetAmount);
    String? newTargetDate;
    if (!identical(targetDate, _unset)) {
      newTargetDate = targetDate as String?;
      _validateTargetDate(newTargetDate);
    }
    String? newIconKey;
    if (!identical(iconKey, _unset)) {
      newIconKey = _cleanIconKey(iconKey as String?);
    }
    final timestamp = now;

    await (db.update(db.savingsGoals)..where((t) => t.id.equals(id))).write(
      SavingsGoalsCompanion(
        name: cleanName == null
            ? const Value<String>.absent()
            : Value<String>(cleanName),
        targetAmount: targetAmount == null
            ? const Value<int>.absent()
            : Value<int>(targetAmount),
        targetDate: identical(targetDate, _unset)
            ? const Value<String?>.absent()
            : Value<String?>(newTargetDate),
        iconKey: identical(iconKey, _unset)
            ? const Value<String?>.absent()
            : Value<String?>(newIconKey),
        colorValue: colorValue == null
            ? const Value<int>.absent()
            : Value<int>(colorValue),
        note: note == null
            ? const Value<String>.absent()
            : Value<String>(note.trim()),
        updatedAt: Value<DateTime>(timestamp),
      ),
    );
  }

  /// Archives or restores a goal. Repeating the same state is a no-op, so
  /// the original `archivedAt` timestamp is preserved.
  Future<void> setGoalArchived(String id, bool archived) async {
    final goal = await getGoal(id);
    if (goal == null) throw const LedgerException('goalNotFound');
    final isArchived = goal.archivedAt != null;
    if (isArchived == archived) return;
    final timestamp = now;
    await (db.update(db.savingsGoals)..where((t) => t.id.equals(id))).write(
      SavingsGoalsCompanion(
        archivedAt: Value<DateTime?>(archived ? timestamp : null),
        updatedAt: Value<DateTime>(timestamp),
      ),
    );
  }

  /// Hard-deletes a goal together with all of its contributions.
  Future<void> deleteGoal(String id) async {
    await db.transaction(() async {
      final goal = await getGoal(id);
      if (goal == null) throw const LedgerException('goalNotFound');
      await (db.delete(db.savingsContributions)
            ..where((t) => t.goalId.equals(id)))
          .go();
      await (db.delete(db.savingsGoals)..where((t) => t.id.equals(id))).go();
    });
  }

  // -------------------------------------------------------------------------
  // Contributions
  // -------------------------------------------------------------------------

  /// Sum of deposits minus withdrawals for [goalId] (0 when none).
  Future<int> balanceFor(String goalId) async {
    final rows = await (db.select(db.savingsContributions)
          ..where((t) => t.goalId.equals(goalId)))
        .get();
    return _sumBalance(rows);
  }

  int _sumBalance(Iterable<SavingsContribution> rows) {
    var balance = 0;
    for (final row in rows) {
      if (row.kind == 'withdraw') {
        balance -= row.amount;
      } else {
        balance += row.amount;
      }
    }
    return balance;
  }

  /// Contributions for [goalId], newest `occurredOn` first then newest
  /// `createdAt` first.
  Future<List<SavingsContribution>> contributionsFor(String goalId) {
    return (db.select(db.savingsContributions)
          ..where((t) => t.goalId.equals(goalId))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.occurredOn,
                  mode: OrderingMode.desc,
                ),
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
          ]))
        .get();
  }

  /// Adds a deposit or withdrawal to an active goal and touches the goal's
  /// `updatedAt` timestamp.
  Future<SavingsContribution> addContribution({
    required String goalId,
    required bool deposit,
    required int amount,
    String? occurredOn,
    String note = '',
  }) async {
    final id = _uuid.v4();
    final timestamp = now;
    final occurredOnKey = occurredOn ?? dateKey(timestamp);
    final kind = deposit ? 'deposit' : 'withdraw';

    await db.transaction(() async {
      final goal = await getGoal(goalId);
      if (goal == null) throw const LedgerException('goalNotFound');
      if (goal.archivedAt != null) {
        throw const LedgerException('goalArchived');
      }
      if (amount < 1 || amount > _maxAmount) {
        throw const LedgerException('invalidDraft', detail: 'amountInvalid');
      }
      if (!isDateKeyValid(occurredOnKey)) {
        throw const LedgerException('invalidDraft', detail: 'invalidDate');
      }
      if (!deposit) {
        final balance = await balanceFor(goalId);
        if (amount > balance) {
          throw const LedgerException('insufficientGoalBalance');
        }
      }

      await db.into(db.savingsContributions).insert(
            SavingsContributionsCompanion.insert(
              id: id,
              goalId: goalId,
              kind: kind,
              amount: amount,
              occurredOn: occurredOnKey,
              note: Value(note.trim()),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
      await (db.update(db.savingsGoals)..where((t) => t.id.equals(goalId)))
          .write(SavingsGoalsCompanion(updatedAt: Value(timestamp)));
    });

    return (db.select(db.savingsContributions)
          ..where((t) => t.id.equals(id)))
        .getSingle();
  }

  /// Deletes a contribution and touches its goal's `updatedAt` timestamp.
  ///
  /// Deleting a deposit that later withdrawals depend on would make the
  /// balance negative, so it is rejected with `insufficientGoalBalance`.
  /// Deleting a withdrawal only increases the balance and is always allowed.
  Future<void> deleteContribution(String id) async {
    final timestamp = now;
    await db.transaction(() async {
      final contribution = await (db.select(db.savingsContributions)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (contribution == null) {
        throw const LedgerException('contributionNotFound');
      }
      if (contribution.kind == 'deposit') {
        final rows = await (db.select(db.savingsContributions)
              ..where((t) => t.goalId.equals(contribution.goalId)))
            .get();
        final balanceAfter =
            _sumBalance(rows) - contribution.amount;
        if (balanceAfter < 0) {
          throw const LedgerException('insufficientGoalBalance');
        }
      }
      await (db.delete(db.savingsContributions)
            ..where((t) => t.id.equals(id)))
          .go();
      await (db.update(db.savingsGoals)
            ..where((t) => t.id.equals(contribution.goalId)))
          .write(SavingsGoalsCompanion(updatedAt: Value(timestamp)));
    });
  }
}
