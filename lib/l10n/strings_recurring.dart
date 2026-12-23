import 'package:flutter/widgets.dart';

/// Localized copy for the recurring transactions manager, rule editor and
/// pending-review chat cards.
class RecurringStrings {
  final bool isId;
  const RecurringStrings(this.isId);

  // Manager
  String get recurringTitle =>
      isId ? 'Transaksi berulang' : 'Recurring transactions';
  String get managerSubtitle => isId
      ? 'Atur tagihan dan pemasukan yang berulang. Pilih dicatat otomatis atau dikonfirmasi dulu.'
      : 'Manage bills and income that repeat. Choose automatic posting or a quick review first.';
  String get addRule => isId ? 'Tambah aturan' : 'Add rule';
  String get emptyTitle =>
      isId ? 'Belum ada transaksi berulang' : 'No recurring transactions yet';
  String get emptyBody => isId
      ? 'Buat aturan untuk tagihan atau pemasukan bulanan dan mingguan. Aturan yang jatuh tempo hari ini langsung muncul di Chat.'
      : 'Create a rule for monthly or weekly bills or income. Rules due today show up in Chat right away.';
  String get pauseAction => isId ? 'Jeda' : 'Pause';
  String get resumeAction => isId ? 'Lanjutkan' : 'Resume';
  String get pausedPill => isId ? 'Dijeda' : 'Paused';
  String nextDue(String date) => isId ? 'Berikutnya $date' : 'Next $date';
  String get groupUnavailable =>
      isId ? 'Grup tidak tersedia' : 'Group unavailable';
  String get groupArchivedPill => isId ? 'Diarsipkan' : 'Archived';
  String get incomeLabel => isId ? 'Pemasukan' : 'Income';

  String frequencyLabel(String key) {
    final freq = key.trim().toLowerCase();
    if (freq == 'weekly') return isId ? 'Mingguan' : 'Weekly';
    return isId ? 'Bulanan' : 'Monthly';
  }

  String scheduleMonthly(int day) =>
      isId ? 'Setiap tanggal $day' : 'Day $day each month';

  String scheduleWeekly(String weekday) =>
      isId ? 'Setiap $weekday' : 'Every $weekday';

  String weekdayName(int weekday) {
    const id = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
    const en = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final index = weekday - 1;
    if (index < 0 || index > 6) return '';
    return isId ? id[index] : en[index];
  }

  String modeLabel(String mode) {
    if (mode == 'review') return isId ? 'Konfirmasi dulu' : 'Review first';
    return isId ? 'Otomatis' : 'Auto';
  }

  String reminderLabel(int? days) {
    if (days == null) return '';
    return reminderOptionLabel(days);
  }

  String reminderOptionLabel(int days) {
    if (days <= 0) return isId ? 'Hari H' : 'On the day';
    if (isId) return 'H-$days';
    if (days == 1) return '1 day before';
    return '$days days before';
  }

  String get deleteTitle =>
      isId ? 'Hapus aturan berulang ini?' : 'Delete this recurring rule?';
  String deleteBody(String label) => isId
      ? 'Aturan "$label" akan dihapus. Transaksi yang sudah tercatat tetap aman.'
      : 'The "$label" rule will be deleted. Entries already saved stay safe.';
  String get deletedSnack =>
      isId ? 'Aturan berulang dihapus.' : 'Recurring rule deleted.';
  String get pausedSnack =>
      isId ? 'Aturan berulang dijeda.' : 'Recurring rule paused.';
  String get resumedSnack =>
      isId ? 'Aturan berulang dilanjutkan.' : 'Recurring rule resumed.';
  String get ruleSavedSnack =>
      isId ? 'Aturan berulang disimpan.' : 'Recurring rule saved.';

  // Pending-review chat card
  String get dueTitle => isId ? 'Tagihan berulang' : 'Recurring bill';
  String get dueBadge => isId ? 'Berulang' : 'Recurring';
  String get dueFallback =>
      isId ? 'Tagihan berulang tidak tersedia.' : 'Recurring bill unavailable.';
  String dueOn(String date) => isId ? 'Jatuh tempo $date' : 'Due $date';
  String get statusSkipped => isId ? 'Dilewati' : 'Skipped';
  String get confirmAction => isId ? 'Simpan' : 'Save';
  String get skipAction => isId ? 'Lewati' : 'Skip';
  String get savedSnack =>
      isId ? 'Transaksi berulang disimpan.' : 'Recurring transaction saved.';
  String get skippedSnack =>
      isId ? 'Transaksi berulang dilewati.' : 'Recurring transaction skipped.';

