import 'package:flutter/widgets.dart';

/// Every user-facing string lives in one of the two implementations below.
/// Using an abstract class gives compile-time safety for both languages
/// without code generation.
abstract class AppStrings {
  const AppStrings();

  // Common
  String get cancel;
  String get save;
  String get close;
  String get delete;
  String get edit;
  String get back;
  String get today;
  String get optional;
  String get confirm;
  String get loading;
  String get genericError;

  // Navigation
  String get navChat;
  String get navGroups;
  String get navSummary;
  String get navDebts;
  String get settingsTitle;

  // Chat
  String get chatSubtitle;
  String get chatEmptyTitle;
  String get chatEmptyBody;
  String get chatExamplesTitle;
  String get chatInputHint;
  String get chatSendTooltip;
  String get chatFormatTooltip;
  String get chatFormButton;
  String get chatDraftIntro;
  String get chatSaveAll;
  String get chatDraftSaved;
  String get chatDraftCancelled;
  String get chatErrorTitle;
  String get chatLineNotRecorded;
  String get chatPickGroup;
  String get chatChangeGroup;
  String get chatEditDraft;
  String get chatRemoveDraft;
  String get chatNoGroupTitle;
  String get chatSendFailed;
  String get chatReceiptSaved;
  String get chatReceiptDeleted;
  String get chatFromChatLabel;
  String get chatToday;
  String get chatYesterday;
  String get chatLoadEarlier;
  String get chatAttachTooltip;
  String chatExampleExpense(String groupTerm);

  // Widget
  String get entrySourceWidget;
  String get widgetExpenseLabel;
  String get widgetIncomeLabel;
  String get widgetResetLabel;
  String get widgetSaveLabel;
  String get widgetSavedStatus;
  String get widgetSavingStatus;
  String get widgetFailedStatus;
  String get widgetNoAmountStatus;
  String get widgetOpenAppStatus;
  String get widgetNoGroupsStatus;
  String get widgetSafeTodayLabel;
  String get widgetSafeStaleLabel;
  String get widgetTemplateReadyStatus;
  String get widgetTemplateMissingStatus;
  String get chatExampleIncome;
  String get chatExampleBorrow;
  String get chatReceiptIncomeTitle;
  String debtReceiptTitle(String kind, String person);

  // Format sheet
  String get formatTitle;
  String get formatSubtitle;
  String get formatFormulaLabel;
  String get formatFormula;
  String get formatAmountsTitle;
  String get formatDatesTitle;
  String get formatDatesBody;
  String get formatGroupsTitle;
  String get formatGroupsEmpty;
  String get formatCommandsTitle;
  String get formatIncomeHint;
  String get formatBorrowHint;
  String get formatRepayHint;
  String get formatBorrowSpendNote;
  String get formatOneLine;
  String get formatTapToUse;
  String get formatIncomeExample;
  String get formatBorrowExample;
  String get formatRepayExample;
  String get formatExampleNote;
  String get formatOweHint;
  String get formatOwedHint;
  String get formatCollectHint;
  String get formatOweExample;
  String get formatOwedExample;
  String get formatCollectExample;

  // Parser / validation / service errors
  String parseError(String code);
  String issueText(String code, String? detail);
  String ledgerError(String code, String? detail);

  // Entry types
  String entryTypeLabel(String typeKey);
  String get typeExpense;
  String get typeIncome;
  String get typeDebt;
  String get debtKindBorrow;
  String get debtKindRepay;
  String get debtKindLend;
  String get debtKindCollect;

  // Expense debt status
  String debtLinkIOwe(String person);
  String debtLinkOwedToMe(String person);
  String get debtStatusUnpaid;
  String get debtStatusPartial;
  String get debtStatusPaid;
  String debtStatusPartialDetail(String amount);

  // Entry form
  String get formNewTitle;
  String get formEditTitle;
  String get formEditDraftTitle;
  String get formTypeLabel;
  String get formDebtKindLabel;
  String get formDebtLinkLabel;
  String get formDebtNone;
  String get formDebtIOwe;
  String get formDebtOwedToMe;
  String get formDebtLockedHint;
  String get formAmountLabel;
  String get formAmountHint;
  String get formGroupLabel;
  String get formSelectGroup;
  String get formPickGroupTitle;
  String get formPersonLabel;
  String get formPersonHint;
  String get formKnownPeople;
  String get formDateLabel;
  String get formNoteLabel;
  String get formNoteHint;
  String get formSave;
  String get formSaveAnother;
  String get formDelete;
  String get entryDeleted;
  String get formDeleteConfirmTitle;
  String get formDeleteConfirmBody;
  String periodHint(String range);
  String get periodMissingHint;
  String get formGroupRequired;
  String get formAmountRequired;
  String get formAttachmentsLabel;
  String get formAttachmentAddPhoto;
  String get formAttachmentAddFile;
  String get formAttachmentLimit;
  String get formAttachmentProcessing;

  // Filters
  String get filterTitle;
  String get filterReset;
  String get filterApply;
  String get filterDateLabel;
  String get filterSortLabel;
  String get filterAllTime;
  String get summarySortNewest;
  String get summarySortOldest;
  String get summarySortLargest;
  String get debtsSortLargest;
  String get debtsSortSmallest;
  String get debtsSortNewestActivity;
  String get debtsSortOldestActivity;
  String get debtsSortName;
  String debtsAsOfLabel(String date);

  // Groups
  String get groupsSubtitle;
  String get groupAdd;
  String get groupActive;
  String get groupUpcoming;
  String get groupCompleted;
  String get groupArchived;
  String get groupShowArchived;
  String get groupHideArchived;
  String get groupEmptyTitle;
  String get groupEmptyBody;
  String get groupArchivedEmpty;
  String get groupNoBudget;
  String get groupSpentLabel;
  String get groupBudgetLabel;
  String groupDaysLeft(int days);
  String groupPerDay(String amount);
  String groupRemaining(String amount);
  String groupOver(String amount);
  String groupMonthlyInfo(String startDate);
  String get groupFixedInfo;
  String get groupArchivedInfo;
  String get groupAddPeriod;
  String get groupNoPeriods;
  String get groupNoEntries;
  String get groupNoEntriesBody;
  String get groupAddExpense;
  String get groupEditAction;
  String get groupArchiveAction;
  String get groupRestoreAction;
  String get groupArchiveDone;
  String get groupRestoreDone;
  String get groupDetailNoBudgetCta;
  String get groupDetailEditPeriod;
  String get groupDetailEditBudget;
  String get groupDetailChangeCycle;
  String get periodTransitionLabel;

  // Cycle change sheet
  String get cycleFormTitle;
  String get cycleFormStartLabel;
  String get cycleImmediateNote;
  String get cycleFutureNote;
  String get cyclePreviewTitle;
  String get cyclePreviewPeriod;
  String get cyclePreviewNext;
  String get cyclePreviewTransition;
  String get cycleSave;

  // Group form
  String get groupFormNewTitle;
  String get groupFormEditTitle;
  String get groupNameLabel;
  String get groupNameHint;
  String get groupEmojiLabel;
  String get groupIconLabel;
  String get groupIconNone;
  String get groupColorLabel;
  String get groupAliasesLabel;
  String get groupAliasesHint;
  String get groupAliasesHelper;
  String get groupScheduleLabel;
  String get groupScheduleMonthly;
  String get groupScheduleOnce;
  String get groupCycleStartLabel;
  String get groupCycleHelper;
  String get groupStartDateLabel;
  String get groupEndDateLabel;
  String get groupBudgetFieldLabel;
  String get groupBudgetHelper;
  String get groupScheduleLocked;
  String get groupScheduleLockedFixed;
  String get groupCreate;
  String get groupUpdate;

