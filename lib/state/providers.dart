import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/attachment_store.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/appearance.dart';
import '../data/notification_gateway.dart';
import '../data/reminder_coordinator.dart';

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

final entryTemplatesProvider = StreamProvider<List<EntryTemplate>>((ref) {
  return ref.watch(databaseProvider).watchEntryTemplates();
});

final recurringRulesProvider = StreamProvider<List<RecurringRule>>((ref) {
  return ref.watch(databaseProvider).watchRecurringRules();
});

final recurringOccurrencesProvider =
    StreamProvider<List<RecurringOccurrence>>((ref) {
  return ref.watch(databaseProvider).watchRecurringOccurrences();
});

final savingsGoalsProvider = StreamProvider<List<SavingsGoal>>((ref) {
  return ref.watch(databaseProvider).watchSavingsGoals();
});

final savingsContributionsProvider =
    StreamProvider<List<SavingsContribution>>((ref) {
  return ref.watch(databaseProvider).watchSavingsContributions();
});

final trashSnapshotsProvider = StreamProvider<List<TrashSnapshot>>((ref) {
  return ref.watch(databaseProvider).watchTrashSnapshots();
});

final deletedLedgerEntriesProvider = StreamProvider<List<LedgerEntry>>((ref) {
  return ref.watch(databaseProvider).watchDeletedLedgerEntries();
});

/// First-frame appearance loaded before `runApp` (avoids a palette flash).
final initialAppearanceProvider = Provider<AppearanceConfig>((ref) {
  return AppearanceConfig.defaults;
});

/// Effective persisted appearance, updated live as settings change.
final appearanceProvider = Provider<AppearanceConfig>((ref) {
  final settings = ref.watch(settingsProvider).valueOrNull;
  if (settings == null) return ref.watch(initialAppearanceProvider);
  return AppearanceConfig.fromSettings(settings);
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

/// Platform notification gateway. Defaults to a safe no-op until the app layer
/// overrides it with [FlutterLocalNotificationGateway].
final notificationGatewayProvider = Provider<NotificationGateway>((ref) {
  return const NoopNotificationGateway();
});

final reminderCoordinatorProvider = Provider<ReminderCoordinator>((ref) {
  return ReminderCoordinator(
    ref.watch(databaseProvider),
    ref.watch(notificationGatewayProvider),
    clock: () => ref.read(ledgerServiceProvider).now,
  );
});

final personAliasesProvider = StreamProvider<List<PersonAlias>>((ref) {
  return ref.watch(databaseProvider).watchPersonAliases();
});
