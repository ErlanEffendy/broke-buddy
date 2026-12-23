import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/attachment_processor.dart';
import '../data/attachment_store.dart';
import '../data/database.dart';
import '../data/template_service.dart';
import '../domain/amount_expression.dart';
import '../domain/models.dart';
import '../domain/period_math.dart';
import '../l10n/strings.dart';
import '../l10n/strings_templates.dart';
import '../state/providers.dart';
import 'amount_field.dart';
import 'attachment_view.dart';
import 'expense_debt.dart';
import 'hum.dart';
import 'template_widgets.dart';
import 'theme.dart';
import 'widgets.dart';

class EntryFormResult {
  final EntryDraft? draft;
  final bool addAnother;
  final bool delete;

  const EntryFormResult._({
    this.draft,
    this.addAnother = false,
    this.delete = false,
  });

  factory EntryFormResult.save(EntryDraft draft, {bool addAnother = false}) =>
      EntryFormResult._(draft: draft, addAnother: addAnother);

  factory EntryFormResult.delete() => const EntryFormResult._(delete: true);
}

Future<EntryFormResult?> showEntryFormSheet(
  BuildContext context, {
  EntryDraft? initialDraft,
  EntryType initialType = EntryType.expense,
  String? initialGroupId,
  String? initialOccurredOn,
  String? initialPersonName,
  List<AttachmentInfo> initialAttachments = const [],
  bool lockType = false,
  bool debtOnly = false,
  bool allowAddAnother = false,
  bool allowDelete = false,
  String? sheetTitle,
}) {
  return showAppSheet<EntryFormResult>(
    context: context,
    builder: (_) => EntryFormSheet(
      initialDraft: initialDraft,
      initialType: initialType,
      initialGroupId: initialGroupId,
      initialOccurredOn: initialOccurredOn,
      initialPersonName: initialPersonName,
      initialAttachments: initialAttachments,
      lockType: lockType,
      debtOnly: debtOnly,
      allowAddAnother: allowAddAnother,
      allowDelete: allowDelete,
      sheetTitle: sheetTitle,
    ),
  );
}

class EntryFormSheet extends ConsumerStatefulWidget {
  final EntryDraft? initialDraft;
  final EntryType initialType;
  final String? initialGroupId;
  final String? initialOccurredOn;
  final String? initialPersonName;
  final List<AttachmentInfo> initialAttachments;
  final bool lockType;
  final bool debtOnly;
  final bool allowAddAnother;
  final bool allowDelete;
  final String? sheetTitle;

  const EntryFormSheet({
    super.key,
    this.initialDraft,
    this.initialType = EntryType.expense,
    this.initialGroupId,
    this.initialOccurredOn,
    this.initialPersonName,
    this.initialAttachments = const [],
    this.lockType = false,
    this.debtOnly = false,
    this.allowAddAnother = false,
    this.allowDelete = false,
    this.sheetTitle,
  });

  @override
  ConsumerState<EntryFormSheet> createState() => _EntryFormSheetState();
}

class _EntryFormSheetState extends ConsumerState<EntryFormSheet> {
  late EntryType _type;
  late String _occurredOn;
  String? _groupId;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late final TextEditingController _personController;
  late final TextEditingController _templateLabelController;
  String? _debtDirection;
  List<AttachmentInfo> _attachments = const [];
  final Set<String> _pickedPaths = {};
  late final AttachmentStore _attachmentStore;
  bool _pickingAttachment = false;
  bool _submitted = false;
  List<DraftIssue> _issues = const [];
  bool _busy = false;
  bool _saveAsTemplate = false;
  bool _templateLabelEdited = false;
  String? _templateLabelError;
  String? _templateError;

  @override
  void initState() {
    super.initState();
    final draft = widget.initialDraft;
    final service = ref.read(ledgerServiceProvider);
    _attachmentStore = ref.read(attachmentStoreProvider);
    _type = draft?.type ?? widget.initialType;
    _occurredOn =
        draft?.occurredOn ?? widget.initialOccurredOn ?? service.todayKey;
    _groupId = draft?.groupId ?? widget.initialGroupId;
    _debtDirection = draft != null && draft.hasDebtLink
        ? draft.debtDirection
        : null;
    _attachments = List.of(
      draft != null && draft.attachments.isNotEmpty
          ? draft.attachments
          : widget.initialAttachments,
    );
    if (draft == null) {
      _pickedPaths.addAll(_attachments.map((a) => a.relativePath));
    }
    _amountController = TextEditingController(
      text: draft != null && draft.amount > 0 ? draft.amount.toString() : '',
    );
    _noteController = TextEditingController(text: draft?.note ?? '');
    _personController = TextEditingController(
      text: draft?.personName ?? widget.initialPersonName ?? '',
    );
    _templateLabelController = TextEditingController();
  }

