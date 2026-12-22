import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/attachment_store.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';

/// Overridden in `main()` with the real on-device database.
final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('databaseProvider must be overridden');
});

/// Overridden in `main()` (and test harnesses) with the app support folder.
final attachmentStoreProvider = Provider<AttachmentStore>((ref) {
  throw UnimplementedError('attachmentStoreProvider must be overridden');
});

final ledgerServiceProvider = Provider<LedgerService>((ref) {
  return LedgerService(
    ref.watch(databaseProvider),
    attachments: ref.watch(attachmentStoreProvider),
  );
});

final groupsProvider = StreamProvider<List<ExpenseGroup>>((ref) {
  return ref.watch(databaseProvider).watchGroups();
});

final groupAliasesProvider = StreamProvider<List<GroupAlias>>((ref) {
  return ref.watch(databaseProvider).watchAliases();
});

final periodsProvider = StreamProvider<List<GroupPeriod>>((ref) {
  return ref.watch(databaseProvider).watchPeriods();
});

final ledgerEntriesProvider = StreamProvider<List<LedgerEntry>>((ref) {
  return ref.watch(databaseProvider).watchLedgerEntries();
});

/// All ledger entries including soft-deleted ones, used by chat receipts to
/// show a Deleted status.
final allLedgerEntriesProvider = StreamProvider<List<LedgerEntry>>((ref) {
  return ref.watch(databaseProvider).watchAllLedgerEntries();
});

final peopleProvider = StreamProvider<List<Person>>((ref) {
  return ref.watch(databaseProvider).watchPeople();
});

final debtsProvider = StreamProvider<List<Debt>>((ref) {
  return ref.watch(databaseProvider).watchDebts();
});

final debtLedgerEntriesProvider =
    StreamProvider<List<DebtLedgerEntry>>((ref) {
  return ref.watch(databaseProvider).watchDebtLedgerEntries();
});

final chatMessagesProvider =
    StreamProvider.family<List<ChatMessage>, int>((ref, limit) {
  return ref.watch(databaseProvider).watchRecentChatMessages(limit);
});

final entryAttachmentsProvider =
    StreamProvider<List<EntryAttachment>>((ref) {
  return ref.watch(databaseProvider).watchEntryAttachments();
});

final settingsProvider = StreamProvider<Map<String, String>>((ref) {
  return ref.watch(databaseProvider).watchSettings().map(
        (rows) => {for (final row in rows) row.key: row.value},
      );
});

/// Null means "follow the device language". Values: `id` or `en`.
final localeOverrideProvider = Provider<Locale?>((ref) {
  final settings = ref.watch(settingsProvider).valueOrNull;
  final code = settings?['language'];
  if (code == 'id') return const Locale('id');
  if (code == 'en') return const Locale('en');
  return null;
});

/// Utility for widgets that need a one-off DB item during an action.
Future<ExpenseGroup?> groupById(WidgetRef ref, String? id) async {
  if (id == null) return null;
  final groups = ref.read(groupsProvider).valueOrNull ?? const [];
  for (final group in groups) {
    if (group.id == id) return group;
  }
  final fromDb = await ref.read(ledgerServiceProvider).getGroup(id);
  return fromDb;
}
