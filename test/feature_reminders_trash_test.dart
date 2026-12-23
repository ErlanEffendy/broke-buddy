import 'dart:async';
import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/notification_gateway.dart';
import 'package:broke_buddy/data/reminder_settings.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/domain/reminder_plan.dart';
import 'package:broke_buddy/l10n/strings_reminders.dart';
import 'package:broke_buddy/state/providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// In-memory notification gateway used to drive permission and payload flows.
class FakeNotificationGateway implements NotificationGateway {
  bool permissionGranted = true;
  int requestPermissionCalls = 0;
  int hasPermissionCalls = 0;
  final List<PlannedNotification> scheduled = [];
  final List<int> cancelled = [];
  String? launchPayload;
  final StreamController<String> _payloads =
      StreamController<String>.broadcast();

  void emit(String payload) {
    _payloads.add(payload);
  }

  Future<void> close() => _payloads.close();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasPermission() async {
    hasPermissionCalls++;
    return permissionGranted;
  }

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls++;
    return permissionGranted;
  }

  @override
  Future<void> cancelIds(Iterable<int> ids) async {
    cancelled.addAll(ids);
  }

  @override
  Future<void> schedule(PlannedNotification notification) async {
    scheduled.add(notification);
  }

  @override
  Future<String?> takeLaunchPayload() async {
    final payload = launchPayload;
    launchPayload = null;
    return payload;
  }

  @override
  Stream<String> get payloads => _payloads.stream;
}

class TestHarness {
  final AppDatabase db;
  final LedgerService service;
  final AttachmentStore attachments;

  const TestHarness(this.db, this.service, this.attachments);
}

Future<TestHarness> pumpTestApp(
  WidgetTester tester, {
  String language = 'en',
  NotificationGateway? gateway,
  Future<void> Function(AppDatabase db, LedgerService service)? setup,
}) async {
  await initializeDateFormatting('en_US');
  await initializeDateFormatting('id_ID');
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final db = AppDatabase(NativeDatabase.memory());
  final tempDir = Directory.systemTemp.createTempSync(
    'broke_buddy_reminders_test_',
  );
  final attachments = AttachmentStore(tempDir);
  final service = LedgerService(
    db,
    clock: () => DateTime(2026, 12, 21, 10),
    attachments: attachments,
  );
  await service.ensureSeeded(languageCode: language);
  await service.setLanguageCode(language);
  if (setup != null) await setup(db, service);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        attachmentStoreProvider.overrideWithValue(attachments),
        ledgerServiceProvider.overrideWithValue(service),
        if (gateway != null)
          notificationGatewayProvider.overrideWithValue(gateway),
      ],
      child: const BrokeBuddyApp(),
    ),
  );
  await tester.pumpAndSettle();
  return TestHarness(db, service, attachments);
}

Future<void> finishTestApp(
  WidgetTester tester,
  TestHarness h, {
  FakeNotificationGateway? gateway,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 20));
  await tester.pump(const Duration(milliseconds: 20));
  try {
    await gateway?.close();
  } catch (_) {
    // The broadcast controller is disposable; cleanup must not mask results.
  }
  try {
    await tester.runAsync(() => h.db.close());
  } catch (_) {
    // The in-memory database is disposable; cleanup must not mask results.
  }
  try {
    if (h.attachments.baseDir.existsSync()) {
      h.attachments.baseDir.deleteSync(recursive: true);
    }
  } catch (_) {
    // Temp attachment folder cleanup is best-effort.
  }
}

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings').first);
  await tester.pumpAndSettle();
  expect(find.text('Settings'), findsOneWidget);
}

