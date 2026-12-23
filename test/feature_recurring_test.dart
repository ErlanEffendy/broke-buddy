import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/notification_gateway.dart';
import 'package:broke_buddy/data/recurring_service.dart';
import 'package:broke_buddy/domain/chat_payload.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/domain/recurrence_math.dart';
import 'package:broke_buddy/domain/recurring_payload.dart';
import 'package:broke_buddy/state/providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class Harness {
  final AppDatabase db;
  final LedgerService service;
  final AttachmentStore attachments;

  const Harness(this.db, this.service, this.attachments);
}

Future<Harness> pumpApp(
  WidgetTester tester, {
  String language = 'en',
  Future<void> Function(Harness h)? seed,
}) async {
  await initializeDateFormatting('en_US');
  await initializeDateFormatting('id_ID');
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final db = AppDatabase(NativeDatabase.memory());
  final tempDir = Directory.systemTemp.createTempSync(
    'broke_buddy_recurring_test_',
  );
  final attachments = AttachmentStore(tempDir);
  final service = LedgerService(
    db,
    clock: () => DateTime(2026, 12, 21, 10),
    attachments: attachments,
  );
  await service.ensureSeeded(languageCode: language);
  await service.setLanguageCode(language);

  final harness = Harness(db, service, attachments);
  if (seed != null) await seed(harness);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        attachmentStoreProvider.overrideWithValue(attachments),
        ledgerServiceProvider.overrideWithValue(service),
        notificationGatewayProvider.overrideWithValue(
          const NoopNotificationGateway(),
        ),
      ],
      child: const BrokeBuddyApp(),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

Future<void> finishApp(WidgetTester tester, Harness h) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 20));
  await tester.pump(const Duration(milliseconds: 20));
  try {
    await tester.runAsync(() => h.db.close());
  } catch (_) {
    // The in-memory database is disposable; cleanup must not mask test results.
  }
  try {
    if (h.attachments.baseDir.existsSync()) {
      h.attachments.baseDir.deleteSync(recursive: true);
    }
  } catch (_) {
    // Temp attachment folder cleanup is best-effort.
  }
}

