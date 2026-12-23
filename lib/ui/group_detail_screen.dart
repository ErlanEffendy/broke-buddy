import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/models.dart';
import '../domain/period_math.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'attachment_view.dart';
import 'cycle_form_sheet.dart';
import 'entry_form_sheet.dart';
import 'expense_debt.dart';
import 'group_form_sheet.dart';
import 'hum.dart';
import 'period_form_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

enum _GroupMenu { edit, archive, restore }

class GroupDetailScreen extends ConsumerStatefulWidget {
  final String groupId;

  const GroupDetailScreen({super.key, required this.groupId});

  @override
  ConsumerState<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends ConsumerState<GroupDetailScreen> {
  String? _selectedPeriodId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureCurrentPeriod());
  }

  Future<void> _ensureCurrentPeriod() async {
    final service = ref.read(ledgerServiceProvider);
    try {
      final group = await service.getGroup(widget.groupId);
      if (group == null || group.scheduleType != scheduleMonthly) return;
      await service.ensurePeriodForDate(group, service.now);
    } catch (_) {
      // The stream will show whatever periods exist; no destructive action.
    }
  }

  Future<void> _editGroup(ExpenseGroup group, List<GroupAlias> aliases) async {
    await showGroupFormSheet(context, group: group, aliases: aliases);
  }

  Future<void> _toggleArchive(ExpenseGroup group) async {
    final s = context.s;
    final service = ref.read(ledgerServiceProvider);
    final archiving = group.archivedAt == null;
    try {
      await service.setGroupArchived(group.id, archiving);
      if (!mounted) return;
      if (archiving) {
        showAppSnack(context, s.groupArchiveDone);
        Navigator.of(context).pop();
      } else {
        showAppSnack(context, s.groupRestoreDone);
      }
    } catch (_) {
      if (mounted) showAppSnack(context, s.genericError);
    }
  }

  Future<void> _editPeriod(ExpenseGroup group, GroupPeriod period) async {
    final result =
        await showPeriodFormSheet(context, group: group, period: period);
    if (result == PeriodFormResult.changeCycle && mounted) {
      await _changeCycle(group);
    }
  }

  Future<void> _changeCycle(ExpenseGroup group) async {
    if (group.scheduleType != scheduleMonthly) return;
    await showCycleFormSheet(context, group: group);
  }

  Future<void> _addPeriod(ExpenseGroup group, List<GroupPeriod> periods) async {
    final service = ref.read(ledgerServiceProvider);
    DateTime start = dateOnly(service.now);
    if (periods.isNotEmpty) {
      var latestEnd = periods.first.endDate;
      for (final period in periods) {
        if (period.endDate.compareTo(latestEnd) > 0) {
          latestEnd = period.endDate;
        }
      }
      start = addDays(parseDateKey(latestEnd), 1);
    }
    await showPeriodFormSheet(
      context,
      group: group,
      suggestedStart: start,
    );
  }

  String _defaultDateInPeriod(GroupPeriod period) {
    final now = ref.read(ledgerServiceProvider).now;
    final today = dateKey(now);
    if (keyInRange(today, period.startDate, period.endDate)) return today;
    if (today.compareTo(period.startDate) < 0) return period.startDate;
    return period.endDate;
  }

  Future<void> _addExpense(ExpenseGroup group, GroupPeriod period) async {
    var keepGoing = true;
    final service = ref.read(ledgerServiceProvider);
    while (keepGoing && mounted) {
      final result = await showEntryFormSheet(
        context,
        initialType: EntryType.expense,
        initialGroupId: group.id,
        initialOccurredOn: _defaultDateInPeriod(period),
        allowAddAnother: true,
      );
      if (result?.draft == null) break;
      try {
        await service.saveDrafts([result!.draft!]);
        if (!mounted) break;
        showAppSnack(context, context.s.chatReceiptSaved);
      } on LedgerException catch (error) {
        if (mounted) {
          showAppSnack(
            context,
            context.s.ledgerError(error.code, error.detail),
          );
        }
        break;
      } catch (_) {
        if (mounted) showAppSnack(context, context.s.genericError);
        break;
      }
      keepGoing = result.addAnother;
    }
  }

  Future<void> _editEntry(LedgerEntry entry) async {
    final s = context.s;
    final service = ref.read(ledgerServiceProvider);
    final status = readExpenseDebtStatuses(ref)[entry.id];
    final initial = EntryDraft(
      id: entry.id,
      type: entry.kind == 'income' ? EntryType.income : EntryType.expense,
      amount: entry.amount,
      occurredOn: entry.occurredOn,
      groupId: entry.groupId,
      note: entry.note,
      personName: status?.personName,
      debtDirection: status?.direction,
      attachments: readAttachmentsForEntry(ref, entry.id),
      source: entry.source,
    );
    final result = await showEntryFormSheet(
      context,
      initialDraft: initial,
      lockType: true,
      allowDelete: true,
      sheetTitle: s.formEditTitle,
    );
    if (result == null) return;
    try {
      if (result.delete) {
        await service.deleteLedgerEntry(entry.id);
        if (mounted) showAppSnack(context, s.entryDeleted);
      } else if (result.draft != null) {
        await service.updateLedgerEntry(entry.id, result.draft!);
        if (mounted) showAppSnack(context, s.chatReceiptSaved);
      }
    } on LedgerException catch (error) {
      if (mounted) {
        showAppSnack(context, s.ledgerError(error.code, error.detail));
      }
    } catch (_) {
      if (mounted) showAppSnack(context, s.genericError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final groupsAsync = ref.watch(groupsProvider);
    final periodsAsync = ref.watch(periodsProvider);
    final entriesAsync = ref.watch(ledgerEntriesProvider);
    final aliasesAsync = ref.watch(groupAliasesProvider);

    final groups = groupsAsync.valueOrNull ?? const <ExpenseGroup>[];
    ExpenseGroup? group;
    for (final item in groups) {
      if (item.id == widget.groupId) {
        group = item;
        break;
      }
    }

    if (group == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: groupsAsync.isLoading || groups.isEmpty
                ? const CircularProgressIndicator()
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      s.ledgerError('groupNotFound', null),
                      textAlign: TextAlign.center,
                    ),
                  ),
          ),
        ),
      );
    }

    final allPeriods = (periodsAsync.valueOrNull ?? const <GroupPeriod>[])
        .where((p) => p.groupId == group!.id)
        .toList()
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    final entries = entriesAsync.valueOrNull ?? const <LedgerEntry>[];
    final aliases = aliasesAsync.valueOrNull ?? const <GroupAlias>[];
    final debtStatuses = watchExpenseDebtStatuses(ref);
    final attachmentsByEntry = watchAttachmentsByEntry(ref);
    final service = ref.read(ledgerServiceProvider);
    final todayKey = dateKey(service.now);
    final locale = context.localeCode;
    final archived = group.archivedAt != null;

    String defaultPeriodId() {
      for (final period in allPeriods) {
        if (keyInRange(todayKey, period.startDate, period.endDate)) {
          return period.id;
        }
      }
      final upcoming = allPeriods
          .where((p) => p.startDate.compareTo(todayKey) > 0)
          .toList()
        ..sort((a, b) => a.startDate.compareTo(b.startDate));
      if (upcoming.isNotEmpty) return upcoming.first.id;
      return allPeriods.isEmpty ? '' : allPeriods.first.id;
    }

    final effectivePeriodId = _selectedPeriodId != null &&
            allPeriods.any((p) => p.id == _selectedPeriodId)
        ? _selectedPeriodId!
        : (allPeriods.isEmpty ? '' : defaultPeriodId());
    GroupPeriod? selectedPeriod;
    for (final period in allPeriods) {
      if (period.id == effectivePeriodId) {
        selectedPeriod = period;
        break;
      }
    }

    final chosenPeriod = selectedPeriod;
    final periodEntries = chosenPeriod == null
        ? <LedgerEntry>[]
        : entries.where((e) => e.periodId == chosenPeriod.id).toList();
    final spent = periodEntries
        .where((e) => e.kind == 'expense')
        .fold<int>(0, (sum, e) => sum + e.amount);

    String subtitle;
    if (group.scheduleType == scheduleMonthly) {
      final anchorKey = group.cycleStartDate;
      subtitle = s.groupMonthlyInfo(
        anchorKey != null && isDateKeyValid(anchorKey)
            ? formatDate(anchorKey, locale)
            : formatDate(todayKey, locale),
      );
    } else {
      subtitle = s.groupFixedInfo;
    }
    final fullSubtitle =
        archived ? '$subtitle, ${s.groupArchivedInfo}' : subtitle;

    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: !archived && selectedPeriod != null
          ? Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: HumPressButton(
                label: s.groupAddExpense,
                icon: Icons.add_rounded,
                onPressed: () => _addExpense(group!, selectedPeriod!),
              ),
            )
          : null,
      body: Column(
        children: [
          AppScreenHeader(
            title: group.name,
            subtitle: fullSubtitle,
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: s.back,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 8),
                GroupMark(
                  name: group.name,
                  colorValue: group.colorValue,
                  iconKey: group.iconKey,
                  size: 40,
                ),
              ],
            ),
            actions: [
              PopupMenuButton<_GroupMenu>(
                tooltip: s.edit,
                padding: EdgeInsets.zero,
                onSelected: (value) {
                  switch (value) {
                    case _GroupMenu.edit:
                      _editGroup(group!, aliases);
                    case _GroupMenu.archive:
                      _toggleArchive(group!);
                    case _GroupMenu.restore:
                      _toggleArchive(group!);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _GroupMenu.edit,
                    child: Row(
                      children: [
                        const Icon(Icons.edit_outlined, size: 19),
                        const SizedBox(width: 10),
                        Text(s.groupEditAction),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: archived ? _GroupMenu.restore : _GroupMenu.archive,
                    child: Row(
                      children: [
                        Icon(
                          archived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                          size: 19,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          archived
                              ? s.groupRestoreAction
                              : s.groupArchiveAction,
                        ),
                      ],
                    ),
                  ),
                ],
                icon: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.card,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.edge,
                        offset: Offset(0, 3),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.more_horiz_rounded,
                    size: 22,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
              children: [
                if (allPeriods.isEmpty)
                  AppCard(
                    child: Row(
                      children: [
                        const Icon(Icons.date_range_outlined,
                            color: AppColors.muted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.groupNoPeriods,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        if (!archived && group.scheduleType == scheduleFixed)
                          TextButton(
                            onPressed: () => _addPeriod(group!, allPeriods),
                            child: Text(s.groupAddPeriod),
                          ),
                      ],
                    ),
                  )
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(
                      children: [
                        for (final period in allPeriods)
                          Padding(
                            padding: const EdgeInsets.only(right: 8, bottom: 4),
                            child: HumSelectPill(
                              label: period.isTransition
                                  ? '${s.periodTransitionLabel}: ${formatPeriodLabel(
                                      period.startDate,
                                      period.endDate,
                                      locale,
                                    )}'
                                  : formatPeriodLabel(
                                      period.startDate,
                                      period.endDate,
                                      locale,
                                    ),
                              selected: period.id == effectivePeriodId,
                              onTap: () => setState(
                                () => _selectedPeriodId = period.id,
                              ),
                              dense: true,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!archived && group.scheduleType == scheduleFixed)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: TextButton.icon(
                          onPressed: () => _addPeriod(group!, allPeriods),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(s.groupAddPeriod),
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  if (selectedPeriod != null)
                    _PeriodSummaryCard(
                      period: selectedPeriod,
                      isMonthly: group.scheduleType == scheduleMonthly,
                      todayKey: todayKey,
                      spent: spent,
                      archived: archived,
                      onEdit: () => _editPeriod(group!, selectedPeriod!),
                      onChangeCycle: () => _changeCycle(group!),
                    ),
                ],
                const SizedBox(height: 20),
                SectionHeader(
                  title: s.summaryEntries,
                  trailing: periodEntries.isEmpty
                      ? null
                      : Pill(label: '${periodEntries.length}'),
                ),
                if (periodEntries.isEmpty)
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.groupNoEntries,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s.groupNoEntriesBody,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  )
                else
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < periodEntries.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _EntryRow(
                            entry: periodEntries[i],
                            locale: locale,
                            debtStatus: debtStatuses[periodEntries[i].id],
                            attachments:
                                attachmentsByEntry[periodEntries[i].id] ??
                                    const [],
                            onTap: () => _editEntry(periodEntries[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodSummaryCard extends StatelessWidget {
  final GroupPeriod period;
  final bool isMonthly;
  final String todayKey;
  final int spent;
  final bool archived;
  final VoidCallback onEdit;
  final VoidCallback onChangeCycle;

  const _PeriodSummaryCard({
    required this.period,
    required this.isMonthly,
    required this.todayKey,
    required this.spent,
    required this.archived,
    required this.onEdit,
    required this.onChangeCycle,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final active = keyInRange(todayKey, period.startDate, period.endDate);
    final upcoming = period.startDate.compareTo(todayKey) > 0;
    final budget = period.budgetAmount;
    final budgeted = budget != null && budget > 0;
    final ratio = budgeted ? spent / budget : 0.0;
    final daysLeft = active ? remainingDaysInPeriod(period.endDate, todayKey) : 0;
    final statusLabel = active
        ? s.groupActive
        : upcoming
            ? s.groupUpcoming
            : s.groupCompleted;
    final statusFg = active
        ? AppColors.paper
        : upcoming
            ? AppColors.blue
            : AppColors.muted;
    final statusBg = active
        ? AppColors.ink
        : upcoming
            ? AppColors.sugar
            : AppColors.paper2;

    String? perDay;
    if (active && budgeted && spent < budget && daysLeft > 0) {
      perDay = s.groupPerDay(formatRupiah((budget - spent) ~/ daysLeft));
    }

    final linkColor = active ? AppColors.ink : AppColors.blue;
    final overBudget = budgeted && spent > budget;
    final remainingColor = active
        ? (overBudget ? AppColors.danger : AppColors.ink)
        : budgetStatusColor(ratio);

    Widget linkButton(String label, VoidCallback onTap) {
      return TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: linkColor,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: TextStyle(
            fontFamily: 'Chillax',
            fontWeight: FontWeight.w600,
            fontSize: 14,
            decoration: active ? TextDecoration.underline : TextDecoration.none,
            decorationThickness: 1.5,
          ),
        ),
        child: Text(label),
      );
    }

    List<Widget> actionLinks() {
      if (archived) return const [];
      if (!isMonthly) return [linkButton(s.groupDetailEditPeriod, onEdit)];
      return [
        linkButton(s.groupDetailEditBudget, onEdit),
        linkButton(s.groupDetailChangeCycle, onChangeCycle),
      ];
    }

    return TornPaper(
      tornBottom: true,
      amplitude: 6,
      tooth: 14,
      seed: 31 + (period.id.hashCode % 97),
      color: active ? AppColors.pear : AppColors.card,
      shadow: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    formatPeriodLabel(period.startDate, period.endDate, locale),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (period.isTransition) ...[
                  const SizedBox(width: 6),
                  Pill(
                    label: s.periodTransitionLabel,
                    foreground: AppColors.ink2,
                    background: active ? AppColors.card : AppColors.sugar,
                  ),
                ],
                const SizedBox(width: 8),
                Pill(
                  label: statusLabel,
                  foreground: statusFg,
                  background: statusBg,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              s.groupSpentLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.ink2,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    formatRupiah(spent),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontSize: 30,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.7,
                    ),
                  ),
                ),
                if (perDay != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Pill(
                      label: perDay,
                      background: AppColors.card,
                      foreground: AppColors.ink2,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (budgeted) ...[
              BudgetBar(
                ratio: ratio,
                height: 10,
                color: active ? AppColors.ink : null,
                trackColor:
                    active ? AppColors.card.withAlpha(170) : AppColors.paper3,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatRupiah(spent)} / ${formatRupiah(budget)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      spent > budget
                          ? s.groupOver(formatRupiah(spent - budget))
                          : s.groupRemaining(formatRupiah(budget - spent)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: remainingColor,
                      ),
                    ),
                  ),
                ],
              ),
              if (!archived) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actionLinks(),
                  ),
                ),
              ],
            ] else
              Row(
                children: [
                  Pill(
                    label: s.groupNoBudget,
                    foreground: AppColors.ink2,
                    background: active ? AppColors.card : AppColors.paper2,
                  ),
                  const Spacer(),
                  if (!archived)
                    Flexible(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ...actionLinks(),
                          linkButton(s.groupDetailNoBudgetCta, onEdit),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  final LedgerEntry entry;
  final String locale;
  final ExpenseDebtStatus? debtStatus;
  final List<AttachmentInfo> attachments;
  final VoidCallback onTap;

  const _EntryRow({
    required this.entry,
    required this.locale,
    required this.onTap,
    this.debtStatus,
    this.attachments = const [],
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final date = parseDateKey(entry.occurredOn);
    final note = entry.note.trim();
    final title = note.isEmpty ? s.typeExpense : note;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.paper2,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${date.day}',
                    style: const TextStyle(
                      fontFamily: 'Chillax',
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      height: 1.05,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    DateFormat.MMM(locale).format(date),
                    style: const TextStyle(
                      fontFamily: 'Chillax',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        formatDate(entry.occurredOn, locale),
                        style: theme.textTheme.bodySmall,
                      ),
                      if (entry.source == 'chat')
                        Pill(
                          label: s.chatFromChatLabel,
                          foreground: AppColors.muted,
                          background: AppColors.paper2,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                        ),
                      if (entry.source == entrySourceWidget)
                        Pill(
                          label: s.entrySourceWidget,
                          foreground: AppColors.blue,
                          background: AppColors.sugar,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                        ),
                    ],
                  ),
                  if (debtStatus != null) ...[
                    const SizedBox(height: 6),
                    ExpenseDebtPills(status: debtStatus!, dense: true),
                  ],
                  if (attachments.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    AttachmentStrip(attachments: attachments, compact: true),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '-${formatRupiah(entry.amount)}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
