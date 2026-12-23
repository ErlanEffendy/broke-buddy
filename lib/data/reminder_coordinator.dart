import 'dart:async';
import 'dart:convert';

import '../core/date_keys.dart';
import '../domain/reminder_plan.dart';
import 'database.dart';
import 'ledger_service.dart' show computeDebtBalance;
import 'notification_gateway.dart';
import 'reminder_settings.dart';

/// Reconciles persisted reminder settings and app data with the platform
/// notification scheduler.
///
/// The coordinator owns the `reminder_schedule_ids` registry so every resync
/// can cancel what was scheduled previously before scheduling the fresh plan.
/// It never throws for scheduling/gateway failures: reminders are best-effort
/// and must not break the rest of the app.
class ReminderCoordinator {
  final AppDatabase db;
  final NotificationGateway gateway;
  final DateTime Function() _clock;

  bool _initialized = false;
  Future<void>? _initializing;
  Future<void> _resyncQueue = Future<void>.value();

  ReminderCoordinator(this.db, this.gateway, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// Initializes the gateway once. Failures are swallowed.
  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    final pending = _initializing;
    if (pending != null) return pending;
    final future = () async {
      try {
        await gateway.initialize();
      } catch (_) {
        // Notifications are best-effort; keep the app running.
      } finally {
        _initialized = true;
        _initializing = null;
      }
    }();
    _initializing = future;
    return future;
  }

  /// Loads the current reminder settings from `app_settings`.
  Future<ReminderSettings> loadSettings() async {
    final map = await _readSettingsMap();
    return ReminderSettings.fromMap(map);
  }

  /// Persists all reminder keys and immediately reschedules notifications.
  Future<void> updateSettings(
    ReminderSettings settings, {
    String? localeCode,
  }) async {
    final normalized = ReminderSettings.fromMap(settings.toSettingsMap());
    for (final entry in normalized.toSettingsMap().entries) {
      await db.upsertSetting(entry.key, entry.value);
    }
    await resync(localeCode: localeCode);
  }

  /// Delegates permission requests to the gateway. Call only after the user
  /// opts in to notifications.
  Future<bool> requestPermission() async {
    await initialize();
    try {
      return await gateway.requestPermission();
    } catch (_) {
      return false;
    }
  }

  /// Whether notifications are currently permitted by the OS.
  Future<bool> hasPermission() async {
    await initialize();
    try {
      return await gateway.hasPermission();
    } catch (_) {
      return false;
    }
  }

  /// Consumes the payload of the notification that launched the app, if any.
  Future<String?> takeLaunchPayload() async {
    try {
      return await gateway.takeLaunchPayload();
    } catch (_) {
      return null;
    }
  }

  /// Payloads from notification taps while the app is running.
  Stream<String> get payloads => gateway.payloads;

  /// Reconciles scheduled notifications with the database.
  ///
  /// Runs are serialized: overlapping calls queue behind one another so an
  /// older plan can never cancel notifications from a newer one.
  /// [localeCode] overrides the persisted `language` setting when provided.
  Future<void> resync({String? localeCode}) {
    final previous = _resyncQueue;
    final completer = Completer<void>();
    _resyncQueue = completer.future;
    return () async {
      try {
        await previous;
      } catch (_) {
        // Previous run already swallowed its errors; keep the queue moving.
      }
      try {
        await _resyncInternal(localeCode: localeCode);
      } catch (_) {
        // Never surface background reminder failures to callers.
      } finally {
        completer.complete();
      }
    }();
  }

  Future<void> _resyncInternal({String? localeCode}) async {
    await initialize();

    final settingsMap = await _readSettingsMap();
    final settings = ReminderSettings.fromMap(settingsMap);

    // Read the registry before touching the scheduler so a corrupt value can
    // never strand previously scheduled alarms.
    final previousIds = await _readRegistry();

    if (!settings.enabled) {
      // Even when disabled, clear whatever was scheduled before and park an
      // empty registry.
      await _cancelQuietly(previousIds);
      await _writeRegistry(const []);
      return;
    }

    final locale = _resolveLocale(localeCode, settingsMap['language']);
    final plan = await _buildPlan(
      now: _clock(),
      settings: settings,
      localeCode: locale,
    );

    // Cancel old ids first (including the stable ids that will be re-added) so
    // nothing from the previous plan lingers and nothing fresh is cancelled.
    await _cancelQuietly(previousIds);

    final scheduledIds = <int>[];
    for (final notification in plan.notifications) {
      try {
        await gateway.schedule(notification);
        if (!scheduledIds.contains(notification.id)) {
          scheduledIds.add(notification.id);
        }
      } catch (_) {
        // Skip only this reminder; continue scheduling the rest.
      }
    }

    await _writeRegistry(scheduledIds);
  }

  /// Builds the notification plan from the current database contents without
  /// touching the scheduler. Useful for settings previews and tests.
  Future<ReminderPlan> buildPlanForTesting({String localeCode = 'id'}) async {
    final settings = await loadSettings();
    return _buildPlan(
      now: _clock(),
      settings: settings,
      localeCode: localeCode,
    );
  }

