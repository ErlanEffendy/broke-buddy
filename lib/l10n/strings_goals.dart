import 'package:flutter/widgets.dart';

/// Visible copy for savings goals, group insights surfaces, entry repeat and
/// undo. Kept in a separate file so peers can add features without touching
/// the shared string table.
class GoalsStrings {
  final bool isId;
  const GoalsStrings(this.isId);

  // Savings goals section and cards
  String get goalsTitle => isId ? 'Tujuan menabung' : 'Savings goals';
  String get goalsEmptyBody => isId
      ? 'Sisihkan uang sedikit demi sedikit untuk rencana penting.'
      : 'Set aside money a little at a time for what matters.';
  String get goalAddShort => isId ? 'Tambah' : 'Add';
  String get goalSavedLabel => isId ? 'Terkumpul' : 'Saved';
  String goalSavedOf(String saved, String target) =>
      isId ? '$saved dari $target' : '$saved of $target';
  String goalOfTarget(String target) => isId ? 'dari $target' : 'of $target';
  String goalRemaining(String amount) =>
      isId ? 'Kurang $amount' : '$amount to go';
  String get goalAchieved => isId ? 'Target tercapai' : 'Goal reached';
  String goalTargetDate(String date) => 'Target $date';
  String goalSuggestionMonthly(String amount) =>
      isId ? 'Sisihkan $amount/bulan' : 'Set aside $amount/month';
  String goalSuggestionDueToday(String amount) =>
      isId ? '$amount jatuh tempo hari ini' : '$amount due today';
  String goalSuggestionOverdue(String amount) => isId
      ? 'Lewat tenggat, $amount perlu disisihkan'
      : 'Overdue, $amount due now';
  String get goalArchivedBadge => isId ? 'Diarsipkan' : 'Archived';
  String get goalArchivedSection =>
      isId ? 'Tujuan diarsipkan' : 'Archived goals';
  String get goalNoActive =>
      isId ? 'Belum ada tujuan aktif.' : 'No active goals yet.';
  String get goalArchivedHint => isId
      ? 'Pulihkan tujuan ini untuk menambah atau menarik dana.'
      : 'Restore this goal to add or withdraw funds.';

  // Detail sheet
  String get goalDetailTitle => isId ? 'Detail tujuan' : 'Goal details';
  String get goalAddFunds => isId ? 'Tambah dana' : 'Add funds';
  String get goalWithdraw => isId ? 'Tarik dana' : 'Withdraw';
  String get goalArchiveAction => isId ? 'Arsipkan' : 'Archive';
  String get goalRestoreAction => isId ? 'Pulihkan' : 'Restore';
  String get goalDeleteAction => isId ? 'Hapus tujuan' : 'Delete goal';
  String get goalDeleteConfirmTitle =>
      isId ? 'Hapus tujuan ini?' : 'Delete this goal?';
  String get goalDeleteConfirmBody => isId
      ? 'Tujuan beserta seluruh riwayat setorannya akan dihapus.'
      : 'The goal and all of its contribution history will be removed.';
  String get goalDeletedSnack => isId ? 'Tujuan dihapus.' : 'Goal deleted.';
  String get goalArchivedSnack =>
      isId ? 'Tujuan diarsipkan.' : 'Goal archived.';
  String get goalRestoredSnack =>
      isId ? 'Tujuan dipulihkan.' : 'Goal restored.';
  String get goalSavedSnack => isId ? 'Tujuan tersimpan.' : 'Goal saved.';
  String get goalContributionAdded =>
      isId ? 'Dana ditambahkan.' : 'Funds added.';
  String get goalContributionWithdrawn =>
      isId ? 'Dana ditarik.' : 'Funds withdrawn.';
  String get goalContributionDeletedSnack =>
      isId ? 'Setoran dihapus.' : 'Contribution deleted.';
  String get goalContributionHistoryTitle =>
      isId ? 'Riwayat setoran' : 'Contribution history';
  String get goalContributionEmpty =>
      isId ? 'Belum ada setoran.' : 'No contributions yet.';
  String get goalContributionDeleteTitle =>
      isId ? 'Hapus setoran ini?' : 'Delete this contribution?';
  String get goalContributionDeleteBody => isId
      ? 'Saldo tujuan akan dihitung ulang.'
      : 'The goal balance will be recalculated.';

  // Contribution sheet
  String get goalContributionDepositTitle => isId ? 'Tambah dana' : 'Add funds';
  String get goalContributionWithdrawTitle =>
      isId ? 'Tarik dana' : 'Withdraw funds';
  String get goalContributionAmountLabel => isId ? 'Nominal' : 'Amount';
  String get goalContributionAmountHint =>
      isId ? 'cth. 100000 atau 50rb + 25rb' : 'e.g. 100000 or 50rb + 25rb';
  String get goalContributionDateLabel => isId ? 'Tanggal' : 'Date';
  String get goalContributionNoteLabel =>
      isId ? 'Catatan (opsional)' : 'Note (optional)';
  String get goalContributionNoteHint =>
      isId ? 'cth. Sisihan bulan ini' : 'e.g. Monthly top-up';
  String goalAvailableToWithdraw(String amount) =>
      isId ? 'Saldo tersedia $amount' : 'Available balance $amount';
  String goalCurrentBalance(String amount) =>
      isId ? 'Saldo saat ini $amount' : 'Current balance $amount';

