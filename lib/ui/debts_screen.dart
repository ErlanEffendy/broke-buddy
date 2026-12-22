import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'entry_form_sheet.dart';
import 'hum.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

enum _DirectionFilter { all, owe, receivable }

enum _StatusFilter { active, paid, all }

class _DebtView {
  final Debt debt;
  final Person person;
  final int balance;

  const _DebtView({
    required this.debt,
    required this.person,
    required this.balance,
  });
}

class _DebtActionRequest {
  final EntryType type;
  final String personName;

  const _DebtActionRequest(this.type, this.personName);
}

class DebtsScreen extends ConsumerStatefulWidget {
  const DebtsScreen({super.key});

  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends ConsumerState<DebtsScreen> {
  _DirectionFilter _directionFilter = _DirectionFilter.all;
  _StatusFilter _statusFilter = _StatusFilter.active;

  List<_DebtView> _views(
    List<Debt> debts,
    List<Person> people,
    List<DebtLedgerEntry> entries,
  ) {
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
      final balance = computeDebtBalance(debtEntries);
      result.add(_DebtView(debt: debt, person: person, balance: balance));
    }
    result.sort((a, b) => b.balance.compareTo(a.balance));
    return result;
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
    final request = await showAppSheet<_DebtActionRequest>(
      context: context,
      builder: (_) => _DebtDetailSheet(
        debtId: view.debt.id,
        personName: view.person.name,
        direction: view.debt.direction,
      ),
    );
    if (request != null && mounted) {
      await _openDebtAction(request);
    }
  }

