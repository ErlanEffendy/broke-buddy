import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/models.dart';
import '../domain/parser.dart';
import '../domain/period_math.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

Future<bool?> showGroupFormSheet(
  BuildContext context, {
  ExpenseGroup? group,
  List<GroupAlias> aliases = const [],
}) {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => GroupFormSheet(group: group, aliases: aliases),
  );
}

class GroupFormSheet extends ConsumerStatefulWidget {
  final ExpenseGroup? group;
  final List<GroupAlias> aliases;

  const GroupFormSheet({super.key, this.group, this.aliases = const []});

  @override
  ConsumerState<GroupFormSheet> createState() => _GroupFormSheetState();
}

class _GroupFormSheetState extends ConsumerState<GroupFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _aliasesController;
  late final TextEditingController _budgetController;
  late int _colorValue;
  late String _scheduleType;
  late int _startDay;
  late DateTime _fixedStart;
  late DateTime _fixedEnd;
  String? _error;
  bool _busy = false;

  bool get _isEditing => widget.group != null;

  @override
  void initState() {
    super.initState();
    final group = widget.group;
    final service = ref.read(ledgerServiceProvider);
    _nameController = TextEditingController(text: group?.name ?? '');
    _budgetController = TextEditingController();
    _colorValue = humGroupStock(
      group?.name ?? '',
      group?.colorValue ?? groupColorChoices.first,
    );
    _scheduleType = group?.scheduleType ?? scheduleMonthly;
    _startDay = group?.monthlyStartDay ?? 1;

    DateTime today = dateOnly(service.now);
    _fixedStart = today;
    _fixedEnd = addDays(today, 6);
    if (group != null) {
      final existing = widget.aliases
          .where((a) =>
              a.groupId == group.id && a.alias != normalizeAlias(group.name))
          .map((a) => a.alias)
          .toList();
      _aliasesController = TextEditingController(text: existing.join(', '));
    } else {
      _aliasesController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _aliasesController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  List<String> _parsedAliases() {
    return _aliasesController.text
        .split(RegExp(r'[,\n;]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _fixedStart : _fixedEnd,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _fixedStart = picked;
        if (_fixedEnd.isBefore(_fixedStart)) _fixedEnd = _fixedStart;
      } else {
        _fixedEnd = picked;
        if (_fixedEnd.isBefore(_fixedStart)) _fixedStart = _fixedEnd;
      }
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = context.s;
    final service = ref.read(ledgerServiceProvider);
    final name = _nameController.text.trim();
    if (!_isEditing && name.isEmpty) {
      setState(() => _error = s.ledgerError('nameRequired', null));
      return;
    }
    int? budget;
    if (!_isEditing && _budgetController.text.trim().isNotEmpty) {
      budget = parseAmountInput(_budgetController.text);
      if (budget == null) {
        setState(() => _error = s.ledgerError('invalidBudget', null));
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_isEditing) {
        await service.updateGroup(
          widget.group!.id,
          name: name,
          emoji: widget.group!.emoji,
          colorValue: _colorValue,
          aliases: _parsedAliases(),
        );
      } else {
        await service.createGroup(
          name: name,
          emoji: '',
          colorValue: _colorValue,
          scheduleType: _scheduleType,
          monthlyStartDay: _startDay,
          startDate: _scheduleType == scheduleFixed ? dateKey(_fixedStart) : null,
          endDate: _scheduleType == scheduleFixed ? dateKey(_fixedEnd) : null,
          budgetAmount: budget,
          aliases: _parsedAliases(),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on LedgerException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = s.ledgerError(error.code, error.detail);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = s.genericError;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final service = ref.read(ledgerServiceProvider);
    final colors = <int>[
      ...groupColorChoices,
      if (!groupColorChoices.contains(_colorValue)) _colorValue,
    ];

    final monthlyRange = monthlyPeriodRange(service.now, _startDay);
    final monthlyLabel = formatPeriodLabel(
      monthlyRange.startKey,
      monthlyRange.endKey,
      locale,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: _isEditing ? s.groupFormEditTitle : s.groupFormNewTitle,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Label(s.groupNameLabel),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('group_name'),
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(hintText: s.groupNameHint),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
                const SizedBox(height: 18),
                _Label(s.groupColorLabel),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final color in colors)
                      InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _colorValue = color),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Color(color),
                            shape: BoxShape.circle,
                            boxShadow: const [
                              BoxShadow(
                                color: AppColors.edge,
                                offset: Offset(0, 2),
                                blurRadius: 0,
                              ),
                            ],
                            border: Border.all(
                              color: _colorValue == color
                                  ? AppColors.ink
                                  : AppColors.rule,
                              width: _colorValue == color ? 2.5 : 1,
                            ),
                          ),
                          child: _colorValue == color
                              ? const Icon(Icons.check_rounded,
                                  size: 18, color: AppColors.ink)
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _Label(s.groupAliasesLabel),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('group_aliases'),
                  controller: _aliasesController,
                  decoration: InputDecoration(hintText: s.groupAliasesHint),
                ),
                const SizedBox(height: 6),
                Text(s.groupAliasesHelper, style: theme.textTheme.bodySmall),
                const SizedBox(height: 18),
                _Label(s.groupScheduleLabel),
                const SizedBox(height: 8),
                if (_isEditing)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.paper2,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              widget.group!.scheduleType == scheduleMonthly
                                  ? Icons.event_repeat_rounded
                                  : Icons.date_range_rounded,
                              size: 18,
                              color: AppColors.ink2,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.group!.scheduleType == scheduleMonthly
                                  ? s.groupMonthlyInfo(_startDay)
                                  : s.groupFixedInfo,
                              style: theme.textTheme.titleSmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.groupScheduleLocked,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  )
                else ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      HumSelectPill(
                        label: s.groupScheduleMonthly,
                        selected: _scheduleType == scheduleMonthly,
                        onTap: () => setState(() {
                          _scheduleType = scheduleMonthly;
                          _error = null;
                        }),
                      ),
                      HumSelectPill(
                        label: s.groupScheduleFixed,
                        selected: _scheduleType == scheduleFixed,
                        onTap: () => setState(() {
                          _scheduleType = scheduleFixed;
                          _error = null;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_scheduleType == scheduleMonthly) ...[
                    _Label(s.groupStartDayLabel),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      initialValue: _startDay,
                      decoration: const InputDecoration(
                        suffixIcon: Icon(Icons.expand_more_rounded),
                      ),
                      items: [
                        for (var day = 1; day <= 28; day++)
                          DropdownMenuItem(
                            value: day,
                            child: Text('$day'),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          _startDay = value;
                          _error = null;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.groupStartDayHelper(monthlyLabel),
                      style: theme.textTheme.bodySmall,
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: _DateButton(
                            label: s.groupStartDateLabel,
                            value: formatDate(dateKey(_fixedStart), locale),
                            onTap: () => _pickDate(isStart: true),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _DateButton(
                            label: s.groupEndDateLabel,
                            value: formatDate(dateKey(_fixedEnd), locale),
                            onTap: () => _pickDate(isStart: false),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  _Label(s.groupBudgetFieldLabel),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('group_budget'),
                    controller: _budgetController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: false,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      prefixText: 'Rp ',
                      hintText: s.formAmountHint,
                      helperText: s.groupBudgetHelper,
                      helperMaxLines: 2,
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: AppColors.dangerSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.error_outline_rounded,
                            size: 18, color: AppColors.danger),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                HumPressButton(
                  key: const Key('group_submit'),
                  label: _isEditing ? s.groupUpdate : s.groupCreate,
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
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontSize: 14,
            color: AppColors.ink2,
          ),
    );
  }
}

class _DateButton extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _DateButton({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return HumPressable(
      onTap: onTap,
      fill: AppColors.card,
      edgeColor: AppColors.edge,
      borderRadius: BorderRadius.circular(14),
      edgeHeight: 3,
      grain: 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: Theme.of(context).textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.calendar_today_rounded,
                  size: 15, color: AppColors.muted),
            ],
          ),
        ],
      ),
    );
  }
}
