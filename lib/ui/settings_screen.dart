import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../data/recurring_service.dart';
import '../data/reminder_settings.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../l10n/strings_reminders.dart';
import '../state/providers.dart';
import 'hum.dart';
import 'theme.dart';
import 'trash_screen.dart';
import 'widgets.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;
  bool _reminderBusy = false;

  String _stamp() {
    final now = ref.read(ledgerServiceProvider).now;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
  }

  Future<void> _setLanguage(String? code) async {
    await ref.read(ledgerServiceProvider).setLanguageCode(code);
  }

  ReminderSettings _currentReminders() {
    final settings = ref.read(settingsProvider).valueOrNull ?? const {};
    return ReminderSettings.fromMap(settings);
  }

  String _effectiveLocaleCode() {
    final override = ref.read(localeOverrideProvider);
    return override?.languageCode ??
        WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  }

  Future<void> _setNotificationsEnabled(bool value) async {
    if (_reminderBusy) return;
    final rm = context.rmS;
    final coordinator = ref.read(reminderCoordinatorProvider);
    final current = _currentReminders();
    setState(() => _reminderBusy = true);
    try {
      if (value) {
        final granted = await coordinator.requestPermission();
        if (!granted) {
          if (mounted) showAppSnack(context, rm.notificationsPermissionDenied);
          return;
        }
      }
      await coordinator.updateSettings(
        current.copyWith(enabled: value),
        localeCode: _effectiveLocaleCode(),
      );
    } catch (_) {
      if (mounted) showAppSnack(context, rm.remindersSaveFailed);
    } finally {
      if (mounted) setState(() => _reminderBusy = false);
    }
  }

  Future<void> _mutateReminders(
    ReminderSettings Function(ReminderSettings current) mutate,
  ) async {
    if (_reminderBusy) return;
    final rm = context.rmS;
    final coordinator = ref.read(reminderCoordinatorProvider);
    final next = mutate(_currentReminders());
    setState(() => _reminderBusy = true);
    try {
      await coordinator.updateSettings(
        next,
        localeCode: _effectiveLocaleCode(),
      );
    } catch (_) {
      if (mounted) showAppSnack(context, rm.remindersSaveFailed);
    } finally {
      if (mounted) setState(() => _reminderBusy = false);
    }
  }

  ({int hour, int minute}) _parseTime(String value) {
    final parts = value.split(':');
    final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return (
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
    );
  }

  Future<void> _pickReminderTime({
    required String currentValue,
    required ReminderSettings Function(ReminderSettings current, String value)
        apply,
  }) async {
    if (_reminderBusy) return;
    final parsed = _parseTime(currentValue);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: parsed.hour, minute: parsed.minute),
    );
    if (picked == null || !mounted) return;
    final formatted = ReminderSettings.hhmm(picked.hour, picked.minute);
    await _mutateReminders((current) => apply(current, formatted));
  }

  Future<void> _shareExport({required bool json}) async {
    if (_busy) return;
    final s = context.s;
    setState(() => _busy = true);
    try {
      final service = ref.read(ledgerServiceProvider);
      final content = json
          ? await service.exportBackupJson()
          : await service.exportCsv();
      final fileName = json
          ? 'broke_buddy_backup_${_stamp()}.json'
          : 'broke_buddy_entries_${_stamp()}.csv';
      final mime = json ? 'application/json' : 'text/csv';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(content)),
              mimeType: mime,
            ),
          ],
          fileNameOverrides: [fileName],
          subject: s.settingsShareText,
        ),
      );
      if (mounted) {
        setState(() => _busy = false);
        showAppSnack(
          context,
          json ? s.settingsExportJsonDone : s.settingsExportCsvDone,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showAppSnack(context, s.settingsExportFailed);
      }
    }
  }

  Future<void> _restoreFromFile() async {
    if (_busy) return;
    final s = context.s;
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: s.settingsRestorePickTitle,
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null || !mounted) return;
      final raw = utf8.decode(await file.readAsBytes());
      if (!mounted) return;
      final ok = await showConfirmDialog(
        context,
        title: s.settingsRestoreConfirmTitle,
        body: s.settingsRestoreConfirmBody,
        confirmLabel: s.confirm,
        destructive: true,
      );
      if (ok != true || !mounted) return;
      setState(() => _busy = true);
      final ledger = ref.read(ledgerServiceProvider);
      await ledger.restoreBackupJson(raw);
      try {
        await RecurringService(ref.read(databaseProvider), ledger).processDue();
      } catch (_) {
        // Catch-up runs again on resume; the backup itself is restored.
      }
      try {
        ref.invalidate(ledgerEntriesProvider);
        ref.invalidate(periodsProvider);
        await ref
            .read(reminderCoordinatorProvider)
            .resync(localeCode: _effectiveLocaleCode());
      } catch (_) {
        // Reminders are best-effort; the restored data is already saved.
      }
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(context, s.settingsRestoreDone);
    } on LedgerException catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showAppSnack(context, s.ledgerError(error.code, error.detail));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showAppSnack(context, s.settingsRestoreFailed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).valueOrNull ?? const {};
    final languageCode = settings['language'];
    final reminders = ReminderSettings.fromMap(settings);
    final deletedCount =
        ref.watch(deletedLedgerEntriesProvider).valueOrNull?.length ?? 0;
    final rm = context.rmS;

    return Scaffold(
      body: Column(
        children: [
          AppScreenHeader(
            title: s.settingsTitle,
            leading: CircleIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: s.back,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
              children: [
                SectionHeader(title: s.settingsLanguage),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      _OptionRow(
                        label: s.settingsLanguageSystem,
                        icon: Icons.phone_android_rounded,
                        selected: languageCode == null,
                        onTap: () => _setLanguage(null),
                      ),
                      const Divider(height: 1, indent: 54),
                      _OptionRow(
                        label: s.languageIndonesian,
                        icon: Icons.translate_rounded,
                        selected: languageCode == 'id',
                        onTap: () => _setLanguage('id'),
                      ),
                      const Divider(height: 1, indent: 54),
                      _OptionRow(
                        label: s.languageEnglish,
                        icon: Icons.translate_rounded,
                        selected: languageCode == 'en',
                        onTap: () => _setLanguage('en'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                SectionHeader(title: rm.notificationsSectionTitle),
                AppCard(
                  padding: const EdgeInsets.fromLTRB(16, 6, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ToggleRow(
                        key: const Key('notifications_enabled_switch'),
                        label: rm.remindersTitle,
                        subtitle: rm.notificationsLocalNote,
                        value: reminders.enabled,
                        onChanged:
                            _reminderBusy ? null : _setNotificationsEnabled,
                      ),
                      if (reminders.enabled) ...[
                        const Divider(height: 1),
                        const SizedBox(height: 6),
                        _TimeRow(
                          key: const Key('reminder_time_row'),
                          icon: Icons.event_repeat_rounded,
                          label: rm.billReminderTimeLabel,
                          value: reminders.reminderTime,
                          onTap: _reminderBusy
                              ? null
                              : () => _pickReminderTime(
                                    currentValue: reminders.reminderTime,
                                    apply: (current, value) => current.copyWith(
                                      reminderTime: value,
                                    ),
                                  ),
                        ),
                        const Divider(height: 1, indent: 40),
                        _ToggleRow(
                          key: const Key('daily_checkin_switch'),
                          label: rm.dailyCheckinLabel,
                          value: reminders.dailyCheckinEnabled,
                          onChanged: _reminderBusy
                              ? null
                              : (value) => _mutateReminders(
                                    (current) => current.copyWith(
                                      dailyCheckinEnabled: value,
                                    ),
                                  ),
                        ),
                        if (reminders.dailyCheckinEnabled)
                          _TimeRow(
                            key: const Key('daily_checkin_time_row'),
                            icon: Icons.check_circle_outline_rounded,
                            label: rm.dailyCheckinTimeLabel,
                            value: reminders.dailyCheckinTime,
                            onTap: _reminderBusy
                                ? null
                                : () => _pickReminderTime(
                                      currentValue: reminders.dailyCheckinTime,
                                      apply: (current, value) =>
                                          current.copyWith(
                                            dailyCheckinTime: value,
                                          ),
                                    ),
                          ),
                        const Divider(height: 1, indent: 40),
                        _ToggleRow(
                          key: const Key('weekly_recap_switch'),
                          label: rm.weeklyRecapLabel,
                          value: reminders.weeklyRecapEnabled,
                          onChanged: _reminderBusy
                              ? null
                              : (value) => _mutateReminders(
                                    (current) => current.copyWith(
                                      weeklyRecapEnabled: value,
                                    ),
                                  ),
                        ),
                        if (reminders.weeklyRecapEnabled) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                            child: Text(
                              rm.weeklyRecapDayLabel,
                              style: theme.textTheme.labelMedium,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (var day = 1; day <= 7; day++)
                                  HumSelectPill(
                                    key: Key('weekly_recap_day_$day'),
                                    label: rm.weekdayName(day),
                                    selected: reminders.weeklyRecapDay == day,
                                    dense: true,
                                    onTap: _reminderBusy
                                        ? null
                                        : () => _mutateReminders(
                                              (current) => current.copyWith(
                                                weeklyRecapDay: day,
                                              ),
                                            ),
                                  ),
                              ],
                            ),
                          ),
                          _TimeRow(
                            key: const Key('weekly_recap_time_row'),
                            icon: Icons.insights_rounded,
                            label: rm.weeklyRecapTimeLabel,
                            value: reminders.weeklyRecapTime,
                            onTap: _reminderBusy
                                ? null
                                : () => _pickReminderTime(
                                      currentValue: reminders.weeklyRecapTime,
                                      apply: (current, value) =>
                                          current.copyWith(
                                            weeklyRecapTime: value,
                                          ),
                                    ),
                          ),
                        ],
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                          child: Text(
                            rm.remindersHelperNote,
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                SectionHeader(title: s.settingsBackup),
                AppCard(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.settingsBackupDesc,
                        style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
                      ),
                      const SizedBox(height: 10),
                      _ActionRow(
                        icon: Icons.data_object_rounded,
                        label: s.settingsExportJson,
                        onTap: _busy ? null : () => _shareExport(json: true),
                      ),
                      const Divider(height: 1, indent: 40),
                      _ActionRow(
                        icon: Icons.table_chart_outlined,
                        label: s.settingsExportCsv,
                        onTap: _busy ? null : () => _shareExport(json: false),
                      ),
                      const Divider(height: 1, indent: 40),
                      _ActionRow(
                        icon: Icons.settings_backup_restore_rounded,
                        label: s.settingsRestoreFile,
                        subtitle: s.settingsRestoreFileDesc,
                        color: AppColors.danger,
                        trailing: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : null,
                        onTap: _busy ? null : _restoreFromFile,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                SectionHeader(title: rm.dataSectionTitle),
                AppCard(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                  child: _ActionRow(
                    key: const Key('settings_trash_button'),
                    icon: Icons.delete_outline,
                    label: rm.trashTitle,
                    subtitle: rm.trashCount(deletedCount),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TrashScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                SectionHeader(title: s.settingsPrivacyTitle),
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    s.settingsPrivacyBody,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.ink2,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Center(
                  child: Column(
                    children: [
                      const BrandMark(size: 36),
                      const SizedBox(height: 8),
                      Text('Broke Buddy', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        '${s.settingsVersion} 1.0.0',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _OptionRow({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? AppColors.ink : AppColors.muted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Chillax',
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle_rounded,
                  color: AppColors.ink, size: 21)
            else
              const Icon(
                Icons.circle_outlined,
                color: AppColors.edge,
                size: 21,
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? color;
  final Widget? trailing;

  const _ActionRow({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    this.onTap,
    this.color,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = color ?? AppColors.ink;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Icon(icon, size: 21, color: fg),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                Icon(
                  Icons.chevron_right_rounded,
                  color: onTap == null ? AppColors.edge : AppColors.muted,
                ),
          ],
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _ToggleRow({
    super.key,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.titleSmall),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch(
              value: value,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _TimeRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Icon(icon, size: 20, color: AppColors.muted),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(value, style: theme.textTheme.titleSmall),
              const SizedBox(width: 4),
              const Icon(
                Icons.schedule_rounded,
                size: 18,
                color: AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
