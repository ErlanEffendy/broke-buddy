import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/savings_service.dart';
import '../domain/amount_expression.dart';
import '../domain/group_icons.dart';
import '../domain/insights.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../l10n/strings_goals.dart';
import '../state/providers.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

SavingsService _savings(WidgetRef ref) {
  final ledger = ref.read(ledgerServiceProvider);
  return SavingsService(ref.read(databaseProvider), clock: () => ledger.now);
}

int _goalBalanceFor(String goalId, List<SavingsContribution> contributions) {
  var balance = 0;
  for (final row in contributions) {
    if (row.goalId != goalId) continue;
    balance += row.kind == 'withdraw' ? -row.amount : row.amount;
  }
  return balance;
}

double _goalProgress(int saved, int target) {
  if (target <= 0) return 0;
  final ratio = saved / target;
  return ratio.isFinite ? ratio.clamp(0.0, 1.0).toDouble() : 0;
}

String _goalAmountErrorText(GoalsStrings g, String? code) {
  switch (code) {
    case 'divisionByZero':
      return g.errorDivisionByZero;
    case 'nonPositiveResult':
      return g.errorNonPositiveAmount;
    case 'tooLarge':
      return g.errorAmountTooLarge;
    default:
      return g.errorInvalidAmount;
  }
}

String _goalErrorText(BuildContext context, LedgerException error) {
  final g = context.gS;
  switch (error.code) {
    case 'nameRequired':
      return g.errorNameRequired;
    case 'nameTooLong':
      return g.errorNameTooLong;
    case 'invalidTargetAmount':
      return g.errorInvalidTargetAmount;
    case 'invalidDate':
      return g.errorInvalidDate;
    case 'goalNotFound':
      return g.errorGoalNotFound;
    case 'goalArchived':
      return g.errorGoalArchived;
    case 'insufficientGoalBalance':
      return g.errorInsufficientGoalBalance;
    case 'contributionNotFound':
      return g.errorContributionNotFound;
    case 'invalidDraft':
      if (error.detail == 'amountInvalid') return g.errorInvalidAmount;
      if (error.detail == 'invalidDate') return g.errorInvalidDate;
      return context.s.ledgerError(error.code, error.detail);
    default:
      return context.s.ledgerError(error.code, error.detail);
  }
}

String? _goalSuggestionText(
  GoalsStrings g,
  GoalSuggestion suggestion, {
  required bool archived,
  required int saved,
  required int target,
}) {
  if (saved >= target) return g.goalAchieved;
  if (archived) return null;
  final monthly = suggestion.monthlyAmount;
  if (suggestion.overdue) {
    return g.goalSuggestionOverdue(
      formatRupiah(monthly ?? suggestion.remaining),
    );
  }
  if (suggestion.monthsLeft == 0) {
    return g.goalSuggestionDueToday(
      formatRupiah(monthly ?? suggestion.remaining),
    );
  }
  if (monthly == null) return null;
  return g.goalSuggestionMonthly(formatRupiah(monthly));
}

/// Savings goals list shown on the Groups screen.
class GoalsSection extends ConsumerWidget {
  final bool showArchived;

