import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/savings_service.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/state/providers.dart';
import 'package:broke_buddy/ui/theme.dart' show groupColorChoices;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

DateTime _fixedNow() => DateTime(2026, 12, 21, 10);

class Harness {
  final AppDatabase db;
  final LedgerService service;
  final AttachmentStore attachments;

  const Harness(this.db, this.service, this.attachments);
}

Future<Harness> createHarness({String language = 'en'}) async {
  final db = AppDatabase(NativeDatabase.memory());
  final tempDir = Directory.systemTemp.createTempSync(
    'broke_buddy_goals_test_',
  );
  final attachments = AttachmentStore(tempDir);
  final service = LedgerService(db, clock: _fixedNow, attachments: attachments);
  await service.ensureSeeded(languageCode: language);
  await service.setLanguageCode(language);
  return Harness(db, service, attachments);
}

Future<void> pumpSeededApp(WidgetTester tester, Harness h) async {
  await initializeDateFormatting('en_US');
  await initializeDateFormatting('id_ID');
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(h.db),
        attachmentStoreProvider.overrideWithValue(h.attachments),
        ledgerServiceProvider.overrideWithValue(h.service),
      ],
      child: const BrokeBuddyApp(),
    ),
  );
  await tester.pumpAndSettle();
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

Future<void> scrollToInGroups(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    260,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'savings goal shows in Groups, opens detail, validates withdraw, and updates balance',
    (tester) async {
      final h = await createHarness();
      try {
        final savings = SavingsService(h.db, clock: _fixedNow);
        final goal = await savings.createGoal(
          name: 'Dana Darurat',
          targetAmount: 1000000,
          targetDate: '2027-06-30',
          iconKey: 'savings',
          colorValue: groupColorChoices[2],
          note: '6 bulan pengeluaran',
        );
        await savings.addContribution(
          goalId: goal.id,
          deposit: true,
          amount: 250000,
          occurredOn: '2026-12-20',
          note: 'Awal',
        );
        await pumpSeededApp(tester, h);

        await tester.tap(find.text('Groups'));
        await tester.pumpAndSettle();

        final goalCard = find.byKey(Key('goal_card_${goal.id}'));
        await scrollToInGroups(tester, goalCard);
        expect(find.text('Dana Darurat'), findsWidgets);
        expect(find.textContaining('Rp250.000'), findsWidgets);
        expect(find.textContaining('Rp750.000'), findsWidgets);
        expect(find.textContaining('Set aside'), findsWidgets);

        await tester.tap(goalCard);
        await tester.pumpAndSettle();
        expect(find.text('Goal details'), findsOneWidget);
        expect(find.textContaining('Awal'), findsOneWidget);
        expect(find.textContaining('Rp750.000'), findsWidgets);
        expect(find.textContaining('Set aside'), findsWidgets);

        // Add funds with an expression: 50rb + 25rb = 75000.
        await tapVisible(
          tester,
          find.byKey(const Key('goal_add_funds_button')),
        );
        expect(
          find.byKey(const Key('goal_contribution_amount')),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const Key('goal_contribution_amount')),
          '50rb + 25rb',
        );
        await tester.pump();
        await tapVisible(
          tester,
          find.byKey(const Key('goal_contribution_save')),
        );

        expect(await savings.balanceFor(goal.id), 325000);
        expect(find.textContaining('Rp325.000'), findsWidgets);
        expect(find.textContaining('Rp675.000'), findsWidgets);
        expect(find.text('+Rp75.000'), findsOneWidget);

        // Withdrawing more than the balance surfaces a localized error.
        await tapVisible(tester, find.byKey(const Key('goal_withdraw_button')));
        await tester.enterText(
          find.byKey(const Key('goal_contribution_amount')),
          '999rb',
        );
        await tester.pump();
        await tapVisible(
          tester,
          find.byKey(const Key('goal_contribution_save')),
        );
        expect(find.text('Not enough balance in this goal.'), findsOneWidget);
        expect(await savings.balanceFor(goal.id), 325000);

        // A valid withdrawal succeeds and closes the sheet.
        await tester.enterText(
          find.byKey(const Key('goal_contribution_amount')),
          '25rb',
        );
        await tester.pump();
        expect(find.text('Not enough balance in this goal.'), findsNothing);
        await tapVisible(
          tester,
          find.byKey(const Key('goal_contribution_save')),
        );

        expect(find.byKey(const Key('goal_contribution_amount')), findsNothing);
        expect(await savings.balanceFor(goal.id), 300000);
        expect(find.textContaining('Rp300.000'), findsWidgets);
        expect(find.textContaining('Rp700.000'), findsWidgets);
        expect(find.text('-Rp25.000'), findsOneWidget);
        final history = await savings.contributionsFor(goal.id);
        expect(history.length, 3);
      } finally {
        await finishApp(tester, h);
      }
    },
  );

  testWidgets(
    'group cards show safe spending and detail shows forecast and recap action',
    (tester) async {
      final h = await createHarness();
      try {
        final trip = await h.service.createGroup(
          name: 'Trip',
          emoji: '',
          colorValue: 0xFFC6DFEF,
          scheduleType: scheduleFixed,
          startDate: '2026-12-15',
          endDate: '2026-12-25',
          budgetAmount: 1000000,
        );
        final completedPeriod = await h.service.addFixedPeriod(
          trip.id,
          startDate: '2026-12-01',
          endDate: '2026-12-10',
          budgetAmount: 500000,
        );
        await h.service.saveDrafts([
          EntryDraft(
            id: 'trip-big',
            type: EntryType.expense,
            amount: 700000,
            occurredOn: '2026-12-21',
            groupId: trip.id,
            note: 'hotel',
          ),
        ]);
        await pumpSeededApp(tester, h);

        await tester.tap(find.text('Groups'));
        await tester.pumpAndSettle();
        // Trip is the newest active group and appears first with a safe line.
        expect(find.textContaining('Safe to spend'), findsWidgets);
        expect(find.textContaining('Rp60.000'), findsWidgets);
        expect(find.textContaining('5 days left'), findsWidgets);

        await tester.tap(find.text('Trip'));
        await tester.pumpAndSettle();
        expect(find.text('Spending forecast'), findsOneWidget);
        expect(find.text('On track'), findsNothing);
        expect(find.text('May go over'), findsOneWidget);
        expect(find.text('Projected Rp1.100.000'), findsOneWidget);
        expect(find.text('Projected Rp100.000 over'), findsOneWidget);
        expect(
          find.textContaining('Budget may run out on 25 Dec 2026'),
          findsOneWidget,
        );
        expect(find.textContaining('Safe to spend'), findsWidgets);

        final periods = (await h.db.select(h.db.groupPeriods).get())
            .where((p) => p.groupId == trip.id)
            .toList();
        final currentPeriod = periods.firstWhere(
          (p) => p.startDate == '2026-12-15',
        );
        expect(
          find.byKey(Key('period_recap_${currentPeriod.id}')),
          findsNothing,
        );

        await tester.tap(find.text('1–10 Dec 2026'));
        await tester.pumpAndSettle();
        final recapButton = find.byKey(
          Key('period_recap_${completedPeriod.id}'),
        );
        expect(recapButton, findsOneWidget);
        await tester.tap(recapButton);
        await tester.pumpAndSettle();
      } finally {
        await finishApp(tester, h);
      }
    },
  );

  testWidgets('group detail delete offers undo and repeat saves a new entry', (
    tester,
  ) async {
    final h = await createHarness();
    try {
      final food = (await h.service.allGroups()).firstWhere(
        (g) => g.name == 'Food',
      );
      final receipts = await h.service.saveDrafts([
        EntryDraft(
          id: 'lunch-draft',
          type: EntryType.expense,
          amount: 25000,
          occurredOn: '2026-12-21',
          groupId: food.id,
          note: 'lunch',
        ),
      ]);
      final entryId = receipts.single.entryId!;
      await pumpSeededApp(tester, h);

      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      expect(find.text('lunch'), findsOneWidget);

      // Edit entry sheet, delete, confirm.
      await tester.tap(find.text('lunch'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('entry_delete')));
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(find.text('Entry deleted.'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(find.text('lunch'), findsNothing);

      // Undo restores the soft-deleted entry.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Entry restored.'), findsOneWidget);
      expect(find.text('lunch'), findsWidgets);
      final restored = await (h.db.select(
        h.db.ledgerEntries,
      )..where((t) => t.id.equals(entryId))).getSingle();
      expect(restored.deletedAt, isNull);

      // Repeat opens a prefilled form for today and saves a new record.
      await tapVisible(tester, find.byKey(Key('entry_repeat_$entryId')));
      expect(find.text('Repeat entry'), findsOneWidget);
      final amountField = tester.widget<TextField>(
        find.byKey(const Key('entry_amount')),
      );
      expect(amountField.controller?.text, '25000');
      await tapVisible(tester, find.byKey(const Key('entry_save')));
      expect(find.text('Repeat entry'), findsNothing);

      final live = await (h.db.select(
        h.db.ledgerEntries,
      )..where((t) => t.deletedAt.isNull())).get();
      expect(live.length, 2);
      expect(live.every((e) => e.note == 'lunch' && e.amount == 25000), isTrue);
      expect(find.text('lunch'), findsNWidgets(2));
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets(
    'goal form validates, evaluates expressions, and creates a goal',
    (tester) async {
      final h = await createHarness();
      try {
        await pumpSeededApp(tester, h);
        await tester.tap(find.text('Groups'));
        await tester.pumpAndSettle();

        final addButton = find.byKey(const Key('goal_add_button'));
        await scrollToInGroups(tester, addButton);
        await tester.tap(addButton);
        await tester.pumpAndSettle();
        expect(find.text('New goal'), findsOneWidget);

        // Empty target shows a localized validation message.
        await tapVisible(tester, find.byKey(const Key('goal_form_save')));
        expect(find.text('Target must be greater than 0.'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('goal_form_name')),
          'Liburan',
        );
        await tester.enterText(
          find.byKey(const Key('goal_form_target')),
          '2jt + 500rb',
        );
        await tester.pump();
        expect(find.text('Rp2.500.000'), findsOneWidget);
        await tapVisible(tester, find.byKey(const Key('goal_form_icon_plane')));
        await tapVisible(tester, find.byKey(const Key('goal_form_color_1')));
        await tester.enterText(find.byKey(const Key('goal_form_note')), 'trip');
        await tapVisible(tester, find.byKey(const Key('goal_form_save')));

        expect(find.text('New goal'), findsNothing);
        final goals = await h.db.select(h.db.savingsGoals).get();
        expect(goals.length, 1);
        final goal = goals.single;
        expect(goal.name, 'Liburan');
        expect(goal.targetAmount, 2500000);
        expect(goal.iconKey, 'plane');
        expect(goal.colorValue, groupColorChoices[1]);
        expect(goal.note, 'trip');
        expect(goal.targetDate, isNull);

        final card = find.byKey(Key('goal_card_${goal.id}'));
        await scrollToInGroups(tester, card);
        expect(find.text('Liburan'), findsWidgets);
        expect(find.textContaining('Rp2.500.000'), findsWidgets);
      } finally {
        await finishApp(tester, h);
      }
    },
  );
}
