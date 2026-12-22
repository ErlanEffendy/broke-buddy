import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/providers.dart';
import 'ui/hum.dart';
import 'ui/shell.dart';
import 'ui/splash_screen.dart';
import 'ui/theme.dart';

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
      home: const SplashGate(child: AppShell()),
    );
  }
}