  const GoalsSection({super.key, this.showArchived = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.gS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final allGoals =
        ref.watch(savingsGoalsProvider).valueOrNull ?? const <SavingsGoal>[];
    final contributions =
        ref.watch(savingsContributionsProvider).valueOrNull ??
        const <SavingsContribution>[];
    final active = allGoals.where((goal) => goal.archivedAt == null).toList();
    final archived = allGoals.where((goal) => goal.archivedAt != null).toList();
    final visibleArchived = showArchived ? archived : const <SavingsGoal>[];

    if (active.isEmpty && visibleArchived.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: AppCard(
          key: const Key('goals_empty_card'),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.pear,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.savings_outlined,
                  size: 21,
                  color: palette.ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.goalsTitle, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      g.goalsEmptyBody,
                      style: theme.textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _GoalAddButton(
                key: const Key('goal_add_button'),
                label: g.goalAddShort,
                onTap: () => showGoalFormSheet(context),
              ),
            ],
          ),
        ),
      );
    }

    final today = ref.read(ledgerServiceProvider).now;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: g.goalsTitle,
          trailing: _GoalAddButton(
            key: const Key('goal_add_button'),
            label: g.goalAddShort,
            onTap: () => showGoalFormSheet(context),
          ),
        ),
        if (active.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(g.goalNoActive, style: theme.textTheme.bodySmall),
          ),
        for (final goal in active)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _GoalCard(
              goal: goal,
              saved: _goalBalanceFor(goal.id, contributions),
              today: today,
              locale: locale,
              onTap: () => showGoalDetailSheet(context, goal.id),
            ),
          ),
        if (visibleArchived.isNotEmpty) ...[
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
            child: Text(
              g.goalArchivedSection,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: palette.ink2,
              ),
            ),
          ),
          for (final goal in visibleArchived)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ArchivedGoalCard(
                goal: goal,
                saved: _goalBalanceFor(goal.id, contributions),
                onTap: () => showGoalDetailSheet(context, goal.id),
                onRestore: () => _restoreGoal(context, ref, goal),
              ),
            ),
        ],
        const SizedBox(height: 2),
      ],
    );
  }

  Future<void> _restoreGoal(
    BuildContext context,
    WidgetRef ref,
    SavingsGoal goal,
  ) async {
    final g = context.gS;
    final s = context.s;
    final savings = _savings(ref);
    try {
      await savings.setGoalArchived(goal.id, false);
      if (!context.mounted) return;
      showAppSnack(context, g.goalRestoredSnack);
    } on LedgerException catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, _goalErrorText(context, error));
    } catch (_) {
      if (!context.mounted) return;
      showAppSnack(context, s.genericError);
    }
  }
}

/// Compact savings goals summary for the Summary screen.
class GoalsSummaryCard extends ConsumerWidget {
  const GoalsSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.gS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final allGoals =
        ref.watch(savingsGoalsProvider).valueOrNull ?? const <SavingsGoal>[];
    final contributions =
        ref.watch(savingsContributionsProvider).valueOrNull ??
        const <SavingsContribution>[];
    final goals = allGoals.where((goal) => goal.archivedAt == null).toList();
    if (goals.isEmpty) return const SizedBox.shrink();

    var totalSaved = 0;
    var totalTarget = 0;
    for (final goal in goals) {
      totalSaved += _goalBalanceFor(goal.id, contributions);
      totalTarget += goal.targetAmount;
    }
    final previewGoals = goals.take(2).toList();