  // Period form
  String get periodFormAddTitle;
  String get periodFormEditTitle;
  String get periodBudgetFormTitle;
  String get periodStartLabel;
  String get periodEndLabel;
  String get periodBudgetLabel;
  String get periodBudgetHelper;
  String get periodDatesLockedMonthly;
  String get periodSave;
  String get periodDelete;
  String get periodDeleteConfirmTitle;
  String get periodDeleteConfirmBody;

  // Summary
  String get summarySubtitle;
  String get rangeToday;
  String get range7;
  String get range30;
  String get rangeThisMonth;
  String get rangeLastMonth;
  String get rangeCustom;
  String get summaryExpense;
  String get summaryIncome;
  String get summaryGross;
  String get summaryNet;
  String get summaryByGroup;
  String get summaryEntries;
  String get summaryNoData;
  String get summaryBudgetNote;
  String get summaryDebtOwe;
  String get summaryDebtReceivable;

  // Debts
  String get debtsSubtitle;
  String get debtsOwe;
  String get debtsReceivable;
  String get debtsFilterAll;
  String get debtsFilterActive;
  String get debtsFilterDirection;
  String get debtsFilterStatus;
  String get debtsFilterEmpty;
  String debtsOriginExpense(String groupName);
  String get debtsEmptyTitle;
  String get debtsEmptyBody;
  String get debtsAdd;
  String get debtsPay;
  String get debtsCollect;
  String get debtsBorrowMore;
  String get debtsLendMore;
  String get debtsHistory;
  String get debtsNoEntries;
  String get debtsDeleteEntryTitle;
  String get debtsDeleteEntryBody;
  String get debtsDeleteDone;
  String debtEntryKind(String kind);
  String debtDetailTitle(String name);
  String debtRemainingLabel(String amount);

  // Settings
  String get settingsLanguage;
  String get settingsLanguageSystem;
  String get languageIndonesian;
  String get languageEnglish;
  String get settingsBackup;
  String get settingsBackupDesc;
  String get settingsExportJson;
  String get settingsExportCsv;
  String get settingsExportJsonDone;
  String get settingsExportCsvDone;
  String get settingsExportFailed;
  String get settingsRestoreFile;
  String get settingsRestoreFileDesc;
  String get settingsRestorePickTitle;
  String get settingsRestoreConfirmTitle;
  String get settingsRestoreConfirmBody;
  String get settingsRestoreDone;
  String get settingsRestoreFailed;
  String get settingsPrivacyTitle;
  String get settingsPrivacyBody;
  String get settingsVersion;
  String get settingsShareText;
}

class IdStrings extends AppStrings {
  const IdStrings();

  @override
  String get cancel => 'Batal';
  @override
  String get save => 'Simpan';
  @override
  String get close => 'Tutup';
  @override
  String get delete => 'Hapus';
  @override
  String get edit => 'Edit';
  @override
  String get back => 'Kembali';
  @override
  String get today => 'Hari ini';
  @override
  String get optional => 'opsional';
  @override
  String get confirm => 'Ya, lanjutkan';
  @override
  String get loading => 'Memuat…';
  @override
  String get genericError => 'Terjadi kesalahan. Coba lagi.';

  @override
  String get navChat => 'Chat';
  @override
  String get navGroups => 'Grup';
  @override
  String get navSummary => 'Ringkasan';
  @override
  String get navDebts => 'Utang';
  @override
  String get settingsTitle => 'Pengaturan';

  // Chat
  @override
  String get chatSubtitle => 'Temen curhat keuanganmu.';
  @override
  String get chatEmptyTitle => 'Mau catat apa hari ini?';
  @override
  String get chatEmptyBody =>
      'Ketik pengeluaran seperti chat. Aku baca nominal, grup, dan catatannya dulu sebelum disimpan.';
  @override
  String get chatExamplesTitle => 'Coba ketik';
  @override
  String get chatInputHint => 'Ketik: 25rb makan nasi padang';
  @override
  String get chatSendTooltip => 'Kirim';
  @override
  String get chatFormatTooltip => 'Cara mengetik';
  @override
  String get chatFormButton => 'Isi form';
  @override
  String get chatDraftIntro => 'Aku baca begini, cek dulu sebelum simpan.';
  @override
  String get chatSaveAll => 'Simpan semua';
  @override
  String get chatDraftSaved => 'Tersimpan';
  @override
  String get chatDraftCancelled => 'Dibatalkan. Tidak ada yang disimpan.';
  @override
  String get chatErrorTitle => 'Baris ini belum bisa dibaca';
  @override
  String get chatLineNotRecorded => 'Belum tercatat';
  @override
  String get chatPickGroup => 'Pilih grup';
  @override
  String get chatChangeGroup => 'Ganti grup';
  @override
  String get chatEditDraft => 'Edit';
  @override
  String get chatRemoveDraft => 'Hapus baris';
  @override
  String get chatNoGroupTitle => 'Grup belum dipilih';
  @override
  String get chatSendFailed => 'Gagal mengirim pesan. Coba lagi.';
  @override
  String get chatReceiptSaved => 'Tersimpan';
  @override
  String get chatReceiptDeleted => 'Dihapus';
  @override
  String get chatFromChatLabel => 'dari Chat';
  @override
  String get chatToday => 'Hari ini';
  @override
  String get chatYesterday => 'Kemarin';
  @override
  String get chatLoadEarlier => 'Muat pesan lama';
  @override
  String get chatAttachTooltip => 'Lampirkan foto atau file';

  // Widget
  @override
  String get entrySourceWidget => 'Widget';
  @override
  String get widgetExpenseLabel => 'Pengeluaran';
  @override
  String get widgetIncomeLabel => 'Pemasukan';
  @override
  String get widgetResetLabel => 'Reset';
  @override
  String get widgetSaveLabel => 'Catat';
  @override
  String get widgetSavedStatus => 'Tersimpan';
  @override
  String get widgetSavingStatus => 'Menyimpan…';
  @override
  String get widgetFailedStatus => 'Gagal';
  @override
  String get widgetNoAmountStatus => 'Isi nominal dulu';
  @override
  String get widgetOpenAppStatus => 'Buka aplikasi dulu';
  @override
  String get widgetNoGroupsStatus => 'Belum ada grup';
  @override
  String get widgetSafeTodayLabel => 'Sisa hari ini';
  @override
  String get widgetSafeStaleLabel => 'Buka aplikasi untuk update';
  @override
  String get widgetTemplateReadyStatus => 'Template siap. Tekan Catat.';
  @override
  String get widgetTemplateMissingStatus => 'Template tidak tersedia';
  @override
  String chatExampleExpense(String groupTerm) => '25rb $groupTerm nasi padang';
  @override
  String get chatExampleIncome => '+500rb uang bulanan';
  @override
  String get chatExampleBorrow => 'pinjam cici 200rb';
  @override
  String get chatReceiptIncomeTitle => 'Pemasukan';
  @override
  String debtReceiptTitle(String kind, String person) => switch (kind) {
        'debt_borrow' => 'Utang ke $person',
        'debt_repay' => 'Bayar utang $person',
        'debt_lend' => 'Piutang ke $person',
        _ => 'Terima dari $person',
      };

