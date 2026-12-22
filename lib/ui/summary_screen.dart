import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'entry_form_sheet.dart';
import 'expense_debt.dart';
import 'hum.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

enum _RangePreset { today, last7, last30, thisMonth, lastMonth, custom }

class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({super.key});

  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen> {
  _RangePreset _preset = _RangePreset.thisMonth;
  String? _startKey;
  String? _endKey;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final service = ref.watch(ledgerServiceProvider);
    final today = dateOnly(service.now);

    if (_startKey == null || _endKey == null) {
      final range = _rangeFor(_RangePreset.thisMonth, today);
      _startKey = range.$1;
      _endKey = range.$2;
    }
    final startKey = _startKey!;
    final endKey = _endKey!;

    final groupsAsync = ref.watch(groupsProvider);
    final entriesAsync = ref.watch(ledgerEntriesProvider);
    final groups = groupsAsync.valueOrNull ?? const <ExpenseGroup>[];
    final allEntries = entriesAsync.valueOrNull ?? const <LedgerEntry>[];
    final debts = ref.watch(debtsProvider).valueOrNull ?? const <Debt>[];
    final debtEntries =
        ref.watch(debtLedgerEntriesProvider).valueOrNull ?? const <DebtLedgerEntry>[];
    final debtStatuses = watchExpenseDebtStatuses(ref);

    final loading = (entriesAsync.isLoading && allEntries.isEmpty) ||
        (groupsAsync.isLoading && groups.isEmpty);

    final entries = allEntries
        .where((e) => keyInRange(e.occurredOn, startKey, endKey))
        .toList();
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
    final rangeText = startKey == endKey
        ? formatDate(startKey, locale)
        : formatPeriodLabel(startKey, endKey, locale);

    return Scaffold(
      body: Column(
        children: [
          AppScreenHeader(
            title: s.navSummary,
            subtitle: s.summarySubtitle,
            actions: [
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
                      _RangeSelector(
                        preset: _preset,
                        startKey: startKey,
                        endKey: endKey,
                        rangeText: rangeText,
                        onPreset: (preset) => _selectPreset(preset, today),
                      ),
                      const SizedBox(height: 14),
                      _TotalsField(
                        labelExpense: s.summaryExpense,
                        labelIncome: s.summaryIncome,
                        labelNet: s.summaryNet,
                        totalExpense: totalExpense,
                        totalIncome: totalIncome,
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
                                  color: AppColors.amberInk,
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 36,
                                color: AppColors.rule,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _DebtMini(
                                  label: s.summaryDebtReceivable,
                                  amount: debtReceivable,
                                  color: AppColors.mintDeep,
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
                                color: AppColors.muted,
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
                          const Padding(
                            padding: EdgeInsets.only(top: 1.5),
                            child: Icon(Icons.info_outline_rounded,
                                size: 14, color: AppColors.muted),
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
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  (String, String) _rangeFor(_RangePreset preset, DateTime today) {
    switch (preset) {
      case _RangePreset.today:
        final key = dateKey(today);
        return (key, key);
      case _RangePreset.last7:
        return (dateKey(addDays(today, -6)), dateKey(today));
      case _RangePreset.last30:
        return (dateKey(addDays(today, -29)), dateKey(today));
      case _RangePreset.thisMonth:
        return (
          dateKey(DateTime(today.year, today.month, 1)),
          dateKey(DateTime(today.year, today.month + 1, 0)),
        );
      case _RangePreset.lastMonth:
        return (
          dateKey(DateTime(today.year, today.month - 1, 1)),
          dateKey(DateTime(today.year, today.month, 0)),
        );
      case _RangePreset.custom:
        final key = dateKey(today);
        return (key, key);
    }
  }

  Future<void> _selectPreset(_RangePreset preset, DateTime today) async {
    if (preset == _RangePreset.custom) {
      final currentStart = parseDateKey(_startKey!);
      final currentEnd = parseDateKey(_endKey!);
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2015),
        lastDate: DateTime(2100),
        initialDateRange: DateTimeRange(
          start: currentStart.isBefore(DateTime(2015)) ? DateTime(2015) : currentStart,
          end: currentEnd.isAfter(DateTime(2100)) ? DateTime(2100) : currentEnd,
        ),
        saveText: context.s.save,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _preset = _RangePreset.custom;
        _startKey = dateKey(picked.start);
        _endKey = dateKey(picked.end);
      });
      return;
    }
    final range = _rangeFor(preset, today);
    setState(() {
      _preset = preset;
      _startKey = range.$1;
      _endKey = range.$2;
    });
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
}

class _RangeSelector extends StatelessWidget {
  final _RangePreset preset;
  final String startKey;
  final String endKey;
  final String rangeText;
  final ValueChanged<_RangePreset> onPreset;

  const _RangeSelector({
    required this.preset,
    required this.startKey,
    required this.endKey,
    required this.rangeText,
    required this.onPreset,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final options = [
      (_RangePreset.today, s.rangeToday, Icons.today_rounded),
      (_RangePreset.last7, s.range7, null),
      (_RangePreset.last30, s.range30, null),
      (_RangePreset.thisMonth, s.rangeThisMonth, null),
      (_RangePreset.lastMonth, s.rangeLastMonth, null),
      (_RangePreset.custom, s.rangeCustom, Icons.calendar_month_rounded),
    ];
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 0,
            children: [
              for (final option in options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: HumSelectPill(
                    label: option.$2,
                    selected: preset == option.$1,
                    icon: option.$3,
                    dense: true,
                    onTap: () => onPreset(option.$1),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.date_range_rounded,
                  size: 18, color: AppColors.ink2),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  rangeText,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TotalsField extends StatelessWidget {
  final String labelExpense;
  final String labelIncome;
  final String labelNet;
  final int totalExpense;
  final int totalIncome;
  final int net;

  const _TotalsField({
    required this.labelExpense,
    required this.labelIncome,
    required this.labelNet,
    required this.totalExpense,
    required this.totalIncome,
    required this.net,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TornPaper(
      tornBottom: true,
      amplitude: 6,
      tooth: 14,
      seed: 51,
      color: AppColors.pear,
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
                  color: AppColors.ink.withAlpha(44),
                ),
                Expanded(
                  child: _FieldFigure(
                    label: labelIncome,
                    amount: totalIncome,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: AppColors.ink.withAlpha(34)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(labelNet, style: theme.textTheme.titleSmall),
                ),
                Text(
                  '${net > 0 ? '+' : ''}${formatRupiah(net)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: net < 0 ? AppColors.danger : AppColors.ink,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.ink2,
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
              color: AppColors.ink,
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
    final ratio = total <= 0 ? 0.0 : amount / total;
    final percent = (ratio * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          GroupMark(
            name: group?.name ?? '?',
            colorValue: group?.colorValue,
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
                        color: AppColors.ink,
                        trackColor: AppColors.paper3,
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
                  color: AppColors.mintSoft,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: const [
                    BoxShadow(
                      color: AppColors.edge,
                      offset: Offset(0, 2),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: const Text(
                  '+',
                  style: TextStyle(
                    fontFamily: 'Chillax',
                    fontWeight: FontWeight.w600,
                    fontSize: 22,
                    height: 1.0,
                    color: AppColors.mintDeep,
                  ),
                ),
              )
            else
              GroupMark(
                name: group?.name ?? '?',
                colorValue: group?.colorValue,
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
                            color: AppColors.ink2,
                          ),
                          overflow: TextOverflow.ellipsis,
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
                color: isIncome ? AppColors.mintDeep : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
