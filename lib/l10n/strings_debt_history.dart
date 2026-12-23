import 'package:flutter/widgets.dart';

/// Localized copy for the all-debts History screen and the active-only
/// empty state on the main Debts screen.
class DebtHistoryStrings {
  final bool isId;

  const DebtHistoryStrings(this.isId);

  // Header + empty states
  String get historyTitle => isId ? 'Riwayat utang' : 'Debt history';
  String get historyTooltip => isId ? 'Riwayat utang' : 'Debt history';
  String get historySubtitle => isId
      ? 'Semua utang, termasuk yang sudah lunas.'
      : 'All debts, including settled ones.';
  String get accountsTitle => isId ? 'Akun utang' : 'Debt accounts';
  String get transactionsTitle => isId ? 'Transaksi' : 'Transactions';
  String get noActiveTitle => isId ? 'Tidak ada utang aktif' : 'No active debts';
  String get noActiveBody => isId
      ? 'Semua utang sudah lunas. Buka Riwayat untuk melihat utang yang sudah selesai.'
      : 'All debts are settled. Open History to see completed debts.';
  String get openHistoryButton => isId ? 'Buka riwayat' : 'Open history';
  String get emptyTitle =>
      isId ? 'Belum ada riwayat utang' : 'No debt history yet';
  String get emptyBody => isId
      ? 'Catat utang atau piutang untuk mulai mengisi riwayat.'
      : 'Record a debt or loan to start building history.';
  String get filteredEmpty =>
      isId ? 'Tidak ada utang yang cocok dengan filter ini.' : 'No debts match this filter.';
  String get transactionsEmpty => isId
      ? 'Tidak ada transaksi untuk filter ini.'
      : 'No transactions for this filter.';
  String accountCount(int count) =>
      isId ? '$count akun' : (count == 1 ? '1 account' : '$count accounts');
  String transactionCount(int count) => isId
      ? '$count transaksi'
      : (count == 1 ? '1 transaction' : '$count transactions');
}

extension DebtHistoryStringsContext on BuildContext {
  DebtHistoryStrings get dhS =>
      DebtHistoryStrings(Localizations.localeOf(this).languageCode == 'id');
}
