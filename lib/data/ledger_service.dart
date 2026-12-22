import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/date_keys.dart';
import '../domain/models.dart';
import '../domain/parser.dart';
import '../domain/period_math.dart';
import 'database.dart';

const Uuid _uuid = Uuid();
const int _maxAmount = 999999999999; // Rp999,999,999,999 sanity cap

const String scheduleMonthly = 'monthly';
const String scheduleFixed = 'fixed';

const String chatKindDraft = 'draft';
const String chatKindReceipt = 'receipt';
const String chatKindParseError = 'parse_error';
const String chatKindText = 'text';

const String chatRoleUser = 'user';
const String chatRoleBuddy = 'buddy';

/// Everything that changes ledger state goes through this service:
/// seeding, periods, validation, saving, debts, chat persistence and backup.
class LedgerService {
  final AppDatabase db;
  final DateTime Function() _clock;

  LedgerService(this.db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  DateTime get now => _clock();
  String get todayKey => dateKey(now);

  // -------------------------------------------------------------------------
  // Seeding
  // -------------------------------------------------------------------------

  Future<void> ensureSeeded({String languageCode = 'id'}) async {
    if (await db.getSetting('seeded') == 'true') {
      await ensureMonthlyPeriods();
      return;
    }
    if (await db.countGroups() == 0) {
      final indo = languageCode == 'id';
      final starters = <_StarterGroup>[
        _StarterGroup(
          emoji: '',
          name: indo ? 'Makan' : 'Food',
          color: 0xFFF7D21A,
          aliases: const ['makan', 'food'],
        ),
        _StarterGroup(
          emoji: '',
          name: 'Transport',
          color: 0xFFC6DFEF,
          aliases: const ['transport', 'transportasi', 'ojek'],
        ),
        _StarterGroup(
          emoji: '',
          name: indo ? 'Kos' : 'Rent',
          color: 0xFFD4F1D8,
          aliases: const ['kos', 'kost', 'rent'],
        ),
        _StarterGroup(
          emoji: '',
          name: indo ? 'Belanja' : 'Shopping',
          color: 0xFFEFD4A3,
          aliases: const ['belanja', 'shopping'],
        ),
        _StarterGroup(
          emoji: '',
          name: indo ? 'Lainnya' : 'Misc',
          color: 0xFFE6E1D1,
          aliases: const ['lainnya', 'lain', 'misc', 'other'],
        ),
      ];
      // Created in reverse so the ascending sortOrder / descending display
      // yields Makan, Transport, Kos, Belanja, Lainnya from top to bottom.
      final starterAnchor = dateKey(DateTime(now.year, now.month, 1));
      for (final starter in starters.reversed) {
        await createGroup(
          name: starter.name,
          emoji: starter.emoji,
          colorValue: starter.color,
          scheduleType: scheduleMonthly,
          cycleStartDate: starterAnchor,
          aliases: starter.aliases,
        );
      }
    }
    await db.upsertSetting('seeded', 'true');
    await ensureMonthlyPeriods();
  }

  // -------------------------------------------------------------------------
  // Group CRUD
  // -------------------------------------------------------------------------

  Future<List<ExpenseGroup>> allGroups() {
    return (db.select(db.expenseGroups)
          ..orderBy([
            (t) => OrderingTerm(expression: t.sortOrder),
            (t) => OrderingTerm(expression: t.createdAt),
          ]))
        .get();
  }

  Future<ExpenseGroup?> getGroup(String id) {
    return (db.select(db.expenseGroups)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<GroupPeriod?> getPeriod(String id) {
    return (db.select(db.groupPeriods)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<List<ExpenseGroup>> _activeGroups() {
    return (db.select(db.expenseGroups)
          ..where((t) => t.archivedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
        .get();
  }

  String _cleanName(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  Set<String> _collectTerms(String name, Iterable<String> aliases) {
    final terms = <String>{};
    final nameTerm = normalizeAlias(name);
    if (nameTerm.isNotEmpty) terms.add(nameTerm);
    for (final alias in aliases) {
      final normalized = normalizeAlias(alias);
      if (normalized.isNotEmpty) terms.add(normalized);
    }
    if (terms.isEmpty) throw const LedgerException('nameRequired');
    return terms;
  }

  Future<void> _assertAliasesAvailable(
    Set<String> terms, {
    String? excludeGroupId,
  }) async {
    final existing = await db.select(db.groupAliases).get();
    for (final row in existing) {
      if (excludeGroupId != null && row.groupId == excludeGroupId) continue;
      if (terms.contains(row.alias)) {
        throw LedgerException('aliasConflict', detail: row.alias);
      }
    }
  }

  void _validateCycleStart(String? cycleStartDate) {
    if (cycleStartDate == null || !isDateKeyValid(cycleStartDate)) {
      throw const LedgerException('invalidCycleStart');
    }
    final year = parseDateKey(cycleStartDate).year;
    if (year < 1900 || year > 2200) {
      throw const LedgerException('invalidCycleStart');
    }
  }

  Future<ExpenseGroup> createGroup({
    required String name,
    required String emoji,
    required int colorValue,
    required String scheduleType,
    String? cycleStartDate,
    String? startDate,
    String? endDate,
    int? budgetAmount,
    List<String> aliases = const [],
  }) async {
    final cleanName = _cleanName(name);
    if (cleanName.isEmpty) throw const LedgerException('nameRequired');
    if (scheduleType != scheduleMonthly && scheduleType != scheduleFixed) {
      throw const LedgerException('invalidSchedule');
    }
    if (scheduleType == scheduleMonthly) {
      _validateCycleStart(cycleStartDate);
    } else {
      if (startDate == null ||
          endDate == null ||
          !isDateKeyValid(startDate) ||
          !isDateKeyValid(endDate) ||
          startDate.compareTo(endDate) > 0) {
        throw const LedgerException('invalidRange');
      }
    }
    _validateBudget(budgetAmount);

    final terms = _collectTerms(cleanName, aliases);
    await _assertAliasesAvailable(terms);

    final groupId = _uuid.v4();
    final timestamp = now;
    final sortOrder = await _nextSortOrder();

    await db.transaction(() async {
      await db.into(db.expenseGroups).insert(
            ExpenseGroupsCompanion.insert(
              id: groupId,
              name: cleanName,
              emoji: Value(emoji.trim()),
              colorValue: Value(colorValue),
              scheduleType: scheduleType,
              cycleStartDate: Value(
                scheduleType == scheduleMonthly ? cycleStartDate : null,
              ),
              sortOrder: Value(sortOrder),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
      for (final term in terms) {
        await db.into(db.groupAliases).insert(
              GroupAliasesCompanion.insert(
                id: _uuid.v4(),
                groupId: groupId,
                alias: term,
                createdAt: timestamp,
              ),
            );
      }
    });

    final group = (await getGroup(groupId))!;
    if (scheduleType == scheduleMonthly) {
      final anchor = parseDateKey(cycleStartDate!);
      final today = dateOnly(now);
      final initialDate = today.isBefore(anchor) ? anchor : today;
      final period = await ensurePeriodForDate(group, initialDate);
      if (budgetAmount != null) {
        await updatePeriod(period.id, budgetAmount: budgetAmount);
      }
    } else {
      await addFixedPeriod(
        groupId,
        startDate: startDate!,
        endDate: endDate!,
        budgetAmount: budgetAmount,
      );
    }
    return (await getGroup(groupId))!;
  }

  Future<int> _nextSortOrder() async {
    final rows = await db.select(db.expenseGroups).get();
    var max = -1;
    for (final row in rows) {
      if (row.sortOrder > max) max = row.sortOrder;
    }
    return max + 1;
  }

  Future<void> updateGroup(
    String groupId, {
    required String name,
    required String emoji,
    required int colorValue,
    List<String> aliases = const [],
  }) async {
    final group = await getGroup(groupId);
    if (group == null) throw const LedgerException('groupNotFound');
    final cleanName = _cleanName(name);
    if (cleanName.isEmpty) throw const LedgerException('nameRequired');
    final terms = _collectTerms(cleanName, aliases);
    await _assertAliasesAvailable(terms, excludeGroupId: groupId);
    final timestamp = now;

    await db.transaction(() async {
      await (db.update(db.expenseGroups)
            ..where((t) => t.id.equals(groupId)))
          .write(
        ExpenseGroupsCompanion(
          name: Value(cleanName),
          emoji: Value(emoji.trim()),
          colorValue: Value(colorValue),
          updatedAt: Value(timestamp),
        ),
      );
      await (db.delete(db.groupAliases)
            ..where((t) => t.groupId.equals(groupId)))
          .go();
      for (final term in terms) {
        await db.into(db.groupAliases).insert(
              GroupAliasesCompanion.insert(
                id: _uuid.v4(),
                groupId: groupId,
                alias: term,
                createdAt: timestamp,
              ),
            );
      }
    });
  }

  Future<void> setGroupArchived(String groupId, bool archived) async {
    await (db.update(db.expenseGroups)
          ..where((t) => t.id.equals(groupId)))
        .write(
      ExpenseGroupsCompanion(
        archivedAt: Value(archived ? now : null),
        updatedAt: Value(now),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Periods
  // -------------------------------------------------------------------------

  void _validateBudget(int? budget) {
    if (budget == null) return;
    if (budget <= 0 || budget > _maxAmount) {
      throw const LedgerException('invalidBudget');
    }
  }

  Future<List<GroupPeriod>> _periodsForGroup(String groupId) {
    return (db.select(db.groupPeriods)
          ..where((t) => t.groupId.equals(groupId))
          ..orderBy([(t) => OrderingTerm(expression: t.startDate)]))
        .get();
  }

  /// Finds an existing period covering [date], or creates the monthly cycle
  /// containing [date] using the group's cycle anchor. New monthly periods
  /// copy the previous period's budget (or null when there was none).
  Future<GroupPeriod> ensurePeriodForDate(
    ExpenseGroup group,
    DateTime date,
  ) async {
    final key = dateKey(date);
    final periods = await _periodsForGroup(group.id);
    for (final period in periods) {
      if (keyInRange(key, period.startDate, period.endDate)) return period;
    }
    if (group.scheduleType == scheduleFixed) {
      throw const LedgerException('noPeriodForDate');
    }

    final anchorKey = group.cycleStartDate;
    if (anchorKey == null || !isDateKeyValid(anchorKey)) {
      throw const LedgerException('noPeriodForDate');
    }
    final range = monthlyCycleRange(date, parseDateKey(anchorKey));
    if (range == null) {
      throw const LedgerException('noPeriodForDate');
    }
    final startKey = range.startKey;
    final endKey = range.endKey;

    for (final period in periods) {
      if (period.startDate == startKey) return period;
    }

    final previous = await (db.select(db.groupPeriods)
          ..where(
            (t) => t.groupId.equals(group.id) & t.startDate.isSmallerThanValue(startKey),
          )
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.startDate,
                  mode: OrderingMode.desc,
                ),
          ])
          ..limit(1))
        .getSingleOrNull();

    final timestamp = now;
    try {
      await db.into(db.groupPeriods).insert(
            GroupPeriodsCompanion.insert(
              id: _uuid.v4(),
              groupId: group.id,
              startDate: startKey,
              endDate: endKey,
              budgetAmount: Value(previous?.budgetAmount),
              isTransition: const Value(false),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
    } catch (_) {
      // A concurrent call may have created it; re-query before failing.
      final raced = await _findPeriodByStart(group.id, startKey);
      if (raced != null) return raced;
      rethrow;
    }
    return (await _findPeriodByStart(group.id, startKey))!;
  }

  Future<GroupPeriod?> _findPeriodByStart(String groupId, String startKey) {
    return (db.select(db.groupPeriods)
          ..where(
            (t) => t.groupId.equals(groupId) & t.startDate.equals(startKey),
          ))
        .getSingleOrNull();
  }

  Future<GroupPeriod?> findPeriodForDate(ExpenseGroup group, String dateKeyValue) async {
    if (!isDateKeyValid(dateKeyValue)) return null;
    try {
      return await ensurePeriodForDate(group, parseDateKey(dateKeyValue));
    } on LedgerException catch (error) {
      if (error.code == 'noPeriodForDate' || error.code == 'invalidCycleStart') {
        return null;
      }
      rethrow;
    }
  }

  Future<void> ensureMonthlyPeriods([DateTime? date]) async {
    final target = dateOnly(date ?? now);
    final groups = await _activeGroups();
    for (final group in groups) {
      if (group.scheduleType != scheduleMonthly) continue;
      final anchorKey = group.cycleStartDate;
      if (anchorKey == null || !isDateKeyValid(anchorKey)) continue;
      final anchor = parseDateKey(anchorKey);
      final ensureDate = target.isBefore(anchor) ? anchor : target;
      try {
        await ensurePeriodForDate(group, ensureDate);
      } on LedgerException catch (error) {
        if (error.code != 'noPeriodForDate') rethrow;
      }
    }
  }

  // -------------------------------------------------------------------------
  // Monthly cycle editing
  // -------------------------------------------------------------------------

  /// Computes what changing a monthly group's cycle anchor would do, without
  /// mutating the database. Used by the cycle sheet preview before saving.
  Future<CycleChangePreview> previewMonthlyCycleChange(
    String groupId,
    String cycleStartDate,
  ) async {
    final group = await getGroup(groupId);
    if (group == null) throw const LedgerException('groupNotFound');
    if (group.scheduleType != scheduleMonthly) {
      throw const LedgerException('notMonthlyGroup');
    }
    _validateCycleStart(cycleStartDate);
    final newAnchor = parseDateKey(cycleStartDate);
    final periods = await _periodsForGroup(groupId);
    final entries = await (db.select(db.ledgerEntries)
          ..where(
            (t) => t.groupId.equals(groupId) & t.deletedAt.isNull(),
          ))
        .get();

    final immediate =
        periods.isEmpty || (periods.length == 1 && entries.isEmpty);
    if (immediate) {
      final previews = previewMonthlyCycles(newAnchor, now, count: 3);
      return CycleChangePreview(
        immediate: true,
        cycleStartDate: cycleStartDate,
        latestExisting: null,
        transition: null,
        newPeriods: previews,
        copiedBudget: periods.isEmpty ? null : periods.first.budgetAmount,
      );
    }

    periods.sort((a, b) {
      final byEnd = b.endDate.compareTo(a.endDate);
      if (byEnd != 0) return byEnd;
      return b.startDate.compareTo(a.startDate);
    });
    final latest = periods.first;
    final latestEnd = parseDateKey(latest.endDate);
    final nextDay = addDays(latestEnd, 1);
    final firstStart = nextCycleOccurrenceOnOrAfter(newAnchor, nextDay);

    final newPeriods = <PeriodRange>[];
    var cursor = firstStart;
    for (var i = 0; i < 3; i++) {
      final range = monthlyCycleRange(cursor, newAnchor);
      if (range == null) break;
      newPeriods.add(range);
      cursor = addDays(parseDateKey(range.endKey), 1);
    }

    final transition = firstStart.isAfter(nextDay)
        ? PeriodRange(nextDay, addDays(firstStart, -1))
        : null;
    return CycleChangePreview(
      immediate: false,
      cycleStartDate: cycleStartDate,
      latestExisting: PeriodRange(
        parseDateKey(latest.startDate),
        parseDateKey(latest.endDate),
      ),
      transition: transition,
      newPeriods: newPeriods,
      copiedBudget: latest.budgetAmount,
    );
  }

  /// Applies a monthly cycle change.
  ///
  /// First-period-only groups with no entries are re-dated immediately.
  /// Every other group keeps all existing periods untouched; the new cycle
  /// starts after the latest existing period, with a transition period when
  /// the first new occurrence does not land on the very next day.
  Future<void> updateMonthlyCycle(
    String groupId,
    String cycleStartDate,
  ) async {
    final group = await getGroup(groupId);
    if (group == null) throw const LedgerException('groupNotFound');
    if (group.scheduleType != scheduleMonthly) {
      throw const LedgerException('notMonthlyGroup');
    }
    _validateCycleStart(cycleStartDate);
    if (group.cycleStartDate == cycleStartDate) {
      // Saving the same anchor is a no-op; do not eagerly create the next
      // period, which would shift where a later cycle change takes effect.
      try {
        await ensurePeriodForDate(group, dateOnly(now));
      } on LedgerException catch (error) {
        if (error.code != 'noPeriodForDate') rethrow;
      }
      return;
    }
    final preview = await previewMonthlyCycleChange(groupId, cycleStartDate);
    final timestamp = now;
    await db.transaction(() async {
      await (db.update(db.expenseGroups)
            ..where((t) => t.id.equals(groupId)))
          .write(
        ExpenseGroupsCompanion(
          cycleStartDate: Value(cycleStartDate),
          updatedAt: Value(timestamp),
        ),
      );

      if (preview.immediate) {
        await (db.delete(db.groupPeriods)
              ..where((t) => t.groupId.equals(groupId)))
            .go();
        final range = preview.newPeriods.first;
        await db.into(db.groupPeriods).insert(
              GroupPeriodsCompanion.insert(
                id: _uuid.v4(),
                groupId: groupId,
                startDate: range.startKey,
                endDate: range.endKey,
                budgetAmount: Value(preview.copiedBudget),
                isTransition: const Value(false),
                createdAt: timestamp,
                updatedAt: timestamp,
              ),
            );
      } else {
        if (preview.transition != null) {
          final bridge = preview.transition!;
          await db.into(db.groupPeriods).insert(
                GroupPeriodsCompanion.insert(
                  id: _uuid.v4(),
                  groupId: groupId,
                  startDate: bridge.startKey,
                  endDate: bridge.endKey,
                  budgetAmount: Value(preview.copiedBudget),
                  isTransition: const Value(true),
                  createdAt: timestamp,
                  updatedAt: timestamp,
                ),
              );
        }
        final first = preview.newPeriods.first;
        final existing = await _findPeriodByStart(groupId, first.startKey);
        if (existing == null) {
          await db.into(db.groupPeriods).insert(
                GroupPeriodsCompanion.insert(
                  id: _uuid.v4(),
                  groupId: groupId,
                  startDate: first.startKey,
                  endDate: first.endKey,
                  budgetAmount: Value(preview.copiedBudget),
                  isTransition: const Value(false),
                  createdAt: timestamp,
                  updatedAt: timestamp,
                ),
              );
        }
      }

      final updated = await getGroup(groupId);
      if (updated != null) {
        try {
          await ensurePeriodForDate(updated, dateOnly(now));
        } on LedgerException catch (error) {
          if (error.code != 'noPeriodForDate') rethrow;
        }
      }
    });
  }

  Future<GroupPeriod> addFixedPeriod(
    String groupId, {
    required String startDate,
    required String endDate,
    int? budgetAmount,
  }) async {
    final group = await getGroup(groupId);
    if (group == null) throw const LedgerException('groupNotFound');
    if (group.scheduleType != scheduleFixed) {
      throw const LedgerException('notFixedGroup');
    }
    if (!isDateKeyValid(startDate) ||
        !isDateKeyValid(endDate) ||
        startDate.compareTo(endDate) > 0) {
      throw const LedgerException('invalidRange');
    }
    _validateBudget(budgetAmount);
    await _assertNoOverlap(
      groupId: groupId,
      startDate: startDate,
      endDate: endDate,
    );
    final timestamp = now;
    final id = _uuid.v4();
    await db.into(db.groupPeriods).insert(
          GroupPeriodsCompanion.insert(
            id: id,
            groupId: groupId,
            startDate: startDate,
            endDate: endDate,
            budgetAmount: Value(budgetAmount),
            createdAt: timestamp,
            updatedAt: timestamp,
          ),
        );
    return (await getPeriod(id))!;
  }

  Future<void> _assertNoOverlap({
    required String groupId,
    required String startDate,
    required String endDate,
    String? excludePeriodId,
  }) async {
    final periods = await (db.select(db.groupPeriods)
          ..where((t) => t.groupId.equals(groupId)))
        .get();
    for (final period in periods) {
      if (excludePeriodId != null && period.id == excludePeriodId) continue;
      if (periodsOverlap(
        startDate,
        endDate,
        period.startDate,
        period.endDate,
      )) {
        throw const LedgerException('periodOverlap');
      }
    }
  }

  /// Updates dates and/or budget on a period. Dates are checked against
  /// existing transactions so no entry can end up outside its period.
  Future<void> updatePeriod(
    String periodId, {
    String? startDate,
    String? endDate,
    required int? budgetAmount,
  }) async {
    final period = await getPeriod(periodId);
    if (period == null) throw const LedgerException('periodNotFound');
    final newStart = startDate ?? period.startDate;
    final newEnd = endDate ?? period.endDate;
    if (!isDateKeyValid(newStart) ||
        !isDateKeyValid(newEnd) ||
        newStart.compareTo(newEnd) > 0) {
      throw const LedgerException('invalidRange');
    }
    _validateBudget(budgetAmount);
    await _assertNoOverlap(
      groupId: period.groupId,
      startDate: newStart,
      endDate: newEnd,
      excludePeriodId: period.id,
    );

    final entries = await (db.select(db.ledgerEntries)
          ..where(
            (t) => t.periodId.equals(period.id) & t.deletedAt.isNull(),
          ))
        .get();
    for (final entry in entries) {
      if (!keyInRange(entry.occurredOn, newStart, newEnd)) {
        throw const LedgerException('entriesOutsideRange');
      }
    }

    await (db.update(db.groupPeriods)
          ..where((t) => t.id.equals(periodId)))
        .write(
      GroupPeriodsCompanion(
        startDate: Value(newStart),
        endDate: Value(newEnd),
        budgetAmount: Value(budgetAmount),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deletePeriod(String periodId) async {
    final period = await getPeriod(periodId);
    if (period == null) throw const LedgerException('periodNotFound');
    final entries = await (db.select(db.ledgerEntries)
          ..where((t) => t.periodId.equals(periodId) & t.deletedAt.isNull()))
        .get();
    if (entries.isNotEmpty) {
      throw const LedgerException('periodHasEntries');
    }
    await (db.delete(db.groupPeriods)..where((t) => t.id.equals(periodId)))
        .go();
  }

  // -------------------------------------------------------------------------
  // Draft validation
  // -------------------------------------------------------------------------

  Future<ValidatedDraft> validateDraft(EntryDraft draft) async {
    final issues = <DraftIssue>[];
    if (!isDateKeyValid(draft.occurredOn)) {
      issues.add(const DraftIssue(DraftIssueCode.invalidDate));
    }
    final amountOk = draft.amount > 0 && draft.amount <= _maxAmount;
    if (!amountOk) {
      issues.add(const DraftIssue(DraftIssueCode.amountInvalid));
    }

    ExpenseGroup? group;
    GroupPeriod? period;

    switch (draft.type) {
      case EntryType.expense:
        if (draft.groupId == null || draft.groupId!.isEmpty) {
          issues.add(const DraftIssue(DraftIssueCode.groupMissing));
        } else {
          group = await getGroup(draft.groupId!);
          if (group == null) {
            issues.add(const DraftIssue(DraftIssueCode.groupNotFound));
          } else if (isDateKeyValid(draft.occurredOn)) {
            try {
              period = await ensurePeriodForDate(
                group,
                parseDateKey(draft.occurredOn),
              );
            } on LedgerException catch (error) {
              if (error.code == 'noPeriodForDate') {
                issues.add(const DraftIssue(DraftIssueCode.periodMissing));
              } else {
                rethrow;
              }
            }
          }
        }
        if (draft.debtDirection != null) {
          if (draft.debtDirection != DebtKeys.iOwe &&
              draft.debtDirection != DebtKeys.owedToMe) {
            issues.add(const DraftIssue(DraftIssueCode.debtLinkInvalid));
          } else if ((draft.personName ?? '').trim().isEmpty) {
            issues.add(const DraftIssue(DraftIssueCode.personMissing));
          }
        }
      case EntryType.income:
        break;
      case EntryType.debtBorrow:
      case EntryType.debtLend:
        if ((draft.personName ?? '').trim().isEmpty) {
          issues.add(const DraftIssue(DraftIssueCode.personMissing));
        }
      case EntryType.debtRepay:
      case EntryType.debtCollect:
        final name = (draft.personName ?? '').trim();
        if (name.isEmpty) {
          issues.add(const DraftIssue(DraftIssueCode.personMissing));
        } else {
          final direction = draft.type == EntryType.debtRepay
              ? DebtKeys.iOwe
              : DebtKeys.owedToMe;
          final debt = await _findDebtByName(name, direction);
          if (debt == null) {
            issues.add(const DraftIssue(DraftIssueCode.debtNotFound));
          } else {
            final balance = await _debtBalance(debt.id);
            if (balance <= 0) {
              issues.add(const DraftIssue(DraftIssueCode.debtNotFound));
            } else if (amountOk && draft.amount > balance) {
              issues.add(
                DraftIssue(DraftIssueCode.overpay, detail: '$balance'),
              );
            }
          }
        }
    }

    return ValidatedDraft(
      draft: draft,
      groupName: group?.name,
      groupEmoji: group?.emoji,
      groupColorValue: group?.colorValue,
      periodId: period?.id,
      periodStart: period?.startDate,
      periodEnd: period?.endDate,
      issues: issues,
    );
  }

  Future<List<ValidatedDraft>> validateDrafts(List<EntryDraft> drafts) async {
    final result = <ValidatedDraft>[];
    for (final draft in drafts) {
      result.add(await validateDraft(draft));
    }
    return result;
  }

  // -------------------------------------------------------------------------
  // Saving drafts
  // -------------------------------------------------------------------------

  /// Validates and saves all [drafts] atomically. Returns one receipt snapshot
  /// per saved record, in the same order as [drafts].
  Future<List<ReceiptItem>> saveDrafts(
    List<EntryDraft> drafts, {
    String? sourceChatId,
  }) async {
    if (drafts.isEmpty) return const [];
    return db.transaction(() async {
      final saved = <_SavedDraft>[];
      for (final draft in drafts) {
        final validated = await validateDraft(draft);
        if (!validated.isValid) {
          throw LedgerException(
            'invalidDraft',
            detail: validated.issues.first.code.name,
          );
        }
        final ref = await _saveDraftInsideTx(
          draft,
          validated,
          sourceChatId: sourceChatId,
        );
        saved.add(ref);
      }

      final receipts = <ReceiptItem>[];
      for (final ref in saved) {
        receipts.add(await _buildReceipt(ref));
      }
      return receipts;
    });
  }

  Future<_SavedDraft> _saveDraftInsideTx(
    EntryDraft draft,
    ValidatedDraft validated, {
    String? sourceChatId,
  }) async {
    final timestamp = now;
    if (draft.type == EntryType.expense || draft.type == EntryType.income) {
      final entryId = _uuid.v4();
      await db.into(db.ledgerEntries).insert(
            LedgerEntriesCompanion.insert(
              id: entryId,
              kind: draft.type == EntryType.expense ? 'expense' : 'income',
              amount: draft.amount,
              groupId: Value(draft.type == EntryType.expense
                  ? validated.draft.groupId
                  : null),
              periodId: Value(draft.type == EntryType.expense
                  ? validated.periodId
                  : null),
              occurredOn: draft.occurredOn,
              note: Value(draft.note.trim()),
              source: Value(draft.source),
              sourceChatId: Value(sourceChatId),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
      Person? linkedPerson;
      final debtDirection =
          draft.type == EntryType.expense && draft.hasDebtLink
              ? draft.debtDirection
              : null;
      if (debtDirection != null) {
        linkedPerson = await _createLinkedDebtOpening(
          expenseId: entryId,
          direction: debtDirection,
          personName: draft.personName ?? '',
          amount: draft.amount,
          occurredOn: draft.occurredOn,
          note: draft.note,
          timestamp: timestamp,
        );
      }
      return _SavedDraft(
        draft: draft,
        entryId: entryId,
        groupName: validated.groupName,
        groupEmoji: validated.groupEmoji,
        periodId: validated.periodId,
        periodStart: validated.periodStart,
        periodEnd: validated.periodEnd,
        personName: linkedPerson?.name,
        debtDirection: debtDirection,
      );
    }

    final direction = switch (draft.type) {
      EntryType.debtBorrow || EntryType.debtRepay => DebtKeys.iOwe,
      _ => DebtKeys.owedToMe,
    };
    final kind = switch (draft.type) {
      EntryType.debtBorrow => DebtKeys.borrow,
      EntryType.debtRepay => DebtKeys.repay,
      EntryType.debtLend => DebtKeys.lend,
      _ => DebtKeys.collect,
    };
    final person = await _getOrCreatePerson(draft.personName ?? '');
    final debt = await _getOrCreateDebt(
      person: person,
      direction: direction,
      openedOn: draft.occurredOn,
    );
    if (kind == DebtKeys.repay || kind == DebtKeys.collect) {
      final balance = await _debtBalance(debt.id);
      if (draft.amount > balance) {
        throw const LedgerException('overpay');
      }
    }
    final orderKey = await _nextDebtOrderKey();
    await db.into(db.debtLedgerEntries).insert(
          DebtLedgerEntriesCompanion.insert(
            id: _uuid.v4(),
            kind: kind,
            debtId: debt.id,
            amount: draft.amount,
            occurredOn: draft.occurredOn,
            note: Value(draft.note.trim()),
            orderKey: Value(orderKey),
            createdAt: timestamp,
          ),
        );
    return _SavedDraft(
      draft: draft,
      personName: person.name,
      debtId: debt.id,
    );
  }

  Future<int> _nextDebtOrderKey() async {
    final last = await (db.select(db.debtLedgerEntries)
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.orderKey,
                  mode: OrderingMode.desc,
                ),
          ])
          ..limit(1))
        .getSingleOrNull();
    return (last?.orderKey ?? 0) + 1;
  }

  Future<void> _pruneEmptyDebt(String debtId) async {
    final remaining = await (db.select(db.debtLedgerEntries)
          ..where((t) => t.debtId.equals(debtId))
          ..limit(1))
        .getSingleOrNull();
    if (remaining == null) {
      await (db.delete(db.debts)..where((t) => t.id.equals(debtId))).go();
    }
  }

  /// Creates the opening debt ledger entry for an expense marked as a debt.
  /// Returns the resolved person so receipts can carry the pretty name.
  Future<Person> _createLinkedDebtOpening({
    required String expenseId,
    required String direction,
    required String personName,
    required int amount,
    required String occurredOn,
    required String note,
    required DateTime timestamp,
  }) async {
    final person = await _getOrCreatePerson(personName);
    final debt = await _getOrCreateDebt(
      person: person,
      direction: direction,
      openedOn: occurredOn,
    );
    final kind =
        direction == DebtKeys.iOwe ? DebtKeys.borrow : DebtKeys.lend;
    final orderKey = await _nextDebtOrderKey();
    await db.into(db.debtLedgerEntries).insert(
          DebtLedgerEntriesCompanion.insert(
            id: _uuid.v4(),
            kind: kind,
            debtId: debt.id,
            amount: amount,
            occurredOn: occurredOn,
            note: Value(note.trim()),
            expenseId: Value(expenseId),
            orderKey: Value(orderKey),
            createdAt: timestamp,
          ),
        );
    return person;
  }

  Future<DebtLedgerEntry?> _linkedDebtOpening(String expenseId) {
    return (db.select(db.debtLedgerEntries)
          ..where((t) => t.expenseId.equals(expenseId))
          ..orderBy([(t) => OrderingTerm(expression: t.createdAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<int> _paidAmountForOpening(DebtLedgerEntry opening) async {
    final entries = await (db.select(db.debtLedgerEntries)
          ..where((t) => t.debtId.equals(opening.debtId)))
        .get();
    return allocateDebtPayments(entries)[opening.id] ?? 0;
  }

  Future<ReceiptItem> _buildReceipt(_SavedDraft saved) async {
    final draft = saved.draft;
    if (draft.type == EntryType.expense) {
      final period =
          saved.periodId == null ? null : await getPeriod(saved.periodId!);
      final spent = saved.periodId == null
          ? null
          : await _periodSpent(saved.periodId!);
      return ReceiptItem(
        type: draft.type,
        amount: draft.amount,
        occurredOn: draft.occurredOn,
        note: draft.note.trim(),
        groupName: saved.groupName,
        groupEmoji: saved.groupEmoji,
        personName: saved.personName,
        entryId: saved.entryId,
        debtDirection: saved.debtDirection,
        budgetAmount: period?.budgetAmount,
        periodSpent: spent,
        periodStart: saved.periodStart,
        periodEnd: saved.periodEnd,
      );
    }
    if (draft.type == EntryType.income) {
      return ReceiptItem(
        type: draft.type,
        amount: draft.amount,
        occurredOn: draft.occurredOn,
        note: draft.note.trim(),
      );
    }
    return ReceiptItem(
      type: draft.type,
      amount: draft.amount,
      occurredOn: draft.occurredOn,
      note: draft.note.trim(),
      personName: saved.personName,
      balanceAfter: saved.debtId == null ? null : await _debtBalance(saved.debtId!),
    );
  }

  Future<int> _periodSpent(String periodId) async {
    final entries = await (db.select(db.ledgerEntries)
          ..where(
            (t) =>
                t.periodId.equals(periodId) &
                t.kind.equals('expense') &
                t.deletedAt.isNull(),
          ))
        .get();
    return entries.fold<int>(0, (sum, entry) => sum + entry.amount);
  }

  // -------------------------------------------------------------------------
  // Editing and deleting ledger entries
  // -------------------------------------------------------------------------

  Future<void> updateLedgerEntry(String entryId, EntryDraft draft) async {
    final existing = await (db.select(db.ledgerEntries)
          ..where((t) => t.id.equals(entryId)))
        .getSingleOrNull();
    if (existing == null) throw const LedgerException('entryNotFound');
    if (!draft.type.isExpense && !draft.type.isIncome) {
      throw const LedgerException('typeChangeUnsupported');
    }
    if ((existing.kind == 'expense') != draft.type.isExpense) {
      throw const LedgerException('typeChangeUnsupported');
    }
    final validated = await validateDraft(draft);
    if (!validated.isValid) {
      throw LedgerException(
        'invalidDraft',
        detail: validated.issues.first.code.name,
      );
    }

    final isExpense = draft.type.isExpense;
    final newDirection =
        isExpense && draft.hasDebtLink ? draft.debtDirection : null;
    final linked = isExpense ? await _linkedDebtOpening(entryId) : null;
    final locked =
        linked != null && (await _paidAmountForOpening(linked)) > 0;

    if (locked) {
      final existingDirection = linked.kind == DebtKeys.borrow
          ? DebtKeys.iOwe
          : DebtKeys.owedToMe;
      final linkedDebt = await (db.select(db.debts)
            ..where((t) => t.id.equals(linked.debtId)))
          .getSingleOrNull();
      final linkedPerson = linkedDebt == null
          ? null
          : await (db.select(db.people)
                ..where((t) => t.id.equals(linkedDebt.personId)))
              .getSingleOrNull();
      final personChanged = newDirection != null &&
          normalizeAlias(draft.personName ?? '') !=
              linkedPerson?.normalizedName;
      final lockedChanged = draft.amount != existing.amount ||
          draft.occurredOn != existing.occurredOn ||
          newDirection != existingDirection ||
          personChanged;
      if (lockedChanged) {
        throw const LedgerException('linkedDebtPaid');
      }
    }

    final timestamp = now;
    await db.transaction(() async {
      await (db.update(db.ledgerEntries)
            ..where((t) => t.id.equals(entryId)))
          .write(
        LedgerEntriesCompanion(
          amount: Value(draft.amount),
          groupId: Value(isExpense ? draft.groupId : null),
          periodId: Value(isExpense ? validated.periodId : null),
          occurredOn: Value(draft.occurredOn),
          note: Value(draft.note.trim()),
          updatedAt: Value(timestamp),
        ),
      );
      if (!isExpense) return;

      if (newDirection == null) {
        if (linked != null) {
          // paid == 0 here, otherwise the lock check above threw.
          await (db.delete(db.debtLedgerEntries)
                ..where((t) => t.id.equals(linked.id)))
              .go();
          await _pruneEmptyDebt(linked.debtId);
        }
        return;
      }

      final newKind =
          newDirection == DebtKeys.iOwe ? DebtKeys.borrow : DebtKeys.lend;
      if (linked != null) {
        final linkedDebt = await (db.select(db.debts)
              ..where((t) => t.id.equals(linked.debtId)))
            .getSingleOrNull();
        final linkedPerson = linkedDebt == null
            ? null
            : await (db.select(db.people)
                  ..where((t) => t.id.equals(linkedDebt.personId)))
                .getSingleOrNull();
        final personName = _prettyName(draft.personName ?? '');
        final samePerson = linkedPerson != null &&
            linkedPerson.normalizedName == normalizeAlias(personName);
        if (samePerson && linked.kind == newKind) {
          await (db.update(db.debtLedgerEntries)
                ..where((t) => t.id.equals(linked.id)))
              .write(
            DebtLedgerEntriesCompanion(
              amount: Value(draft.amount),
              occurredOn: Value(draft.occurredOn),
              note: Value(draft.note.trim()),
            ),
          );
        } else {
          await (db.delete(db.debtLedgerEntries)
                ..where((t) => t.id.equals(linked.id)))
              .go();
          await _pruneEmptyDebt(linked.debtId);
          await _createLinkedDebtOpening(
            expenseId: entryId,
            direction: newDirection,
            personName: personName,
            amount: draft.amount,
            occurredOn: draft.occurredOn,
            note: draft.note,
            timestamp: timestamp,
          );
        }
      } else {
        await _createLinkedDebtOpening(
          expenseId: entryId,
          direction: newDirection,
          personName: draft.personName ?? '',
          amount: draft.amount,
          occurredOn: draft.occurredOn,
          note: draft.note,
          timestamp: timestamp,
        );
      }
    });
  }

  Future<void> deleteLedgerEntry(String entryId) async {
    final linked = await _linkedDebtOpening(entryId);
    if (linked != null) {
      final paid = await _paidAmountForOpening(linked);
      if (paid > 0) throw const LedgerException('linkedDebtPaid');
    }
    final timestamp = now;
    await db.transaction(() async {
      if (linked != null) {
        await (db.delete(db.debtLedgerEntries)
              ..where((t) => t.id.equals(linked.id)))
            .go();
        await _pruneEmptyDebt(linked.debtId);
      }
      await (db.update(db.ledgerEntries)
            ..where((t) => t.id.equals(entryId)))
          .write(
        LedgerEntriesCompanion(
          deletedAt: Value(timestamp),
          updatedAt: Value(timestamp),
        ),
      );
    });
  }

  // -------------------------------------------------------------------------
  // People and debts
  // -------------------------------------------------------------------------

  String _prettyName(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  Future<Person?> findPersonByName(String rawName) async {
    final normalized = normalizeAlias(rawName);
    if (normalized.isEmpty) return null;
    return (db.select(db.people)
          ..where((t) => t.normalizedName.equals(normalized)))
        .getSingleOrNull();
  }

  Future<Person> _getOrCreatePerson(String rawName) async {
    final pretty = _prettyName(rawName);
    final normalized = normalizeAlias(rawName);
    if (normalized.isEmpty) throw const LedgerException('personRequired');
    final existing = await findPersonByName(rawName);
    if (existing != null) return existing;
    final id = _uuid.v4();
    final timestamp = now;
    await db.into(db.people).insert(
          PeopleCompanion.insert(
            id: id,
            name: pretty,
            normalizedName: normalized,
            createdAt: timestamp,
          ),
        );
    return (db.select(db.people)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<Debt?> _findDebtByName(String rawName, String direction) async {
    final person = await findPersonByName(rawName);
    if (person == null) return null;
    return (db.select(db.debts)
          ..where(
            (t) => t.personId.equals(person.id) & t.direction.equals(direction),
          ))
        .getSingleOrNull();
  }

  Future<Debt> _getOrCreateDebt({
    required Person person,
    required String direction,
    required String openedOn,
    String note = '',
  }) async {
    final existing = await (db.select(db.debts)
          ..where(
            (t) => t.personId.equals(person.id) & t.direction.equals(direction),
          ))
        .getSingleOrNull();
    if (existing != null) return existing;
    final id = _uuid.v4();
    final timestamp = now;
    await db.into(db.debts).insert(
          DebtsCompanion.insert(
            id: id,
            personId: person.id,
            direction: direction,
            openedOn: openedOn,
            note: Value(note.trim()),
            createdAt: timestamp,
            updatedAt: timestamp,
          ),
        );
    return (db.select(db.debts)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<int> _debtBalance(String debtId) async {
    final entries = await (db.select(db.debtLedgerEntries)
          ..where((t) => t.debtId.equals(debtId)))
        .get();
    return computeDebtBalance(entries);
  }

  /// Deletes a debt ledger entry only if the balance stays non-negative.
  Future<void> deleteDebtEntry(String entryId) async {
    final entry = await (db.select(db.debtLedgerEntries)
          ..where((t) => t.id.equals(entryId)))
        .getSingleOrNull();
    if (entry == null) throw const LedgerException('debtEntryNotFound');
    final entries = await (db.select(db.debtLedgerEntries)
          ..where((t) => t.debtId.equals(entry.debtId)))
        .get();
    if (entry.expenseId != null &&
        (allocateDebtPayments(entries)[entry.id] ?? 0) > 0) {
      throw const LedgerException('linkedDebtPaid');
    }
    final balance = computeDebtBalance(entries);
    final delta = debtEntryDelta(entry);
    if (balance - delta < 0) {
      throw const LedgerException('wouldNegativeBalance');
    }
    await db.transaction(() async {
      await (db.delete(db.debtLedgerEntries)
            ..where((t) => t.id.equals(entryId)))
          .go();
      await _pruneEmptyDebt(entry.debtId);
    });
  }

  // -------------------------------------------------------------------------
  // Chat persistence
  // -------------------------------------------------------------------------

  Future<ChatMessage> appendUserMessage(String text) {
    return _insertChatMessage(
      role: chatRoleUser,
      kind: chatKindText,
      body: text,
      payload: null,
    );
  }

  Future<ChatMessage> appendBuddyMessage({
    required String kind,
    String body = '',
    String? payload,
  }) {
    return _insertChatMessage(
      role: chatRoleBuddy,
      kind: kind,
      body: body,
      payload: payload,
    );
  }

  Future<ChatMessage> _insertChatMessage({
    required String role,
    required String kind,
    required String body,
    required String? payload,
  }) async {
    // Ensure monotonically increasing timestamps even on fast machines.
    var created = now;
    final last = await (db.select(db.chatMessages)
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          ])
          ..limit(1))
        .getSingleOrNull();
    if (last != null && !created.isAfter(last.createdAt)) {
      created = last.createdAt.add(const Duration(microseconds: 1));
    }
    final id = _uuid.v4();
    await db.into(db.chatMessages).insert(
          ChatMessagesCompanion.insert(
            id: id,
            role: role,
            kind: kind,
            body: Value(body),
            payload: Value(payload),
            createdAt: created,
          ),
        );
    return (db.select(db.chatMessages)..where((t) => t.id.equals(id)))
        .getSingle();
  }

  Future<void> updateChatMessagePayload(String messageId, String payload) async {
    await (db.update(db.chatMessages)..where((t) => t.id.equals(messageId)))
        .write(ChatMessagesCompanion(payload: Value(payload)));
  }

  Future<void> updateChatMessageKind(
    String messageId,
    String kind, {
    String? body,
    String? payload,
  }) async {
    await (db.update(db.chatMessages)..where((t) => t.id.equals(messageId)))
        .write(
      ChatMessagesCompanion(
        kind: Value(kind),
        body: body == null ? const Value.absent() : Value(body),
        payload: payload == null ? const Value.absent() : Value(payload),
      ),
    );
  }

  Future<void> deleteChatMessage(String messageId) async {
    await (db.delete(db.chatMessages)..where((t) => t.id.equals(messageId)))
        .go();
  }

  // -------------------------------------------------------------------------
  // Settings
  // -------------------------------------------------------------------------

  Future<void> setLanguageCode(String? code) async {
    if (code == null || code.isEmpty) {
      await (db.delete(db.appSettings)..where((t) => t.key.equals('language')))
          .go();
    } else {
      await db.upsertSetting('language', code);
    }
  }

  // -------------------------------------------------------------------------
  // Backup / export / restore
  // -------------------------------------------------------------------------

  Future<String> exportBackupJson() async {
    final groups = await db.select(db.expenseGroups).get();
    final aliases = await db.select(db.groupAliases).get();
    final periods = await db.select(db.groupPeriods).get();
    final entries = await db.select(db.ledgerEntries).get();
    final people = await db.select(db.people).get();
    final debts = await db.select(db.debts).get();
    final debtEntries = await db.select(db.debtLedgerEntries).get();
    final chats = await db.select(db.chatMessages).get();
    final settings = await db.select(db.appSettings).get();

    final data = <String, dynamic>{
      'app': 'broke_buddy',
      'version': 3,
      'exportedAt': now.toUtc().toIso8601String(),
      'groups': [
        for (final g in groups)
          {
            'id': g.id,
            'name': g.name,
            'emoji': g.emoji,
            'colorValue': g.colorValue,
            'scheduleType': g.scheduleType,
            'cycleStartDate': g.cycleStartDate,
            'sortOrder': g.sortOrder,
            'archivedAt': g.archivedAt?.toIso8601String(),
            'createdAt': g.createdAt.toIso8601String(),
            'updatedAt': g.updatedAt.toIso8601String(),
          },
      ],
      'aliases': [
        for (final a in aliases)
          {
            'id': a.id,
            'groupId': a.groupId,
            'alias': a.alias,
            'createdAt': a.createdAt.toIso8601String(),
          },
      ],
      'periods': [
        for (final p in periods)
          {
            'id': p.id,
            'groupId': p.groupId,
            'startDate': p.startDate,
            'endDate': p.endDate,
            'budgetAmount': p.budgetAmount,
            'isTransition': p.isTransition,
            'createdAt': p.createdAt.toIso8601String(),
            'updatedAt': p.updatedAt.toIso8601String(),
          },
      ],
      'ledgerEntries': [
        for (final e in entries)
          {
            'id': e.id,
            'kind': e.kind,
            'amount': e.amount,
            'groupId': e.groupId,
            'periodId': e.periodId,
            'occurredOn': e.occurredOn,
            'note': e.note,
            'source': e.source,
            'sourceChatId': e.sourceChatId,
            'createdAt': e.createdAt.toIso8601String(),
            'updatedAt': e.updatedAt.toIso8601String(),
            'deletedAt': e.deletedAt?.toIso8601String(),
          },
      ],
      'people': [
        for (final p in people)
          {
            'id': p.id,
            'name': p.name,
            'normalizedName': p.normalizedName,
            'createdAt': p.createdAt.toIso8601String(),
          },
      ],
      'debts': [
        for (final d in debts)
          {
            'id': d.id,
            'personId': d.personId,
            'direction': d.direction,
            'openedOn': d.openedOn,
            'note': d.note,
            'createdAt': d.createdAt.toIso8601String(),
            'updatedAt': d.updatedAt.toIso8601String(),
          },
      ],
      'debtEntries': [
        for (final e in debtEntries)
          {
            'id': e.id,
            'kind': e.kind,
            'debtId': e.debtId,
            'amount': e.amount,
            'occurredOn': e.occurredOn,
            'note': e.note,
            'expenseId': e.expenseId,
            'orderKey': e.orderKey,
            'createdAt': e.createdAt.toIso8601String(),
          },
      ],
      'chatMessages': [
        for (final m in chats)
          {
            'id': m.id,
            'role': m.role,
            'kind': m.kind,
            'body': m.body,
            'payload': m.payload,
            'createdAt': m.createdAt.toIso8601String(),
          },
      ],
      'settings': [
        for (final s in settings) {'key': s.key, 'value': s.value},
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  Future<String> exportCsv() async {
    final entries = await (db.select(db.ledgerEntries)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.occurredOn)]))
        .get();
    final groups = {for (final g in await db.select(db.expenseGroups).get()) g.id: g};
    final buffer = StringBuffer('date,type,group,amount,note,source\n');
    String esc(String value) => '"${value.replaceAll('"', '""')}"';
    for (final entry in entries) {
      final group = entry.groupId == null ? null : groups[entry.groupId];
      buffer.writeln([
        entry.occurredOn,
        entry.kind,
        esc(group?.name ?? ''),
        entry.amount,
        esc(entry.note),
        entry.source,
      ].join(','));
    }
    return buffer.toString();
  }

  Future<void> restoreBackupJson(String raw) async {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const LedgerException('backupInvalid');
    }
    final version = decoded is Map ? decoded['version'] : null;
    if (decoded is! Map<String, dynamic> ||
        decoded['app'] != 'broke_buddy' ||
        (version != 2 && version != 3)) {
      throw const LedgerException('backupInvalid');
    }

    List<Map<String, dynamic>> list(String key) {
      final value = decoded[key];
      if (value == null) return const [];
      if (value is! List) throw const LedgerException('backupInvalid');
      return value.map((item) {
        if (item is! Map) throw const LedgerException('backupInvalid');
        return Map<String, dynamic>.from(item);
      }).toList();
    }

    try {
      final groups = list('groups');
      final aliases = list('aliases');
      final periods = list('periods');
      final entries = list('ledgerEntries');
      final people = list('people');
      final debts = list('debts');
      final debtEntries = list('debtEntries');
      final chats = list('chatMessages');
      final settings = list('settings');

      await db.transaction(() async {
        await db.deleteAllData();

        for (final g in groups) {
          await db.into(db.expenseGroups).insert(
                ExpenseGroupsCompanion.insert(
                  id: g['id'] as String,
                  name: g['name'] as String,
                  emoji: Value(g['emoji'] as String? ?? ''),
                  colorValue: Value((g['colorValue'] as num?)?.toInt() ?? 0xFF2F6B4F),
                  scheduleType: g['scheduleType'] as String,
                  cycleStartDate: Value(g['cycleStartDate'] as String?),
                  sortOrder: Value((g['sortOrder'] as num?)?.toInt() ?? 0),
                  archivedAt: Value(_dt(g['archivedAt'])),
                  createdAt: _dt(g['createdAt']) ?? now,
                  updatedAt: _dt(g['updatedAt']) ?? now,
                ),
              );
        }
        for (final a in aliases) {
          await db.into(db.groupAliases).insert(
                GroupAliasesCompanion.insert(
                  id: a['id'] as String,
                  groupId: a['groupId'] as String,
                  alias: a['alias'] as String,
                  createdAt: _dt(a['createdAt']) ?? now,
                ),
              );
        }
        for (final p in periods) {
          await db.into(db.groupPeriods).insert(
                GroupPeriodsCompanion.insert(
                  id: p['id'] as String,
                  groupId: p['groupId'] as String,
                  startDate: p['startDate'] as String,
                  endDate: p['endDate'] as String,
                  budgetAmount: Value((p['budgetAmount'] as num?)?.toInt()),
                  isTransition: Value(p['isTransition'] as bool? ?? false),
                  createdAt: _dt(p['createdAt']) ?? now,
                  updatedAt: _dt(p['updatedAt']) ?? now,
                ),
              );
        }
        for (final e in entries) {
          await db.into(db.ledgerEntries).insert(
                LedgerEntriesCompanion.insert(
                  id: e['id'] as String,
                  kind: e['kind'] as String,
                  amount: (e['amount'] as num).toInt(),
                  groupId: Value(e['groupId'] as String?),
                  periodId: Value(e['periodId'] as String?),
                  occurredOn: e['occurredOn'] as String,
                  note: Value(e['note'] as String? ?? ''),
                  source: Value(e['source'] as String? ?? 'form'),
                  sourceChatId: Value(e['sourceChatId'] as String?),
                  createdAt: _dt(e['createdAt']) ?? now,
                  updatedAt: _dt(e['updatedAt']) ?? now,
                  deletedAt: Value(_dt(e['deletedAt'])),
                ),
              );
        }
        for (final p in people) {
          await db.into(db.people).insert(
                PeopleCompanion.insert(
                  id: p['id'] as String,
                  name: p['name'] as String,
                  normalizedName: p['normalizedName'] as String,
                  createdAt: _dt(p['createdAt']) ?? now,
                ),
              );
        }
        for (final d in debts) {
          await db.into(db.debts).insert(
                DebtsCompanion.insert(
                  id: d['id'] as String,
                  personId: d['personId'] as String,
                  direction: d['direction'] as String,
                  openedOn: d['openedOn'] as String,
                  note: Value(d['note'] as String? ?? ''),
                  createdAt: _dt(d['createdAt']) ?? now,
                  updatedAt: _dt(d['updatedAt']) ?? now,
                ),
              );
        }
        for (final e in debtEntries) {
          await db.into(db.debtLedgerEntries).insert(
                DebtLedgerEntriesCompanion.insert(
                  id: e['id'] as String,
                  kind: e['kind'] as String,
                  debtId: e['debtId'] as String,
                  amount: (e['amount'] as num).toInt(),
                  occurredOn: e['occurredOn'] as String,
                  note: Value(e['note'] as String? ?? ''),
                  expenseId: Value(e['expenseId'] as String?),
                  orderKey: Value((e['orderKey'] as num?)?.toInt() ?? 0),
                  createdAt: _dt(e['createdAt']) ?? now,
                ),
              );
        }
        for (final m in chats) {
          await db.into(db.chatMessages).insert(
                ChatMessagesCompanion.insert(
                  id: m['id'] as String,
                  role: m['role'] as String,
                  kind: m['kind'] as String,
                  body: Value(m['body'] as String? ?? ''),
                  payload: Value(m['payload'] as String?),
                  createdAt: _dt(m['createdAt']) ?? now,
                ),
              );
        }
        for (final s in settings) {
          await db.into(db.appSettings).insert(
                AppSettingsCompanion.insert(
                  key: s['key'] as String,
                  value: s['value'] as String,
                ),
              );
        }
        final seeded = await db.getSetting('seeded');
        if (seeded != 'true') {
          await db.upsertSetting('seeded', 'true');
        }
      });
    } on LedgerException {
      rethrow;
    } catch (_) {
      throw const LedgerException('backupInvalid');
    }
    await ensureMonthlyPeriods();
  }

  DateTime? _dt(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}

/// Signed balance of one debt ledger. Increase kinds add, settlement kinds
/// subtract, so `i_owe` and `owed_to_me` ledgers share the same math.
int computeDebtBalance(Iterable<DebtLedgerEntry> entries) {
  var balance = 0;
  for (final entry in entries) {
    balance += debtEntryDelta(entry);
  }
  return balance;
}

int debtEntryDelta(DebtLedgerEntry entry) {
  return switch (entry.kind) {
    DebtKeys.borrow || DebtKeys.lend => entry.amount,
    _ => -entry.amount,
  };
}

int _compareDebtEntries(DebtLedgerEntry a, DebtLedgerEntry b) {
  final byDate = a.occurredOn.compareTo(b.occurredOn);
  if (byDate != 0) return byDate;
  final byOrder = a.orderKey.compareTo(b.orderKey);
  if (byOrder != 0) return byOrder;
  final byCreated = a.createdAt.compareTo(b.createdAt);
  if (byCreated != 0) return byCreated;
  return a.id.compareTo(b.id);
}

/// Allocates settlement entries (`repay`/`collect`) to opening entries
/// (`borrow`/`lend`) oldest-first, per debt account. Returns a map of opening
/// entry id -> paid amount. Entries may cover multiple debts.
Map<String, int> allocateDebtPayments(Iterable<DebtLedgerEntry> entries) {
  final byDebt = <String, List<DebtLedgerEntry>>{};
  for (final entry in entries) {
    byDebt.putIfAbsent(entry.debtId, () => []).add(entry);
  }
  final paid = <String, int>{};
  for (final debtEntries in byDebt.values) {
    final openings = debtEntries
        .where((e) => debtEntryDelta(e) > 0)
        .toList()
      ..sort(_compareDebtEntries);
    final settlements = debtEntries
        .where((e) => debtEntryDelta(e) < 0)
        .toList()
      ..sort(_compareDebtEntries);
    var settlementIndex = 0;
    var settlementLeft =
        settlements.isEmpty ? 0 : -debtEntryDelta(settlements.first);
    for (final opening in openings) {
      var remaining = opening.amount;
      while (remaining > 0 && settlementIndex < settlements.length) {
        final take = remaining < settlementLeft ? remaining : settlementLeft;
        paid[opening.id] = (paid[opening.id] ?? 0) + take;
        remaining -= take;
        settlementLeft -= take;
        if (settlementLeft == 0) {
          settlementIndex++;
          if (settlementIndex < settlements.length) {
            settlementLeft = -debtEntryDelta(settlements[settlementIndex]);
          }
        }
      }
    }
  }
  return paid;
}

/// Builds the live linked-debt status for every expense that has an opening
/// debt ledger entry tagged with its `expenseId`.
Map<String, ExpenseDebtStatus> buildExpenseDebtStatuses({
  required Iterable<DebtLedgerEntry> debtEntries,
  required Iterable<Debt> debts,
  required Iterable<Person> people,
}) {
  final entryList = debtEntries.toList(growable: false);
  final paid = allocateDebtPayments(entryList);
  final debtsById = {for (final debt in debts) debt.id: debt};
  final peopleById = {for (final person in people) person.id: person};
  final statuses = <String, ExpenseDebtStatus>{};
  for (final entry in entryList) {
    final expenseId = entry.expenseId;
    if (expenseId == null || debtEntryDelta(entry) <= 0) continue;
    final debt = debtsById[entry.debtId];
    if (debt == null) continue;
    final person = peopleById[debt.personId];
    if (person == null) continue;
    statuses[expenseId] = ExpenseDebtStatus(
      expenseId: expenseId,
      debtId: debt.id,
      personName: person.name,
      direction: debt.direction,
      total: entry.amount,
      paid: paid[entry.id] ?? 0,
    );
  }
  return statuses;
}

class _StarterGroup {
  final String emoji;
  final String name;
  final int color;
  final List<String> aliases;

  const _StarterGroup({
    required this.emoji,
    required this.name,
    required this.color,
    required this.aliases,
  });
}

class _SavedDraft {
  final EntryDraft draft;
  final String? entryId;
  final String? groupName;
  final String? groupEmoji;
  final String? periodId;
  final String? periodStart;
  final String? periodEnd;
  final String? personName;
  final String? debtId;
  final String? debtDirection;

  const _SavedDraft({
    required this.draft,
    this.entryId,
    this.groupName,
    this.groupEmoji,
    this.periodId,
    this.periodStart,
    this.periodEnd,
    this.personName,
    this.debtId,
    this.debtDirection,
  });
}
