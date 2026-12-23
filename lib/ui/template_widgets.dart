import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../data/template_service.dart';
import '../domain/amount_expression.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../l10n/strings_templates.dart';
import '../state/providers.dart';
import 'amount_field.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

int _compareNullableDateDesc(DateTime? a, DateTime? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return b.compareTo(a);
}

int _compareTemplates(EntryTemplate a, EntryTemplate b) {
  final byPinned = _compareNullableDateDesc(a.pinnedAt, b.pinnedAt);
  if (byPinned != 0) return byPinned;
  final byUsed = _compareNullableDateDesc(a.lastUsedAt, b.lastUsedAt);
  if (byUsed != 0) return byUsed;
  final byCreated = b.createdAt.compareTo(a.createdAt);
  if (byCreated != 0) return byCreated;
  return a.id.compareTo(b.id);
}

List<EntryTemplate> _usableTemplates(
  List<EntryTemplate> templates,
  Set<String> activeGroupIds,
) {
  final result = <EntryTemplate>[];
  for (final template in templates) {
    final type = entryTypeFromKey(template.kind);
    if (type == EntryType.income) {
      result.add(template);
    } else if (type == EntryType.expense) {
      final groupId = template.groupId;
      if (groupId != null && activeGroupIds.contains(groupId)) {
        result.add(template);
      }
    }
  }
  result.sort(_compareTemplates);
  return result;
}

String _templateTypeLabel(BuildContext context, EntryTemplate template) {
  final type = entryTypeFromKey(template.kind);
  if (type == EntryType.income) return context.s.typeIncome;
  return context.s.typeExpense;
}

/// Compact horizontal template picker used inside the entry form. Tapping a
/// chip applies it to the form instead of saving directly.
class TemplatePickerRow extends ConsumerWidget {
  final ValueChanged<EntryTemplate> onSelected;

