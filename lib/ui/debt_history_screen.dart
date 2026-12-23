import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/debt_plan_math.dart';
import '../domain/filter_state.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../l10n/strings_debt_history.dart';
import '../state/providers.dart';
import 'debt_plan_widgets.dart';
import 'filter_panel.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

/// Result returned when the user picks an account on the History screen.
class DebtHistorySelection {
  final String debtId;
  final String personName;
  final String direction;

  const DebtHistorySelection({
    required this.debtId,
    required this.personName,
    required this.direction,
  });
}

class _HistoryAccount {
  final Debt debt;
  final Person person;
  final int balance;
  final String? lastActivityKey;
  final List<DebtLedgerEntry> entries;

  const _HistoryAccount({
    required this.debt,
    required this.person,
    required this.balance,
    required this.lastActivityKey,
    required this.entries,
  });
}

/// All-time debt history with local (non-persisted) status and direction
/// filters. Tapping an account pops with a [DebtHistorySelection].
class DebtHistoryScreen extends ConsumerStatefulWidget {
  const DebtHistoryScreen({super.key});

  @override
  ConsumerState<DebtHistoryScreen> createState() => _DebtHistoryScreenState();
}

class _DebtHistoryScreenState extends ConsumerState<DebtHistoryScreen> {
  DebtStatusFilter _status = DebtStatusFilter.all;
  DebtDirectionFilter _direction = DebtDirectionFilter.all;

  int _compareAccounts(_HistoryAccount a, _HistoryAccount b) {
    final byActivity = (b.lastActivityKey ?? '').compareTo(
      a.lastActivityKey ?? '',
    );
    if (byActivity != 0) return byActivity;
    final byName = a.person.name.toLowerCase().compareTo(
      b.person.name.toLowerCase(),
    );
    if (byName != 0) return byName;
    return a.debt.id.compareTo(b.debt.id);
  }

