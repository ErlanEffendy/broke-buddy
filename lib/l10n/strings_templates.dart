import 'package:flutter/widgets.dart';

/// Localized strings for templates, amount expressions, recurring chat
/// actions and quick-settle receipt buttons.
class TemplateStrings {
  final bool isId;
  const TemplateStrings(this.isId);

  // Templates
  String get templates => isId ? 'Template' : 'Templates';
  String get manage => isId ? 'Kelola' : 'Manage';
  String get managerTitle => isId ? 'Template tersimpan' : 'Saved templates';
  String get managerSubtitle => isId
      ? 'Ketuk template di Chat untuk mencatat langsung. Atur di sini.'
      : 'Tap a template in Chat to log it instantly. Manage them here.';
  String get addTemplate => isId ? 'Template baru' : 'New template';
  String get emptyTemplates => isId ? 'Belum ada template' : 'No templates yet';
  String get emptyTemplatesBody => isId
      ? 'Simpan catatan yang sering dipakai lewat form atau tombol di bawah.'
      : 'Save frequent entries from the form or the button below.';
  String get editorNewTitle => isId ? 'Template baru' : 'New template';
  String get editorEditTitle => isId ? 'Edit template' : 'Edit template';
  String get templateLabelLabel => isId ? 'Nama template' : 'Template name';
  String get templateLabelHint => isId ? 'cth. Makan siang' : 'e.g. Lunch';
  String get templateNoteHint => isId ? 'Catatan (opsional)' : 'Note (optional)';
  String get pinTemplate => isId ? 'Sematkan' : 'Pin';
  String get pinTemplateHint => isId
      ? 'Maksimal 2 template bisa disematkan.'
      : 'Up to 2 templates can be pinned.';
  String get pinTooltip => isId ? 'Sematkan template' : 'Pin template';
  String get unpinTooltip => isId ? 'Lepas sematan' : 'Unpin template';
  String get saveTemplate => isId ? 'Simpan template' : 'Save template';
  String get saveAsTemplate =>
      isId ? 'Simpan sebagai template' : 'Save as template';
  String get templateSaved =>
      isId ? 'Tersimpan dari template' : 'Saved from template';
  String get undo => isId ? 'Batal' : 'Undo';
  String get deleteTemplateTitle =>
      isId ? 'Hapus template ini?' : 'Delete this template?';
  String deleteTemplateBody(String label) => isId
      ? '"$label" akan dihapus. Catatan yang sudah tersimpan tetap aman.'
      : '"$label" will be deleted. Entries already saved stay safe.';
  String get groupUnavailable =>
      isId ? 'Grup tidak tersedia' : 'Group unavailable';
  String get groupArchivedHint => isId
      ? 'Grup ini diarsipkan. Pilih grup aktif dulu.'
      : 'This group is archived. Pick an active group first.';

  // Template / ledger errors
  String? templateError(String code, String? detail) => switch (code) {
        'templateNotFound' =>
          isId ? 'Template tidak ditemukan.' : 'Template not found.',
        'templatePinLimit' => isId
            ? 'Maksimal 2 template bisa disematkan.'
            : 'Up to 2 templates can be pinned.',
        'templateLabelRequired' =>
          isId ? 'Nama template wajib diisi.' : 'Template name is required.',
        'templateLabelTooLong' => isId
            ? 'Nama template maksimal 40 karakter.'
            : 'Template name must be 40 characters or fewer.',
        'templateInvalidAmount' => isId
            ? 'Nominal template harus lebih dari 0.'
            : 'Template amount must be greater than 0.',
        'invalidTemplate' =>
          isId ? 'Template ini tidak valid.' : 'This template is not valid.',
        'groupArchived' => isId
            ? 'Grup template ini diarsipkan. Pilih grup lain.'
            : 'This template group is archived. Pick another group.',
        'groupNotFound' => isId
            ? 'Grup template ini tidak ditemukan. Pilih grup lain.'
            : 'This template group was not found. Pick another group.',
        'periodMissing' => isId
            ? 'Tidak ada periode untuk tanggal ini. Buat periodenya dulu.'
            : 'No period covers today in this group. Add a period first.',
        'invalidDraft' when detail == 'invalidDate' => isId
            ? 'Tanggal catatan tidak valid.'
            : 'The entry date is not valid.',
        'invalidDraft' when detail == 'periodMissing' => isId
            ? 'Tidak ada periode untuk tanggal ini. Buat periodenya dulu.'
            : 'No period covers today in this group. Add a period first.',
        _ => null,
      };

  String templateErrorMessage(String code, String? detail, String fallback) =>
      templateError(code, detail) ?? fallback;

  // Amount expressions
  String get amountFieldHint =>
      isId ? 'cth. 25000 atau 25rb + 10rb' : 'e.g. 25000 or 25rb + 10rb';
  String amountExpressionError(String code) => switch (code) {
        'divisionByZero' =>
          isId ? 'Tidak bisa dibagi nol.' : 'Cannot divide by zero.',
        'nonPositiveResult' =>
          isId ? 'Hasil harus lebih dari 0.' : 'Result must be greater than 0.',
        'tooLarge' =>
          isId ? 'Nominal terlalu besar.' : 'Amount is too large.',
        _ => isId
            ? 'Ekspresi nominal tidak dikenali.'
            : 'Amount expression not recognised.',
      };

  // Chat receipt + recurring
  String get sourceRecurringLabel => isId ? 'Berulang' : 'Recurring';
  String get recurringManagerTooltip =>
      isId ? 'Aturan berulang' : 'Recurring rules';
  String get settleRemainingIOwe => isId ? 'Bayar sisa' : 'Pay rest';
  String get settleRemainingOwedToMe => isId ? 'Terima sisa' : 'Receive rest';

  // Format sheet expressions
  String get defaultGroupTerm => isId ? 'makan' : 'food';
  String get formatExpressionsTitle => isId ? 'Hitung cepat' : 'Quick math';
  String get formatExpressionsBody => isId
      ? 'Ketik ekspresi seperti 25rb + 10rb atau 90rb / 3.'
      : 'Type expressions like 25rb + 10rb or 90rb / 3.';
  String get formatExpressionSumHint =>
      isId ? 'Tambah beberapa nominal' : 'Add a few amounts';
  String get formatExpressionSplitHint => isId ? 'Bagi rata' : 'Split evenly';
}

extension TemplateStringsContext on BuildContext {
  TemplateStrings get tS =>
      TemplateStrings(Localizations.localeOf(this).languageCode == 'id');
}
