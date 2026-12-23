import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/debt_plan_service.dart';
import '../domain/amount_expression.dart';
import '../domain/debt_plan_math.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../l10n/strings_debts_extra.dart';
import '../state/providers.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------------------------------------------------------------------------
// Public sheets (frozen contracts)
// ---------------------------------------------------------------------------

/// Opens the payment-plan editor for [debtId].
///
/// Returns `true` when a plan was saved or cleared, otherwise `null`/`false`.
Future<bool?> showDebtPlanSheet(
  BuildContext context, {
  required String debtId,
}) async {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => _DebtPlanSheet(debtId: debtId),
  );
}

/// Opens the one-tap settlement sheet for [debtId].
///
/// Returns `true` when a settlement was saved, otherwise `null`/`false`.
/// Shared by the debt detail sheet and chat receipt cards.
Future<bool?> showQuickSettleSheet(
  BuildContext context, {
  required String debtId,
}) async {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => _QuickSettleSheet(debtId: debtId),
  );
}

// ---------------------------------------------------------------------------
// Due badge + plan card (used by the Debts screen)
// ---------------------------------------------------------------------------

/// Compact pill describing how a debt's due date relates to today.
class DebtDueBadge extends StatelessWidget {
  final DebtDueInfo info;
  final bool dense;

  const DebtDueBadge({
    super.key,
    required this.info,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    if (info.state == DebtDueState.none) return const SizedBox.shrink();
    final dS = context.dS;
    final days = info.daysUntil ?? 0;
    final (String label, Color foreground, Color background, IconData icon) =
        switch (info.state) {
      DebtDueState.overdue => (
          dS.debtDueOverdue(days.abs()),
          AppColors.danger,
          AppColors.dangerSoft,
          Icons.error_outline_rounded,
        ),
      DebtDueState.today => (
          dS.debtDueToday,
          AppColors.amberInk,
          AppColors.sandSoft,
          Icons.today_rounded,
        ),
      DebtDueState.upcoming => (
          dS.debtDueUpcoming(days),
          AppColors.blue,
          AppColors.sugar,
          Icons.event_rounded,
        ),
      DebtDueState.none => (
          '',
          AppColors.muted,
          AppColors.paper2,
          Icons.event_rounded,
        ),
    };
    return Pill(
      label: label,
      icon: icon,
      foreground: foreground,
      background: background,
      padding: dense
          ? const EdgeInsets.symmetric(horizontal: 7, vertical: 3)
          : const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    );
  }
}

/// Payment-plan summary card shown in the debt detail sheet.
class DebtPlanCard extends StatelessWidget {
  final Debt debt;
  final DebtDueInfo dueInfo;
  final VoidCallback onEdit;

  const DebtPlanCard({
    super.key,
    required this.debt,
    required this.dueInfo,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final dS = context.dS;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final dueOn = debt.dueOn;
    final validDue = dueOn != null && isDateKeyValid(dueOn);
    final hasPlan = validDue ||
        debt.installmentAmount != null ||
        debt.reminderDaysBefore != null;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  dS.debtPlanTitle,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              const SizedBox(width: 8),
              if (dueInfo.state != DebtDueState.none)
                DebtDueBadge(info: dueInfo)
              else
                Pill(
                  label: dS.debtPlanNoDue,
                  foreground: AppColors.muted,
                  background: AppColors.paper2,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (!hasPlan)
            Text(dS.debtPlanEmpty, style: theme.textTheme.bodySmall)
          else ...[
            if (validDue)
              _PlanRow(
                label: dS.debtPlanDueLabel,
                value: formatDate(dueOn, locale),
              ),
            if (debt.installmentAmount != null)
              _PlanRow(
                label: dS.debtPlanInstallmentLabel,
                value: formatRupiah(debt.installmentAmount!),
              ),
            _PlanRow(
              label: dS.debtPlanReminderLabel,
              value: dS.debtPlanReminderValue(debt.reminderDaysBefore),
              isLast: true,
            ),
          ],
          const SizedBox(height: 12),
          HumPressButton(
            key: const Key('debt_plan_edit_button'),
            kind: HumButtonKind.secondary,
            label: hasPlan ? dS.debtPlanEdit : dS.debtPlanSet,
            icon: Icons.edit_calendar_rounded,
            onPressed: onEdit,
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isLast;

  const _PlanRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Plan edit sheet
// ---------------------------------------------------------------------------

class _DebtPlanSheet extends ConsumerStatefulWidget {
  final String debtId;

  const _DebtPlanSheet({required this.debtId});

  @override
  ConsumerState<_DebtPlanSheet> createState() => _DebtPlanSheetState();
}

class _DebtPlanSheetState extends ConsumerState<_DebtPlanSheet> {
  final TextEditingController _installmentController = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  bool _hadPlan = false;
  Debt? _debt;
  String? _dueOn;
  bool _reminderEnabled = false;
  int _reminderDays = 1;
  String? _error;

  DebtPlanService get _service => DebtPlanService(
        ref.read(databaseProvider),
        ref.read(ledgerServiceProvider),
      );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _installmentController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final debt = await _service.getDebt(widget.debtId);
      if (!mounted) return;
      if (debt == null) {
        setState(() {
          _loading = false;
          _debt = null;
        });
        return;
      }
      final dueOn = debt.dueOn;
      final reminder = debt.reminderDaysBefore;
      setState(() {
        _loading = false;
        _debt = debt;
        _dueOn = dueOn != null && isDateKeyValid(dueOn) ? dueOn : null;
        _installmentController.text =
            debt.installmentAmount == null ? '' : '${debt.installmentAmount}';
        _reminderEnabled = reminder != null;
        _reminderDays = reminder ?? 1;
        _hadPlan =
            dueOn != null || debt.installmentAmount != null || reminder != null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _debt = null;
      });
    }
  }

  Future<void> _resyncReminders() async {
    try {
      await ref.read(reminderCoordinatorProvider).resync(
            localeCode: Localizations.localeOf(context).languageCode,
          );
    } catch (_) {
      // Reminders are best-effort; the plan change is already saved.
    }
  }

  Future<void> _pickDueDate() async {
    final today = dateOnly(ref.read(ledgerServiceProvider).now);
    final firstDate = DateTime(today.year - 1, today.month, today.day);
    final lastDate = DateTime(today.year + 10, today.month, today.day);
    var initialDate =
        _dueOn != null ? parseDateKey(_dueOn!) : addDays(today, 7);
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(lastDate)) initialDate = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dueOn = dateKey(picked);
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final dS = context.dS;
    final rawInstallment = _installmentController.text.trim();
    int? installment;
    if (rawInstallment.isNotEmpty) {
      installment = evaluateAmountExpression(rawInstallment);
      if (installment == null) {
        setState(() => _error = dS.debtError('invalidInstallment', null));
        return;
      }
    }
    if (_dueOn == null && installment != null) {
      setState(() => _error = dS.debtError('dueDateRequired', null));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.setPlan(
        debtId: widget.debtId,
        dueOn: _dueOn,
        installmentAmount: installment,
        reminderDaysBefore: _reminderEnabled ? _reminderDays : null,
      );
      await _resyncReminders();
      if (!mounted) return;
      showAppSnack(context, dS.debtPlanSaved);
      Navigator.of(context).pop(true);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = dS.debtError(error.code, error.detail);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = context.s.genericError;
      });
    }
  }

