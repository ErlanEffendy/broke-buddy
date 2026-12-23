import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/widget_bridge.dart';
import 'state/providers.dart';
import 'ui/hum.dart';
import 'ui/shell.dart';
import 'ui/splash_screen.dart';
import 'ui/theme.dart';
import 'ui/widget_sync.dart';

class BrokeBuddyApp extends ConsumerStatefulWidget {
  const BrokeBuddyApp({super.key});

  @override
  ConsumerState<BrokeBuddyApp> createState() => _BrokeBuddyAppState();
}

class _BrokeBuddyAppState extends ConsumerState<BrokeBuddyApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref
          .read(ledgerServiceProvider)
          .ensureMonthlyPeriods()
          .catchError((_) {});
      WidgetBridge.consumeWidgetChanges().then((changed) {
        if (!changed || !mounted) return;
        // Widget saves happen on a separate SQLite connection in the headless
        // engine; re-subscribe streams so Chat/Groups/Summary stay in sync.
        ref.invalidate(periodsProvider);
        ref.invalidate(ledgerEntriesProvider);
        ref.invalidate(allLedgerEntriesProvider);
        ref.invalidate(chatMessagesProvider);
        ref.invalidate(entryAttachmentsProvider);
        ref.invalidate(peopleProvider);
        ref.invalidate(debtsProvider);
        ref.invalidate(debtLedgerEntriesProvider);
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeOverrideProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Broke Buddy',
      theme: buildAppTheme(),
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('id')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => HumBackdrop(child: child ?? const SizedBox.shrink()),
      home: const WidgetSyncBridge(
        child: SplashGate(child: AppShell()),
      ),
    );
  }
}