  // Format
  @override
  String get formatTitle => 'Cara mengetik di Chat';
  @override
  String get formatSubtitle =>
      'Chat ini tidak menebak. Tulis dengan format yang jelas, lalu cek kartu sebelum simpan.';
  @override
  String get formatFormulaLabel => 'Format pengeluaran';
  @override
  String get formatFormula => '[tanggal] <jumlah> <grup> [catatan]';
  @override
  String get formatAmountsTitle => 'Nominal';
  @override
  String get formatDatesTitle => 'Tanggal (opsional, di awal)';
  @override
  String get formatDatesBody =>
      'Kosong = hari ini. Contoh: kemarin, today, yesterday, 5/12, 5 des, 2026-12-05.';
  @override
  String get formatGroupsTitle => 'Grup & alias kamu';
  @override
  String get formatGroupsEmpty => 'Belum ada grup aktif.';
  @override
  String get formatCommandsTitle => 'Perintah lain';
  @override
  String get formatIncomeHint => 'Pemasukan, awali dengan +';
  @override
  String get formatBorrowHint => 'Aku pinjam uang dari seseorang';
  @override
  String get formatRepayHint => 'Aku bayar utang ke seseorang';
  @override
  String get formatBorrowSpendNote =>
      'Pinjam lalu belanja = dua baris, misalnya:\npinjam cici 200rb\n200rb makan';
  @override
  String get formatOneLine =>
      'Satu baris = satu catatan. Beberapa baris boleh dikirim sekaligus; total tidak perlu diketik.';
  @override
  String get formatTapToUse => 'Ketuk contoh untuk memakainya.';
  @override
  String get formatIncomeExample => '+500rb uang bulanan';
  @override
  String get formatBorrowExample => 'pinjam cici 200rb';
  @override
  String get formatRepayExample => 'bayar utang cici 100rb';
  @override
  String get formatExampleNote => 'nasi padang';
  @override
  String get formatOweHint => 'Aku utang untuk pengeluaran ini';
  @override
  String get formatOwedHint => 'Orang lain utang ke aku untuk pengeluaran ini';
  @override
  String get formatCollectHint => 'Orang lain bayar utangnya';
  @override
  String get formatOweExample => 'utang cici 25rb makan nasi padang';
  @override
  String get formatOwedExample => 'piutang cici 25rb makan nasi padang';
  @override
  String get formatCollectExample => 'terima cici 100rb';

  // Parse errors
  @override
  String parseError(String code) => switch (code) {
        'emptyLine' => 'Baris kosong.',
        'missingAmount' =>
          'Jumlah tidak ditemukan. Mulai dengan nominal, mis. 25rb makan nasi padang.',
        'invalidAmount' =>
          'Format jumlah tidak dikenali. Coba 25rb, 25.000, atau 1,5jt.',
        'invalidDate' =>
          'Tanggal tidak valid. Coba kemarin, 5/12, 5 des, atau 2026-12-05.',
        'missingPerson' =>
          'Nama orang belum ada. Contoh: pinjam cici 200rb.',
        _ => 'Baris ini belum bisa dibaca.',
      };

  @override
  String issueText(String code, String? detail) => switch (code) {
        'invalidDate' => 'Tanggal tidak valid.',
        'amountInvalid' => 'Nominal harus lebih dari 0.',
        'groupMissing' => 'Pilih grup untuk pengeluaran ini.',
        'groupNotFound' => 'Grup tidak ditemukan. Pilih grup lain.',
        'periodMissing' =>
          'Grup ini tidak punya periode di tanggal tersebut. Pilih tanggal atau grup lain.',
        'personMissing' => 'Nama orang wajib diisi.',
        'debtLinkInvalid' => 'Pilihan utang tidak valid.',
        'debtNotFound' => 'Belum ada utang tercatat untuk orang ini.',
        'overpay' => 'Melebihi sisa utang.',
        _ => 'Data belum lengkap.',
      };

  @override
  String ledgerError(String code, String? detail) => switch (code) {
        'nameRequired' => 'Nama grup wajib diisi.',
        'aliasConflict' =>
          'Kata "${detail ?? ''}" sudah dipakai grup lain. Pilih alias lain.',
        'invalidSchedule' => 'Jadwal grup tidak dikenali.',
        'invalidCycleStart' => 'Tanggal mulai siklus tidak valid.',
        'notMonthlyGroup' => 'Hanya grup bulanan yang memiliki siklus.',
        'invalidRange' => 'Tanggal mulai harus sebelum atau sama dengan tanggal selesai.',
        'invalidBudget' => 'Budget harus lebih dari 0, atau kosongkan.',
        'groupNotFound' => 'Grup tidak ditemukan.',
        'periodNotFound' => 'Periode tidak ditemukan.',
        'periodOverlap' => 'Periode ini bertabrakan dengan periode lain di grup yang sama.',
        'notFixedGroup' => 'Hanya grup rentang tanggal yang bisa menambah periode.',
        'noPeriodForDate' => 'Tidak ada periode yang mencakup tanggal ini.',
        'entriesOutsideRange' =>
          'Masih ada catatan di luar rentang tanggal baru. Pindahkan dulu catatannya.',
        'periodHasEntries' => 'Periode yang masih punya catatan tidak bisa dihapus.',
        'personRequired' => 'Nama orang wajib diisi.',
        'overpay' => 'Nominal melebihi sisa utang.',
        'wouldNegativeBalance' => 'Tidak bisa dihapus karena membuat sisa utang minus.',
        'linkedDebtPaid' =>
          'Pengeluaran ini terhubung ke utang yang sudah punya pembayaran. Hapus pembayaran utangnya dulu.',
        'entryNotFound' => 'Catatan tidak ditemukan.',
        'entryNotDeleted' => 'Catatan ini tidak ada di tempat sampah.',
        'groupArchived' => 'Grup sudah diarsipkan. Pulihkan dulu grupnya.',
        'periodMissing' =>
          'Tidak ada periode untuk tanggal catatan ini. Buat periodenya dulu.',
        'typeChangeUnsupported' => 'Jenis catatan tidak bisa diubah saat edit.',
        'invalidDraft' => 'Data belum lengkap. Periksa kembali.',
        'attachmentTooLarge' =>
          'Lampiran terlalu besar. Maks 10 MB untuk file, 25 MB untuk gambar.',
        'attachmentInvalid' => 'Lampiran tidak bisa dibaca.',
        'attachmentCompressFailed' => 'Gambar tidak bisa dikompres.',
        'backupInvalid' => 'File backup tidak dikenali atau rusak.',
        _ => genericError,
      };

  // Types
  @override
  String get typeExpense => 'Pengeluaran';
  @override
  String get typeIncome => 'Pemasukan';
  @override
  String get typeDebt => 'Utang';
  @override
  String get debtKindBorrow => 'Aku pinjam';
  @override
  String get debtKindRepay => 'Aku bayar';
  @override
  String get debtKindLend => 'Aku pinjamkan';
  @override
  String get debtKindCollect => 'Dia bayar';
  @override
  String entryTypeLabel(String typeKey) => switch (typeKey) {
        'expense' => typeExpense,
        'income' => typeIncome,
        'debt_borrow' => debtKindBorrow,
        'debt_repay' => debtKindRepay,
        'debt_lend' => debtKindLend,
        'debt_collect' => debtKindCollect,
        _ => typeExpense,
      };

  // Expense debt status
  @override
  String debtLinkIOwe(String person) => 'Utang ke $person';
  @override
  String debtLinkOwedToMe(String person) => '$person utang ke aku';
  @override
  String get debtStatusUnpaid => 'Belum lunas';
  @override
  String get debtStatusPartial => 'Dibayar sebagian';
  @override
  String get debtStatusPaid => 'Lunas';
  @override
  String debtStatusPartialDetail(String amount) => 'Sisa $amount';