void appTest(
  String description,
  Future<void> Function(WidgetTester tester, Harness h) body, {
  String language = 'en',
  Future<void> Function(Harness h)? seed,
}) {
  testWidgets(description, (tester) async {
    final h = await pumpApp(tester, language: language, seed: seed);
    try {
      await body(tester, h);
    } finally {
      await finishApp(tester, h);
    }
  });
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  appTest(
    'review due card confirms into a receipt and skips another occurrence',
    (tester, h) async {
      final recurring = RecurringService(h.db, h.service);

      expect(find.byKey(const Key('recurring_confirm_button')), findsOneWidget);
      expect(find.byKey(const Key('recurring_skip_button')), findsOneWidget);
      expect(find.text('Recurring bill'), findsOneWidget);
      expect(find.text('Kos'), findsOneWidget);
      expect(find.text('-Rp50.000'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Due 21 Dec 2026'), findsOneWidget);

      await tapVisible(
        tester,
        find.byKey(const Key('recurring_confirm_button')),
      );

      final entries = await h.db.select(h.db.ledgerEntries).get();
      expect(entries.length, 1);
      final entry = entries.single;
      expect(entry.amount, 50000);
      expect(entry.kind, 'expense');
      expect(entry.note, 'Kos');
      expect(entry.occurredOn, '2026-12-21');
      expect(entry.source, entrySourceRecurring);
      final groups = await h.service.allGroups();
      expect(entry.groupId, groups.firstWhere((g) => g.name == 'Food').id);

      final occurrences = await recurring.pendingOccurrences();
      expect(occurrences, isEmpty);
      final posted = await (h.db.select(h.db.recurringOccurrences)).get();
      expect(posted.single.status, recurringStatusPosted);
      expect(posted.single.entryId, entry.id);

      final messages = await h.db.select(h.db.chatMessages).get();
      expect(messages.single.kind, chatKindReceipt);
      final receiptPayload = ChatReceiptPayload.decode(messages.single.payload);
      expect(receiptPayload.items.single.source, entrySourceRecurring);
      expect(receiptPayload.items.single.amount, 50000);

      expect(find.byKey(const Key('recurring_confirm_button')), findsNothing);
      expect(find.byKey(const Key('recurring_skip_button')), findsNothing);
      expect(find.text('Recurring'), findsOneWidget);
      expect(find.text('-Rp50.000'), findsWidgets);

      // Seed a second review rule and skip it from its chat card.
      final food = groups.firstWhere((g) => g.name == 'Food');
      await recurring.createRule(
        type: EntryType.expense,
        amount: 30000,
        groupId: food.id,
        note: 'Internet',
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-21',
        mode: recurringModeReview,
      );
      expect(await recurring.processDue(), 1);
      await tester.pumpAndSettle();

      expect(find.text('Internet'), findsOneWidget);
      expect(find.text('-Rp30.000'), findsOneWidget);
      expect(find.byKey(const Key('recurring_confirm_button')), findsOneWidget);
      expect(find.byKey(const Key('recurring_skip_button')), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('recurring_skip_button')));

      final entriesAfterSkip = await h.db.select(h.db.ledgerEntries).get();
      expect(entriesAfterSkip.length, 1);
      final allOccurrences = await h.db.select(h.db.recurringOccurrences).get();
      expect(
        allOccurrences.where((o) => o.status == recurringStatusSkipped).length,
        1,
      );
      final chatAfterSkip = await h.db.select(h.db.chatMessages).get();
      final skippedMessage = chatAfterSkip.firstWhere(
        (m) => m.kind == chatKindRecurringDue,
      );
      expect(
        RecurringDuePayload.decode(skippedMessage.payload)!.status,
        recurringStatusSkipped,
      );
      expect(find.byKey(const Key('recurring_confirm_button')), findsNothing);
      expect(find.byKey(const Key('recurring_skip_button')), findsNothing);
      expect(find.text('Skipped'), findsOneWidget);
      expect(find.text('Internet'), findsOneWidget);
    },
    seed: (h) async {
      final recurring = RecurringService(h.db, h.service);
      final food = (await h.service.allGroups()).firstWhere(
        (g) => g.name == 'Food',
      );
      await recurring.createRule(
        type: EntryType.expense,
        amount: 50000,
        groupId: food.id,
        note: 'Kos',
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-21',
        mode: recurringModeReview,
        reminderDaysBefore: null,
      );
      expect(await recurring.processDue(), 1);
    },
  );

  appTest('manager creates an auto rule that posts today and lists it', (
    tester,
    h,
  ) async {
    await tester.tap(find.byKey(const Key('chat_recurring_button')));
    await tester.pumpAndSettle();
    expect(find.text('Recurring transactions'), findsOneWidget);
    expect(find.text('No recurring transactions yet'), findsOneWidget);
    expect(find.byKey(const Key('recurring_add_button')), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('recurring_add_button')));
    expect(find.text('New recurring rule'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('recurring_amount')), '25rb');
    await tester.enterText(
      find.byKey(const Key('recurring_note')),
      'Kopi bulanan',
    );
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('recurring_save')));

    final rules = await h.db.select(h.db.recurringRules).get();
    expect(rules.length, 1);
    final rule = rules.single;
    expect(rule.kind, 'expense');
    expect(rule.amount, 25000);
    expect(rule.note, 'Kopi bulanan');
    expect(rule.frequency, 'monthly');
    expect(rule.startOn, '2026-12-21');
    expect(rule.mode, recurringModeAuto);
    expect(rule.groupId, isNotNull);
    expect(rule.pausedAt, isNull);

    final entries = await h.db.select(h.db.ledgerEntries).get();
    expect(entries.length, 1);
    expect(entries.single.amount, 25000);
    expect(entries.single.source, entrySourceRecurring);
    expect(entries.single.occurredOn, '2026-12-21');
    expect(entries.single.groupId, rule.groupId);
    expect(entries.single.note, 'Kopi bulanan');

    final occurrences = await h.db.select(h.db.recurringOccurrences).get();
    expect(occurrences.length, 1);
    expect(occurrences.single.status, recurringStatusPosted);
    expect(occurrences.single.ruleId, rule.id);

    final messages = await h.db.select(h.db.chatMessages).get();
    expect(messages.length, 1);
    expect(messages.single.kind, chatKindReceipt);
    expect(
      ChatReceiptPayload.decode(messages.single.payload).items.single.source,
      entrySourceRecurring,
    );

    // Back in the manager sheet, the new rule is listed.
    expect(find.byKey(Key('recurring_rule_${rule.id}')), findsOneWidget);
    expect(find.text('Recurring transactions'), findsOneWidget);
    expect(find.text('Kopi bulanan'), findsWidgets);
    expect(find.text('-Rp25.000'), findsWidgets);

    // Closing the manager returns to Chat where the receipt has the badge.
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();
    expect(find.text('Recurring transactions'), findsNothing);
    expect(find.text('Kopi bulanan'), findsOneWidget);
    expect(find.text('Recurring'), findsOneWidget);
    expect(find.text('-Rp25.000'), findsWidgets);
  });

  appTest(
    'editor edits mutable fields, validates amount, and locks schedule',
    (tester, h) async {
      final recurring = RecurringService(h.db, h.service);
      final rule = (await recurring.allRules()).single;
      await tester.tap(find.byKey(const Key('chat_recurring_button')));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.byKey(Key('recurring_edit_${rule.id}')));
      expect(find.text('Edit recurring rule'), findsOneWidget);
      expect(
        find.textContaining('The schedule cannot be changed'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('recurring_frequency_monthly')),
        findsNothing,
      );
      expect(find.byKey(const Key('recurring_start_date')), findsNothing);
      final amountField = tester.widget<TextField>(
        find.byKey(const Key('recurring_amount')),
      );
      expect(amountField.controller?.text, '20000');
      expect(find.text('1 day before'), findsWidgets);

      await tester.enterText(find.byKey(const Key('recurring_amount')), 'abc');
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('recurring_save')));
      expect(find.text('Amount not recognised.'), findsWidgets);
      expect((await recurring.getRule(rule.id))!.amount, 20000);

      await tester.enterText(
        find.byKey(const Key('recurring_amount')),
        '30rb + 5rb',
      );
      await tester.enterText(find.byKey(const Key('recurring_note')), 'Baru');
      await tester.pump();
      await tapVisible(
        tester,
        find.byKey(const Key('recurring_reminder_switch')),
      );
      await tapVisible(
        tester,
        find.byKey(const Key('recurring_end_date_clear')),
      );
      expect(find.text('No end date'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('recurring_mode_auto')));
      await tapVisible(tester, find.byKey(const Key('recurring_save')));
      await tester.pumpAndSettle();
      expect(find.text('Edit recurring rule'), findsNothing);

      final updated = (await recurring.getRule(rule.id))!;
      expect(updated.amount, 35000);
      expect(updated.note, 'Baru');
      expect(updated.mode, recurringModeAuto);
      expect(updated.reminderDaysBefore, isNull);
      expect(updated.endOn, isNull);
      expect(updated.frequency, 'monthly');
      expect(updated.startOn, '2026-12-21');

      // The app shell already materialized today's occurrence at startup, so
      // editing keeps that frozen pending snapshot and schedules the next one.
      expect(updated.nextDueOn, '2027-01-21');
      expect(await h.db.select(h.db.ledgerEntries).get(), isEmpty);
      final occurrences = await recurring.occurrencesForRule(rule.id);
      expect(occurrences.length, 1);
      expect(occurrences.single.status, recurringStatusPendingReview);
      final frozen = RecurringSnapshot.decode(occurrences.single.snapshot)!;
      expect(frozen.mode, recurringModeReview);
      expect(frozen.amount, 20000);

      // The updated rule is visible again in the manager.
      expect(find.byKey(Key('recurring_rule_${rule.id}')), findsOneWidget);
    },
    seed: (h) async {
      final recurring = RecurringService(h.db, h.service);
      final food = (await h.service.allGroups()).firstWhere(
        (g) => g.name == 'Food',
      );
      await recurring.createRule(
        type: EntryType.expense,
        amount: 20000,
        groupId: food.id,
        note: 'Lama',
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-21',
        endOn: '2027-01-21',
        mode: recurringModeReview,
        reminderDaysBefore: 1,
      );
    },
  );

  appTest(
    'manager pauses, resumes, and deletes a rule',
    (tester, h) async {
      final recurring = RecurringService(h.db, h.service);
      final rule = (await recurring.allRules()).single;
      await tester.tap(find.byKey(const Key('chat_recurring_button')));
      await tester.pumpAndSettle();
      final card = find.byKey(Key('recurring_rule_${rule.id}'));
      final pauseButton = find.byKey(Key('recurring_pause_${rule.id}'));
      final deleteButton = find.byKey(Key('recurring_delete_${rule.id}'));

      expect(card, findsOneWidget);
      expect(find.text('Paused'), findsNothing);

      await tapVisible(tester, pauseButton);
      var stored = (await recurring.getRule(rule.id))!;
      expect(stored.pausedAt, isNotNull);
      expect(
        find.descendant(of: card, matching: find.text('Paused')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Resume')),
        findsOneWidget,
      );

      await tapVisible(tester, pauseButton);
      stored = (await recurring.getRule(rule.id))!;
      expect(stored.pausedAt, isNull);
      expect(find.text('Paused'), findsNothing);

      await tapVisible(tester, deleteButton);
      expect(find.text('Delete this recurring rule?'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(await recurring.getRule(rule.id), isNull);
      expect(find.byKey(Key('recurring_rule_${rule.id}')), findsNothing);
      expect(find.text('No recurring transactions yet'), findsOneWidget);
    },
    seed: (h) async {
      final recurring = RecurringService(h.db, h.service);
      final food = (await h.service.allGroups()).firstWhere(
        (g) => g.name == 'Food',
      );
      await recurring.createRule(
        type: EntryType.expense,
        amount: 40000,
        groupId: food.id,
        note: 'Langganan',
        frequency: RecurrenceFrequency.monthly,
        startOn: '2026-12-21',
        mode: recurringModeAuto,
      );
    },
  );
}
