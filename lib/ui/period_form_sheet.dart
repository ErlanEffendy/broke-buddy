import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

Future<bool?> showPeriodFormSheet(
  BuildContext context, {
  required ExpenseGroup group,
  GroupPeriod? period,
  DateTime? suggestedStart,
}) {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => PeriodFormSheet(
      group: group,
      period: period,
      suggestedStart: suggestedStart,
    ),
  );
}

class PeriodFormSheet extends ConsumerStatefulWidget {
  final ExpenseGroup group;
  final GroupPeriod? period;
  final DateTime? suggestedStart;

  const PeriodFormSheet({
    super.key,
    required this.group,
    this.period,
    this.suggestedStart,
  });

  @override
  ConsumerState<PeriodFormSheet> createState() => _PeriodFormSheetState();
}

class _PeriodFormSheetState extends ConsumerState<PeriodFormSheet> {
  late DateTime _start;
  late DateTime _end;
  late final TextEditingController _budgetController;
  String? _error;
  bool _busy = false;

  bool get _isEditing => widget.period != null;
  bool get _isFixed => widget.group.scheduleType == scheduleFixed;

  @override
  void initState() {
    super.initState();
    final service = ref.read(ledgerServiceProvider);
    final period = widget.period;
    if (period != null) {
      _start = parseDateKey(period.startDate);
      _end = parseDateKey(period.endDate);
    } else {
      _start = dateOnly(widget.suggestedStart ?? service.now);
      _end = addDays(_start, 6);
    }
    _budgetController = TextEditingController(
      text: period?.budgetAmount?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _budgetController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _start : _end,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = picked;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = picked;
        if (_end.isBefore(_start)) _start = _end;
      }
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = context.s;
    final service = ref.read(ledgerServiceProvider);
    int? budget;
    if (_budgetController.text.trim().isNotEmpty) {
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
        final existing = widget.period!;
        await service.updatePeriod(
          existing.id,
          startDate: _isFixed ? dateKey(_start) : existing.startDate,
          endDate: _isFixed ? dateKey(_end) : existing.endDate,
          budgetAmount: budget,
        );
      } else {
        await service.addFixedPeriod(
          widget.group.id,
          startDate: dateKey(_start),
          endDate: dateKey(_end),
          budgetAmount: budget,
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

  Future<void> _delete() async {
    if (_busy) return;
    final s = context.s;
    final service = ref.read(ledgerServiceProvider);
    final ok = await showConfirmDialog(
      context,
      title: s.periodDeleteConfirmTitle,
      body: s.periodDeleteConfirmBody,
      confirmLabel: s.delete,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await service.deletePeriod(widget.period!.id);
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
    final period = widget.period;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: _isEditing ? s.periodFormEditTitle : s.periodFormAddTitle,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isFixed)
                  Row(
                    children: [
                      Expanded(
                        child: _DateField(
                          label: s.periodStartLabel,
                          value: formatDate(dateKey(_start), locale),
                          onTap: () => _pickDate(isStart: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DateField(
                          label: s.periodEndLabel,
                          value: formatDate(dateKey(_end), locale),
                          onTap: () => _pickDate(isStart: false),
                        ),
                      ),
                    ],
                  )
                else if (period != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.paper2,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.event_repeat_rounded,
                            size: 18, color: AppColors.ink2),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatPeriodLabel(
                                  period.startDate,
                                  period.endDate,
                                  locale,
                                ),
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 5),
                              Text(
                                s.periodDatesLockedMonthly,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 18),
                Text(
                  s.periodBudgetLabel,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    color: AppColors.ink2,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('period_budget'),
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
                    helperText: s.periodBudgetHelper,
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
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
                  key: const Key('period_submit'),
                  label: s.periodSave,
                  icon: Icons.check_rounded,
                  loading: _busy,
                  onPressed: _busy ? null : _submit,
                  expand: true,
                ),
                if (_isEditing && _isFixed) ...[
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      onPressed: _busy ? null : _delete,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text(s.periodDelete),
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
}

class _DateField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _DateField({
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