  // Form
  @override
  String get formNewTitle => 'Catat baru';
  @override
  String get formEditTitle => 'Edit catatan';
  @override
  String get formEditDraftTitle => 'Edit draft';
  @override
  String get formTypeLabel => 'Jenis';
  @override
  String get formDebtKindLabel => 'Arah utang';
  @override
  String get formDebtLinkLabel => 'Tandai sebagai utang?';
  @override
  String get formDebtNone => 'Bukan utang';
  @override
  String get formDebtIOwe => 'Aku utang';
  @override
  String get formDebtOwedToMe => 'Orang lain utang';
  @override
  String get formDebtLockedHint =>
      'Sudah ada pembayaran utang. Hapus pembayaran dulu untuk mengubah nominal, orang, atau tanggal.';
  @override
  String get formAmountLabel => 'Nominal';
  @override
  String get formAmountHint => 'cth. 25000';
  @override
  String get formGroupLabel => 'Grup';
  @override
  String get formSelectGroup => 'Pilih grup';
  @override
  String get formPickGroupTitle => 'Pilih grup';
  @override
  String get formPersonLabel => 'Nama orang';
  @override
  String get formPersonHint => 'cth. Cici';
  @override
  String get formKnownPeople => 'Orang yang sudah ada';
  @override
  String get formDateLabel => 'Tanggal';
  @override
  String get formNoteLabel => 'Catatan';
  @override
  String get formNoteHint => 'Catatan (opsional)';
  @override
  String get formSave => 'Simpan';
  @override
  String get formSaveAnother => 'Simpan & tambah lagi';
  @override
  String get formDelete => 'Hapus catatan';
  @override
  String get entryDeleted => 'Catatan dihapus.';
  @override
  String get formDeleteConfirmTitle => 'Hapus catatan ini?';
  @override
  String get formDeleteConfirmBody =>
      'Catatan akan dihapus dari ringkasan dan budget. Riwayat chat tetap ada.';
  @override
  String periodHint(String range) => 'Periode: $range';
  @override
  String get periodMissingHint =>
      'Tidak ada periode di tanggal ini. Pilih tanggal lain atau ubah grup.';
  @override
  String get formGroupRequired => 'Pilih grup dulu.';
  @override
  String get formAmountRequired => 'Nominal harus lebih dari 0.';
  @override
  String get formAttachmentsLabel => 'Lampiran (opsional)';
  @override
  String get formAttachmentAddPhoto => 'Foto';
  @override
  String get formAttachmentAddFile => 'File';
  @override
  String get formAttachmentLimit => 'Maksimal 3 lampiran per catatan.';
  @override
  String get formAttachmentProcessing => 'Memproses lampiran…';

  // Filters
  @override
  String get filterTitle => 'Filter';
  @override
  String get filterReset => 'Reset';
  @override
  String get filterApply => 'Terapkan';
  @override
  String get filterDateLabel => 'Tanggal';
  @override
  String get filterSortLabel => 'Urutkan';
  @override
  String get filterAllTime => 'Semua waktu';
  @override
  String get summarySortNewest => 'Terbaru dulu';
  @override
  String get summarySortOldest => 'Terlama dulu';
  @override
  String get summarySortLargest => 'Nominal terbesar';
  @override
  String get debtsSortLargest => 'Sisa terbesar';
  @override
  String get debtsSortSmallest => 'Sisa terkecil';
  @override
  String get debtsSortNewestActivity => 'Aktivitas terbaru';
  @override
  String get debtsSortOldestActivity => 'Aktivitas terlama';
  @override
  String get debtsSortName => 'Nama A–Z';
  @override
  String debtsAsOfLabel(String date) => 'Per $date';

  // Groups
  @override
  String get groupsSubtitle => 'Grup dengan periode dan budget opsional.';
  @override
  String get groupAdd => 'Grup baru';
  @override
  String get groupActive => 'Aktif';
  @override
  String get groupUpcoming => 'Akan datang';
  @override
  String get groupCompleted => 'Selesai';
  @override
  String get groupArchived => 'Diarsipkan';
  @override
  String get groupShowArchived => 'Lihat arsip';
  @override
  String get groupHideArchived => 'Sembunyikan arsip';
  @override
  String get groupEmptyTitle => 'Belum ada grup aktif';
  @override
  String get groupEmptyBody =>
      'Buat grup seperti Makan, Kos, atau Liburan. Setiap grup punya periode sendiri dan budget yang opsional.';
  @override
  String get groupArchivedEmpty => 'Belum ada grup yang diarsipkan.';
  @override
  String get groupNoBudget => 'Tanpa budget';
  @override
  String get groupSpentLabel => 'Terpakai';
  @override
  String get groupBudgetLabel => 'Budget';
  @override
  String groupDaysLeft(int days) => 'Sisa $days hari';
  @override
  String groupPerDay(String amount) => '± $amount / hari';
  @override
  String groupRemaining(String amount) => 'Sisa $amount';
  @override
  String groupOver(String amount) => 'Lewat $amount';
  @override
  String groupMonthlyInfo(String startDate) => 'Bulanan, mulai $startDate';
  @override
  String get groupFixedInfo => 'Rentang tanggal';
  @override
  String get groupArchivedInfo => 'Diarsipkan';
  @override
  String get groupAddPeriod => 'Tambah periode';
  @override
  String get groupNoPeriods => 'Belum ada periode.';
  @override
  String get groupNoEntries => 'Belum ada pengeluaran';
  @override
  String get groupNoEntriesBody => 'Catat lewat Chat atau isi form untuk periode ini.';
  @override
  String get groupAddExpense => 'Tambah pengeluaran';
  @override
  String get groupEditAction => 'Edit grup';
  @override
  String get groupArchiveAction => 'Arsipkan grup';
  @override
  String get groupRestoreAction => 'Pulihkan grup';
  @override
  String get groupArchiveDone => 'Grup diarsipkan. Riwayatnya tetap aman.';
  @override
  String get groupRestoreDone => 'Grup dipulihkan.';
  @override
  String get groupDetailNoBudgetCta => 'Atur budget';
  @override
  String get groupDetailEditPeriod => 'Ubah periode';
  @override
  String get groupDetailEditBudget => 'Ubah budget';
  @override
  String get groupDetailChangeCycle => 'Ubah siklus';
  @override
  String get periodTransitionLabel => 'Peralihan';

  // Cycle change sheet
  @override
  String get cycleFormTitle => 'Ubah siklus bulanan';
  @override
  String get cycleFormStartLabel => 'Mulai siklus baru';
  @override
  String get cycleImmediateNote =>
      'Berlaku untuk periode ini dan seterusnya. Periode pertama belum punya catatan.';
  @override
  String get cycleFutureNote =>
      'Periode yang sudah ada tidak berubah. Siklus baru berlaku setelah periode terakhir.';
  @override
  String get cyclePreviewTitle => 'Pratinjau siklus';
  @override
  String get cyclePreviewPeriod => 'Periode';
  @override
  String get cyclePreviewNext => 'Berikutnya';
  @override
  String get cyclePreviewTransition => 'Peralihan';
  @override
  String get cycleSave => 'Simpan siklus';

  // Group form
  @override
  String get groupFormNewTitle => 'Grup baru';
  @override
  String get groupFormEditTitle => 'Edit grup';
  @override
  String get groupNameLabel => 'Nama grup';
  @override
  String get groupNameHint => 'cth. Makan, Kos, Liburan';
  @override
  String get groupEmojiLabel => 'Emoji';
  @override
  String get groupIconLabel => 'Ikon grup';
  @override
  String get groupIconNone => 'Huruf awal';
  @override
  String get groupColorLabel => 'Warna';
  @override
  String get groupAliasesLabel => 'Alias chat';
  @override
  String get groupAliasesHint => 'cth. makan, food, nasi';
  @override
  String get groupAliasesHelper =>
      'Pisahkan dengan koma. Nama grup otomatis bisa dipakai di Chat; alias menambah kata lain.';
  @override
  String get groupScheduleLabel => 'Periode';
  @override
  String get groupScheduleMonthly => 'Ulangi setiap bulan';
  @override
  String get groupScheduleOnce => 'Sekali saja';
  @override
  String get groupCycleStartLabel => 'Mulai siklus';
  @override
  String get groupCycleHelper => 'Tanggal 29–31 menyesuaikan akhir bulan.';
  @override
  String get groupStartDateLabel => 'Tanggal mulai';
  @override
  String get groupEndDateLabel => 'Tanggal selesai';
  @override
  String get groupBudgetFieldLabel => 'Budget (opsional)';
  @override
  String get groupBudgetHelper => 'Kosongkan jika grup ini tidak memakai budget.';
  @override
  String get groupScheduleLocked =>
      'Tanggal siklus diubah lewat tombol Ubah siklus di detail grup. Budget diatur per periode.';
  @override
  String get groupScheduleLockedFixed =>
      'Tanggal grup sekali saja tidak bisa diubah setelah dibuat. Budget diatur per periode.';
  @override
  String get groupCreate => 'Buat grup';
  @override
  String get groupUpdate => 'Simpan perubahan';

