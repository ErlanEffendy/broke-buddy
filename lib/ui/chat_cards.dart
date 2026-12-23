import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/chat_payload.dart';
import '../domain/models.dart';
import '../domain/recurring_payload.dart';
import '../l10n/strings.dart';
import '../l10n/strings_templates.dart';
import '../state/providers.dart';
import 'attachment_view.dart';
import 'debt_plan_widgets.dart';
import 'entry_form_sheet.dart';
import 'expense_debt.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

String receiptTitle(BuildContext context, ReceiptItem item) {
  final s = context.s;
  return switch (item.type) {
    EntryType.expense => item.groupName ?? s.typeExpense,
    EntryType.income => s.chatReceiptIncomeTitle,
    _ => s.debtReceiptTitle(item.type.key, item.personName ?? '?'),
  };
}

class _IssueBox extends StatelessWidget {
  final List<String> messages;
  const _IssueBox({required this.messages});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final message in messages)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1.5),
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: 15,
                      color: palette.danger,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      message,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.danger,
                        fontWeight: FontWeight.w600,
                      ),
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

class ParseErrorView extends StatelessWidget {
  final List<ParseFailure> errors;
  final VoidCallback? onShowFormat;
  final bool compact;
  final String? title;

  const ParseErrorView({
    super.key,
    required this.errors,
    this.onShowFormat,
    this.compact = false,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 17,
                color: palette.danger,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title!,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: palette.danger,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        for (var i = 0; i < errors.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          if (errors[i].raw.trim().isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: palette.paper2,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                errors[i].raw,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: palette.ink,
                ),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            s.parseError(errors[i].code.name),
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.ink2,
              height: 1.4,
            ),
          ),
        ],
        if (onShowFormat != null && !compact) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onShowFormat,
            icon: const Icon(Icons.info_outline_rounded, size: 17),
            label: Text(s.chatFormatTooltip),
          ),
        ],
      ],
    );

    if (compact) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.sandSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: body,
      );
    }
    return AppCard(padding: const EdgeInsets.all(16), child: body);
  }
}

/// One pending chat batch: editable draft cards, validation, save/cancel.
class DraftBatchCard extends ConsumerStatefulWidget {
  final ChatMessage message;
  final ChatDraftPayload payload;
  final VoidCallback? onShowFormat;

  const DraftBatchCard({
    super.key,
    required this.message,
    required this.payload,
    this.onShowFormat,
  });

  @override
  ConsumerState<DraftBatchCard> createState() => _DraftBatchCardState();
}

class _DraftBatchCardState extends ConsumerState<DraftBatchCard> {
  late List<EntryDraft> _drafts;
  late List<ParseFailure> _errors;
  Map<String, ValidatedDraft> _validated = {};
  bool _validating = true;
  bool _saving = false;
  int _validationToken = 0;

  @override
  void initState() {
    super.initState();
    _drafts = List.of(widget.payload.drafts);
    _errors = List.of(widget.payload.errors);
    WidgetsBinding.instance.addPostFrameCallback((_) => _validateAll());
  }