  // Goal form
  String get goalNewTitle => isId ? 'Tujuan baru' : 'New goal';
  String get goalEditTitle => isId ? 'Edit tujuan' : 'Edit goal';
  String get goalFormNameLabel => isId ? 'Nama tujuan' : 'Goal name';
  String get goalFormNameHint =>
      isId ? 'cth. Dana darurat' : 'e.g. Emergency fund';
  String get goalFormTargetLabel => isId ? 'Target nominal' : 'Target amount';
  String get goalFormTargetHint =>
      isId ? 'cth. 5000000 atau 5jt' : 'e.g. 5000000 or 5jt';
  String get goalFormTargetDateLabel =>
      isId ? 'Tanggal target (opsional)' : 'Target date (optional)';
  String get goalFormNoDate => isId ? 'Tanpa tanggal target' : 'No target date';
  String get goalFormClearDate => isId ? 'Hapus tanggal' : 'Clear date';
  String get goalFormIconLabel => isId ? 'Ikon' : 'Icon';
  String get goalFormIconNone => isId ? 'Huruf awal' : 'Initial letter';
  String get goalFormColorLabel => isId ? 'Warna' : 'Color';
  String get goalFormNoteLabel =>
      isId ? 'Catatan (opsional)' : 'Note (optional)';
  String get goalFormNoteHint =>
      isId ? 'Untuk apa kamu menabung?' : 'What are you saving for?';
  String get goalFormSaveNew => isId ? 'Buat tujuan' : 'Create goal';
  String get goalFormSaveEdit => isId ? 'Simpan perubahan' : 'Save changes';

  // Summary card
  String get goalTotalSaved => isId ? 'Total terkumpul' : 'Total saved';
  String goalSummaryMore(int count) =>
      isId ? '+$count tujuan lainnya' : '+$count more';

  // Groups and group detail insight surfaces
  String safePerDay(String amount) =>
      isId ? 'Aman belanja ± $amount/hari' : 'Safe to spend ≈ $amount/day';
  String get safeOverspent =>
      isId ? 'Melebihi budget periode ini' : 'Over budget this period';
  String get forecastTitle =>
      isId ? 'Perkiraan pengeluaran' : 'Spending forecast';
  String get forecastStatusOnTrack => isId ? 'Sesuai budget' : 'On track';
  String get forecastStatusTight => isId ? 'Bisa lewat budget' : 'May go over';
  String get forecastStatusOverNow =>
      isId ? 'Sudah lewat budget' : 'Over budget now';
  String get forecastNoSpend => isId
      ? 'Belum ada pengeluaran di periode ini.'
      : 'No spending yet this period.';
  String forecastProjected(String amount) =>
      isId ? 'Perkiraan $amount' : 'Projected $amount';
  String forecastOverBy(String amount) =>
      isId ? 'Perkiraan lewat $amount' : 'Projected $amount over';
  String forecastRunsOut(String date) =>
      isId ? 'Budget bisa habis pada $date' : 'Budget may run out on $date';

  // Group detail additions
  String get periodRecapAction => isId ? 'Lihat rekap' : 'View recap';
  String get entryRepeatAction => isId ? 'Ulangi' : 'Repeat';
  String get repeatEntryTitle => isId ? 'Ulangi catatan' : 'Repeat entry';
  String get undoAction => isId ? 'Urungkan' : 'Undo';
  String get entryRestored => isId ? 'Catatan dipulihkan.' : 'Entry restored.';

  // Errors
  String get errorNameRequired =>
      isId ? 'Nama tujuan wajib diisi.' : 'Goal name is required.';
  String get errorNameTooLong =>
      isId ? 'Nama tujuan terlalu panjang.' : 'Goal name is too long.';
  String get errorInvalidTargetAmount =>
      isId ? 'Target harus lebih dari 0.' : 'Target must be greater than 0.';
  String get errorInvalidAmount => isId
      ? 'Masukkan nominal yang valid dan lebih dari 0.'
      : 'Enter a valid amount greater than 0.';
  String get errorNonPositiveAmount =>
      isId ? 'Nominal harus lebih dari 0.' : 'Amount must be greater than 0.';
  String get errorDivisionByZero =>
      isId ? 'Tidak bisa dibagi nol.' : 'Cannot divide by zero.';
  String get errorAmountTooLarge =>
      isId ? 'Nominal terlalu besar.' : 'Amount is too large.';
  String get errorInvalidDate =>
      isId ? 'Tanggal tidak valid.' : 'Date is invalid.';
  String get errorGoalNotFound =>
      isId ? 'Tujuan tidak ditemukan.' : 'Goal not found.';
  String get errorGoalArchived => isId
      ? 'Tujuan ini diarsipkan. Pulihkan dulu.'
      : 'This goal is archived. Restore it first.';
  String get errorInsufficientGoalBalance =>
      isId ? 'Saldo tujuan tidak cukup.' : 'Not enough balance in this goal.';
  String get errorContributionNotFound =>
      isId ? 'Setoran tidak ditemukan.' : 'Contribution not found.';
  String get errorEntryNotDeleted =>
      isId ? 'Catatan sudah aktif kembali.' : 'Entry is already active.';
  String get errorGroupArchived => isId
      ? 'Grup ini diarsipkan. Pulihkan grup dulu.'
      : 'This group is archived. Restore the group first.';
  String get errorPeriodMissing => isId
      ? 'Tidak ada periode untuk tanggal catatan ini.'
      : 'No period covers this entry date.';
}

extension GoalsStringsContext on BuildContext {
  GoalsStrings get gS =>
      GoalsStrings(Localizations.localeOf(this).languageCode == 'id');
}
