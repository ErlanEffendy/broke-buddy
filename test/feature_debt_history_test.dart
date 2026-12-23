import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/notification_gateway.dart';
import 'package:broke_buddy/domain/filter_state.dart';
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
  final tempDir =
      Directory.systemTemp.createTempSync('broke_buddy_debt_history_test_');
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

Future<void> seedActiveAndSettled(Harness h) async {
  await h.service.saveDrafts([
    EntryDraft(
      id: 'budi-borrow',
      type: EntryType.debtBorrow,
      amount: 50000,
      occurredOn: '2026-12-18',
      personName: 'Budi',
    ),
    EntryDraft(
      id: 'dedi-lend',
      type: EntryType.debtLend,
      amount: 20000,
      occurredOn: '2026-12-18',
      personName: 'Dedi',
    ),
  ]);
  await h.service.saveDrafts([
    EntryDraft(
      id: 'dedi-collect',
      type: EntryType.debtCollect,
      amount: 20000,
      occurredOn: '2026-12-20',
      personName: 'Dedi',
    ),
  ]);
}

Future<void> seedSettledOnly(Harness h) async {
  await h.service.saveDrafts([
    EntryDraft(
      id: 'dedi-lend',
      type: EntryType.debtLend,
      amount: 20000,
      occurredOn: '2026-12-18',
      personName: 'Dedi',
    ),
  ]);
  await h.service.saveDrafts([
    EntryDraft(
      id: 'dedi-collect',
      type: EntryType.debtCollect,
      amount: 20000,
      occurredOn: '2026-12-20',
      personName: 'Dedi',
    ),
  ]);
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('history shows settled accounts, filters, and opens detail',
      (tester) async {
    late String dediDebtId;
    final h = await pumpApp(
      tester,
      seed: (h) async {
        await seedActiveAndSettled(h);
        final person = (await h.service.findPersonByName('Dedi'))!;
        final debts = await (h.db.select(h.db.debts)
              ..where((t) => t.personId.equals(person.id)))
            .get();
        dediDebtId = debts.single.id;
      },
    );
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();
      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Dedi'), findsNothing);

      // Main history button opens the all-debts history screen.
      await tester.tap(find.byKey(const Key('debts_history_button')));
      await tester.pumpAndSettle();
      expect(find.text('Debt history'), findsOneWidget);
      expect(find.text('Budi'), findsWidgets);
      expect(find.text('Dedi'), findsWidgets);
      expect(
        find.descendant(
          of: find.byKey(Key('history_account_$dediDebtId')),
          matching: find.text('Paid'),
        ),
        findsOneWidget,
      );
      expect(find.text('Borrow'), findsOneWidget);
      expect(find.text('Lend'), findsOneWidget);
      expect(find.text('Receive'), findsOneWidget);
      expect(find.text('+Rp50.000'), findsOneWidget);
      expect(find.text('+Rp20.000'), findsOneWidget);
      expect(find.text('-Rp20.000'), findsOneWidget);

      // Status filter: Paid shows only settled Dedi.
      await tapVisible(
        tester,
        find.byKey(const Key('history_filter_status_paid')),
      );
      expect(find.text('Dedi'), findsWidgets);
      expect(find.text('Budi'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(Key('history_account_$dediDebtId')),
          matching: find.text('Paid'),
        ),
        findsOneWidget,
      );

      // Status filter: Active shows only Budi.
      await tapVisible(
        tester,
        find.byKey(const Key('history_filter_status_active')),
      );
      expect(find.text('Budi'), findsWidgets);
      expect(find.text('Dedi'), findsNothing);

      // Direction filter scopes both accounts and transactions.
      await tapVisible(
        tester,
        find.byKey(const Key('history_filter_direction_receivable')),
      );
      expect(find.text('Budi'), findsNothing);
      expect(find.text('Dedi'), findsNothing);
      expect(find.text('No debts match this filter.'), findsOneWidget);
      expect(find.text('No transactions for this filter.'), findsOneWidget);

      await tapVisible(
        tester,
        find.byKey(const Key('history_filter_status_all')),
      );
      expect(find.text('Dedi'), findsWidgets);
      expect(find.text('Budi'), findsNothing);

      await tapVisible(
        tester,
        find.byKey(const Key('history_filter_direction_all')),
      );
      expect(find.text('Budi'), findsWidgets);
      expect(find.text('Dedi'), findsWidgets);

      // Tapping Dedi's account pops history and opens the full detail sheet.
      await tapVisible(
        tester,
        find.byKey(Key('history_account_$dediDebtId')),
      );
      expect(find.text('Debt history'), findsNothing);
      expect(find.text('Debt with Dedi'), findsOneWidget);
      expect(find.text('Paid'), findsWidgets);
      expect(find.text('Rp0'), findsWidgets);
      expect(find.byKey(const Key('debt_quick_settle_button')), findsNothing);

      // Dismissing the detail sheet leaves the user on the main Debts page.
      await tapVisible(tester, find.byTooltip('Close').last);
      expect(find.text('Debt with Dedi'), findsNothing);
      expect(find.byKey(const Key('debts_filter_button')), findsOneWidget);
      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Dedi'), findsNothing);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('all settled debts show no-active empty state with history button',
      (tester) async {
    final h = await pumpApp(tester, seed: seedSettledOnly);
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();
      expect(find.text('Dedi'), findsNothing);
      expect(find.text('No active debts'), findsOneWidget);
      expect(
        find.byKey(const Key('debts_empty_history_button')),
        findsOneWidget,
      );
      // FAB stays available because debt history exists.
      expect(find.text('Record debt / loan'), findsOneWidget);

      await tapVisible(
        tester,
        find.byKey(const Key('debts_empty_history_button')),
      );
      expect(find.text('Debt history'), findsOneWidget);
      expect(find.text('Dedi'), findsWidgets);
      expect(find.text('Paid'), findsWidgets);
      expect(
        find.byKey(const Key('history_filter_status_all')),
        findsOneWidget,
      );
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('legacy persisted paid filter still renders active only on main',
      (tester) async {
    final h = await pumpApp(
      tester,
      seed: (h) async {
        await h.service.saveDebtsFilter(
          const DebtsFilterState(
            datePreset: DateRangePreset.allTime,
            direction: DebtDirectionFilter.all,
            status: DebtStatusFilter.paid,
            sort: DebtSort.largest,
          ),
        );
        await seedActiveAndSettled(h);
      },
    );
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();
      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Dedi'), findsNothing);
      expect(find.text('Paid'), findsNothing);
      final saved = await h.service.loadDebtsFilter();
      expect(saved.status, DebtStatusFilter.active);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('filtered main detail uses the selected date-range cutoff',
      (tester) async {
    final h = await pumpApp(
      tester,
      seed: (h) async {
        await h.service.saveDrafts([
          EntryDraft(
            id: 'budi-nov',
            type: EntryType.debtBorrow,
            amount: 100000,
            occurredOn: '2026-11-20',
            personName: 'Budi',
          ),
        ]);
        await h.service.saveDrafts([
          EntryDraft(
            id: 'budi-dec-repay',
            type: EntryType.debtRepay,
            amount: 40000,
            occurredOn: '2026-12-10',
            personName: 'Budi',
          ),
        ]);
      },
    );
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();
      // All-time main shows the current Rp60.000 balance.
      expect(find.text('Rp60.000'), findsWidgets);

      await tester.tap(find.byKey(const Key('debts_filter_button')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('filter_date_lastMonth')));
      await tapVisible(tester, find.byKey(const Key('filter_apply')));
      // As of 30 Nov the full Rp100.000 was still outstanding.
      expect(find.text('Rp100.000'), findsWidgets);
      expect(find.text('Rp60.000'), findsNothing);

      await tapVisible(tester, find.text('Budi'));
      expect(find.text('Debt with Budi'), findsOneWidget);
      expect(find.text('Rp100.000'), findsWidgets);
      expect(find.text('Rp60.000'), findsNothing);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('fresh install history button opens the empty history state',
      (tester) async {
    final h = await pumpApp(tester);
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();
      expect(find.text('No debts recorded'), findsOneWidget);
      expect(find.byKey(const Key('debts_history_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('debts_history_button')));
      await tester.pumpAndSettle();
      expect(find.text('Debt history'), findsOneWidget);
      expect(find.text('No debt history yet'), findsOneWidget);
    } finally {
      await finishApp(tester, h);
    }
  });
}