  // Period form
  @override
  String get periodFormAddTitle => 'Tambah periode';
  @override
  String get periodFormEditTitle => 'Ubah periode';
  @override
  String get periodBudgetFormTitle => 'Atur budget';
  @override
  String get periodStartLabel => 'Tanggal mulai';
  @override
  String get periodEndLabel => 'Tanggal selesai';
  @override
  String get periodBudgetLabel => 'Budget periode (opsional)';
  @override
  String get periodBudgetHelper => 'Kosongkan jika periode ini tanpa budget.';
  @override
  String get periodDatesLockedMonthly =>
      'Untuk mengubah tanggal, gunakan tombol Ubah siklus di halaman grup.';
  @override
  String get periodSave => 'Simpan periode';
  @override
  String get periodDelete => 'Hapus periode';
  @override
  String get periodDeleteConfirmTitle => 'Hapus periode ini?';
  @override
  String get periodDeleteConfirmBody =>
      'Periode kosong akan dihapus. Tindakan ini tidak bisa dibatalkan.';

  // Summary
  @override
  String get summarySubtitle => 'Lihat uang keluar-masuk untuk rentang tanggal bebas.';
  @override
  String get rangeToday => 'Hari ini';
  @override
  String get range7 => '7 hari';
  @override
  String get range30 => '30 hari';
  @override
  String get rangeThisMonth => 'Bulan ini';
  @override
  String get rangeLastMonth => 'Bulan lalu';
  @override
  String get rangeCustom => 'Pilih tanggal';
  @override
  String get summaryExpense => 'Pengeluaran';
  @override
  String get summaryIncome => 'Pemasukan';
  @override
  String get summaryGross => 'Arus kotor';
  @override
  String get summaryNet => 'Arus bersih';
  @override
  String get summaryByGroup => 'Per grup';
  @override
  String get summaryEntries => 'Catatan';
  @override
  String get summaryNoData => 'Belum ada catatan di rentang tanggal ini.';
  @override
  String get summaryBudgetNote =>
      'Budget dihitung per periode grup di tab Grup, bukan per rentang laporan ini.';
  @override
  String get summaryDebtOwe => 'Utang saat ini';
  @override
  String get summaryDebtReceivable => 'Piutang saat ini';

  // Debts
  @override
  String get debtsSubtitle => 'Catat pinjaman dan pembayaran per orang.';
  @override
  String get debtsOwe => 'Aku utang';
  @override
  String get debtsReceivable => 'Orang utang ke aku';
  @override
  String get debtsFilterAll => 'Semua';
  @override
  String get debtsFilterActive => 'Aktif';
  @override
  String get debtsFilterDirection => 'Arah';
  @override
  String get debtsFilterStatus => 'Status';
  @override
  String get debtsFilterEmpty => 'Tidak ada utang untuk filter ini.';
  @override
  String debtsOriginExpense(String groupName) =>
      'Dari pengeluaran $groupName';
  @override
  String get debtsEmptyTitle => 'Belum ada utang tercatat';
  @override
  String get debtsEmptyBody =>
      'Catat saat kamu meminjam, meminjamkan, atau membayar utang. Sisa dihitung otomatis.';
  @override
  String get debtsAdd => 'Catat utang / piutang';
  @override
  String get debtsPay => 'Bayar';
  @override
  String get debtsCollect => 'Terima bayar';
  @override
  String get debtsBorrowMore => 'Pinjam lagi';
  @override
  String get debtsLendMore => 'Pinjamkan lagi';
  @override
  String get debtsHistory => 'Riwayat';
  @override
  String get debtsNoEntries => 'Belum ada riwayat.';
  @override
  String get debtsDeleteEntryTitle => 'Hapus riwayat ini?';
  @override
  String get debtsDeleteEntryBody =>
      'Sisa utang akan dihitung ulang. Riwayat yang membuat saldo minus tidak bisa dihapus.';
  @override
  String get debtsDeleteDone => 'Riwayat dihapus.';
  @override
  String debtEntryKind(String kind) => switch (kind) {
        'borrow' => 'Pinjam',
        'repay' => 'Bayar',
        'lend' => 'Pinjamkan',
        'collect' => 'Terima bayar',
        _ => kind,
      };
  @override
  String debtDetailTitle(String name) => 'Utang dengan $name';
  @override
  String debtRemainingLabel(String amount) => 'Sisa $amount';

  // Settings
  @override
  String get settingsLanguage => 'Bahasa';
  @override
  String get settingsLanguageSystem => 'Ikuti perangkat';
  @override
  String get languageIndonesian => 'Bahasa Indonesia';
  @override
  String get languageEnglish => 'English';
  @override
  String get settingsBackup => 'Backup & ekspor';
  @override
  String get settingsBackupDesc =>
      'Data hanya ada di perangkat ini. Simpan backup JSON untuk memindahkan atau memulihkan semuanya.';
  @override
  String get settingsExportJson => 'Bagikan backup JSON';
  @override
  String get settingsExportCsv => 'Bagikan CSV';
  @override
  String get settingsExportJsonDone => 'Backup JSON siap dibagikan.';
  @override
  String get settingsExportCsvDone => 'CSV siap dibagikan.';
  @override
  String get settingsExportFailed => 'Gagal membuat file ekspor.';
  @override
  String get settingsRestoreFile => 'Pulihkan dari file JSON';
  @override
  String get settingsRestoreFileDesc =>
      'Semua data saat ini akan diganti dengan isi file backup.';
  @override
  String get settingsRestorePickTitle => 'Pilih file backup JSON';
  @override
  String get settingsRestoreConfirmTitle => 'Ganti semua data?';
  @override
  String get settingsRestoreConfirmBody =>
      'Grup, catatan, utang, chat, dan pengaturan saat ini akan diganti dengan data dari file backup.';
  @override
  String get settingsRestoreDone => 'Backup berhasil dipulihkan.';
  @override
  String get settingsRestoreFailed => 'Gagal memulihkan backup.';
  @override
  String get settingsPrivacyTitle => 'Privasi';
  @override
  String get settingsPrivacyBody =>
      'Semua data tersimpan lokal di perangkatmu. Tidak ada akun, iklan, atau pengiriman data ke server.';
  @override
  String get settingsVersion => 'Versi';
  @override
  String get settingsShareText => 'Backup Broke Buddy';
}

class EnStrings extends AppStrings {
  const EnStrings();

  @override
  String get cancel => 'Cancel';
  @override
  String get save => 'Save';
  @override
  String get close => 'Close';
  @override
  String get delete => 'Delete';
  @override
  String get edit => 'Edit';
  @override
  String get back => 'Back';
  @override
  String get today => 'Today';
  @override
  String get optional => 'optional';
  @override
  String get confirm => 'Yes, continue';
  @override
  String get loading => 'Loading…';
  @override
  String get genericError => 'Something went wrong. Please try again.';

  @override
  String get navChat => 'Chat';
  @override
  String get navGroups => 'Groups';
  @override
  String get navSummary => 'Summary';
  @override
  String get navDebts => 'Debts';
  @override
  String get settingsTitle => 'Settings';