  @override
  void dispose() {
    final keep = _submitted
        ? {for (final attachment in _attachments) attachment.relativePath}
        : const <String>{};
    final orphaned = _pickedPaths
        .where((path) => !keep.contains(path))
        .toList();
    if (orphaned.isNotEmpty) {
      unawaited(_attachmentStore.deleteAll(orphaned));
    }
    _amountController.dispose();
    _noteController.dispose();
    _personController.dispose();
    _templateLabelController.dispose();
    super.dispose();
  }

  bool get _canSaveAsTemplate =>
      (_type.isExpense && _debtDirection == null) || _type.isIncome;

  void _applyTemplate(EntryTemplate template) {
    final type = entryTypeFromKey(template.kind);
    if (type == null || type.isDebt) return;
    final groups =
        ref.read(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    if (type.isExpense) {
      final group = _findGroup(groups, template.groupId);
      if (group == null || group.archivedAt != null) return;
    }
    setState(() {
      _type = type;
      _amountController.text = template.amount.toString();
      _noteController.text = template.note;
      _groupId = type.isExpense ? template.groupId : null;
      _debtDirection = null;
      _issues = const [];
      _templateError = null;
      _templateLabelError = null;
      if (_saveAsTemplate &&
          !_templateLabelEdited &&
          _templateLabelController.text.trim().isEmpty) {
        _templateLabelController.text = _noteController.text.trim();
      }
    });
  }

  void _toggleSaveAsTemplate(bool value) {
    setState(() {
      _saveAsTemplate = value;
      _templateError = null;
      _templateLabelError = null;
      if (value && _templateLabelController.text.trim().isEmpty) {
        _templateLabelController.text = _noteController.text.trim();
        _templateLabelEdited = false;
      }
    });
  }

  Future<void> _pickAttachment({required bool imageOnly}) async {
    if (_pickingAttachment || _busy) return;
    if (_attachments.length >= maxAttachmentsPerEntry) {
      showAppSnack(context, context.s.formAttachmentLimit);
      return;
    }
    setState(() => _pickingAttachment = true);
    try {
      final picked = await pickAttachment(
        _attachmentStore,
        imageOnly: imageOnly,
      );
      if (!mounted) return;
      setState(() {
        _pickingAttachment = false;
        if (picked != null && _attachments.length < maxAttachmentsPerEntry) {
          _attachments = [..._attachments, picked];
          _pickedPaths.add(picked.relativePath);
          _issues = const [];
        }
      });
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() => _pickingAttachment = false);
      showAppSnack(context, context.s.ledgerError(error.code, error.detail));
    } catch (_) {
      if (!mounted) return;
      setState(() => _pickingAttachment = false);
      showAppSnack(context, context.s.genericError);
    }
  }

