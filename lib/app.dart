import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/recurring_service.dart';
import 'data/reminder_settings.dart';
import 'data/widget_bridge.dart';
import 'domain/appearance.dart';
import 'state/providers.dart';
import 'ui/hum.dart';
import 'ui/shell.dart';
import 'ui/splash_screen.dart';
import 'ui/theme.dart';
import 'ui/ui_scale.dart';
import 'ui/widget_sync.dart';

class BrokeBuddyApp extends ConsumerStatefulWidget {
  const BrokeBuddyApp({super.key});

  @override
  ConsumerState<BrokeBuddyApp> createState() => _BrokeBuddyAppState();
}

class _BrokeBuddyAppState extends ConsumerState<BrokeBuddyApp>
    with WidgetsBindingObserver {
  bool _dataResyncScheduled = false;
  Timer? _midnightTimer;

  /// Re-syncs reminders when entries, debts, groups, or recurring rules change
  /// so daily check-in, bill, and debt alarms always reflect the latest data.
  void _scheduleDataReminderResync() {
    if (_dataResyncScheduled) return;
    final settings = ref.read(settingsProvider).valueOrNull;
    if (settings == null) return;
    if (!ReminderSettings.fromMap(settings).enabled) return;
    _dataResyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _dataResyncScheduled = false;
      if (!mounted) return;
      await _resyncReminders();
    });
  }

  /// Forces date-sensitive screens and widget sync to recompute after a day
  /// rollover or app resume, even when no database stream emitted.
  void _refreshDateSensitiveProviders() {
    if (!mounted) return;
    ref.invalidate(groupsProvider);
    ref.invalidate(periodsProvider);
    ref.invalidate(ledgerEntriesProvider);
    ref.invalidate(allLedgerEntriesProvider);
    ref.invalidate(entryTemplatesProvider);
    ref.invalidate(recurringRulesProvider);
    ref.invalidate(recurringOccurrencesProvider);
    ref.invalidate(savingsGoalsProvider);
    ref.invalidate(savingsContributionsProvider);
    ref.invalidate(debtsProvider);
    ref.invalidate(debtLedgerEntriesProvider);
    ref.invalidate(peopleProvider);
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = ref.read(ledgerServiceProvider).now;
    final next = DateTime(now.year, now.month, now.day + 1, 0, 0, 5);
    var delay = next.difference(now);
    if (delay.isNegative || delay == Duration.zero) {
      delay = const Duration(minutes: 1);
    }
    _midnightTimer = Timer(delay, () async {
      if (!mounted) return;
      await _runMaintenance();
      if (!mounted) return;
      _refreshDateSensitiveProviders();
      _scheduleMidnightRefresh();
    });
  }

  String _effectiveLocaleCode() {
    final override = ref.read(localeOverrideProvider);
    return override?.languageCode ??
        WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  }

  void _applySystemUi(HumPalette palette) {
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: palette.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: palette.paper,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
  }

  Future<void> _resyncReminders({String? localeCode}) async {
    try {
      final coordinator = ref.read(reminderCoordinatorProvider);
      final code = localeCode ?? _effectiveLocaleCode();
      await coordinator.initialize();
      await coordinator.resync(localeCode: code);
    } catch (_) {
      // Reminders are best-effort and must never break the app shell.
    }
  }

  /// Idempotent startup/resume chores: periods, due recurring rules, trash
  /// retention and reminder resync. Every step swallows its own errors.
  Future<void> _runMaintenance({bool resyncReminders = true}) async {
    try {
      if (!mounted) return;
      final ledger = ref.read(ledgerServiceProvider);
      final db = ref.read(databaseProvider);
      final coordinator =
          resyncReminders ? ref.read(reminderCoordinatorProvider) : null;
      final localeCode = resyncReminders ? _effectiveLocaleCode() : null;

      try {
        await ledger.ensureMonthlyPeriods();
      } catch (_) {}
      try {
        await RecurringService(db, ledger).processDue();
      } catch (_) {}
      try {
        await ledger.purgeOldTrash();
      } catch (_) {}
      if (resyncReminders && coordinator != null) {
        try {
          await coordinator.initialize();
          await coordinator.resync(localeCode: localeCode);
        } catch (_) {}
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_runMaintenance());
      _scheduleMidnightRefresh();
    });
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        _runMaintenance().then((_) {
          if (!mounted) return;
          _refreshDateSensitiveProviders();
          _scheduleMidnightRefresh();
        }),
      );
      ref
          .read(ledgerServiceProvider)
          .ensureMonthlyPeriods()
          .catchError((_) {});
      WidgetBridge.consumeWidgetChanges().then((changed) async {
        if (!mounted) return;
        if (changed) {
          // Widget saves happen on a separate SQLite connection in the
          // headless engine; re-subscribe streams so Chat/Groups/Summary stay
          // in sync.
          ref.invalidate(periodsProvider);
          ref.invalidate(ledgerEntriesProvider);
          ref.invalidate(allLedgerEntriesProvider);
          ref.invalidate(chatMessagesProvider);
          ref.invalidate(entryAttachmentsProvider);
          ref.invalidate(peopleProvider);
          ref.invalidate(debtsProvider);
          ref.invalidate(debtLedgerEntriesProvider);
          ref.invalidate(entryTemplatesProvider);
          ref.invalidate(recurringRulesProvider);
          ref.invalidate(recurringOccurrencesProvider);
          ref.invalidate(savingsGoalsProvider);
          ref.invalidate(savingsContributionsProvider);
          ref.invalidate(deletedLedgerEntriesProvider);
          ref.invalidate(trashSnapshotsProvider);
        }
        try {
          await ref
              .read(reminderCoordinatorProvider)
              .resync(localeCode: _effectiveLocaleCode());
        } catch (_) {
          // Widget saves may change today's daily check-in skip; best-effort.
        }
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeOverrideProvider);
    final appearance = ref.watch(appearanceProvider);
    final palette = HumPalettes.byId(appearance.paletteId);
    ref.listen<AppearanceConfig>(appearanceProvider, (previous, next) {
      if (previous?.paletteId == next.paletteId) return;
      final nextPalette = HumPalettes.byId(next.paletteId);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applySystemUi(nextPalette);
      });
    });
    ref.listen<Locale?>(localeOverrideProvider, (previous, next) {
      final code = next?.languageCode ??
          WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_resyncReminders(localeCode: code));
      });
    });
    ref.listen(ledgerEntriesProvider, (previous, next) {
      if (next.hasValue && previous?.valueOrNull != next.valueOrNull) {
        _scheduleDataReminderResync();
      }
    });
    ref.listen(groupsProvider, (previous, next) {
      if (next.hasValue && previous?.valueOrNull != next.valueOrNull) {
        _scheduleDataReminderResync();
      }
    });
    ref.listen(debtsProvider, (previous, next) {
      if (next.hasValue && previous?.valueOrNull != next.valueOrNull) {
        _scheduleDataReminderResync();
      }
    });
    ref.listen(debtLedgerEntriesProvider, (previous, next) {
      if (next.hasValue && previous?.valueOrNull != next.valueOrNull) {
        _scheduleDataReminderResync();
      }
    });
    ref.listen(recurringRulesProvider, (previous, next) {
      if (next.hasValue && previous?.valueOrNull != next.valueOrNull) {
        _scheduleDataReminderResync();
      }
    });
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Broke Buddy',
      theme: buildAppTheme(palette),
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('id')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final scale = resolveUiScale(media.size, appearance);
        return HumBackdrop(
          child: UiScaleView(
            scale: scale,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: const WidgetSyncBridge(
        child: SplashGate(child: AppShell()),
      ),
    );
  }
}