  // Rule editor
  String get editorNewTitle =>
      isId ? 'Aturan berulang baru' : 'New recurring rule';
  String get editorEditTitle =>
      isId ? 'Edit aturan berulang' : 'Edit recurring rule';
  String get typeLabel => isId ? 'Jenis' : 'Type';
  String get amountLabel => isId ? 'Nominal' : 'Amount';
  String get amountHint =>
      isId ? 'cth. 25000 atau 25rb + 10rb' : 'e.g. 25000 or 25rb + 10rb';
  String get amountRequired =>
      isId ? 'Nominal wajib diisi.' : 'Amount is required.';
  String get groupLabel => isId ? 'Grup' : 'Group';
  String get selectGroup => isId ? 'Pilih grup' : 'Pick a group';
  String get pickGroupError => isId
      ? 'Pilih grup untuk pengeluaran ini.'
      : 'Pick a group for this expense.';
  String get groupArchivedWarning => isId
      ? 'Grup ini diarsipkan. Pilih grup aktif lain sebelum menyimpan.'
      : 'This group is archived. Pick another active group before saving.';
  String get noteLabel => isId ? 'Catatan' : 'Note';
  String get noteHint => isId ? 'cth. Kos bulanan' : 'e.g. Monthly rent';
  String get scheduleLabel => isId ? 'Jadwal' : 'Schedule';
  String get frequencyMonthly => isId ? 'Bulanan' : 'Monthly';
  String get frequencyWeekly => isId ? 'Mingguan' : 'Weekly';
  String get startDateLabel => isId ? 'Tanggal mulai' : 'Start date';
  String get endDateLabel =>
      isId ? 'Tanggal selesai (opsional)' : 'End date (optional)';
  String get noEndDate => isId ? 'Tanpa tanggal selesai' : 'No end date';
  String get clearEndDate => isId ? 'Hapus tanggal selesai' : 'Clear end date';
  String get scheduleLocked => isId
      ? 'Jadwal tidak bisa diubah setelah aturan dibuat.'
      : 'The schedule cannot be changed after a rule is created.';
  String get scheduleHelper => isId
      ? 'Tanggal mulai menentukan hari jatuh tempo.'
      : 'The start date sets the due day.';
  String startDateSummary(String date) => isId ? 'Mulai $date' : 'Starts $date';
  String get modeFieldLabel => isId ? 'Cara mencatat' : 'How to log';
  String get modeAuto => isId ? 'Otomatis' : 'Auto';
  String get modeAutoHint => isId
      ? 'Langsung tercatat saat jatuh tempo.'
      : 'Posts automatically when due.';
  String get modeReview => isId ? 'Konfirmasi dulu' : 'Review first';
  String get modeReviewHint => isId
      ? 'Muncul di Chat untuk disimpan atau dilewati.'
      : 'Shows up in Chat to save or skip.';
  String get reminderLabelTitle => isId ? 'Pengingat' : 'Reminder';
  String get reminderHint => isId
      ? 'Kirim notifikasi sebelum jatuh tempo.'
      : 'Send a notification before it is due.';
  String get saveRule => isId ? 'Simpan aturan' : 'Save rule';
  String get saveChanges => isId ? 'Simpan perubahan' : 'Save changes';

  String amountExpressionError(String code) => switch (code) {
    'divisionByZero' =>
      isId ? 'Tidak bisa dibagi nol.' : 'Cannot divide by zero.',
    'nonPositiveResult' =>
      isId ? 'Hasil harus lebih dari 0.' : 'Result must be greater than 0.',
    'tooLarge' => isId ? 'Nominal terlalu besar.' : 'Amount is too large.',
    _ => isId ? 'Nominal tidak dikenali.' : 'Amount not recognised.',
  };

  /// Recurring-service error copy; returns null when the code is not specific
  /// to recurring rules so callers can fall back to `context.s.ledgerError`.
  String? recurringError(String code, String? detail) => switch (code) {
    'occurrenceNotFound' =>
      isId
          ? 'Transaksi berulang ini tidak ditemukan.'
          : 'This recurring transaction was not found.',
    'occurrenceNotPending' =>
      isId
          ? 'Transaksi ini sudah diproses.'
          : 'This transaction has already been processed.',
    'invalidSnapshot' =>
      isId
          ? 'Data transaksi berulang rusak.'
          : 'This recurring transaction data is damaged.',
    'groupArchived' =>
      isId
          ? 'Grup sudah diarsipkan. Aktifkan lagi atau pindah ke grup lain.'
          : 'The group is archived. Unarchive it or pick another group.',
    'groupNotFound' => isId ? 'Grup tidak ditemukan.' : 'Group not found.',
    'invalidDraft' => switch (detail) {
      'periodMissing' =>
        isId
            ? 'Belum ada periode untuk tanggal ini di grup tersebut.'
            : 'No period covers this date in that group.',
      'amountInvalid' =>
        isId ? 'Nominal harus lebih dari 0.' : 'Amount must be greater than 0.',
      _ =>
        isId
            ? 'Data belum lengkap. Periksa kembali.'
            : 'Some data is missing. Please check again.',
    },
    'invalidRule' =>
      isId
          ? 'Aturan berulang tidak valid.'
          : 'This recurring rule is not valid.',
    'invalidFrequency' =>
      isId ? 'Frekuensi tidak dikenali.' : 'Unknown frequency.',
    'invalidStartOn' =>
      isId ? 'Tanggal mulai tidak valid.' : 'Start date is invalid.',
    'invalidEndOn' =>
      isId
          ? 'Tanggal selesai harus setelah atau sama dengan tanggal mulai.'
          : 'End date must be on or after the start date.',
    'invalidMode' =>
      isId ? 'Cara mencatat tidak valid.' : 'Invalid logging mode.',
    'invalidReminder' => isId ? 'Pengingat tidak valid.' : 'Invalid reminder.',
    'ruleNotFound' =>
      isId ? 'Aturan berulang tidak ditemukan.' : 'Recurring rule not found.',
    _ => null,
  };

  String recurringErrorMessage(String code, String? detail, String fallback) =>
      recurringError(code, detail) ?? fallback;
}

extension RecurringStringsContext on BuildContext {
  RecurringStrings get rS =>
      RecurringStrings(Localizations.localeOf(this).languageCode == 'id');
}