  // Chat
  @override
  String get chatSubtitle => 'Your money confidant.';
  @override
  String get chatEmptyTitle => 'What are you logging today?';
  @override
  String get chatEmptyBody =>
      'Type expenses like a chat. I parse the amount, group and note first; nothing is saved until you confirm.';
  @override
  String get chatExamplesTitle => 'Try typing';
  @override
  String get chatInputHint => 'Type: 25rb food lunch';
  @override
  String get chatSendTooltip => 'Send';
  @override
  String get chatFormatTooltip => 'Typing format';
  @override
  String get chatFormButton => 'Use form';
  @override
  String get chatDraftIntro => 'Here is what I read. Check before saving.';
  @override
  String get chatSaveAll => 'Save all';
  @override
  String get chatDraftSaved => 'Saved';
  @override
  String get chatDraftCancelled => 'Cancelled. Nothing was saved.';
  @override
  String get chatErrorTitle => "This line couldn't be read";
  @override
  String get chatLineNotRecorded => 'Not recorded';
  @override
  String get chatPickGroup => 'Pick a group';
  @override
  String get chatChangeGroup => 'Change group';
  @override
  String get chatEditDraft => 'Edit';
  @override
  String get chatRemoveDraft => 'Remove line';
  @override
  String get chatNoGroupTitle => 'No group selected';
  @override
  String get chatSendFailed => 'Could not send the message. Try again.';
  @override
  String get chatReceiptSaved => 'Saved';
  @override
  String get chatReceiptDeleted => 'Deleted';
  @override
  String get chatFromChatLabel => 'from Chat';
  @override
  String get chatToday => 'Today';
  @override
  String get chatYesterday => 'Yesterday';
  @override
  String get chatLoadEarlier => 'Load earlier messages';
  @override
  String get chatAttachTooltip => 'Attach photo or file';

  // Widget
  @override
  String get entrySourceWidget => 'Widget';
  @override
  String get widgetExpenseLabel => 'Expense';
  @override
  String get widgetIncomeLabel => 'Income';
  @override
  String get widgetResetLabel => 'Reset';
  @override
  String get widgetSaveLabel => 'Save';
  @override
  String get widgetSavedStatus => 'Saved';
  @override
  String get widgetSavingStatus => 'Saving…';
  @override
  String get widgetFailedStatus => 'Failed';
  @override
  String get widgetNoAmountStatus => 'Add amount first';
  @override
  String get widgetOpenAppStatus => 'Open the app first';
  @override
  String get widgetNoGroupsStatus => 'No groups yet';
  @override
  String get widgetSafeTodayLabel => 'Safe today';
  @override
  String get widgetSafeStaleLabel => 'Open app to refresh';
  @override
  String get widgetTemplateReadyStatus => 'Template ready. Tap Save.';
  @override
  String get widgetTemplateMissingStatus => 'Template unavailable';
  @override
  String chatExampleExpense(String groupTerm) => '25rb $groupTerm lunch';
  @override
  String get chatExampleIncome => '+500rb monthly allowance';
  @override
  String get chatExampleBorrow => 'borrow cici 200rb';
  @override
  String get chatReceiptIncomeTitle => 'Income';
  @override
  String debtReceiptTitle(String kind, String person) => switch (kind) {
        'debt_borrow' => 'Owe $person',
        'debt_repay' => 'Repaid $person',
        'debt_lend' => 'Lent to $person',
        _ => 'Received from $person',
      };

  // Format
  @override
  String get formatTitle => 'How to type in Chat';
  @override
  String get formatSubtitle =>
      "This chat doesn't guess. Use the clear format, then check the card before saving.";
  @override
  String get formatFormulaLabel => 'Expense format';
  @override
  String get formatFormula => '[date] <amount> <group> [note]';
  @override
  String get formatAmountsTitle => 'Amounts';
  @override
  String get formatDatesTitle => 'Date (optional, at the start)';
  @override
  String get formatDatesBody =>
      'Leave empty for today. Examples: kemarin, today, yesterday, 5/12, 5 dec, 2026-12-05.';
  @override
  String get formatGroupsTitle => 'Your groups & aliases';
  @override
  String get formatGroupsEmpty => 'No active groups yet.';
  @override
  String get formatCommandsTitle => 'Other commands';
  @override
  String get formatIncomeHint => 'Income, start with +';
  @override
  String get formatBorrowHint => 'I borrow money from someone';
  @override
  String get formatRepayHint => 'I repay someone';
  @override
  String get formatBorrowSpendNote =>
      'Borrowing then spending = two lines, for example:\nborrow cici 200rb\n200rb food';
  @override
  String get formatOneLine =>
      "One line = one record. You can send multiple lines at once; you don't need to type totals.";
  @override
  String get formatTapToUse => 'Tap an example to use it.';
  @override
  String get formatIncomeExample => '+500rb monthly allowance';
  @override
  String get formatBorrowExample => 'borrow cici 200rb';
  @override
  String get formatRepayExample => 'repay cici 100rb';
  @override
  String get formatExampleNote => 'lunch';
  @override
  String get formatOweHint => 'I owe someone for this expense';
  @override
  String get formatOwedHint => 'Someone owes me for this expense';
  @override
  String get formatCollectHint => 'Someone repays me';
  @override
  String get formatOweExample => 'owe cici 25rb food lunch';
  @override
  String get formatOwedExample => 'owed cici 25rb food lunch';
  @override
  String get formatCollectExample => 'collect cici 100rb';

  @override
  String parseError(String code) => switch (code) {
        'emptyLine' => 'Empty line.',
        'missingAmount' =>
          'Amount not found. Start with the amount, e.g. 25rb food lunch.',
        'invalidAmount' =>
          'Amount format not recognised. Try 25rb, 25.000, or 1,5jt.',
        'invalidDate' =>
          'Invalid date. Try kemarin, 5/12, 5 dec, or 2026-12-05.',
        'missingPerson' =>
          'Person name is missing. Example: borrow cici 200rb.',
        _ => "This line couldn't be read.",
      };

  @override
  String issueText(String code, String? detail) => switch (code) {
        'invalidDate' => 'Invalid date.',
        'amountInvalid' => 'Amount must be greater than 0.',
        'groupMissing' => 'Pick a group for this expense.',
        'groupNotFound' => 'Group not found. Pick another group.',
        'periodMissing' =>
          "This group has no period on that date. Pick another date or group.",
        'personMissing' => 'Person name is required.',
        'debtLinkInvalid' => 'Invalid debt option.',
        'debtNotFound' => 'No recorded debt for this person yet.',
        'overpay' => 'More than the remaining balance.',
        _ => 'Some data is missing.',
      };

  @override
  String ledgerError(String code, String? detail) => switch (code) {
        'nameRequired' => 'Group name is required.',
        'aliasConflict' =>
          '"${detail ?? ''}" is already used by another group. Pick another alias.',
        'invalidSchedule' => 'Unknown group schedule.',
        'invalidCycleStart' => 'Cycle start date is invalid.',
        'notMonthlyGroup' => 'Only monthly groups have a cycle.',
        'invalidRange' => 'Start date must be on or before the end date.',
        'invalidBudget' => 'Budget must be greater than 0, or left empty.',
        'groupNotFound' => 'Group not found.',
        'periodNotFound' => 'Period not found.',
        'periodOverlap' => 'This period overlaps another period in the same group.',
        'notFixedGroup' => 'Only date-range groups can add periods.',
        'noPeriodForDate' => 'No period covers this date.',
        'entriesOutsideRange' =>
          'Some entries fall outside the new dates. Move them first.',
        'periodHasEntries' => 'A period with entries cannot be deleted.',
        'personRequired' => 'Person name is required.',
        'overpay' => 'Amount is more than the remaining balance.',
        'wouldNegativeBalance' =>
          'Cannot delete because the remaining balance would become negative.',
        'linkedDebtPaid' =>
          'This expense is linked to a debt that already has payments. Remove those payments first.',
        'entryNotFound' => 'Entry not found.',
        'entryNotDeleted' => 'This entry is not in Trash.',
        'groupArchived' => 'This group is archived. Restore the group first.',
        'periodMissing' =>
          'No period covers this entry date. Create the period first.',
        'typeChangeUnsupported' => 'Entry type cannot be changed while editing.',
        'invalidDraft' => 'Some data is missing. Please check again.',
        'attachmentTooLarge' =>
          'Attachment is too large. Max 10 MB for files, 25 MB for images.',
        'attachmentInvalid' => 'Attachment could not be read.',
        'attachmentCompressFailed' => 'Image could not be compressed.',
        'backupInvalid' => 'Backup file is not recognised or is damaged.',
        _ => genericError,
      };

