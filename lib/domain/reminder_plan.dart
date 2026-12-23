import 'dart:convert';

import '../core/date_keys.dart';

/// Pure reminder planning with no database or platform dependencies.
///
/// The planner turns settings and rule plans into a deterministic list of
/// notification specifications. Scheduling (exact alarms, permissions,
/// timezone handling) lives in the platform layer.

/// Kinds of planned notifications.
enum ReminderKind {
  /// A recurring bill/expense rule reminder.
  recurring,

  /// A debt installment/due-date reminder.
  debt,

  /// The daily check-in nudge (one-off horizon entries + daily fallback).
  dailyCheckin,

  /// The weekly recap reminder.
  weeklyRecap,
}

/// Fixed notification id for the repeating weekly recap.
const int notificationIdWeeklyRecap = 1002;

/// Fixed notification id for the repeating daily check-in fallback alarm.
const int notificationIdDailyFallback = 1003;

/// Legacy/static id reserved for the daily check-in feature.
const int notificationIdDailyCheckin = 1001;

/// Inclusive id range for recurring-rule reminders (`[200000, 499999]`).
const int recurringNotificationIdMin = 200000;
const int recurringNotificationIdMax = 499999;

/// Inclusive id range for debt reminders (`[500000, 799999]`).
const int debtNotificationIdMin = 500000;
const int debtNotificationIdMax = 799999;

/// Inclusive id range for one-off daily check-in reminders
/// (`[800000, 999999]`).
const int dailyCheckinNotificationIdMin = 800000;
const int dailyCheckinNotificationIdMax = 999999;

const int _fnvOffsetBasis = 0x811c9dc5;
const int _fnvPrime = 0x01000193;
const int _u32Mask = 0xFFFFFFFF;

/// FNV-1a 32-bit hash over the UTF-8 bytes of [seed], mapped into
/// `[min, max]` inclusive.
///
/// Deterministic across runs and platforms. Because the hash is folded into a
/// finite range, distinct inputs can theoretically collide; within each kind's
/// disjoint range stability is guaranteed for the same inputs.
int _stableId(String seed, int min, int max) {
  var hash = _fnvOffsetBasis;
  for (final byte in utf8.encode(seed)) {
    hash ^= byte;
    hash = (hash * _fnvPrime) & _u32Mask;
  }
  final span = max - min + 1;
  return min + (hash % span);
}

/// Stable notification id for one occurrence of a recurring rule, in
/// `[200000, 499999]`.
///
/// Hashes `(ruleId, dueOn)` with length-prefixed fields so id boundaries stay
/// unambiguous.
int recurringNotificationId(String ruleId, String dueOn) {
  return _stableId(
    'recurring|${ruleId.length}:$ruleId|$dueOn',
    recurringNotificationIdMin,
    recurringNotificationIdMax,
  );
}

/// Stable notification id for one due date of a debt, in `[500000, 799999]`.
///
/// Hashes `(debtId, dueOn)` with length-prefixed fields.
int debtNotificationId(String debtId, String dueOn) {
  return _stableId(
    'debt|${debtId.length}:$debtId|$dueOn',
    debtNotificationIdMin,
    debtNotificationIdMax,
  );
}

/// Stable notification id for the one-off daily check-in on [dayKey], in
/// `[800000, 999999]`.
int dailyCheckinNotificationId(String dayKey) {
  return _stableId(
    'daily_checkin|$dayKey',
    dailyCheckinNotificationIdMin,
    dailyCheckinNotificationIdMax,
  );
}

/// Input for one recurring rule (monthly or weekly).
class RecurringReminderInput {
  final String ruleId;

  /// Display label, e.g. the rule note or group name.
  final String label;

  /// `'monthly'` or `'weekly'`.
  final String frequency;

  /// Rule anchor date (`yyyy-MM-dd`); its day-of-month anchors monthly
  /// recurrences (days 29-31 clamp to shorter months and restore later).
  final String startOn;

  /// First future/unmaterialized occurrence key (`yyyy-MM-dd`).
  final String nextDueOn;

  /// Optional last due date (inclusive), `yyyy-MM-dd`.
  final String? endOn;

