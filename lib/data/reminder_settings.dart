/// Keys stored in the `app_settings` table for reminder/notification settings.
class ReminderKeys {
  const ReminderKeys._();

  static const notificationsEnabled = 'notifications_enabled';
  static const reminderTime = 'reminder_time';
  static const dailyCheckinEnabled = 'daily_checkin_enabled';
  static const dailyCheckinTime = 'daily_checkin_time';
  static const weeklyRecapEnabled = 'weekly_recap_enabled';
  static const weeklyRecapDay = 'weekly_recap_day';
  static const weeklyRecapTime = 'weekly_recap_time';

  /// JSON list of notification ids currently scheduled with the platform.
  static const scheduleIds = 'reminder_schedule_ids';
}

/// User preferences for local reminders, persisted as strings in
/// `app_settings`.
///
/// Times are local wall-clock `HH:mm` strings. [weeklyRecapDay] follows
/// `DateTime.weekday`: 1 = Monday .. 7 = Sunday.
class ReminderSettings {
  final bool enabled;
  final String reminderTime;
  final bool dailyCheckinEnabled;
  final String dailyCheckinTime;
  final bool weeklyRecapEnabled;
  final int weeklyRecapDay;
  final String weeklyRecapTime;

  const ReminderSettings({
    required this.enabled,
    required this.reminderTime,
    required this.dailyCheckinEnabled,
    required this.dailyCheckinTime,
    required this.weeklyRecapEnabled,
    required this.weeklyRecapDay,
    required this.weeklyRecapTime,
  });

  /// Opt-in defaults: everything off.
  static const defaults = ReminderSettings(
    enabled: false,
    reminderTime: '09:00',
    dailyCheckinEnabled: false,
    dailyCheckinTime: '20:00',
    weeklyRecapEnabled: false,
    weeklyRecapDay: 1,
    weeklyRecapTime: '08:00',
  );

  /// Tolerant parser: missing, malformed or out-of-range values fall back to
  /// [defaults] (per field).
  factory ReminderSettings.fromMap(Map<String, String> settings) {
    return ReminderSettings(
      enabled: _parseBool(
        settings[ReminderKeys.notificationsEnabled],
        defaults.enabled,
      ),
      reminderTime: normalizeTime(
        settings[ReminderKeys.reminderTime],
        defaults.reminderTime,
      ),
      dailyCheckinEnabled: _parseBool(
        settings[ReminderKeys.dailyCheckinEnabled],
        defaults.dailyCheckinEnabled,
      ),
      dailyCheckinTime: normalizeTime(
        settings[ReminderKeys.dailyCheckinTime],
        defaults.dailyCheckinTime,
      ),
      weeklyRecapEnabled: _parseBool(
        settings[ReminderKeys.weeklyRecapEnabled],
        defaults.weeklyRecapEnabled,
      ),
      weeklyRecapDay: _parseWeekday(
        settings[ReminderKeys.weeklyRecapDay],
        defaults.weeklyRecapDay,
      ),
      weeklyRecapTime: normalizeTime(
        settings[ReminderKeys.weeklyRecapTime],
        defaults.weeklyRecapTime,
      ),
    );
  }

  ReminderSettings copyWith({
    bool? enabled,
    String? reminderTime,
    bool? dailyCheckinEnabled,
    String? dailyCheckinTime,
    bool? weeklyRecapEnabled,
    int? weeklyRecapDay,
    String? weeklyRecapTime,
  }) {
    return ReminderSettings(
      enabled: enabled ?? this.enabled,
      reminderTime: reminderTime ?? this.reminderTime,
      dailyCheckinEnabled: dailyCheckinEnabled ?? this.dailyCheckinEnabled,
      dailyCheckinTime: dailyCheckinTime ?? this.dailyCheckinTime,
      weeklyRecapEnabled: weeklyRecapEnabled ?? this.weeklyRecapEnabled,
      weeklyRecapDay: weeklyRecapDay ?? this.weeklyRecapDay,
      weeklyRecapTime: weeklyRecapTime ?? this.weeklyRecapTime,
    );
  }

  /// Serializes all reminder keys for `app_settings`, normalized the same way
  /// [ReminderSettings.fromMap] would parse them.
  Map<String, String> toSettingsMap() {
    return {
      ReminderKeys.notificationsEnabled: enabled ? 'true' : 'false',
      ReminderKeys.reminderTime: normalizeTime(
        reminderTime,
        defaults.reminderTime,
      ),
      ReminderKeys.dailyCheckinEnabled: dailyCheckinEnabled ? 'true' : 'false',
      ReminderKeys.dailyCheckinTime: normalizeTime(
        dailyCheckinTime,
        defaults.dailyCheckinTime,
      ),
      ReminderKeys.weeklyRecapEnabled: weeklyRecapEnabled ? 'true' : 'false',
      ReminderKeys.weeklyRecapDay: (weeklyRecapDay >= 1 && weeklyRecapDay <= 7)
          ? weeklyRecapDay.toString()
          : defaults.weeklyRecapDay.toString(),
      ReminderKeys.weeklyRecapTime: normalizeTime(
        weeklyRecapTime,
        defaults.weeklyRecapTime,
      ),
    };
  }

  /// Formats [hour] and [minute] as zero-padded `HH:mm`, clamping out-of-range
  /// values into a valid clock time.
  static String hhmm(int hour, int minute) {
    final h = hour < 0 ? 0 : (hour > 23 ? 23 : hour);
    final m = minute < 0 ? 0 : (minute > 59 ? 59 : minute);
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  /// Returns a canonical `HH:mm` for a valid [raw] clock string, otherwise a
  /// normalized [fallback] (or the default reminder time if that is invalid).
  static String normalizeTime(String? raw, String fallback) {
    final parsed = _parseTime(raw);
    if (parsed != null) return hhmm(parsed.hour, parsed.minute);
    final fallbackParsed = _parseTime(fallback);
    if (fallbackParsed != null) {
      return hhmm(fallbackParsed.hour, fallbackParsed.minute);
    }
    return '09:00';
  }

  static ({int hour, int minute})? _parseTime(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(trimmed);
    if (match == null) return null;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return (hour: hour, minute: minute);
  }

  static bool _parseBool(String? raw, bool fallback) {
    if (raw == null) return fallback;
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'true') return true;
    if (normalized == 'false') return false;
    return fallback;
  }

  static int _parseWeekday(String? raw, int fallback) {
    if (raw == null) return fallback;
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 1 || parsed > 7) return fallback;
    return parsed;
  }
}