  // Types
  @override
  String get typeExpense => 'Expense';
  @override
  String get typeIncome => 'Income';
  @override
  String get typeDebt => 'Debt';
  @override
  String get debtKindBorrow => 'I borrow';
  @override
  String get debtKindRepay => 'I repay';
  @override
  String get debtKindLend => 'I lend';
  @override
  String get debtKindCollect => 'They repay';
  @override
  String entryTypeLabel(String typeKey) => switch (typeKey) {
        'expense' => typeExpense,
        'income' => typeIncome,
        'debt_borrow' => debtKindBorrow,
        'debt_repay' => debtKindRepay,
        'debt_lend' => debtKindLend,
        'debt_collect' => debtKindCollect,
        _ => typeExpense,
      };

  // Expense debt status
  @override
  String debtLinkIOwe(String person) => 'I owe $person';
  @override
  String debtLinkOwedToMe(String person) => '$person owes me';
  @override
  String get debtStatusUnpaid => 'Unpaid';
  @override
  String get debtStatusPartial => 'Partly paid';
  @override
  String get debtStatusPaid => 'Paid';
  @override
  String debtStatusPartialDetail(String amount) => '$amount left';

  // Form
  @override
  String get formNewTitle => 'New entry';
  @override
  String get formEditTitle => 'Edit entry';
  @override
  String get formEditDraftTitle => 'Edit draft';
  @override
  String get formTypeLabel => 'Type';
  @override
  String get formDebtKindLabel => 'Debt direction';
  @override
  String get formDebtLinkLabel => 'Mark as debt?';
  @override
  String get formDebtNone => 'Not a debt';
  @override
  String get formDebtIOwe => 'I owe';
  @override
  String get formDebtOwedToMe => 'Owed to me';
  @override
  String get formDebtLockedHint =>
      'Debt payments already exist. Remove them first to change the amount, person, or date.';
  @override
  String get formAmountLabel => 'Amount';
  @override
  String get formAmountHint => 'e.g. 25000';
  @override
  String get formGroupLabel => 'Group';
  @override
  String get formSelectGroup => 'Select group';
  @override
  String get formPickGroupTitle => 'Pick a group';
  @override
  String get formPersonLabel => 'Person';
  @override
  String get formPersonHint => 'e.g. Cici';
  @override
  String get formKnownPeople => 'Existing people';
  @override
  String get formDateLabel => 'Date';
  @override
  String get formNoteLabel => 'Note';
  @override
  String get formNoteHint => 'Note (optional)';
  @override
  String get formSave => 'Save';
  @override
  String get formSaveAnother => 'Save & add another';
  @override
  String get formDelete => 'Delete entry';
  @override
  String get entryDeleted => 'Entry deleted.';
  @override
  String get formDeleteConfirmTitle => 'Delete this entry?';
  @override
  String get formDeleteConfirmBody =>
      'It will disappear from summaries and budgets. Chat history stays.';
  @override
  String periodHint(String range) => 'Period: $range';
  @override
  String get periodMissingHint =>
      'No period on this date. Pick another date or group.';
  @override
  String get formGroupRequired => 'Select a group first.';
  @override
  String get formAmountRequired => 'Amount must be greater than 0.';
  @override
  String get formAttachmentsLabel => 'Attachments (optional)';
  @override
  String get formAttachmentAddPhoto => 'Photo';
  @override
  String get formAttachmentAddFile => 'File';
  @override
  String get formAttachmentLimit => 'Up to 3 attachments per entry.';
  @override
  String get formAttachmentProcessing => 'Processing attachment…';

  // Filters
  @override
  String get filterTitle => 'Filter';
  @override
  String get filterReset => 'Reset';
  @override
  String get filterApply => 'Apply';
  @override
  String get filterDateLabel => 'Date';
  @override
  String get filterSortLabel => 'Sort by';
  @override
  String get filterAllTime => 'All time';
  @override
  String get summarySortNewest => 'Newest first';
  @override
  String get summarySortOldest => 'Oldest first';
  @override
  String get summarySortLargest => 'Largest amount';
  @override
  String get debtsSortLargest => 'Largest balance';
  @override
  String get debtsSortSmallest => 'Smallest balance';
  @override
  String get debtsSortNewestActivity => 'Newest activity';
  @override
  String get debtsSortOldestActivity => 'Oldest activity';
  @override
  String get debtsSortName => 'Name A–Z';
  @override
  String debtsAsOfLabel(String date) => 'As of $date';

  // Groups
  @override
  String get groupsSubtitle => 'Groups with periods and optional budgets.';
  @override
  String get groupAdd => 'New group';
  @override
  String get groupActive => 'Active';
  @override
  String get groupUpcoming => 'Upcoming';
  @override
  String get groupCompleted => 'Completed';
  @override
  String get groupArchived => 'Archived';
  @override
  String get groupShowArchived => 'Show archived';
  @override
  String get groupHideArchived => 'Hide archived';
  @override
  String get groupEmptyTitle => 'No active groups yet';
  @override
  String get groupEmptyBody =>
      'Create groups like Food, Rent or a trip. Each group has its own period and an optional budget.';
  @override
  String get groupArchivedEmpty => 'No archived groups yet.';
  @override
  String get groupNoBudget => 'No budget';
  @override
  String get groupSpentLabel => 'Spent';
  @override
  String get groupBudgetLabel => 'Budget';
  @override
  String groupDaysLeft(int days) => '$days days left';
  @override
  String groupPerDay(String amount) => '≈ $amount / day';
  @override
  String groupRemaining(String amount) => '$amount left';
  @override
  String groupOver(String amount) => '$amount over';
  @override
  String groupMonthlyInfo(String startDate) => 'Monthly from $startDate';
  @override
  String get groupFixedInfo => 'One-time range';
  @override
  String get groupArchivedInfo => 'Archived';
  @override
  String get groupAddPeriod => 'Add period';
  @override
  String get groupNoPeriods => 'No periods yet.';
  @override
  String get groupNoEntries => 'No expenses yet';
  @override
  String get groupNoEntriesBody => 'Record via Chat or use the form for this period.';
  @override
  String get groupAddExpense => 'Add expense';
  @override
  String get groupEditAction => 'Edit group';
  @override
  String get groupArchiveAction => 'Archive group';
  @override
  String get groupRestoreAction => 'Restore group';
  @override
  String get groupArchiveDone => 'Group archived. Its history stays safe.';
  @override
  String get groupRestoreDone => 'Group restored.';
  @override
  String get groupDetailNoBudgetCta => 'Set budget';
  @override
  String get groupDetailEditPeriod => 'Edit period';
  @override
  String get groupDetailEditBudget => 'Edit budget';
  @override
  String get groupDetailChangeCycle => 'Change cycle';
  @override
  String get periodTransitionLabel => 'Transition';