  /// Days before the due date to fire; null = off. Valid values are 0..30.
  final int? reminderDaysBefore;

  /// Optional expected amount shown in the body (`Rp...`).
  final int? amount;

  const RecurringReminderInput({
    required this.ruleId,
    required this.label,
    required this.frequency,
    required this.startOn,
    required this.nextDueOn,
    this.endOn,
    this.reminderDaysBefore,
    this.amount,
  });
}

/// Input for one debt reminder. Built by the caller from debt rows without
/// importing generated Drift types here.
class DebtReminderInput {
  final String debtId;
  final String personName;

  /// `'i_owe'` or `'owed_to_me'`.
  final String direction;

  /// Outstanding balance; must be `> 0` to schedule.
  final int balance;

  /// Due date key (`yyyy-MM-dd`).
  final String dueOn;

  /// Optional installment amount highlighted in the body.
  final int? installmentAmount;

  /// Days before the due date to fire; null = off. Valid values are 0..30.
  final int? reminderDaysBefore;

  const DebtReminderInput({
    required this.debtId,
    required this.personName,
    required this.direction,
    required this.balance,
    required this.dueOn,
    this.installmentAmount,
    this.reminderDaysBefore,
  });
}

/// One notification specification to be handed to the platform scheduler.
class PlannedNotification {
  final int id;
  final ReminderKind kind;

  /// Rule id, debt id or null for daily/weekly notifications.
  final String? entityId;

  /// Due date key for recurring/debt reminders; check-in day key for daily
  /// one-offs; null for repeating fallback/weekly specs.
  final String? dueOn;

  /// First trigger calendar date (`yyyy-MM-dd`, local).
  final String triggerDate;

  /// Trigger time (`HH:mm`, local, zero-padded).
  final String triggerTime;

  /// Navigation payload: `'chat'`, `'weekly_recap'`, `'debt:<id>'`, etc.
  final String payload;
  final String title;
  final String body;

  /// True for the daily check-in fallback and the weekly recap, which the
  /// platform layer schedules as repeating alarms.
  final bool repeating;

  /// `'daily'` or `'weekly'` when [repeating] is true, otherwise null.
  final String? repeatKind;

  const PlannedNotification({
    required this.id,
    required this.kind,
    this.entityId,
    this.dueOn,
    required this.triggerDate,
    required this.triggerTime,
    required this.payload,
    required this.title,
    required this.body,
    this.repeating = false,
    this.repeatKind,
  });
}

/// Result of [buildReminderPlan].
class ReminderPlan {
  /// All planned notifications (one-offs plus repeating specs), sorted by
  /// trigger date, trigger time, then id.
  final List<PlannedNotification> notifications;

  /// True when the repeating daily fallback alarm should be scheduled.
  final bool dailyFallbackRepeating;

  /// Start date key (`yyyy-MM-dd`) for the repeating daily fallback alarm.
  final String? dailyFallbackStartDate;

  /// Time (`HH:mm`) for the repeating daily fallback alarm.
  final String? dailyFallbackTime;

  const ReminderPlan({
    required this.notifications,
    this.dailyFallbackRepeating = false,
    this.dailyFallbackStartDate,
    this.dailyFallbackTime,
  });

  bool get isEmpty => notifications.isEmpty;
  bool get isNotEmpty => notifications.isNotEmpty;
}

// ---------------------------------------------------------------------------
// Pure helpers
// ---------------------------------------------------------------------------

DateTime? _tryParseDate(String? key) {
  if (key == null || !isDateKeyValid(key)) return null;
  return parseDateKey(key);
}

/// Parses `HH:mm` leniently, clamping out-of-range components; malformed
/// values fall back to 0.
({int hour, int minute}) _parseTime(String raw) {
  final parts = raw.split(':');
  var hour = parts.isNotEmpty ? int.tryParse(parts[0].trim()) ?? 0 : 0;
  var minute =
      parts.length > 1 ? int.tryParse(parts[1].trim()) ?? 0 : 0;
  if (hour < 0) hour = 0;
  if (hour > 23) hour = 23;
  if (minute < 0) minute = 0;
  if (minute > 59) minute = 59;
  return (hour: hour, minute: minute);
}

