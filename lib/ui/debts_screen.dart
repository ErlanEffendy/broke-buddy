import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/debt_plan_math.dart';
import '../domain/filter_state.dart';
import '../domain/models.dart';
import '../domain/parser.dart';
import '../l10n/strings.dart';
import '../l10n/strings_aliases.dart';
import '../l10n/strings_debt_history.dart';
import '../l10n/strings_debts_extra.dart';
import '../state/providers.dart';
import 'alias_editor_sheet.dart';
import 'debt_history_screen.dart';
import 'debt_plan_widgets.dart';
import 'entry_form_sheet.dart';
import 'filter_panel.dart';
import 'hum.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class _DebtView {
  final Debt debt;
  final Person person;
  final int balance;
  final String? lastActivityKey;

  const _DebtView({
    required this.debt,
    required this.person,
    required this.balance,
    this.lastActivityKey,
  });
}

class _DebtActionRequest {
  final EntryType type;
  final String personName;

  const _DebtActionRequest(this.type, this.personName);
}

/// The main Debts screen is always active-only; kept status values from old
/// persisted filters are normalized to [DebtStatusFilter.active].
DebtsFilterState _activeOnlyFilter(DebtsFilterState state) {
  if (state.status == DebtStatusFilter.active) return state;
  return DebtsFilterState(
    datePreset: state.datePreset,
    startKey: state.startKey,
    endKey: state.endKey,
    direction: state.direction,
    status: DebtStatusFilter.active,
    sort: state.sort,
  );
}