  const TemplatePickerRow({super.key, required this.onSelected});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.hum;
    final tS = context.tS;
    final templates =
        ref.watch(entryTemplatesProvider).valueOrNull ??
        const <EntryTemplate>[];
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    if (templates.isEmpty) return const SizedBox.shrink();
    final activeIds = {
      for (final group in groups)
        if (group.archivedAt == null) group.id,
    };
    final usable = _usableTemplates(templates, activeIds);
    if (usable.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tS.templates,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontSize: 14, color: palette.ink2),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < usable.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  _TemplateChip(
                    buttonKey: Key('form_template_chip_${usable[i].id}'),
                    template: usable[i],
                    onTap: () => onSelected(usable[i]),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One-tap template chips pinned above the Chat composer. Saving from a chip
/// creates the ledger entry and chat receipt via [TemplateService].
class TemplateChipsRow extends ConsumerStatefulWidget {
  const TemplateChipsRow({super.key});

  @override
  ConsumerState<TemplateChipsRow> createState() => _TemplateChipsRowState();
}

class _TemplateChipsRowState extends ConsumerState<TemplateChipsRow> {
  String? _busyId;

  Future<void> _undo(LedgerService ledger, String entryId) async {
    try {
      await ledger.deleteLedgerEntry(entryId);
    } catch (_) {
      // Best-effort undo; streams update the receipt if it succeeds.
    }
  }

  Future<void> _save(EntryTemplate template) async {
    if (_busyId != null) return;
    setState(() => _busyId = template.id);
    final ledger = ref.read(ledgerServiceProvider);
    final service = TemplateService(ref.read(databaseProvider), ledger);
    try {
      final receipt = await service.saveFromTemplate(template.id);
      if (!mounted) return;
      setState(() => _busyId = null);
      final entryId = receipt.entryId;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(context.tS.templateSaved),
              action: entryId == null
                  ? null
                  : SnackBarAction(
                      label: context.tS.undo,
                      textColor: context.hum.pear,
                      onPressed: () {
                        unawaited(_undo(ledger, entryId));
                      },
                    ),
            ),
          );
      }
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() => _busyId = null);
      showAppSnack(
        context,
        context.tS.templateErrorMessage(
          error.code,
          error.detail,
          context.s.ledgerError(error.code, error.detail),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busyId = null);
      showAppSnack(context, context.s.genericError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final templates =
        ref.watch(entryTemplatesProvider).valueOrNull ??
        const <EntryTemplate>[];
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final activeIds = {
      for (final group in groups)
        if (group.archivedAt == null) group.id,
    };
    final usable = _usableTemplates(templates, activeIds);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final template in usable) ...[
              _TemplateChip(
                buttonKey: Key('template_chip_${template.id}'),
                template: template,
                busy: _busyId == template.id,
                disabled: _busyId != null,
                onTap: () => _save(template),
                onLongPress: () => showTemplateManagerSheet(context),
              ),
              const SizedBox(width: 8),
            ],
            _ManageTemplateChip(
              key: const Key('template_manage_button'),
              onTap: () => showTemplateManagerSheet(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _TemplateChip extends StatelessWidget {
  final Key? buttonKey;
  final EntryTemplate template;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool busy;
  final bool disabled;

  const _TemplateChip({
    this.buttonKey,
    required this.template,
    required this.onTap,
    this.onLongPress,
    this.busy = false,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final content = HumPressable(
      key: buttonKey,
      onTap: disabled || busy ? null : onTap,
      fill: palette.card,
      edgeColor: palette.edge,
      borderRadius: BorderRadius.circular(999),
      edgeHeight: 2.5,
      grain: 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      semanticLabel: template.label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy) ...[
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.ink,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (template.pinnedAt != null) ...[
            Icon(Icons.push_pin_rounded, size: 12, color: palette.ink2),
            const SizedBox(width: 4),
          ],
          Text(
            template.label,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.ink,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            formatRupiahCompact(template.amount),
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
    if (onLongPress == null) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: disabled ? null : onLongPress,
      child: content,
    );
  }
}

class _ManageTemplateChip extends StatelessWidget {
  final VoidCallback onTap;

  const _ManageTemplateChip({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final tS = context.tS;
    return HumPressable(
      onTap: onTap,
      fill: palette.paper2,
      edgeColor: palette.edge,
      borderRadius: BorderRadius.circular(999),
      edgeHeight: 2.5,
      grain: 0.4,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      semanticLabel: tS.managerTitle,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.tune_rounded, size: 14, color: palette.ink2),
          const SizedBox(width: 5),
          Text(
            tS.manage,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.ink2,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showTemplateManagerSheet(BuildContext context) {
  return showAppSheet<void>(
    context: context,
    builder: (_) => const _TemplateManagerSheet(),
  );
}

class _TemplateManagerSheet extends ConsumerStatefulWidget {
  const _TemplateManagerSheet();

  @override
  ConsumerState<_TemplateManagerSheet> createState() =>
      _TemplateManagerSheetState();
}

class _TemplateManagerSheetState extends ConsumerState<_TemplateManagerSheet> {
  bool _busy = false;
  String? _error;

  TemplateService _service() => TemplateService(
    ref.read(databaseProvider),
    ref.read(ledgerServiceProvider),
  );

  String _messageFor(LedgerException error) => context.tS.templateErrorMessage(
    error.code,
    error.detail,
    context.s.ledgerError(error.code, error.detail),
  );

  Future<void> _togglePin(EntryTemplate template) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service().setPinned(template.id, template.pinnedAt == null);
      if (!mounted) return;
      setState(() => _busy = false);
    } on LedgerException catch (error) {
      if (!mounted) return;
      final message = _messageFor(error);
      setState(() {
        _busy = false;
        _error = message;
      });
      showAppSnack(context, message);
    } catch (_) {
      if (!mounted) return;
      final message = context.s.genericError;
      setState(() {
        _busy = false;
        _error = message;
      });
      showAppSnack(context, message);
    }
  }

  Future<void> _delete(EntryTemplate template) async {
    if (_busy) return;
    final s = context.s;
    final tS = context.tS;
    final ok = await showConfirmDialog(
      context,
      title: tS.deleteTemplateTitle,
      body: tS.deleteTemplateBody(template.label),
      confirmLabel: s.delete,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service().deleteTemplate(template.id);
      if (!mounted) return;
      setState(() => _busy = false);
    } on LedgerException catch (error) {
      if (!mounted) return;
      final message = _messageFor(error);
      setState(() {
        _busy = false;
        _error = message;
      });
      showAppSnack(context, message);
    } catch (_) {
      if (!mounted) return;
      final message = context.s.genericError;
      setState(() {
        _busy = false;
        _error = message;
      });
      showAppSnack(context, message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final tS = context.tS;
    final templates =
        (ref.watch(entryTemplatesProvider).valueOrNull ??
                const <EntryTemplate>[])
            .toList()
          ..sort(_compareTemplates);
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final groupsById = {for (final group in groups) group.id: group};

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: tS.managerTitle, subtitle: tS.managerSubtitle),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error != null) ...[
                    _ErrorBox(message: _error!),
                    const SizedBox(height: 12),
                  ],
                  if (templates.isEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: palette.paper2,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tS.emptyTemplates,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tS.emptyTemplatesBody,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    for (final template in templates) ...[
                      _TemplateManagerRow(
                        template: template,
                        group: groupsById[template.groupId],
                        busy: _busy,
                        onTogglePin: () => _togglePin(template),
                        onEdit: () => showTemplateEditorSheet(
                          context,
                          template: template,
                        ),
                        onDelete: () => _delete(template),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 6),
                  ],
                  HumPressButton(
                    key: const Key('template_add_button'),
                    label: tS.addTemplate,
                    icon: Icons.add_rounded,
                    onPressed: _busy
                        ? null
                        : () => showTemplateEditorSheet(context),
                    expand: true,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TemplateManagerRow extends StatelessWidget {
  final EntryTemplate template;
  final ExpenseGroup? group;
  final bool busy;
  final VoidCallback onTogglePin;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _TemplateManagerRow({
    required this.template,
    required this.group,
    required this.busy,
    required this.onTogglePin,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final s = context.s;
    final tS = context.tS;
    final theme = Theme.of(context);
    final type = entryTypeFromKey(template.kind);
    final isExpense = type != EntryType.income;
    final pinned = template.pinnedAt != null;
    final groupArchived = group != null && group!.archivedAt != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TemplateLeadingMark(group: group, isIncome: !isExpense),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Pill(
                          label: _templateTypeLabel(context, template),
                          foreground: isExpense
                              ? palette.ink2
                              : palette.mintDeep,
                          background: isExpense
                              ? palette.paper2
                              : palette.mintSoft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                        ),
                        if (isExpense)
                          group == null
                              ? Text(
                                  tS.groupUnavailable,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: palette.danger,
                                  ),
                                )
                              : Text(
                                  group!.name,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: palette.ink2,
                                  ),
                                ),
                        if (groupArchived)
                          Pill(
                            label: s.groupArchived,
                            foreground: palette.danger,
                            background: palette.dangerSoft,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                          ),
                        Text(
                          formatRupiahCompact(template.amount),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.ink2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    if (template.note.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        template.note.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              Tooltip(
                message: pinned ? tS.unpinTooltip : tS.pinTooltip,
                child: HumPressable(
                  key: Key('template_pin_${template.id}'),
                  onTap: busy ? null : onTogglePin,
                  fill: pinned ? palette.pear : palette.paper2,
                  edgeColor: pinned ? palette.pearDeep : palette.edge,
                  borderRadius: BorderRadius.circular(999),
                  edgeHeight: 2,
                  grain: pinned ? 0.8 : 0.4,
                  padding: EdgeInsets.zero,
                  semanticLabel: pinned ? tS.unpinTooltip : tS.pinTooltip,
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: Icon(
                      pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                      size: 17,
                      color: palette.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                key: Key('template_edit_${template.id}'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: palette.blue,
                ),
                onPressed: busy ? null : onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(s.edit),
              ),
              TextButton.icon(
                key: Key('template_delete_${template.id}'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: palette.danger,
                ),
                onPressed: busy ? null : onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(s.delete),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TemplateLeadingMark extends StatelessWidget {
  final ExpenseGroup? group;
  final bool isIncome;

  const _TemplateLeadingMark({required this.group, required this.isIncome});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    if (isIncome) {
      return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: palette.mintSoft,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: palette.edge,
              offset: const Offset(0, 2),
              blurRadius: 0,
            ),
          ],
        ),
        child: Center(
          child: Text(
            '+',
            style: TextStyle(
              fontFamily: 'Chillax',
              fontWeight: FontWeight.w600,
              fontSize: 22,
              height: 1.0,
              color: palette.mintDeep,
            ),
          ),
        ),
      );
    }
    return GroupMark(
      name: group?.name ?? '?',
      colorValue: group?.colorValue,
      iconKey: group?.iconKey,
      size: 36,
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;

  const _ErrorBox({required this.message});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.dangerSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 17, color: palette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool?> showTemplateEditorSheet(
  BuildContext context, {
  EntryTemplate? template,
}) {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => _TemplateEditorSheet(template: template),
  );
}

class _TemplateEditorSheet extends ConsumerStatefulWidget {
  final EntryTemplate? template;

  const _TemplateEditorSheet({this.template});

  @override
  ConsumerState<_TemplateEditorSheet> createState() =>
      _TemplateEditorSheetState();
}

class _TemplateEditorSheetState extends ConsumerState<_TemplateEditorSheet> {
  late final TextEditingController _labelController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late EntryType _type;
  String? _groupId;
  late bool _pinned;
  String? _error;
  bool _busy = false;

  bool get _isEditing => widget.template != null;

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    _labelController = TextEditingController(text: template?.label ?? '');
    _amountController = TextEditingController(
      text: template != null && template.amount > 0
          ? template.amount.toString()
          : '',
    );
    _noteController = TextEditingController(text: template?.note ?? '');
    final parsedType = entryTypeFromKey(template?.kind);
    _type = parsedType == EntryType.income
        ? EntryType.income
        : EntryType.expense;
    _groupId = template?.groupId;
    _pinned = template?.pinnedAt != null;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  List<ExpenseGroup> _activeGroups(List<ExpenseGroup> groups) {
    return groups.where((group) => group.archivedAt == null).toList()
      ..sort((a, b) => b.sortOrder.compareTo(a.sortOrder));
  }

  String? _effectiveGroupId(List<ExpenseGroup> groups) {
    if (_groupId != null) return _groupId;
    final active = _activeGroups(groups);
    return active.isEmpty ? null : active.first.id;
  }

  Future<void> _pickGroup() async {
    final groups =
        ref.read(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final selectedId = _effectiveGroupId(groups);
    final pickable = <ExpenseGroup>[
      ..._activeGroups(groups),
      for (final group in groups)
        if (group.id == selectedId && group.archivedAt != null) group,
    ];
    if (pickable.isEmpty) {
      showAppSnack(context, context.s.groupEmptyBody);
      return;
    }
    final picked = await showGroupPickerSheet(
      context,
      groups: pickable,
      selectedId: selectedId,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _groupId = picked;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = context.s;
    final tS = context.tS;
    final label = _labelController.text.trim();
    if (label.isEmpty) {
      setState(
        () => _error = tS.templateErrorMessage(
          'templateLabelRequired',
          null,
          s.ledgerError('templateLabelRequired', null),
        ),
      );
      return;
    }
    final trimmedAmount = _amountController.text.trim();
    final amount = evaluateAmountExpression(trimmedAmount);
    if (amount == null) {
      final code = trimmedAmount.isEmpty
          ? null
          : validateAmountExpression(trimmedAmount);
      setState(() {
        _error = code == null
            ? s.formAmountRequired
            : tS.amountExpressionError(code);
      });
      return;
    }
    final groups =
        ref.read(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final groupId = _type.isExpense ? _effectiveGroupId(groups) : null;
    if (_type.isExpense && groupId == null) {
      setState(() => _error = s.formGroupRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final service = TemplateService(
      ref.read(databaseProvider),
      ref.read(ledgerServiceProvider),
    );
    try {
      if (_isEditing) {
        await service.updateTemplate(
          widget.template!.id,
          label: label,
          type: _type,
          amount: amount,
          groupId: _type.isExpense ? groupId : null,
          note: _noteController.text.trim(),
          pin: _pinned,
        );
      } else {
        await service.createTemplate(
          label: label,
          type: _type,
          amount: amount,
          groupId: _type.isExpense ? groupId : null,
          note: _noteController.text.trim(),
          pin: _pinned,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = tS.templateErrorMessage(
          error.code,
          error.detail,
          s.ledgerError(error.code, error.detail),
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = s.genericError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final s = context.s;
    final tS = context.tS;
    final theme = Theme.of(context);
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final effectiveGroupId = _effectiveGroupId(groups);
    ExpenseGroup? selectedGroup;
    for (final group in groups) {
      if (group.id == effectiveGroupId) {
        selectedGroup = group;
        break;
      }
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _isEditing ? tS.editorEditTitle : tS.editorNewTitle,
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _EditorLabel(tS.templateLabelLabel),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('template_editor_label'),
                    controller: _labelController,
                    maxLength: TemplateService.maxLabelLength,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: tS.templateLabelHint,
                      counterText: '',
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 18),
                  _EditorLabel(s.formTypeLabel),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      HumSelectPill(
                        key: const Key('template_editor_type_expense'),
                        label: s.typeExpense,
                        selected: _type == EntryType.expense,
                        onTap: () => setState(() {
                          _type = EntryType.expense;
                          _error = null;
                        }),
                      ),
                      HumSelectPill(
                        key: const Key('template_editor_type_income'),
                        label: s.typeIncome,
                        selected: _type == EntryType.income,
                        onTap: () => setState(() {
                          _type = EntryType.income;
                          _error = null;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _EditorLabel(s.formAmountLabel),
                  const SizedBox(height: 8),
                  AmountExpressionField(
                    key: const Key('template_editor_amount'),
                    controller: _amountController,
                    hint: tS.amountFieldHint,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  if (_type.isExpense) ...[
                    const SizedBox(height: 18),
                    _EditorLabel(s.formGroupLabel),
                    const SizedBox(height: 8),
                    _GroupPicker(
                      pickerKey: const Key('template_editor_group'),
                      onTap: _pickGroup,
                      selectedGroup: selectedGroup,
                      text: selectedGroup?.name ?? s.formSelectGroup,
                    ),
                    if (selectedGroup != null &&
                        selectedGroup.archivedAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        tS.groupArchivedHint,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.danger,
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 18),
                  _EditorLabel(s.formNoteLabel),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('template_editor_note'),
                    controller: _noteController,
                    maxLength: 200,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: tS.templateNoteHint,
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 14),
                  _ToggleRow(
                    toggleKey: const Key('template_editor_pin'),
                    value: _pinned,
                    label: tS.pinTemplate,
                    helper: tS.pinTemplateHint,
                    onTap: _busy
                        ? null
                        : () => setState(() {
                            _pinned = !_pinned;
                            _error = null;
                          }),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _ErrorBox(message: _error!),
                  ],
                  const SizedBox(height: 22),
                  HumPressButton(
                    key: const Key('template_editor_save'),
                    label: _isEditing ? s.save : tS.saveTemplate,
                    icon: Icons.check_rounded,
                    loading: _busy,
                    onPressed: _busy ? null : _submit,
                    expand: true,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorLabel extends StatelessWidget {
  final String text;

  const _EditorLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontSize: 14, color: palette.ink2),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final Key? toggleKey;
  final bool value;
  final String label;
  final String? helper;
  final VoidCallback? onTap;

  const _ToggleRow({
    this.toggleKey,
    required this.value,
    required this.label,
    this.helper,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          key: toggleKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(
                  value
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  size: 22,
                  color: onTap == null
                      ? palette.muted
                      : value
                      ? palette.ink
                      : palette.ink2,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14,
                      color: palette.ink2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (helper != null)
          Padding(
            padding: const EdgeInsets.only(left: 31, bottom: 2),
            child: Text(helper!, style: theme.textTheme.bodySmall),
          ),
      ],
    );
  }
}

class _GroupPicker extends StatelessWidget {
  final Key? pickerKey;
  final VoidCallback onTap;
  final ExpenseGroup? selectedGroup;
  final String text;

  const _GroupPicker({
    this.pickerKey,
    required this.onTap,
    required this.selectedGroup,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final selected = selectedGroup;
    return HumPressable(
      key: pickerKey,
      onTap: onTap,
      fill: palette.card,
      edgeColor: palette.edge,
      borderRadius: BorderRadius.circular(14),
      edgeHeight: 3,
      grain: 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          if (selected != null) ...[
            GroupMark(
              name: selected.name,
              colorValue: selected.colorValue,
              iconKey: selected.iconKey,
              size: 30,
            ),
            const SizedBox(width: 10),
          ] else ...[
            Icon(Icons.folder_outlined, size: 19, color: palette.muted),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Chillax',
                fontSize: 15,
                fontWeight: selected == null
                    ? FontWeight.w500
                    : FontWeight.w600,
                color: selected == null ? palette.muted : palette.ink,
              ),
            ),
          ),
          Icon(Icons.expand_more_rounded, color: palette.muted, size: 20),
        ],
      ),
    );
  }
}
