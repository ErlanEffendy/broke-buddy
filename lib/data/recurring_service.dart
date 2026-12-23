import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/date_keys.dart';
import '../domain/chat_payload.dart';
import '../domain/models.dart';
import '../domain/recurrence_math.dart';
import '../domain/recurring_payload.dart';
import 'database.dart';
import 'ledger_service.dart';

const Uuid _uuid = Uuid();
const Object _unset = Object();
const int _maxAmount = 999999999999; // Rp999,999,999,999 sanity cap
const int _maxReminderDays = 30;

/// Recurring expense/income rules and their materialized occurrences.
///
/// All ledger writes still go through [LedgerService]; this service only
/// stores rules, occurrences and the chat cards that surface them.
class RecurringService {
  final AppDatabase db;
  final LedgerService ledger;
  final DateTime Function() _clock;

  /// [clock] defaults to reading [LedgerService.now] on every call so both
  /// services stay aligned when the ledger uses a fixed test clock.
  RecurringService(this.db, this.ledger, {DateTime Function()? clock})
    : _clock = clock ?? _ledgerClock(ledger);

  static DateTime Function() _ledgerClock(LedgerService ledger) {
    return () => ledger.now;
  }

  DateTime get _now => _clock();

  // -------------------------------------------------------------------------
  // Queries
  // -------------------------------------------------------------------------