class DebtsScreen extends ConsumerStatefulWidget {
  const DebtsScreen({super.key});

  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends ConsumerState<DebtsScreen> {
  DebtsFilterState _filters = const DebtsFilterState.defaults();

  @override
  void initState() {
    super.initState();
    _restoreFilters();
  }

  Future<void> _restoreFilters() async {
    final service = ref.read(ledgerServiceProvider);
    final loaded = await service.loadDebtsFilter();
    if (!mounted) return;
    final normalized = _activeOnlyFilter(loaded);
    setState(() => _filters = normalized);
    if (loaded.status != DebtStatusFilter.active) {
      await service.saveDebtsFilter(normalized);
    }
  }

  List<_DebtView> _views({
    required List<Debt> debts,
    required List<Person> people,
    required List<DebtLedgerEntry> entries,
    required String? startKey,
    required String? endKey,
  }) {
    final peopleById = {for (final person in people) person.id: person};
    final entriesByDebt = <String, List<DebtLedgerEntry>>{};
    for (final entry in entries) {
      entriesByDebt.putIfAbsent(entry.debtId, () => []).add(entry);
    }
    final result = <_DebtView>[];
    for (final debt in debts) {
      final person = peopleById[debt.personId];
      if (person == null) continue;
      final debtEntries = entriesByDebt[debt.id] ?? const <DebtLedgerEntry>[];
      if (debtEntries.isEmpty) continue;

      if (startKey == null || endKey == null) {
        final balance = computeDebtBalance(debtEntries);
        String? latest;
        for (final entry in debtEntries) {
          if (latest == null || entry.occurredOn.compareTo(latest) > 0) {
            latest = entry.occurredOn;
          }
        }
        result.add(
          _DebtView(
            debt: debt,
            person: person,
            balance: balance,
            lastActivityKey: latest,
          ),
        );
        continue;
      }

      final upToEnd = debtEntries
          .where((e) => e.occurredOn.compareTo(endKey) <= 0)
          .toList();
      final balanceAtEnd = computeDebtBalance(upToEnd);
      final balanceAtStart = computeDebtBalance(
        debtEntries.where((e) => e.occurredOn.compareTo(startKey) < 0),
      );
      final inRange = debtEntries
          .where(
            (e) =>
                e.occurredOn.compareTo(startKey) >= 0 &&
                e.occurredOn.compareTo(endKey) <= 0,
          )
          .toList();
      final active = balanceAtEnd > 0;
      final paidInRange =
          !active &&
          inRange.isNotEmpty &&
          (balanceAtStart > 0 || inRange.any((e) => debtEntryDelta(e) > 0));
      if (!active && !paidInRange) continue;
      String? latest;
      for (final entry in upToEnd) {
        if (latest == null || entry.occurredOn.compareTo(latest) > 0) {
          latest = entry.occurredOn;
        }
      }
      result.add(
        _DebtView(
          debt: debt,
          person: person,
          balance: balanceAtEnd,
          lastActivityKey: latest,
        ),
      );
    }
    return result;
  }

  int _compareViews(_DebtView a, _DebtView b) {
    final byName = a.person.name.toLowerCase().compareTo(
      b.person.name.toLowerCase(),
    );
    switch (_filters.sort) {
      case DebtSort.largest:
        final byBalance = b.balance.compareTo(a.balance);
        return byBalance != 0 ? byBalance : byName;
      case DebtSort.smallest:
        final byBalance = a.balance.compareTo(b.balance);
        return byBalance != 0 ? byBalance : byName;
      case DebtSort.newestActivity:
        final byDate = (b.lastActivityKey ?? '').compareTo(
          a.lastActivityKey ?? '',
        );
        if (byDate != 0) return byDate;
        final byBalance = b.balance.compareTo(a.balance);
        return byBalance != 0 ? byBalance : byName;
      case DebtSort.oldestActivity:
        final byDate = (a.lastActivityKey ?? '9999').compareTo(
          b.lastActivityKey ?? '9999',
        );
        if (byDate != 0) return byDate;
        final byBalance = b.balance.compareTo(a.balance);
        return byBalance != 0 ? byBalance : byName;
      case DebtSort.name:
        return byName != 0 ? byName : b.balance.compareTo(a.balance);
    }
  }

  Future<void> _openFilters(DateTime today) async {
    final result = await showTopFilterPanel<DebtsFilterState>(
      context: context,
      builder: (_) => _DebtsFilterPanel(filters: _filters, today: today),
    );
    if (result == null || !mounted) return;
    final normalized = _activeOnlyFilter(result);
    setState(() => _filters = normalized);
    await ref.read(ledgerServiceProvider).saveDebtsFilter(normalized);
  }

  Future<void> _openNewDebt() async {
    final s = context.s;
    final result = await showEntryFormSheet(
      context,
      initialType: EntryType.debtBorrow,
      debtOnly: true,
    );
    if (result?.draft == null) return;
    try {
      await ref.read(ledgerServiceProvider).saveDrafts([result!.draft!]);
      if (mounted) showAppSnack(context, s.chatReceiptSaved);
    } on LedgerException catch (error) {
      if (mounted) {
        showAppSnack(context, s.ledgerError(error.code, error.detail));
      }
    } catch (_) {
      if (mounted) showAppSnack(context, s.genericError);
    }
  }

  Future<void> _openDebtAction(_DebtActionRequest request) async {
    final s = context.s;
    final result = await showEntryFormSheet(
      context,
      initialType: request.type,
      initialPersonName: request.personName,
      lockType: true,
    );
    if (result?.draft == null) return;
    try {
      await ref.read(ledgerServiceProvider).saveDrafts([result!.draft!]);
      if (mounted) showAppSnack(context, s.chatReceiptSaved);
    } on LedgerException catch (error) {
      if (mounted) {
        showAppSnack(context, s.ledgerError(error.code, error.detail));
      }
    } catch (_) {
      if (mounted) showAppSnack(context, s.genericError);
    }
  }

  Future<void> _openDetail(_DebtView view) async {
    final today = dateOnly(ref.read(ledgerServiceProvider).now);
    final resolved = _filters.datePreset == DateRangePreset.allTime
        ? null
        : resolveDateRangePreset(
            _filters.datePreset,
            today,
            customStart: _filters.startKey,
            customEnd: _filters.endKey,
          );
    final asOfKey = resolved?.$2;
    final request = await showAppSheet<_DebtActionRequest>(
      context: context,
      builder: (_) => _DebtDetailSheet(
        debtId: view.debt.id,
        personName: view.person.name,
        direction: view.debt.direction,
        asOfKey: asOfKey,
      ),
    );
    if (request != null && mounted) {
      await _openDebtAction(request);
    }
  }

  Future<void> _openHistory() async {
    final selection = await Navigator.of(context).push<DebtHistorySelection>(
      MaterialPageRoute<DebtHistorySelection>(
        builder: (_) => const DebtHistoryScreen(),
      ),
    );
    if (selection == null || !mounted) return;
    await _openHistoryDetail(selection);
  }

  Future<void> _openHistoryDetail(DebtHistorySelection selection) async {
    final request = await showAppSheet<_DebtActionRequest>(
      context: context,
      builder: (_) => _DebtDetailSheet(
        debtId: selection.debtId,
        personName: selection.personName,
        direction: selection.direction,
        asOfKey: null,
      ),
    );
    if (request != null && mounted) {
      await _openDebtAction(request);
    }
  }

  Widget _historyAction(BuildContext context) {
    return CircleIconButton(
      key: const Key('debts_history_button'),
      icon: Icons.history_rounded,
      tooltip: context.dhS.historyTooltip,
      onTap: _openHistory,
    );
  }

  Widget _settingsAction(BuildContext context) {
    return CircleIconButton(
      icon: Icons.settings_outlined,
      tooltip: context.s.settingsTitle,
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final dhS = context.dhS;
    final palette = context.hum;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final service = ref.watch(ledgerServiceProvider);
    final today = dateOnly(service.now);
    final debtsAsync = ref.watch(debtsProvider);
    final peopleAsync = ref.watch(peopleProvider);
    final entriesAsync = ref.watch(debtLedgerEntriesProvider);
    final debts = debtsAsync.valueOrNull ?? const <Debt>[];
    final people = peopleAsync.valueOrNull ?? const <Person>[];
    final entries = entriesAsync.valueOrNull ?? const <DebtLedgerEntry>[];
    final loading =
        debtsAsync.isLoading && peopleAsync.isLoading && entriesAsync.isLoading;

    final allTime = _filters.datePreset == DateRangePreset.allTime;
    final resolved = allTime
        ? null
        : resolveDateRangePreset(
            _filters.datePreset,
            today,
            customStart: _filters.startKey,
            customEnd: _filters.endKey,
          );
    final rangeStart = resolved?.$1;
    final rangeEnd = resolved?.$2;
    final allDebtViews = _views(
      debts: debts,
      people: people,
      entries: entries,
      startKey: null,
      endKey: null,
    );
    final hasAnyDebt = allDebtViews.isNotEmpty;
    final hasAnyActiveDebt = allDebtViews.any((v) => v.balance > 0);
    final rangeViews = allTime
        ? allDebtViews
        : _views(
            debts: debts,
            people: people,
            entries: entries,
            startKey: rangeStart,
            endKey: rangeEnd,
          );
    final activeRangeViews = rangeViews.where((v) => v.balance > 0).toList();
    final totalOwe = activeRangeViews
        .where((v) => v.debt.direction == DebtKeys.iOwe)
        .fold<int>(0, (sum, v) => sum + v.balance);
    final totalReceivable = activeRangeViews
        .where((v) => v.debt.direction == DebtKeys.owedToMe)
        .fold<int>(0, (sum, v) => sum + v.balance);
    final filtered = rangeViews.where((view) {
      final directionOk = switch (_filters.direction) {
        DebtDirectionFilter.all => true,
        DebtDirectionFilter.owe => view.debt.direction == DebtKeys.iOwe,
        DebtDirectionFilter.receivable =>
          view.debt.direction == DebtKeys.owedToMe,
      };
      return view.balance > 0 && directionOk;
    }).toList()..sort(_compareViews);
    final owe = filtered
        .where((v) => v.debt.direction == DebtKeys.iOwe)
        .toList();
    final receivable = filtered
        .where((v) => v.debt.direction == DebtKeys.owedToMe)
        .toList();
    final filtersActive =
        !allTime ||
        _filters.direction != DebtDirectionFilter.all ||
        _filters.sort != DebtSort.largest;
    final rangeText = resolved == null
        ? s.filterAllTime
        : rangeStart == rangeEnd
        ? formatDate(rangeStart!, locale)
        : formatPeriodLabel(rangeStart!, rangeEnd!, locale);

    return Scaffold(
      backgroundColor: palette.transparent,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: !hasAnyDebt
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: HumPressButton(
                label: s.debtsAdd,
                icon: Icons.add_rounded,
                onPressed: _openNewDebt,
              ),
            ),
      body: Column(
        children: [
          AppScreenHeader(
            title: s.navDebts,
            subtitle: s.debtsSubtitle,
            actions: [
              CircleIconButton(
                key: const Key('debts_filter_button'),
                icon: Icons.tune_rounded,
                tooltip: s.filterTitle,
                showBadge: filtersActive,
                onTap: () => _openFilters(today),
              ),
              _historyAction(context),
              _settingsAction(context),
            ],
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : !hasAnyDebt
                ? EmptyState(
                    glyph: 'Rp',
                    field: palette.sandLight,
                    title: s.debtsEmptyTitle,
                    body: s.debtsEmptyBody,
                    action: HumPressButton(
                      label: s.debtsAdd,
                      icon: Icons.add_rounded,
                      onPressed: _openNewDebt,
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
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
                      const SizedBox(height: 10),
                      AppCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 15,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _TotalFigure(
                                label: s.debtsOwe,
                                amount: totalOwe,
                                color: palette.amberInk,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 48,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              color: palette.rule,
                            ),
                            Expanded(
                              child: _TotalFigure(
                                label: s.debtsReceivable,
                                amount: totalReceivable,
                                color: palette.mintDeep,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (filtered.isEmpty) ...[
                        const SizedBox(height: 22),
                        if (!hasAnyActiveDebt)
                          AppCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dhS.noActiveTitle,
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  dhS.noActiveBody,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: palette.muted,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                HumPressButton(
                                  key: const Key('debts_empty_history_button'),
                                  kind: HumButtonKind.secondary,
                                  icon: Icons.history_rounded,
                                  label: dhS.openHistoryButton,
                                  onPressed: _openHistory,
                                  expand: true,
                                ),
                              ],
                            ),
                          )
                        else
                          AppCard(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              s.debtsFilterEmpty,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: palette.muted,
                              ),
                            ),
                          ),
                      ],
                      if (owe.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        SectionHeader(title: s.debtsOwe),
                        for (final view in owe)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _DebtCard(
                              view: view,
                              today: today,
                              onTap: () => _openDetail(view),
                            ),
                          ),
                      ],
                      if (receivable.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        SectionHeader(title: s.debtsReceivable),
                        for (final view in receivable)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _DebtCard(
                              view: view,
                              today: today,
                              onTap: () => _openDetail(view),
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

String? _originLabel(
  DebtLedgerEntry entry,
  Map<String, LedgerEntry> expensesById,
  Map<String, ExpenseGroup> groupsById,
  AppStrings s,
) {
  if (entry.expenseId == null) return null;
  final expense = expensesById[entry.expenseId!];
  final group = expense?.groupId == null ? null : groupsById[expense!.groupId];
  return s.debtsOriginExpense(group?.name ?? s.typeExpense);
}

class _DebtsFilterPanel extends StatefulWidget {
  final DebtsFilterState filters;
  final DateTime today;

  const _DebtsFilterPanel({required this.filters, required this.today});

  @override
  State<_DebtsFilterPanel> createState() => _DebtsFilterPanelState();
}

class _DebtsFilterPanelState extends State<_DebtsFilterPanel> {
  late DateRangePreset _datePreset;
  String? _startKey;
  String? _endKey;
  late DebtDirectionFilter _direction;
  late DebtSort _sort;

  @override
  void initState() {
    super.initState();
    _datePreset = widget.filters.datePreset;
    _startKey = widget.filters.startKey;
    _endKey = widget.filters.endKey;
    _direction = widget.filters.direction;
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
      _datePreset = DateRangePreset.custom;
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
        _datePreset = DateRangePreset.allTime;
        _startKey = null;
        _endKey = null;
        _direction = DebtDirectionFilter.all;
        _sort = DebtSort.largest;
      }),
      onApply: () => Navigator.of(context).pop(
        DebtsFilterState(
          datePreset: _datePreset,
          startKey: _startKey,
          endKey: _endKey,
          direction: _direction,
          status: DebtStatusFilter.active,
          sort: _sort,
        ),
      ),
      children: [
        FilterSectionLabel(s.filterDateLabel),
        const SizedBox(height: 8),
        DateRangePresetPills(
          preset: _datePreset,
          startKey: _startKey,
          endKey: _endKey,
          today: widget.today,
          includeAllTime: true,
          onPreset: (preset) => setState(() {
            _datePreset = preset;
            if (preset != DateRangePreset.custom) {
              _startKey = null;
              _endKey = null;
            }
          }),
          onPickCustom: _pickCustom,
        ),
        const SizedBox(height: 18),
        FilterSectionLabel(s.debtsFilterDirection),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            HumSelectPill(
              key: const Key('filter_debts_direction_all'),
              label: s.debtsFilterAll,
              selected: _direction == DebtDirectionFilter.all,
              dense: true,
              onTap: () => setState(() => _direction = DebtDirectionFilter.all),
            ),
            HumSelectPill(
              key: const Key('filter_debts_direction_owe'),
              label: s.debtsOwe,
              selected: _direction == DebtDirectionFilter.owe,
              dense: true,
              onTap: () => setState(() => _direction = DebtDirectionFilter.owe),
            ),
            HumSelectPill(
              key: const Key('filter_debts_direction_receivable'),
              label: s.debtsReceivable,
              selected: _direction == DebtDirectionFilter.receivable,
              dense: true,
              onTap: () =>
                  setState(() => _direction = DebtDirectionFilter.receivable),
            ),
          ],
        ),
        const SizedBox(height: 18),
        FilterSectionLabel(s.filterSortLabel),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            HumSelectPill(
              key: const Key('filter_debts_sort_largest'),
              label: s.debtsSortLargest,
              selected: _sort == DebtSort.largest,
              dense: true,
              onTap: () => setState(() => _sort = DebtSort.largest),
            ),
            HumSelectPill(
              key: const Key('filter_debts_sort_smallest'),
              label: s.debtsSortSmallest,
              selected: _sort == DebtSort.smallest,
              dense: true,
              onTap: () => setState(() => _sort = DebtSort.smallest),
            ),
            HumSelectPill(
              key: const Key('filter_debts_sort_newestActivity'),
              label: s.debtsSortNewestActivity,
              selected: _sort == DebtSort.newestActivity,
              dense: true,
              onTap: () => setState(() => _sort = DebtSort.newestActivity),
            ),
            HumSelectPill(
              key: const Key('filter_debts_sort_oldestActivity'),
              label: s.debtsSortOldestActivity,
              selected: _sort == DebtSort.oldestActivity,
              dense: true,
              onTap: () => setState(() => _sort = DebtSort.oldestActivity),
            ),
            HumSelectPill(
              key: const Key('filter_debts_sort_name'),
              label: s.debtsSortName,
              selected: _sort == DebtSort.name,
              dense: true,
              onTap: () => setState(() => _sort = DebtSort.name),
            ),
          ],
        ),
      ],
    );
  }
}