    return AppCard(
      key: const Key('summary_goals_card'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.pear,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.savings_outlined,
                  size: 18,
                  color: palette.ink,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(g.goalsTitle, style: theme.textTheme.titleMedium),
              ),
              const SizedBox(width: 8),
              _GoalAddButton(
                key: const Key('summary_goal_add_button'),
                label: g.goalAddShort,
                onTap: () => showGoalFormSheet(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.goalTotalSaved,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.ink2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatRupiah(totalSaved),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    g.goalOfTarget(formatRupiah(totalTarget)),
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: palette.ink2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          BudgetBar(
            ratio: _goalProgress(totalSaved, totalTarget),
            color: palette.ink,
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < previewGoals.length; i++) ...[
            if (i > 0) const Divider(height: 14),
            _SummaryGoalRow(
              goal: previewGoals[i],
              saved: _goalBalanceFor(previewGoals[i].id, contributions),
              onTap: () => showGoalDetailSheet(context, previewGoals[i].id),
            ),
          ],
          if (goals.length > previewGoals.length) ...[
            const SizedBox(height: 8),
            Text(
              g.goalSummaryMore(goals.length - previewGoals.length),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens the detail bottom sheet for a savings goal.
Future<void> showGoalDetailSheet(BuildContext context, String goalId) async {
  await showAppSheet<void>(
    context: context,
    builder: (_) => _GoalDetailSheet(goalId: goalId),
  );
}

class _GoalDetailSheet extends ConsumerWidget {
  final String goalId;

  const _GoalDetailSheet({required this.goalId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.gS;
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final allGoals =
        ref.watch(savingsGoalsProvider).valueOrNull ?? const <SavingsGoal>[];
    final allContributions =
        ref.watch(savingsContributionsProvider).valueOrNull ??
        const <SavingsContribution>[];
    SavingsGoal? goal;
    for (final item in allGoals) {
      if (item.id == goalId) {
        goal = item;
        break;
      }
    }
    if (goal == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: g.goalDetailTitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Text(g.errorGoalNotFound, style: theme.textTheme.bodyMedium),
          ),
        ],
      );
    }

    final archived = goal.archivedAt != null;
    final contributions =
        allContributions.where((row) => row.goalId == goalId).toList()
          ..sort((a, b) {
            final byDate = b.occurredOn.compareTo(a.occurredOn);
            if (byDate != 0) return byDate;
            final byCreated = b.createdAt.compareTo(a.createdAt);
            if (byCreated != 0) return byCreated;
            return b.id.compareTo(a.id);
          });
    final saved = _goalBalanceFor(goalId, contributions);
    final target = goal.targetAmount;
    final remaining = target - saved > 0 ? target - saved : 0;
    final achieved = saved >= target;
    final today = ref.read(ledgerServiceProvider).now;
    final suggestion = computeGoalSuggestion(
      targetAmount: target,
      savedAmount: saved,
      targetDate: goal.targetDate,
      today: today,
    );
    final suggestionText = _goalSuggestionText(
      g,
      suggestion,
      archived: archived,
      saved: saved,
      target: target,
    );
    final targetKey = goal.targetDate;
    final hasValidTargetDate = targetKey != null && isDateKeyValid(targetKey);
    final note = goal.note.trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: g.goalDetailTitle),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GroupMark(
                      name: goal.name,
                      colorValue: goal.colorValue,
                      iconKey: goal.iconKey,
                      size: 56,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  goal.name,
                                  style: theme.textTheme.titleLarge,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (archived) ...[
                                const SizedBox(width: 8),
                                Pill(
                                  label: g.goalArchivedBadge,
                                  foreground: palette.muted,
                                  background: palette.paper2,
                                ),
                              ],
                            ],
                          ),
                          if (note.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(note, style: theme.textTheme.bodySmall),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _GoalPanel(
                  saved: saved,
                  target: target,
                  remaining: remaining,
                  achieved: achieved,
                  archived: archived,
                  seed: 17 + (goal.name.hashCode % 31),
                  targetDateText: hasValidTargetDate
                      ? g.goalTargetDate(formatDate(targetKey, locale))
                      : null,
                  suggestionText: suggestionText,
                  overdue: suggestion.overdue,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: HumPressButton(
                        key: const Key('goal_add_funds_button'),
                        label: g.goalAddFunds,
                        icon: Icons.add_rounded,
                        onPressed: archived
                            ? null
                            : () => showGoalContributionSheet(
                                context,
                                goalId,
                                deposit: true,
                              ),
                        expand: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: HumPressButton(
                        key: const Key('goal_withdraw_button'),
                        kind: HumButtonKind.secondary,
                        label: g.goalWithdraw,
                        icon: Icons.remove_rounded,
                        onPressed: archived || saved <= 0
                            ? null
                            : () => showGoalContributionSheet(
                                context,
                                goalId,
                                deposit: false,
                              ),
                        expand: true,
                      ),
                    ),
                  ],
                ),
                if (archived) ...[
                  const SizedBox(height: 8),
                  Text(
                    g.goalArchivedHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.amberInk,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      key: const Key('goal_edit_button'),
                      onPressed: () => showGoalFormSheet(context, goal: goal),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(s.edit),
                    ),
                    TextButton.icon(
                      key: archived
                          ? const Key('goal_restore_button')
                          : const Key('goal_archive_button'),
                      onPressed: () => _toggleArchive(context, ref, goal!),
                      icon: Icon(
                        archived
                            ? Icons.unarchive_outlined
                            : Icons.archive_outlined,
                        size: 18,
                      ),
                      label: Text(
                        archived ? g.goalRestoreAction : g.goalArchiveAction,
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('goal_delete_button'),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.danger,
                      ),
                      onPressed: () => _deleteGoal(context, ref, goal!),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: Text(g.goalDeleteAction),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SectionHeader(
                  title: g.goalContributionHistoryTitle,
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
                  trailing: contributions.isEmpty
                      ? null
                      : Pill(label: '${contributions.length}'),
                ),
                if (contributions.isEmpty)
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      g.goalContributionEmpty,
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                else
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 2,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < contributions.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _ContributionRow(
                            contribution: contributions[i],
                            locale: locale,
                            onDelete: () => _deleteContribution(
                              context,
                              ref,
                              contributions[i],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _toggleArchive(
    BuildContext context,
    WidgetRef ref,
    SavingsGoal goal,
  ) async {
    final g = context.gS;
    final s = context.s;
    final savings = _savings(ref);
    final archive = goal.archivedAt == null;
    try {
      await savings.setGoalArchived(goal.id, archive);
      if (!context.mounted) return;
      showAppSnack(
        context,
        archive ? g.goalArchivedSnack : g.goalRestoredSnack,
      );
    } on LedgerException catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, _goalErrorText(context, error));
    } catch (_) {
      if (!context.mounted) return;
      showAppSnack(context, s.genericError);
    }
  }

  Future<void> _deleteGoal(
    BuildContext context,
    WidgetRef ref,
    SavingsGoal goal,
  ) async {
    final g = context.gS;
    final s = context.s;
    final savings = _savings(ref);
    final ok = await showConfirmDialog(
      context,
      title: g.goalDeleteConfirmTitle,
      body: g.goalDeleteConfirmBody,
      confirmLabel: s.delete,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await savings.deleteGoal(goal.id);
      if (!context.mounted) return;
      showAppSnack(context, g.goalDeletedSnack);
      Navigator.of(context).pop();
    } on LedgerException catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, _goalErrorText(context, error));
    } catch (_) {
      if (!context.mounted) return;
      showAppSnack(context, s.genericError);
    }
  }

  Future<void> _deleteContribution(
    BuildContext context,
    WidgetRef ref,
    SavingsContribution contribution,
  ) async {
    final g = context.gS;
    final s = context.s;
    final savings = _savings(ref);
    final ok = await showConfirmDialog(
      context,
      title: g.goalContributionDeleteTitle,
      body: g.goalContributionDeleteBody,
      confirmLabel: s.delete,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await savings.deleteContribution(contribution.id);
      if (!context.mounted) return;
      showAppSnack(context, g.goalContributionDeletedSnack);
    } on LedgerException catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, _goalErrorText(context, error));
    } catch (_) {
      if (!context.mounted) return;
      showAppSnack(context, s.genericError);
    }
  }
}

/// Opens the add-funds / withdraw sheet for a goal.
Future<void> showGoalContributionSheet(
  BuildContext context,
  String goalId, {
  required bool deposit,
}) async {
  await showAppSheet<void>(
    context: context,
    builder: (_) => _GoalContributionSheet(goalId: goalId, deposit: deposit),
  );
}

class _GoalContributionSheet extends ConsumerStatefulWidget {
  final String goalId;
  final bool deposit;