String _formatTime(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

DateTime _atTime(DateTime date, int hour, int minute) =>
    DateTime(date.year, date.month, date.day, hour, minute);

const List<String> _monthsId = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const List<String> _monthsEn = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `25 Des` / `25 Dec` style short date without a year.
String _formatDayMonth(DateTime date, bool isId) {
  final months = isId ? _monthsId : _monthsEn;
  return '${date.day} ${months[date.month - 1]}';
}

/// Whole rupiah with locale grouping: `Rp1.500.000` (ID) or `Rp1,500,000`
/// (EN).
String _formatAmount(int amount, bool isId) {
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final separator = isId ? '.' : ',';
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write(separator);
    }
    buffer.write(digits[i]);
  }
  return '${negative ? '-' : ''}Rp$buffer';
}

/// Due-date phrase relative to the trigger date, driven by the reminder lead
/// (`0` = today, `1` = tomorrow, otherwise the due date).
String _dueText(int daysBefore, DateTime due, bool isId) {
  if (daysBefore == 0) return isId ? 'hari ini' : 'today';
  if (daysBefore == 1) return isId ? 'besok' : 'tomorrow';
  return _formatDayMonth(due, isId);
}

/// The [index]-th monthly occurrence anchored on [anchor] (0 = anchor month).
/// Days 29-31 clamp to the last day of shorter months and restore later.
DateTime _cycleOccurrence(DateTime anchor, int index) {
  final totalMonths = anchor.year * 12 + (anchor.month - 1) + index;
  final year = totalMonths ~/ 12;
  final month = totalMonths % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = anchor.day < lastDay ? anchor.day : lastDay;
  return DateTime(year, month, day);
}

/// First anchored monthly occurrence strictly after [due].
DateTime _nextMonthlyOccurrence(DateTime anchor, DateTime due) {
  var index = (due.year - anchor.year) * 12 + (due.month - anchor.month);
  if (index < 0) index = 0;
  var candidate = _cycleOccurrence(anchor, index);
  while (!candidate.isAfter(due)) {
    index++;
    candidate = _cycleOccurrence(anchor, index);
  }
  return candidate;
}

// ---------------------------------------------------------------------------
// Planner
// ---------------------------------------------------------------------------

