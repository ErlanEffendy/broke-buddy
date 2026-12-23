import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../data/recurring_service.dart';
import '../domain/amount_expression.dart';
import '../domain/models.dart';
import '../domain/recurrence_math.dart';
import '../domain/recurring_payload.dart';
import '../l10n/strings.dart';
import '../l10n/strings_recurring.dart';
import '../state/providers.dart';
import 'amount_field.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------------------------------------------------------------------------
// Pending-review chat card
// ---------------------------------------------------------------------------

class RecurringDueCard extends ConsumerStatefulWidget {
  final ChatMessage message;

  const RecurringDueCard({super.key, required this.message});

  @override
  ConsumerState<RecurringDueCard> createState() => _RecurringDueCardState();
}

class _RecurringDueCardState extends ConsumerState<RecurringDueCard> {
  bool _busy = false;

  RecurringService _service() => RecurringService(
    ref.read(databaseProvider),
    ref.read(ledgerServiceProvider),
  );

  Future<void> _confirm(RecurringDuePayload payload) async {
    if (_busy) return;
    final rS = context.rS;
    final s = context.s;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final savedText = rS.savedSnack;
    setState(() => _busy = true);
    try {
      await _service().confirmOccurrence(payload.occurrenceId);
      if (messenger != null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(savedText)));
      }
      if (mounted) setState(() => _busy = false);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(
        context,
        rS.recurringErrorMessage(
          error.code,
          error.detail,
          s.ledgerError(error.code, error.detail),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(context, s.genericError);
    }
  }

