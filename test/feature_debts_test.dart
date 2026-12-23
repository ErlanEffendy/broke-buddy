import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/debt_plan_service.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/notification_gateway.dart';
import 'package:broke_buddy/domain/chat_payload.dart';
import 'package:broke_buddy/domain/models.dart';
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
  final tempDir = Directory.systemTemp.createTempSync('broke_buddy_debts_test_');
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

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<Debt> seedDebtWithPlan(
  Harness h, {
  String person = 'Budi',
  int amount = 300000,
  String? dueOn = '2026-12-23',
  int? installment = 100000,
  int? reminder = 1,
}) async {
  await h.service.saveDrafts([
    EntryDraft(
      id: 'seed-${person.toLowerCase()}',
      type: EntryType.debtBorrow,
      amount: amount,
      occurredOn: '2026-12-18',
      personName: person,
      source: 'form',
    ),
  ]);
  final personRow = await h.service.findPersonByName(person);
  expect(personRow, isNotNull);
  final debts = await (h.db.select(h.db.debts)
        ..where((t) => t.personId.equals(personRow!.id)))
      .get();
  final debt = debts.singleWhere((d) => d.direction == DebtKeys.iOwe);
  final plans = DebtPlanService(h.db, h.service);
  if (dueOn != null || installment != null || reminder != null) {
    await plans.setPlan(
      debtId: debt.id,
      dueOn: dueOn,
      installmentAmount: installment,
      reminderDaysBefore: reminder,
    );
  }
  return (await plans.getDebt(debt.id))!;
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('debts show due badge, plan card, and quick settle advances plan',
      (tester) async {
    late Debt debt;
    final h = await pumpApp(
      tester,
      seed: (h) async {
        debt = await seedDebtWithPlan(h);
      },
    );
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();

      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Due in 2 days'), findsOneWidget);

      await tester.tap(find.text('Budi'));
      await tester.pumpAndSettle();

      expect(find.text('Debt with Budi'), findsOneWidget);
      expect(find.text('Payment plan'), findsOneWidget);
      expect(find.text('23 Dec 2026'), findsOneWidget);
      expect(find.text('Rp100.000'), findsWidgets);
      expect(find.text('1 day before'), findsOneWidget);
      expect(find.text('Due in 2 days'), findsWidgets);

      await tapVisible(
        tester,
        find.byKey(const Key('debt_quick_settle_button')),
      );
      expect(find.text('Remaining balance'), findsOneWidget);
      expect(find.text('Pay remaining'), findsWidgets);
      final amountField = tester.widget<TextField>(
        find.byKey(const Key('quick_settle_amount')),
      );
      expect(amountField.controller?.text, '300000');

      await tester.enterText(
        find.byKey(const Key('quick_settle_amount')),
        '100000',
      );
      await tester.enterText(
        find.byKey(const Key('quick_settle_note')),
        'cicilan 1',
      );
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('quick_settle_save')));

      expect(find.text('Payment saved.'), findsOneWidget);
      expect(find.text('Remaining balance'), findsNothing);

      final plans = DebtPlanService(h.db, h.service);
      expect(await plans.balanceForDebt(debt.id), 200000);
      final entries = await plans.entriesForDebt(debt.id);
      expect(entries, hasLength(2));
      expect(entries.first.kind, DebtKeys.repay);
      expect(entries.first.amount, 100000);
      expect(entries.first.note, 'cicilan 1');
      final updated = (await plans.getDebt(debt.id))!;
      expect(updated.dueOn, '2027-01-23');
      expect(updated.installmentAmount, 100000);
      expect(updated.reminderDaysBefore, 1);

      final messages = await h.db.select(h.db.chatMessages).get();
      expect(messages, hasLength(1));
      expect(messages.single.kind, 'receipt');
      final payload = ChatReceiptPayload.decode(messages.single.payload);
      expect(payload.items.single.type, EntryType.debtRepay);
      expect(payload.items.single.amount, 100000);
      expect(payload.items.single.balanceAfter, 200000);

      // Detail sheet refreshed from the debts stream.
      expect(find.text('Rp200.000'), findsWidgets);
      expect(find.text('23 Jan 2027'), findsOneWidget);
      expect(find.text('Due in 33 days'), findsWidgets);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets(
      'plan edit updates date, expression installment and reminder, then clears',
      (tester) async {
    late Debt debt;
    final h = await pumpApp(
      tester,
      seed: (h) async {
        debt = await seedDebtWithPlan(
          h,
          dueOn: '2026-12-20',
          installment: 100000,
          reminder: 1,
        );
      },
    );
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();
      expect(find.text('1 day overdue'), findsOneWidget);

      await tester.tap(find.text('Budi'));
      await tester.pumpAndSettle();
      expect(find.text('1 day overdue'), findsWidgets);
      expect(find.text('20 Dec 2026'), findsOneWidget);
      expect(find.text('1 day before'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('debt_plan_edit_button')));
      expect(find.byKey(const Key('debt_plan_save')), findsOneWidget);

      final installmentField = tester.widget<TextField>(
        find.byKey(const Key('debt_plan_installment')),
      );
      expect(installmentField.controller?.text, '100000');

      await tester.tap(find.byKey(const Key('debt_plan_due_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('25'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('25 Dec 2026'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('debt_plan_installment')),
        '150rb',
      );
      await tester.pump();
      await tapVisible(
        tester,
        find.byKey(const Key('debt_plan_reminder_3')),
      );
      await tapVisible(tester, find.byKey(const Key('debt_plan_save')));

      expect(find.text('Payment plan saved.'), findsOneWidget);
      expect(find.byKey(const Key('debt_plan_save')), findsNothing);

      final plans = DebtPlanService(h.db, h.service);
      var updated = (await plans.getDebt(debt.id))!;
      expect(updated.dueOn, '2026-12-25');
      expect(updated.installmentAmount, 150000);
      expect(updated.reminderDaysBefore, 3);

      expect(find.text('Due in 4 days'), findsWidgets);
      expect(find.text('25 Dec 2026'), findsOneWidget);
      expect(find.text('Rp150.000'), findsOneWidget);
      expect(find.text('3 days before'), findsOneWidget);

      // Clear the plan from the edit sheet.
      await tapVisible(tester, find.byKey(const Key('debt_plan_edit_button')));
      await tapVisible(tester, find.byKey(const Key('debt_plan_clear')));
      expect(find.text('Clear payment plan?'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(find.text('Payment plan cleared.'), findsOneWidget);
      updated = (await plans.getDebt(debt.id))!;
      expect(updated.dueOn, isNull);
      expect(updated.installmentAmount, isNull);
      expect(updated.reminderDaysBefore, isNull);
      expect(find.text('No payment plan yet.'), findsOneWidget);
      expect(find.text('Due in 4 days'), findsNothing);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets(
      'plan needs a due date for installments and overpay stays in settle sheet',
      (tester) async {
    late Debt debt;
    final h = await pumpApp(
      tester,
      seed: (h) async {
        debt = await seedDebtWithPlan(
          h,
          amount: 200000,
          dueOn: null,
          installment: null,
          reminder: null,
        );
      },
    );
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Budi'));
      await tester.pumpAndSettle();
      expect(find.text('No payment plan yet.'), findsOneWidget);

      // Installment without a due date is rejected inline.
      await tapVisible(tester, find.byKey(const Key('debt_plan_edit_button')));
      await tester.enterText(
        find.byKey(const Key('debt_plan_installment')),
        '50rb',
      );
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('debt_plan_save')));
      expect(
        find.text('Set a due date before adding an installment.'),
        findsOneWidget,
      );
      final plans = DebtPlanService(h.db, h.service);
      var stored = (await plans.getDebt(debt.id))!;
      expect(stored.dueOn, isNull);
      expect(stored.installmentAmount, isNull);

      // Close the plan sheet, leaving the detail sheet open.
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('debt_plan_save')), findsNothing);

      // Overpay is rejected and the quick-settle sheet stays open.
      await tapVisible(
        tester,
        find.byKey(const Key('debt_quick_settle_button')),
      );
      await tester.enterText(
        find.byKey(const Key('quick_settle_amount')),
        '250000',
      );
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('quick_settle_save')));

      expect(
        find.text('Amount is more than the remaining balance of Rp200.000.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('quick_settle_save')), findsOneWidget);
      expect(await plans.balanceForDebt(debt.id), 200000);
      expect(await plans.entriesForDebt(debt.id), hasLength(1));
      expect(await h.db.select(h.db.chatMessages).get(), isEmpty);

      // A full settlement expression settles the debt.
      await tester.enterText(
        find.byKey(const Key('quick_settle_amount')),
        '200rb',
      );
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('quick_settle_save')));

      expect(find.text('Payment saved.'), findsOneWidget);
      expect(await plans.balanceForDebt(debt.id), 0);
      expect(await h.db.select(h.db.chatMessages).get(), hasLength(1));
      expect(find.byKey(const Key('debt_quick_settle_button')), findsNothing);
      expect(find.text('Paid'), findsWidgets);
    } finally {
      await finishApp(tester, h);
    }
  });
}