  // Cycle change sheet
  @override
  String get cycleFormTitle => 'Change monthly cycle';
  @override
  String get cycleFormStartLabel => 'New cycle start';
  @override
  String get cycleImmediateNote =>
      'Applies to this period and onward. The first period has no entries yet.';
  @override
  String get cycleFutureNote =>
      'Existing periods stay unchanged. The new cycle starts after the last period.';
  @override
  String get cyclePreviewTitle => 'Cycle preview';
  @override
  String get cyclePreviewPeriod => 'Period';
  @override
  String get cyclePreviewNext => 'Next';
  @override
  String get cyclePreviewTransition => 'Transition';
  @override
  String get cycleSave => 'Save cycle';

  // Group form
  @override
  String get groupFormNewTitle => 'New group';
  @override
  String get groupFormEditTitle => 'Edit group';
  @override
  String get groupNameLabel => 'Group name';
  @override
  String get groupNameHint => 'e.g. Food, Rent, Trip';
  @override
  String get groupEmojiLabel => 'Emoji';
  @override
  String get groupIconLabel => 'Group icon';
  @override
  String get groupIconNone => 'Initial letter';
  @override
  String get groupColorLabel => 'Colour';
  @override
  String get groupAliasesLabel => 'Chat aliases';
  @override
  String get groupAliasesHint => 'e.g. food, meal, lunch';
  @override
  String get groupAliasesHelper =>
      'Separate with commas. The group name works in Chat automatically; aliases add other words.';
  @override
  String get groupScheduleLabel => 'Period';
  @override
  String get groupScheduleMonthly => 'Repeat monthly';
  @override
  String get groupScheduleOnce => 'One-time only';
  @override
  String get groupCycleStartLabel => 'Cycle start';
  @override
  String get groupCycleHelper => 'Dates 29–31 follow the end of the month.';
  @override
  String get groupStartDateLabel => 'Start date';
  @override
  String get groupEndDateLabel => 'End date';
  @override
  String get groupBudgetFieldLabel => 'Budget (optional)';
  @override
  String get groupBudgetHelper => 'Leave empty if this group has no budget.';
  @override
  String get groupScheduleLocked =>
      'Change the cycle with Change cycle in group details. Budget is set per period.';
  @override
  String get groupScheduleLockedFixed =>
      'One-time group dates cannot be changed after creation. Budget is set per period.';
  @override
  String get groupCreate => 'Create group';
  @override
  String get groupUpdate => 'Save changes';

  // Period form
  @override
  String get periodFormAddTitle => 'Add period';
  @override
  String get periodFormEditTitle => 'Edit period';
  @override
  String get periodBudgetFormTitle => 'Set budget';
  @override
  String get periodStartLabel => 'Start date';
  @override
  String get periodEndLabel => 'End date';
  @override
  String get periodBudgetLabel => 'Period budget (optional)';
  @override
  String get periodBudgetHelper => 'Leave empty if this period has no budget.';
  @override
  String get periodDatesLockedMonthly =>
      'To change dates, use Change cycle on the group page.';
  @override
  String get periodSave => 'Save period';
  @override
  String get periodDelete => 'Delete period';
  @override
  String get periodDeleteConfirmTitle => 'Delete this period?';
  @override
  String get periodDeleteConfirmBody =>
      'This empty period will be deleted. This cannot be undone.';

  // Summary
  @override
  String get summarySubtitle => 'See money in and out for any date range.';
  @override
  String get rangeToday => 'Today';
  @override
  String get range7 => '7 days';
  @override
  String get range30 => '30 days';
  @override
  String get rangeThisMonth => 'This month';
  @override
  String get rangeLastMonth => 'Last month';
  @override
  String get rangeCustom => 'Pick dates';
  @override
  String get summaryExpense => 'Expenses';
  @override
  String get summaryIncome => 'Income';
  @override
  String get summaryGross => 'Gross flow';
  @override
  String get summaryNet => 'Net flow';
  @override
  String get summaryByGroup => 'By group';
  @override
  String get summaryEntries => 'Entries';
  @override
  String get summaryNoData => 'No entries in this date range.';
  @override
  String get summaryBudgetNote =>
      'Budgets are tracked per group period in the Groups tab, not across this report range.';
  @override
  String get summaryDebtOwe => 'Owed by me';
  @override
  String get summaryDebtReceivable => 'Owed to me';

  // Debts
  @override
  String get debtsSubtitle => 'Track loans and repayments per person.';
  @override
  String get debtsOwe => 'I owe';
  @override
  String get debtsReceivable => 'Owed to me';
  @override
  String get debtsFilterAll => 'All';
  @override
  String get debtsFilterActive => 'Active';
  @override
  String get debtsFilterDirection => 'Direction';
  @override
  String get debtsFilterStatus => 'Status';
  @override
  String get debtsFilterEmpty => 'No debts match this filter.';
  @override
  String debtsOriginExpense(String groupName) => 'From $groupName expense';
  @override
  String get debtsEmptyTitle => 'No debts recorded';
  @override
  String get debtsEmptyBody =>
      'Record when you borrow, lend or repay. The remaining balance is calculated automatically.';
  @override
  String get debtsAdd => 'Record debt / loan';
  @override
  String get debtsPay => 'Repay';
  @override
  String get debtsCollect => 'Receive payment';
  @override
  String get debtsBorrowMore => 'Borrow more';
  @override
  String get debtsLendMore => 'Lend more';
  @override
  String get debtsHistory => 'History';
  @override
  String get debtsNoEntries => 'No history yet.';
  @override
  String get debtsDeleteEntryTitle => 'Delete this history entry?';
  @override
  String get debtsDeleteEntryBody =>
      'The remaining balance will be recalculated. Entries that make the balance negative cannot be deleted.';
  @override
  String get debtsDeleteDone => 'History entry deleted.';
  @override
  String debtEntryKind(String kind) => switch (kind) {
        'borrow' => 'Borrow',
        'repay' => 'Repay',
        'lend' => 'Lend',
        'collect' => 'Receive',
        _ => kind,
      };
  @override
  String debtDetailTitle(String name) => 'Debt with $name';
  @override
  String debtRemainingLabel(String amount) => '$amount remaining';

  // Settings
  @override
  String get settingsLanguage => 'Language';
  @override
  String get settingsLanguageSystem => 'Follow device';
  @override
  String get languageIndonesian => 'Bahasa Indonesia';
  @override
  String get languageEnglish => 'English';
  @override
  String get settingsBackup => 'Backup & export';
  @override
  String get settingsBackupDesc =>
      'Data lives only on this device. Save a JSON backup to move or restore everything.';
  @override
  String get settingsExportJson => 'Share JSON backup';
  @override
  String get settingsExportCsv => 'Share CSV';
  @override
  String get settingsExportJsonDone => 'JSON backup is ready to share.';
  @override
  String get settingsExportCsvDone => 'CSV is ready to share.';
  @override
  String get settingsExportFailed => 'Could not create the export file.';
  @override
  String get settingsRestoreFile => 'Restore from JSON file';
  @override
  String get settingsRestoreFileDesc =>
      'All current data will be replaced by the backup file.';
  @override
  String get settingsRestorePickTitle => 'Pick a JSON backup file';
  @override
  String get settingsRestoreConfirmTitle => 'Replace all data?';
  @override
  String get settingsRestoreConfirmBody =>
      'Groups, entries, debts, chats and settings will be replaced by the backup file.';
  @override
  String get settingsRestoreDone => 'Backup restored.';
  @override
  String get settingsRestoreFailed => 'Could not restore the backup.';
  @override
  String get settingsPrivacyTitle => 'Privacy';
  @override
  String get settingsPrivacyBody =>
      'All data is stored locally on your device. No account, no ads, no data sent to a server.';
  @override
  String get settingsVersion => 'Version';
  @override
  String get settingsShareText => 'Broke Buddy backup';
}

extension AppStringsContext on BuildContext {
  AppStrings get s => Localizations.localeOf(this).languageCode == 'id'
      ? const IdStrings()
      : const EnStrings();

  String get localeCode =>
      Localizations.localeOf(this).languageCode == 'id' ? 'id' : 'en';
}