class _TotalFigure extends StatelessWidget {
  final String label;
  final int amount;
  final Color color;

  const _TotalFigure({
    required this.label,
    required this.amount,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.ink2,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatRupiah(amount),
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.4,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _DebtCard extends StatelessWidget {
  final _DebtView view;
  final DateTime today;
  final VoidCallback onTap;

  const _DebtCard({
    required this.view,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final theme = Theme.of(context);
    final isOwe = view.debt.direction == DebtKeys.iOwe;
    final color = isOwe ? palette.amberInk : palette.mintDeep;
    final settled = view.balance <= 0;
    final dueInfo = debtDueInfo(dueOn: view.debt.dueOn, today: today);
    final showDue = !settled && dueInfo.state != DebtDueState.none;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          GroupMark(name: view.person.name, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  view.person.name,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isOwe ? s.debtsOwe : s.debtsReceivable,
                      style: theme.textTheme.bodySmall,
                    ),
                    if (settled)
                      Pill(
                        label: s.debtStatusPaid,
                        foreground: palette.mintDeep,
                        background: palette.mintSoft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                      ),
                    if (showDue) DebtDueBadge(info: dueInfo, dense: true),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatRupiah(view.balance),
            style: theme.textTheme.titleSmall?.copyWith(
              color: settled ? palette.muted : color,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 2),
          Icon(Icons.chevron_right_rounded, color: palette.muted),
        ],
      ),
    );
  }
}

class _DebtDetailSheet extends ConsumerStatefulWidget {
  final String debtId;
  final String personName;
  final String direction;
  final String? asOfKey;

