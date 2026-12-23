import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../domain/insights.dart';
import '../domain/period_math.dart';
import '../l10n/strings.dart';
import '../l10n/strings_goals.dart';
import '../state/providers.dart';
import 'goals_widgets.dart';
import 'group_detail_screen.dart';
import 'group_form_sheet.dart';
import 'hum.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

enum _GroupPhase { active, upcoming, completed }

class _GroupDisplay {
  final ExpenseGroup group;
  final List<GroupPeriod> periods;
  final GroupPeriod? currentPeriod;
  final GroupPeriod? upcomingPeriod;
  final int spent;
  final int daysLeft;
  final _GroupPhase phase;
  final GroupSafeToSpend? safe;

  const _GroupDisplay({
    required this.group,
    required this.periods,
    required this.currentPeriod,
    required this.upcomingPeriod,
    required this.spent,
    required this.daysLeft,
    required this.phase,
    required this.safe,
  });

  int get budget => currentPeriod?.budgetAmount ?? 0;
}

class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key});

  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  bool _showArchived = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(ledgerServiceProvider).ensureMonthlyPeriods().catchError((_) {});
    });
  }

  Future<void> _openNewGroup() async {
    await showGroupFormSheet(context);
  }

  Future<void> _restoreGroup(ExpenseGroup group) async {
    final s = context.s;
    try {
      await ref.read(ledgerServiceProvider).setGroupArchived(group.id, false);
      if (mounted) showAppSnack(context, s.groupRestoreDone);
    } catch (_) {
      if (mounted) showAppSnack(context, s.genericError);
    }
  }

  void _openSettings() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final groupsAsync = ref.watch(groupsProvider);
    final periodsAsync = ref.watch(periodsProvider);
    final entriesAsync = ref.watch(ledgerEntriesProvider);

    final groups = groupsAsync.valueOrNull ?? const <ExpenseGroup>[];
    final periods = periodsAsync.valueOrNull ?? const <GroupPeriod>[];
    final entries = entriesAsync.valueOrNull ?? const <LedgerEntry>[];
    final service = ref.watch(ledgerServiceProvider);
    final now = service.now;
    final todayKey = dateKey(now);

    final loading =
        (groupsAsync.isLoading && groups.isEmpty) ||
        (periodsAsync.isLoading && periods.isEmpty && groups.isNotEmpty);

    final activeGroups = groups.where((g) => g.archivedAt == null).toList();
    final archivedGroups = groups.where((g) => g.archivedAt != null).toList();
    final safeByGroup = {
      for (final row in computeSafeToSpend(
        groups: activeGroups,
        periods: periods,
        entries: entries,
        today: now,
      ).groups)
        row.groupId: row,
    };
    final displays = [
      for (final group in activeGroups)
        _displayFor(group, periods, entries, todayKey, safeByGroup[group.id]),
    ];
    final active = displays
        .where((d) => d.phase == _GroupPhase.active)
        .toList();
    final upcoming = displays
        .where((d) => d.phase == _GroupPhase.upcoming)
        .toList();
    final completed = displays
        .where((d) => d.phase == _GroupPhase.completed)
        .toList();
    // Newest groups were assigned the highest sortOrder and appear on top.
    int byDisplayOrder(_GroupDisplay a, _GroupDisplay b) =>
        b.group.sortOrder.compareTo(a.group.sortOrder);
    active.sort(byDisplayOrder);
    upcoming.sort(byDisplayOrder);
    completed.sort(byDisplayOrder);

    final children = <Widget>[];
    if (loading) {
      children.add(
        const Padding(
          padding: EdgeInsets.only(top: 120),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (activeGroups.isEmpty && archivedGroups.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 48),
          child: EmptyState(
            glyph: 'G',
            field: palette.sugar,
            title: s.groupEmptyTitle,
            body: s.groupEmptyBody,
            action: HumPressButton(
              label: s.groupAdd,
              icon: Icons.add_rounded,
              onPressed: _openNewGroup,
            ),
          ),
        ),
      );
      children.add(const SizedBox(height: 8));
      children.add(GoalsSection(showArchived: _showArchived));
    } else {
      if (active.isNotEmpty) {
        children.add(SectionHeader(title: s.groupActive));
        for (final display in active) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _GroupCard(
                display: display,
                todayKey: todayKey,
                onTap: () => _openDetail(display.group.id),
              ),
            ),
          );
        }
      }
      children.add(GoalsSection(showArchived: _showArchived));
      if (upcoming.isNotEmpty) {
        children.add(SectionHeader(title: s.groupUpcoming));
        for (final display in upcoming) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _GroupCard(
                display: display,
                todayKey: todayKey,
                onTap: () => _openDetail(display.group.id),
              ),
            ),
          );
        }
      }
      if (completed.isNotEmpty) {
        children.add(SectionHeader(title: s.groupCompleted));
        for (final display in completed) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _GroupCard(
                display: display,
                todayKey: todayKey,
                onTap: () => _openDetail(display.group.id),
              ),
            ),
          );
        }
      }
      if (active.isEmpty && upcoming.isEmpty && completed.isEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: EmptyState(
              glyph: 'G',
              field: palette.sugar,
              title: s.groupEmptyTitle,
              body: s.groupEmptyBody,
              action: HumPressButton(
                label: s.groupAdd,
                icon: Icons.add_rounded,
                onPressed: _openNewGroup,
              ),
            ),
          ),
        );
      }
      if (_showArchived) {
        children.add(SectionHeader(title: s.groupArchived));
        if (archivedGroups.isEmpty) {
          children.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                s.groupArchivedEmpty,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          );
        } else {
          for (final group in archivedGroups) {
            children.add(
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ArchivedGroupCard(
                  group: group,
                  onTap: () => _openDetail(group.id),
                  onRestore: () => _restoreGroup(group),
                ),
              ),
            );
          }
        }
      }
    }

    return Scaffold(
      backgroundColor: palette.transparent,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: HumPressButton(
          label: s.groupAdd,
          icon: Icons.add_rounded,
          onPressed: _openNewGroup,
        ),
      ),
      body: Column(
        children: [
          AppScreenHeader(
            title: s.navGroups,
            subtitle: s.groupsSubtitle,
            actions: [
              CircleIconButton(
                icon: _showArchived
                    ? Icons.inventory_2_rounded
                    : Icons.inventory_2_outlined,
                tooltip: _showArchived
                    ? s.groupHideArchived
                    : s.groupShowArchived,
                background: _showArchived ? palette.pear : null,
                foreground: _showArchived ? palette.ink : null,
                onTap: () => setState(() => _showArchived = !_showArchived),
              ),
              CircleIconButton(
                icon: Icons.settings_outlined,
                tooltip: s.settingsTitle,
                onTap: _openSettings,
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  void _openDetail(String groupId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupDetailScreen(groupId: groupId),
      ),
    );
  }

  _GroupDisplay _displayFor(
    ExpenseGroup group,
    List<GroupPeriod> allPeriods,
    List<LedgerEntry> entries,
    String todayKey,
    GroupSafeToSpend? safe,
  ) {
    final periods = allPeriods.where((p) => p.groupId == group.id).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    GroupPeriod? current;
    GroupPeriod? upcoming;
    for (final period in periods) {
      if (keyInRange(todayKey, period.startDate, period.endDate)) {
        current = period;
      } else if (period.startDate.compareTo(todayKey) > 0) {
        if (upcoming == null ||
            period.startDate.compareTo(upcoming.startDate) < 0) {
          upcoming = period;
        }
      }
    }
    var spent = 0;
    if (current != null) {
      for (final entry in entries) {
        if (entry.periodId == current.id && entry.kind == 'expense') {
          spent += entry.amount;
        }
      }
    }
    final _GroupPhase phase;
    if (current != null) {
      phase = _GroupPhase.active;
    } else if (upcoming != null) {
      phase = _GroupPhase.upcoming;
    } else if (group.scheduleType == 'monthly' && periods.isEmpty) {
      // ensureMonthlyPeriods is about to create the current period.
      phase = _GroupPhase.active;
    } else {
      phase = _GroupPhase.completed;
    }
    final daysLeft = current == null
        ? 0
        : remainingDaysInPeriod(current.endDate, todayKey);
    return _GroupDisplay(
      group: group,
      periods: periods,
      currentPeriod: current,
      upcomingPeriod: upcoming,
      spent: spent,
      daysLeft: daysLeft,
      phase: phase,
      safe: safe,
    );
  }
}

class _GroupCard extends StatelessWidget {
  final _GroupDisplay display;
  final String todayKey;
  final VoidCallback onTap;

  const _GroupCard({
    required this.display,
    required this.todayKey,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final group = display.group;
    final period = display.currentPeriod;
    final upcoming = display.upcomingPeriod;
    final budget = display.budget;
    final spent = display.spent;

    String periodLine;
    String? daysLeftLabel;
    if (display.phase == _GroupPhase.active && period != null) {
      periodLine = formatPeriodLabel(period.startDate, period.endDate, locale);
      if (display.daysLeft > 0) {
        daysLeftLabel = s.groupDaysLeft(display.daysLeft);
      }
    } else if (display.phase == _GroupPhase.upcoming && upcoming != null) {
      periodLine = formatPeriodLabel(
        upcoming.startDate,
        upcoming.endDate,
        locale,
      );
    } else if (display.phase == _GroupPhase.active && period == null) {
      periodLine = s.loading;
    } else if (display.periods.isNotEmpty) {
      final last = display.periods.last;
      periodLine = formatPeriodLabel(last.startDate, last.endDate, locale);
    } else {
      periodLine = s.groupNoPeriods;
    }

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GroupMark(
                name: group.name,
                colorValue: group.colorValue,
                iconKey: group.iconKey,
                size: 48,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        Text(periodLine, style: theme.textTheme.bodySmall),
                        if (daysLeftLabel != null)
                          Text(
                            daysLeftLabel,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.ink2,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (display.phase == _GroupPhase.upcoming)
                Pill(
                  label: s.groupUpcoming,
                  foreground: palette.blue,
                  background: palette.sugar,
                )
              else if (display.phase == _GroupPhase.completed)
                Pill(
                  label: s.groupCompleted,
                  foreground: palette.muted,
                  background: palette.paper2,
                )
              else
                Icon(Icons.chevron_right_rounded, color: palette.muted),
            ],
          ),
          if (display.phase == _GroupPhase.active && period != null) ...[
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.groupSpentLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: palette.ink2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatRupiah(spent),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (budget <= 0)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 3),
                    child: _NoBudgetPill(),
                  ),
              ],
            ),
            if (budget > 0) ...[
              const SizedBox(height: 10),
              BudgetBar(ratio: spent / budget),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatRupiahCompact(spent)} / ${formatRupiahCompact(budget)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      spent > budget
                          ? s.groupOver(formatRupiah(spent - budget))
                          : s.groupRemaining(formatRupiah(budget - spent)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: budgetStatusColor(spent / budget, palette),
                      ),
                    ),
                  ),
                ],
              ),
              if (display.safe != null) ...[
                const SizedBox(height: 7),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (display.safe!.overspent)
                      Text(
                        context.gS.safeOverspent,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.amberInk,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else ...[
                      Text(
                        context.gS.safePerDay(
                          formatRupiah(display.safe!.dailyAmount),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.mintDeep,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        s.groupDaysLeft(display.safe!.daysLeft),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ],
          if (display.phase == _GroupPhase.upcoming && upcoming != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (upcoming.budgetAmount == null) const _NoBudgetPill(),
                const Spacer(),
                if (upcoming.budgetAmount != null)
                  Text(
                    '${s.groupBudgetLabel}: ${formatRupiah(upcoming.budgetAmount!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
              ],
            ),
          ],
          if (display.phase == _GroupPhase.completed) ...[
            const SizedBox(height: 10),
            Text(
              group.scheduleType == 'monthly'
                  ? s.groupMonthlyInfo(
                      formatDate(
                        group.cycleStartDate != null &&
                                isDateKeyValid(group.cycleStartDate!)
                            ? group.cycleStartDate!
                            : todayKey,
                        locale,
                      ),
                    )
                  : s.groupFixedInfo,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _NoBudgetPill extends StatelessWidget {
  const _NoBudgetPill();

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return Pill(
      label: context.s.groupNoBudget,
      foreground: palette.muted,
      background: palette.paper2,
    );
  }
}

class _ArchivedGroupCard extends StatelessWidget {
  final ExpenseGroup group;
  final VoidCallback onTap;
  final VoidCallback onRestore;

  const _ArchivedGroupCard({
    required this.group,
    required this.onTap,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          GroupMark(
            name: group.name,
            colorValue: group.colorValue,
            iconKey: group.iconKey,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(group.name, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  s.groupArchivedInfo,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: onRestore,
            icon: const Icon(Icons.unarchive_outlined, size: 17),
            label: Text(s.groupRestoreAction),
          ),
        ],
      ),
    );
  }
}
