import 'package:flutter/widgets.dart';

import '../core/formatters.dart';

/// Localized copy for the debt payment-plan, due-badge and quick-settle UI.
///
/// Kept in a separate file so the Debts UI can add new copy without touching
/// the shared [AppStrings] contract.
class DebtExtraStrings {
  final bool isId;

  const DebtExtraStrings(this.isId);

  // Due badges
  String debtDueOverdue(int days) =>
      isId ? 'Telat $days hari' : (days == 1 ? '1 day overdue' : '$days days overdue');

  String get debtDueToday => isId ? 'Jatuh tempo hari ini' : 'Due today';

  String debtDueUpcoming(int days) =>
      isId ? 'Jatuh tempo $days hari lagi' : (days == 1 ? 'Due in 1 day' : 'Due in $days days');

  // Plan card in debt detail
  String get debtPlanTitle => isId ? 'Rencana pembayaran' : 'Payment plan';
  String get debtPlanEmpty => isId ? 'Belum ada rencana pembayaran.' : 'No payment plan yet.';
  String get debtPlanDueLabel => isId ? 'Jatuh tempo' : 'Due date';
  String get debtPlanInstallmentLabel => isId ? 'Cicilan' : 'Installment';
  String get debtPlanReminderLabel => isId ? 'Pengingat' : 'Reminder';
  String get debtPlanNoDue => isId ? 'Tanpa jatuh tempo' : 'No due date';
  String get debtPlanEdit => isId ? 'Ubah rencana' : 'Edit plan';
  String get debtPlanSet => isId ? 'Atur rencana' : 'Set plan';

  String debtPlanReminderValue(int? days) {
    if (days == null) return isId ? 'Mati' : 'Off';
    if (days <= 0) return isId ? 'Di hari jatuh tempo' : 'On the due date';
    if (days == 1) return isId ? '1 hari sebelum' : '1 day before';
    return isId ? '$days hari sebelum' : '$days days before';
  }

  // Plan edit sheet
  String get debtPlanSheetTitle => isId ? 'Atur rencana pembayaran' : 'Payment plan';
  String get debtPlanDueFieldLabel => isId ? 'Tanggal jatuh tempo (opsional)' : 'Due date (optional)';
  String get debtPlanPickDate => isId ? 'Pilih tanggal' : 'Pick a date';
  String get debtPlanClearDate => isId ? 'Hapus tanggal' : 'Clear date';
  String get debtPlanInstallmentFieldLabel =>
      isId ? 'Nominal cicilan (opsional)' : 'Installment amount (optional)';
  String get debtPlanInstallmentHint => isId ? 'cth. 100rb' : 'e.g. 100rb';
  String get debtPlanInstallmentHelper =>
      isId ? 'Boleh pakai hitungan, mis. 50rb + 50rb.' : 'Expressions work too, e.g. 50rb + 50rb.';
  String get debtPlanReminderHelper =>
      isId ? 'Ingatkan sebelum jatuh tempo' : 'Remind me before the due date';
  String get debtPlanReminderSameDay => isId ? 'Di hari H' : 'Same day';
  String debtPlanReminderDays(int days) =>
      isId ? '$days hari sebelum' : (days == 1 ? '1 day before' : '$days days before');
  String get debtPlanSave => isId ? 'Simpan rencana' : 'Save plan';
  String get debtPlanClear => isId ? 'Hapus rencana' : 'Clear plan';
  String get debtPlanClearTitle =>
      isId ? 'Hapus rencana pembayaran?' : 'Clear payment plan?';
  String get debtPlanClearBody => isId
      ? 'Tanggal jatuh tempo, cicilan, dan pengingat akan dihapus dari utang ini.'
      : 'The due date, installment and reminder will be removed from this debt.';
  String get debtPlanSaved => isId ? 'Rencana pembayaran tersimpan.' : 'Payment plan saved.';
  String get debtPlanCleared => isId ? 'Rencana pembayaran dihapus.' : 'Payment plan cleared.';
  String get debtPlanLoadFailed => isId ? 'Utang tidak ditemukan.' : 'Debt not found.';

  // Quick settle
  String get debtQuickSettlePay => isId ? 'Bayar sisa' : 'Pay remaining';
  String get debtQuickSettleCollect => isId ? 'Terima sisa' : 'Receive remaining';
  String get debtQuickSettleLoadingTitle =>
      isId ? 'Selesaikan sisa' : 'Settle remaining';
  String get debtQuickSettleRemaining => isId ? 'Sisa saat ini' : 'Remaining balance';
  String get debtQuickSettleAmountHelper => isId
      ? 'Boleh pakai hitungan, mis. 50rb + 25rb.'
      : 'Expressions work too, e.g. 50rb + 25rb.';
  String get debtQuickSettleInvalidAmount =>
      isId ? 'Nominal tidak valid. Coba 100rb atau 50.000.' : 'Amount is not valid. Try 100rb or 50.000.';
  String get debtQuickSettleSave => isId ? 'Simpan pembayaran' : 'Save payment';
  String get debtQuickSettleSaved => isId ? 'Pembayaran tersimpan.' : 'Payment saved.';
  String get debtQuickSettleNotFound =>
      isId ? 'Utang ini sudah lunas atau tidak ditemukan.' : 'This debt is settled or no longer exists.';

  // Error mapping for debt plan / quick settle actions.
  String debtError(String code, String? detail) {
    switch (code) {
      case 'dueDateRequired':
        return isId
            ? 'Isi tanggal jatuh tempo dulu sebelum mengisi cicilan.'
            : 'Set a due date before adding an installment.';
      case 'invalidInstallment':
        return isId ? 'Nominal cicilan tidak valid.' : 'Installment amount is not valid.';
      case 'invalidReminder':
        return isId ? 'Pilihan pengingat tidak valid.' : 'Invalid reminder option.';
      case 'invalidDate':
        return isId ? 'Tanggal tidak valid.' : 'Invalid date.';
      case 'debtNotFound':
        return debtQuickSettleNotFound;
      case 'overpay':
        final balance = int.tryParse(detail ?? '');
        if (balance != null) {
          return isId
              ? 'Nominal melebihi sisa utang ${formatRupiah(balance)}.'
              : 'Amount is more than the remaining balance of ${formatRupiah(balance)}.';
        }
        return isId
            ? 'Nominal melebihi sisa utang.'
            : 'Amount is more than the remaining balance.';
      case 'invalidDraft':
        return isId ? 'Nominal harus lebih dari 0.' : 'Amount must be greater than 0.';
      default:
        return isId
            ? 'Terjadi kesalahan. Coba lagi.'
            : 'Something went wrong. Please try again.';
    }
  }
}

extension DebtExtraStringsContext on BuildContext {
  DebtExtraStrings get dS =>
      DebtExtraStrings(Localizations.localeOf(this).languageCode == 'id');
}