  const _DebtDetailSheet({
    required this.debtId,
    required this.personName,
    required this.direction,
    this.asOfKey,
  });

  @override
  ConsumerState<_DebtDetailSheet> createState() => _DebtDetailSheetState();
}

class _DebtDetailSheetState extends ConsumerState<_DebtDetailSheet> {
  Future<void> _deleteEntry(DebtLedgerEntry entry) async {
    final s = context.s;
    final ok = await showConfirmDialog(
      context,
      title: s.debtsDeleteEntryTitle,
      body: s.debtsDeleteEntryBody,
      confirmLabel: s.delete,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(ledgerServiceProvider).deleteDebtEntry(entry.id);
      if (mounted) showAppSnack(context, s.debtsDeleteDone);
    } on LedgerException catch (error) {
      if (mounted) {
        showAppSnack(context, s.ledgerError(error.code, error.detail));
      }
    } catch (_) {
      if (mounted) showAppSnack(context, s.genericError);
    }
  }

  Future<void> _openAliasEditor(
    String personId,
    String personName,
    List<String> aliases,
  ) {
    final alS = context.alS;
    final service = ref.read(ledgerServiceProvider);
    return showAliasEditorSheet(
      context,
      title: personName,
      subtitle: alS.personEditorSubtitle,
      initialAliases: aliasesForEditor(aliases),
      hint: alS.personHint,
      onSave: (list) => service.setPersonAliases(personId, list),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final dS = context.dS;
    final alS = context.alS;
    final palette = context.hum;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final entriesAsync = ref.watch(debtLedgerEntriesProvider);
    final entries = (entriesAsync.valueOrNull ?? const <DebtLedgerEntry>[])
        .where(
          (e) =>
              e.debtId == widget.debtId &&
              (widget.asOfKey == null ||
                  e.occurredOn.compareTo(widget.asOfKey!) <= 0),
        )
        .toList();
    final debts = ref.watch(debtsProvider).valueOrNull ?? const <Debt>[];
    Debt? debt;
    for (final item in debts) {
      if (item.id == widget.debtId) {
        debt = item;
        break;
      }
    }
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final ledgerEntries =
        ref.watch(ledgerEntriesProvider).valueOrNull ?? const <LedgerEntry>[];
    final people =
        ref.watch(peopleProvider).valueOrNull ?? const <Person>[];
    final personAliases =
        ref.watch(personAliasesProvider).valueOrNull ?? const <PersonAlias>[];
    Person? resolvedPerson;
    for (final item in people) {
      if (debt != null && item.id == debt.personId) {
        resolvedPerson = item;
        break;
      }
    }
    if (resolvedPerson == null) {
      for (final item in people) {
        if (item.name == widget.personName) {
          resolvedPerson = item;
          break;
        }
      }
    }
    final linkedPerson = resolvedPerson;
    final personName = linkedPerson?.name ?? widget.personName;
    final extraAliases = <String>[];
    if (linkedPerson != null) {
      final canonical = normalizeAlias(linkedPerson.name);
      for (final alias in personAliases) {
        if (alias.personId == linkedPerson.id && alias.alias != canonical) {
          extraAliases.add(alias.alias);
        }
      }
      extraAliases.sort((a, b) {
        final byLength = a.length.compareTo(b.length);
        return byLength != 0 ? byLength : a.compareTo(b);
      });
    }
    final groupsById = {for (final group in groups) group.id: group};
    final expensesById = {for (final entry in ledgerEntries) entry.id: entry};
    final balance = computeDebtBalance(entries);
    final direction = debt?.direction ?? widget.direction;
    final isOwe = direction == DebtKeys.iOwe;
    final color = isOwe ? palette.amberInk : palette.mintDeep;
    final settled = balance <= 0;
    final today = dateOnly(ref.watch(ledgerServiceProvider).now);
    final dueInfo = debtDueInfo(dueOn: debt?.dueOn, today: today);
    final showDue = !settled && dueInfo.state != DebtDueState.none;

    void request(EntryType type) {
      Navigator.of(context).pop(_DebtActionRequest(type, personName));
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: s.debtDetailTitle(personName)),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (linkedPerson != null) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: HumPressable(
                        key: const Key('debt_edit_alias_button'),
                        onTap: () => _openAliasEditor(
                          linkedPerson.id,
                          linkedPerson.name,
                          extraAliases,
                        ),
                        fill: palette.card,
                        edgeColor: palette.edge,
                        borderRadius: BorderRadius.circular(999),
                        edgeHeight: 3,
                        grain: 0.5,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.alternate_email_rounded,
                              size: 16,
                              color: palette.ink2,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              alS.editAction,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TornPaper(
                    tornBottom: true,
                    amplitude: 5,
                    tooth: 12,
                    seed: 61,
                    color: isOwe ? palette.sandLight : palette.mintSoft,
                    shadow: true,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  isOwe ? s.debtsOwe : s.debtsReceivable,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: palette.ink2,
                                  ),
                                ),
                                if (settled)
                                  Pill(
                                    label: s.debtStatusPaid,
                                    foreground: palette.mintDeep,
                                    background: palette.mintSoft,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                  ),
                                if (showDue) DebtDueBadge(info: dueInfo),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatRupiah(balance),
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 30,
                                letterSpacing: -0.6,
                                color: settled ? palette.muted : color,
                              ),
                            ),
                            if (widget.asOfKey != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                s.debtsAsOfLabel(
                                  formatDate(widget.asOfKey!, locale),
                                ),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                            if (extraAliases.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final alias in extraAliases)
                                    AliasChip(label: alias),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: HumPressButton(
                          kind: HumButtonKind.secondary,
                          label: isOwe ? s.debtsBorrowMore : s.debtsLendMore,
                          onPressed: () => request(
                            isOwe ? EntryType.debtBorrow : EntryType.debtLend,
                          ),
                          expand: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: HumPressButton(
                          label: isOwe ? s.debtsPay : s.debtsCollect,
                          onPressed: balance > 0
                              ? () => request(
                                  isOwe
                                      ? EntryType.debtRepay
                                      : EntryType.debtCollect,
                                )
                              : null,
                          expand: true,
                        ),
                      ),
                    ],
                  ),
                  if (!settled) ...[
                    const SizedBox(height: 10),
                    HumPressButton(
                      key: const Key('debt_quick_settle_button'),
                      kind: HumButtonKind.secondary,
                      icon: Icons.task_alt_rounded,
                      label: isOwe
                          ? dS.debtQuickSettlePay
                          : dS.debtQuickSettleCollect,
                      onPressed: () =>
                          showQuickSettleSheet(context, debtId: widget.debtId),
                      expand: true,
                    ),
                  ],
                  if (!settled && debt != null) ...[
                    const SizedBox(height: 16),
                    DebtPlanCard(
                      debt: debt,
                      dueInfo: dueInfo,
                      onEdit: () =>
                          showDebtPlanSheet(context, debtId: widget.debtId),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SectionHeader(title: s.debtsHistory),
                  if (entries.isEmpty)
                    AppCard(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        s.debtsNoEntries,
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  else
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < entries.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _DebtHistoryRow(
                              entry: entries[i],
                              locale: locale,
                              originLabel: _originLabel(
                                entries[i],
                                expensesById,
                                groupsById,
                                s,
                              ),
                              onDelete: () => _deleteEntry(entries[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DebtHistoryRow extends StatelessWidget {
  final DebtLedgerEntry entry;
  final String locale;
  final String? originLabel;
  final VoidCallback onDelete;

  const _DebtHistoryRow({
    required this.entry,
    required this.locale,
    required this.onDelete,
    this.originLabel,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final theme = Theme.of(context);
    final delta = debtEntryDelta(entry);
    final increasing = delta > 0;
    final color = increasing ? palette.amberInk : palette.mintDeep;
    final note = entry.note.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: increasing ? palette.sandSoft : palette.mintSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              increasing ? '+' : '−',
              style: TextStyle(
                fontFamily: 'Chillax',
                fontWeight: FontWeight.w600,
                fontSize: 20,
                height: 1.0,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.debtEntryKind(entry.kind),
                  style: theme.textTheme.titleSmall,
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
                      ),
                    if (originLabel != null)
                      Text(
                        originLabel!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.muted,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${increasing ? '+' : '-'}${formatRupiah(entry.amount)}',
            style: theme.textTheme.titleSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            onPressed: onDelete,
            tooltip: s.delete,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
  }
}
