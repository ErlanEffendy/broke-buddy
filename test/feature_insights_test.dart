import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/core/formatters.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/insights.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/state/providers.dart';
import 'package:broke_buddy/ui/hum.dart';
import 'package:broke_buddy/ui/insights_widgets.dart';
import 'package:broke_buddy/ui/summary_screen.dart';
import 'package:broke_buddy/ui/theme.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class Harness {
  final AppDatabase db;
  final LedgerService service;
  final AttachmentStore attachments;
  final DateTime now;

  const Harness(this.db, this.service, this.attachments, this.now);
}

Future<Harness> createHarness(
  WidgetTester tester, {
  String language = 'en',
  DateTime? now,
  Future<void> Function(Harness h)? seed,
}) async {
  await initializeDateFormatting('en_US');
  await initializeDateFormatting('id_ID');
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final fixedNow = now ?? DateTime(2026, 12, 21, 10);
  final db = AppDatabase(NativeDatabase.memory());
  final tempDir =
      Directory.systemTemp.createTempSync('broke_buddy_insights_test_');
  final attachments = AttachmentStore(tempDir);
  final service = LedgerService(
    db,
    clock: () => fixedNow,
    attachments: attachments,
  );
  await service.ensureSeeded(languageCode: language);
  await service.setLanguageCode(language);

  final h = Harness(db, service, attachments, fixedNow);
  if (seed != null) await seed(h);
  return h;
}

List<Override> _overrides(Harness h) => [
      databaseProvider.overrideWithValue(h.db),
      attachmentStoreProvider.overrideWithValue(h.attachments),
      ledgerServiceProvider.overrideWithValue(h.service),
    ];

