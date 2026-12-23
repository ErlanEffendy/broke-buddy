import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/filter_state.dart';
import '../domain/insights.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../l10n/strings_insights.dart';
import '../state/providers.dart';
import 'attachment_view.dart';
import 'entry_form_sheet.dart';
import 'expense_debt.dart';
import 'filter_panel.dart';
import 'goals_widgets.dart';
import 'hum.dart';
import 'insights_widgets.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({super.key});

  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen> {
  SummaryFilterState _filters = const SummaryFilterState.defaults();

  @override
  void initState() {
    super.initState();
    _restoreFilters();
  }

  Future<void> _restoreFilters() async {
    final loaded = await ref.read(ledgerServiceProvider).loadSummaryFilter();
    if (!mounted) return;
    setState(() => _filters = loaded);
  }

  Future<void> _openFilters(DateTime today) async {
    final result = await showTopFilterPanel<SummaryFilterState>(
      context: context,
      builder: (_) => _SummaryFilterPanel(filters: _filters, today: today),
    );
    if (result == null || !mounted) return;
    setState(() => _filters = result);
    await ref.read(ledgerServiceProvider).saveSummaryFilter(result);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final service = ref.watch(ledgerServiceProvider);
    final today = dateOnly(service.now);
    final resolvedRange = resolveDateRangePreset(
      _filters.preset,
      today,
      customStart: _filters.startKey,
      customEnd: _filters.endKey,
    );
    final startKey = resolvedRange?.$1;
    final endKey = resolvedRange?.$2;

    final groupsAsync = ref.watch(groupsProvider);
    final entriesAsync = ref.watch(ledgerEntriesProvider);
    final groups = groupsAsync.valueOrNull ?? const <ExpenseGroup>[];
    final allEntries = entriesAsync.valueOrNull ?? const <LedgerEntry>[];
    final periods =
        ref.watch(periodsProvider).valueOrNull ?? const <GroupPeriod>[];
    final debts = ref.watch(debtsProvider).valueOrNull ?? const <Debt>[];
    final debtEntries =
        ref.watch(debtLedgerEntriesProvider).valueOrNull ??
        const <DebtLedgerEntry>[];
    final debtStatuses = watchExpenseDebtStatuses(ref);

    final loading =
        (entriesAsync.isLoading && allEntries.isEmpty) ||
        (groupsAsync.isLoading && groups.isEmpty);

    final entries = allEntries
        .where(
          (e) =>
              resolvedRange == null ||
              keyInRange(e.occurredOn, startKey!, endKey!),
        )
        .toList();
    switch (_filters.sort) {
      case SummarySort.newest:
        entries.sort((a, b) {
          final byDate = b.occurredOn.compareTo(a.occurredOn);
          return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
        });
      case SummarySort.oldest:
        entries.sort((a, b) {
          final byDate = a.occurredOn.compareTo(b.occurredOn);
          return byDate != 0 ? byDate : a.createdAt.compareTo(b.createdAt);
        });
      case SummarySort.largest:
        entries.sort((a, b) => b.amount.compareTo(a.amount));
    }
    var totalExpense = 0;
    var totalIncome = 0;
    final byGroup = <String, int>{};
    for (final entry in entries) {
      if (entry.kind == 'expense') {
        totalExpense += entry.amount;
        if (entry.groupId != null) {
          byGroup.update(
            entry.groupId!,
            (value) => value + entry.amount,
            ifAbsent: () => entry.amount,
          );
        }
      } else if (entry.kind == 'income') {
        totalIncome += entry.amount;
      }
    }
    var unpaidLinkedExpense = 0;
    for (final entry in entries) {
      if (entry.kind != 'expense') continue;
      final status = debtStatuses[entry.id];
      if (status == null) continue;
      final remaining = status.remaining;
      if (remaining > 0) {
        unpaidLinkedExpense += remaining > entry.amount
            ? entry.amount
            : remaining;
      }
    }
    final gross = totalIncome - (totalExpense - unpaidLinkedExpense);
    final net = totalIncome - totalExpense;

    var debtOwe = 0;
    var debtReceivable = 0;
    for (final debt in debts) {
      final balance = computeDebtBalance(
        debtEntries.where((e) => e.debtId == debt.id),
      );
      if (balance <= 0) continue;
      if (debt.direction == DebtKeys.iOwe) {
        debtOwe += balance;
      } else {
        debtReceivable += balance;
      }
    }

    final breakdown = byGroup.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final groupsById = {for (final g in groups) g.id: g};
    final rangeText = resolvedRange == null
        ? s.filterAllTime
        : startKey == endKey
        ? formatDate(startKey!, locale)
        : formatPeriodLabel(startKey!, endKey!, locale);
    final filtersActive =
        _filters.preset != DateRangePreset.thisMonth ||
        _filters.sort != SummarySort.newest;

    // Insights are independent of the Summary date filter: they read active
    // groups, periods and ledger entries plus the full debt ledger.
    final safeSummary = computeSafeToSpend(
      groups: groups,
      periods: periods,
      entries: allEntries,
      today: today,
    );
    final forecasts = computeForecasts(
      groups: groups,
      periods: periods,
      entries: allEntries,
      today: today,
    );
    final completedRecaps = _latestCompletedRecaps(
      groups: groups,
      periods: periods,
      entries: allEntries,
      todayKey: dateKey(today),
    );
    final hasDebtData = debts.isNotEmpty || debtEntries.isNotEmpty;
    final netDebtSeries = hasDebtData
        ? computeNetDebtSeries(
            debts: debts,
            debtEntries: debtEntries,
            today: today,
            months: 6,
          )
        : null;

    return Scaffold(
      body: Column(
        children: [
          AppScreenHeader(
            title: s.navSummary,
            subtitle: s.summarySubtitle,
            actions: [
              CircleIconButton(
                key: const Key('summary_filter_button'),
                icon: Icons.tune_rounded,
                tooltip: s.filterTitle,
                showBadge: filtersActive,
                onTap: () => _openFilters(today),
              ),
              CircleIconButton(
                icon: Icons.settings_outlined,
                tooltip: s.settingsTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.date_range_rounded,
                            size: 16,
                            color: palette.muted,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              rangeText,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: palette.ink2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _TotalsField(
                        labelExpense: s.summaryExpense,
                        labelIncome: s.summaryIncome,
                        labelGross: s.summaryGross,
                        labelNet: s.summaryNet,
                        totalExpense: totalExpense,
                        totalIncome: totalIncome,
                        gross: gross,
                        net: net,
                      ),
                      if (debtOwe > 0 || debtReceivable > 0) ...[
                        const SizedBox(height: 12),
                        AppCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _DebtMini(
                                  label: s.summaryDebtOwe,
                                  amount: debtOwe,
                                  color: palette.amberInk,
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 36,
                                color: palette.rule,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _DebtMini(
                                  label: s.summaryDebtReceivable,
                                  amount: debtReceivable,
                                  color: palette.mintDeep,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (breakdown.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        SectionHeader(title: s.summaryByGroup),
                        AppCard(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                          child: Column(
                            children: [
                              for (var i = 0; i < breakdown.length; i++) ...[
                                if (i > 0) const Divider(height: 1),
                                _BreakdownRow(
                                  group: groupsById[breakdown[i].key],
                                  amount: breakdown[i].value,
                                  total: totalExpense,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      SectionHeader(
                        title: s.summaryEntries,
                        trailing: entries.isEmpty
                            ? null
                            : Pill(label: '${entries.length}'),
                      ),
                      if (entries.isEmpty)
                        AppCard(
                          padding: const EdgeInsets.all(16),
                          child: SizedBox(
                            width: double.infinity,
                            child: Text(
                              s.summaryNoData,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: palette.muted,
                              ),
                            ),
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
                              for (var i = 0; i < entries.length; i++) ...[
                                if (i > 0) const Divider(height: 1),
                                _SummaryEntryRow(
                                  entry: entries[i],
                                  group: entries[i].groupId == null
                                      ? null
                                      : groupsById[entries[i].groupId],
                                  locale: locale,
                                  debtStatus: debtStatuses[entries[i].id],
                                  onTap: () => _editEntry(entries[i]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Icon(
                              Icons.info_outline_rounded,
                              size: 14,
                              color: palette.muted,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              s.summaryBudgetNote,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const GoalsSummaryCard(),
                      const SizedBox(height: 20),
                      SectionHeader(title: ins.insightsTitle),
                      if (safeSummary.hasBudgetedGroups) ...[
                        SafeToSpendSummaryCard(
                          key: const Key('summary_safe_card'),
                          summary: safeSummary,
                          onTap: () => showSafeToSpendSheet(context),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (forecasts.isNotEmpty) ...[
                        ForecastSummaryCard(
                          key: const Key('summary_forecast_card'),
                          forecasts: forecasts,
                          groups: groups,
                        ),
                        const SizedBox(height: 10),
                      ],
                      SummaryRecapCard(
                        key: const Key('summary_recap_card'),
                        recaps: completedRecaps,
                        onWeeklyTap: () => showWeeklyRecapSheet(context),
                        onPeriodTap: (group, period) => showPeriodRecapSheet(
                          context,
                          group: group,
                          period: period,
                          allPeriods: periods,
                          entries: allEntries,
                          today: today,
                        ),
                      ),
                      if (netDebtSeries != null) ...[
                        const SizedBox(height: 10),
                        NetDebtTrendCard(
                          key: const Key('summary_net_debt_card'),
                          series: netDebtSeries,
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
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
        if (mounted) _showDeletedSnack(entry.id);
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

  void _showDeletedSnack(String entryId) {
    final s = context.s;
    final ins = context.iS;
    final service = ref.read(ledgerServiceProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.entryDeleted),
          action: SnackBarAction(
            label: ins.undo,
            textColor: context.hum.pear,
            onPressed: () async {
              try {
                await service.restoreLedgerEntry(entryId);
              } on LedgerException catch (error) {
                if (mounted) {
                  showAppSnack(
                    context,
                    s.ledgerError(error.code, error.detail),
                  );
                }
              } catch (_) {
                if (mounted) showAppSnack(context, s.genericError);
              }
            },
          ),
        ),
      );
  }
}

List<GroupPeriodRecap> _latestCompletedRecaps({
  required List<ExpenseGroup> groups,
  required List<GroupPeriod> periods,
  required List<LedgerEntry> entries,
  required String todayKey,
}) {
  final periodsByGroup = <String, List<GroupPeriod>>{};
  for (final period in periods) {
    periodsByGroup.putIfAbsent(period.groupId, () => []).add(period);
  }
  final recaps = <GroupPeriodRecap>[];
  for (final group in groups) {
    if (group.archivedAt != null) continue;
    final groupPeriods = periodsByGroup[group.id];
    if (groupPeriods == null) continue;
    GroupPeriod? best;
    for (final period in groupPeriods) {
      if (period.endDate.compareTo(todayKey) >= 0) continue;
      final hasBudget = period.budgetAmount != null;
      final hasExpense = entries.any(
        (entry) =>
            entry.kind == 'expense' &&
            entry.deletedAt == null &&
            entry.groupId == group.id &&
            keyInRange(entry.occurredOn, period.startDate, period.endDate),
      );
      if (!hasBudget && !hasExpense) continue;
      if (best == null) {
        best = period;
        continue;
      }
      final byEnd = period.endDate.compareTo(best.endDate);
      if (byEnd > 0 ||
          (byEnd == 0 && period.startDate.compareTo(best.startDate) > 0)) {
        best = period;
      }
    }
    if (best != null) recaps.add((group: group, period: best));
  }
  recaps.sort((a, b) {
    final byEnd = b.period.endDate.compareTo(a.period.endDate);
    if (byEnd != 0) return byEnd;
    final byStart = b.period.startDate.compareTo(a.period.startDate);
    if (byStart != 0) return byStart;
    return a.group.name.compareTo(b.group.name);
  });
  return recaps.take(3).toList(growable: false);
}

class _SummaryFilterPanel extends StatefulWidget {
  final SummaryFilterState filters;
  final DateTime today;

  const _SummaryFilterPanel({required this.filters, required this.today});

  @override
  State<_SummaryFilterPanel> createState() => _SummaryFilterPanelState();
}

class _SummaryFilterPanelState extends State<_SummaryFilterPanel> {
  late DateRangePreset _preset;
  String? _startKey;
  String? _endKey;
  late SummarySort _sort;

  @override
  void initState() {
    super.initState();
    _preset = widget.filters.preset;
    _startKey = widget.filters.startKey;
    _endKey = widget.filters.endKey;
    _sort = widget.filters.sort;
  }

  Future<void> _pickCustom() async {
    final picked = await pickCustomDateRange(
      context,
      widget.today,
      currentStart: _startKey,
      currentEnd: _endKey,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _preset = DateRangePreset.custom;
      _startKey = picked.$1;
      _endKey = picked.$2;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return FilterPanelShell(
      title: s.filterTitle,
      onReset: () => setState(() {
        _preset = DateRangePreset.thisMonth;
        _startKey = null;
        _endKey = null;
        _sort = SummarySort.newest;
      }),
      onApply: () => Navigator.of(context).pop(
        SummaryFilterState(
          preset: _preset,
          startKey: _startKey,
          endKey: _endKey,
          sort: _sort,
        ),
      ),
      children: [
        FilterSectionLabel(s.filterDateLabel),
        const SizedBox(height: 8),
        DateRangePresetPills(
          preset: _preset,
          startKey: _startKey,
          endKey: _endKey,
          today: widget.today,
          includeAllTime: true,
          onPreset: (preset) => setState(() => _preset = preset),
          onPickCustom: _pickCustom,
        ),
        const SizedBox(height: 18),
        FilterSectionLabel(s.filterSortLabel),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            HumSelectPill(
              key: const Key('filter_summary_sort_newest'),
              label: s.summarySortNewest,
              selected: _sort == SummarySort.newest,
              dense: true,
              onTap: () => setState(() => _sort = SummarySort.newest),
            ),
            HumSelectPill(
              key: const Key('filter_summary_sort_oldest'),
              label: s.summarySortOldest,
              selected: _sort == SummarySort.oldest,
              dense: true,
              onTap: () => setState(() => _sort = SummarySort.oldest),
            ),
            HumSelectPill(
              key: const Key('filter_summary_sort_largest'),
              label: s.summarySortLargest,
              selected: _sort == SummarySort.largest,
              dense: true,
              onTap: () => setState(() => _sort = SummarySort.largest),
            ),
          ],
        ),
      ],
    );
  }
}

class _TotalsField extends StatelessWidget {
  final String labelExpense;
  final String labelIncome;
  final String labelGross;
  final String labelNet;
  final int totalExpense;
  final int totalIncome;
  final int gross;
  final int net;

  const _TotalsField({
    required this.labelExpense,
    required this.labelIncome,
    required this.labelGross,
    required this.labelNet,
    required this.totalExpense,
    required this.totalIncome,
    required this.gross,
    required this.net,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    return TornPaper(
      tornBottom: true,
      amplitude: 6,
      tooth: 14,
      seed: 51,
      color: palette.pear,
      shadow: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _FieldFigure(
                    label: labelExpense,
                    amount: totalExpense,
                  ),
                ),
                Container(
                  width: 1,
                  height: 58,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  color: palette.ink.withAlpha(44),
                ),
                Expanded(
                  child: _FieldFigure(label: labelIncome, amount: totalIncome),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: palette.ink.withAlpha(34)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    labelGross,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: palette.ink2,
                    ),
                  ),
                ),
                Text(
                  '${gross > 0 ? '+' : ''}${formatRupiah(gross)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: gross < 0 ? palette.danger : palette.ink2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(labelNet, style: theme.textTheme.titleSmall),
                ),
                Text(
                  '${net > 0 ? '+' : ''}${formatRupiah(net)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: net < 0 ? palette.danger : palette.ink,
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

class _FieldFigure extends StatelessWidget {
  final String label;
  final int amount;

  const _FieldFigure({required this.label, required this.amount});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: palette.ink2,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatRupiah(amount),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.6,
              color: palette.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _DebtMini extends StatelessWidget {
  final String label;
  final int amount;
  final Color color;

  const _DebtMini({
    required this.label,
    required this.amount,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Text(
          formatRupiah(amount),
          style: theme.textTheme.titleMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  final ExpenseGroup? group;
  final int amount;
  final int total;

  const _BreakdownRow({
    required this.group,
    required this.amount,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    final ratio = total <= 0 ? 0.0 : amount / total;
    final percent = (ratio * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          GroupMark(
            name: group?.name ?? '?',
            colorValue: group?.colorValue,
            iconKey: group?.iconKey,
            size: 38,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        group?.name ?? '?',
                        style: theme.textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatRupiah(amount),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: BudgetBar(
                        ratio: ratio,
                        color: palette.ink,
                        trackColor: palette.paper3,
                        height: 6,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$percent%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryEntryRow extends StatelessWidget {
  final LedgerEntry entry;
  final ExpenseGroup? group;
  final String locale;
  final ExpenseDebtStatus? debtStatus;
  final VoidCallback onTap;

  const _SummaryEntryRow({
    required this.entry,
    required this.group,
    required this.locale,
    required this.onTap,
    this.debtStatus,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;
    final isIncome = entry.kind == 'income';
    final note = entry.note.trim();
    final title = isIncome
        ? s.chatReceiptIncomeTitle
        : (group?.name ?? s.typeExpense);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            if (isIncome)
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.mintSoft,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: [
                    BoxShadow(
                      color: palette.edge,
                      offset: const Offset(0, 2),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Text(
                  '+',
                  style: TextStyle(
                    fontFamily: 'Chillax',
                    fontWeight: FontWeight.w600,
                    fontSize: 22,
                    height: 1.0,
                    color: palette.mintDeep,
                  ),
                ),
              )
            else
              GroupMark(
                name: group?.name ?? '?',
                colorValue: group?.colorValue,
                iconKey: group?.iconKey,
                size: 40,
              ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(
                        formatDate(entry.occurredOn, locale),
                        style: theme.textTheme.bodySmall,
                      ),
                      if (note.isNotEmpty)
                        Text(
                          note,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.ink2,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (entry.source == entrySourceWidget)
                        Pill(
                          label: s.entrySourceWidget,
                          foreground: palette.blue,
                          background: palette.sugar,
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
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${isIncome ? '+' : '-'}${formatRupiah(entry.amount)}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: isIncome ? palette.mintDeep : palette.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
