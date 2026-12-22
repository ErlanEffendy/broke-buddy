import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'theme.dart';
import 'widgets.dart';

/// Live linked-debt statuses keyed by expense entry id. Use inside build().
Map<String, ExpenseDebtStatus> watchExpenseDebtStatuses(WidgetRef ref) {
  final debts = ref.watch(debtsProvider).valueOrNull ?? const <Debt>[];
  final people = ref.watch(peopleProvider).valueOrNull ?? const <Person>[];
  final debtEntries =
      ref.watch(debtLedgerEntriesProvider).valueOrNull ??
          const <DebtLedgerEntry>[];
  return buildExpenseDebtStatuses(
    debtEntries: debtEntries,
    debts: debts,
    people: people,
  );
}

/// Snapshot of linked-debt statuses for callbacks/actions.
Map<String, ExpenseDebtStatus> readExpenseDebtStatuses(WidgetRef ref) {
  final debts = ref.read(debtsProvider).valueOrNull ?? const <Debt>[];
  final people = ref.read(peopleProvider).valueOrNull ?? const <Person>[];
  final debtEntries =
      ref.read(debtLedgerEntriesProvider).valueOrNull ??
          const <DebtLedgerEntry>[];
  return buildExpenseDebtStatuses(
    debtEntries: debtEntries,
    debts: debts,
    people: people,
  );
}

/// Compact pills showing which person the expense is linked to and its live
/// paid/unpaid status.
class ExpenseDebtPills extends StatelessWidget {
  final ExpenseDebtStatus status;
  final bool dense;

  const ExpenseDebtPills({
    super.key,
    required this.status,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final iOwe = status.direction == DebtKeys.iOwe;
    final linkLabel = iOwe
        ? s.debtLinkIOwe(status.personName)
        : s.debtLinkOwedToMe(status.personName);
    final String stateLabel;
    final Color stateFg;
    final Color stateBg;
    switch (status.state) {
      case ExpenseDebtState.paid:
        stateLabel = s.debtStatusPaid;
        stateFg = AppColors.mintDeep;
        stateBg = AppColors.mintSoft;
      case ExpenseDebtState.partial:
        stateLabel = '${s.debtStatusPartial}, '
            '${s.debtStatusPartialDetail(formatRupiah(status.remaining))}';
        stateFg = AppColors.amberInk;
        stateBg = AppColors.sugar;
      case ExpenseDebtState.unpaid:
        stateLabel = s.debtStatusUnpaid;
        stateFg = AppColors.amberInk;
        stateBg = AppColors.sandSoft;
    }
    final padding = dense
        ? const EdgeInsets.symmetric(horizontal: 7, vertical: 3)
        : const EdgeInsets.symmetric(horizontal: 9, vertical: 5);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        Pill(
          label: linkLabel,
          foreground: iOwe ? AppColors.amberInk : AppColors.mintDeep,
          background: iOwe ? AppColors.sandSoft : AppColors.mintSoft,
          padding: padding,
        ),
        Pill(
          label: stateLabel,
          foreground: stateFg,
          background: stateBg,
          padding: padding,
        ),
      ],
    );
  }
}
