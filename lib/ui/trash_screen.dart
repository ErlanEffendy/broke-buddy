import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../l10n/strings_reminders.dart';
import '../state/providers.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

/// Lists soft-deleted ledger entries so they can be restored or removed for
/// good before the 30-day automatic purge.
class TrashScreen extends ConsumerStatefulWidget {
  const TrashScreen({super.key});

  @override
  ConsumerState<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends ConsumerState<TrashScreen> {
  final Set<String> _busyIds = <String>{};
  bool _emptying = false;

  Future<void> _restoreEntry(LedgerEntry entry) async {
    if (_busyIds.contains(entry.id)) return;
    final rm = context.rmS;
    setState(() => _busyIds.add(entry.id));
    try {
      await ref.read(ledgerServiceProvider).restoreLedgerEntry(entry.id);
      if (mounted) showAppSnack(context, rm.restoredSnack);
    } on LedgerException catch (error) {
      if (mounted) showAppSnack(context, rm.trashError(error.code));
    } catch (_) {
      if (mounted) showAppSnack(context, rm.trashError('generic'));
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _deleteForever(LedgerEntry entry) async {
    if (_busyIds.contains(entry.id)) return;
    final rm = context.rmS;
    final s = context.s;
    final ok = await showConfirmDialog(
      context,
      title: rm.deleteForeverTitle,
      body: rm.deleteForeverBody,
      confirmLabel: rm.deleteForeverConfirm,
      cancelLabel: s.cancel,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _busyIds.add(entry.id));
    try {
      await ref
          .read(ledgerServiceProvider)
          .permanentlyDeleteLedgerEntry(entry.id);
      if (mounted) showAppSnack(context, rm.deletedForeverSnack);
    } on LedgerException catch (error) {
      if (mounted) showAppSnack(context, rm.trashError(error.code));
    } catch (_) {
      if (mounted) showAppSnack(context, rm.trashError('generic'));
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _emptyTrash() async {
    if (_emptying) return;
    final rm = context.rmS;
    final s = context.s;
    final ok = await showConfirmDialog(
      context,
      title: rm.emptyTrashTitle,
      body: rm.emptyTrashBody,
      confirmLabel: rm.emptyTrashConfirm,
      cancelLabel: s.cancel,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _emptying = true);
    try {
      final count = await ref.read(ledgerServiceProvider).emptyTrash();
      if (mounted) showAppSnack(context, rm.emptyTrashDone(count));
    } on LedgerException catch (error) {
      if (mounted) showAppSnack(context, rm.trashError(error.code));
    } catch (_) {
      if (mounted) showAppSnack(context, rm.trashError('generic'));
    } finally {
      if (mounted) setState(() => _emptying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rm = context.rmS;
    final s = context.s;
    final locale = context.localeCode;
    final theme = Theme.of(context);
    final entriesAsync = ref.watch(deletedLedgerEntriesProvider);
    final groupsAsync = ref.watch(groupsProvider);
    final entries = entriesAsync.valueOrNull ?? const <LedgerEntry>[];
    final groups = groupsAsync.valueOrNull ?? const <ExpenseGroup>[];
    final groupsById = {for (final group in groups) group.id: group};
    final loading = entriesAsync.isLoading && !entriesAsync.hasValue;

    return Scaffold(
      body: Column(
        children: [
          AppScreenHeader(
            title: rm.trashTitle,
            subtitle: rm.trashSubtitle,
            leading: CircleIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: s.back,
              onTap: () => Navigator.of(context).maybePop(),
            ),
            actions: [
              if (entries.isNotEmpty)
                CircleIconButton(
                  key: const Key('trash_empty_button'),
                  icon: Icons.delete_sweep_rounded,
                  tooltip: rm.emptyTrash,
                  foreground: AppColors.danger,
                  onTap: _emptying ? null : _emptyTrash,
                ),
            ],
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : entries.isEmpty
                    ? EmptyState(
                        glyph: rm.trashEmptyGlyph,
                        field: AppColors.sandSoft,
                        title: rm.trashEmptyTitle,
                        body: rm.trashEmptyBody,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final busy =
                              _busyIds.contains(entry.id) || _emptying;
                          final group = entry.groupId == null
                              ? null
                              : groupsById[entry.groupId];
                          final groupName = entry.kind == 'income'
                              ? s.typeIncome
                              : (group?.name ?? rm.groupUnavailable);
                          final amountText = entry.kind == 'income'
                              ? '+${formatRupiah(entry.amount)}'
                              : '-${formatRupiah(entry.amount)}';
                          final occurredLabel =
                              formatDate(entry.occurredOn, locale);
                          final deletedAt = entry.deletedAt;
                          final deletedLabel = deletedAt == null
                              ? ''
                              : formatDateLong(
                                  dateKey(deletedAt.toLocal()),
                                  locale,
                                );
                          final note = entry.note.trim();

                          return AppCard(
                            key: Key('trash_row_${entry.id}'),
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            groupName,
                                            style: theme.textTheme.titleSmall,
                                          ),
                                          if (note.isNotEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 2),
                                              child: Text(
                                                note,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: AppColors.ink2,
                                                    ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      amountText,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: entry.kind == 'income'
                                                ? AppColors.mintDeep
                                                : AppColors.ink,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  occurredLabel,
                                  style: theme.textTheme.bodySmall,
                                ),
                                if (deletedLabel.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      rm.deletedOn(deletedLabel),
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 12),
                                HumPressButton(
                                  key: Key('trash_restore_${entry.id}'),
                                  kind: HumButtonKind.secondary,
                                  label: rm.restore,
                                  icon: Icons.restore_rounded,
                                  onPressed:
                                      busy ? null : () => _restoreEntry(entry),
                                  expand: true,
                                ),
                                const SizedBox(height: 8),
                                HumPressButton(
                                  key: Key('trash_delete_${entry.id}'),
                                  label: rm.deleteForever,
                                  icon: Icons.delete_forever_rounded,
                                  onPressed: busy
                                      ? null
                                      : () => _deleteForever(entry),
                                  expand: true,
                                  fill: AppColors.dangerSoft,
                                  edgeColor: AppColors.danger,
                                  foreground: AppColors.danger,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