  void _clearIssues() {
    if (_issues.isNotEmpty) setState(() => _issues = const []);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDateKey(_occurredOn),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _occurredOn = dateKey(picked);
      _issues = const [];
    });
  }

  Future<void> _pickGroup() async {
    final groups =
        (ref.read(groupsProvider).valueOrNull ?? const <ExpenseGroup>[])
            .where((g) => g.archivedAt == null || g.id == _groupId)
            .toList();
    if (groups.isEmpty) {
      showAppSnack(context, context.s.groupEmptyBody);
      return;
    }
    final picked = await showGroupPickerSheet(
      context,
      groups: groups,
      selectedId: _groupId,
    );
    if (picked == null) return;
    setState(() {
      _groupId = picked;
      _issues = const [];
    });
  }

  EntryDraft _buildDraft(int amount) {
    final draft = widget.initialDraft;
    final linkedDebt = _type.isExpense ? _debtDirection : null;
    return EntryDraft(
      id: draft?.id ?? const Uuid().v4(),
      type: _type,
      amount: amount,
      occurredOn: _occurredOn,
      groupId: _type.isExpense ? _groupId : null,
      note: _noteController.text.trim(),
      personName: _type.isDebt || linkedDebt != null
          ? _personController.text.trim()
          : null,
      debtDirection: linkedDebt,
      attachments: _type.isExpense ? List.unmodifiable(_attachments) : const [],
      source: draft?.source ?? 'form',
    );
  }

  Future<void> _submit({bool addAnother = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _templateError = null;
      _templateLabelError = null;
    });
    final parsed = evaluateAmountExpression(_amountController.text);
    final draft = _buildDraft(parsed ?? 0);
    final validated = await ref
        .read(ledgerServiceProvider)
        .validateDraft(draft);
    if (!mounted) return;
    if (!validated.isValid) {
      setState(() {
        _issues = validated.issues;
        _busy = false;
      });
      return;
    }
    if (_saveAsTemplate && _canSaveAsTemplate) {
      final label = _templateLabelController.text.trim();
      if (label.isEmpty) {
        final message = context.tS.templateErrorMessage(
          'templateLabelRequired',
          null,
          context.s.ledgerError('templateLabelRequired', null),
        );
        setState(() {
          _busy = false;
          _templateLabelError = message;
          _templateError = message;
        });
        showAppSnack(context, message);
        return;
      }
      try {
        await TemplateService(
          ref.read(databaseProvider),
          ref.read(ledgerServiceProvider),
        ).createTemplate(
          label: label,
          type: _type,
          amount: parsed ?? 0,
          groupId: _type.isExpense ? _groupId : null,
          note: _noteController.text.trim(),
          pin: false,
        );
      } on LedgerException catch (error) {
        if (!mounted) return;
        final message = context.tS.templateErrorMessage(
          error.code,
          error.detail,
          context.s.ledgerError(error.code, error.detail),
        );
        setState(() {
          _busy = false;
          _templateError = message;
        });
        showAppSnack(context, message);
        return;
      } catch (_) {
        if (!mounted) return;
        final message = context.s.genericError;
        setState(() {
          _busy = false;
          _templateError = message;
        });
        showAppSnack(context, message);
        return;
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _submitted = true;
    Navigator.of(context).pop(
      EntryFormResult.save(
        draft.copyWith(amount: parsed ?? 0),
        addAnother: addAnother,
      ),
    );
  }

  Future<void> _requestDelete() async {
    final s = context.s;
    final ok = await showConfirmDialog(
      context,
      title: s.formDeleteConfirmTitle,
      body: s.formDeleteConfirmBody,
      confirmLabel: s.delete,
      destructive: true,
    );
    if (ok == true && mounted) {
      _submitted = true;
      Navigator.of(context).pop(EntryFormResult.delete());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final tS = context.tS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final periods =
        ref.watch(periodsProvider).valueOrNull ?? const <GroupPeriod>[];
    final people = ref.watch(peopleProvider).valueOrNull ?? const <Person>[];
    final debtStatuses = watchExpenseDebtStatuses(ref);
    final existingStatus = widget.initialDraft == null
        ? null
        : debtStatuses[widget.initialDraft!.id];
    final debtLocked = existingStatus != null && existingStatus.paid > 0;

    final selectedGroup = _findGroup(groups, _groupId);
    final amountPreview = evaluateAmountExpression(_amountController.text);

    String? periodLine;
    bool periodMissing = false;
    if (_type.isExpense && selectedGroup != null) {
      final covering = _coveringPeriod(periods, selectedGroup, _occurredOn);
      if (covering != null) {
        periodLine = s.periodHint(
          formatPeriodLabel(covering.startDate, covering.endDate, locale),
        );
      } else if (selectedGroup.scheduleType == 'monthly') {
        final anchorKey = selectedGroup.cycleStartDate;
        final range = anchorKey != null && isDateKeyValid(anchorKey)
            ? monthlyCycleRange(
                parseDateKey(_occurredOn),
                parseDateKey(anchorKey),
              )
            : null;
        if (range != null) {
          periodLine = s.periodHint(
            formatPeriodLabel(range.startKey, range.endKey, locale),
          );
        } else {
          periodMissing = true;
        }
      } else {
        periodMissing = true;
      }
    }

    final title =
        widget.sheetTitle ??
        (widget.initialDraft == null ? s.formNewTitle : s.formEditTitle);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: title),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.initialDraft == null &&
                    !widget.debtOnly &&
                    !widget.lockType)
                  TemplatePickerRow(onSelected: _applyTemplate),
                if (!widget.debtOnly) ...[
                  _FieldLabel(s.formTypeLabel),
                  const SizedBox(height: 8),
                  if (widget.lockType)
                    Wrap(
                      children: [
                        Pill(
                          label: s.entryTypeLabel(_type.key),
                          foreground: palette.paper,
                          background: palette.ink,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                        ),
                      ],
                    )
                  else
                    _MainTypeSelector(
                      type: _type,
                      onChanged: (type) {
                        setState(() {
                          _type = type;
                          if (!type.isExpense) _debtDirection = null;
                          _issues = const [];
                          _templateError = null;
                          _templateLabelError = null;
                        });
                      },
                    ),
                ],
                if (!widget.lockType && _type.isDebt) ...[
                  if (!widget.debtOnly) const SizedBox(height: 16),
                  _FieldLabel(s.formDebtKindLabel),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final type in const [
                        EntryType.debtBorrow,
                        EntryType.debtRepay,
                        EntryType.debtLend,
                        EntryType.debtCollect,
                      ])
                        HumSelectPill(
                          label: s.entryTypeLabel(type.key),
                          selected: _type == type,
                          onTap: () => setState(() {
                            _type = type;
                            _issues = const [];
                          }),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                _FieldLabel(s.formAmountLabel),
                const SizedBox(height: 8),
                AmountExpressionField(
                  key: const Key('entry_amount'),
                  controller: _amountController,
                  enabled: !debtLocked,
                  autofocus: widget.initialDraft == null,
                  hint: tS.amountFieldHint,
                  onChanged: (_) => setState(() {
                    _issues = const [];
                  }),
                ),
                if (amountPreview != null &&
                    amountPreview > 0 &&
                    !amountExpressionHasOperator(_amountController.text))
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 4),
                    child: Text(
                      formatRupiah(amountPreview),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.mintDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (_type.isExpense) ...[
                  const SizedBox(height: 18),
                  _FieldLabel(s.formGroupLabel),
                  const SizedBox(height: 8),
                  _PickerField(
                    key: const Key('entry_group_picker'),
                    onTap: _pickGroup,
                    icon: selectedGroup == null ? Icons.folder_outlined : null,
                    leading: selectedGroup == null
                        ? null
                        : GroupMark(
                            name: selectedGroup.name,
                            colorValue: selectedGroup.colorValue,
                            iconKey: selectedGroup.iconKey,
                            size: 30,
                          ),
                    text: selectedGroup?.name ?? s.formSelectGroup,
                    muted: selectedGroup == null,
                    trailingIcon: Icons.expand_more_rounded,
                  ),
                  if (periodLine != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, left: 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.date_range_rounded,
                            size: 15,
                            color: palette.muted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              periodLine,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (periodMissing)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, left: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 15,
                            color: palette.danger,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              s.periodMissingHint,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.danger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 18),
                  _FieldLabel(s.formDebtLinkLabel),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      HumSelectPill(
                        label: s.formDebtNone,
                        selected: _debtDirection == null,
                        onTap: debtLocked
                            ? null
                            : () => setState(() {
                                _debtDirection = null;
                                _issues = const [];
                              }),
                      ),
                      HumSelectPill(
                        label: s.formDebtIOwe,
                        selected: _debtDirection == DebtKeys.iOwe,
                        onTap: debtLocked
                            ? null
                            : () => setState(() {
                                _debtDirection = DebtKeys.iOwe;
                                _issues = const [];
                              }),
                      ),
                      HumSelectPill(
                        label: s.formDebtOwedToMe,
                        selected: _debtDirection == DebtKeys.owedToMe,
                        onTap: debtLocked
                            ? null
                            : () => setState(() {
                                _debtDirection = DebtKeys.owedToMe;
                                _issues = const [];
                              }),
                      ),
                    ],
                  ),
                  if (_debtDirection != null)
                    ..._personFields(
                      people: people,
                      enabled: !debtLocked,
                      theme: theme,
                      palette: palette,
                    ),
                  if (existingStatus != null && _debtDirection != null) ...[
                    const SizedBox(height: 12),
                    ExpenseDebtPills(status: existingStatus),
                    if (debtLocked) ...[
                      const SizedBox(height: 6),
                      Text(
                        s.formDebtLockedHint,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.amberInk,
                        ),
                      ),
                    ],
                  ],
                ],
                if (_type.isDebt)
                  ..._personFields(
                    people: people,
                    enabled: true,
                    theme: theme,
                    palette: palette,
                  ),
                if (_type.isExpense) ...[
                  const SizedBox(height: 18),
                  _FieldLabel(s.formAttachmentsLabel),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _AttachmentButton(
                        key: const Key('entry_add_photo'),
                        icon: Icons.photo_camera_outlined,
                        label: s.formAttachmentAddPhoto,
                        onTap:
                            (_busy ||
                                _pickingAttachment ||
                                _attachments.length >= maxAttachmentsPerEntry)
                            ? null
                            : () => _pickAttachment(imageOnly: true),
                      ),
                      const SizedBox(width: 8),
                      _AttachmentButton(
                        key: const Key('entry_add_file'),
                        icon: Icons.attach_file_rounded,
                        label: s.formAttachmentAddFile,
                        onTap:
                            (_busy ||
                                _pickingAttachment ||
                                _attachments.length >= maxAttachmentsPerEntry)
                            ? null
                            : () => _pickAttachment(imageOnly: false),
                      ),
                      if (_pickingAttachment) ...[
                        const SizedBox(width: 10),
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            s.formAttachmentProcessing,
                            style: theme.textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_attachments.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    AttachmentStrip(
                      attachments: _attachments,
                      onRemove: (_busy || _pickingAttachment)
                          ? null
                          : (attachment) => setState(() {
                              _attachments = _attachments
                                  .where((a) => a.id != attachment.id)
                                  .toList();
                            }),
                    ),
                  ],
                  if (_attachments.length >= maxAttachmentsPerEntry) ...[
                    const SizedBox(height: 6),
                    Text(
                      s.formAttachmentLimit,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
                const SizedBox(height: 18),
                _FieldLabel(s.formDateLabel),
                const SizedBox(height: 8),
                _PickerField(
                  onTap: debtLocked ? null : _pickDate,
                  icon: Icons.calendar_today_rounded,
                  text: formatDate(_occurredOn, locale),
                  trailingIcon: Icons.expand_more_rounded,
                ),
                const SizedBox(height: 18),
                _FieldLabel(s.formNoteLabel),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('entry_note'),
                  controller: _noteController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 200,
                  decoration: InputDecoration(
                    hintText: s.formNoteHint,
                    counterText: '',
                  ),
                  onChanged: (_) {
                    if (_saveAsTemplate &&
                        !_templateLabelEdited &&
                        _templateLabelController.text !=
                            _noteController.text.trim()) {
                      _templateLabelController.text = _noteController.text
                          .trim();
                    }
                    _clearIssues();
                  },
                ),
                if (_canSaveAsTemplate) ...[
                  const SizedBox(height: 14),
                  InkWell(
                    key: const Key('entry_save_template_toggle'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: _busy
                        ? null
                        : () => _toggleSaveAsTemplate(!_saveAsTemplate),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            _saveAsTemplate
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            size: 22,
                            color: _busy
                                ? palette.muted
                                : _saveAsTemplate
                                ? palette.ink
                                : palette.ink2,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              tS.saveAsTemplate,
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
                  if (_saveAsTemplate) ...[
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('entry_template_label'),
                      controller: _templateLabelController,
                      enabled: !_busy,
                      maxLength: TemplateService.maxLabelLength,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: tS.templateLabelLabel,
                        hintText: tS.templateLabelHint,
                        counterText: '',
                        errorText: _templateLabelError,
                      ),
                      onChanged: (_) => setState(() {
                        _templateLabelEdited = true;
                        _templateLabelError = null;
                        _templateError = null;
                      }),
                    ),
                  ],
                  if (_templateError != null) ...[
                    const SizedBox(height: 8),
                    Row(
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
                            _templateError!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
                if (_issues.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.dangerSoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final issue in _issues)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.error_outline_rounded,
                                    size: 16,
                                    color: palette.danger,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    s.issueText(issue.code.name, issue.detail),
                                    style: theme.textTheme.bodySmall?.copyWith(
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
                  ),
                ],
                const SizedBox(height: 22),
                HumPressButton(
                  key: const Key('entry_save'),
                  label: widget.initialDraft == null ? s.formSave : s.save,
                  icon: Icons.check_rounded,
                  loading: _busy,
                  onPressed: _busy ? null : () => _submit(),
                  expand: true,
                ),
                if (widget.allowAddAnother) ...[
                  const SizedBox(height: 12),
                  HumPressButton(
                    key: const Key('entry_save_another'),
                    kind: HumButtonKind.secondary,
                    label: s.formSaveAnother,
                    icon: Icons.add_rounded,
                    onPressed: _busy ? null : () => _submit(addAnother: true),
                    expand: true,
                  ),
                ],
                if (widget.allowDelete) ...[
                  const SizedBox(height: 6),
                  Center(
                    child: TextButton.icon(
                      key: const Key('entry_delete'),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.danger,
                      ),
                      onPressed: _busy ? null : _requestDelete,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text(s.formDelete),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  ExpenseGroup? _findGroup(List<ExpenseGroup> groups, String? id) {
    if (id == null) return null;
    for (final group in groups) {
      if (group.id == id) return group;
    }
    return null;
  }

  GroupPeriod? _coveringPeriod(
    List<GroupPeriod> periods,
    ExpenseGroup group,
    String date,
  ) {
    for (final period in periods) {
      if (period.groupId == group.id &&
          keyInRange(date, period.startDate, period.endDate)) {
        return period;
      }
    }
    return null;
  }

  List<Widget> _personFields({
    required List<Person> people,
    required bool enabled,
    required ThemeData theme,
    required HumPalette palette,
  }) {
    final s = context.s;
    return [
      const SizedBox(height: 18),
      _FieldLabel(s.formPersonLabel),
      const SizedBox(height: 8),
      TextField(
        key: const Key('entry_person'),
        controller: _personController,
        enabled: enabled,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          hintText: s.formPersonHint,
          prefixIcon: const Icon(Icons.person_outline_rounded),
        ),
        onChanged: (_) => _clearIssues(),
      ),
      if (people.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(s.formKnownPeople, style: theme.textTheme.bodySmall),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final person in people)
              HumPressable(
                onTap: enabled
                    ? () {
                        _personController.text = person.name;
                        _clearIssues();
                      }
                    : null,
                fill: palette.paper2,
                edgeColor: palette.edge,
                borderRadius: BorderRadius.circular(10),
                edgeHeight: 2,
                grain: 0.4,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                child: Text(
                  person.name,
                  style: TextStyle(
                    fontFamily: 'Chillax',
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: palette.ink,
                  ),
                ),
              ),
          ],
        ),
      ],
    ];
  }
}

class _AttachmentButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _AttachmentButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return HumPressable(
      onTap: onTap,
      fill: palette.card,
      edgeColor: palette.edge,
      borderRadius: BorderRadius.circular(12),
      edgeHeight: 3,
      grain: 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: palette.ink2),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.ink2,
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontSize: 14, color: context.hum.ink2),
    );
  }
}