  @override
  void didUpdateWidget(covariant DraftBatchCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.payload != widget.message.payload ||
        oldWidget.message.id != widget.message.id) {
      _drafts = List.of(widget.payload.drafts);
      _errors = List.of(widget.payload.errors);
      _validateAll();
    }
  }

  Future<void> _validateAll() async {
    final token = ++_validationToken;
    if (mounted) setState(() => _validating = true);
    final service = ref.read(ledgerServiceProvider);
    final result = <String, ValidatedDraft>{};
    for (final draft in _drafts) {
      try {
        result[draft.id] = await service.validateDraft(draft);
      } catch (_) {
        result[draft.id] = ValidatedDraft(
          draft: draft,
          issues: const [DraftIssue(DraftIssueCode.amountInvalid)],
        );
      }
    }
    if (!mounted || token != _validationToken) return;
    setState(() {
      _validated = result;
      _validating = false;
    });
  }

  bool get _allValid =>
      !_validating &&
      _drafts.isNotEmpty &&
      _drafts.every((d) => _validated[d.id]?.isValid ?? false);

  Future<void> _persist(List<EntryDraft> drafts) async {
    final service = ref.read(ledgerServiceProvider);
    await service.updateChatMessagePayload(
      widget.message.id,
      ChatDraftPayload(drafts: drafts, errors: _errors).encode(),
    );
  }

  Future<void> _pickGroup(EntryDraft draft, List<ExpenseGroup> groups) async {
    final active = groups.where((g) => g.archivedAt == null).toList();
    if (active.isEmpty) {
      showAppSnack(context, context.s.groupEmptyBody);
      return;
    }
    final picked = await showGroupPickerSheet(
      context,
      groups: active,
      selectedId: draft.groupId,
    );
    if (picked == null) return;
    final updated = _drafts
        .map((d) => d.id == draft.id ? d.copyWith(groupId: picked) : d)
        .toList();
    await _persist(updated);
  }

  Future<void> _editDraft(EntryDraft draft) async {
    final result = await showEntryFormSheet(
      context,
      initialDraft: draft,
      sheetTitle: context.s.formEditDraftTitle,
    );
    if (result?.draft == null) return;
    final edited = result!.draft!;
    final updated = _drafts.map((d) => d.id == draft.id ? edited : d).toList();
    await _persist(updated);
    final keptIds = {for (final a in edited.attachments) a.id};
    final removedPaths = [
      for (final a in draft.attachments)
        if (!keptIds.contains(a.id)) a.relativePath,
    ];
    if (removedPaths.isNotEmpty) {
      await ref.read(attachmentStoreProvider).deleteAll(removedPaths);
    }
  }

  Future<void> _removeDraft(EntryDraft draft) async {
    final remaining = _drafts.where((d) => d.id != draft.id).toList();
    final service = ref.read(ledgerServiceProvider);
    if (remaining.isEmpty) {
      if (_errors.isNotEmpty) {
        await service.updateChatMessageKind(
          widget.message.id,
          chatKindParseError,
          payload: ParseErrorPayload(_errors).encode(),
        );
      } else {
        await service.deleteChatMessage(widget.message.id);
      }
    } else {
      await _persist(remaining);
    }
    if (draft.attachments.isNotEmpty) {
      await ref
          .read(attachmentStoreProvider)
          .deleteAll(draft.attachments.map((a) => a.relativePath));
    }
  }

  Future<void> _saveAll() async {
    if (!_allValid || _saving) return;
    setState(() => _saving = true);
    final s = context.s;
    final service = ref.read(ledgerServiceProvider);
    try {
      final receipts = await service.saveDrafts(
        _drafts,
        sourceChatId: widget.message.id,
      );
      await service.updateChatMessageKind(
        widget.message.id,
        chatKindReceipt,
        payload: ChatReceiptPayload(items: receipts, errors: _errors).encode(),
      );
    } on LedgerException catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, s.ledgerError(error.code, error.detail));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, s.genericError);
      }
    }
  }

  Future<void> _cancel() async {
    final s = context.s;
    final paths = [
      for (final draft in _drafts)
        for (final attachment in draft.attachments) attachment.relativePath,
    ];
    await ref.read(ledgerServiceProvider).deleteChatMessage(widget.message.id);
    if (paths.isNotEmpty) {
      await ref.read(attachmentStoreProvider).deleteAll(paths);
    }
    if (mounted) showAppSnack(context, s.chatDraftCancelled);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.chatDraftIntro,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < _drafts.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _DraftItem(
              draft: _drafts[i],
              validation: _validated[_drafts[i].id],
              saving: _saving,
              onPickGroup: () => _pickGroup(_drafts[i], groups),
              onEdit: () => _editDraft(_drafts[i]),
              onRemove: () => _removeDraft(_drafts[i]),
            ),
          ],
          if (_errors.isNotEmpty) ...[
            const SizedBox(height: 10),
            ParseErrorView(
              errors: _errors,
              compact: true,
              title: s.chatLineNotRecorded,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: HumPressButton(
                  key: const Key('draft_save_all'),
                  label: '${s.chatSaveAll} (${_drafts.length})',
                  icon: Icons.check_rounded,
                  loading: _saving,
                  onPressed: _allValid && !_saving ? _saveAll : null,
                  expand: true,
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: _saving ? null : _cancel,
                style: TextButton.styleFrom(foregroundColor: palette.muted),
                child: Text(s.cancel),
              ),
            ],
          ),
          if (_validating)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SizedBox(
                height: 2,
                child: LinearProgressIndicator(
                  minHeight: 2,
                  color: palette.blue,
                  backgroundColor: palette.paper3,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DraftItem extends StatelessWidget {
  final EntryDraft draft;
  final ValidatedDraft? validation;
  final bool saving;
  final VoidCallback onPickGroup;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  const _DraftItem({
    required this.draft,
    required this.validation,
    required this.saving,
    required this.onPickGroup,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final issues = validation?.issues ?? const <DraftIssue>[];
    final isExpense = draft.type.isExpense;
    final groupName = validation?.groupName;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Pill(
                      label: s.entryTypeLabel(draft.type.key),
                      foreground: _typeColor(palette, draft.type),
                      background: _typeSoft(palette, draft.type),
                    ),
                    if (draft.hasDebtLink)
                      Pill(
                        label: (draft.personName ?? '').trim().isEmpty
                            ? s.typeDebt
                            : (draft.debtDirection == DebtKeys.iOwe
                                  ? s.debtLinkIOwe(draft.personName!.trim())
                                  : s.debtLinkOwedToMe(
                                      draft.personName!.trim(),
                                    )),
                        foreground: draft.debtDirection == DebtKeys.iOwe
                            ? palette.amberInk
                            : palette.mintDeep,
                        background: draft.debtDirection == DebtKeys.iOwe
                            ? palette.sandSoft
                            : palette.mintSoft,
                      ),
                    Text(
                      formatDate(draft.occurredOn, locale),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _signedAmount(draft.type, draft.amount),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: _typeColor(palette, draft.type),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (isExpense)
                _MetaChip(
                  groupName: groupName,
                  groupColorValue: validation?.groupColorValue,
                  groupIconKey: validation?.groupIconKey,
                  icon: draft.groupId == null
                      ? Icons.add_rounded
                      : Icons.folder_outlined,
                  label:
                      groupName ??
                      (draft.groupId == null ? s.chatPickGroup : '…'),
                  onTap: saving ? null : onPickGroup,
                  highlighted: draft.groupId == null,
                ),
              if (draft.type.isDebt)
                _MetaChip(
                  icon: Icons.person_outline_rounded,
                  label: (draft.personName ?? '').trim().isEmpty
                      ? s.formPersonLabel
                      : draft.personName!,
                ),
            ],
          ),
          if (draft.note.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '"${draft.note.trim()}"',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.ink2,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (draft.attachments.isNotEmpty) ...[
            const SizedBox(height: 8),
            AttachmentStrip(attachments: draft.attachments, compact: true),
          ],
          if (issues.isNotEmpty)
            _IssueBox(
              messages: [
                for (final issue in issues)
                  s.issueText(issue.code.name, issue.detail),
              ],
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: palette.blue,
                ),
                onPressed: saving ? null : onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(s.chatEditDraft),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: palette.muted,
                ),
                onPressed: saving ? null : onRemove,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: Text(s.chatRemoveDraft),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _typeColor(HumPalette palette, EntryType type) {
    if (type.isExpense) return palette.ink;
    if (type.isIncome) return palette.mintDeep;
    return palette.amberInk;
  }

  Color _typeSoft(HumPalette palette, EntryType type) {
    if (type.isExpense) return palette.paper2;
    if (type.isIncome) return palette.mintSoft;
    return palette.sandSoft;
  }

  String _signedAmount(EntryType type, int amount) {
    if (type.isExpense) return '-${formatRupiah(amount)}';
    if (type.isIncome) return '+${formatRupiah(amount)}';
    return formatRupiah(amount);
  }
}

class _MetaChip extends StatelessWidget {
  final IconData? icon;
  final String? groupName;
  final int? groupColorValue;
  final String? groupIconKey;
  final String label;
  final VoidCallback? onTap;
  final bool highlighted;

  const _MetaChip({
    this.icon,
    this.groupName,
    this.groupColorValue,
    this.groupIconKey,
    required this.label,
    this.onTap,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (groupName != null) ...[
          GroupMark(
            name: groupName!,
            colorValue: groupColorValue,
            iconKey: groupIconKey,
            size: 20,
          ),
          const SizedBox(width: 6),
        ] else if (icon != null) ...[
          Icon(
            icon,
            size: 14,
            color: highlighted ? palette.ink : palette.muted,
          ),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.ink,
            ),
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 3),
          Icon(Icons.expand_more_rounded, size: 15, color: palette.ink2),
        ],
      ],
    );
    if (onTap == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: palette.paper2,
          borderRadius: BorderRadius.circular(9),
        ),
        child: content,
      );
    }
    return HumPressable(
      onTap: onTap,
      fill: highlighted ? palette.pear : palette.card,
      edgeColor: highlighted ? palette.pearDeep : palette.edge,
      borderRadius: BorderRadius.circular(10),
      edgeHeight: 2.5,
      grain: highlighted ? 1 : 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: content,
    );
  }
}