Future<void> pumpFullApp(WidgetTester tester, Harness h) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(h),
      child: const BrokeBuddyApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> pumpInsightsHarness(
  WidgetTester tester,
  Harness h,
  Widget child, {
  String language = 'en',
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(h),
      child: MaterialApp(
        theme: buildAppTheme(HumPalettes.pear),
        locale: Locale(language),
        supportedLocales: const [Locale('en'), Locale('id')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) =>
            HumBackdrop(child: child ?? const SizedBox.shrink()),
        home: Scaffold(
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> finishApp(WidgetTester tester, Harness h) async {
  // Unmount first so Riverpod cancels Drift streams, then flush Drift's
  // zero-duration cancel timers.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 20));
  await tester.pump(const Duration(milliseconds: 20));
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

Future<ExpenseGroup> _groupNamed(Harness h, String name) async {
  return (await h.service.allGroups()).firstWhere((g) => g.name == name);
}

Future<void> _budgetCurrentPeriod(Harness h, ExpenseGroup group, int budget) async {
  final period = await h.service.ensurePeriodForDate(group, h.now);
  await h.service.updatePeriod(period.id, budgetAmount: budget);
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('safe-to-spend strip shows daily total and opens group sheet',
      (tester) async {
    final h = await createHarness(
      tester,
      seed: (h) async {
        final food = await _groupNamed(h, 'Food');
        await _budgetCurrentPeriod(h, food, 310000);
        final transport = await _groupNamed(h, 'Transport');
        await _budgetCurrentPeriod(h, transport, 100000);
        await h.service.saveDrafts([
          EntryDraft(
            id: 'safe-lunch',
            type: EntryType.expense,
            amount: 50000,
            occurredOn: '2026-12-21',
            groupId: food.id,
            note: 'lunch',
          ),
          EntryDraft(
            id: 'safe-ojek',
            type: EntryType.expense,
            amount: 120000,
            occurredOn: '2026-12-20',
            groupId: transport.id,
            note: 'ojek',
          ),
        ]);
      },
    );
    try {
      final groups = await h.db.select(h.db.expenseGroups).get();
      final periods = await h.db.select(h.db.groupPeriods).get();
      final entries = await h.db.select(h.db.ledgerEntries).get();
      final summary = computeSafeToSpend(
        groups: groups,
        periods: periods,
        entries: entries,
        today: h.now,
      );
      expect(summary.hasBudgetedGroups, isTrue);
      expect(summary.budgetedGroupCount, 2);
      expect(summary.overspentGroupCount, 1);
      final foodRow =
          summary.groups.firstWhere((row) => row.budget == 310000);
      final transportRow = summary.groups
          .firstWhere((row) => row.groupId != foodRow.groupId);
      expect(transportRow.overspent, isTrue);

      await pumpInsightsHarness(
        tester,
        h,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [SafeToSpendStrip()],
        ),
      );

      expect(find.byKey(const Key('safe_to_spend_strip')), findsOneWidget);
      expect(find.text('Safe to spend today'), findsOneWidget);
      expect(find.text(formatRupiah(summary.totalDaily)), findsOneWidget);
      expect(find.text('2 groups'), findsOneWidget);
      expect(find.text('1 group over budget'), findsOneWidget);

      await tester.tap(find.byKey(const Key('safe_to_spend_strip')));
      await tester.pumpAndSettle();

      expect(find.text('Total safe per day'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Transport'), findsOneWidget);
      expect(find.text(formatRupiah(foodRow.budget)), findsWidgets);
      expect(find.text(formatRupiah(foodRow.spent)), findsWidgets);
      expect(find.text(formatRupiah(foodRow.remaining)), findsWidgets);
      expect(
        find.text('≈ ${formatRupiah(foodRow.dailyAmount)} / day'),
        findsOneWidget,
      );
      expect(find.text('${foodRow.daysLeft} days left'), findsNWidgets(2));
      expect(find.text('Over budget'), findsOneWidget);
      expect(
        find.text(formatRupiah(transportRow.spent - transportRow.budget)),
        findsOneWidget,
      );
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('safe-to-spend strip uses Indonesian copy', (tester) async {
    final h = await createHarness(
      tester,
      language: 'id',
      seed: (h) async {
        final makan = await _groupNamed(h, 'Makan');
        await _budgetCurrentPeriod(h, makan, 310000);
        await h.service.saveDrafts([
          EntryDraft(
            id: 'safe-id',
            type: EntryType.expense,
            amount: 50000,
            occurredOn: '2026-12-21',
            groupId: makan.id,
            note: 'siang',
          ),
        ]);
      },
    );
    try {
      await pumpInsightsHarness(
        tester,
        h,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [SafeToSpendStrip()],
        ),
        language: 'id',
      );
      expect(find.byKey(const Key('safe_to_spend_strip')), findsOneWidget);
      expect(find.text('Aman hari ini'), findsOneWidget);
      expect(find.text('1 grup'), findsOneWidget);

      await tester.tap(find.byKey(const Key('safe_to_spend_strip')));
      await tester.pumpAndSettle();
      expect(find.text('Total aman per hari'), findsOneWidget);
      expect(find.text('Makan'), findsOneWidget);
      expect(find.text('Rp310.000'), findsWidgets);
      expect(find.textContaining('/hari'), findsWidgets);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('weekly recap banner shows on Monday, opens sheet, and dismisses',
      (tester) async {
    final h = await createHarness(
      tester,
      seed: (h) async {
        final food = await _groupNamed(h, 'Food');
        await h.service.saveDrafts([
          EntryDraft(
            id: 'prev-week-groceries',
            type: EntryType.expense,
            amount: 75000,
            occurredOn: '2026-12-15',
            groupId: food.id,
            note: 'groceries',
          ),
        ]);
      },
    );
    try {
      await pumpInsightsHarness(
        tester,
        h,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [WeeklyRecapBanner()],
        ),
      );

      expect(find.byKey(const Key('weekly_recap_banner')), findsOneWidget);
      expect(find.text('Last week recap'), findsOneWidget);
      expect(find.text('Spent Rp75.000'), findsOneWidget);

      await tester.tap(find.byKey(const Key('weekly_recap_banner')));
      await tester.pumpAndSettle();

      expect(find.text('Weekly recap'), findsWidgets);
      expect(find.text('14–20 Dec 2026'), findsWidgets);
      expect(find.text('Rp75.000'), findsWidgets);
      expect(find.textContaining('groceries'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('6 of 7 days'), findsWidgets);
      expect(find.text('Transactions'), findsOneWidget);
      expect(find.text('Up Rp75.000 from last week'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Weekly recap'), findsNothing);

      await tester.tap(find.byKey(const Key('weekly_recap_dismiss')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weekly_recap_banner')), findsNothing);
      expect(
        await h.db.getSetting(weeklyRecapDismissedWeekKey),
        '2026-12-21',
      );
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('weekly recap banner stays hidden off Monday', (tester) async {
    final h = await createHarness(
      tester,
      now: DateTime(2026, 12, 22, 10),
      seed: (h) async {
        final food = await _groupNamed(h, 'Food');
        await h.service.saveDrafts([
          EntryDraft(
            id: 'prev-week-tuesday',
            type: EntryType.expense,
            amount: 75000,
            occurredOn: '2026-12-15',
            groupId: food.id,
            note: 'groceries',
          ),
        ]);
      },
    );
    try {
      await pumpInsightsHarness(
        tester,
        h,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [WeeklyRecapBanner()],
        ),
      );
      expect(find.byKey(const Key('weekly_recap_banner')), findsNothing);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('weekly recap banner stays hidden when last week is empty',
      (tester) async {
    final h = await createHarness(
      tester,
      seed: (h) async {
        final food = await _groupNamed(h, 'Food');
        await h.service.saveDrafts([
          EntryDraft(
            id: 'today-only',
            type: EntryType.expense,
            amount: 25000,
            occurredOn: '2026-12-21',
            groupId: food.id,
            note: 'lunch',
          ),
        ]);
      },
    );
    try {
      await pumpInsightsHarness(
        tester,
        h,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [WeeklyRecapBanner()],
        ),
      );
      expect(find.byKey(const Key('weekly_recap_banner')), findsNothing);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('summary shows insights, recap sheets, and net debt trend',
      (tester) async {
    final h = await createHarness(
      tester,
      seed: (h) async {
        final food = await _groupNamed(h, 'Food');
        await _budgetCurrentPeriod(h, food, 310000);
        final trip = await h.service.createGroup(
          name: 'Trip',
          emoji: '',
          colorValue: 0xFFC6DFEF,
          scheduleType: scheduleFixed,
          startDate: '2026-11-01',
          endDate: '2026-11-30',
          budgetAmount: 200000,
        );
        await h.service.saveDrafts([
          EntryDraft(
            id: 'sum-lunch',
            type: EntryType.expense,
            amount: 25000,
            occurredOn: '2026-12-21',
            groupId: food.id,
            note: 'lunch',
          ),
          EntryDraft(
            id: 'sum-groceries',
            type: EntryType.expense,
            amount: 75000,
            occurredOn: '2026-12-15',
            groupId: food.id,
            note: 'groceries',
          ),
          EntryDraft(
            id: 'sum-train',
            type: EntryType.expense,
            amount: 100000,
            occurredOn: '2026-11-15',
            groupId: trip.id,
            note: 'train',
          ),
        ]);
        await h.service.saveDrafts([
          const EntryDraft(
            id: 'sum-borrow',
            type: EntryType.debtBorrow,
            amount: 200000,
            occurredOn: '2026-12-21',
            personName: 'Budi',
          ),
        ]);
      },
    );
    try {
      final groups = await h.db.select(h.db.expenseGroups).get();
      final periods = await h.db.select(h.db.groupPeriods).get();
      final entries = await h.db.select(h.db.ledgerEntries).get();
      final trip = groups.firstWhere((g) => g.name == 'Trip');
      final tripPeriod =
          periods.firstWhere((period) => period.groupId == trip.id);
      final food = groups.firstWhere((g) => g.name == 'Food');
      final forecasts = computeForecasts(
        groups: groups,
        periods: periods,
        entries: entries,
        today: h.now,
      );
      expect(
        forecasts.where((f) => f.groupId == food.id),
        hasLength(1),
      );

      await pumpFullApp(tester, h);
      await tester.tap(find.text('Summary'));
      await tester.pumpAndSettle();

      // Existing entry rows stay near the top, above the new insights block.
      expect(find.text('lunch'), findsOneWidget);

      final summaryList = find
          .descendant(
            of: find.byType(SummaryScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      Finder inSummary(Finder matching) => find.descendant(
            of: find.byType(SummaryScreen),
            matching: matching,
          );
      Future<void> scrollTo(Key key) async {
        await tester.scrollUntilVisible(
          find.byKey(key),
          260,
          scrollable: summaryList,
        );
        await tester.pumpAndSettle();
      }

      await scrollTo(const Key('summary_safe_card'));
      expect(find.byKey(const Key('summary_safe_card')), findsOneWidget);
      expect(inSummary(find.text('Safe to spend today')), findsOneWidget);

      await scrollTo(const Key('summary_forecast_card'));
      expect(find.byKey(const Key('summary_forecast_card')), findsOneWidget);
      expect(inSummary(find.text('Forecast')), findsOneWidget);
      expect(inSummary(find.textContaining('Projected ')), findsOneWidget);

      await scrollTo(const Key('summary_recap_card'));
      expect(find.byKey(const Key('summary_recap_card')), findsOneWidget);
      expect(inSummary(find.text('Recaps')), findsOneWidget);
      expect(
        find.byKey(const Key('summary_weekly_recap_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('summary_weekly_recap_button')));
      await tester.pumpAndSettle();
      expect(find.text('Weekly recap'), findsWidgets);
      expect(find.text('14–20 Dec 2026'), findsWidgets);
      expect(find.text('Share'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      final tripRecapKey = Key('summary_period_recap_${tripPeriod.id}');
      expect(find.byKey(tripRecapKey), findsOneWidget);
      await tester.tap(find.byKey(tripRecapKey));
      await tester.pumpAndSettle();
      expect(find.text('Period recap'), findsWidgets);
      expect(find.text('Trip, 1–30 Nov 2026'), findsOneWidget);
      expect(find.text('Within budget'), findsOneWidget);
      expect(find.text('Rp100.000'), findsWidgets);
      expect(find.text('Share'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await scrollTo(const Key('summary_net_debt_card'));
      expect(find.byKey(const Key('summary_net_debt_card')), findsOneWidget);
      expect(inSummary(find.text('Net debt trend')), findsOneWidget);
      expect(inSummary(find.text('July 2026')), findsOneWidget);
      expect(inSummary(find.text('December 2026')), findsOneWidget);

      await tester.tap(find.byKey(const Key('summary_net_debt_card')));
      await tester.pumpAndSettle();
      expect(find.text('Monthly breakdown'), findsOneWidget);
      expect(find.text('Net debt trend'), findsWidgets);
      expect(find.text('July 2026'), findsWidgets);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
    } finally {
      await finishApp(tester, h);
    }
  });
}
