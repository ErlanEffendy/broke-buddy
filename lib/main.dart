import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/attachment_store.dart';
import 'data/database.dart';
import 'data/ledger_service.dart';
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