/// A saved batch rendered as receipt cards.
bool _receiptItemDeleted({
  required ReceiptItem item,
  required String messageId,
  required Set<String> deletedEntryIds,
  required List<LedgerEntry> deletedEntries,
}) {
  if (item.deletedAt != null) return true;
  if (item.entryId != null) return deletedEntryIds.contains(item.entryId);
  // Legacy receipts saved before entryId existed: match the deleted entry by
  // the chat message it came from plus its snapshot fields.
  return deletedEntries.any(
    (entry) =>
        entry.sourceChatId == messageId &&
        entry.amount == item.amount &&
        entry.occurredOn == item.occurredOn &&
        entry.note.trim() == item.note.trim() &&
        ((entry.kind == 'expense') == item.type.isExpense),
  );
}

class ReceiptBatchCard extends StatelessWidget {
  final ChatReceiptPayload payload;
  final String messageId;
  final VoidCallback? onShowFormat;
  final Map<String, ExpenseDebtStatus> debtStatuses;
  final Set<String> deletedEntryIds;
  final List<LedgerEntry> deletedEntries;

  const ReceiptBatchCard({
    super.key,
    required this.payload,
    this.messageId = '',
    this.onShowFormat,
    this.debtStatuses = const {},
    this.deletedEntryIds = const {},
    this.deletedEntries = const [],
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;
    return TornPaper(
      tornBottom: true,
      amplitude: 5,
      tooth: 13,
      seed: 23,
      color: palette.card,
      shadow: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 15,
                  color: palette.mintDeep,
                ),
                const SizedBox(width: 5),
                Text(
                  s.chatReceiptSaved,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.mintDeep,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            for (var i = 0; i < payload.items.length; i++) ...[
              if (i > 0) const Divider(height: 18),
              Builder(
                builder: (_) {
                  final item = payload.items[i];
                  return _ReceiptRow(
                    item: item,
                    liveStatus: item.entryId == null
                        ? null
                        : debtStatuses[item.entryId!],
                    deleted: _receiptItemDeleted(
                      item: item,
                      messageId: messageId,
                      deletedEntryIds: deletedEntryIds,
                      deletedEntries: deletedEntries,
                    ),
                  );
                },
              ),
            ],
            if (payload.errors.isNotEmpty) ...[
              const SizedBox(height: 10),
              ParseErrorView(
                errors: payload.errors,
                compact: true,
                title: s.chatLineNotRecorded,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final ReceiptItem item;
  final ExpenseDebtStatus? liveStatus;
  final bool deleted;
  const _ReceiptRow({
    required this.item,
    this.liveStatus,
    this.deleted = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final isExpense = item.type.isExpense;
    final isIncome = item.type.isIncome;
    final note = item.note.trim();

    ExpenseDebtStatus? linkedStatus;
    if (!deleted && isExpense && item.debtDirection != null) {
      linkedStatus = liveStatus;
      linkedStatus ??= ExpenseDebtStatus(
        expenseId: item.entryId ?? '',
        debtId: '',
        personName: item.personName ?? '',
        direction: item.debtDirection!,
        total: item.amount,
        paid: 0,
      );
    }
    final status = liveStatus;
    final settleStatus =
        !deleted &&
            status != null &&
            status.debtId.isNotEmpty &&
            status.state != ExpenseDebtState.paid
        ? status
        : null;

    final amountColor = deleted
        ? palette.muted
        : isIncome
        ? palette.mintDeep
        : isExpense
        ? palette.ink
        : palette.amberInk;
    final amountText = isExpense
        ? '-${formatRupiah(item.amount)}'
        : isIncome
        ? '+${formatRupiah(item.amount)}'
        : formatRupiah(item.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: deleted ? 0.5 : 1,
              child: _ReceiptIcon(item: item),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    receiptTitle(context, item),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(
                        formatDate(item.occurredOn, locale),
                        style: theme.textTheme.bodySmall,
                      ),
                      if (note.isNotEmpty)
                        Text(
                          note,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.ink2,
                          ),
                        ),
                      if (item.source == entrySourceWidget)
                        Pill(
                          label: s.entrySourceWidget,
                          foreground: palette.blue,
                          background: palette.sugar,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                        ),
                      if (item.source == entrySourceRecurring)
                        Pill(
                          label: context.tS.sourceRecurringLabel,
                          foreground: palette.mintDeep,
                          background: palette.mintSoft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                        ),
                      if (deleted)
                        Pill(
                          label: s.chatReceiptDeleted,
                          foreground: palette.danger,
                          background: palette.dangerSoft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              amountText,
              style: theme.textTheme.titleSmall?.copyWith(
                color: amountColor,
                fontWeight: FontWeight.w600,
                decoration: deleted ? TextDecoration.lineThrough : null,
              ),
            ),
          ],
        ),
        if (linkedStatus != null) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ExpenseDebtPills(status: linkedStatus, dense: true),
              if (settleStatus != null)
                _SettleRemainingButton(
                  key: Key('receipt_settle_${item.entryId ?? ''}'),
                  status: settleStatus,
                ),
            ],
          ),
        ],
        if (item.attachments.isNotEmpty) ...[
          const SizedBox(height: 8),
          AttachmentStrip(attachments: item.attachments, compact: true),
        ],
        if (!deleted &&
            isExpense &&
            item.budgetAmount != null &&
            item.budgetAmount! > 0 &&
            item.periodSpent != null) ...[
          const SizedBox(height: 10),
          _ReceiptBudget(item: item),
        ],
        if (item.type.isDebt && item.balanceAfter != null) ...[
          const SizedBox(height: 8),
          _balanceLine(context),
        ],
      ],
    );
  }

  Widget _balanceLine(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final balance = item.balanceAfter!;
    final label = s.debtRemainingLabel(formatRupiah(balance));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.sandSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 14,
            color: palette.amberInk,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.amberInk,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettleRemainingButton extends StatelessWidget {
  final ExpenseDebtStatus status;
  const _SettleRemainingButton({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final tS = context.tS;
    final palette = context.hum;
    final label = status.direction == DebtKeys.iOwe
        ? tS.settleRemainingIOwe
        : tS.settleRemainingOwedToMe;
    return HumPressable(
      onTap: () {
        unawaited(showQuickSettleSheet(context, debtId: status.debtId));
      },
      fill: palette.pear,
      edgeColor: palette.pearDeep,
      borderRadius: BorderRadius.circular(999),
      edgeHeight: 2.5,
      grain: 0.8,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      semanticLabel: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.payments_outlined, size: 14, color: palette.ink),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptBudget extends StatelessWidget {
  final ReceiptItem item;
  const _ReceiptBudget({required this.item});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final spent = item.periodSpent!;
    final budget = item.budgetAmount!;
    final ratio = spent / budget;
    final over = spent > budget;
    final statusColor = budgetStatusColor(ratio, palette);
    final statusText = over
        ? s.groupOver(formatRupiah(spent - budget))
        : s.groupRemaining(formatRupiah(budget - spent));
    final periodLabel = item.periodStart != null && item.periodEnd != null
        ? formatPeriodLabel(item.periodStart!, item.periodEnd!, locale)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${formatRupiahCompact(spent)} / ${formatRupiahCompact(budget)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: palette.ink2,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              statusText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        BudgetBar(ratio: ratio, height: 6),
        if (periodLabel != null) ...[
          const SizedBox(height: 4),
          Text(
            periodLabel,
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
          ),
        ],
      ],
    );
  }
}

class _ReceiptIcon extends StatelessWidget {
  final ReceiptItem item;
  const _ReceiptIcon({required this.item});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    if (item.type.isExpense) {
      return GroupMark(
        name: item.groupName ?? '?',
        iconKey: item.groupIconKey,
        size: 38,
      );
    }
    final income = item.type.isIncome;
    final fill = income ? palette.mintSoft : palette.sandSoft;
    final fg = income ? palette.mintDeep : palette.amberInk;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        boxShadow: [
          BoxShadow(
            color: palette.edge,
            offset: const Offset(0, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: PaperSurface(
        color: fill,
        borderRadius: BorderRadius.circular(11),
        child: Center(
          child: Text(
            income ? '+' : 'Rp',
            style: TextStyle(
              fontFamily: 'Chillax',
              fontWeight: FontWeight.w600,
              fontSize: income ? 22 : 15,
              height: 1.0,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// A plain buddy bubble kept for future system text messages.
class BuddyTextBubble extends StatelessWidget {
  final String text;
  const BuddyTextBubble({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      borderRadius: BorderRadius.circular(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
  }
}
