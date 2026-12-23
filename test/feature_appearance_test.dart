import 'dart:io';

import 'package:broke_buddy/app.dart';
import 'package:broke_buddy/data/attachment_store.dart';
import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/ledger_service.dart';
import 'package:broke_buddy/domain/appearance.dart';
import 'package:broke_buddy/state/providers.dart';
import 'package:broke_buddy/ui/chat_aliases_screen.dart';
import 'package:broke_buddy/ui/hum.dart';
import 'package:broke_buddy/ui/hum_palette.dart';
import 'package:broke_buddy/ui/settings_screen.dart';
import 'package:broke_buddy/ui/ui_scale.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class TestHarness {
  final AppDatabase db;
  final LedgerService service;
  final AttachmentStore attachments;

  const TestHarness(this.db, this.service, this.attachments);
}

Future<void> mountBrokeBuddy(WidgetTester tester, TestHarness h) async {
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

Future<TestHarness> pumpTestApp(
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
  final tempDir = Directory.systemTemp.createTempSync(
    'broke_buddy_appearance_test_',
  );
  final attachments = AttachmentStore(tempDir);
  final service = LedgerService(
    db,
    clock: () => DateTime(2026, 12, 21, 10),
    attachments: attachments,
  );
  await service.ensureSeeded(languageCode: language);
  await service.setLanguageCode(language);

  final h = TestHarness(db, service, attachments);
  await mountBrokeBuddy(tester, h);
  return h;
}

Future<void> finishTestApp(WidgetTester tester, TestHarness h) async {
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

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.settings_outlined).first);
  await tester.pumpAndSettle();
  expect(find.byType(SettingsScreen), findsOneWidget);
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

Future<void> settleDb(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

HumPalette? activePalette(WidgetTester tester, Finder finder) {
  final context = tester.element(finder);
  return Theme.of(context).extension<HumPalette>();
}

Color? backdropPaper(WidgetTester tester) {
  final box = tester.widget<ColoredBox>(
    find
        .descendant(
          of: find.byType(HumBackdrop),
          matching: find.byType(ColoredBox),
        )
        .first,
  );
  return box.color;
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('palette switch persists, applies live, and survives restart', (
    tester,
  ) async {
    final h = await pumpTestApp(tester);
    try {
      await openSettings(tester);
      await scrollSettingsTo(
        tester,
        find.byKey(const Key('palette_harbor_sky')),
      );
      expect(
        activePalette(tester, find.byType(SettingsScreen))?.paper,
        HumPalettes.pear.paper,
      );

      await tester.tap(find.byKey(const Key('palette_harbor_sky')));
      await tester.pumpAndSettle();
      await settleDb(tester);

      expect(await h.db.getSetting(appearanceThemePaletteKey), 'harbor_sky');
      final active = activePalette(tester, find.byType(SettingsScreen));
      expect(active?.paper, HumPalettes.sky.paper);
      expect(active?.pear, HumPalettes.sky.pear);
      expect(active?.blue, HumPalettes.sky.blue);
      expect(backdropPaper(tester), HumPalettes.sky.paper);

      // Simulate an app restart against the same database.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
      await mountBrokeBuddy(tester, h);
      await settleDb(tester);

      expect(
        activePalette(tester, find.byType(Scaffold).first)?.paper,
        HumPalettes.sky.paper,
      );
      expect(backdropPaper(tester), HumPalettes.sky.paper);
    } finally {
      await finishTestApp(tester, h);
    }
  });

  testWidgets('scale preset persists, scales layout, and auto follows screen', (
    tester,
  ) async {
    final h = await pumpTestApp(tester);
    try {
      await openSettings(tester);
      await scrollSettingsTo(
        tester,
        find.byKey(const Key('ui_scale_preset_110')),
      );
      expect(find.byKey(UiScaleView.viewKey), findsNothing);
      expect(find.text('Follows screen · 100%'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('ui_scale_preset_110')));
      await settleDb(tester);
      expect(await h.db.getSetting(appearanceUiScaleModeKey), 'manual');
      expect(await h.db.getSetting(appearanceUiScaleKey), '1.1');
      expect(find.byKey(UiScaleView.viewKey), findsOneWidget);
      expect(find.byType(FittedBox), findsWidgets);
      expect(find.text('Manual · 110%'), findsOneWidget);
      final scaledMedia = MediaQuery.of(
        tester.element(find.byType(SettingsScreen)),
      );
      expect(scaledMedia.size.width, closeTo(390 / 1.1, 0.01));
      expect(scaledMedia.size.height, closeTo(844 / 1.1, 0.01));

      await tapVisible(tester, find.byKey(const Key('ui_scale_auto_button')));
      await settleDb(tester);
      expect(await h.db.getSetting(appearanceUiScaleModeKey), 'auto');
      expect(find.byKey(UiScaleView.viewKey), findsNothing);
      expect(find.text('Follows screen · 100%'), findsOneWidget);

      // Dragging the slider previews locally and persists once on release.
      final slider = find.byKey(const Key('ui_scale_slider'));
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      await tester.drag(slider, const Offset(240, 0));
      await tester.pumpAndSettle();
      await settleDb(tester);
      expect(await h.db.getSetting(appearanceUiScaleModeKey), 'manual');
      expect(await h.db.getSetting(appearanceUiScaleKey), '1.2');
      expect(find.byKey(UiScaleView.viewKey), findsOneWidget);
      expect(find.text('Manual · 120%'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('ui_scale_auto_button')));
      await settleDb(tester);
      expect(await h.db.getSetting(appearanceUiScaleModeKey), 'auto');
      expect(find.byKey(UiScaleView.viewKey), findsNothing);

      tester.view.physicalSize = const Size(430, 932);
      await tester.pumpAndSettle();
      expect(find.byKey(UiScaleView.viewKey), findsOneWidget);
      expect(find.text('Follows screen · 105%'), findsOneWidget);
    } finally {
      await finishTestApp(tester, h);
    }
  });

  testWidgets('chat aliases tile opens ChatAliasesScreen', (tester) async {
    final h = await pumpTestApp(tester);
    try {
      await openSettings(tester);
      final tile = find.byKey(const Key('settings_chat_aliases_button'));
      await scrollSettingsTo(tester, tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byType(ChatAliasesScreen), findsOneWidget);
    } finally {
      await finishTestApp(tester, h);
    }
  });

  testWidgets('appearance copy is localized in Indonesian', (tester) async {
    final h = await pumpTestApp(tester, language: 'id');
    try {
      await openSettings(tester);
      expect(find.text('Tampilan'), findsOneWidget);
      expect(find.text('Palet warna'), findsOneWidget);
      expect(find.text('Harbor Sky'), findsOneWidget);
      expect(
        find.text('Kertas sejuk dan tenang dengan aksen biru pelabuhan.'),
        findsOneWidget,
      );
      await scrollSettingsTo(tester, find.byKey(const Key('ui_scale_slider')));
      expect(find.text('Ukuran tampilan'), findsOneWidget);
      expect(find.text('Mengikuti layar · 100%'), findsOneWidget);
      expect(find.text('Otomatis'), findsOneWidget);
      expect(find.text('Kecil'), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);
      expect(find.text('Besar'), findsOneWidget);
      expect(find.text('Ekstra besar'), findsOneWidget);
    } finally {
      await finishTestApp(tester, h);
    }
  });
}
