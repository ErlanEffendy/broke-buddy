import 'dart:io';
import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/date_keys.dart';
import 'data/attachment_store.dart';
import 'data/database.dart';
import 'data/ledger_service.dart';
import 'data/notification_gateway.dart';
import 'data/recurring_service.dart';
import 'data/template_service.dart';
import 'domain/appearance.dart';
import 'domain/insights.dart';
import 'domain/models.dart';
import 'state/providers.dart';
import 'ui/hum_palette.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  await initializeDateFormatting('en_US');

  final db = AppDatabase(openAppDatabase());
  final supportDir = await getApplicationSupportDirectory();
  final attachmentStore = AttachmentStore(supportDir);
  final service = LedgerService(db, attachments: attachmentStore);
  final deviceCode =
      PlatformDispatcher.instance.locale.languageCode == 'id' ? 'id' : 'en';
  await service.ensureSeeded(languageCode: deviceCode);

  // Preload appearance before the first frame so saved palette and scale apply
  // immediately without flashing the defaults.
  final settingRows = await db.select(db.appSettings).get();
  final initialAppearance = AppearanceConfig.fromSettings({
    for (final row in settingRows) row.key: row.value,
  });
  final initialPalette = HumPalettes.byId(initialAppearance.paletteId);
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: initialPalette.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: initialPalette.paper,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  final NotificationGateway notificationGateway = Platform.isAndroid
      ? FlutterLocalNotificationGateway()
      : const NoopNotificationGateway();

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        attachmentStoreProvider.overrideWithValue(attachmentStore),
        notificationGatewayProvider.overrideWithValue(notificationGateway),
        initialAppearanceProvider.overrideWithValue(initialAppearance),
      ],
      child: const BrokeBuddyApp(),
    ),
  );
}

const MethodChannel _widgetBgChannel = MethodChannel('broke_buddy/widget_bg');

/// Headless entrypoint invoked by the Android home-screen widget to save a
/// quick expense/income or pinned template using the same LedgerService rules
/// as the app. Returns the new safe-to-spend amount for today so the widget
/// can refresh immediately.
@pragma('vm:entry-point')
Future<void> widgetQuickAddMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  _widgetBgChannel.setMethodCallHandler((call) async {
    if (call.method != 'saveQuickAdd') {
      throw MissingPluginException();
    }
    final args = Map<String, dynamic>.from(call.arguments as Map);
    final dir = args['dir'] as String? ?? '';
    final kind = args['kind'] as String? ?? 'expense';
    final groupId = args['groupId'] as String?;
    final amount = (args['amount'] as num?)?.toInt() ?? 0;
    final templateId = args['templateId'] as String? ?? '';
    if (dir.isEmpty || (templateId.isEmpty && amount <= 0)) {
      return <String, dynamic>{'ok': false, 'error': 'invalid'};
    }
    final db = AppDatabase(
      NativeDatabase(File(p.join(dir, 'broke_buddy.sqlite'))),
    );
    try {
      final service = LedgerService(db);
      try {
        await RecurringService(db, service).processDue();
      } catch (_) {
        // Best-effort catch-up; a widget save must still work.
      }
      final ReceiptItem receipt;
      if (templateId.isNotEmpty) {
        receipt = await TemplateService(db, service).saveFromTemplate(
          templateId,
          source: entrySourceWidget,
        );
      } else {
        receipt = await service.saveWidgetQuickAdd(
          type: kind == 'income' ? EntryType.income : EntryType.expense,
          amount: amount,
          groupId: groupId,
        );
      }
      final groups = await db.select(db.expenseGroups).get();
      final periods = await db.select(db.groupPeriods).get();
      final entries = await db.select(db.ledgerEntries).get();
      final today = dateOnly(service.now);
      final summary = computeSafeToSpend(
        groups: groups,
        periods: periods,
        entries: entries,
        today: today,
      );
      return <String, dynamic>{
        'ok': true,
        'amount': receipt.amount,
        'safeToday': summary.hasBudgetedGroups ? summary.totalDaily : null,
        'safeDateKey': dateKey(today),
      };
    } on LedgerException catch (error) {
      return <String, dynamic>{
        'ok': false,
        'error': error.code,
        'detail': error.detail,
      };
    } catch (_) {
      return <String, dynamic>{'ok': false, 'error': 'generic'};
    } finally {
      await db.close();
    }
  });
  await _widgetBgChannel.invokeMethod<void>('ready');
}
