import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/date_keys.dart';
import '../domain/appearance.dart';
import '../domain/chat_payload.dart';
import '../domain/debt_plan_math.dart';
import '../domain/filter_state.dart';
import '../domain/group_icons.dart';
import '../domain/models.dart';
import '../domain/parser.dart';
import '../domain/period_math.dart';
import 'attachment_store.dart';
import 'database.dart';

const Uuid _uuid = Uuid();
const int _maxAmount = 999999999999; // Rp999,999,999,999 sanity cap

const String scheduleMonthly = 'monthly';
const String scheduleFixed = 'fixed';

const String chatKindDraft = 'draft';
const String chatKindReceipt = 'receipt';
const String chatKindParseError = 'parse_error';
const String chatKindText = 'text';

const String entrySourceWidget = 'widget';

const String chatRoleUser = 'user';
const String chatRoleBuddy = 'buddy';

/// Everything that changes ledger state goes through this service:
/// seeding, periods, validation, saving, debts, chat persistence and backup.
class LedgerService {
  final AppDatabase db;
  final AttachmentStore? attachments;
  final DateTime Function() _clock;

  LedgerService(this.db, {DateTime Function()? clock, this.attachments})
      : _clock = clock ?? DateTime.now;

  DateTime get now => _clock();
  String get todayKey => dateKey(now);

  // -------------------------------------------------------------------------
  // Seeding
  // -------------------------------------------------------------------------

