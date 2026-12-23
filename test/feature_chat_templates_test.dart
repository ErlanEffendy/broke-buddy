import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/template_service.dart';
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
  final TemplateService templates;
  final AttachmentStore attachments;

  const Harness(this.db, this.service, this.templates, this.attachments);
}

Future<Harness> pumpApp(
  WidgetTester tester, {
  String language = 'en',
  Future<void> Function(Harness harness)? setup,
}) async {
  await initializeDateFormatting('en_US');
  await initializeDateFormatting('id_ID');
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final db = AppDatabase(NativeDatabase.memory());
  final tempDir =
      Directory.systemTemp.createTempSync('broke_buddy_templates_test_');
  final attachments = AttachmentStore(tempDir);
  final service = LedgerService(
    db,
    clock: () => DateTime(2026, 12, 21, 10),
    attachments: attachments,
  );
  final templates = TemplateService(db, service);
  await service.ensureSeeded(languageCode: language);
  await service.setLanguageCode(language);
  final harness = Harness(db, service, templates, attachments);
  if (setup != null) await setup(harness);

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

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('form accepts amount expressions and saves without a template',
      (tester) async {
    final h = await pumpApp(tester);
    try {
      await tester.tap(find.byKey(const Key('chat_form_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('entry_amount')),
        '90rb / 0',
      );
      await tester.pump();
      expect(find.text('Cannot divide by zero.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('entry_amount')),
        '25rb + 10rb',
      );
      await tester.pump();
      expect(find.text('Cannot divide by zero.'), findsNothing);
      expect(find.text('= Rp35.000'), findsOneWidget);

      await tester.tap(find.byKey(const Key('entry_group_picker')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Food').last);
      await tapVisible(tester, find.byKey(const Key('entry_save')));

      final entries = await h.db.select(h.db.ledgerEntries).get();
      expect(entries.length, 1);
      expect(entries.single.amount, 35000);
      expect(entries.single.kind, 'expense');
      expect(entries.single.source, 'form');
      expect(await h.db.select(h.db.entryTemplates).get(), isEmpty);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('template chip saves one tap, adds receipt, and supports undo',
      (tester) async {
    late EntryTemplate seeded;
    late String foodId;
    final h = await pumpApp(
      tester,
      setup: (harness) async {
        final food = (await harness.service.allGroups())
            .firstWhere((group) => group.name == 'Food');
        foodId = food.id;
        seeded = await harness.templates.createTemplate(
          label: 'Lunch',
          type: EntryType.expense,
          amount: 25000,
          groupId: food.id,
          note: 'nasi padang',
        );
      },
    );
    try {
      final chip = find.byKey(Key('template_chip_${seeded.id}'));
      expect(chip, findsOneWidget);
      expect(find.byKey(const Key('template_manage_button')), findsOneWidget);

      await tapVisible(tester, chip);

      var entries = await h.db.select(h.db.ledgerEntries).get();
      expect(entries.length, 1);
      expect(entries.single.amount, 25000);
      expect(entries.single.groupId, foodId);
      expect(entries.single.note, 'nasi padang');
      expect(entries.single.source, 'template');
      expect(entries.single.deletedAt, isNull);

      final chats = await h.db.select(h.db.chatMessages).get();
      final receipts = chats.where((m) => m.kind == chatKindReceipt).toList();
      expect(receipts.length, 1);
      final payload = ChatReceiptPayload.decode(receipts.single.payload);
      expect(payload.items.single.entryId, entries.single.id);
      expect(payload.items.single.amount, 25000);
      expect(payload.items.single.source, 'template');

      expect(find.text('Saved from template'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      entries = await h.db.select(h.db.ledgerEntries).get();
      expect(entries.single.deletedAt, isNotNull);
      expect(find.text('Deleted'), findsOneWidget);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('template manager opens from chat, pins, and edits a template',
      (tester) async {
    late EntryTemplate seeded;
    final h = await pumpApp(
      tester,
      setup: (harness) async {
        final food = (await harness.service.allGroups())
            .firstWhere((group) => group.name == 'Food');
        seeded = await harness.templates.createTemplate(
          label: 'Lunch',
          type: EntryType.expense,
          amount: 25000,
          groupId: food.id,
        );
      },
    );
    try {
      await tapVisible(
        tester,
        find.byKey(const Key('template_manage_button')),
      );
      expect(find.text('Saved templates'), findsOneWidget);
      expect(find.byKey(Key('template_pin_${seeded.id}')), findsOneWidget);
      expect(find.byKey(Key('template_edit_${seeded.id}')), findsOneWidget);

      await tapVisible(tester, find.byKey(Key('template_pin_${seeded.id}')));
      var stored = (await h.templates.getTemplate(seeded.id))!;
      expect(stored.pinnedAt, isNotNull);

      await tapVisible(tester, find.byKey(Key('template_edit_${seeded.id}')));
      expect(find.text('Edit template'), findsOneWidget);
      expect(find.byKey(const Key('template_editor_label')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('template_editor_label')),
        'Dinner',
      );
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('template_editor_save')));

      stored = (await h.templates.getTemplate(seeded.id))!;
      expect(stored.label, 'Dinner');
      expect(stored.amount, 25000);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('form save-as-template creates a template and saves the entry',
      (tester) async {
    final h = await pumpApp(tester);
    try {
      await tester.tap(find.byKey(const Key('chat_form_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('entry_amount')),
        '25rb + 10rb',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('entry_group_picker')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Food').last);
      await tester.enterText(find.byKey(const Key('entry_note')), 'Lunch');
      await tester.pump();

      await tapVisible(
        tester,
        find.byKey(const Key('entry_save_template_toggle')),
      );
      final labelField = find.byKey(const Key('entry_template_label'));
      expect(labelField, findsOneWidget);
      final editable = tester.widget<EditableText>(
        find.descendant(of: labelField, matching: find.byType(EditableText)),
      );
      expect(editable.controller.text, 'Lunch');

      await tapVisible(tester, find.byKey(const Key('entry_save')));

      final entries = await h.db.select(h.db.ledgerEntries).get();
      expect(entries.length, 1);
      expect(entries.single.amount, 35000);
      expect(entries.single.note, 'Lunch');
      expect(entries.single.source, 'form');

      final templates = await h.db.select(h.db.entryTemplates).get();
      expect(templates.length, 1);
      final food = (await h.service.allGroups())
          .firstWhere((group) => group.name == 'Food');
      expect(templates.single.label, 'Lunch');
      expect(templates.single.kind, 'expense');
      expect(templates.single.amount, 35000);
      expect(templates.single.groupId, food.id);
      expect(templates.single.note, 'Lunch');
      expect(templates.single.pinnedAt, isNull);
    } finally {
      await finishApp(tester, h);
    }
  });
}
