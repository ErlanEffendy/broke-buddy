import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/state/providers.dart';
import 'package:broke_buddy/ui/splash_screen.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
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
}) async {
  await initializeDateFormatting('en_US');
  await initializeDateFormatting('id_ID');
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final db = AppDatabase(NativeDatabase.memory());
  final tempDir = Directory.systemTemp.createTempSync('broke_buddy_test_');
  final attachments = AttachmentStore(tempDir);
  final service = LedgerService(
    db,
    clock: () => DateTime(2026, 12, 21, 10),
    attachments: attachments,
  );
  await service.ensureSeeded(languageCode: language);
  await service.setLanguageCode(language);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        attachmentStoreProvider.overrideWithValue(attachments),
        ledgerServiceProvider.overrideWithValue(service),
      ],
      child: const BrokeBuddyApp(),
    ),
  );
  await tester.pumpAndSettle();
  return Harness(db, service, attachments);
}

Future<void> finishApp(WidgetTester tester, Harness h) async {
  // Unmount first so Riverpod cancels Drift streams, then pump to flush the
  // zero-duration timers Drift schedules on cancel.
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
}) {
  testWidgets(description, (tester) async {
    final h = await pumpApp(tester, language: language);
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

  appTest('chat parses, confirms, saves, and updates Groups', (tester, h) async {
    expect(find.text('Your money confidant.'), findsOneWidget);
    expect(find.text('What are you logging today?'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('chat_input')),
      '25rb food lunch',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat_send')));
    await tester.pumpAndSettle();

    expect(
      find.text('Here is what I read. Check before saving.'),
      findsOneWidget,
    );
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('"lunch"'), findsOneWidget);
    expect(find.textContaining('Rp25.000'), findsWidgets);

    await tapVisible(tester, find.byKey(const Key('draft_save_all')));
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('-Rp25.000'), findsWidgets);

    final entries = await h.db.select(h.db.ledgerEntries).get();
    expect(entries.length, 1);
    expect(entries.single.amount, 25000);
    expect(entries.single.kind, 'expense');
    final messages = await h.db.select(h.db.chatMessages).get();
    expect(messages.map((m) => m.kind), contains('receipt'));

    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsWidgets);
    expect(find.text('Rp25.000'), findsWidgets);
  });

  appTest('format sheet inserts a valid example into composer', (tester, _) async {
    await tester.tap(find.byKey(const Key('chat_format_button')));
    await tester.pumpAndSettle();
    expect(find.text('How to type in Chat'), findsOneWidget);
    expect(find.text('[date] <amount> <group> [note]'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('format_example_income')));
    expect(find.text('How to type in Chat'), findsNothing);

    final editable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('chat_input')),
        matching: find.byType(EditableText),
      ),
    );
    expect(editable.controller.text, '+500rb monthly allowance');
  });

  appTest('form input saves an expense to a chosen group', (tester, h) async {
    await tester.tap(find.byKey(const Key('chat_form_button')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('entry_amount')), '50000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('entry_group_picker')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Food').last);
    await tester.enterText(find.byKey(const Key('entry_note')), 'groceries');
    await tapVisible(tester, find.byKey(const Key('entry_save')));

    final entries = await h.db.select(h.db.ledgerEntries).get();
    expect(entries.length, 1);
    expect(entries.single.amount, 50000);
    expect(entries.single.note, 'groceries');
    expect(entries.single.source, 'form');
    expect(entries.single.periodId, isNotNull);
  });

  appTest('unbudgeted group detail opens without a budget', (tester, _) async {
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Set budget'), findsOneWidget);
    expect(find.text('No budget'), findsOneWidget);
    expect(find.text('No expenses yet'), findsOneWidget);
  });

  appTest('form validation errors clear while editing', (tester, _) async {
    await tester.tap(find.byKey(const Key('chat_form_button')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('entry_save')));
    expect(find.text('Amount must be greater than 0.'), findsOneWidget);
    expect(find.text('Pick a group for this expense.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('entry_amount')), '25000');
    await tester.pump();
    expect(find.text('Amount must be greater than 0.'), findsNothing);
    expect(find.text('Pick a group for this expense.'), findsNothing);
  });

  appTest('fixed-period group with budget and add-expense flow', (tester, h) async {
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New group'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('group_name')), 'Trip');
    await tester.tap(find.text('One-time only'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('group_budget')), '1000000');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('group_submit')));

    expect(find.text('Trip'), findsOneWidget);
    final groups = await h.db.select(h.db.expenseGroups).get();
    final trip = groups.firstWhere((g) => g.name == 'Trip');
    expect(trip.scheduleType, 'fixed');
    final periods = (await h.db.select(h.db.groupPeriods).get())
        .where((p) => p.groupId == trip.id)
        .toList();
    expect(periods.length, 1);
    expect(periods.single.startDate, '2026-12-21');
    expect(periods.single.endDate, '2026-12-27');
    expect(periods.single.budgetAmount, 1000000);

    await tester.tap(find.text('Trip'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rp1.000.000'), findsWidgets);
    expect(find.text('No expenses yet'), findsOneWidget);

    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('entry_amount')), '25000');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('entry_save')));

    expect(find.text('No expenses yet'), findsNothing);
    expect(find.text('-Rp25.000'), findsWidgets);
    final entries = await h.db.select(h.db.ledgerEntries).get();
    expect(entries.single.groupId, trip.id);
    expect(entries.single.periodId, periods.single.id);

    // Edit the period budget from group details.
    await tester.tap(find.text('Edit period'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('period_budget')), '1500000');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('period_submit')));
    final updatedPeriod = (await h.db.select(h.db.groupPeriods).get())
        .firstWhere((p) => p.id == periods.single.id);
    expect(updatedPeriod.budgetAmount, 1500000);
    expect(find.textContaining('Rp1.475.000'), findsWidgets);
  });

  appTest('monthly group creation previews cycles and detail edits cycle',
      (tester, h) async {
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New group'));
    await tester.pumpAndSettle();

    expect(find.text('Repeat monthly'), findsOneWidget);
    expect(find.text('Cycle start'), findsOneWidget);
    expect(find.text('25 Nov 2026'), findsOneWidget);
    expect(find.text('25 Nov – 24 Dec 2026'), findsWidgets);
    expect(find.text('25 Dec – 24 Jan 2027'), findsOneWidget);
    expect(find.text('25 Jan – 24 Feb 2027'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('group_name')), 'Payday');
    await tapVisible(tester, find.byKey(const Key('group_icon_coffee')));
    await tester.enterText(find.byKey(const Key('group_budget')), '500000');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('group_submit')));

    final groups = await h.db.select(h.db.expenseGroups).get();
    final payday = groups.firstWhere((g) => g.name == 'Payday');
    expect(payday.scheduleType, 'monthly');
    expect(payday.cycleStartDate, '2026-11-25');
    expect(payday.iconKey, 'coffee');
    final periods = (await h.db.select(h.db.groupPeriods).get())
        .where((p) => p.groupId == payday.id)
        .toList();
    expect(periods.length, 1);
    expect(periods.single.startDate, '2026-11-25');
    expect(periods.single.endDate, '2026-12-24');
    expect(periods.single.budgetAmount, 500000);

    await tester.tap(find.text('Payday'));
    await tester.pumpAndSettle();
    expect(find.text('Edit budget'), findsOneWidget);
    expect(find.text('Change cycle'), findsOneWidget);

    await tester.tap(find.text('Change cycle'));
    await tester.pumpAndSettle();
    expect(find.text('Change monthly cycle'), findsOneWidget);
    expect(
      find.textContaining('Applies to this period and onward'),
      findsOneWidget,
    );
    await tapVisible(tester, find.byKey(const Key('cycle_submit')));
    expect(find.text('Change monthly cycle'), findsNothing);
  });

  appTest('cycle change after entries previews and saves a transition',
      (tester, h) async {
    final group = await h.service.createGroup(
      name: 'Cycle Group',
      emoji: '',
      colorValue: 0xFFF7D21A,
      scheduleType: scheduleMonthly,
      cycleStartDate: '2026-12-01',
    );
    await h.service.saveDrafts([
      EntryDraft(
        id: 'd1',
        type: EntryType.expense,
        amount: 25000,
        occurredOn: '2026-12-21',
        groupId: group.id,
        note: 'lunch',
      ),
    ]);

    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cycle Group'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Change cycle'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Existing periods stay unchanged'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('cycle_start_date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('25'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('25 Dec 2026'), findsOneWidget);
    expect(find.text('Transition'), findsWidgets);
    expect(find.text('1–24 Jan 2027'), findsOneWidget);
    expect(find.text('25 Jan – 24 Feb 2027'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('cycle_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Change monthly cycle'), findsNothing);

    final updated = (await h.db.select(h.db.expenseGroups).get())
        .firstWhere((g) => g.id == group.id);
    expect(updated.cycleStartDate, '2026-12-25');
    final periods = (await h.db.select(h.db.groupPeriods).get())
        .where((p) => p.groupId == group.id)
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    expect(periods.length, 3);
    expect(periods[0].startDate, '2026-12-01');
    expect(periods[1].isTransition, isTrue);
    expect(periods[1].startDate, '2027-01-01');
    expect(periods[1].endDate, '2027-01-24');
    expect(periods[2].startDate, '2027-01-25');
    expect(periods[2].endDate, '2027-02-24');

    expect(
      find.textContaining('Transition: 1–24 Jan 2027'),
      findsOneWidget,
    );
  });

  appTest('debt flow: borrow, open detail, and repay', (tester, h) async {
    await tester.tap(find.text('Debts'));
    await tester.pumpAndSettle();
    expect(find.text('No debts recorded'), findsOneWidget);

    await tester.tap(find.text('Record debt / loan'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('entry_amount')), '200000');
    await tester.enterText(find.byKey(const Key('entry_person')), 'Cici');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('entry_save')));

    expect(find.text('Cici'), findsOneWidget);
    expect(find.text('Rp200.000'), findsWidgets);

    await tester.tap(find.text('Cici'));
    await tester.pumpAndSettle();
    expect(find.text('Debt with Cici'), findsOneWidget);
    expect(find.text('Borrow'), findsOneWidget);

    await tapVisible(tester, find.text('Repay').last);
    final personField = tester.widget<TextField>(
      find.byKey(const Key('entry_person')),
    );
    expect(personField.controller?.text, 'Cici');
    await tester.enterText(find.byKey(const Key('entry_amount')), '50000');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('entry_save')));

    expect(find.text('Rp150.000'), findsWidgets);
    final entries = await h.db.select(h.db.debtLedgerEntries).get();
    expect(entries.length, 2);
    expect(entries.map((e) => e.kind), containsAll(['borrow', 'repay']));
  });

  appTest('multi-line chat keeps good drafts and reports rejected lines', (tester, h) async {
    await tester.enterText(
      find.byKey(const Key('chat_input')),
      '25rb food lunch\ntotal 100rb\nkemarin 50rb transport ojek',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat_send')));
    await tester.pumpAndSettle();

    expect(find.text('total 100rb'), findsOneWidget);
    expect(find.text('Not recorded'), findsOneWidget);
    expect(find.text('Save all (2)'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('draft_save_all')));

    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Not recorded'), findsOneWidget);
    final entries = await h.db.select(h.db.ledgerEntries).get();
    expect(entries.length, 2);
    expect(entries.map((e) => e.amount), containsAll([25000, 50000]));
  });

  appTest('summary uses the selected date range', (tester, h) async {
    final service = h.service;
    final foods = (await service.allGroups())
        .firstWhere((g) => g.name == 'Food');
    // Monthly groups do not cover dates before their cycle start, so put the
    // previous-month expense in a one-time group that existed then.
    final trip = await service.createGroup(
      name: 'Trip',
      emoji: '',
      colorValue: 0xFFC6DFEF,
      scheduleType: scheduleFixed,
      startDate: '2026-11-01',
      endDate: '2026-11-30',
    );
    await service.saveDrafts([
      EntryDraft(
        id: 'cur-expense',
        type: EntryType.expense,
        amount: 25000,
        occurredOn: '2026-12-21',
        groupId: foods.id,
        note: 'lunch',
      ),
      EntryDraft(
        id: 'prev-expense',
        type: EntryType.expense,
        amount: 100000,
        occurredOn: '2026-11-15',
        groupId: trip.id,
        note: 'last month',
      ),
      const EntryDraft(
        id: 'cur-income',
        type: EntryType.income,
        amount: 500000,
        occurredOn: '2026-12-01',
        note: 'allowance',
      ),
    ]);

    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Rp25.000'), findsWidgets);
    expect(find.text('Rp500.000'), findsWidgets);

    await tester.tap(find.byKey(const Key('summary_filter_button')));
    await tester.pumpAndSettle();
    expect(find.text('Filter'), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter_date_lastMonth')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_apply')));
    await tester.pumpAndSettle();
    expect(find.text('Rp100.000'), findsWidgets);
    expect(find.text('Rp0'), findsWidgets);
    expect(find.text('-Rp100.000'), findsWidgets);
    expect(
      await h.db.getSetting(LedgerService.summaryFilterKey),
      contains('lastMonth'),
    );
  });

  appTest('summary gross flow excludes only unpaid linked portion',
      (tester, h) async {
    final food =
        (await h.service.allGroups()).firstWhere((g) => g.name == 'Food');
    await h.service.saveDrafts([
      const EntryDraft(
        id: 'income-1',
        type: EntryType.income,
        amount: 500000,
        occurredOn: '2026-12-01',
        note: 'allowance',
      ),
      EntryDraft(
        id: 'normal-1',
        type: EntryType.expense,
        amount: 100000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'groceries',
      ),
      EntryDraft(
        id: 'linked-1',
        type: EntryType.expense,
        amount: 50000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'lunch for budi',
        personName: 'Budi',
        debtDirection: DebtKeys.owedToMe,
      ),
    ]);
    await h.service.saveDrafts([
      const EntryDraft(
        id: 'partial-pay',
        type: EntryType.debtCollect,
        amount: 20000,
        occurredOn: '2026-12-21',
        personName: 'Budi',
      ),
    ]);

    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    expect(find.text('Gross flow'), findsOneWidget);
    expect(find.text('Net flow'), findsOneWidget);
    expect(find.text('+Rp380.000'), findsOneWidget);
    expect(find.text('+Rp350.000'), findsOneWidget);

    await h.service.saveDrafts([
      const EntryDraft(
        id: 'rest-pay',
        type: EntryType.debtCollect,
        amount: 30000,
        occurredOn: '2026-12-21',
        personName: 'Budi',
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('+Rp380.000'), findsNothing);
    expect(find.text('+Rp350.000'), findsNWidgets(2));
  });

  appTest('deleted entry shows Deleted status on its chat receipt',
      (tester, h) async {
    await tester.enterText(
      find.byKey(const Key('chat_input')),
      '25rb food lunch',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat_send')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('draft_save_all')));
    expect(find.text('Deleted'), findsNothing);

    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lunch').last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('entry_delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Deleted'), findsOneWidget);
    expect(find.text('-Rp25.000'), findsWidgets);
  });

  appTest(
    'language can switch from English to Indonesian',
    (tester, _) async {
      await tester.tap(find.byTooltip('Settings').first);
      await tester.pumpAndSettle();
      expect(find.text('Language'), findsOneWidget);

      await tester.tap(find.text('Bahasa Indonesia'));
      await tester.pumpAndSettle();
      expect(find.text('Pengaturan'), findsOneWidget);
      expect(find.text('Bahasa'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Grup'), findsOneWidget);
      expect(find.text('Ringkasan'), findsOneWidget);
    },
  );

  appTest('form marks expense as debt and detail status updates live',
      (tester, h) async {
    await tester.tap(find.byKey(const Key('chat_form_button')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('entry_amount')), '40000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('entry_group_picker')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Food').last);
    await tapVisible(tester, find.text('Owed to me'));
    await tester.ensureVisible(find.byKey(const Key('entry_person')));
    await tester.enterText(find.byKey(const Key('entry_person')), 'Budi');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('entry_save')));

    final ledger = await h.db.select(h.db.ledgerEntries).get();
    final debtEntries = await h.db.select(h.db.debtLedgerEntries).get();
    expect(ledger.length, 1);
    expect(debtEntries.length, 1);
    expect(debtEntries.single.expenseId, ledger.single.id);
    expect(debtEntries.single.kind, 'lend');
    expect(debtEntries.single.amount, 40000);

    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Budi owes me'), findsOneWidget);
    expect(find.text('Unpaid'), findsOneWidget);

    await h.service.saveDrafts([
      EntryDraft(
        id: 'collect-budi',
        type: EntryType.debtCollect,
        amount: 40000,
        occurredOn: '2026-12-21',
        personName: 'Budi',
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Unpaid'), findsNothing);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Budi owes me'), findsOneWidget);
  });

  appTest('debts page shows active only and history shows settled',
      (tester, h) async {
    await h.service.saveDrafts([
      EntryDraft(
        id: 'budi-borrow',
        type: EntryType.debtBorrow,
        amount: 50000,
        occurredOn: '2026-12-21',
        personName: 'Budi',
      ),
      EntryDraft(
        id: 'cici-lend',
        type: EntryType.debtLend,
        amount: 30000,
        occurredOn: '2026-12-21',
        personName: 'Cici',
      ),
      EntryDraft(
        id: 'dedi-lend',
        type: EntryType.debtLend,
        amount: 20000,
        occurredOn: '2026-12-21',
        personName: 'Dedi',
      ),
    ]);
    await h.service.saveDrafts([
      EntryDraft(
        id: 'dedi-collect',
        type: EntryType.debtCollect,
        amount: 20000,
        occurredOn: '2026-12-21',
        personName: 'Dedi',
      ),
    ]);

    await tester.tap(find.text('Debts'));
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Cici'), findsOneWidget);
    expect(find.text('Dedi'), findsNothing);

    // Main filter panel no longer has a status section.
    await tester.tap(find.byKey(const Key('debts_filter_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('filter_debts_status_all')), findsNothing);
    expect(find.byKey(const Key('filter_debts_status_active')), findsNothing);
    expect(find.byKey(const Key('filter_debts_status_paid')), findsNothing);
    expect(find.text('Status'), findsNothing);

    await tester.tap(find.byKey(const Key('filter_debts_direction_owe')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_apply')));
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Cici'), findsNothing);
    expect(find.text('Dedi'), findsNothing);

    await tester.tap(find.byKey(const Key('debts_filter_button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('filter_debts_direction_receivable')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_apply')));
    await tester.pumpAndSettle();
    expect(find.text('Cici'), findsOneWidget);
    expect(find.text('Budi'), findsNothing);
    expect(find.text('Dedi'), findsNothing);

    await tester.tap(find.byKey(const Key('debts_filter_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_debts_direction_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_apply')));
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Cici'), findsOneWidget);
    expect(find.text('Dedi'), findsNothing);

    // History shows every account, including settled Dedi.
    await tester.tap(find.byKey(const Key('debts_history_button')));
    await tester.pumpAndSettle();
    expect(find.text('Debt history'), findsOneWidget);
    expect(find.text('Budi'), findsWidgets);
    expect(find.text('Cici'), findsWidgets);
    expect(find.text('Dedi'), findsWidgets);
    expect(find.text('Paid'), findsWidgets);

    await tapVisible(
      tester,
      find.byKey(const Key('history_filter_status_paid')),
    );
    expect(find.text('Dedi'), findsWidgets);
    expect(find.text('Budi'), findsNothing);
    expect(find.text('Cici'), findsNothing);
    expect(find.text('Paid'), findsWidgets);

    // Paid + direction owe has no matching accounts or transactions.
    await tapVisible(
      tester,
      find.byKey(const Key('history_filter_direction_owe')),
    );
    expect(find.text('Dedi'), findsNothing);
    expect(find.text('No debts match this filter.'), findsOneWidget);
    expect(find.text('No transactions for this filter.'), findsOneWidget);

    await tapVisible(
      tester,
      find.byKey(const Key('history_filter_status_all')),
    );
    await tapVisible(
      tester,
      find.byKey(const Key('history_filter_direction_all')),
    );
    expect(find.text('Dedi'), findsWidgets);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Cici'), findsOneWidget);
    expect(find.text('Dedi'), findsNothing);

    // Active debts exist but the direction filter excludes all of them.
    await h.service.saveDrafts([
      EntryDraft(
        id: 'cici-collect',
        type: EntryType.debtCollect,
        amount: 30000,
        occurredOn: '2026-12-21',
        personName: 'Cici',
      ),
    ]);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('debts_filter_button')));
    await tapVisible(
      tester,
      find.byKey(const Key('filter_debts_direction_receivable')),
    );
    await tapVisible(tester, find.byKey(const Key('filter_apply')));
    expect(find.text('No debts match this filter.'), findsOneWidget);
    expect(find.text('Budi'), findsNothing);
    expect(find.text('Cici'), findsNothing);
    expect(find.text('Dedi'), findsNothing);
  });

  Future<void> insertChatMessage(
    WidgetTester tester,
    Harness h, {
    required String id,
    required String body,
    required DateTime createdAt,
    required int orderKey,
  }) async {
    await h.db.into(h.db.chatMessages).insert(
          ChatMessagesCompanion.insert(
            id: id,
            role: 'user',
            kind: 'text',
            body: Value(body),
            payload: const Value(null),
            orderKey: Value(orderKey),
            createdAt: createdAt,
          ),
        );
    await tester.pumpAndSettle();
  }

  appTest('chat shows date separators and attachment sheet', (tester, h) async {
    await insertChatMessage(
      tester,
      h,
      id: 'm1',
      body: 'older line',
      createdAt: DateTime(2026, 12, 19, 9),
      orderKey: 1,
    );
    await insertChatMessage(
      tester,
      h,
      id: 'm2',
      body: 'yesterday line',
      createdAt: DateTime(2026, 12, 20, 9),
      orderKey: 2,
    );
    await insertChatMessage(
      tester,
      h,
      id: 'm3',
      body: 'today line',
      createdAt: DateTime(2026, 12, 21, 8),
      orderKey: 3,
    );
    expect(find.text('19 December 2026'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('older line'), findsOneWidget);
    expect(find.text('yesterday line'), findsOneWidget);
    expect(find.text('today line'), findsOneWidget);

    await tester.tap(find.byKey(const Key('chat_attach_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('attach_photo_option')), findsOneWidget);
    expect(find.byKey(const Key('attach_file_option')), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('attach_photo_option')), findsNothing);
  });

  appTest(
    'chat date separator uses Indonesian month names',
    (tester, h) async {
      await insertChatMessage(
        tester,
        h,
        id: 'id1',
        body: 'halo',
        createdAt: DateTime(2026, 12, 19, 9),
        orderKey: 1,
      );
      expect(find.text('19 Desember 2026'), findsOneWidget);
    },
    language: 'id',
  );

  appTest('chat renders a limited window and loads earlier messages',
      (tester, h) async {
    final base = DateTime(2026, 12, 21, 9);
    for (var i = 1; i <= 55; i++) {
      await h.db.into(h.db.chatMessages).insert(
            ChatMessagesCompanion.insert(
              id: 'm$i',
              role: 'user',
              kind: 'text',
              body: Value('message $i'),
              payload: const Value(null),
              orderKey: Value(i),
              createdAt: base.add(Duration(milliseconds: i)),
            ),
          );
    }
    await tester.pumpAndSettle();
    expect(find.text('message 55'), findsOneWidget);
    expect(find.text('message 1'), findsNothing);

    final list = find.byType(ListView).first;
    await tester.dragUntilVisible(
      find.byKey(const Key('chat_load_earlier')),
      list,
      const Offset(0, 600),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat_load_earlier')));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('message 1'),
      list,
      const Offset(0, 600),
    );
    expect(find.text('message 1'), findsOneWidget);
  });

  appTest('entry attachments preview in group detail and edit form',
      (tester, h) async {
    final food =
        (await h.service.allGroups()).firstWhere((g) => g.name == 'Food');
    final png = img.encodePng(img.Image(width: 4, height: 4));
    final file = h.attachments.fileFor('attachments/pic.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(png);
    const attachment = AttachmentInfo(
      id: 'att-widget',
      fileName: 'pic.png',
      relativePath: 'attachments/pic.png',
      mimeType: 'image/png',
      sizeBytes: 80,
      width: 4,
      height: 4,
    );
    await h.service.saveDrafts([
      EntryDraft(
        id: 'with-attachment',
        type: EntryType.expense,
        amount: 30000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'with photo',
        attachments: const [attachment],
      ),
    ]);
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    final fileImages = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          (widget.image is FileImage || widget.image is ResizeImage),
    );
    expect(find.text('with photo'), findsOneWidget);
    expect(fileImages, findsOneWidget);

    await tester.tap(find.text('with photo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('entry_add_photo')), findsOneWidget);
    expect(fileImages, findsWidgets);
  });

  appTest('debts date filter uses as-of-end balances and sorting',
      (tester, h) async {
    await h.service.saveDrafts([
      EntryDraft(
        id: 'budi-nov',
        type: EntryType.debtBorrow,
        amount: 50000,
        occurredOn: '2026-11-10',
        personName: 'Budi',
      ),
      EntryDraft(
        id: 'cici-dec',
        type: EntryType.debtLend,
        amount: 40000,
        occurredOn: '2026-12-05',
        personName: 'Cici',
      ),
      EntryDraft(
        id: 'dedi-dec',
        type: EntryType.debtLend,
        amount: 70000,
        occurredOn: '2026-12-10',
        personName: 'Dedi',
      ),
      EntryDraft(
        id: 'eka-dec',
        type: EntryType.debtLend,
        amount: 30000,
        occurredOn: '2026-12-11',
        personName: 'Eka',
      ),
    ]);
    await h.service.saveDrafts([
      EntryDraft(
        id: 'cici-pay',
        type: EntryType.debtCollect,
        amount: 40000,
        occurredOn: '2026-12-20',
        personName: 'Cici',
      ),
    ]);

    await tester.tap(find.text('Debts'));
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Dedi'), findsOneWidget);
    expect(find.text('Eka'), findsOneWidget);
    expect(find.text('Cici'), findsNothing);

    // Last month: Budi's carried-over balance is still active as of 30 Nov.
    await tester.tap(find.byKey(const Key('debts_filter_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_date_lastMonth')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_apply')));
    await tester.pumpAndSettle();
    expect(find.text('1–30 Nov 2026'), findsOneWidget);
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Cici'), findsNothing);
    expect(find.text('Dedi'), findsNothing);
    expect(find.text('Eka'), findsNothing);
    expect(
      await h.db.getSetting(LedgerService.debtsFilterKey),
      contains('lastMonth'),
    );

    // This month + active receivables: settled Cici is absent on main,
    // sorted largest then smallest.
    await tester.tap(find.byKey(const Key('debts_filter_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_date_thisMonth')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('filter_debts_direction_receivable')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_apply')));
    await tester.pumpAndSettle();
    expect(find.text('Dedi'), findsOneWidget);
    expect(find.text('Eka'), findsOneWidget);
    expect(find.text('Cici'), findsNothing);
    expect(find.text('Budi'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Dedi')).dy <
          tester.getTopLeft(find.text('Eka')).dy,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('debts_filter_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_debts_sort_smallest')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_apply')));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Eka')).dy <
          tester.getTopLeft(find.text('Dedi')).dy,
      isTrue,
    );

    // Reset restores the defaults: all time, active, largest balance.
    await tester.tap(find.byKey(const Key('debts_filter_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter_apply')));
    await tester.pumpAndSettle();
    expect(find.text('All time'), findsOneWidget);
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Dedi'), findsOneWidget);
    expect(find.text('Eka'), findsOneWidget);
    expect(find.text('Cici'), findsNothing);
    expect(
      await h.db.getSetting(LedgerService.debtsFilterKey),
      contains('allTime'),
    );

    // History is all-time and still shows settled Cici.
    await tester.tap(find.byKey(const Key('debts_history_button')));
    await tester.pumpAndSettle();
    expect(find.text('Cici'), findsWidgets);
    expect(find.text('Paid'), findsWidgets);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Cici'), findsNothing);
  });

  appTest('widget quick add shows Widget badges in chat and logs',
      (tester, h) async {
    final food =
        (await h.service.allGroups()).firstWhere((g) => g.name == 'Food');
    await h.service.saveWidgetQuickAdd(
      type: EntryType.expense,
      amount: 16000,
      groupId: food.id,
    );
    await tester.pumpAndSettle();

    // Chat receipt card has the Widget badge.
    expect(find.text('Widget'), findsOneWidget);
    expect(find.text('-Rp16.000'), findsWidgets);

    // Group detail entry row shows the Widget badge.
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Widget'), findsOneWidget);
    expect(find.text('-Rp16.000'), findsWidgets);

    // Summary entry row shows the Widget badge.
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    expect(find.text('Widget'), findsOneWidget);
    expect(find.text('-Rp16.000'), findsWidgets);
  });

  testWidgets('splash shows logo and app name before the main shell',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SplashGate(child: Scaffold(body: Text('Home ready'))),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Broke Buddy'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Home ready'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Broke Buddy'), findsNothing);
    expect(find.text('Home ready'), findsOneWidget);
  });
}