  const _GoalContributionSheet({required this.goalId, required this.deposit});

  @override
  ConsumerState<_GoalContributionSheet> createState() =>
      _GoalContributionSheetState();
}

class _GoalContributionSheetState
    extends ConsumerState<_GoalContributionSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late DateTime _occurredOn;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController();
    _noteController = TextEditingController();
    _occurredOn = dateOnly(ref.read(ledgerServiceProvider).now);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredOn,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _occurredOn = picked;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final g = context.gS;
    final text = _amountController.text;
    final amount = evaluateAmountExpression(text);
    if (amount == null) {
      final code = validateAmountExpression(text);
      setState(() => _error = _goalAmountErrorText(g, code));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _savings(ref).addContribution(
        goalId: widget.goalId,
        deposit: widget.deposit,
        amount: amount,
        occurredOn: dateKey(_occurredOn),
        note: _noteController.text,
      );
      if (!mounted) return;
      showAppSnack(
        context,
        widget.deposit ? g.goalContributionAdded : g.goalContributionWithdrawn,
      );
      Navigator.of(context).pop();
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _goalErrorText(context, error);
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
    final g = context.gS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final allGoals =
        ref.watch(savingsGoalsProvider).valueOrNull ?? const <SavingsGoal>[];
    final contributions =
        ref.watch(savingsContributionsProvider).valueOrNull ??
        const <SavingsContribution>[];
    SavingsGoal? goal;
    for (final item in allGoals) {
      if (item.id == widget.goalId) {
        goal = item;
        break;
      }
    }
    final title = widget.deposit
        ? g.goalContributionDepositTitle
        : g.goalContributionWithdrawTitle;
    if (goal == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: title),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Text(g.errorGoalNotFound, style: theme.textTheme.bodyMedium),
          ),
        ],
      );
    }

    final balance = _goalBalanceFor(widget.goalId, contributions);
    final amountPreview = evaluateAmountExpression(_amountController.text);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: title, subtitle: goal.name),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.deposit)
                  Text(
                    g.goalCurrentBalance(formatRupiah(balance)),
                    style: theme.textTheme.bodySmall,
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: palette.paper2,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      g.goalAvailableToWithdraw(formatRupiah(balance)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                _GoalLabel(g.goalContributionAmountLabel),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('goal_contribution_amount'),
                  controller: _amountController,
                  autofocus: true,
                  keyboardType: TextInputType.text,
                  style: TextStyle(
                    fontFamily: 'Chillax',
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.4,
                    color: palette.ink,
                  ),
                  decoration: InputDecoration(
                    prefixText: 'Rp ',
                    hintText: g.goalContributionAmountHint,
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                if (amountPreview != null && amountPreview > 0)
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
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: HumDateButton(
                    key: const Key('goal_contribution_date'),
                    label: g.goalContributionDateLabel,
                    value: formatDate(dateKey(_occurredOn), locale),
                    onTap: _pickDate,
                  ),
                ),
                const SizedBox(height: 18),
                _GoalLabel(g.goalContributionNoteLabel),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('goal_contribution_note'),
                  controller: _noteController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 200,
                  decoration: InputDecoration(
                    hintText: g.goalContributionNoteHint,
                    counterText: '',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  _GoalErrorBox(message: _error!),
                ],
                const SizedBox(height: 22),
                HumPressButton(
                  key: const Key('goal_contribution_save'),
                  label: widget.deposit ? g.goalAddFunds : g.goalWithdraw,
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

/// Opens the create / edit sheet for a savings goal.
Future<bool?> showGoalFormSheet(BuildContext context, {SavingsGoal? goal}) {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => _GoalFormSheet(goal: goal),
  );
}

class _GoalFormSheet extends ConsumerStatefulWidget {
  final SavingsGoal? goal;

  const _GoalFormSheet({this.goal});

  @override
  ConsumerState<_GoalFormSheet> createState() => _GoalFormSheetState();
}

class _GoalFormSheetState extends ConsumerState<_GoalFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _targetController;
  late final TextEditingController _noteController;
  late int _colorValue;
  String? _iconKey;
  DateTime? _targetDate;
  String? _error;
  bool _busy = false;

  bool get _isEditing => widget.goal != null;

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    _nameController = TextEditingController(text: goal?.name ?? '');
    _targetController = TextEditingController(
      text: goal == null ? '' : goal.targetAmount.toString(),
    );
    _noteController = TextEditingController(text: goal?.note ?? '');
    _colorValue = goal == null
        ? groupColorChoices.first
        : humGroupStock(goal.name, goal.colorValue);
    _iconKey = groupIconAsset(goal?.iconKey) == null ? null : goal?.iconKey;
    final dateKeyValue = goal?.targetDate;
    _targetDate = dateKeyValue != null && isDateKeyValid(dateKeyValue)
        ? parseDateKey(dateKeyValue)
        : null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickTargetDate() async {
    final now = dateOnly(ref.read(ledgerServiceProvider).now);
    final first = DateTime(2015);
    final last = DateTime(2100, 12, 31);
    var initial = _targetDate ?? now;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _targetDate = picked;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final g = context.gS;
    final targetText = _targetController.text;
    final targetAmount = evaluateAmountExpression(targetText);
    if (targetAmount == null) {
      final code = validateAmountExpression(targetText);
      setState(() {
        _error = code == 'invalidAmount' || code == 'nonPositiveResult'
            ? g.errorInvalidTargetAmount
            : _goalAmountErrorText(g, code);
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final savings = _savings(ref);
    final targetDateValue = _targetDate == null ? null : dateKey(_targetDate!);
    try {
      if (_isEditing) {
        await savings.updateGoal(
          widget.goal!.id,
          name: _nameController.text,
          targetAmount: targetAmount,
          targetDate: targetDateValue,
          iconKey: _iconKey,
          colorValue: _colorValue,
          note: _noteController.text,
        );
      } else {
        await savings.createGoal(
          name: _nameController.text,
          targetAmount: targetAmount,
          targetDate: targetDateValue,
          iconKey: _iconKey,
          colorValue: _colorValue,
          note: _noteController.text,
        );
      }
      if (!mounted) return;
      showAppSnack(context, g.goalSavedSnack);
      Navigator.of(context).pop(true);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _goalErrorText(context, error);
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
    final g = context.gS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final colors = <int>[
      ...groupColorChoices,
      if (!groupColorChoices.contains(_colorValue)) _colorValue,
    ];
    final previewName = _nameController.text.trim().isEmpty
        ? '?'
        : _nameController.text.trim();
    final targetPreview = evaluateAmountExpression(_targetController.text);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: _isEditing ? g.goalEditTitle : g.goalNewTitle),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _GoalLabel(g.goalFormNameLabel),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('goal_form_name'),
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 80,
                  inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  decoration: InputDecoration(
                    hintText: g.goalFormNameHint,
                    counterText: '',
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                const SizedBox(height: 18),
                _GoalLabel(g.goalFormTargetLabel),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('goal_form_target'),
                  controller: _targetController,
                  keyboardType: TextInputType.text,
                  decoration: InputDecoration(
                    prefixText: 'Rp ',
                    hintText: g.goalFormTargetHint,
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                if (targetPreview != null && targetPreview > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 4),
                    child: Text(
                      formatRupiah(targetPreview),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.mintDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: HumDateButton(
                        key: const Key('goal_form_target_date'),
                        label: g.goalFormTargetDateLabel,
                        value: _targetDate == null
                            ? g.goalFormNoDate
                            : formatDate(dateKey(_targetDate!), locale),
                        onTap: _pickTargetDate,
                      ),
                    ),
                    if (_targetDate != null) ...[
                      const SizedBox(width: 6),
                      TextButton(
                        key: const Key('goal_form_clear_date'),
                        onPressed: () => setState(() {
                          _targetDate = null;
                          _error = null;
                        }),
                        child: Text(g.goalFormClearDate),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                _GoalLabel(g.goalFormIconLabel),
                const SizedBox(height: 8),
                Row(
                  children: [
                    GroupMark(
                      name: previewName,
                      colorValue: _colorValue,
                      iconKey: _iconKey,
                      size: 56,
                    ),
                    if (_iconKey == null) ...[
                      const SizedBox(width: 12),
                      Text(
                        g.goalFormIconNone,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _GoalIconChoice(
                      key: const Key('goal_form_icon_none'),
                      selected: _iconKey == null,
                      onTap: () => setState(() {
                        _iconKey = null;
                        _error = null;
                      }),
                      child: Text(
                        'Aa',
                        style: TextStyle(
                          fontFamily: 'Chillax',
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: palette.ink,
                        ),
                      ),
                    ),
                    for (final option in groupIconOptions)
                      _GoalIconChoice(
                        key: Key('goal_form_icon_${option.key}'),
                        selected: _iconKey == option.key,
                        onTap: () => setState(() {
                          _iconKey = option.key;
                          _error = null;
                        }),
                        child: SvgPicture.asset(
                          option.assetPath,
                          width: 22,
                          height: 22,
                          colorFilter: ColorFilter.mode(
                            palette.ink,
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _GoalLabel(g.goalFormColorLabel),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < colors.length; i++)
                      InkWell(
                        key: Key('goal_form_color_$i'),
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() {
                          _colorValue = colors[i];
                          _error = null;
                        }),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Color(colors[i]),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: palette.edge,
                                offset: const Offset(0, 2),
                                blurRadius: 0,
                              ),
                            ],
                            border: Border.all(
                              color: _colorValue == colors[i]
                                  ? palette.ink
                                  : palette.rule,
                              width: _colorValue == colors[i] ? 2.5 : 1,
                            ),
                          ),
                          child: _colorValue == colors[i]
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: palette.ink,
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _GoalLabel(g.goalFormNoteLabel),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('goal_form_note'),
                  controller: _noteController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 200,
                  decoration: InputDecoration(
                    hintText: g.goalFormNoteHint,
                    counterText: '',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  _GoalErrorBox(message: _error!),
                ],
                const SizedBox(height: 24),
                HumPressButton(
                  key: const Key('goal_form_save'),
                  label: _isEditing ? g.goalFormSaveEdit : g.goalFormSaveNew,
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

class _GoalAddButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _GoalAddButton({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return HumPressable(
      onTap: onTap,
      fill: palette.pear,
      edgeColor: palette.pearDeep,
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      edgeHeight: 3,
      grain: 1,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_rounded, size: 15, color: palette.ink),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontWeight: FontWeight.w600,
              fontSize: 13,
              height: 1.1,
              color: palette.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  final SavingsGoal goal;
  final int saved;
  final DateTime today;
  final String locale;
  final VoidCallback onTap;

  const _GoalCard({
    required this.goal,
    required this.saved,
    required this.today,
    required this.locale,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.gS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final target = goal.targetAmount;
    final remaining = target - saved > 0 ? target - saved : 0;
    final achieved = saved >= target;
    final progress = _goalProgress(saved, target);
    final percent = (progress * 100).round();
    final suggestion = computeGoalSuggestion(
      targetAmount: target,
      savedAmount: saved,
      targetDate: goal.targetDate,
      today: today,
    );
    final suggestionText = _goalSuggestionText(
      g,
      suggestion,
      archived: goal.archivedAt != null,
      saved: saved,
      target: target,
    );
    final targetKey = goal.targetDate;
    final hasValidTargetDate = targetKey != null && isDateKeyValid(targetKey);

    return AppCard(
      key: Key('goal_card_${goal.id}'),
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GroupMark(
                name: goal.name,
                colorValue: goal.colorValue,
                iconKey: goal.iconKey,
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      g.goalSavedOf(formatRupiah(saved), formatRupiah(target)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.ink2,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Pill(
                label: '$percent%',
                foreground: achieved ? palette.mintDeep : palette.ink2,
                background: achieved ? palette.mintSoft : palette.paper2,
              ),
            ],
          ),
          const SizedBox(height: 12),
          BudgetBar(
            ratio: progress,
            color: achieved ? palette.mintDeep : palette.ink,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  achieved
                      ? g.goalAchieved
                      : g.goalRemaining(formatRupiah(remaining)),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: achieved ? palette.mintDeep : palette.ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (hasValidTargetDate) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    g.goalTargetDate(formatDate(targetKey, locale)),
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ],
          ),
          if (suggestionText != null) ...[
            const SizedBox(height: 3),
            Text(
              suggestionText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: suggestion.overdue ? palette.amberInk : palette.ink2,
                fontWeight: suggestion.overdue
                    ? FontWeight.w600
                    : FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ArchivedGoalCard extends StatelessWidget {
  final SavingsGoal goal;
  final int saved;
  final VoidCallback onTap;
  final VoidCallback onRestore;

  const _ArchivedGoalCard({
    required this.goal,
    required this.saved,
    required this.onTap,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.gS;
    final theme = Theme.of(context);
    final palette = context.hum;
    return AppCard(
      key: Key('goal_card_${goal.id}'),
      color: palette.paper2,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Opacity(
            opacity: 0.7,
            child: GroupMark(
              name: goal.name,
              colorValue: goal.colorValue,
              iconKey: goal.iconKey,
              size: 40,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal.name,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  g.goalSavedOf(
                    formatRupiah(saved),
                    formatRupiah(goal.targetAmount),
                  ),
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  g.goalArchivedBadge,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: palette.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            key: Key('goal_restore_${goal.id}'),
            onPressed: onRestore,
            icon: const Icon(Icons.unarchive_outlined, size: 17),
            label: Text(g.goalRestoreAction),
          ),
        ],
      ),
    );
  }
}

class _SummaryGoalRow extends StatelessWidget {
  final SavingsGoal goal;
  final int saved;
  final VoidCallback onTap;

  const _SummaryGoalRow({
    required this.goal,
    required this.saved,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.gS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final progress = _goalProgress(saved, goal.targetAmount);
    final percent = (progress * 100).round();
    final achieved = saved >= goal.targetAmount;
    return InkWell(
      key: Key('summary_goal_row_${goal.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            GroupMark(
              name: goal.name,
              colorValue: goal.colorValue,
              iconKey: goal.iconKey,
              size: 32,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          goal.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$percent%',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: achieved ? palette.mintDeep : palette.ink2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  BudgetBar(
                    ratio: progress,
                    height: 6,
                    color: achieved ? palette.mintDeep : palette.ink,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    g.goalSavedOf(
                      formatRupiah(saved),
                      formatRupiah(goal.targetAmount),
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: palette.muted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 18, color: palette.muted),
          ],
        ),
      ),
    );
  }
}

class _GoalPanel extends StatelessWidget {
  final int saved;
  final int target;
  final int remaining;
  final bool achieved;
  final bool archived;
  final int seed;
  final String? targetDateText;
  final String? suggestionText;
  final bool overdue;

  const _GoalPanel({
    required this.saved,
    required this.target,
    required this.remaining,
    required this.achieved,
    required this.archived,
    required this.seed,
    this.targetDateText,
    this.suggestionText,
    this.overdue = false,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.gS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final progress = _goalProgress(saved, target);
    final percent = (progress * 100).round();
    return PaperSurface(
      color: archived ? palette.paper2 : palette.pear,
      borderRadius: BorderRadius.circular(20),
      grain: 1,
      seed: seed,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    g.goalSavedLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.ink2,
                    ),
                  ),
                ),
                Pill(
                  label: '$percent%',
                  foreground: achieved ? palette.mintDeep : palette.ink,
                  background: palette.card,
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              formatRupiah(saved),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              g.goalOfTarget(formatRupiah(target)),
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: palette.ink2,
              ),
            ),
            const SizedBox(height: 12),
            BudgetBar(
              ratio: progress,
              height: 10,
              color: archived
                  ? palette.muted
                  : (achieved ? palette.mintDeep : palette.ink),
              trackColor: archived
                  ? palette.paper3
                  : palette.card.withAlpha(170),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    achieved
                        ? g.goalAchieved
                        : g.goalRemaining(formatRupiah(remaining)),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: achieved ? palette.mintDeep : palette.ink,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (targetDateText != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      targetDateText!,
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
            if (suggestionText != null) ...[
              const SizedBox(height: 8),
              Text(
                suggestionText!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: overdue ? palette.amberInk : palette.ink2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ContributionRow extends StatelessWidget {
  final SavingsContribution contribution;
  final String locale;
  final VoidCallback onDelete;

  const _ContributionRow({
    required this.contribution,
    required this.locale,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final palette = context.hum;
    final deposit = contribution.kind != 'withdraw';
    final sign = deposit ? '+' : '-';
    final color = deposit ? palette.mintDeep : palette.amberInk;
    final dateText = formatDate(contribution.occurredOn, locale);
    final note = contribution.note.trim();
    final detailText = note.isEmpty ? dateText : '$dateText, $note';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: deposit ? palette.mintSoft : palette.sandSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              deposit ? Icons.add_rounded : Icons.remove_rounded,
              size: 18,
              color: color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$sign${formatRupiah(contribution.amount)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  detailText,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('goal_contribution_delete_${contribution.id}'),
            onPressed: onDelete,
            tooltip: s.delete,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalLabel extends StatelessWidget {
  final String text;

  const _GoalLabel(this.text);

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

class _GoalErrorBox extends StatelessWidget {
  final String message;

  const _GoalErrorBox({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: palette.dangerSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: palette.danger),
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

class _GoalIconChoice extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const _GoalIconChoice({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? palette.pear : palette.card,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? palette.ink : palette.rule,
            width: selected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: palette.edge,
              offset: const Offset(0, 2),
              blurRadius: 0,
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}