  /// All rules, newest created first, then id ascending.
  Future<List<RecurringRule>> allRules() {
    return (db.select(db.recurringRules)..orderBy([
          (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          (t) => OrderingTerm(expression: t.id),
        ]))
        .get();
  }

  Future<RecurringRule?> getRule(String id) {
    return (db.select(
      db.recurringRules,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// Occurrences for [ruleId], oldest due date first.
  Future<List<RecurringOccurrence>> occurrencesForRule(String ruleId) {
    return (db.select(db.recurringOccurrences)
          ..where((t) => t.ruleId.equals(ruleId))
          ..orderBy([
            (t) => OrderingTerm(expression: t.dueOn),
            (t) => OrderingTerm(expression: t.createdAt),
            (t) => OrderingTerm(expression: t.id),
          ]))
        .get();
  }

  /// Occurrences waiting for review, oldest due date first.
  Future<List<RecurringOccurrence>> pendingOccurrences() {
    return (db.select(db.recurringOccurrences)
          ..where((t) => t.status.equals(recurringStatusPendingReview))
          ..orderBy([
            (t) => OrderingTerm(expression: t.dueOn),
            (t) => OrderingTerm(expression: t.createdAt),
            (t) => OrderingTerm(expression: t.id),
          ]))
        .get();
  }

  // -------------------------------------------------------------------------
  // Rule mutations
  // -------------------------------------------------------------------------

  /// Creates a recurring rule. Validation failures throw [LedgerException]
  /// with stable codes (`invalidRule`, `invalidDraft` with detail
  /// `amountInvalid`, `groupNotFound`, `groupArchived`, `invalidStartOn`,
  /// `invalidEndOn`, `invalidMode`, `invalidReminder`).
  Future<RecurringRule> createRule({
    required EntryType type,
    required int amount,
    String? groupId,
    String note = '',
    required RecurrenceFrequency frequency,
    required String startOn,
    String? endOn,
    String mode = recurringModeAuto,
    int? reminderDaysBefore,
  }) async {
    _validateType(type);
    _validateAmount(amount);
    _validateFrequency(frequency);
    _validateStartOn(startOn);
    _validateEndOn(startOn, endOn);
    _validateMode(mode);
    _validateReminder(reminderDaysBefore);
    final resolvedGroupId = await _resolveGroupForType(type, groupId);

    final id = _uuid.v4();
    final timestamp = _now;
    final normalizedStart = firstRecurrenceOn(startOn, frequency);
    await db
        .into(db.recurringRules)
        .insert(
          RecurringRulesCompanion.insert(
            id: id,
            kind: type.key,
            amount: amount,
            groupId: Value<String?>(resolvedGroupId),
            note: Value(note.trim()),
            frequency: recurrenceFrequencyKey(frequency),
            startOn: normalizedStart,
            endOn: Value<String?>(endOn),
            nextDueOn: normalizedStart,
            mode: mode,
            reminderDaysBefore: Value<int?>(reminderDaysBefore),
            pausedAt: const Value<DateTime?>(null),
            createdAt: timestamp,
            updatedAt: timestamp,
          ),
        );
    return (await getRule(id))!;
  }

  /// Updates mutable rule fields. Omitted arguments stay unchanged; pass
  /// `null` explicitly for `groupId`, `reminderDaysBefore` or `endOn` to
  /// clear them. Schedule fields (`frequency`, `startOn`) are immutable after
  /// creation and `nextDueOn` is left untouched, so already-materialized
  /// occurrences keep their frozen snapshots while future ones use the new
  /// values.
  Future<RecurringRule> updateRule(
    String id, {
    EntryType? type,
    int? amount,
    Object? groupId = _unset,
    String? note,
    String? mode,
    Object? reminderDaysBefore = _unset,
    Object? endOn = _unset,
  }) async {
    final existing = await getRule(id);
    if (existing == null) throw const LedgerException('ruleNotFound');

    final existingType = entryTypeFromKey(existing.kind);
    final newType = type ?? existingType;
    if (newType == null) {
      throw const LedgerException('invalidRule', detail: 'typeInvalid');
    }
    _validateType(newType);
    final newAmount = amount ?? existing.amount;
    _validateAmount(newAmount);
    final newNote = note == null ? existing.note : note.trim();
    final newMode = mode ?? existing.mode;
    _validateMode(newMode);

    final newReminder = identical(reminderDaysBefore, _unset)
        ? existing.reminderDaysBefore
        : reminderDaysBefore as int?;
    _validateReminder(newReminder);

    final newEndOn = identical(endOn, _unset)
        ? existing.endOn
        : endOn as String?;
    _validateEndOn(existing.startOn, newEndOn);

    final requestedGroupId = identical(groupId, _unset)
        ? existing.groupId
        : groupId as String?;
    final resolvedGroupId = await _resolveGroupForType(
      newType,
      requestedGroupId,
    );

    final timestamp = _now;
    await (db.update(db.recurringRules)..where((t) => t.id.equals(id))).write(
      RecurringRulesCompanion(
        kind: Value(newType.key),
        amount: Value(newAmount),
        groupId: Value<String?>(resolvedGroupId),
        note: Value(newNote),
        mode: Value(newMode),
        reminderDaysBefore: Value<int?>(newReminder),
        endOn: Value<String?>(newEndOn),
        updatedAt: Value(timestamp),
      ),
    );
    return (await getRule(id))!;
  }

  /// Pauses or resumes a rule. Pausing sets `pausedAt` to now; resuming
  /// clears it. `updatedAt` is always refreshed.
  Future<void> setPaused(String id, bool paused) async {
    final existing = await getRule(id);
    if (existing == null) throw const LedgerException('ruleNotFound');
    final timestamp = _now;
    await (db.update(db.recurringRules)..where((t) => t.id.equals(id))).write(
      RecurringRulesCompanion(
        pausedAt: Value<DateTime?>(paused ? timestamp : null),
        updatedAt: Value(timestamp),
      ),
    );
  }

  /// Deletes a rule and its pending-review occurrences together with their
  /// `recurring_due` chat messages. Posted/skipped occurrences, posted ledger
  /// entries and receipt messages are kept (orphaned by `ruleId`). Deleting a
  /// missing rule is a no-op.
  Future<void> deleteRule(String id) async {
    await db.transaction(() async {
      final pending =
          await (db.select(db.recurringOccurrences)..where(
                (t) =>
                    t.ruleId.equals(id) &
                    t.status.equals(recurringStatusPendingReview),
              ))
              .get();
      final messageIds = <String>[
        for (final occurrence in pending)
          if (occurrence.chatMessageId != null &&
              occurrence.chatMessageId!.isNotEmpty)
            occurrence.chatMessageId!,
      ];
      if (messageIds.isNotEmpty) {
        await (db.delete(
          db.chatMessages,
        )..where((t) => t.id.isIn(messageIds))).go();
      }
      await (db.delete(db.recurringOccurrences)..where(
            (t) =>
                t.ruleId.equals(id) &
                t.status.equals(recurringStatusPendingReview),
          ))
          .go();
      await (db.delete(db.recurringRules)..where((t) => t.id.equals(id))).go();
    });
  }

  // -------------------------------------------------------------------------
  // Materialization
  // -------------------------------------------------------------------------

  /// Catch-up materialization for all active rules up to [asOf] (defaults to
  /// the service clock's today). Returns the number of newly created
  /// occurrences (auto-posted entries plus pending review cards).
  ///
  /// Idempotent: unique `(ruleId, dueOn)` plus per-due-date transactions make
  /// repeated calls safe. If an auto rule cannot post a due date (for example
  /// a fixed group without a period on that date), everything for that due
  /// date is rolled back, the rule is paused at its current `nextDueOn`, and
  /// processing continues with the next rule.
  Future<int> processDue({DateTime? asOf}) async {
    final stamp = _now;
    final today = dateOnly(asOf ?? stamp);
    final todayKey = dateKey(today);

    final rules =
        await (db.select(db.recurringRules)
              ..where((t) => t.pausedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm(expression: t.createdAt),
                (t) => OrderingTerm(expression: t.id),
              ]))
            .get();

    var created = 0;

    for (final rule in rules) {
      if (rule.mode != recurringModeAuto && rule.mode != recurringModeReview) {
        await _pauseRule(rule.id, stamp);
        continue;
      }
      if (rule.kind != 'expense' && rule.kind != 'income') {
        await _pauseRule(rule.id, stamp);
        continue;
      }
      if (rule.kind == 'expense' && !await _isGroupActive(rule.groupId)) {
        await _pauseRule(rule.id, stamp);
        continue;
      }
      if (!isDateKeyValid(rule.startOn) || !isDateKeyValid(rule.nextDueOn)) {
        continue;
      }
      if (rule.endOn != null && !isDateKeyValid(rule.endOn!)) {
        continue;
      }

      final frequency = recurrenceFrequencyFromKey(rule.frequency);
      final anchorDay = parseDateKey(rule.startOn).day;
      final dueDates = dueRecurrenceDates(
        nextDueOn: rule.nextDueOn,
        frequency: frequency,
        todayKey: todayKey,
        endOn: rule.endOn,
        anchorDay: anchorDay,
      );
      if (dueDates.isEmpty) continue;

      for (final dueOn in dueDates) {
        try {
          final wasCreated = await db.transaction(() async {
            final existing = await _occurrenceFor(rule.id, dueOn);
            if (existing != null) {
              // Recover an auto occurrence that was inserted as pending but
              // never got its ledger entry (for example from an older build
              // without the per-due-date transaction).
              if (existing.status == recurringStatusPendingReview &&
                  existing.entryId == null) {
                final snapshot = RecurringSnapshot.decode(existing.snapshot);
                if (snapshot != null && snapshot.mode == recurringModeAuto) {
                  await _postAutoOccurrence(
                    occurrenceId: existing.id,
                    snapshot: snapshot,
                    dueOn: existing.dueOn,
                    updatedAt: stamp,
                  );
                }
              }
              await _advanceRuleNextDue(
                ruleId: rule.id,
                dueOn: dueOn,
                frequency: frequency,
                anchorDay: anchorDay,
                endOn: rule.endOn,
                updatedAt: stamp,
              );
              return false;
            }

            final snapshot = RecurringSnapshot(
              mode: rule.mode,
              kind: rule.kind,
              amount: rule.amount,
              groupId: rule.kind == 'expense' ? rule.groupId : null,
              note: rule.note,
              dueOn: dueOn,
              frequency: recurrenceFrequencyKey(frequency),
            );

            if (rule.mode == recurringModeAuto) {
              final occurrenceId = _uuid.v4();
              await db
                  .into(db.recurringOccurrences)
                  .insert(
                    RecurringOccurrencesCompanion.insert(
                      id: occurrenceId,
                      ruleId: rule.id,
                      dueOn: dueOn,
                      status: recurringStatusPendingReview,
                      snapshot: Value(snapshot.encode()),
                      entryId: const Value<String?>(null),
                      chatMessageId: const Value<String?>(null),
                      createdAt: stamp,
                      updatedAt: stamp,
                    ),
                  );
              await _postAutoOccurrence(
                occurrenceId: occurrenceId,
                snapshot: snapshot,
                dueOn: dueOn,
                updatedAt: stamp,
              );
            } else {
              final occurrenceId = _uuid.v4();
              final payload = RecurringDuePayload.fromSnapshot(
                occurrenceId: occurrenceId,
                ruleId: rule.id,
                snapshot: snapshot,
              );
              final chatMessage = await ledger.appendBuddyMessage(
                kind: chatKindRecurringDue,
                payload: payload.encode(),
              );
              await db
                  .into(db.recurringOccurrences)
                  .insert(
                    RecurringOccurrencesCompanion.insert(
                      id: occurrenceId,
                      ruleId: rule.id,
                      dueOn: dueOn,
                      status: recurringStatusPendingReview,
                      snapshot: Value(snapshot.encode()),
                      entryId: const Value<String?>(null),
                      chatMessageId: Value<String?>(chatMessage.id),
                      createdAt: stamp,
                      updatedAt: stamp,
                    ),
                  );
            }

            await _advanceRuleNextDue(
              ruleId: rule.id,
              dueOn: dueOn,
              frequency: frequency,
              anchorDay: anchorDay,
              endOn: rule.endOn,
              updatedAt: stamp,
            );
            return true;
          });
          if (wasCreated) created++;
        } on LedgerException {
          // A bad rule must not abort processing of the other rules. The
          // failed due date was rolled back, so nextDueOn still points at it.
          await _pauseRule(rule.id, _now);
          break;
        }
      }
    }
    return created;
  }

  // -------------------------------------------------------------------------
  // Occurrence actions
  // -------------------------------------------------------------------------

  /// Confirms a pending occurrence: saves its ledger entry (dated `dueOn`
  /// with source `recurring`), converts its chat card into a receipt, and
  /// marks the occurrence posted. Fails with `groupArchived` (leaving the
  /// occurrence pending) when the snapshotted group has since been archived.
  Future<ReceiptItem> confirmOccurrence(String occurrenceId) async {
    final occurrence = await _getOccurrence(occurrenceId);
    if (occurrence == null) throw const LedgerException('occurrenceNotFound');
    if (occurrence.status != recurringStatusPendingReview) {
      throw const LedgerException('occurrenceNotPending');
    }

    final snapshot = RecurringSnapshot.decode(occurrence.snapshot);
    if (snapshot == null) {
      throw const LedgerException('invalidSnapshot');
    }
    final type = _requireEntryType(snapshot.kind);
    final isExpense = type == EntryType.expense;
    if (isExpense) {
      final groupId = snapshot.groupId;
      if (groupId == null || groupId.trim().isEmpty) {
        throw const LedgerException('groupNotFound');
      }
      final group = await ledger.getGroup(groupId);
      if (group == null) throw const LedgerException('groupNotFound');
      if (group.archivedAt != null) {
        throw const LedgerException('groupArchived');
      }
    }

    final draft = EntryDraft(
      id: _uuid.v4(),
      type: type,
      amount: snapshot.amount,
      occurredOn: occurrence.dueOn,
      groupId: isExpense ? snapshot.groupId : null,
      note: snapshot.note,
      source: entrySourceRecurring,
    );

    return db.transaction(() async {
      final receipts = await ledger.saveDrafts([draft]);
      final receipt = receipts.single;
      final timestamp = _now;
      final messageId = await _convertOrAppendReceiptMessage(
        messageId: occurrence.chatMessageId,
        receipt: receipt,
      );
      await (db.update(
        db.recurringOccurrences,
      )..where((t) => t.id.equals(occurrenceId))).write(
        RecurringOccurrencesCompanion(
          status: Value(recurringStatusPosted),
          entryId: Value<String?>(receipt.entryId),
          chatMessageId: Value<String?>(messageId),
          updatedAt: Value(timestamp),
        ),
      );
      return receipt;
    });
  }

  /// Skips a pending occurrence. No ledger entry is created; the occurrence
  /// becomes `skipped` and its `recurring_due` chat payload records the skip.
  Future<void> skipOccurrence(String occurrenceId) async {
    final occurrence = await _getOccurrence(occurrenceId);
    if (occurrence == null) throw const LedgerException('occurrenceNotFound');
    if (occurrence.status != recurringStatusPendingReview) {
      throw const LedgerException('occurrenceNotPending');
    }
    await db.transaction(() async {
      final timestamp = _now;
      await (db.update(
        db.recurringOccurrences,
      )..where((t) => t.id.equals(occurrenceId))).write(
        RecurringOccurrencesCompanion(
          status: Value(recurringStatusSkipped),
          updatedAt: Value(timestamp),
        ),
      );
      final messageId = occurrence.chatMessageId;
      if (messageId == null || messageId.isEmpty) return;
      final message = await (db.select(
        db.chatMessages,
      )..where((t) => t.id.equals(messageId))).getSingleOrNull();
      if (message == null) return;
      final RecurringDuePayload payload;
      final existingPayload = RecurringDuePayload.decode(message.payload);
      if (existingPayload != null) {
        payload = existingPayload.copyWith(status: recurringStatusSkipped);
      } else {
        final snapshot = RecurringSnapshot.decode(occurrence.snapshot);
        if (snapshot == null) return;
        payload = RecurringDuePayload.fromSnapshot(
          occurrenceId: occurrence.id,
          ruleId: occurrence.ruleId,
          snapshot: snapshot,
          status: recurringStatusSkipped,
        );
      }
      await ledger.updateChatMessagePayload(messageId, payload.encode());
    });
  }

  // -------------------------------------------------------------------------
  // Validation
  // -------------------------------------------------------------------------

  void _validateType(EntryType type) {
    if (type != EntryType.expense && type != EntryType.income) {
      throw const LedgerException('invalidRule', detail: 'typeInvalid');
    }
  }

  void _validateAmount(int amount) {
    if (amount < 1 || amount > _maxAmount) {
      throw const LedgerException('invalidDraft', detail: 'amountInvalid');
    }
  }

  void _validateFrequency(RecurrenceFrequency frequency) {
    if (frequency != RecurrenceFrequency.monthly &&
        frequency != RecurrenceFrequency.weekly) {
      throw const LedgerException('invalidFrequency');
    }
  }

  void _validateStartOn(String startOn) {
    if (!isDateKeyValid(startOn)) {
      throw const LedgerException('invalidStartOn');
    }
  }

  void _validateEndOn(String startOn, String? endOn) {
    if (endOn == null) return;
    if (!isDateKeyValid(endOn) || endOn.compareTo(startOn) < 0) {
      throw const LedgerException('invalidEndOn');
    }
  }

  void _validateMode(String mode) {
    if (mode != recurringModeAuto && mode != recurringModeReview) {
      throw const LedgerException('invalidMode');
    }
  }

  void _validateReminder(int? reminderDaysBefore) {
    if (reminderDaysBefore == null) return;
    if (reminderDaysBefore < 0 || reminderDaysBefore > _maxReminderDays) {
      throw const LedgerException('invalidReminder');
    }
  }

  EntryType _requireEntryType(String kind) {
    final type = entryTypeFromKey(kind);
    if (type == null || type.isDebt) {
      throw const LedgerException('invalidRule', detail: 'typeInvalid');
    }
    return type;
  }

  Future<String?> _resolveGroupForType(EntryType type, String? groupId) async {
    // Income is always global, regardless of what was passed in.
    if (type == EntryType.income) return null;
    if (groupId == null || groupId.trim().isEmpty) {
      throw const LedgerException('groupNotFound');
    }
    final group = await ledger.getGroup(groupId);
    if (group == null) throw const LedgerException('groupNotFound');
    if (group.archivedAt != null) throw const LedgerException('groupArchived');
    return groupId;
  }

  // -------------------------------------------------------------------------
  // Internal helpers
  // -------------------------------------------------------------------------

  Future<RecurringOccurrence?> _getOccurrence(String id) {
    return (db.select(
      db.recurringOccurrences,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<RecurringOccurrence?> _occurrenceFor(String ruleId, String dueOn) {
    return (db.select(db.recurringOccurrences)
          ..where((t) => t.ruleId.equals(ruleId) & t.dueOn.equals(dueOn)))
        .getSingleOrNull();
  }

  Future<bool> _isGroupActive(String? groupId) async {
    if (groupId == null || groupId.trim().isEmpty) return false;
    final group = await ledger.getGroup(groupId);
    return group != null && group.archivedAt == null;
  }

  Future<void> _pauseRule(String ruleId, DateTime timestamp) async {
    await (db.update(
      db.recurringRules,
    )..where((t) => t.id.equals(ruleId))).write(
      RecurringRulesCompanion(
        pausedAt: Value<DateTime?>(timestamp),
        updatedAt: Value(timestamp),
      ),
    );
  }

  Future<void> _advanceRuleNextDue({
    required String ruleId,
    required String dueOn,
    required RecurrenceFrequency frequency,
    required int anchorDay,
    required String? endOn,
    required DateTime updatedAt,
  }) async {
    final bounded = nextRecurrenceOn(
      dueOn,
      frequency,
      anchorDay: anchorDay,
      endOn: endOn,
    );
    // nextDueOn is non-null in the schema; once the schedule passes endOn,
    // keep moving forward so dueRecurrenceDates stops returning dates because
    // of the endOn bound.
    final next =
        bounded ?? nextRecurrenceOn(dueOn, frequency, anchorDay: anchorDay)!;
    await (db.update(
      db.recurringRules,
    )..where((t) => t.id.equals(ruleId))).write(
      RecurringRulesCompanion(
        nextDueOn: Value(next),
        updatedAt: Value(updatedAt),
      ),
    );
  }

  Future<void> _postAutoOccurrence({
    required String occurrenceId,
    required RecurringSnapshot snapshot,
    required String dueOn,
    required DateTime updatedAt,
  }) async {
    final type = _requireEntryType(snapshot.kind);
    final draft = EntryDraft(
      id: _uuid.v4(),
      type: type,
      amount: snapshot.amount,
      occurredOn: dueOn,
      groupId: type == EntryType.expense ? snapshot.groupId : null,
      note: snapshot.note,
      source: entrySourceRecurring,
    );
    final receipts = await ledger.saveDrafts([draft]);
    final receipt = receipts.single;
    final chatMessage = await ledger.appendBuddyMessage(
      kind: chatKindReceipt,
      payload: ChatReceiptPayload(items: [receipt]).encode(),
    );
    await (db.update(
      db.recurringOccurrences,
    )..where((t) => t.id.equals(occurrenceId))).write(
      RecurringOccurrencesCompanion(
        status: Value(recurringStatusPosted),
        entryId: Value<String?>(receipt.entryId),
        chatMessageId: Value<String?>(chatMessage.id),
        updatedAt: Value(updatedAt),
      ),
    );
  }

  /// Turns an existing pending-review chat card into a receipt while keeping
  /// its id, body, order key and createdAt. Appends a fresh receipt when the
  /// original message is missing.
  Future<String> _convertOrAppendReceiptMessage({
    required String? messageId,
    required ReceiptItem receipt,
  }) async {
    final encoded = ChatReceiptPayload(items: [receipt]).encode();
    if (messageId != null && messageId.isNotEmpty) {
      final existing = await (db.select(
        db.chatMessages,
      )..where((t) => t.id.equals(messageId))).getSingleOrNull();
      if (existing != null) {
        await ledger.updateChatMessageKind(
          messageId,
          chatKindReceipt,
          payload: encoded,
        );
        return messageId;
      }
    }
    final appended = await ledger.appendBuddyMessage(
      kind: chatKindReceipt,
      payload: encoded,
    );
    return appended.id;
  }
}