  Future<ReminderPlan> _buildPlan({
    required DateTime now,
    required ReminderSettings settings,
    required String localeCode,
  }) async {
    final today = dateOnly(now);
    final todayKey = dateKey(today);

    // -- Daily check-in skip -------------------------------------------------
    final entriesToday = await (db.select(
      db.ledgerEntries,
    )..where((t) => t.occurredOn.equals(todayKey))).get();
    final hasLoggedToday = entriesToday.any(
      (entry) =>
          entry.deletedAt == null &&
          (entry.kind == 'expense' || entry.kind == 'income'),
    );
    final skipDates = hasLoggedToday ? <String>{todayKey} : const <String>{};

    // -- Recurring bill/income rules -----------------------------------------
    final rules = await db.select(db.recurringRules).get();
    final groups = await db.select(db.expenseGroups).get();
    final groupsById = {for (final group in groups) group.id: group};
    final horizonEnd = addDays(today, 60);
    final isEnglish = localeCode == 'en';
    final incomeFallback = isEnglish ? 'Income' : 'Pemasukan';

    final recurringInputs = <RecurringReminderInput>[];
    for (final rule in rules) {
      if (rule.pausedAt != null) continue;
      final lead = rule.reminderDaysBefore;
      if (lead == null) continue;
      if (!isDateKeyValid(rule.nextDueOn)) continue;
      final nextDue = parseDateKey(rule.nextDueOn);
      if (nextDue.isAfter(horizonEnd)) continue;

      final note = rule.note.trim();
      final String label;
      if (rule.kind == 'expense') {
        final group = rule.groupId == null ? null : groupsById[rule.groupId];
        if (group == null || group.archivedAt != null) continue;
        label = note.isNotEmpty ? note : group.name;
      } else {
        label = note.isNotEmpty ? note : incomeFallback;
      }

      recurringInputs.add(
        RecurringReminderInput(
          ruleId: rule.id,
          label: label,
          frequency: rule.frequency,
          startOn: rule.startOn,
          nextDueOn: rule.nextDueOn,
          endOn: rule.endOn,
          reminderDaysBefore: lead,
          amount: rule.amount,
        ),
      );
    }

    // -- Debts ---------------------------------------------------------------
    final debts = await db.select(db.debts).get();
    final people = await db.select(db.people).get();
    final peopleById = {for (final person in people) person.id: person};
    final debtEntries = await db.select(db.debtLedgerEntries).get();
    final entriesByDebt = <String, List<DebtLedgerEntry>>{};
    for (final entry in debtEntries) {
      entriesByDebt.putIfAbsent(entry.debtId, () => []).add(entry);
    }

    final debtInputs = <DebtReminderInput>[];
    for (final debt in debts) {
      final dueOn = debt.dueOn;
      final lead = debt.reminderDaysBefore;
      if (dueOn == null || lead == null) continue;
      final balance = computeDebtBalance(
        entriesByDebt[debt.id] ?? const <DebtLedgerEntry>[],
      );
      if (balance <= 0) continue;
      debtInputs.add(
        DebtReminderInput(
          debtId: debt.id,
          personName: peopleById[debt.personId]?.name ?? '',
          direction: debt.direction,
          balance: balance,
          dueOn: dueOn,
          installmentAmount: debt.installmentAmount,
          reminderDaysBefore: lead,
        ),
      );
    }

    return buildReminderPlan(
      now: now,
      localeCode: localeCode,
      notificationsEnabled: settings.enabled,
      reminderTime: settings.reminderTime,
      dailyCheckinEnabled: settings.dailyCheckinEnabled,
      dailyCheckinTime: settings.dailyCheckinTime,
      weeklyRecapEnabled: settings.weeklyRecapEnabled,
      weeklyRecapDay: settings.weeklyRecapDay,
      weeklyRecapTime: settings.weeklyRecapTime,
      recurringRules: recurringInputs,
      debtPlans: debtInputs,
      skipDailyCheckinDates: skipDates,
    );
  }

  Future<Map<String, String>> _readSettingsMap() async {
    final rows = await db.select(db.appSettings).get();
    return {for (final row in rows) row.key: row.value};
  }

  Future<List<int>> _readRegistry() async {
    final raw = await db.getSetting(ReminderKeys.scheduleIds);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final ids = <int>[];
      for (final item in decoded) {
        if (item is int) {
          ids.add(item);
        } else if (item is num && item == item.roundToDouble()) {
          ids.add(item.toInt());
        } else if (item is String) {
          final parsed = int.tryParse(item.trim());
          if (parsed != null) ids.add(parsed);
        }
      }
      return ids.toSet().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writeRegistry(List<int> ids) {
    return db.upsertSetting(ReminderKeys.scheduleIds, jsonEncode(ids));
  }

  Future<void> _cancelQuietly(Iterable<int> ids) async {
    final unique = ids.toSet().toList();
    if (unique.isEmpty) return;
    try {
      await gateway.cancelIds(unique);
    } catch (_) {
      // Cancellation is best-effort; still try the remaining ids one by one.
      for (final id in unique) {
        try {
          await gateway.cancelIds([id]);
        } catch (_) {}
      }
    }
  }

  static String? _supportedLocale(String? raw) {
    final code = raw?.trim().toLowerCase();
    if (code == null || code.isEmpty) return null;
    if (code == 'en' || code.startsWith('en_') || code.startsWith('en-')) {
      return 'en';
    }
    if (code == 'id' || code.startsWith('id_') || code.startsWith('id-')) {
      return 'id';
    }
    return null;
  }

  /// An explicit locale (the UI's effective locale) wins; unsupported device
  /// locales fall back to English just like the app's supported-locale order.
  static String _resolveLocale(String? localeCode, String? languageSetting) {
    final raw = localeCode?.trim();
    if (raw != null && raw.isNotEmpty) {
      return _supportedLocale(raw) ?? 'en';
    }
    return _supportedLocale(languageSetting) ?? 'id';
  }
}