  Future<void> ensureSeeded({String languageCode = 'id'}) async {
    if (await db.getSetting('seeded') == 'true') {
      await _ensureStarterCycleMigration();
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
          iconKey: starterIconFood,
          aliases: const ['makan', 'food'],
        ),
        _StarterGroup(
          emoji: '',
          name: 'Transport',
          color: 0xFFC6DFEF,
          iconKey: starterIconTransport,
          aliases: const ['transport', 'transportasi', 'ojek'],
        ),
        _StarterGroup(
          emoji: '',
          name: indo ? 'Kos' : 'Rent',
          color: 0xFFD4F1D8,
          iconKey: starterIconHome,
          aliases: const ['kos', 'kost', 'rent'],
        ),
        _StarterGroup(
          emoji: '',
          name: indo ? 'Belanja' : 'Shopping',
          color: 0xFFEFD4A3,
          iconKey: starterIconShopping,
          aliases: const ['belanja', 'shopping'],
        ),
        _StarterGroup(
          emoji: '',
          name: indo ? 'Lainnya' : 'Misc',
          color: 0xFFE6E1D1,
          iconKey: starterIconMisc,
          aliases: const ['lainnya', 'lain', 'misc', 'other'],
        ),
      ];
      // Created in reverse so the ascending sortOrder / descending display
      // yields Makan, Transport, Kos, Belanja, Lainnya from top to bottom.
      final starterAnchor = dateKey(
        mostRecentMonthlyAnchor(now, defaultCycleStartDay),
      );
      for (final starter in starters.reversed) {
        await createGroup(
          name: starter.name,
          emoji: starter.emoji,
          colorValue: starter.color,
          iconKey: starter.iconKey,
          scheduleType: scheduleMonthly,
          cycleStartDate: starterAnchor,
          aliases: starter.aliases,
        );
      }
      await db.upsertSetting('starter_cycle_25', 'true');
    }
    await db.upsertSetting('seeded', 'true');
    await _ensureStarterCycleMigration();
    await ensureMonthlyPeriods();
  }

  /// One-time migration moving untouched starter groups from day 1 to the
  /// default day-25 cycle. User-customised groups are left alone.
  Future<void> _ensureStarterCycleMigration() async {
    if (await db.getSetting('starter_cycle_25') == 'true') return;
    final anchorKey = dateKey(
      mostRecentMonthlyAnchor(now, defaultCycleStartDay),
    );
    final groups = await db.select(db.expenseGroups).get();
    final aliases = await db.select(db.groupAliases).get();
    final termsByGroup = <String, Set<String>>{};
    for (final alias in aliases) {
      termsByGroup.putIfAbsent(alias.groupId, () => {}).add(alias.alias);
    }
    for (final group in groups) {
      if (group.scheduleType != scheduleMonthly) continue;
      final key = group.cycleStartDate;
      if (key == null || !isDateKeyValid(key)) continue;
      if (parseDateKey(key).day != 1) continue;
      final terms = termsByGroup[group.id];
      if (terms == null) continue;
      final isStarter = _starterAliasSets.any(
        (set) => set.length == terms.length && set.containsAll(terms),
      );
      if (!isStarter) continue;
      try {
        await updateMonthlyCycle(group.id, anchorKey);
      } on LedgerException {
        // Leave the group untouched if a safe cycle change is not possible.
      }
    }
    await db.upsertSetting('starter_cycle_25', 'true');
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
    // Legacy backups may restore a group without canonical alias rows; its
    // display name still must stay reserved for that group.
    final groups = await db.select(db.expenseGroups).get();
    for (final group in groups) {
      if (excludeGroupId != null && group.id == excludeGroupId) continue;
      final nameTerm = normalizeAlias(group.name);
      if (nameTerm.isNotEmpty && terms.contains(nameTerm)) {
        throw LedgerException('aliasConflict', detail: nameTerm);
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
    String? iconKey,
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
              iconKey: Value(_cleanIconKey(iconKey)),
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

  String? _cleanIconKey(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return groupIconAsset(trimmed) == null ? null : trimmed;
  }

  Future<void> updateGroup(
    String groupId, {
    required String name,
    required String emoji,
    required int colorValue,
    String? iconKey,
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
          iconKey: Value(_cleanIconKey(iconKey)),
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

  /// Replaces extra group aliases while keeping the group name, schedule, icon,
  /// color, and archived state untouched. Uses the same normalization and
  /// collision rules as [createGroup] and [updateGroup].
  Future<void> setGroupAliases(String groupId, List<String> aliases) async {
    final group = await getGroup(groupId);
    if (group == null) throw const LedgerException('groupNotFound');
    final terms = _collectTerms(group.name, aliases);
    await _assertAliasesAvailable(terms, excludeGroupId: groupId);
    final timestamp = now;
    await db.transaction(() async {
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
      await (db.update(db.expenseGroups)
            ..where((t) => t.id.equals(groupId)))
          .write(ExpenseGroupsCompanion(updatedAt: Value(timestamp)));
    });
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
      groupIconKey: group?.iconKey,
      groupColorValue: group?.colorValue,
      periodId: period?.id,
      periodStart: period?.startDate,
      periodEnd: period?.endDate,
      issues: issues,
    );
  }

  /// Saves an expense/income created from the Android home-screen widget and
  /// appends the matching receipt card to Chat.
  Future<ReceiptItem> saveWidgetQuickAdd({
    required EntryType type,
    required int amount,
    String? groupId,
  }) async {
    if (type != EntryType.expense && type != EntryType.income) {
      throw const LedgerException('invalidDraft');
    }
    if (amount <= 0 || amount > _maxAmount) {
      throw const LedgerException('invalidDraft', detail: 'amountInvalid');
    }
    final draft = EntryDraft(
      id: _uuid.v4(),
      type: type,
      amount: amount,
      occurredOn: todayKey,
      groupId: type == EntryType.expense ? groupId : null,
      note: '',
      source: entrySourceWidget,
    );
    final receipts = await saveDrafts([draft]);
    final receipt = receipts.single;
    await appendBuddyMessage(
      kind: chatKindReceipt,
      payload: ChatReceiptPayload(items: [receipt]).encode(),
    );
    return receipt;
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
      if (draft.type == EntryType.expense && draft.attachments.isNotEmpty) {
        await _upsertEntryAttachments(
          entryId: entryId,
          attachments: draft.attachments,
          timestamp: timestamp,
        );
      }
      return _SavedDraft(
        draft: draft,
        entryId: entryId,
        groupName: validated.groupName,
        groupEmoji: validated.groupEmoji,
        groupIconKey: validated.groupIconKey,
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
    int? balanceBefore;
    if (kind == DebtKeys.repay || kind == DebtKeys.collect) {
      balanceBefore = await _debtBalance(debt.id);
      if (draft.amount > balanceBefore) {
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
    if ((kind == DebtKeys.repay || kind == DebtKeys.collect) &&
        debt.dueOn != null &&
        debt.installmentAmount != null) {
      final remaining = balanceBefore! - draft.amount;
      final nextDue = advanceDebtDueOn(
        dueOn: debt.dueOn!,
        installmentAmount: debt.installmentAmount,
        remainingAfter: remaining,
        paidAmount: draft.amount,
        settledOn: draft.occurredOn,
      );
      if (nextDue != debt.dueOn) {
        await (db.update(db.debts)..where((t) => t.id.equals(debt.id))).write(
          DebtsCompanion(dueOn: Value(nextDue), updatedAt: Value(timestamp)),
        );
      }
    }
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
        groupIconKey: saved.groupIconKey,
        personName: saved.personName,
        entryId: saved.entryId,
        debtDirection: saved.debtDirection,
        source: draft.source,
        attachments: draft.attachments,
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
        entryId: saved.entryId,
        source: draft.source,
      );
    }
    return ReceiptItem(
      type: draft.type,
      amount: draft.amount,
      occurredOn: draft.occurredOn,
      note: draft.note.trim(),
      personName: saved.personName,
      source: draft.source,
      balanceAfter: saved.debtId == null ? null : await _debtBalance(saved.debtId!),
    );
  }

  Future<void> _upsertEntryAttachments({
    required String entryId,
    required List<AttachmentInfo> attachments,
    required DateTime timestamp,
  }) async {
    for (final attachment in attachments) {
      final existing = await (db.select(db.entryAttachments)
            ..where((t) => t.id.equals(attachment.id)))
          .getSingleOrNull();
      if (existing != null) continue;
      await db.into(db.entryAttachments).insert(
            EntryAttachmentsCompanion.insert(
              id: attachment.id,
              entryId: entryId,
              fileName: attachment.fileName,
              relativePath: attachment.relativePath,
              mimeType: Value(attachment.mimeType),
              sizeBytes: attachment.sizeBytes,
              width: Value(attachment.width),
              height: Value(attachment.height),
              createdAt: timestamp,
            ),
          );
    }
  }

  Future<void> _syncEntryAttachments({
    required String entryId,
    required List<AttachmentInfo> attachments,
    required DateTime timestamp,
  }) async {
    final existing = await (db.select(db.entryAttachments)
          ..where((t) => t.entryId.equals(entryId)))
        .get();
    final keepIds = {for (final attachment in attachments) attachment.id};
    final existingIds = {for (final row in existing) row.id};
    for (final row in existing) {
      if (!keepIds.contains(row.id)) {
        await (db.delete(db.entryAttachments)
              ..where((t) => t.id.equals(row.id)))
            .go();
      }
    }
    final newOnes = [
      for (final attachment in attachments)
        if (!existingIds.contains(attachment.id)) attachment,
    ];
    if (newOnes.isNotEmpty) {
      await _upsertEntryAttachments(
        entryId: entryId,
        attachments: newOnes,
        timestamp: timestamp,
      );
    }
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
          !(await _inputResolvesToPerson(
            draft.personName ?? '',
            linkedPerson,
          ));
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
      await _syncEntryAttachments(
        entryId: entryId,
        attachments: draft.attachments,
        timestamp: timestamp,
      );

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
        final samePerson = await _inputResolvesToPerson(
          personName,
          linkedPerson,
        );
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
      final existingSnapshot = await (db.select(db.trashSnapshots)
            ..where((t) => t.entryId.equals(entryId)))
          .getSingleOrNull();
      String? linkedDebtJson;
      if (linked != null) {
        final debt = await (db.select(db.debts)
              ..where((t) => t.id.equals(linked.debtId)))
            .getSingleOrNull();
        final person = debt == null
            ? null
            : await (db.select(db.people)
                  ..where((t) => t.id.equals(debt.personId)))
                .getSingleOrNull();
        if (debt != null && person != null) {
          linkedDebtJson = _encodeLinkedDebtSnapshot(
            debt: debt,
            person: person,
            opening: linked,
          );
        }
        await (db.delete(db.debtLedgerEntries)
              ..where((t) => t.id.equals(linked.id)))
            .go();
        await _pruneEmptyDebt(linked.debtId);
      }
      // Keep a previously captured linked-debt snapshot if a soft-deleted
      // entry is deleted again (the opening was already removed).
      linkedDebtJson ??= existingSnapshot?.linkedDebtJson;
      await db.into(db.trashSnapshots).insertOnConflictUpdate(
            TrashSnapshotsCompanion.insert(
              entryId: entryId,
              linkedDebtJson: Value(linkedDebtJson),
              createdAt: timestamp,
            ),
          );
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

  String _encodeLinkedDebtSnapshot({
    required Debt debt,
    required Person person,
    required DebtLedgerEntry opening,
  }) {
    return jsonEncode({
      'debt': {
        'id': debt.id,
        'personId': debt.personId,
        'direction': debt.direction,
        'openedOn': debt.openedOn,
        'note': debt.note,
        'dueOn': debt.dueOn,
        'installmentAmount': debt.installmentAmount,
        'reminderDaysBefore': debt.reminderDaysBefore,
        'createdAt': debt.createdAt.toIso8601String(),
        'updatedAt': debt.updatedAt.toIso8601String(),
      },
      'person': {
        'id': person.id,
        'name': person.name,
        'normalizedName': person.normalizedName,
        'createdAt': person.createdAt.toIso8601String(),
      },
      'opening': {
        'id': opening.id,
        'kind': opening.kind,
        'debtId': opening.debtId,
        'amount': opening.amount,
        'occurredOn': opening.occurredOn,
        'note': opening.note,
        'expenseId': opening.expenseId,
        'orderKey': opening.orderKey,
        'createdAt': opening.createdAt.toIso8601String(),
      },
    });
  }

  Future<void> restoreLedgerEntry(String entryId) async {
    final timestamp = now;
    await db.transaction(() async {
      final entry = await (db.select(db.ledgerEntries)
            ..where((t) => t.id.equals(entryId)))
          .getSingleOrNull();
      if (entry == null) throw const LedgerException('entryNotFound');
      if (entry.deletedAt == null) {
        throw const LedgerException('entryNotDeleted');
      }

      var resolvedPeriodId = entry.periodId;
      if (entry.kind == 'expense' && entry.groupId != null) {
        final group = await getGroup(entry.groupId!);
        if (group == null) throw const LedgerException('groupNotFound');
        if (group.archivedAt != null) {
          throw const LedgerException('groupArchived');
        }

        GroupPeriod? resolved;
        final currentPeriodId = entry.periodId;
        if (currentPeriodId != null) {
          final current = await getPeriod(currentPeriodId);
          if (current != null &&
              current.groupId == group.id &&
              keyInRange(
                entry.occurredOn,
                current.startDate,
                current.endDate,
              )) {
            resolved = current;
          }
        }
        if (resolved == null) {
          final periods = await _periodsForGroup(group.id);
          for (final period in periods) {
            if (keyInRange(
              entry.occurredOn,
              period.startDate,
              period.endDate,
            )) {
              resolved = period;
              break;
            }
          }
        }
        if (resolved == null) {
          if (group.scheduleType == scheduleMonthly) {
            try {
              resolved = await ensurePeriodForDate(
                group,
                parseDateKey(entry.occurredOn),
              );
            } on LedgerException catch (error) {
              if (error.code == 'noPeriodForDate' ||
                  error.code == 'invalidCycleStart') {
                throw const LedgerException('periodMissing');
              }
              rethrow;
            }
          } else {
            throw const LedgerException('periodMissing');
          }
        }
        resolvedPeriodId = resolved.id;
      }

      await (db.update(db.ledgerEntries)
            ..where((t) => t.id.equals(entryId)))
          .write(
        LedgerEntriesCompanion(
          periodId: Value(resolvedPeriodId),
          deletedAt: const Value(null),
          updatedAt: Value(timestamp),
        ),
      );

      final snapshot = await (db.select(db.trashSnapshots)
            ..where((t) => t.entryId.equals(entryId)))
          .getSingleOrNull();
      final linkedJson = snapshot?.linkedDebtJson;
      if (linkedJson != null && linkedJson.isNotEmpty) {
        await _restoreLinkedDebtSnapshot(
          entryId: entryId,
          raw: linkedJson,
          timestamp: timestamp,
        );
      }
      await (db.delete(db.trashSnapshots)
            ..where((t) => t.entryId.equals(entryId)))
          .go();
    });
  }

  Future<void> _restoreLinkedDebtSnapshot({
    required String entryId,
    required String raw,
    required DateTime timestamp,
  }) async {
    final existingOpening = await _linkedDebtOpening(entryId);
    if (existingOpening != null) return;

    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    final map = Map<String, dynamic>.from(decoded);
    final rawDebt = map['debt'];
    final rawPerson = map['person'];
    final rawOpening = map['opening'];
    if (rawDebt is! Map || rawPerson is! Map || rawOpening is! Map) return;
    final debtMap = Map<String, dynamic>.from(rawDebt);
    final personMap = Map<String, dynamic>.from(rawPerson);
    final openingMap = Map<String, dynamic>.from(rawOpening);

    final personId = personMap['id'] as String?;
    final personName = personMap['name'] as String? ?? '';
    final normalizedName =
        personMap['normalizedName'] as String? ?? normalizeAlias(personName);
    if (normalizedName.isEmpty) {
      throw const LedgerException('personRequired');
    }

    Person? resolvedPerson;
    if (personId != null && personId.isNotEmpty) {
      resolvedPerson = await (db.select(db.people)
            ..where((t) => t.id.equals(personId)))
          .getSingleOrNull();
    }
    resolvedPerson ??= await (db.select(db.people)
          ..where((t) => t.normalizedName.equals(normalizedName)))
        .getSingleOrNull();
    if (resolvedPerson == null) {
      final insertId =
          personId != null && personId.isNotEmpty ? personId : _uuid.v4();
      try {
        await db.into(db.people).insert(
              PeopleCompanion.insert(
                id: insertId,
                name: personName.isEmpty ? normalizedName : personName,
                normalizedName: normalizedName,
                createdAt: _dt(personMap['createdAt']) ?? timestamp,
              ),
            );
        resolvedPerson = await (db.select(db.people)
              ..where((t) => t.id.equals(insertId)))
            .getSingleOrNull();
      } catch (_) {
        resolvedPerson = await (db.select(db.people)
              ..where((t) => t.normalizedName.equals(normalizedName)))
            .getSingleOrNull();
        if (resolvedPerson == null) rethrow;
      }
    }
    final personRow = resolvedPerson;
    if (personRow == null) {
      throw const LedgerException('personRequired');
    }

    final direction = debtMap['direction'] as String? ??
        (openingMap['kind'] == DebtKeys.borrow
            ? DebtKeys.iOwe
            : DebtKeys.owedToMe);
    final debtId = debtMap['id'] as String?;

    Debt? resolvedDebt;
    if (debtId != null && debtId.isNotEmpty) {
      resolvedDebt = await (db.select(db.debts)
            ..where((t) => t.id.equals(debtId)))
          .getSingleOrNull();
    }
    resolvedDebt ??= await (db.select(db.debts)
          ..where(
            (t) =>
                t.personId.equals(personRow.id) &
                t.direction.equals(direction),
          ))
        .getSingleOrNull();
    if (resolvedDebt == null) {
      final insertId =
          debtId != null && debtId.isNotEmpty ? debtId : _uuid.v4();
      final openedOn = debtMap['openedOn'] as String? ??
          openingMap['occurredOn'] as String? ??
          dateKey(timestamp);
      try {
        await db.into(db.debts).insert(
              DebtsCompanion.insert(
                id: insertId,
                personId: personRow.id,
                direction: direction,
                openedOn: openedOn,
                note: Value(debtMap['note'] as String? ?? ''),
                dueOn: Value(debtMap['dueOn'] as String?),
                installmentAmount: Value(
                  (debtMap['installmentAmount'] as num?)?.toInt(),
                ),
                reminderDaysBefore: Value(
                  (debtMap['reminderDaysBefore'] as num?)?.toInt(),
                ),
                createdAt: _dt(debtMap['createdAt']) ?? timestamp,
                updatedAt: _dt(debtMap['updatedAt']) ?? timestamp,
              ),
            );
        resolvedDebt = await (db.select(db.debts)
              ..where((t) => t.id.equals(insertId)))
            .getSingleOrNull();
      } catch (_) {
        resolvedDebt = await (db.select(db.debts)
              ..where(
                (t) =>
                    t.personId.equals(personRow.id) &
                    t.direction.equals(direction),
              ))
            .getSingleOrNull();
        if (resolvedDebt == null) rethrow;
      }
    }
    final debtRow = resolvedDebt;
    if (debtRow == null) {
      throw const LedgerException('debtNotFound');
    }

    final openingId = openingMap['id'] as String?;
    var id =
        openingId != null && openingId.isNotEmpty ? openingId : _uuid.v4();
    final existingById = await (db.select(db.debtLedgerEntries)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existingById != null) id = _uuid.v4();

    final rawKind = openingMap['kind'] as String?;
    final kind = rawKind != null && rawKind.isNotEmpty
        ? rawKind
        : (debtRow.direction == DebtKeys.iOwe
            ? DebtKeys.borrow
            : DebtKeys.lend);
    final amount = (openingMap['amount'] as num?)?.toInt() ?? 0;
    final occurredOn =
        openingMap['occurredOn'] as String? ?? debtRow.openedOn;
    final orderKey = (openingMap['orderKey'] as num?)?.toInt() ?? 0;
    final note = openingMap['note'] as String? ?? '';

    await db.into(db.debtLedgerEntries).insert(
          DebtLedgerEntriesCompanion.insert(
            id: id,
            kind: kind,
            debtId: debtRow.id,
            amount: amount,
            occurredOn: occurredOn,
            note: Value(note),
            expenseId: Value(entryId),
            orderKey: Value(orderKey),
            createdAt: _dt(openingMap['createdAt']) ?? timestamp,
          ),
        );
  }

  Future<void> permanentlyDeleteLedgerEntry(String entryId) async {
    final entry = await (db.select(db.ledgerEntries)
          ..where((t) => t.id.equals(entryId)))
        .getSingleOrNull();
    if (entry == null) throw const LedgerException('entryNotFound');
    if (entry.deletedAt == null) {
      throw const LedgerException('entryNotDeleted');
    }
    final deletedAt = entry.deletedAt!;
    final stamp = deletedAt.toUtc().toIso8601String();
    final pathsToDelete = <String>[];
    await db.transaction(() async {
      final receipts = await (db.select(db.chatMessages)
            ..where((t) => t.kind.equals(chatKindReceipt)))
          .get();
      for (final message in receipts) {
        final payload = ChatReceiptPayload.decode(message.payload);
        var changed = false;
        final items = <ReceiptItem>[];
        for (final item in payload.items) {
          final isDirectMatch = item.entryId == entryId;
          // Legacy receipts have no entryId; match them the same way the chat
          // UI does so permanent deletion keeps their Deleted tombstone.
          final isLegacyMatch = item.entryId == null &&
              entry.sourceChatId == message.id &&
              entry.amount == item.amount &&
              entry.occurredOn == item.occurredOn &&
              entry.note.trim() == item.note.trim() &&
              ((entry.kind == 'expense') == item.type.isExpense);
          if ((isDirectMatch || isLegacyMatch) && item.deletedAt == null) {
            final map = item.toJson();
            map['deletedAt'] = stamp;
            items.add(ReceiptItem.fromJson(map));
            changed = true;
          } else {
            items.add(item);
          }
        }
        if (!changed) continue;
        final encoded = ChatReceiptPayload(
          items: items,
          errors: payload.errors,
        ).encode();
        await (db.update(db.chatMessages)
              ..where((t) => t.id.equals(message.id)))
            .write(ChatMessagesCompanion(payload: Value(encoded)));
      }

      final attachmentRows = await (db.select(db.entryAttachments)
            ..where((t) => t.entryId.equals(entryId)))
          .get();
      for (final row in attachmentRows) {
        pathsToDelete.add(row.relativePath);
      }
      await (db.delete(db.entryAttachments)
            ..where((t) => t.entryId.equals(entryId)))
          .go();
      await (db.delete(db.ledgerEntries)
            ..where((t) => t.id.equals(entryId)))
          .go();
      await (db.delete(db.trashSnapshots)
            ..where((t) => t.entryId.equals(entryId)))
          .go();
    });
    if (attachments != null && pathsToDelete.isNotEmpty) {
      await attachments!.deleteAll(pathsToDelete);
    }
  }

  Future<int> purgeOldTrash({int retentionDays = 30}) async {
    final cutoff = now.subtract(Duration(days: retentionDays));
    final rows = await (db.select(db.ledgerEntries)
          ..where(
            (t) =>
                t.deletedAt.isNotNull() &
                t.deletedAt.isSmallerThanValue(cutoff),
          ))
        .get();
    var count = 0;
    for (final row in rows) {
      try {
        await permanentlyDeleteLedgerEntry(row.id);
        count++;
      } catch (_) {
        // Skip entries that can no longer be permanently deleted.
      }
    }
    return count;
  }

  Future<int> emptyTrash() async {
    final rows = await (db.select(db.ledgerEntries)
          ..where((t) => t.deletedAt.isNotNull()))
        .get();
    var count = 0;
    for (final row in rows) {
      try {
        await permanentlyDeleteLedgerEntry(row.id);
        count++;
      } catch (_) {
        // Skip entries that can no longer be permanently deleted.
      }
    }
    return count;
  }

  // -------------------------------------------------------------------------
  // People and debts
  // -------------------------------------------------------------------------

  String _prettyName(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  Future<Person?> findPersonByName(String rawName) async {
    final normalized = normalizeAlias(rawName);
    if (normalized.isEmpty) return null;
    final byCanonicalName = await (db.select(db.people)
          ..where((t) => t.normalizedName.equals(normalized)))
        .getSingleOrNull();
    if (byCanonicalName != null) return byCanonicalName;
    final alias = await (db.select(db.personAliases)
          ..where((t) => t.alias.equals(normalized)))
        .getSingleOrNull();
    if (alias == null) return null;
    return (db.select(db.people)
          ..where((t) => t.id.equals(alias.personId)))
        .getSingleOrNull();
  }

  /// Whether [rawName] refers to [person] as a canonical name or an alias.
  Future<bool> _inputResolvesToPerson(String rawName, Person? person) async {
    if (person == null) return false;
    final resolved = await findPersonByName(rawName);
    return resolved?.id == person.id;
  }

  /// Replaces aliases for an existing person. Aliases are normalized; empty/
  /// duplicate entries and an alias equal to the person's own canonical name
  /// are ignored. Rejects collisions with another person's canonical name or
  /// alias using [LedgerException] `aliasConflict` with the normalized term as
  /// detail, and overlong aliases after normalization (over 60 chars) with
  /// `aliasTooLong`.
  Future<void> setPersonAliases(String personId, List<String> aliases) async {
    final person = await (db.select(db.people)
          ..where((t) => t.id.equals(personId)))
        .getSingleOrNull();
    if (person == null) throw const LedgerException('personNotFound');

    final ownName = normalizeAlias(person.name);
    final normalizedAliases = <String>[];
    for (final raw in aliases) {
      final normalized = normalizeAlias(raw);
      if (normalized.isEmpty) continue;
      if (normalized == ownName) continue;
      if (normalized.length > 60) {
        throw const LedgerException('aliasTooLong');
      }
      if (normalizedAliases.contains(normalized)) continue;
      normalizedAliases.add(normalized);
    }

    final takenByOthers = <String>{};
    for (final other in await db.select(db.people).get()) {
      if (other.id != personId) takenByOthers.add(other.normalizedName);
    }
    for (final row in await db.select(db.personAliases).get()) {
      if (row.personId != personId) takenByOthers.add(row.alias);
    }
    for (final term in normalizedAliases) {
      if (takenByOthers.contains(term)) {
        throw LedgerException('aliasConflict', detail: term);
      }
    }

    final timestamp = now;
    await db.transaction(() async {
      await (db.delete(db.personAliases)
            ..where((t) => t.personId.equals(personId)))
          .go();
      for (final alias in normalizedAliases) {
        await db.into(db.personAliases).insert(
              PersonAliasesCompanion.insert(
                id: _uuid.v4(),
                personId: personId,
                alias: alias,
                createdAt: timestamp,
              ),
            );
      }
    });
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
    final lastOrder = await (db.select(db.chatMessages)
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.orderKey,
                  mode: OrderingMode.desc,
                ),
          ])
          ..limit(1))
        .getSingleOrNull();
    final orderKey = (lastOrder?.orderKey ?? 0) + 1;
    final id = _uuid.v4();
    await db.into(db.chatMessages).insert(
          ChatMessagesCompanion.insert(
            id: id,
            role: role,
            kind: kind,
            body: Value(body),
            payload: Value(payload),
            orderKey: Value(orderKey),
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

  /// Persists appearance settings atomically so the UI updates in one batch.
  Future<void> saveAppearance(AppearanceConfig config) async {
    final normalized = AppearanceConfig.fromSettings(config.toSettingsMap());
    await db.transaction(() async {
      for (final entry in normalized.toSettingsMap().entries) {
        await db.upsertSetting(entry.key, entry.value);
      }
    });
  }

  Future<void> setLanguageCode(String? code) async {
    if (code == null || code.isEmpty) {
      await (db.delete(db.appSettings)..where((t) => t.key.equals('language')))
          .go();
    } else {
      await db.upsertSetting('language', code);
    }
  }

  // -------------------------------------------------------------------------
  // Persisted filter preferences
  // -------------------------------------------------------------------------

  static const String summaryFilterKey = 'filter_summary';
  static const String debtsFilterKey = 'filter_debts';

  Map<String, dynamic>? _decodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<SummaryFilterState> loadSummaryFilter() async {
    final map = _decodeMap(await db.getSetting(summaryFilterKey));
    if (map == null) return const SummaryFilterState.defaults();
    return SummaryFilterState.fromJson(map);
  }

  Future<void> saveSummaryFilter(SummaryFilterState state) {
    return db.upsertSetting(summaryFilterKey, jsonEncode(state.toJson()));
  }

  Future<DebtsFilterState> loadDebtsFilter() async {
    final map = _decodeMap(await db.getSetting(debtsFilterKey));
    if (map == null) return const DebtsFilterState.defaults();
    return DebtsFilterState.fromJson(map);
  }

  Future<void> saveDebtsFilter(DebtsFilterState state) {
    return db.upsertSetting(debtsFilterKey, jsonEncode(state.toJson()));
  }

  // -------------------------------------------------------------------------
  // Backup / export / restore
  // -------------------------------------------------------------------------

  Future<String> exportBackupJson() async {
    final groups = await db.select(db.expenseGroups).get();
    final aliases = await db.select(db.groupAliases).get();
    final periods = await db.select(db.groupPeriods).get();
    final entries = await db.select(db.ledgerEntries).get();
    final attachmentRows = await db.select(db.entryAttachments).get();
    final attachmentData = <String, String>{};
    if (attachments != null) {
      for (final row in attachmentRows) {
        final bytes = await attachments!.readBytes(row.relativePath);
        if (bytes != null) attachmentData[row.id] = base64Encode(bytes);
      }
    }
    final people = await db.select(db.people).get();
    final personAliases = await db.select(db.personAliases).get();
    final debts = await db.select(db.debts).get();
    final debtEntries = await db.select(db.debtLedgerEntries).get();
    final chats = await db.select(db.chatMessages).get();
    final settings = await db.select(db.appSettings).get();
    final templates = await db.select(db.entryTemplates).get();
    final recurringRules = await db.select(db.recurringRules).get();
    final recurringOccurrences =
        await db.select(db.recurringOccurrences).get();
    final savingsGoals = await db.select(db.savingsGoals).get();
    final savingsContributions =
        await db.select(db.savingsContributions).get();
    final trashSnapshots = await db.select(db.trashSnapshots).get();

    final data = <String, dynamic>{
      'app': 'broke_buddy',
      'version': 6,
      'exportedAt': now.toUtc().toIso8601String(),
      'groups': [
        for (final g in groups)
          {
            'id': g.id,
            'name': g.name,
            'emoji': g.emoji,
            'colorValue': g.colorValue,
            'iconKey': g.iconKey,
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
      'entryAttachments': [
        for (final a in attachmentRows)
          {
            'id': a.id,
            'entryId': a.entryId,
            'fileName': a.fileName,
            'relativePath': a.relativePath,
            'mimeType': a.mimeType,
            'sizeBytes': a.sizeBytes,
            'width': a.width,
            'height': a.height,
            'createdAt': a.createdAt.toIso8601String(),
            'data': attachmentData[a.id],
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
      'personAliases': [
        for (final a in personAliases)
          {
            'id': a.id,
            'personId': a.personId,
            'alias': a.alias,
            'createdAt': a.createdAt.toIso8601String(),
          },
      ],
      'debts': [
        for (final d in debts)
          {
            'id': d.id,
            'personId': d.personId,
            'direction': d.direction,
            'openedOn': d.openedOn,
            'dueOn': d.dueOn,
            'installmentAmount': d.installmentAmount,
            'reminderDaysBefore': d.reminderDaysBefore,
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
            'orderKey': m.orderKey,
            'createdAt': m.createdAt.toIso8601String(),
          },
      ],
      'settings': [
        // Scheduling registry and resolved locale are device-local and must not
        // travel in backups, or restoring could strand/cancel the wrong alarms.
        for (final s in settings)
          if (s.key != 'reminder_schedule_ids' && s.key != 'reminder_locale')
            {'key': s.key, 'value': s.value},
      ],
      'templates': [
        for (final t in templates)
          {
            'id': t.id,
            'label': t.label,
            'kind': t.kind,
            'amount': t.amount,
            'groupId': t.groupId,
            'note': t.note,
            'pinnedAt': t.pinnedAt?.toIso8601String(),
            'lastUsedAt': t.lastUsedAt?.toIso8601String(),
            'createdAt': t.createdAt.toIso8601String(),
            'updatedAt': t.updatedAt.toIso8601String(),
          },
      ],
      'recurringRules': [
        for (final r in recurringRules)
          {
            'id': r.id,
            'kind': r.kind,
            'amount': r.amount,
            'groupId': r.groupId,
            'note': r.note,
            'frequency': r.frequency,
            'startOn': r.startOn,
            'endOn': r.endOn,
            'nextDueOn': r.nextDueOn,
            'mode': r.mode,
            'reminderDaysBefore': r.reminderDaysBefore,
            'pausedAt': r.pausedAt?.toIso8601String(),
            'createdAt': r.createdAt.toIso8601String(),
            'updatedAt': r.updatedAt.toIso8601String(),
          },
      ],
      'recurringOccurrences': [
        for (final o in recurringOccurrences)
          {
            'id': o.id,
            'ruleId': o.ruleId,
            'dueOn': o.dueOn,
            'status': o.status,
            'snapshot': o.snapshot,
            'entryId': o.entryId,
            'chatMessageId': o.chatMessageId,
            'createdAt': o.createdAt.toIso8601String(),
            'updatedAt': o.updatedAt.toIso8601String(),
          },
      ],
      'savingsGoals': [
        for (final g in savingsGoals)
          {
            'id': g.id,
            'name': g.name,
            'targetAmount': g.targetAmount,
            'targetDate': g.targetDate,
            'iconKey': g.iconKey,
            'colorValue': g.colorValue,
            'note': g.note,
            'sortOrder': g.sortOrder,
            'archivedAt': g.archivedAt?.toIso8601String(),
            'createdAt': g.createdAt.toIso8601String(),
            'updatedAt': g.updatedAt.toIso8601String(),
          },
      ],
      'savingsContributions': [
        for (final c in savingsContributions)
          {
            'id': c.id,
            'goalId': c.goalId,
            'kind': c.kind,
            'amount': c.amount,
            'occurredOn': c.occurredOn,
            'note': c.note,
            'createdAt': c.createdAt.toIso8601String(),
            'updatedAt': c.updatedAt.toIso8601String(),
          },
      ],
      'trashSnapshots': [
        for (final t in trashSnapshots)
          {
            'entryId': t.entryId,
            'linkedDebtJson': t.linkedDebtJson,
            'createdAt': t.createdAt.toIso8601String(),
          },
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
        (version != 2 &&
            version != 3 &&
            version != 4 &&
            version != 5 &&
            version != 6)) {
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
      final entryAttachments = list('entryAttachments');
      final people = list('people');
      final personAliases = list('personAliases');
      final debts = list('debts');
      final debtEntries = list('debtEntries');
      final chats = list('chatMessages');
      final settings = list('settings');
      final templates = list('templates');
      final recurringRules = list('recurringRules');
      final recurringOccurrences = list('recurringOccurrences');
      final savingsGoals = list('savingsGoals');
      final savingsContributions = list('savingsContributions');
      final trashSnapshots = list('trashSnapshots');
      final previousSchedule = await db.getSetting('reminder_schedule_ids');

      await db.transaction(() async {
        await db.deleteAllData();

        for (final g in groups) {
          await db.into(db.expenseGroups).insert(
                ExpenseGroupsCompanion.insert(
                  id: g['id'] as String,
                  name: g['name'] as String,
                  emoji: Value(g['emoji'] as String? ?? ''),
                  colorValue: Value((g['colorValue'] as num?)?.toInt() ?? 0xFF2F6B4F),
                  iconKey: Value(g['iconKey'] as String?),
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
        for (final a in entryAttachments) {
          final data = a['data'];
          final relativePath = a['relativePath'] as String? ?? '';
          if (data is! String || data.isEmpty || relativePath.isEmpty) {
            continue;
          }
          if (attachments == null) {
            throw const LedgerException('backupInvalid');
          }
          final bytes = base64Decode(data);
          await attachments!.writeBytes(relativePath, bytes);
          await db.into(db.entryAttachments).insert(
                EntryAttachmentsCompanion.insert(
                  id: a['id'] as String,
                  entryId: a['entryId'] as String,
                  fileName: a['fileName'] as String? ?? 'file',
                  relativePath: relativePath,
                  mimeType: Value(a['mimeType'] as String?),
                  sizeBytes: (a['sizeBytes'] as num?)?.toInt() ?? bytes.length,
                  width: Value((a['width'] as num?)?.toInt()),
                  height: Value((a['height'] as num?)?.toInt()),
                  createdAt: _dt(a['createdAt']) ?? now,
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
        for (final a in personAliases) {
          await db.into(db.personAliases).insert(
                PersonAliasesCompanion.insert(
                  id: a['id'] as String,
                  personId: a['personId'] as String,
                  alias: a['alias'] as String,
                  createdAt: _dt(a['createdAt']) ?? now,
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
                  dueOn: Value(d['dueOn'] as String?),
                  installmentAmount: Value(
                    (d['installmentAmount'] as num?)?.toInt(),
                  ),
                  reminderDaysBefore: Value(
                    (d['reminderDaysBefore'] as num?)?.toInt(),
                  ),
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
                  orderKey: Value((m['orderKey'] as num?)?.toInt() ?? 0),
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
        for (final t in templates) {
          await db.into(db.entryTemplates).insert(
                EntryTemplatesCompanion.insert(
                  id: t['id'] as String,
                  label: t['label'] as String,
                  kind: t['kind'] as String,
                  amount: (t['amount'] as num).toInt(),
                  groupId: Value(t['groupId'] as String?),
                  note: Value(t['note'] as String? ?? ''),
                  pinnedAt: Value(_dt(t['pinnedAt'])),
                  lastUsedAt: Value(_dt(t['lastUsedAt'])),
                  createdAt: _dt(t['createdAt']) ?? now,
                  updatedAt: _dt(t['updatedAt']) ?? now,
                ),
              );
        }
        for (final r in recurringRules) {
          await db.into(db.recurringRules).insert(
                RecurringRulesCompanion.insert(
                  id: r['id'] as String,
                  kind: r['kind'] as String,
                  amount: (r['amount'] as num).toInt(),
                  groupId: Value(r['groupId'] as String?),
                  note: Value(r['note'] as String? ?? ''),
                  frequency: r['frequency'] as String,
                  startOn: r['startOn'] as String,
                  endOn: Value(r['endOn'] as String?),
                  nextDueOn: r['nextDueOn'] as String,
                  mode: r['mode'] as String,
                  reminderDaysBefore: Value(
                    (r['reminderDaysBefore'] as num?)?.toInt(),
                  ),
                  pausedAt: Value(_dt(r['pausedAt'])),
                  createdAt: _dt(r['createdAt']) ?? now,
                  updatedAt: _dt(r['updatedAt']) ?? now,
                ),
              );
        }
        for (final o in recurringOccurrences) {
          await db.into(db.recurringOccurrences).insert(
                RecurringOccurrencesCompanion.insert(
                  id: o['id'] as String,
                  ruleId: o['ruleId'] as String,
                  dueOn: o['dueOn'] as String,
                  status: o['status'] as String,
                  snapshot: Value(o['snapshot'] as String? ?? ''),
                  entryId: Value(o['entryId'] as String?),
                  chatMessageId: Value(o['chatMessageId'] as String?),
                  createdAt: _dt(o['createdAt']) ?? now,
                  updatedAt: _dt(o['updatedAt']) ?? now,
                ),
              );
        }
        for (final g in savingsGoals) {
          await db.into(db.savingsGoals).insert(
                SavingsGoalsCompanion.insert(
                  id: g['id'] as String,
                  name: g['name'] as String,
                  targetAmount: (g['targetAmount'] as num).toInt(),
                  targetDate: Value(g['targetDate'] as String?),
                  iconKey: Value(g['iconKey'] as String?),
                  colorValue: Value(
                    (g['colorValue'] as num?)?.toInt() ?? 0xFF2F6B4F,
                  ),
                  note: Value(g['note'] as String? ?? ''),
                  sortOrder: Value((g['sortOrder'] as num?)?.toInt() ?? 0),
                  archivedAt: Value(_dt(g['archivedAt'])),
                  createdAt: _dt(g['createdAt']) ?? now,
                  updatedAt: _dt(g['updatedAt']) ?? now,
                ),
              );
        }
        for (final c in savingsContributions) {
          await db.into(db.savingsContributions).insert(
                SavingsContributionsCompanion.insert(
                  id: c['id'] as String,
                  goalId: c['goalId'] as String,
                  kind: c['kind'] as String,
                  amount: (c['amount'] as num).toInt(),
                  occurredOn: c['occurredOn'] as String,
                  note: Value(c['note'] as String? ?? ''),
                  createdAt: _dt(c['createdAt']) ?? now,
                  updatedAt: _dt(c['updatedAt']) ?? now,
                ),
              );
        }
        for (final t in trashSnapshots) {
          await db.into(db.trashSnapshots).insert(
                TrashSnapshotsCompanion.insert(
                  entryId: t['entryId'] as String,
                  linkedDebtJson: Value(t['linkedDebtJson'] as String?),
                  createdAt: _dt(t['createdAt']) ?? now,
                ),
              );
        }
        final seeded = await db.getSetting('seeded');
        if (seeded != 'true') {
          await db.upsertSetting('seeded', 'true');
        }
        // Preserve the device's currently scheduled notification ids so the
        // next reminder resync cancels them even if the backup has reminders
        // off (or is an older backup without a registry).
        if (previousSchedule != null) {
          final restoredSchedule =
              await db.getSetting('reminder_schedule_ids');
          await db.upsertSetting(
            'reminder_schedule_ids',
            _mergeReminderRegistry(previousSchedule, restoredSchedule),
          );
        }
      });
    } on LedgerException {
      rethrow;
    } catch (_) {
      throw const LedgerException('backupInvalid');
    }
    await _ensureStarterCycleMigration();
    await ensureMonthlyPeriods();
  }

  String _mergeReminderRegistry(String? a, String? b) {
    final ids = <int>{};
    void addAll(String? raw) {
      if (raw == null || raw.trim().isEmpty) return;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! List) return;
        for (final item in decoded) {
          if (item is int) {
            ids.add(item);
          } else if (item is num && item == item.roundToDouble()) {
            ids.add(item.toInt());
          } else if (item is String) {
            final parsed = int.tryParse(item.trim());
            if (parsed != null) ids.add(parsed);
          }
        }
      } catch (_) {
        // Ignore malformed registry entries.
      }
    }

    addAll(a);
    addAll(b);
    return jsonEncode(ids.toList());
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

const List<Set<String>> _starterAliasSets = [
  {'makan', 'food'},
  {'transport', 'transportasi', 'ojek'},
  {'kos', 'kost', 'rent'},
  {'belanja', 'shopping'},
  {'lainnya', 'lain', 'misc', 'other'},
];

class _StarterGroup {
  final String emoji;
  final String name;
  final int color;
  final String iconKey;
  final List<String> aliases;

  const _StarterGroup({
    required this.emoji,
    required this.name,
    required this.color,
    required this.iconKey,
    required this.aliases,
  });
}

class _SavedDraft {
  final EntryDraft draft;
  final String? entryId;
  final String? groupName;
  final String? groupEmoji;
  final String? groupIconKey;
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
    this.groupIconKey,
    this.periodId,
    this.periodStart,
    this.periodEnd,
    this.personName,
    this.debtId,
    this.debtDirection,
  });
}