class _MainTypeSelector extends StatelessWidget {
  final EntryType type;
  final ValueChanged<EntryType> onChanged;

  const _MainTypeSelector({required this.type, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final selected = type.isExpense
        ? 'expense'
        : type.isIncome
        ? 'income'
        : 'debt';
    final options = [
      ('expense', s.typeExpense),
      ('income', s.typeIncome),
      ('debt', s.typeDebt),
    ];
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: HumPressable(
              onTap: () {
                final key = options[i].$1;
                if (key == selected) return;
                onChanged(
                  key == 'expense'
                      ? EntryType.expense
                      : key == 'income'
                      ? EntryType.income
                      : EntryType.debtBorrow,
                );
              },
              fill: options[i].$1 == selected ? palette.ink : palette.card,
              edgeColor: options[i].$1 == selected
                  ? palette.ink2
                  : palette.edge,
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              edgeHeight: 3,
              grain: 0.5,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Center(
                child: Text(
                  options[i].$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Chillax',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: options[i].$1 == selected
                        ? palette.paper
                        : palette.ink,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PickerField extends StatelessWidget {
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? leading;
  final String text;
  final bool muted;
  final IconData trailingIcon;

  const _PickerField({
    super.key,
    required this.onTap,
    this.icon,
    this.leading,
    required this.text,
    this.muted = false,
    this.trailingIcon = Icons.expand_more_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return HumPressable(
      onTap: onTap,
      fill: palette.card,
      edgeColor: palette.edge,
      borderRadius: BorderRadius.circular(14),
      edgeHeight: 3,
      grain: 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 10),
          ] else if (icon != null) ...[
            Icon(icon, size: 19, color: palette.muted),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Chillax',
                fontSize: 15,
                fontWeight: muted ? FontWeight.w500 : FontWeight.w600,
                color: muted ? palette.muted : palette.ink,
              ),
            ),
          ),
          Icon(trailingIcon, color: palette.muted, size: 20),
        ],
      ),
    );
  }
}
