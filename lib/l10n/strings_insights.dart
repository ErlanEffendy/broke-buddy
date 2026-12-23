import 'package:flutter/widgets.dart';

/// Visible copy for the Insights + Recap surfaces, kept in both languages
/// alongside the core [AppStrings] catalogue without touching that file.
class InsightsStrings {
  final bool isId;

  const InsightsStrings(this.isId);

  // Brand
  String get brandName => 'Broke Buddy';

  // Safe to spend
  String get safeToday => isId ? 'Aman hari ini' : 'Safe to spend today';
  String get safeSheetSubtitle => isId
      ? 'Jatah harian sampai akhir periode'
      : 'Daily allowance until the period ends';
  String get safeEmptyTitle =>
      isId ? 'Belum ada budget aktif' : 'No active budgets yet';
  String get safeEmptyBody => isId
      ? 'Atur budget di grup untuk melihat batas aman harianmu.'
      : 'Set a budget on a group to see your daily safe allowance.';
  String get perDaySuffix => isId ? '/hari' : '/day';
  String get totalPerDayLabel =>
      isId ? 'Total aman per hari' : 'Total safe per day';
  String groupCount(int count) =>
      isId ? '$count grup' : (count == 1 ? '1 group' : '$count groups');
  String overBudgetCount(int count) => isId
      ? '$count grup lewat budget'
      : (count == 1 ? '1 group over budget' : '$count groups over budget');
  String get overBudgetBadge => isId ? 'Lewat budget' : 'Over budget';
  String get remainingShort => isId ? 'Sisa' : 'Left';
  String get overShort => isId ? 'Lewat' : 'Over';

  // Weekly recap
  String get weeklyRecapBannerTitle =>
      isId ? 'Rekap minggu lalu' : 'Last week recap';
  String weeklyRecapBannerSpent(String amount) =>
      isId ? 'Keluar $amount' : 'Spent $amount';
  String get dismissTooltip => isId ? 'Tutup' : 'Dismiss';
  String get weeklyRecapTitle => isId ? 'Rekap mingguan' : 'Weekly recap';
  String get recapTitle => isId ? 'Rekap' : 'Recaps';
  String get weeklyRecapButton =>
      isId ? 'Rekap minggu lalu' : 'Last week recap';
  String get completedRecapsLabel =>
      isId ? 'Periode selesai' : 'Completed periods';
  String get completedRecapsEmpty =>
      isId ? 'Belum ada periode selesai.' : 'No completed periods yet.';
  String get spentLabel => isId ? 'Pengeluaran' : 'Spent';
  String get spentBudgetLabel => isId ? 'Terpakai' : 'Spent';
  String get incomeLabel => isId ? 'Pemasukan' : 'Income';
  String get netLabel => isId ? 'Arus bersih' : 'Net flow';
  String get budgetLabel => isId ? 'Budget' : 'Budget';
  String get noBudgetBadge => isId ? 'Tanpa budget' : 'No budget';
  String get withinBudgetBadge =>
      isId ? 'Masih di dalam budget' : 'Within budget';
  String get topGroupLabel => isId ? 'Grup terbesar' : 'Top group';
  String get biggestExpenseLabel =>
      isId ? 'Pengeluaran terbesar' : 'Biggest expense';
  String get noneYet => isId ? 'Belum ada' : 'None yet';
  String get transactionsLabel => isId ? 'Transaksi' : 'Transactions';
  String transactionCount(int count) => isId
      ? '$count transaksi'
      : (count == 1 ? '1 transaction' : '$count transactions');
  String get noSpendDaysLabel =>
      isId ? 'Hari tanpa belanja' : 'No-spend days';
  String noSpendDaysOfWeek(int days) =>
      isId ? '$days dari 7 hari' : '$days of 7 days';
  String get deltaVsLastWeek =>
      isId ? 'Dibanding minggu lalu' : 'Compared with last week';
  String deltaUpLastWeek(String amount) => isId
      ? 'Naik $amount dari minggu lalu'
      : 'Up $amount from last week';
  String deltaDownLastWeek(String amount) => isId
      ? 'Turun $amount dari minggu lalu'
      : 'Down $amount from last week';
  String get deltaSameLastWeek =>
      isId ? 'Sama seperti minggu lalu' : 'Same as last week';
  String get previousWeekLabel => isId ? 'Minggu lalu' : 'Last week';
  String get share => isId ? 'Bagikan' : 'Share';
  String get shareFailed => isId
      ? 'Gagal membagikan rekap. Coba lagi.'
      : 'Could not share the recap. Please try again.';
  String get shareWeeklySubject =>
      isId ? 'Rekap mingguan Broke Buddy' : 'Broke Buddy weekly recap';
  String get sharePeriodSubject =>
      isId ? 'Rekap periode Broke Buddy' : 'Broke Buddy period recap';

  // Period recap
  String get periodRecapTitle => isId ? 'Rekap periode' : 'Period recap';
  String get previousPeriodLabel =>
      isId ? 'Periode sebelumnya' : 'Previous period';
  String get noPreviousPeriod =>
      isId ? 'Belum ada periode sebelumnya' : 'No previous period';
  String deltaUpPrevious(String amount) => isId
      ? 'Naik $amount dari periode lalu'
      : 'Up $amount from the previous period';
  String deltaDownPrevious(String amount) => isId
      ? 'Turun $amount dari periode lalu'
      : 'Down $amount from the previous period';
  String get deltaSamePrevious =>
      isId ? 'Sama seperti periode lalu' : 'Same as the previous period';
  String get deltaVsPreviousPeriod =>
      isId ? 'Dibanding periode lalu' : 'Compared with the previous period';
  String get groupFallback => isId ? 'Grup' : 'Group';

  // Summary insights
  String get insightsTitle => isId ? 'Wawasan' : 'Insights';
  String get forecastTitle => isId ? 'Proyeksi' : 'Forecast';
  String projectedSpend(String amount) =>
      isId ? 'Proyeksi $amount' : 'Projected $amount';
  String get forecastOnTrack => isId ? 'Sesuai jalur' : 'On track';
  String get forecastOverNow => isId ? 'Sudah lewat' : 'Over budget';
  String get forecastOverProjected =>
      isId ? 'Proyeksi lewat' : 'Projected over';
  String runsOutOn(String date) =>
      isId ? 'Habis pada $date' : 'Runs out on $date';
  String moreGroups(int count) => isId
      ? '+$count grup lain'
      : (count == 1 ? '+1 more group' : '+$count more groups');

  // Net debt trend
  String get netDebtTitle => isId ? 'Tren utang bersih' : 'Net debt trend';
  String get netDebtSubtitle => isId ? '6 bulan terakhir' : 'Last 6 months';
  String get netDebtLabel => isId ? 'Utang bersih' : 'Net debt';
  String get netReceivableLabel => isId ? 'Piutang bersih' : 'Net receivable';
  String get netZeroLabel => isId ? 'Seimbang' : 'Balanced';
  String get netDebtSheetTitle =>
      isId ? 'Tren utang bersih' : 'Net debt trend';
  String get netDebtSeriesLabel =>
      isId ? 'Rincian bulanan' : 'Monthly breakdown';
  String get netColumnLabel => isId ? 'Bersih' : 'Net';
  String netBarSemantics(String month, String amount) => isId
      ? '$month, utang bersih $amount'
      : '$month, net debt $amount';

  // Entry delete undo
  String get undo => isId ? 'Urungkan' : 'Undo';
}

extension InsightsStringsContext on BuildContext {
  InsightsStrings get iS =>
      InsightsStrings(Localizations.localeOf(this).languageCode == 'id');
}