Future<void> scrollSettingsTo(WidgetTester tester, Finder finder) async {
  await tester.dragUntilVisible(
    finder,
    find.byType(ListView).last,
    const Offset(0, -220),
  );
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> emitPayload(
  WidgetTester tester,
  FakeNotificationGateway gateway,
  String payload,
) async {
  gateway.emit(payload);
  await tester.pumpAndSettle();
  // Let any real async DB work queued by the handler finish before settling.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'settings asks permission, persists reminders, and reveals sub-controls',
    (tester) async {
      final gateway = FakeNotificationGateway();
      final h = await pumpTestApp(tester, gateway: gateway);
      try {
        await openSettings(tester);
        await scrollSettingsTo(
          tester,
          find.byKey(const Key('notifications_enabled_switch')),
        );
        expect(find.byKey(const Key('daily_checkin_switch')), findsNothing);

        await tester.tap(
          find.byKey(const Key('notifications_enabled_switch')),
        );
        await tester.pumpAndSettle();

        expect(gateway.requestPermissionCalls, 1);
        expect(
          await h.db.getSetting(ReminderKeys.notificationsEnabled),
          'true',
        );
        await scrollSettingsTo(
          tester,
          find.byKey(const Key('daily_checkin_switch')),
        );
        expect(find.byKey(const Key('reminder_time_row')), findsOneWidget);
        expect(find.text('09:00'), findsOneWidget);

        await tester.tap(find.byKey(const Key('daily_checkin_switch')));
        await tester.pumpAndSettle();
        expect(
          await h.db.getSetting(ReminderKeys.dailyCheckinEnabled),
          'true',
        );
        await scrollSettingsTo(
          tester,
          find.byKey(const Key('daily_checkin_time_row')),
        );
        expect(find.text('20:00'), findsOneWidget);

        await scrollSettingsTo(
          tester,
          find.byKey(const Key('weekly_recap_switch')),
        );
        await tester.tap(find.byKey(const Key('weekly_recap_switch')));
        await tester.pumpAndSettle();
        expect(
          await h.db.getSetting(ReminderKeys.weeklyRecapEnabled),
          'true',
        );
        await scrollSettingsTo(
          tester,
          find.byKey(const Key('weekly_recap_time_row')),
        );
        expect(find.byKey(const Key('weekly_recap_day_1')), findsOneWidget);
        expect(find.text('Monday'), findsOneWidget);
        expect(find.text('08:00'), findsOneWidget);

        await scrollSettingsTo(
          tester,
          find.byKey(const Key('weekly_recap_day_5')),
        );
        await tester.tap(find.byKey(const Key('weekly_recap_day_5')));
        await tester.pumpAndSettle();
        expect(await h.db.getSetting(ReminderKeys.weeklyRecapDay), '5');
        expect(gateway.scheduled, isNotEmpty);
      } finally {
        await finishTestApp(tester, h, gateway: gateway);
      }
    },
  );

  testWidgets(
    'notification master stays off when permission is not granted',
    (tester) async {
      final h = await pumpTestApp(tester);
      try {
        await openSettings(tester);
        await scrollSettingsTo(
          tester,
          find.byKey(const Key('notifications_enabled_switch')),
        );
        await tester.tap(
          find.byKey(const Key('notifications_enabled_switch')),
        );
        await tester.pumpAndSettle();

        expect(
          await h.db.getSetting(ReminderKeys.notificationsEnabled),
          isNot('true'),
        );
        expect(find.byKey(const Key('daily_checkin_switch')), findsNothing);
        expect(
          find.text(const ReminderStrings(false).notificationsPermissionDenied),
          findsOneWidget,
        );
      } finally {
        await finishTestApp(tester, h);
      }
    },
  );

  testWidgets('trash restores, deletes forever, and empties entries', (
    tester,
  ) async {
    String? expenseId;
    Future<void> seedDeleted(AppDatabase db, LedgerService service) async {
      final food = (await service.allGroups()).firstWhere(
        (g) => g.name == 'Food',
      );
      final receipt = (await service.saveDrafts([
        EntryDraft(
          id: 'trash-expense',
          type: EntryType.expense,
          amount: 25000,
          occurredOn: '2026-12-21',
          groupId: food.id,
          note: 'lunch',
        ),
      ]))
          .single;
      expenseId = receipt.entryId!;
      await service.deleteLedgerEntry(expenseId!);
    }

    final h = await pumpTestApp(tester, setup: seedDeleted);
    try {
      final deletedExpenseId = expenseId!;
      final food = (await h.service.allGroups()).firstWhere(
        (g) => g.name == 'Food',
      );
      await openSettings(tester);
      await scrollSettingsTo(
        tester,
        find.byKey(const Key('settings_trash_button')),
      );
      expect(find.text('1 item'), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings_trash_button')));
      await tester.pumpAndSettle();

      expect(find.text('Trash'), findsWidgets);
      expect(
        find.byKey(Key('trash_row_$deletedExpenseId')),
        findsOneWidget,
      );
      expect(find.text('-Rp25.000'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('lunch'), findsOneWidget);
      expect(find.textContaining('Deleted 21 December 2026'), findsOneWidget);

      await tapVisible(
        tester,
        find.byKey(Key('trash_restore_$deletedExpenseId')),
      );
      expect(
        find.byKey(Key('trash_row_$deletedExpenseId')),
        findsNothing,
      );
      expect(find.text('Trash is empty'), findsOneWidget);
      expect(find.text('Entry restored.'), findsOneWidget);
      final restoredRow = await (h.db.select(
        h.db.ledgerEntries,
      )..where((t) => t.id.equals(deletedExpenseId))).getSingle();
      expect(restoredRow.deletedAt, isNull);

      // Seed another deleted entry while the Trash screen is open.
      final incomeId = (await h.service.saveDrafts([
        const EntryDraft(
          id: 'trash-income',
          type: EntryType.income,
          amount: 50000,
          occurredOn: '2026-12-21',
          note: 'bonus',
        ),
      ]))
          .single
          .entryId!;
      await h.service.deleteLedgerEntry(incomeId);
      await tester.pumpAndSettle();
      expect(find.byKey(Key('trash_row_$incomeId')), findsOneWidget);
      expect(find.text('+Rp50.000'), findsOneWidget);
      expect(find.text('Income'), findsOneWidget);

      await tapVisible(
        tester,
        find.byKey(Key('trash_delete_$incomeId')),
      );
      expect(
        find.text(const ReminderStrings(false).deleteForeverTitle),
        findsOneWidget,
      );
      await tester.tap(
        find.text(const ReminderStrings(false).deleteForeverConfirm),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(Key('trash_row_$incomeId')), findsNothing);
      expect(find.text('Trash is empty'), findsOneWidget);
      final gone = await (h.db.select(
        h.db.ledgerEntries,
      )..where((t) => t.id.equals(incomeId))).getSingleOrNull();
      expect(gone, isNull);

      // Seed two more entries and empty the whole trash via the header action.
      final created = await h.service.saveDrafts([
        EntryDraft(
          id: 'empty-a',
          type: EntryType.expense,
          amount: 10000,
          occurredOn: '2026-12-21',
          groupId: food.id,
          note: 'a',
        ),
        EntryDraft(
          id: 'empty-b',
          type: EntryType.expense,
          amount: 12000,
          occurredOn: '2026-12-21',
          groupId: food.id,
          note: 'b',
        ),
      ]);
      final idA = created[0].entryId!;
      final idB = created[1].entryId!;
      await h.service.deleteLedgerEntry(idA);
      await h.service.deleteLedgerEntry(idB);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('trash_empty_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('trash_empty_button')));
      await tester.pumpAndSettle();
      expect(
        find.text(const ReminderStrings(false).emptyTrashTitle),
        findsOneWidget,
      );
      await tester.tap(
        find.text(const ReminderStrings(false).emptyTrashConfirm),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(Key('trash_row_$idA')), findsNothing);
      expect(find.byKey(Key('trash_row_$idB')), findsNothing);
      expect(find.text('Trash is empty'), findsOneWidget);
      final remaining = await h.db.select(h.db.ledgerEntries).get();
      expect(
        remaining.where((e) => e.id == idA || e.id == idB),
        isEmpty,
      );
    } finally {
      await finishTestApp(tester, h);
    }
  });

  testWidgets('notification payloads switch tabs and open weekly recap', (
    tester,
  ) async {
    final gateway = FakeNotificationGateway();
    final h = await pumpTestApp(tester, gateway: gateway);
    try {
      expect(find.byKey(const Key('chat_input')), findsOneWidget);

      await emitPayload(tester, gateway, 'debt:debt-1');
      expect(find.text('No debts recorded'), findsOneWidget);

      await emitPayload(tester, gateway, 'chat');
      expect(find.byKey(const Key('chat_input')), findsOneWidget);
      expect(find.text('No debts recorded'), findsNothing);

      await emitPayload(tester, gateway, 'recurring:rule-1');
      expect(find.byKey(const Key('chat_input')), findsOneWidget);

      await emitPayload(tester, gateway, 'unknown:payload');
      expect(find.byKey(const Key('chat_input')), findsOneWidget);

      await emitPayload(tester, gateway, 'weekly_recap');
      expect(find.byKey(const Key('summary_filter_button')), findsOneWidget);
      expect(find.byKey(const Key('recap_share_button')), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Close'));
      expect(find.byKey(const Key('recap_share_button')), findsNothing);
    } finally {
      await finishTestApp(tester, h, gateway: gateway);
    }
  });

  testWidgets('launch payload opens the matching tab', (tester) async {
    final gateway = FakeNotificationGateway()..launchPayload = 'debt:launch';
    final h = await pumpTestApp(tester, gateway: gateway);
    try {
      expect(find.text('No debts recorded'), findsOneWidget);
    } finally {
      await finishTestApp(tester, h, gateway: gateway);
    }
  });
}