  Future<void> _skip(RecurringDuePayload payload) async {
    if (_busy) return;
    final rS = context.rS;
    final s = context.s;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final skippedText = rS.skippedSnack;
    setState(() => _busy = true);
    try {
      await _service().skipOccurrence(payload.occurrenceId);
      if (messenger != null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(skippedText)));
      }
      if (mounted) setState(() => _busy = false);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(
        context,
        rS.recurringErrorMessage(
          error.code,
          error.detail,
          s.ledgerError(error.code, error.detail),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(context, s.genericError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rS = context.rS;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final payload = RecurringDuePayload.decode(widget.message.payload);
    final cardKey = ValueKey('recurring_due_card_${widget.message.id}');

    if (payload == null || payload.occurrenceId.isEmpty) {
      return AppCard(
        key: cardKey,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        borderRadius: BorderRadius.circular(18),
        child: Row(
          children: [
            const Icon(
              Icons.event_repeat_rounded,
              size: 18,
              color: AppColors.muted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(rS.dueFallback, style: theme.textTheme.bodySmall),
            ),
          ],
        ),
      );
    }

    final isIncome = payload.kind == 'income';
    final isSkipped = payload.status == recurringStatusSkipped;
    final isPending = payload.status == recurringStatusPendingReview;
    final muted = !isPending;

    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    ExpenseGroup? group;
    if (!isIncome && payload.groupId != null) {
      for (final candidate in groups) {
        if (candidate.id == payload.groupId) {
          group = candidate;
          break;
        }
      }
    }
    final title = isIncome
        ? rS.incomeLabel
        : (group?.name ?? rS.groupUnavailable);
    final dueDate = isDateKeyValid(payload.dueOn)
        ? formatDate(payload.dueOn, locale)
        : payload.dueOn;
    final amountText = '${isIncome ? '+' : '-'}${formatRupiah(payload.amount)}';
    final amountColor = isIncome
        ? AppColors.mintDeep
        : isSkipped
        ? AppColors.muted
        : AppColors.ink;
    final note = payload.note.trim();

    final card = AppCard(
      key: cardKey,
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
      borderRadius: BorderRadius.circular(18),
      color: isSkipped ? AppColors.paper2 : AppColors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isIncome ? AppColors.mintSoft : AppColors.sandSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  isIncome
                      ? Icons.savings_outlined
                      : Icons.event_repeat_rounded,
                  size: 18,
                  color: isIncome ? AppColors.mintDeep : AppColors.amberInk,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rS.dueTitle, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.ink2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                amountText,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: amountColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Pill(
                label: rS.dueBadge,
                icon: Icons.event_repeat_rounded,
                foreground: AppColors.blue,
                background: AppColors.sugar,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 13,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Text(rS.dueOn(dueDate), style: theme.textTheme.bodySmall),
                ],
              ),
              if (isSkipped)
                Pill(
                  label: rS.statusSkipped,
                  foreground: AppColors.danger,
                  background: AppColors.dangerSoft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              note,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isSkipped ? AppColors.muted : AppColors.ink2,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (isPending) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: HumPressButton(
                    key: const Key('recurring_confirm_button'),
                    label: rS.confirmAction,
                    icon: Icons.check_rounded,
                    loading: _busy,
                    onPressed: _busy ? null : () => _confirm(payload),
                    expand: true,
                  ),
                ),
                const SizedBox(width: 8),
                HumPressButton(
                  key: const Key('recurring_skip_button'),
                  kind: HumButtonKind.secondary,
                  label: rS.skipAction,
                  icon: Icons.close_rounded,
                  onPressed: _busy ? null : () => _skip(payload),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    if (!muted) return card;
    return Opacity(opacity: isSkipped ? 0.74 : 0.86, child: card);
  }
}

// ---------------------------------------------------------------------------
// Manager sheet
// ---------------------------------------------------------------------------

Future<void> showRecurringManagerSheet(BuildContext context) async {
  await showAppSheet<void>(
    context: context,
    builder: (_) => const _RecurringManagerSheet(),
  );
}

class _RecurringManagerSheet extends ConsumerStatefulWidget {
  const _RecurringManagerSheet();

  @override
  ConsumerState<_RecurringManagerSheet> createState() =>
      _RecurringManagerSheetState();
}

class _RecurringManagerSheetState
    extends ConsumerState<_RecurringManagerSheet> {
  bool _busy = false;

  RecurringService _service() => RecurringService(
    ref.read(databaseProvider),
    ref.read(ledgerServiceProvider),
  );

  Future<void> _resyncReminders(String localeCode) async {
    try {
      final coordinator = ref.read(reminderCoordinatorProvider);
      await coordinator.resync(localeCode: localeCode);
    } catch (_) {
      // Reminder scheduling is best-effort and must never block the UI.
    }
  }

  Future<void> _togglePause(RecurringRule rule) async {
    if (_busy) return;
    final rS = context.rS;
    final s = context.s;
    final locale = context.localeCode;
    final pausing = rule.pausedAt == null;
    setState(() => _busy = true);
    final service = _service();
    try {
      await service.setPaused(rule.id, pausing);
      if (!pausing) {
        try {
          await service.processDue();
        } catch (_) {
          // Best-effort catch-up so a resumed rule due today appears at once.
        }
      }
      await _resyncReminders(locale);
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(context, pausing ? rS.pausedSnack : rS.resumedSnack);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(
        context,
        rS.recurringErrorMessage(
          error.code,
          error.detail,
          s.ledgerError(error.code, error.detail),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(context, s.genericError);
    }
  }

  Future<void> _deleteRule(RecurringRule rule, String label) async {
    if (_busy) return;
    final rS = context.rS;
    final s = context.s;
    final locale = context.localeCode;
    final confirmed = await showConfirmDialog(
      context,
      title: rS.deleteTitle,
      body: rS.deleteBody(label),
      confirmLabel: s.delete,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service().deleteRule(rule.id);
      await _resyncReminders(locale);
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(context, rS.deletedSnack);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(
        context,
        rS.recurringErrorMessage(
          error.code,
          error.detail,
          s.ledgerError(error.code, error.detail),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnack(context, s.genericError);
    }
  }

  Future<void> _openEditor([RecurringRule? rule]) async {
    if (_busy) return;
    await showRecurringRuleEditor(context, rule: rule);
  }

  @override
  Widget build(BuildContext context) {
    final rS = context.rS;
    final theme = Theme.of(context);
    final rules =
        ref.watch(recurringRulesProvider).valueOrNull ??
        const <RecurringRule>[];
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final groupsById = {for (final group in groups) group.id: group};
    final sorted = [...rules]..sort(_compareRules);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: rS.recurringTitle, subtitle: rS.managerSubtitle),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (sorted.isEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.paper2,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.event_repeat_rounded,
                                size: 18,
                                color: AppColors.ink2,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  rS.emptyTitle,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(rS.emptyBody, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    for (final rule in sorted) ...[
                      _RecurringRuleCard(
                        key: ValueKey('recurring_rule_${rule.id}'),
                        rule: rule,
                        group: groupsById[rule.groupId],
                        busy: _busy,
                        onTogglePause: () => _togglePause(rule),
                        onEdit: () => _openEditor(rule),
                        onDelete: () => _deleteRule(
                          rule,
                          _ruleLabel(rS, rule, groupsById[rule.groupId]),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 6),
                  ],
                  HumPressButton(
                    key: const Key('recurring_add_button'),
                    label: rS.addRule,
                    icon: Icons.add_rounded,
                    onPressed: _busy ? null : () => _openEditor(),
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

int _compareRules(RecurringRule a, RecurringRule b) {
  final aPaused = a.pausedAt != null;
  final bPaused = b.pausedAt != null;
  if (aPaused != bPaused) return aPaused ? 1 : -1;
  final byCreated = b.createdAt.compareTo(a.createdAt);
  if (byCreated != 0) return byCreated;
  return a.id.compareTo(b.id);
}

String _ruleLabel(
  RecurringStrings rS,
  RecurringRule rule,
  ExpenseGroup? group,
) {
  final note = rule.note.trim();
  if (note.isNotEmpty) return note;
  if (rule.kind == 'income') return rS.incomeLabel;
  return group?.name ?? rS.groupUnavailable;
}

class _RecurringRuleCard extends StatelessWidget {
  final RecurringRule rule;
  final ExpenseGroup? group;
  final bool busy;
  final VoidCallback onTogglePause;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _RecurringRuleCard({
    super.key,
    required this.rule,
    required this.group,
    required this.busy,
    required this.onTogglePause,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final rS = context.rS;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final isIncome = rule.kind == 'income';
    final paused = rule.pausedAt != null;
    final groupArchived = group != null && group!.archivedAt != null;
    final label = isIncome
        ? rS.incomeLabel
        : (group?.name ?? rS.groupUnavailable);
    final frequency = recurrenceFrequencyFromKey(rule.frequency);
    final start = isDateKeyValid(rule.startOn)
        ? parseDateKey(rule.startOn)
        : null;
    final scheduleText = frequency == RecurrenceFrequency.weekly
        ? (start == null
              ? rS.frequencyLabel('weekly')
              : rS.scheduleWeekly(rS.weekdayName(start.weekday)))
        : rS.scheduleMonthly(start?.day ?? 1);
    final nextDue = isDateKeyValid(rule.nextDueOn)
        ? formatDate(rule.nextDueOn, locale)
        : rule.nextDueOn;
    final amountText = '${isIncome ? '+' : '-'}${formatRupiah(rule.amount)}';
    final note = rule.note.trim();
    const compactPill = EdgeInsets.symmetric(horizontal: 7, vertical: 3);

    return Opacity(
      opacity: paused ? 0.8 : 1,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.rule),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: isIncome ? AppColors.mintSoft : AppColors.sandSoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    isIncome
                        ? Icons.savings_outlined
                        : Icons.receipt_long_rounded,
                    size: 19,
                    color: isIncome ? AppColors.mintDeep : AppColors.amberInk,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        amountText,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isIncome ? AppColors.mintDeep : AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                if (paused) ...[
                  const SizedBox(width: 8),
                  Pill(
                    label: rS.pausedPill,
                    foreground: AppColors.amberInk,
                    background: AppColors.sandSoft,
                    padding: compactPill,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Pill(
                  label: rS.frequencyLabel(rule.frequency),
                  foreground: AppColors.ink2,
                  background: AppColors.paper2,
                  padding: compactPill,
                ),
                Text(
                  scheduleText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink2,
                  ),
                ),
                Pill(
                  label: rS.modeLabel(rule.mode),
                  foreground: rule.mode == recurringModeReview
                      ? AppColors.blue
                      : AppColors.ink2,
                  background: rule.mode == recurringModeReview
                      ? AppColors.sugar
                      : AppColors.paper2,
                  padding: compactPill,
                ),
                if (rule.reminderDaysBefore != null)
                  Pill(
                    label: rS.reminderLabel(rule.reminderDaysBefore),
                    icon: Icons.notifications_none_rounded,
                    foreground: AppColors.amberInk,
                    background: AppColors.sandSoft,
                    padding: compactPill,
                  ),
                if (groupArchived)
                  Pill(
                    label: rS.groupArchivedPill,
                    foreground: AppColors.danger,
                    background: AppColors.dangerSoft,
                    padding: compactPill,
                  ),
              ],
            ),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.event_available_rounded,
                  size: 14,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    rS.nextDue(nextDue),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                _RuleActionButton(
                  key: Key('recurring_pause_${rule.id}'),
                  icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  label: paused ? rS.resumeAction : rS.pauseAction,
                  onTap: busy ? null : onTogglePause,
                ),
                _RuleActionButton(
                  key: Key('recurring_edit_${rule.id}'),
                  icon: Icons.edit_outlined,
                  label: s.edit,
                  onTap: busy ? null : onEdit,
                ),
                _RuleActionButton(
                  key: Key('recurring_delete_${rule.id}'),
                  icon: Icons.delete_outline_rounded,
                  label: s.delete,
                  foreground: AppColors.danger,
                  onTap: busy ? null : onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RuleActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? foreground;

  const _RuleActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final fg = onTap == null ? AppColors.muted : (foreground ?? AppColors.ink2);
    return HumPressable(
      onTap: onTap,
      fill: AppColors.card,
      edgeColor: AppColors.edge,
      borderRadius: BorderRadius.circular(10),
      edgeHeight: 2,
      grain: 0.4,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Rule editor sheet
// ---------------------------------------------------------------------------

Future<bool?> showRecurringRuleEditor(
  BuildContext context, {
  RecurringRule? rule,
}) {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => _RecurringRuleEditorSheet(rule: rule),
  );
}

class _RecurringRuleEditorSheet extends ConsumerStatefulWidget {
  final RecurringRule? rule;

  const _RecurringRuleEditorSheet({this.rule});

  @override
  ConsumerState<_RecurringRuleEditorSheet> createState() =>
      _RecurringRuleEditorSheetState();
}

class _RecurringRuleEditorSheetState
    extends ConsumerState<_RecurringRuleEditorSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late EntryType _type;
  String? _groupId;
  late RecurrenceFrequency _frequency;
  late DateTime _startDate;
  String? _endOn;
  late String _mode;
  late bool _reminderEnabled;
  late int _reminderDays;
  String? _error;
  bool _busy = false;

  bool get _isEditing => widget.rule != null;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    final service = ref.read(ledgerServiceProvider);
    final parsedType = entryTypeFromKey(rule?.kind);
    _type = parsedType == EntryType.income
        ? EntryType.income
        : EntryType.expense;
    _amountController = TextEditingController(
      text: rule != null && rule.amount > 0 ? rule.amount.toString() : '',
    );
    _noteController = TextEditingController(text: rule?.note ?? '');
    _frequency = rule != null
        ? recurrenceFrequencyFromKey(rule.frequency)
        : RecurrenceFrequency.monthly;
    final today = dateOnly(service.now);
    _startDate = rule != null && isDateKeyValid(rule.startOn)
        ? parseDateKey(rule.startOn)
        : today;
    _endOn = rule?.endOn != null && isDateKeyValid(rule!.endOn!)
        ? rule.endOn
        : null;
    _mode = rule?.mode == recurringModeReview
        ? recurringModeReview
        : recurringModeAuto;
    _reminderEnabled = rule?.reminderDaysBefore != null;
    _reminderDays = rule?.reminderDaysBefore ?? 1;
    final groups =
        ref.read(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final active = _activeGroups(groups);
    _groupId = rule?.groupId ?? (active.isEmpty ? null : active.first.id);
  }

  @override
  void dispose() {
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

  List<int> get _reminderOptions {
    final existing = widget.rule?.reminderDaysBefore;
    final options = <int>[0, 1, 3, 7];
    if (existing != null && !options.contains(existing)) options.add(existing);
    return options;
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

  Future<void> _pickStartDate() async {
    final today = dateOnly(ref.read(ledgerServiceProvider).now);
    final lastDate = DateTime(today.year + 2, today.month, today.day);
    var initial = _startDate.isBefore(today) ? today : _startDate;
    if (initial.isAfter(lastDate)) initial = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = dateOnly(picked);
      if (_endOn != null && _endOn!.compareTo(dateKey(_startDate)) < 0) {
        _endOn = null;
      }
      _error = null;
    });
  }

  Future<void> _pickEndDate() async {
    final startKey = _isEditing ? widget.rule!.startOn : dateKey(_startDate);
    final start = isDateKeyValid(startKey)
        ? parseDateKey(startKey)
        : dateOnly(ref.read(ledgerServiceProvider).now);
    final lastDate = DateTime(start.year + 5, start.month, start.day);
    var initial = start;
    if (_endOn != null && isDateKeyValid(_endOn!)) {
      final parsed = parseDateKey(_endOn!);
      if (!parsed.isBefore(start) && !parsed.isAfter(lastDate)) {
        initial = parsed;
      }
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: start,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _endOn = dateKey(dateOnly(picked));
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = context.s;
    final rS = context.rS;
    final locale = context.localeCode;
    final trimmedAmount = _amountController.text.trim();
    final amount = evaluateAmountExpression(trimmedAmount);
    if (amount == null) {
      final message = trimmedAmount.isEmpty
          ? rS.amountRequired
          : rS.amountExpressionError(
              validateAmountExpression(trimmedAmount) ?? 'invalidAmount',
            );
      setState(() => _error = message);
      return;
    }
    final groups =
        ref.read(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final groupId = _type == EntryType.expense
        ? _effectiveGroupId(groups)
        : null;
    if (_type == EntryType.expense && groupId == null) {
      setState(() => _error = rS.pickGroupError);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final service = _service();
    final reminder = _reminderEnabled ? _reminderDays : null;
    final note = _noteController.text.trim();
    try {
      if (_isEditing) {
        await service.updateRule(
          widget.rule!.id,
          type: _type,
          amount: amount,
          groupId: _type == EntryType.expense ? groupId : null,
          note: note,
          mode: _mode,
          reminderDaysBefore: reminder,
          endOn: _endOn,
        );
      } else {
        await service.createRule(
          type: _type,
          amount: amount,
          groupId: _type == EntryType.expense ? groupId : null,
          note: note,
          frequency: _frequency,
          startOn: dateKey(_startDate),
          endOn: _endOn,
          mode: _mode,
          reminderDaysBefore: reminder,
        );
      }
      try {
        await service.processDue();
      } catch (_) {
        // Best-effort so a rule starting today materializes immediately.
      }
      await _resyncReminders(locale);
      if (!mounted) return;
      showAppSnack(context, rS.ruleSavedSnack);
      Navigator.of(context).pop(true);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = rS.recurringErrorMessage(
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

  RecurringService _service() => RecurringService(
    ref.read(databaseProvider),
    ref.read(ledgerServiceProvider),
  );

  Future<void> _resyncReminders(String localeCode) async {
    try {
      final coordinator = ref.read(reminderCoordinatorProvider);
      await coordinator.resync(localeCode: localeCode);
    } catch (_) {
      // Reminder scheduling is best-effort and must never block saving.
    }
  }

  String _scheduleSummary(RecurringStrings rS, String locale) {
    final freqLabel = rS.frequencyLabel(recurrenceFrequencyKey(_frequency));
    final scheduleText = _frequency == RecurrenceFrequency.weekly
        ? rS.scheduleWeekly(rS.weekdayName(_startDate.weekday))
        : rS.scheduleMonthly(_startDate.day);
    final startText = formatDate(dateKey(_startDate), locale);
    return '$freqLabel, $scheduleText, ${rS.startDateSummary(startText)}';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final rS = context.rS;
    final theme = Theme.of(context);
    final locale = context.localeCode;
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
    final selectedArchived =
        selectedGroup != null && selectedGroup.archivedAt != null;
    final selectedMissing =
        _type == EntryType.expense && _groupId != null && selectedGroup == null;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _isEditing ? rS.editorEditTitle : rS.editorNewTitle,
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _EditorLabel(rS.typeLabel),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      HumSelectPill(
                        key: const Key('recurring_type_expense'),
                        label: s.typeExpense,
                        selected: _type == EntryType.expense,
                        onTap: _busy
                            ? null
                            : () => setState(() {
                                _type = EntryType.expense;
                                _error = null;
                              }),
                      ),
                      HumSelectPill(
                        key: const Key('recurring_type_income'),
                        label: s.typeIncome,
                        selected: _type == EntryType.income,
                        onTap: _busy
                            ? null
                            : () => setState(() {
                                _type = EntryType.income;
                                _error = null;
                              }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _EditorLabel(rS.amountLabel),
                  const SizedBox(height: 8),
                  AmountExpressionField(
                    key: const Key('recurring_amount'),
                    controller: _amountController,
                    hint: rS.amountHint,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  if (_type == EntryType.expense) ...[
                    const SizedBox(height: 18),
                    _EditorLabel(rS.groupLabel),
                    const SizedBox(height: 8),
                    _GroupPicker(
                      pickerKey: const Key('recurring_group_picker'),
                      onTap: _busy ? null : _pickGroup,
                      selectedGroup: selectedGroup,
                      text: selectedGroup?.name ?? rS.selectGroup,
                    ),
                    if (selectedArchived) ...[
                      const SizedBox(height: 6),
                      Text(
                        rS.groupArchivedWarning,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                    ] else if (selectedMissing) ...[
                      const SizedBox(height: 6),
                      Text(
                        rS.groupUnavailable,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 18),
                  _EditorLabel(rS.noteLabel),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('recurring_note'),
                    controller: _noteController,
                    maxLength: 200,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: rS.noteHint,
                      counterText: '',
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 18),
                  _EditorLabel(rS.scheduleLabel),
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
                              const Icon(
                                Icons.event_repeat_rounded,
                                size: 18,
                                color: AppColors.ink2,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _scheduleSummary(rS, locale),
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            rS.scheduleLocked,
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
                          key: const Key('recurring_frequency_monthly'),
                          label: rS.frequencyMonthly,
                          selected: _frequency == RecurrenceFrequency.monthly,
                          onTap: _busy
                              ? null
                              : () => setState(() {
                                  _frequency = RecurrenceFrequency.monthly;
                                  _error = null;
                                }),
                        ),
                        HumSelectPill(
                          key: const Key('recurring_frequency_weekly'),
                          label: rS.frequencyWeekly,
                          selected: _frequency == RecurrenceFrequency.weekly,
                          onTap: _busy
                              ? null
                              : () => setState(() {
                                  _frequency = RecurrenceFrequency.weekly;
                                  _error = null;
                                }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    HumDateButton(
                      key: const Key('recurring_start_date'),
                      label: rS.startDateLabel,
                      value: formatDate(dateKey(_startDate), locale),
                      onTap: _pickStartDate,
                    ),
                    const SizedBox(height: 6),
                    Text(rS.scheduleHelper, style: theme.textTheme.bodySmall),
                  ],
                  const SizedBox(height: 12),
                  HumDateButton(
                    key: const Key('recurring_end_date'),
                    label: rS.endDateLabel,
                    value: _endOn == null
                        ? rS.noEndDate
                        : formatDate(_endOn!, locale),
                    onTap: _pickEndDate,
                  ),
                  if (_endOn != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const Key('recurring_end_date_clear'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.muted,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _endOn = null;
                                _error = null;
                              }),
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: Text(rS.clearEndDate),
                      ),
                    ),
                  const SizedBox(height: 18),
                  _EditorLabel(rS.modeFieldLabel),
                  const SizedBox(height: 8),
                  _ModeOption(
                    optionKey: const Key('recurring_mode_auto'),
                    title: rS.modeAuto,
                    subtitle: rS.modeAutoHint,
                    selected: _mode == recurringModeAuto,
                    onTap: _busy
                        ? null
                        : () => setState(() {
                            _mode = recurringModeAuto;
                            _error = null;
                          }),
                  ),
                  const SizedBox(height: 8),
                  _ModeOption(
                    optionKey: const Key('recurring_mode_review'),
                    title: rS.modeReview,
                    subtitle: rS.modeReviewHint,
                    selected: _mode == recurringModeReview,
                    onTap: _busy
                        ? null
                        : () => setState(() {
                            _mode = recurringModeReview;
                            _error = null;
                          }),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _EditorLabel(rS.reminderLabelTitle),
                            const SizedBox(height: 2),
                            Text(
                              rS.reminderHint,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        key: const Key('recurring_reminder_switch'),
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
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final days in _reminderOptions)
                          HumSelectPill(
                            key: Key('recurring_reminder_$days'),
                            label: rS.reminderOptionLabel(days),
                            selected: _reminderDays == days,
                            dense: true,
                            onTap: _busy
                                ? null
                                : () => setState(() {
                                    _reminderDays = days;
                                    _error = null;
                                  }),
                          ),
                      ],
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
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: AppColors.danger,
                          ),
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
                  const SizedBox(height: 22),
                  HumPressButton(
                    key: const Key('recurring_save'),
                    label: _isEditing ? rS.saveChanges : rS.saveRule,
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
    return Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontSize: 14, color: AppColors.ink2),
    );
  }
}

class _GroupPicker extends StatelessWidget {
  final Key? pickerKey;
  final VoidCallback? onTap;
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
    final selected = selectedGroup;
    return HumPressable(
      key: pickerKey,
      onTap: onTap,
      fill: AppColors.card,
      edgeColor: AppColors.edge,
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
            const Icon(Icons.folder_outlined, size: 19, color: AppColors.muted),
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
                color: selected == null ? AppColors.muted : AppColors.ink,
              ),
            ),
          ),
          const Icon(
            Icons.expand_more_rounded,
            color: AppColors.muted,
            size: 20,
          ),
        ],
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  final Key? optionKey;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  const _ModeOption({
    this.optionKey,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HumPressable(
      key: optionKey,
      onTap: onTap,
      fill: selected ? AppColors.pear : AppColors.card,
      edgeColor: selected ? AppColors.pearDeep : AppColors.edge,
      borderRadius: BorderRadius.circular(14),
      edgeHeight: 3,
      grain: selected ? 1 : 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 19,
              color: selected ? AppColors.ink : AppColors.muted,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink2,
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
