import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/date_keys.dart';
import '../domain/chat_payload.dart';
import '../domain/models.dart';
import 'database.dart';
import 'ledger_service.dart';

const Uuid _uuid = Uuid();
const Object _unset = Object();
const int _maxInstallmentAmount = 999999999999;
const int _maxReminderDays = 30;

/// Reads and manages debt repayment plans (due date, installment amount and
/// reminder lead) plus one-tap settlements through the debt ledger.
///
/// All ledger mutations still go through [LedgerService]; this service only
/// updates plan columns on `debts` and composes receipts.
class DebtPlanService {
  final AppDatabase db;
  final LedgerService ledger;
  final DateTime Function() _clock;

  DebtPlanService(this.db, this.ledger, {DateTime Function()? clock})
      : _clock = clock ?? (() => ledger.now);

  DateTime get now => _clock();

  // -------------------------------------------------------------------------
  // Reads
  // -------------------------------------------------------------------------

  Future<Debt?> getDebt(String id) {
    return (db.select(db.debts)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Signed outstanding balance of [debtId] derived from its ledger entries
  /// (`0` when there are none).
  Future<int> balanceForDebt(String debtId) async {
    final entries = await (db.select(db.debtLedgerEntries)
          ..where((t) => t.debtId.equals(debtId)))
        .get();
    return computeDebtBalance(entries);
  }

  /// Ledger entries for [debtId], newest `occurredOn` first then newest
  /// `createdAt` and `orderKey`.
  Future<List<DebtLedgerEntry>> entriesForDebt(String debtId) {
    return (db.select(db.debtLedgerEntries)
          ..where((t) => t.debtId.equals(debtId))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.occurredOn,
                  mode: OrderingMode.desc,
                ),
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
            (t) => OrderingTerm(
                  expression: t.orderKey,
                  mode: OrderingMode.desc,
                ),
          ]))
        .get();
  }

  /// Person attached to [debtId], or null when the debt or person is missing.
  Future<Person?> personForDebt(String debtId) async {
    final debt = await getDebt(debtId);
    if (debt == null) return null;
    return (db.select(db.people)..where((t) => t.id.equals(debt.personId)))
        .getSingleOrNull();
  }

  // -------------------------------------------------------------------------
  // Plan columns
  // -------------------------------------------------------------------------

  /// Updates plan fields on a debt. Omitted (sentinel) fields stay unchanged;
  /// explicit null clears a field.
  ///
  /// Validation:
  /// - unknown debt: `debtNotFound`;
  /// - `dueOn` must be null or a valid `yyyy-MM-dd` key: `invalidDate`;
  /// - `installmentAmount` must be null or `1..999999999999`:
  ///   `invalidInstallment`;
  /// - `reminderDaysBefore` must be null or `0..30`: `invalidReminder`;
  /// - a non-null installment amount or reminder requires a non-null effective
  ///   due date: `dueDateRequired`.
  Future<void> setPlan({
    required String debtId,
    Object? dueOn = _unset,
    Object? installmentAmount = _unset,
    Object? reminderDaysBefore = _unset,
  }) async {
    final debt = await getDebt(debtId);
    if (debt == null) throw const LedgerException('debtNotFound');

    var effectiveDueOn = debt.dueOn;
    if (!identical(dueOn, _unset)) {
      final value = dueOn as String?;
      if (value != null && !isDateKeyValid(value)) {
        throw const LedgerException('invalidDate');
      }
      effectiveDueOn = value;
    }

    var effectiveInstallment = debt.installmentAmount;
    if (!identical(installmentAmount, _unset)) {
      final value = installmentAmount as int?;
      if (value != null && (value < 1 || value > _maxInstallmentAmount)) {
        throw const LedgerException('invalidInstallment');
      }
      effectiveInstallment = value;
    }

    var effectiveReminder = debt.reminderDaysBefore;
    if (!identical(reminderDaysBefore, _unset)) {
      final value = reminderDaysBefore as int?;
      if (value != null && (value < 0 || value > _maxReminderDays)) {
        throw const LedgerException('invalidReminder');
      }
      effectiveReminder = value;
    }

    if ((effectiveInstallment != null || effectiveReminder != null) &&
        effectiveDueOn == null) {
      throw const LedgerException('dueDateRequired');
    }

    final timestamp = now;
    await (db.update(db.debts)..where((t) => t.id.equals(debtId))).write(
      DebtsCompanion(
        dueOn: Value<String?>(effectiveDueOn),
        installmentAmount: Value<int?>(effectiveInstallment),
        reminderDaysBefore: Value<int?>(effectiveReminder),
        updatedAt: Value<DateTime>(timestamp),
      ),
    );
  }

  /// Clears due date, installment amount and reminder lead on a debt.
  Future<void> clearPlan(String debtId) async {
    final debt = await getDebt(debtId);
    if (debt == null) throw const LedgerException('debtNotFound');
    final timestamp = now;
    await (db.update(db.debts)..where((t) => t.id.equals(debtId))).write(
      DebtsCompanion(
        dueOn: const Value<String?>(null),
        installmentAmount: const Value<int?>(null),
        reminderDaysBefore: const Value<int?>(null),
        updatedAt: Value<DateTime>(timestamp),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Quick settle
  // -------------------------------------------------------------------------

  /// Records a settlement for [debtId] through [ledger.saveDrafts] and appends
  /// its receipt card to chat.
  ///
  /// [amount] defaults to the full outstanding balance. A missing or already
  /// settled debt throws `debtNotFound`; an invalid amount throws
  /// `invalidDraft` with detail `amountInvalid`; paying more than the balance
  /// throws `overpay` with the balance as detail. The due date is not advanced
  /// here (the reminder/monitor hook handles installment rollover).
  Future<ReceiptItem> quickSettle({
    required String debtId,
    int? amount,
    String note = '',
  }) async {
    final debt = await getDebt(debtId);
    if (debt == null) throw const LedgerException('debtNotFound');
    final balance = await balanceForDebt(debtId);
    if (balance <= 0) throw const LedgerException('debtNotFound');
    final person = await personForDebt(debtId);
    if (person == null) {
      throw const LedgerException('invalidDraft', detail: 'personMissing');
    }

    final target = amount ?? balance;
    if (target < 1 || target > _maxInstallmentAmount) {
      throw const LedgerException('invalidDraft', detail: 'amountInvalid');
    }
    if (target > balance) {
      throw LedgerException('overpay', detail: '$balance');
    }

    final type = debt.direction == DebtKeys.iOwe
        ? EntryType.debtRepay
        : EntryType.debtCollect;
    final draft = EntryDraft(
      id: _uuid.v4(),
      type: type,
      amount: target,
      occurredOn: ledger.todayKey,
      note: note,
      personName: person.name,
      source: 'form',
    );
    final receipts = await ledger.saveDrafts([draft]);
    final receipt = receipts.single;
    await ledger.appendBuddyMessage(
      kind: chatKindReceipt,
      payload: ChatReceiptPayload(items: [receipt]).encode(),
    );
    return receipt;
  }
}
