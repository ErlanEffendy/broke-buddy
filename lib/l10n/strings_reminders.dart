import 'package:flutter/widgets.dart';

/// Localized copy for local reminders (settings) and the Trash screen.
///
/// Kept separate from the shared `AppStrings` catalogue so these surfaces can
/// add copy without touching the core contract.
class ReminderStrings {
  final bool isId;

  const ReminderStrings(this.isId);

  String get remindersTitle => isId ? 'Pengingat' : 'Reminders';
  String get notificationsSectionTitle =>
      isId ? 'Notifikasi' : 'Notifications';

  // Notification settings
  String get notificationsLocalNote => isId
      ? 'Notifikasi lokal di perangkat ini. Di Android, izinkan notifikasi saat diminta untuk menyalakan pengingat.'
      : 'Local notifications on this device. On Android, allow notification permission when asked to turn reminders on.';
  String get notificationsPermissionDenied => isId
      ? 'Izin notifikasi tidak diberikan. Pengingat tetap mati.'
      : 'Notification permission was not granted. Reminders stay off.';
  String get remindersSaveFailed => isId
      ? 'Gagal menyimpan pengaturan pengingat. Coba lagi.'
      : 'Could not save reminder settings. Try again.';
  String get billReminderTimeLabel => isId
      ? 'Waktu pengingat tagihan & utang'
      : 'Bill & debt reminder time';
  String get dailyCheckinLabel => isId ? 'Cek-in harian' : 'Daily check-in';
  String get dailyCheckinTimeLabel =>
      isId ? 'Waktu cek-in harian' : 'Daily check-in time';
  String get weeklyRecapLabel => isId ? 'Rekap mingguan' : 'Weekly recap';
  String get weeklyRecapDayLabel => isId ? 'Hari rekap' : 'Recap day';
  String get weeklyRecapTimeLabel =>
      isId ? 'Waktu rekap mingguan' : 'Weekly recap time';
  String get remindersHelperNote => isId
      ? 'Pengingat dijadwalkan lokal di perangkat ini (Android). Cek-in harian hari ini dilewati kalau kamu sudah mencatat pengeluaran atau pemasukan.'
      : 'Reminders are scheduled locally on this device (Android). Today\'s daily check-in is skipped once you have logged an expense or income.';

  /// `day` follows `DateTime.weekday`: 1 = Monday .. 7 = Sunday.
  String weekdayName(int day) {
    if (isId) {
      return switch (day) {
        1 => 'Senin',
        2 => 'Selasa',
        3 => 'Rabu',
        4 => 'Kamis',
        5 => 'Jumat',
        6 => 'Sabtu',
        _ => 'Minggu',
      };
    }
    return switch (day) {
      1 => 'Monday',
      2 => 'Tuesday',
      3 => 'Wednesday',
      4 => 'Thursday',
      5 => 'Friday',
      6 => 'Saturday',
      _ => 'Sunday',
    };
  }

  // Trash section in settings
  String get dataSectionTitle => isId ? 'Data & sampah' : 'Data & trash';
  String get trashTitle => isId ? 'Sampah' : 'Trash';
  String trashCount(int count) =>
      isId ? '$count item' : (count == 1 ? '1 item' : '$count items');

  // Trash screen
  String get trashSubtitle => isId
      ? 'Item di sini dihapus permanen setelah 30 hari. Pulihkan atau hapus permanen dari sini.'
      : 'Items here are removed permanently after 30 days. Restore them or delete them forever here.';
  String get trashEmptyGlyph => isId ? 'Kosong' : 'Trash';
  String get trashEmptyTitle => isId ? 'Sampah kosong' : 'Trash is empty';
  String get trashEmptyBody => isId
      ? 'Catatan yang kamu hapus akan muncul di sini sebelum dibuang permanen.'
      : 'Entries you delete show up here before they are removed for good.';
  String get restore => isId ? 'Pulihkan' : 'Restore';
  String get deleteForever => isId ? 'Hapus permanen' : 'Delete forever';
  String get deleteForeverTitle =>
      isId ? 'Hapus catatan ini permanen?' : 'Delete this entry forever?';
  String get deleteForeverBody => isId
      ? 'Tindakan ini tidak bisa dibatalkan. Catatan, lampiran, dan struknya akan hilang permanen.'
      : 'This cannot be undone. The entry, its attachments, and its receipts will be removed for good.';
  String get deleteForeverConfirm =>
      isId ? 'Ya, hapus permanen' : 'Yes, delete forever';
  String get restoredSnack => isId ? 'Catatan dipulihkan.' : 'Entry restored.';
  String get deletedForeverSnack =>
      isId ? 'Catatan dihapus permanen.' : 'Entry permanently deleted.';
  String get emptyTrash => isId ? 'Kosongkan sampah' : 'Empty trash';
  String get emptyTrashTitle =>
      isId ? 'Kosongkan sampah?' : 'Empty the trash?';
  String get emptyTrashBody => isId
      ? 'Semua item di Sampah akan dihapus permanen. Tindakan ini tidak bisa dibatalkan.'
      : 'All items in Trash will be permanently deleted. This cannot be undone.';
  String get emptyTrashConfirm =>
      isId ? 'Ya, kosongkan' : 'Yes, empty trash';
  String emptyTrashDone(int count) => isId
      ? '$count item dihapus permanen.'
      : (count == 1
          ? '1 item permanently deleted.'
          : '$count items permanently deleted.');
  String get groupUnavailable =>
      isId ? 'Grup tidak tersedia' : 'Group unavailable';
  String deletedOn(String date) =>
      isId ? 'Dihapus $date' : 'Deleted $date';

  /// Maps Trash action failures (`LedgerException.code`) to friendly copy.
  String trashError(String code) {
    switch (code) {
      case 'groupArchived':
        return isId
            ? 'Grupnya sudah diarsipkan. Pulihkan grupnya dulu.'
            : 'That group is archived. Restore the group first.';
      case 'groupNotFound':
        return isId ? 'Grup tidak ditemukan.' : 'Group not found.';
      case 'periodMissing':
        return isId
            ? 'Tidak ada periode untuk tanggal catatan ini. Perbaiki jadwal grup dulu.'
            : 'No period covers this entry\'s date. Fix the group schedule first.';
      case 'entryNotFound':
        return isId ? 'Catatan tidak ditemukan.' : 'Entry not found.';
      case 'entryNotDeleted':
        return isId
            ? 'Catatan ini tidak ada di Sampah.'
            : 'This entry is not in Trash.';
      case 'linkedDebtPaid':
        return isId
            ? 'Catatan ini terhubung ke utang yang sudah punya pembayaran. Hapus pembayaran utangnya dulu.'
            : 'This entry is linked to a debt that already has payments. Remove those payments first.';
      case 'wouldNegativeBalance':
        return isId
            ? 'Tidak bisa dipulihkan karena membuat sisa utang minus.'
            : 'Cannot restore because the remaining debt balance would become negative.';
      default:
        return isId
            ? 'Gagal memperbarui Sampah. Coba lagi.'
            : 'Could not update Trash. Try again.';
    }
  }
}

extension ReminderStringsContext on BuildContext {
  ReminderStrings get rmS => ReminderStrings(
        Localizations.localeOf(this).languageCode == 'id',
      );
}
