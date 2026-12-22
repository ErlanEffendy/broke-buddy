import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/state/providers.dart';
import 'package:broke_buddy/ui/splash_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class Harness {
  final AppDatabase db;
  final LedgerService service;
  const Harness(this.db, this.service);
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
  final service = LedgerService(
    db,
    clock: () => DateTime(2026, 12, 21, 10),
  );
  await service.ensureSeeded(languageCode: language);
  await service.setLanguageCode(language);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        ledgerServiceProvider.overrideWithValue(service),
      ],
      child: const BrokeBuddyApp(),
    ),
  );
  await tester.pumpAndSettle();
  return Harness(db, service);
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
    expect(find.text('1 Dec 2026'), findsOneWidget);
    expect(find.text('1–31 Dec 2026'), findsWidgets);
    expect(find.text('1–31 Jan 2027'), findsOneWidget);
    expect(find.text('1–28 Feb 2027'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('group_name')), 'Payday');
    await tester.enterText(find.byKey(const Key('group_budget')), '500000');
    await tester.pump();
    await tapVisible(tester, find.byKey(const Key('group_submit')));

    final groups = await h.db.select(h.db.expenseGroups).get();
    final payday = groups.firstWhere((g) => g.name == 'Payday');
    expect(payday.scheduleType, 'monthly');
    expect(payday.cycleStartDate, '2026-12-01');
    final periods = (await h.db.select(h.db.groupPeriods).get())
        .where((p) => p.groupId == payday.id)
        .toList();
    expect(periods.length, 1);
    expect(periods.single.startDate, '2026-12-01');
    expect(periods.single.endDate, '2026-12-31');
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
    final food =
        (await h.service.allGroups()).firstWhere((g) => g.name == 'Food');
    await h.service.saveDrafts([
      EntryDraft(
        id: 'd1',
        type: EntryType.expense,
        amount: 25000,
        occurredOn: '2026-12-21',
        groupId: food.id,
        note: 'lunch',
      ),
    ]);

    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food'));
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
        .firstWhere((g) => g.id == food.id);
    expect(updated.cycleStartDate, '2026-12-25');
    final periods = (await h.db.select(h.db.groupPeriods).get())
        .where((p) => p.groupId == food.id)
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

    await tester.tap(find.text('Last month'));
    await tester.pumpAndSettle();
    expect(find.text('Rp100.000'), findsWidgets);
    expect(find.text('Rp0'), findsWidgets);
    expect(find.text('-Rp100.000'), findsWidgets);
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

  appTest('debts page filters by direction and status', (tester, h) async {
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

    await tester.tap(find.byKey(const Key('debts_filter_status_paid')));
    await tester.pumpAndSettle();
    expect(find.text('Dedi'), findsOneWidget);
    expect(find.text('Budi'), findsNothing);
    expect(find.text('Cici'), findsNothing);
    expect(find.text('Paid'), findsWidgets);

    await tester.tap(find.byKey(const Key('debts_filter_direction_owe')));
    await tester.pumpAndSettle();
    expect(find.text('No debts match this filter.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('debts_filter_status_active')));
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Cici'), findsNothing);
    expect(find.text('Dedi'), findsNothing);

    await tester.tap(
      find.byKey(const Key('debts_filter_direction_receivable')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cici'), findsOneWidget);
    expect(find.text('Budi'), findsNothing);
    expect(find.text('Dedi'), findsNothing);

    await tester.tap(find.byKey(const Key('debts_filter_status_all')));
    await tester.pumpAndSettle();
    expect(find.text('Cici'), findsOneWidget);
    expect(find.text('Dedi'), findsOneWidget);
    expect(find.text('Budi'), findsNothing);

    await tester.tap(find.byKey(const Key('debts_filter_direction_all')));
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Cici'), findsOneWidget);
    expect(find.text('Dedi'), findsOneWidget);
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