  Future<void> _clearPlan() async {
    if (_busy) return;
    final s = context.s;
    final dS = context.dS;
    final ok = await showConfirmDialog(
      context,
      title: dS.debtPlanClearTitle,
      body: dS.debtPlanClearBody,
      confirmLabel: s.delete,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.clearPlan(widget.debtId);
      await _resyncReminders();
      if (!mounted) return;
      showAppSnack(context, dS.debtPlanCleared);
      Navigator.of(context).pop(true);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = dS.debtError(error.code, error.detail);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = context.s.genericError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final dS = context.dS;
    final theme = Theme.of(context);
    final locale = context.localeCode;

    if (_loading) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: dS.debtPlanSheetTitle),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }

    if (_debt == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: dS.debtPlanSheetTitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(dS.debtPlanLoadFailed, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 18),
                HumPressButton(
                  label: s.close,
                  onPressed: () => Navigator.of(context).pop(false),
                  expand: true,
                ),
              ],
            ),
          ),
        ],
      );
    }

    final dueOn = _dueOn;
    final reminderLeads = <int>[0, 1, 3, 7];
    if (!reminderLeads.contains(_reminderDays)) {
      reminderLeads.add(_reminderDays);
      reminderLeads.sort();
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: dS.debtPlanSheetTitle),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _FieldLabel(dS.debtPlanDueFieldLabel),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: HumDateButton(
                          key: const Key('debt_plan_due_button'),
                          label: dS.debtPlanDueLabel,
                          value: dueOn == null
                              ? dS.debtPlanPickDate
                              : formatDate(dueOn, locale),
                          onTap: _pickDueDate,
                        ),
                      ),
                      if (dueOn != null) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          key: const Key('debt_plan_due_clear'),
                          tooltip: dS.debtPlanClearDate,
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _dueOn = null;
                                    _error = null;
                                  }),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  _FieldLabel(dS.debtPlanInstallmentFieldLabel),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('debt_plan_installment'),
                    controller: _installmentController,
                    enabled: !_busy,
                    keyboardType: TextInputType.text,
                    decoration: InputDecoration(
                      prefixText: 'Rp ',
                      hintText: dS.debtPlanInstallmentHint,
                      helperText: dS.debtPlanInstallmentHelper,
                      helperMaxLines: 2,
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _FieldLabel(dS.debtPlanReminderLabel),
                            const SizedBox(height: 2),
                            Text(
                              dS.debtPlanReminderHelper,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        key: const Key('debt_plan_reminder_switch'),
                        value: _reminderEnabled,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() {
                                  _reminderEnabled = value;
                                  _error = null;
                                }),
                      ),
                    ],
                  ),
                  if (_reminderEnabled) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final lead in reminderLeads)
                          HumSelectPill(
                            key: Key('debt_plan_reminder_$lead'),
                            label: lead == 0
                                ? dS.debtPlanReminderSameDay
                                : dS.debtPlanReminderDays(lead),
                            selected: _reminderDays == lead,
                            dense: true,
                            onTap: _busy
                                ? null
                                : () => setState(() {
                                      _reminderDays = lead;
                                      _error = null;
                                    }),
                          ),
                      ],
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    _ErrorBox(message: _error!),
                  ],
                  const SizedBox(height: 22),
                  HumPressButton(
                    key: const Key('debt_plan_save'),
                    label: dS.debtPlanSave,
                    icon: Icons.check_rounded,
                    loading: _busy,
                    onPressed: _busy ? null : _save,
                    expand: true,
                  ),
                  if (_hadPlan) ...[
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton.icon(
                        key: const Key('debt_plan_clear'),
                        onPressed: _busy ? null : _clearPlan,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: AppColors.danger,
                        ),
                        label: Text(
                          dS.debtPlanClear,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Quick settle sheet
// ---------------------------------------------------------------------------

class _QuickSettleSheet extends ConsumerStatefulWidget {
  final String debtId;

  const _QuickSettleSheet({required this.debtId});

  @override
  ConsumerState<_QuickSettleSheet> createState() => _QuickSettleSheetState();
}

class _QuickSettleSheetState extends ConsumerState<_QuickSettleSheet> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  bool _notFound = false;
  Debt? _debt;
  Person? _person;
  int _balance = 0;
  String? _error;

  DebtPlanService get _service => DebtPlanService(
        ref.read(databaseProvider),
        ref.read(ledgerServiceProvider),
      );

  bool get _isOwe => (_debt?.direction ?? DebtKeys.iOwe) == DebtKeys.iOwe;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final service = _service;
      final debt = await service.getDebt(widget.debtId);
      final person = debt == null ? null : await service.personForDebt(widget.debtId);
      final balance =
          debt == null ? 0 : await service.balanceForDebt(widget.debtId);
      if (!mounted) return;
      if (debt == null || person == null || balance <= 0) {
        setState(() {
          _loading = false;
          _notFound = true;
          _debt = debt;
        });
        return;
      }
      setState(() {
        _loading = false;
        _debt = debt;
        _person = person;
        _balance = balance;
        _amountController.text = '$balance';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _notFound = true;
      });
    }
  }

  Future<void> _resyncReminders() async {
    try {
      await ref.read(reminderCoordinatorProvider).resync(
            localeCode: Localizations.localeOf(context).languageCode,
          );
    } catch (_) {
      // Reminders are best-effort; the settlement is already saved.
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final dS = context.dS;
    final raw = _amountController.text.trim();
    final amount = raw.isEmpty ? null : evaluateAmountExpression(raw);
    if (amount == null) {
      setState(() => _error = dS.debtQuickSettleInvalidAmount);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.quickSettle(
        debtId: widget.debtId,
        amount: amount,
        note: _noteController.text.trim(),
      );
      await _resyncReminders();
      if (!mounted) return;
      showAppSnack(context, dS.debtQuickSettleSaved);
      Navigator.of(context).pop(true);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = dS.debtError(error.code, error.detail);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = context.s.genericError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final dS = context.dS;
    final theme = Theme.of(context);

    final title = _debt == null
        ? dS.debtQuickSettleLoadingTitle
        : (_isOwe ? dS.debtQuickSettlePay : dS.debtQuickSettleCollect);

    if (_loading) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: title),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }

    if (_notFound || _debt == null || _person == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: title),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dS.debtQuickSettleNotFound,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                HumPressButton(
                  label: s.close,
                  onPressed: () => Navigator.of(context).pop(false),
                  expand: true,
                ),
              ],
            ),
          ),
        ],
      );
    }

    final person = _person!;
    final color = _isOwe ? AppColors.amberInk : AppColors.mintDeep;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: title, subtitle: person.name),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        GroupMark(name: person.name, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dS.debtQuickSettleRemaining,
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  formatRupiah(_balance),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _FieldLabel(s.formAmountLabel),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('quick_settle_amount'),
                    controller: _amountController,
                    enabled: !_busy,
                    keyboardType: TextInputType.text,
                    decoration: InputDecoration(
                      prefixText: 'Rp ',
                      hintText: s.formAmountHint,
                      helperText: dS.debtQuickSettleAmountHelper,
                      helperMaxLines: 2,
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 16),
                  _FieldLabel(s.formNoteLabel),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('quick_settle_note'),
                    controller: _noteController,
                    enabled: !_busy,
                    decoration: InputDecoration(hintText: s.formNoteHint),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    _ErrorBox(message: _error!),
                  ],
                  const SizedBox(height: 22),
                  HumPressButton(
                    key: const Key('quick_settle_save'),
                    label: dS.debtQuickSettleSave,
                    icon: Icons.check_rounded,
                    loading: _busy,
                    onPressed: _busy ? null : _save,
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

// ---------------------------------------------------------------------------
// Shared bits
// ---------------------------------------------------------------------------

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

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

class _ErrorBox extends StatelessWidget {
  final String message;

  const _ErrorBox({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: AppColors.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