/// Builds the deterministic reminder plan for the next scheduling window.
///
/// - When [notificationsEnabled] is false the plan is empty and no fallback is
///   requested.
/// - Recurring rules with a valid lead (0..30) and frequency produce triggers
///   for due occurrences from `nextDueOn` through `today + 60 days`
///   (inclusive), skipping triggers at or before [now] and stopping at
///   `endOn`. At most 10 notifications are produced per rule as a safety cap.
/// - Debt plans with `balance > 0`, a valid lead (0..30), a valid `dueOn` and
///   a known direction produce one trigger when the trigger instant is
///   strictly after [now].
/// - Daily check-in produces one-off notifications for offsets
///   `0..dailyHorizonDays-1` (today counts as the first day), skipping
///   `skipDailyCheckinDates` (e.g. today when already logged) and today if
///   its time already passed. A repeating daily fallback starts at offset
///   `dailyHorizonDays` (`today + dailyHorizonDays`) and is also included in
///   [ReminderPlan.notifications] with [notificationIdDailyFallback].
/// - Weekly recap produces one repeating weekly spec at the next occurrence of
///   [weeklyRecapDay] (1 = Monday .. 7 = Sunday, clamped) at
///   [weeklyRecapTime] strictly after [now].
/// - Output is sorted by trigger date (`yyyy-MM-dd`), trigger time (`HH:mm`),
///   then id.
ReminderPlan buildReminderPlan({
  required DateTime now,
  required String localeCode,
  required bool notificationsEnabled,
  required String reminderTime,
  required bool dailyCheckinEnabled,
  required String dailyCheckinTime,
  required bool weeklyRecapEnabled,
  required int weeklyRecapDay,
  required String weeklyRecapTime,
  required List<RecurringReminderInput> recurringRules,
  required List<DebtReminderInput> debtPlans,
  int dailyHorizonDays = 14,
  Set<String> skipDailyCheckinDates = const {},
}) {
  if (!notificationsEnabled) {
    return const ReminderPlan(notifications: []);
  }

  final isId = localeCode.toLowerCase().startsWith('id');
  final today = dateOnly(now);
  final out = <PlannedNotification>[];

  // -- Recurring rules ------------------------------------------------------
  final reminderClock = _parseTime(reminderTime);
  final reminderTimeText = _formatTime(reminderClock.hour, reminderClock.minute);
  final horizonEnd = addDays(today, 60);

  for (final rule in recurringRules) {
    final lead = rule.reminderDaysBefore;
    if (lead == null || lead < 0 || lead > 30) continue;
    if (rule.frequency != 'monthly' && rule.frequency != 'weekly') continue;
    final firstDue = _tryParseDate(rule.nextDueOn);
    if (firstDue == null) continue;
    final anchor = _tryParseDate(rule.startOn) ?? firstDue;
    final endOn = _tryParseDate(rule.endOn);

    final label = rule.label.trim().isEmpty
        ? (isId ? 'Tagihan' : 'Bill')
        : rule.label.trim();
    final title = isId ? 'Pengingat tagihan' : 'Bill reminder';
    final amountPart = rule.amount == null
        ? ''
        : ' · ${_formatAmount(rule.amount!, isId)}';

    var due = firstDue;
    var scheduled = 0;
    for (var i = 0; i < 5000 && scheduled < 10; i++) {
      if (endOn != null && due.isAfter(endOn)) break;
      if (due.isAfter(horizonEnd)) break;

      final triggerDate = addDays(due, -lead);
      final trigger = _atTime(
        triggerDate,
        reminderClock.hour,
        reminderClock.minute,
      );
      if (trigger.isAfter(now)) {
        final dueKey = dateKey(due);
        final dueText = _dueText(lead, due, isId);
        final body = isId
            ? '$label jatuh tempo $dueText$amountPart'
            : '$label due $dueText$amountPart';
        out.add(
          PlannedNotification(
            id: recurringNotificationId(rule.ruleId, dueKey),
            kind: ReminderKind.recurring,
            entityId: rule.ruleId,
            dueOn: dueKey,
            triggerDate: dateKey(triggerDate),
            triggerTime: reminderTimeText,
            payload: 'chat',
            title: title,
            body: body,
          ),
        );
        scheduled++;
      }

      due = rule.frequency == 'weekly'
          ? addDays(due, 7)
          : _nextMonthlyOccurrence(anchor, due);
    }
  }

  // -- Debt reminders -------------------------------------------------------
  final debtTitle = isId ? 'Pengingat utang' : 'Debt reminder';
  for (final plan in debtPlans) {
    if (plan.balance <= 0) continue;
    final lead = plan.reminderDaysBefore;
    if (lead == null || lead < 0 || lead > 30) continue;
    if (plan.direction != 'i_owe' && plan.direction != 'owed_to_me') continue;
    final due = _tryParseDate(plan.dueOn);
    if (due == null) continue;

    final triggerDate = addDays(due, -lead);
    final trigger = _atTime(
      triggerDate,
      reminderClock.hour,
      reminderClock.minute,
    );
    if (!trigger.isAfter(now)) continue;

    final person = plan.personName.trim().isEmpty
        ? (isId ? 'tanpa nama' : 'someone')
        : plan.personName.trim();
    final dueKey = dateKey(due);
    final dueText = _dueText(lead, due, isId);
    final installment = plan.installmentAmount;
    final hasInstallment = installment != null && installment > 0;

    final String phrase;
    final String amountPart;
    final String duePhrase;
    if (isId) {
      phrase = plan.direction == 'i_owe'
          ? 'Cicilan ke $person'
          : 'Tagihan ke $person';
      amountPart = hasInstallment
          ? 'cicilan ${_formatAmount(installment, true)} '
              '(sisa ${_formatAmount(plan.balance, true)})'
          : 'sisa ${_formatAmount(plan.balance, true)}';
      duePhrase = 'jatuh tempo $dueText';
    } else {
      phrase = plan.direction == 'i_owe'
          ? 'You owe $person'
          : '$person owes you';
      amountPart = hasInstallment
          ? 'installment ${_formatAmount(installment, false)} '
              '(left ${_formatAmount(plan.balance, false)})'
          : '${_formatAmount(plan.balance, false)} left';
      duePhrase = 'due $dueText';
    }

    out.add(
      PlannedNotification(
        id: debtNotificationId(plan.debtId, dueKey),
        kind: ReminderKind.debt,
        entityId: plan.debtId,
        dueOn: dueKey,
        triggerDate: dateKey(triggerDate),
        triggerTime: reminderTimeText,
        payload: 'debt:${plan.debtId}',
        title: debtTitle,
        body: '$phrase · $amountPart · $duePhrase',
      ),
    );
  }

  // -- Daily check-in -------------------------------------------------------
  var fallbackRepeating = false;
  String? fallbackStartDate;
  String? fallbackTime;
  if (dailyCheckinEnabled) {
    final clock = _parseTime(dailyCheckinTime);
    final timeText = _formatTime(clock.hour, clock.minute);
    final title = isId ? 'Catat pengeluaran hari ini' : "Log today's spending";
    final body = isId
        ? 'Yuk catat pengeluaranmu bareng Broke Buddy.'
        : 'Take a moment to log your spending with Broke Buddy.';
    final horizon = dailyHorizonDays < 0 ? 0 : dailyHorizonDays;

    for (var offset = 0; offset < horizon; offset++) {
      final day = addDays(today, offset);
      final dayKey = dateKey(day);
      if (skipDailyCheckinDates.contains(dayKey)) continue;
      final trigger = _atTime(day, clock.hour, clock.minute);
      if (!trigger.isAfter(now)) continue;
      out.add(
        PlannedNotification(
          id: dailyCheckinNotificationId(dayKey),
          kind: ReminderKind.dailyCheckin,
          dueOn: dayKey,
          triggerDate: dayKey,
          triggerTime: timeText,
          payload: 'chat',
          title: title,
          body: body,
        ),
      );
    }

    final fallbackDay = addDays(today, horizon);
    fallbackStartDate = dateKey(fallbackDay);
    fallbackTime = timeText;
    fallbackRepeating = true;
    out.add(
      PlannedNotification(
        id: notificationIdDailyFallback,
        kind: ReminderKind.dailyCheckin,
        triggerDate: fallbackStartDate,
        triggerTime: timeText,
        payload: 'chat',
        title: title,
        body: body,
        repeating: true,
        repeatKind: 'daily',
      ),
    );
  }

  // -- Weekly recap ---------------------------------------------------------
  if (weeklyRecapEnabled) {
    final clock = _parseTime(weeklyRecapTime);
    final timeText = _formatTime(clock.hour, clock.minute);
    var targetDay = weeklyRecapDay;
    if (targetDay < 1) targetDay = 1;
    if (targetDay > 7) targetDay = 7;

    final daysAhead = (targetDay - today.weekday + 7) % 7;
    var day = addDays(today, daysAhead);
    var candidate = _atTime(day, clock.hour, clock.minute);
    if (!candidate.isAfter(now)) {
      day = addDays(day, 7);
      candidate = _atTime(day, clock.hour, clock.minute);
    }

    out.add(
      PlannedNotification(
        id: notificationIdWeeklyRecap,
        kind: ReminderKind.weeklyRecap,
        triggerDate: dateKey(day),
        triggerTime: timeText,
        payload: 'weekly_recap',
        title: isId ? 'Rekap mingguan' : 'Weekly recap',
        body: isId
            ? 'Lihat ringkasan pengeluaranmu minggu ini.'
            : 'See your spending summary for the week.',
        repeating: true,
        repeatKind: 'weekly',
      ),
    );
  }

  out.sort((a, b) {
    final byDate = a.triggerDate.compareTo(b.triggerDate);
    if (byDate != 0) return byDate;
    final byTime = a.triggerTime.compareTo(b.triggerTime);
    if (byTime != 0) return byTime;
    return a.id.compareTo(b.id);
  });

  return ReminderPlan(
    notifications: List.unmodifiable(out),
    dailyFallbackRepeating: fallbackRepeating,
    dailyFallbackStartDate: fallbackStartDate,
    dailyFallbackTime: fallbackTime,
  );
}