  int _compareTransactions(DebtLedgerEntry a, DebtLedgerEntry b) {
    final byDate = b.occurredOn.compareTo(a.occurredOn);
    if (byDate != 0) return byDate;
    final byCreated = b.createdAt.compareTo(a.createdAt);
    if (byCreated != 0) return byCreated;
    final byOrder = b.orderKey.compareTo(a.orderKey);
    if (byOrder != 0) return byOrder;
    return b.id.compareTo(a.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final dhS = context.dhS;
    final palette = context.hum;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final today = dateOnly(ref.watch(ledgerServiceProvider).now);

    final debtsAsync = ref.watch(debtsProvider);
    final peopleAsync = ref.watch(peopleProvider);
    final entriesAsync = ref.watch(debtLedgerEntriesProvider);
    final ledgerEntries =
        ref.watch(ledgerEntriesProvider).valueOrNull ?? const <LedgerEntry>[];
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final debts = debtsAsync.valueOrNull ?? const <Debt>[];
    final people = peopleAsync.valueOrNull ?? const <Person>[];
    final entries =
        entriesAsync.valueOrNull ?? const <DebtLedgerEntry>[];
    final loading =
        debtsAsync.isLoading && peopleAsync.isLoading && entriesAsync.isLoading;

    final peopleById = {for (final person in people) person.id: person};
    final entriesByDebt = <String, List<DebtLedgerEntry>>{};
    for (final entry in entries) {
      entriesByDebt.putIfAbsent(entry.debtId, () => []).add(entry);
    }
    final allAccounts = <_HistoryAccount>[];
    for (final debt in debts) {
      final person = peopleById[debt.personId];
      if (person == null) continue;
      final debtEntries = entriesByDebt[debt.id];
      if (debtEntries == null || debtEntries.isEmpty) continue;
      final balance = computeDebtBalance(debtEntries);
      String? latest;
      for (final entry in debtEntries) {
        if (latest == null || entry.occurredOn.compareTo(latest) > 0) {
          latest = entry.occurredOn;
        }
      }
      allAccounts.add(
        _HistoryAccount(
          debt: debt,
          person: person,
          balance: balance,
          lastActivityKey: latest,
          entries: List.unmodifiable(debtEntries),
        ),
      );
    }
    allAccounts.sort(_compareAccounts);

    final accounts = allAccounts.where((account) {
      final statusOk = switch (_status) {
        DebtStatusFilter.all => true,
        DebtStatusFilter.active => account.balance > 0,
        DebtStatusFilter.paid => account.balance <= 0,
      };
      final directionOk = switch (_direction) {
        DebtDirectionFilter.all => true,
        DebtDirectionFilter.owe => account.debt.direction == DebtKeys.iOwe,
        DebtDirectionFilter.receivable =>
          account.debt.direction == DebtKeys.owedToMe,
      };
      return statusOk && directionOk;
    }).toList();

    final accountsById = {
      for (final account in accounts) account.debt.id: account,
    };
    final transactions = <DebtLedgerEntry>[
      for (final account in accounts) ...account.entries,
    ]..sort(_compareTransactions);
    final expensesById = {
      for (final entry in ledgerEntries) entry.id: entry,
    };
    final groupsById = {for (final group in groups) group.id: group};

    return Scaffold(
      backgroundColor: palette.transparent,
      body: Column(
        children: [
          AppScreenHeader(
            title: dhS.historyTitle,
            subtitle: dhS.historySubtitle,
            leading: CircleIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: s.back,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : allAccounts.isEmpty
                ? EmptyState(
                    glyph: 'Rp',
                    field: palette.sandLight,
                    title: dhS.emptyTitle,
                    body: dhS.emptyBody,
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
                    children: [
                      FilterSectionLabel(s.debtsFilterStatus),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          HumSelectPill(
                            key: const Key('history_filter_status_all'),
                            label: s.debtsFilterAll,
                            selected: _status == DebtStatusFilter.all,
                            dense: true,
                            onTap: () => setState(
                              () => _status = DebtStatusFilter.all,
                            ),
                          ),
                          HumSelectPill(
                            key: const Key('history_filter_status_active'),
                            label: s.debtsFilterActive,
                            selected: _status == DebtStatusFilter.active,
                            dense: true,
                            onTap: () => setState(
                              () => _status = DebtStatusFilter.active,
                            ),
                          ),
                          HumSelectPill(
                            key: const Key('history_filter_status_paid'),
                            label: s.debtStatusPaid,
                            selected: _status == DebtStatusFilter.paid,
                            dense: true,
                            onTap: () => setState(
                              () => _status = DebtStatusFilter.paid,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      FilterSectionLabel(s.debtsFilterDirection),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          HumSelectPill(
                            key: const Key('history_filter_direction_all'),
                            label: s.debtsFilterAll,
                            selected: _direction == DebtDirectionFilter.all,
                            dense: true,
                            onTap: () => setState(
                              () => _direction = DebtDirectionFilter.all,
                            ),
                          ),
                          HumSelectPill(
                            key: const Key('history_filter_direction_owe'),
                            label: s.debtsOwe,
                            selected: _direction == DebtDirectionFilter.owe,
                            dense: true,
                            onTap: () => setState(
                              () => _direction = DebtDirectionFilter.owe,
                            ),
                          ),
                          HumSelectPill(
                            key: const Key(
                              'history_filter_direction_receivable',
                            ),
                            label: s.debtsReceivable,
                            selected:
                                _direction == DebtDirectionFilter.receivable,
                            dense: true,
                            onTap: () => setState(
                              () => _direction = DebtDirectionFilter.receivable,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SectionHeader(
                        title: dhS.accountsTitle,
                        trailing: Text(
                          dhS.accountCount(accounts.length),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.muted,
                          ),
                        ),
                      ),
                      if (accounts.isEmpty)
                        AppCard(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            dhS.filteredEmpty,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: palette.muted,
                            ),
                          ),
                        )
                      else
                        for (final account in accounts)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _HistoryAccountCard(
                              key: Key('history_account_${account.debt.id}'),
                              account: account,
                              today: today,
                              onTap: () => Navigator.of(context).pop(
                                DebtHistorySelection(
                                  debtId: account.debt.id,
                                  personName: account.person.name,
                                  direction: account.debt.direction,
                                ),
                              ),
                            ),
                          ),
                      const SizedBox(height: 12),
                      SectionHeader(
                        title: dhS.transactionsTitle,
                        trailing: Text(
                          dhS.transactionCount(transactions.length),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.muted,
                          ),
                        ),
                      ),
                      if (transactions.isEmpty)
                        AppCard(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            dhS.transactionsEmpty,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.muted,
                            ),
                          ),
                        )
                      else
                        for (final entry in transactions)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _HistoryTxRow(
                              key: Key('history_tx_${entry.id}'),
                              entry: entry,
                              personName:
                                  accountsById[entry.debtId]?.person.name ?? '',
                              locale: locale,
                              originLabel: _historyOriginLabel(
                                entry,
                                expensesById,
                                groupsById,
                                s,
                              ),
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

String? _historyOriginLabel(
  DebtLedgerEntry entry,
  Map<String, LedgerEntry> expensesById,
  Map<String, ExpenseGroup> groupsById,
  AppStrings s,
) {
  if (entry.expenseId == null) return null;
  final expense = expensesById[entry.expenseId!];
  if (expense == null) return null;
  final group = expense.groupId == null ? null : groupsById[expense.groupId];
  return s.debtsOriginExpense(group?.name ?? s.typeExpense);
}

class _HistoryAccountCard extends StatelessWidget {
  final _HistoryAccount account;
  final DateTime today;
  final VoidCallback onTap;

  const _HistoryAccountCard({
    super.key,
    required this.account,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final theme = Theme.of(context);
    final isOwe = account.debt.direction == DebtKeys.iOwe;
    final color = isOwe ? palette.amberInk : palette.mintDeep;
    final settled = account.balance <= 0;
    final dueInfo = debtDueInfo(dueOn: account.debt.dueOn, today: today);
    final showDue = !settled && dueInfo.state != DebtDueState.none;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          GroupMark(name: account.person.name, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.person.name,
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 108),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                formatRupiah(settled ? 0 : account.balance),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: settled ? palette.muted : color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          Icon(Icons.chevron_right_rounded, color: palette.muted),
        ],
      ),
    );
  }
}

class _HistoryTxRow extends StatelessWidget {
  final DebtLedgerEntry entry;
  final String personName;
  final String locale;
  final String? originLabel;

  const _HistoryTxRow({
    super.key,
    required this.entry,
    required this.personName,
    required this.locale,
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
    final amountText =
        '${increasing ? '+' : '-'}${formatRupiah(entry.amount.abs())}';
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      personName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: palette.ink2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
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
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 108),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                amountText,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