  Widget _settingsAction(BuildContext context) {
    return CircleIconButton(
      icon: Icons.settings_outlined,
      tooltip: context.s.settingsTitle,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final debtsAsync = ref.watch(debtsProvider);
    final peopleAsync = ref.watch(peopleProvider);
    final entriesAsync = ref.watch(debtLedgerEntriesProvider);
    final debts = debtsAsync.valueOrNull ?? const <Debt>[];
    final people = peopleAsync.valueOrNull ?? const <Person>[];
    final entries = entriesAsync.valueOrNull ?? const <DebtLedgerEntry>[];
    final loading = debtsAsync.isLoading &&
        peopleAsync.isLoading &&
        entriesAsync.isLoading;
    final allViews = _views(debts, people, entries);
    final activeViews = allViews.where((v) => v.balance > 0).toList();
    final totalOwe = activeViews
        .where((v) => v.debt.direction == DebtKeys.iOwe)
        .fold<int>(0, (sum, v) => sum + v.balance);
    final totalReceivable = activeViews
        .where((v) => v.debt.direction == DebtKeys.owedToMe)
        .fold<int>(0, (sum, v) => sum + v.balance);
    final filtered = allViews.where((view) {
      final directionOk = switch (_directionFilter) {
        _DirectionFilter.all => true,
        _DirectionFilter.owe => view.debt.direction == DebtKeys.iOwe,
        _DirectionFilter.receivable =>
          view.debt.direction == DebtKeys.owedToMe,
      };
      final statusOk = switch (_statusFilter) {
        _StatusFilter.active => view.balance > 0,
        _StatusFilter.paid => view.balance <= 0,
        _StatusFilter.all => true,
      };
      return directionOk && statusOk;
    }).toList();
    final owe = filtered
        .where((v) => v.debt.direction == DebtKeys.iOwe)
        .toList();
    final receivable = filtered
        .where((v) => v.debt.direction == DebtKeys.owedToMe)
        .toList();
    final hasAnyDebt = allViews.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.transparent,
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
            actions: [_settingsAction(context)],
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : !hasAnyDebt
                    ? EmptyState(
                        glyph: 'Rp',
                        field: AppColors.sandLight,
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
                                    color: AppColors.amberInk,
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 48,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 12),
                                  color: AppColors.rule,
                                ),
                                Expanded(
                                  child: _TotalFigure(
                                    label: s.debtsReceivable,
                                    amount: totalReceivable,
                                    color: AppColors.mintDeep,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            s.debtsFilterDirection,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              HumSelectPill(
                                key: const Key('debts_filter_direction_all'),
                                label: s.debtsFilterAll,
                                selected:
                                    _directionFilter == _DirectionFilter.all,
                                dense: true,
                                onTap: () => setState(
                                  () => _directionFilter = _DirectionFilter.all,
                                ),
                              ),
                              HumSelectPill(
                                key: const Key('debts_filter_direction_owe'),
                                label: s.debtsOwe,
                                selected:
                                    _directionFilter == _DirectionFilter.owe,
                                dense: true,
                                onTap: () => setState(
                                  () => _directionFilter = _DirectionFilter.owe,
                                ),
                              ),
                              HumSelectPill(
                                key: const Key(
                                  'debts_filter_direction_receivable',
                                ),
                                label: s.debtsReceivable,
                                selected: _directionFilter ==
                                    _DirectionFilter.receivable,
                                dense: true,
                                onTap: () => setState(
                                  () => _directionFilter =
                                      _DirectionFilter.receivable,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            s.debtsFilterStatus,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              HumSelectPill(
                                key: const Key('debts_filter_status_active'),
                                label: s.debtsFilterActive,
                                selected:
                                    _statusFilter == _StatusFilter.active,
                                dense: true,
                                onTap: () => setState(
                                  () => _statusFilter = _StatusFilter.active,
                                ),
                              ),
                              HumSelectPill(
                                key: const Key('debts_filter_status_paid'),
                                label: s.debtStatusPaid,
                                selected: _statusFilter == _StatusFilter.paid,
                                dense: true,
                                onTap: () => setState(
                                  () => _statusFilter = _StatusFilter.paid,
                                ),
                              ),
                              HumSelectPill(
                                key: const Key('debts_filter_status_all'),
                                label: s.debtsFilterAll,
                                selected: _statusFilter == _StatusFilter.all,
                                dense: true,
                                onTap: () => setState(
                                  () => _statusFilter = _StatusFilter.all,
                                ),
                              ),
                            ],
                          ),
                          if (filtered.isEmpty) ...[
                            const SizedBox(height: 22),
                            AppCard(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                s.debtsFilterEmpty,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AppColors.muted,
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
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.ink2,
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
  final VoidCallback onTap;

  const _DebtCard({required this.view, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final isOwe = view.debt.direction == DebtKeys.iOwe;
    final color = isOwe ? AppColors.amberInk : AppColors.mintDeep;
    final settled = view.balance <= 0;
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
                        foreground: AppColors.mintDeep,
                        background: AppColors.mintSoft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatRupiah(view.balance),
            style: theme.textTheme.titleSmall?.copyWith(
              color: settled ? AppColors.muted : color,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 2),
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}

class _DebtDetailSheet extends ConsumerStatefulWidget {
  final String debtId;
  final String personName;
  final String direction;

  const _DebtDetailSheet({
    required this.debtId,
    required this.personName,
    required this.direction,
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

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final entriesAsync = ref.watch(debtLedgerEntriesProvider);
    final entries = (entriesAsync.valueOrNull ?? const <DebtLedgerEntry>[])
        .where((e) => e.debtId == widget.debtId)
        .toList();
    final groups = ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final ledgerEntries =
        ref.watch(ledgerEntriesProvider).valueOrNull ?? const <LedgerEntry>[];
    final groupsById = {for (final group in groups) group.id: group};
    final expensesById = {for (final entry in ledgerEntries) entry.id: entry};
    final balance = computeDebtBalance(entries);
    final isOwe = widget.direction == DebtKeys.iOwe;
    final color = isOwe ? AppColors.amberInk : AppColors.mintDeep;
    final settled = balance <= 0;

    void request(EntryType type) {
      Navigator.of(context).pop(
        _DebtActionRequest(type, widget.personName),
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: s.debtDetailTitle(widget.personName)),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TornPaper(
                    tornBottom: true,
                    amplitude: 5,
                    tooth: 12,
                    seed: 61,
                    color: isOwe ? AppColors.sandLight : AppColors.mintSoft,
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
                                    color: AppColors.ink2,
                                  ),
                                ),
                                if (settled)
                                  Pill(
                                    label: s.debtStatusPaid,
                                    foreground: AppColors.mintDeep,
                                    background: AppColors.mintSoft,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatRupiah(balance),
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 30,
                                letterSpacing: -0.6,
                                color: settled ? AppColors.muted : color,
                              ),
                            ),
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
                            isOwe
                                ? EntryType.debtBorrow
                                : EntryType.debtLend,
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
    final theme = Theme.of(context);
    final delta = debtEntryDelta(entry);
    final increasing = delta > 0;
    final color = increasing ? AppColors.amberInk : AppColors.mintDeep;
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
              color: increasing ? AppColors.sandSoft : AppColors.mintSoft,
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
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: AppColors.ink2),
                      ),
                    if (originLabel != null)
                      Text(
                        originLabel!,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: AppColors.muted),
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
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
