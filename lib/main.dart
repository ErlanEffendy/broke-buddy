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
import 'data/attachment_store.dart';
import 'data/database.dart';
import 'data/ledger_service.dart';
import 'domain/models.dart';
import 'state/providers.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: AppColors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.paper,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  await initializeDateFormatting('id_ID');
  await initializeDateFormatting('en_US');

  final db = AppDatabase(openAppDatabase());
  final supportDir = await getApplicationSupportDirectory();
  final attachmentStore = AttachmentStore(supportDir);
  final service = LedgerService(db, attachments: attachmentStore);
  final deviceCode =
      PlatformDispatcher.instance.locale.languageCode == 'id' ? 'id' : 'en';
  await service.ensureSeeded(languageCode: deviceCode);

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        attachmentStoreProvider.overrideWithValue(attachmentStore),
      ],
      child: const BrokeBuddyApp(),
    ),
  );
}

const MethodChannel _widgetBgChannel = MethodChannel('broke_buddy/widget_bg');

/// Headless entrypoint invoked by the Android home-screen widget to save a
/// quick expense/income using the same LedgerService rules as the app.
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
    if (dir.isEmpty || amount <= 0) {
      return <String, dynamic>{'ok': false, 'error': 'invalid'};
    }
    final db = AppDatabase(
      NativeDatabase(File(p.join(dir, 'broke_buddy.sqlite'))),
    );
    try {
      final service = LedgerService(db);
      final receipt = await service.saveWidgetQuickAdd(
        type: kind == 'income' ? EntryType.income : EntryType.expense,
        amount: amount,
        groupId: groupId,
      );
      return <String, dynamic>{'ok': true, 'amount': receipt.amount};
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
