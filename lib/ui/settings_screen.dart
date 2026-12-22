import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/models.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  String _stamp() {
    final now = ref.read(ledgerServiceProvider).now;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
  }

  Future<void> _setLanguage(String? code) async {
    await ref.read(ledgerServiceProvider).setLanguageCode(code);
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
      await ref.read(ledgerServiceProvider).restoreBackupJson(raw);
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
