import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/data/notification_gateway.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/state/providers.dart';
import 'package:broke_buddy/ui/chat_aliases_screen.dart';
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
  final tempDir = Directory.systemTemp.createTempSync('broke_buddy_aliases_test_');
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

Future<Person> seedAliases(Harness h) async {
  await h.service.saveDrafts([
    const EntryDraft(
      id: 'seed-budi-debt',
      type: EntryType.debtBorrow,
      amount: 100000,
      occurredOn: '2026-12-18',
      personName: 'Budi Santoso',
      source: 'form',
    ),
  ]);
  final person = (await h.service.findPersonByName('Budi Santoso'))!;
  await h.service.setPersonAliases(person.id, ['budi', 'bud']);
  final food =
      (await h.service.allGroups()).firstWhere((g) => g.name == 'Food');
  await h.service.setGroupAliases(food.id, ['makanan']);
  return person;
}

Future<void> openChatAliases(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.settings_outlined).first);
  await tester.pumpAndSettle();
  final tile = find.byKey(const Key('settings_chat_aliases_button'));
  await tester.dragUntilVisible(
    tile,
    find.byType(ListView).last,
    const Offset(0, -220),
  );
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
  expect(find.byType(ChatAliasesScreen), findsOneWidget);
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('chat aliases screen edits a person alias', (tester) async {
    late Person budi;
    final h = await pumpApp(
      tester,
      seed: (h) async {
        budi = await seedAliases(h);
      },
    );
    try {
      await openChatAliases(tester);
      expect(find.text('Chat aliases'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('bud'), findsOneWidget);
      expect(find.text('budi'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('makanan'), findsOneWidget);

      await tapVisible(
        tester,
        find.byKey(Key('alias_edit_person_${budi.id}')),
      );
      final field = tester.widget<TextField>(
        find.byKey(const Key('alias_editor_field')),
      );
      expect(field.controller?.text, 'budi, bud');

      await tester.enterText(
        find.byKey(const Key('alias_editor_field')),
        'budi, bud, bs',
      );
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('alias_editor_save')));
      expect(find.byKey(const Key('alias_editor_field')), findsNothing);

      final rows = await h.db.select(h.db.personAliases).get();
      expect(
        rows.where((r) => r.personId == budi.id).map((r) => r.alias),
        containsAll(['budi', 'bud', 'bs']),
      );
      expect(find.text('bs'), findsOneWidget);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('chat aliases screen edits a group alias and shows conflicts', (
    tester,
  ) async {
    late ExpenseGroup food;
    final h = await pumpApp(
      tester,
      seed: (h) async {
        await seedAliases(h);
        food = (await h.service.allGroups()).firstWhere(
          (g) => g.name == 'Food',
        );
      },
    );
    try {
      await openChatAliases(tester);
      await tapVisible(
        tester,
        find.byKey(Key('alias_edit_group_${food.id}')),
      );
      final field = tester.widget<TextField>(
        find.byKey(const Key('alias_editor_field')),
      );
      expect(field.controller?.text, 'makanan');

      await tester.enterText(
        find.byKey(const Key('alias_editor_field')),
        'transport',
      );
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('alias_editor_save')));
      expect(find.byKey(const Key('alias_editor_field')), findsOneWidget);
      expect(find.textContaining('"transport"'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('alias_editor_field')),
        'makanan, makan',
      );
      await tester.pump();
      await tapVisible(tester, find.byKey(const Key('alias_editor_save')));
      expect(find.byKey(const Key('alias_editor_field')), findsNothing);

      final rows = await h.db.select(h.db.groupAliases).get();
      final aliases = rows
          .where((r) => r.groupId == food.id)
          .map((r) => r.alias)
          .toSet();
      expect(aliases, containsAll(['makanan', 'makan', 'food']));
      expect(find.text('makan'), findsOneWidget);
      expect(find.text('makanan'), findsOneWidget);
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('debt detail opens alias editor and stays stable after saving', (
    tester,
  ) async {
    late Person budi;
    final h = await pumpApp(
      tester,
      seed: (h) async {
        budi = await seedAliases(h);
      },
    );
    try {
      await tester.tap(find.text('Debts'));
      await tester.pumpAndSettle();
      expect(find.text('Budi Santoso'), findsOneWidget);
      await tester.tap(find.text('Budi Santoso'));
      await tester.pumpAndSettle();
      expect(find.text('Debt with Budi Santoso'), findsOneWidget);
      expect(find.text('bud'), findsOneWidget);
      expect(find.text('budi'), findsOneWidget);
      expect(find.byKey(const Key('debt_quick_settle_button')), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('debt_edit_alias_button')));
      final field = tester.widget<TextField>(
        find.byKey(const Key('alias_editor_field')),
      );
      expect(field.controller?.text, 'budi, bud');

      await tapVisible(tester, find.byKey(const Key('alias_editor_save')));
      expect(find.byKey(const Key('alias_editor_field')), findsNothing);
      expect(find.byKey(const Key('debt_edit_alias_button')), findsOneWidget);
      expect(find.text('Debt with Budi Santoso'), findsOneWidget);
      expect(find.byKey(const Key('debt_quick_settle_button')), findsOneWidget);
      expect(find.text('bud'), findsOneWidget);
      expect(find.text('budi'), findsOneWidget);

      final rows = await h.db.select(h.db.personAliases).get();
      expect(
        rows.where((r) => r.personId == budi.id).map((r) => r.alias),
        containsAll(['budi', 'bud']),
      );
    } finally {
      await finishApp(tester, h);
    }
  });

  testWidgets('format sheet shows people and their aliases', (tester) async {
    final h = await pumpApp(tester, seed: seedAliases);
    try {
      await tester.tap(find.byKey(const Key('chat_format_button')));
      await tester.pumpAndSettle();
      expect(find.text('How to type in Chat'), findsOneWidget);

      final title = find.text('People names for debts');
      expect(title, findsOneWidget);
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('bud'), findsOneWidget);
      expect(find.text('budi'), findsOneWidget);
    } finally {
      await finishApp(tester, h);
    }
  });
}
