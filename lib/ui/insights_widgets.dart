import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../domain/insights.dart';
import '../l10n/strings.dart';
import '../l10n/strings_insights.dart';
import '../state/providers.dart';
import 'hum.dart';
import 'recap_share_card.dart';
import 'theme.dart';
import 'widgets.dart';

/// AppSettings key storing the Monday date key of the week whose recap banner
/// the user dismissed.
const String weeklyRecapDismissedWeekKey = 'weekly_recap_dismissed_week';

List<LedgerEntry> _activeEntriesFrom(List<LedgerEntry> entries) => [
  for (final entry in entries)
    if (entry.deletedAt == null) entry,
];

String _expenseDetail({
  required LedgerEntry entry,
  required ExpenseGroup? group,
  required String locale,
}) {
  final lines = <String>[];
  final note = entry.note.trim();
  if (note.isNotEmpty) lines.add('"$note"');
  final meta = <String>[
    if (group != null) group.name,
    formatDate(entry.occurredOn, locale),
  ];
  if (meta.isNotEmpty) lines.add(meta.join(', '));
  return lines.join('\n');
}

Future<bool> _shareBoundaryPng({
  required GlobalKey boundaryKey,
  required String fileName,
  required String subject,
}) async {
  final renderObject = boundaryKey.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) return false;
  final image = await renderObject.toImage(pixelRatio: 2.5);
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return false;
    final bytes = byteData.buffer.asUint8List();
    if (bytes.isEmpty) return false;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'image/png')],
        fileNameOverrides: [fileName],
        subject: subject,
      ),
    );
    return true;
  } finally {
    image.dispose();
  }
}

Future<void> _dismissWeeklyRecap(WidgetRef ref, String weekKey) async {
  try {
    await ref
        .read(databaseProvider)
        .upsertSetting(weeklyRecapDismissedWeekKey, weekKey);
  } catch (_) {
    // Dismissal is best-effort; the banner simply stays if the write fails.
  }
}

// ---------------------------------------------------------------------------
// 1. Safe to spend
// ---------------------------------------------------------------------------

/// Compact paper strip for Chat showing today's total safe-to-spend amount.
class SafeToSpendStrip extends ConsumerWidget {
  const SafeToSpendStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final periods =
        ref.watch(periodsProvider).valueOrNull ?? const <GroupPeriod>[];
    final entries =
        ref.watch(ledgerEntriesProvider).valueOrNull ?? const <LedgerEntry>[];
    final today = dateOnly(ref.watch(ledgerServiceProvider).now);
    final summary = computeSafeToSpend(
      groups: groups,
      periods: periods,
      entries: _activeEntriesFrom(entries),
      today: today,
    );
    if (!summary.hasBudgetedGroups) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: HumPressable(
        key: const Key('safe_to_spend_strip'),
        onTap: () => showSafeToSpendSheet(context),
        fill: palette.pear,
        edgeColor: palette.pearDeep,
        borderRadius: BorderRadius.circular(18),
        edgeHeight: 4,
        grain: 1,
        padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ins.safeToday,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        ins.groupCount(summary.budgetedGroupCount),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.ink2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (summary.overspentGroupCount > 0)
                        Pill(
                          label: ins.overBudgetCount(
                            summary.overspentGroupCount,
                          ),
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
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      formatRupiah(summary.totalDaily),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                  ),
                  Text(
                    ins.perDaySuffix,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.ink2,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right_rounded, size: 20, color: palette.ink2),
          ],
        ),
      ),
    );
  }
}

Future<void> showSafeToSpendSheet(BuildContext context) async {
  return showAppSheet<void>(
    context: context,
    builder: (sheetContext) => const _SafeToSpendSheet(),
  );
}

class _SafeToSpendSheet extends ConsumerWidget {
  const _SafeToSpendSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ins = context.iS;
    final palette = context.hum;
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final periods =
        ref.watch(periodsProvider).valueOrNull ?? const <GroupPeriod>[];
    final entries =
        ref.watch(ledgerEntriesProvider).valueOrNull ?? const <LedgerEntry>[];
    final today = dateOnly(ref.watch(ledgerServiceProvider).now);
    final summary = computeSafeToSpend(
      groups: groups,
      periods: periods,
      entries: _activeEntriesFrom(entries),
      today: today,
    );
    final groupsById = {for (final g in groups) g.id: g};

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.84,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: ins.safeToday, subtitle: ins.safeSheetSubtitle),
          if (!summary.hasBudgetedGroups)
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: EmptyState(
                  glyph: 'Rp',
                  field: palette.pear,
                  title: ins.safeEmptyTitle,
                  body: ins.safeEmptyBody,
                ),
              ),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  _SafeTotalCard(summary: summary),
                  const SizedBox(height: 12),
                  for (var i = 0; i < summary.groups.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _SafeGroupCard(
                      row: summary.groups[i],
                      group: groupsById[summary.groups[i].groupId],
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

class _SafeTotalCard extends StatelessWidget {
  final SafeToSpendSummary summary;

  const _SafeTotalCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    return AppCard(
      color: palette.pear,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ins.totalPerDayLabel,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.ink2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatRupiah(summary.totalDaily),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                ins.perDaySuffix,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.ink2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                ins.groupCount(summary.budgetedGroupCount),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.ink2,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (summary.overspentGroupCount > 0)
                Pill(
                  label: ins.overBudgetCount(summary.overspentGroupCount),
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
    );
  }
}

class _SafeGroupCard extends StatelessWidget {
  final GroupSafeToSpend row;
  final ExpenseGroup? group;

  const _SafeGroupCard({required this.row, required this.group});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final name = group?.name ?? ins.groupFallback;
    final ratio = row.budget <= 0
        ? (row.spent > 0 ? 1.0 : 0.0)
        : row.spent / row.budget;
    final overAmount = row.spent - row.budget;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GroupMark(
                name: name,
                colorValue: group?.colorValue,
                iconKey: group?.iconKey,
                size: 38,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (row.overspent) ...[
                const SizedBox(width: 8),
                Pill(
                  label: ins.overBudgetBadge,
                  foreground: palette.danger,
                  background: palette.dangerSoft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          BudgetBar(
            ratio: ratio,
            color: row.overspent
                ? palette.danger
                : budgetStatusColor(ratio, palette),
            trackColor: palette.paper3,
            height: 6,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SafeMetric(
                  label: s.groupBudgetLabel,
                  value: formatRupiah(row.budget),
                ),
              ),
              Expanded(
                child: _SafeMetric(
                  label: s.groupSpentLabel,
                  value: formatRupiah(row.spent),
                ),
              ),
              Expanded(
                child: _SafeMetric(
                  label: row.overspent ? ins.overShort : ins.remainingShort,
                  value: formatRupiah(
                    row.overspent ? overAmount : row.remaining,
                  ),
                  valueColor: row.overspent ? palette.danger : palette.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.groupPerDay(formatRupiah(row.dailyAmount)),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                s.groupDaysLeft(row.daysLeft),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SafeMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _SafeMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor ?? palette.ink,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Weekly recap banner
// ---------------------------------------------------------------------------

/// Monday-only banner for Chat prompting the previous week's recap.
class WeeklyRecapBanner extends ConsumerWidget {
  const WeeklyRecapBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final today = dateOnly(ref.watch(ledgerServiceProvider).now);
    if (today.weekday != DateTime.monday) return const SizedBox.shrink();

    final settingsAsync = ref.watch(settingsProvider);
    if (!settingsAsync.hasValue) return const SizedBox.shrink();
    final currentWeekKey = weekStartKey(today);
    if (settingsAsync.value![weeklyRecapDismissedWeekKey] == currentWeekKey) {
      return const SizedBox.shrink();
    }

    final entries =
        ref.watch(ledgerEntriesProvider).valueOrNull ?? const <LedgerEntry>[];
    final recap = computeWeeklyRecap(
      entries: _activeEntriesFrom(entries),
      anchorDate: addDays(today, -7),
    );
    if (recap.transactionCount == 0) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: HumPressable(
        key: const Key('weekly_recap_banner'),
        onTap: () => showWeeklyRecapSheet(context),
        fill: palette.card,
        edgeColor: palette.edge,
        borderRadius: BorderRadius.circular(18),
        edgeHeight: 4,
        grain: 0.5,
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: palette.sandSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.insights_rounded,
                size: 18,
                color: palette.amberInk,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ins.weeklyRecapBannerTitle,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    ins.weeklyRecapBannerSpent(formatRupiah(recap.spent)),
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('weekly_recap_dismiss'),
              onPressed: () => _dismissWeeklyRecap(ref, currentWeekKey),
              icon: const Icon(Icons.close_rounded, size: 18),
              tooltip: ins.dismissTooltip,
              color: palette.ink2,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Weekly recap sheet
// ---------------------------------------------------------------------------

Future<void> showWeeklyRecapSheet(
  BuildContext context, {
  DateTime? anchorDate,
}) async {
  return showAppSheet<void>(
    context: context,
    builder: (sheetContext) => _WeeklyRecapSheet(anchorDate: anchorDate),
  );
}

class _WeeklyRecapSheet extends ConsumerStatefulWidget {
  final DateTime? anchorDate;

  const _WeeklyRecapSheet({this.anchorDate});

  @override
  ConsumerState<_WeeklyRecapSheet> createState() => _WeeklyRecapSheetState();
}

class _WeeklyRecapSheetState extends ConsumerState<_WeeklyRecapSheet> {
  final GlobalKey _shareKey = GlobalKey();
  bool _sharing = false;

  Future<void> _share() async {
    if (_sharing) return;
    final ins = context.iS;
    setState(() => _sharing = true);
    try {
      final ok = await _shareBoundaryPng(
        boundaryKey: _shareKey,
        fileName: 'broke_buddy_weekly_recap.png',
        subject: ins.shareWeeklySubject,
      );
      if (!ok && mounted) showAppSnack(context, ins.shareFailed);
    } catch (_) {
      if (mounted) showAppSnack(context, ins.shareFailed);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ins = context.iS;
    final locale = context.localeCode;
    final palette = context.hum;
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final allEntries =
        ref.watch(allLedgerEntriesProvider).valueOrNull ??
        const <LedgerEntry>[];
    final today = dateOnly(ref.watch(ledgerServiceProvider).now);
    final anchor = widget.anchorDate ?? addDays(today, -7);
    final recap = computeWeeklyRecap(
      entries: _activeEntriesFrom(allEntries),
      anchorDate: anchor,
    );
    final groupsById = {for (final g in groups) g.id: g};
    final rangeLabel = formatPeriodLabel(
      recap.weekStart,
      recap.weekEnd,
      locale,
    );
    final topGroup = recap.topGroupId == null
        ? null
        : groupsById[recap.topGroupId];
    final biggest = recap.biggestExpense;
    final biggestGroup = biggest?.groupId == null
        ? null
        : groupsById[biggest!.groupId];
    final delta = recap.deltaFromPrevious ?? 0;

    final rows = <RecapShareRow>[
      RecapShareRow(
        label: ins.topGroupLabel,
        value: recap.topGroupId == null
            ? ins.noneYet
            : formatRupiah(recap.topGroupSpent),
        detail:
            topGroup?.name ??
            (recap.topGroupId != null ? ins.groupFallback : null),
      ),
      RecapShareRow(
        label: ins.biggestExpenseLabel,
        value: biggest == null ? ins.noneYet : formatRupiah(biggest.amount),
        detail: biggest == null
            ? null
            : _expenseDetail(
                entry: biggest,
                group: biggestGroup,
                locale: locale,
              ),
      ),
      RecapShareRow(
        label: ins.noSpendDaysLabel,
        value: ins.noSpendDaysOfWeek(recap.noSpendDays),
      ),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: ins.weeklyRecapTitle, subtitle: rangeLabel),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RepaintBoundary(
                    key: _shareKey,
                    child: ColoredBox(
                      color: palette.paper,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: RecapShareCard(
                          title: ins.weeklyRecapTitle,
                          rangeLabel: rangeLabel,
                          spentLabel: ins.spentLabel,
                          spent: recap.spent,
                          incomeLabel: ins.incomeLabel,
                          income: recap.income,
                          netLabel: ins.netLabel,
                          net: recap.net,
                          rows: rows,
                          brandLabel: ins.brandName,
                          seed: 23,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _RecapDetailCard(
                    delta: _weeklyDeltaCopy(delta, ins, palette),
                    deltaTitle: ins.deltaVsLastWeek,
                    previousLabel: ins.previousWeekLabel,
                    previousAmount: formatRupiah(recap.previousSpent ?? 0),
                    transactionsLabel: ins.transactionsLabel,
                    transactionsValue: '${recap.transactionCount}',
                    noSpendLabel: ins.noSpendDaysLabel,
                    noSpendValue: ins.noSpendDaysOfWeek(recap.noSpendDays),
                  ),
                  const SizedBox(height: 14),
                  HumPressButton(
                    key: const Key('recap_share_button'),
                    label: ins.share,
                    icon: Icons.share_rounded,
                    onPressed: _sharing ? null : _share,
                    loading: _sharing,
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
// 4. Period recap sheet
// ---------------------------------------------------------------------------

Future<void> showPeriodRecapSheet(
  BuildContext context, {
  required ExpenseGroup group,
  required GroupPeriod period,
  required List<GroupPeriod> allPeriods,
  required List<LedgerEntry> entries,
  required DateTime today,
}) async {
  return showAppSheet<void>(
    context: context,
    builder: (sheetContext) => _PeriodRecapSheet(
      group: group,
      period: period,
      allPeriods: allPeriods,
      entries: entries,
      today: today,
    ),
  );
}

class _PeriodRecapSheet extends StatefulWidget {
  final ExpenseGroup group;
  final GroupPeriod period;
  final List<GroupPeriod> allPeriods;
  final List<LedgerEntry> entries;
  final DateTime today;

  const _PeriodRecapSheet({
    required this.group,
    required this.period,
    required this.allPeriods,
    required this.entries,
    required this.today,
  });

  @override
  State<_PeriodRecapSheet> createState() => _PeriodRecapSheetState();
}

class _PeriodRecapSheetState extends State<_PeriodRecapSheet> {
  final GlobalKey _shareKey = GlobalKey();
  bool _sharing = false;

  Future<void> _share() async {
    if (_sharing) return;
    final ins = context.iS;
    setState(() => _sharing = true);
    try {
      final ok = await _shareBoundaryPng(
        boundaryKey: _shareKey,
        fileName: 'broke_buddy_period_recap.png',
        subject: ins.sharePeriodSubject,
      );
      if (!ok && mounted) showAppSnack(context, ins.shareFailed);
    } catch (_) {
      if (mounted) showAppSnack(context, ins.shareFailed);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ins = context.iS;
    final locale = context.localeCode;
    final palette = context.hum;
    final group = widget.group;
    final period = widget.period;
    final recap = computePeriodRecap(
      group: group,
      period: period,
      allPeriodsForGroup: [
        for (final candidate in widget.allPeriods)
          if (candidate.groupId == group.id) candidate,
      ],
      entries: _activeEntriesFrom(widget.entries),
      today: widget.today,
    );
    final rangeLabel = formatPeriodLabel(
      recap.startDate,
      recap.endDate,
      locale,
    );
    final biggest = recap.biggestExpense;
    final hasBudget = recap.budget != null;

    final badgeLabel = !hasBudget
        ? ins.noBudgetBadge
        : (recap.overBudget ? ins.overBudgetBadge : ins.withinBudgetBadge);
    final badgeForeground = !hasBudget
        ? palette.ink2
        : (recap.overBudget ? palette.danger : palette.mintDeep);
    final badgeBackground = !hasBudget
        ? palette.paper2
        : (recap.overBudget ? palette.dangerSoft : palette.mintSoft);

    final rows = <RecapShareRow>[
      if (hasBudget) ...[
        RecapShareRow(
          label: ins.budgetLabel,
          value: formatRupiah(recap.budget!),
        ),
        RecapShareRow(
          label: recap.overBudget ? ins.overShort : ins.remainingShort,
          value: formatRupiah(
            recap.overBudget
                ? recap.spent - recap.budget!
                : (recap.remainingBudget ?? 0),
          ),
          valueColor: recap.overBudget ? palette.danger : palette.ink,
        ),
      ] else
        RecapShareRow(label: ins.budgetLabel, value: ins.noBudgetBadge),
      RecapShareRow(
        label: ins.biggestExpenseLabel,
        value: biggest == null ? ins.noneYet : formatRupiah(biggest.amount),
        detail: biggest == null
            ? null
            : _expenseDetail(entry: biggest, group: group, locale: locale),
      ),
      RecapShareRow(label: ins.noSpendDaysLabel, value: '${recap.noSpendDays}'),
    ];

    final previousSpent = recap.previousSpent;
    final delta = recap.deltaFromPrevious ?? 0;
    final deltaCopy = previousSpent == null
        ? _DeltaCopy(
            icon: Icons.trending_flat_rounded,
            color: palette.muted,
            background: palette.paper2,
            text: ins.noPreviousPeriod,
          )
        : _periodDeltaCopy(delta, ins, palette);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: ins.periodRecapTitle,
            subtitle: '${group.name}, $rangeLabel',
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RepaintBoundary(
                    key: _shareKey,
                    child: ColoredBox(
                      color: palette.paper,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: RecapShareCard(
                          title: ins.periodRecapTitle,
                          rangeLabel: rangeLabel,
                          spentLabel: ins.spentBudgetLabel,
                          spent: recap.spent,
                          badgeLabel: badgeLabel,
                          badgeForeground: badgeForeground,
                          badgeBackground: badgeBackground,
                          groupName: group.name,
                          groupColorValue: group.colorValue,
                          groupIconKey: group.iconKey,
                          rows: rows,
                          brandLabel: ins.brandName,
                          seed: 37,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _RecapDetailCard(
                    delta: deltaCopy,
                    deltaTitle: ins.deltaVsPreviousPeriod,
                    previousLabel: ins.previousPeriodLabel,
                    previousAmount: previousSpent == null
                        ? ins.noneYet
                        : formatRupiah(previousSpent),
                    transactionsLabel: ins.transactionsLabel,
                    transactionsValue: '${recap.transactionCount}',
                    noSpendLabel: ins.noSpendDaysLabel,
                    noSpendValue: '${recap.noSpendDays}',
                  ),
                  const SizedBox(height: 14),
                  HumPressButton(
                    key: const Key('recap_share_button'),
                    label: ins.share,
                    icon: Icons.share_rounded,
                    onPressed: _sharing ? null : _share,
                    loading: _sharing,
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
// Recap detail helpers
// ---------------------------------------------------------------------------

class _DeltaCopy {
  final IconData icon;
  final Color color;
  final Color background;
  final String text;

  const _DeltaCopy({
    required this.icon,
    required this.color,
    required this.background,
    required this.text,
  });
}

_DeltaCopy _weeklyDeltaCopy(
  int delta,
  InsightsStrings ins,
  HumPalette palette,
) {
  if (delta > 0) {
    return _DeltaCopy(
      icon: Icons.trending_up_rounded,
      color: palette.danger,
      background: palette.dangerSoft,
      text: ins.deltaUpLastWeek(formatRupiah(delta)),
    );
  }
  if (delta < 0) {
    return _DeltaCopy(
      icon: Icons.trending_down_rounded,
      color: palette.mintDeep,
      background: palette.mintSoft,
      text: ins.deltaDownLastWeek(formatRupiah(-delta)),
    );
  }
  return _DeltaCopy(
    icon: Icons.trending_flat_rounded,
    color: palette.muted,
    background: palette.paper2,
    text: ins.deltaSameLastWeek,
  );
}

_DeltaCopy _periodDeltaCopy(
  int delta,
  InsightsStrings ins,
  HumPalette palette,
) {
  if (delta > 0) {
    return _DeltaCopy(
      icon: Icons.trending_up_rounded,
      color: palette.danger,
      background: palette.dangerSoft,
      text: ins.deltaUpPrevious(formatRupiah(delta)),
    );
  }
  if (delta < 0) {
    return _DeltaCopy(
      icon: Icons.trending_down_rounded,
      color: palette.mintDeep,
      background: palette.mintSoft,
      text: ins.deltaDownPrevious(formatRupiah(-delta)),
    );
  }
  return _DeltaCopy(
    icon: Icons.trending_flat_rounded,
    color: palette.muted,
    background: palette.paper2,
    text: ins.deltaSamePrevious,
  );
}

class _RecapDetailCard extends StatelessWidget {
  final _DeltaCopy delta;
  final String deltaTitle;
  final String previousLabel;
  final String previousAmount;
  final String transactionsLabel;
  final String transactionsValue;
  final String noSpendLabel;
  final String noSpendValue;

  const _RecapDetailCard({
    required this.delta,
    required this.deltaTitle,
    required this.previousLabel,
    required this.previousAmount,
    required this.transactionsLabel,
    required this.transactionsValue,
    required this.noSpendLabel,
    required this.noSpendValue,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: delta.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(delta.icon, size: 18, color: delta.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(deltaTitle, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 2),
                    Text(
                      delta.text,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: delta.color,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(previousLabel, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 2),
                  Text(previousAmount, style: theme.textTheme.titleSmall),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SafeMetric(
                  label: transactionsLabel,
                  value: transactionsValue,
                ),
              ),
              Expanded(
                child: _SafeMetric(label: noSpendLabel, value: noSpendValue),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. Summary insight cards
// ---------------------------------------------------------------------------

/// Compact safe-to-spend card shown in Summary.
class SafeToSpendSummaryCard extends StatelessWidget {
  final SafeToSpendSummary summary;
  final VoidCallback onTap;

  const SafeToSpendSummaryCard({
    super.key,
    required this.summary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    return AppCard(
      color: palette.pear,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ins.safeToday, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      ins.groupCount(summary.budgetedGroupCount),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.ink2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (summary.overspentGroupCount > 0)
                      Pill(
                        label: ins.overBudgetCount(summary.overspentGroupCount),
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    formatRupiah(summary.totalDaily),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
                ),
                Text(
                  ins.perDaySuffix,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.ink2,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 2),
          Icon(Icons.chevron_right_rounded, size: 20, color: palette.ink2),
        ],
      ),
    );
  }
}

/// Burn-rate forecast rows for active budgeted groups.
class ForecastSummaryCard extends StatelessWidget {
  final List<PeriodForecast> forecasts;
  final List<ExpenseGroup> groups;

  const ForecastSummaryCard({
    super.key,
    required this.forecasts,
    required this.groups,
  });

  @override
  Widget build(BuildContext context) {
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final groupsById = {for (final g in groups) g.id: g};
    final visible = forecasts.take(4).toList(growable: false);
    final remainingCount = forecasts.length - visible.length;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 18, color: palette.ink2),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  ins.forecastTitle,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: _ForecastRow(
                forecast: visible[i],
                group: groupsById[visible[i].groupId],
                locale: locale,
              ),
            ),
          ],
          if (remainingCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                ins.moreGroups(remainingCount),
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _ForecastRow extends StatelessWidget {
  final PeriodForecast forecast;
  final ExpenseGroup? group;
  final String locale;

  const _ForecastRow({
    required this.forecast,
    required this.group,
    required this.locale,
  });

  @override
  Widget build(BuildContext context) {
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final name = group?.name ?? ins.groupFallback;
    String statusText;
    Color statusFg;
    Color statusBg;
    if (forecast.overspentNow) {
      statusText = ins.forecastOverNow;
      statusFg = palette.danger;
      statusBg = palette.dangerSoft;
    } else if (forecast.onTrack) {
      statusText = ins.forecastOnTrack;
      statusFg = palette.mintDeep;
      statusBg = palette.mintSoft;
    } else if (forecast.runsOutOn != null) {
      statusText = ins.runsOutOn(formatDate(forecast.runsOutOn!, locale));
      statusFg = palette.amberInk;
      statusBg = palette.sandSoft;
    } else {
      statusText = ins.forecastOverProjected;
      statusFg = palette.amberInk;
      statusBg = palette.sandSoft;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupMark(
          name: name,
          colorValue: group?.colorValue,
          iconKey: group?.iconKey,
          size: 34,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: theme.textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    ins.projectedSpend(formatRupiah(forecast.projectedSpend)),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.ink2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Pill(
                    label: statusText,
                    foreground: statusFg,
                    background: statusBg,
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
      ],
    );
  }
}

/// A completed period recap entry shown in Summary.
typedef GroupPeriodRecap = ({ExpenseGroup group, GroupPeriod period});

/// Weekly recap entry point plus the latest completed period recaps.
class SummaryRecapCard extends StatelessWidget {
  final List<GroupPeriodRecap> recaps;
  final VoidCallback onWeeklyTap;
  final void Function(ExpenseGroup group, GroupPeriod period) onPeriodTap;

  const SummaryRecapCard({
    super.key,
    required this.recaps,
    required this.onWeeklyTap,
    required this.onPeriodTap,
  });

  @override
  Widget build(BuildContext context) {
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 18, color: palette.ink2),
              const SizedBox(width: 7),
              Expanded(
                child: Text(ins.recapTitle, style: theme.textTheme.titleMedium),
              ),
            ],
          ),
          const SizedBox(height: 10),
          HumPressable(
            key: const Key('summary_weekly_recap_button'),
            onTap: onWeeklyTap,
            fill: palette.pear,
            edgeColor: palette.pearDeep,
            borderRadius: BorderRadius.circular(14),
            edgeHeight: 3,
            grain: 1,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.date_range_rounded, size: 18, color: palette.ink),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ins.weeklyRecapButton,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: palette.ink),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (recaps.isEmpty)
            Text(ins.completedRecapsEmpty, style: theme.textTheme.bodySmall)
          else ...[
            Text(
              ins.completedRecapsLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.ink2,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            for (var i = 0; i < recaps.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              InkWell(
                key: Key('summary_period_recap_${recaps[i].period.id}'),
                onTap: () => onPeriodTap(recaps[i].group, recaps[i].period),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      GroupMark(
                        name: recaps[i].group.name,
                        colorValue: recaps[i].group.colorValue,
                        iconKey: recaps[i].group.iconKey,
                        size: 30,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              recaps[i].group.name,
                              style: theme.textTheme.titleSmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 1),
                            Text(
                              formatPeriodLabel(
                                recaps[i].period.startDate,
                                recaps[i].period.endDate,
                                locale,
                              ),
                              style: theme.textTheme.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: palette.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 6. Net debt trend
// ---------------------------------------------------------------------------

/// Compact six-month net-debt trend card with a mini bar chart.
class NetDebtTrendCard extends StatelessWidget {
  final NetDebtSeries series;

  const NetDebtTrendCard({super.key, required this.series});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final netNow = series.netNow;
    final netLabel = netNow > 0
        ? ins.netDebtLabel
        : (netNow < 0 ? ins.netReceivableLabel : ins.netZeroLabel);
    final netColor = netNow > 0
        ? palette.amberInk
        : (netNow < 0 ? palette.mintDeep : palette.ink);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      onTap: () => showNetDebtTrendSheet(context, series),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ins.netDebtTitle, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 1),
                    Text(ins.netDebtSubtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: palette.muted),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            netLabel,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.ink2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatRupiah(netNow.abs()),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: netColor,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SafeMetric(
                  label: s.debtsOwe,
                  value: formatRupiah(series.owedNow),
                  valueColor: palette.amberInk,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SafeMetric(
                  label: s.debtsReceivable,
                  value: formatRupiah(series.receivableNow),
                  valueColor: palette.mintDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _NetDebtChart(series: series, locale: locale, height: 56),
        ],
      ),
    );
  }
}

Future<void> showNetDebtTrendSheet(BuildContext context, NetDebtSeries series) {
  return showAppSheet<void>(
    context: context,
    builder: (sheetContext) => _NetDebtSheet(series: series),
  );
}

class _NetDebtSheet extends StatelessWidget {
  final NetDebtSeries series;

  const _NetDebtSheet({required this.series});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final ins = context.iS;
    final theme = Theme.of(context);
    final palette = context.hum;
    final locale = context.localeCode;
    final netNow = series.netNow;
    final netLabel = netNow > 0
        ? ins.netDebtLabel
        : (netNow < 0 ? ins.netReceivableLabel : ins.netZeroLabel);
    final netColor = netNow > 0
        ? palette.amberInk
        : (netNow < 0 ? palette.mintDeep : palette.ink);
    final points = series.points.reversed.toList(growable: false);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.84,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: ins.netDebtSheetTitle,
            subtitle: ins.netDebtSubtitle,
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                AppCard(
                  color: palette.paper2,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        netLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.ink2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatRupiah(netNow.abs()),
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: netColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _SafeMetric(
                              label: s.debtsOwe,
                              value: formatRupiah(series.owedNow),
                              valueColor: palette.amberInk,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _SafeMetric(
                              label: s.debtsReceivable,
                              value: formatRupiah(series.receivableNow),
                              valueColor: palette.mintDeep,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _NetDebtChart(series: series, locale: locale, height: 112),
                const SizedBox(height: 18),
                Text(ins.netDebtSeriesLabel, style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < points.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      formatMonthYear(
                                        parseDateKey(points[i].date),
                                        locale,
                                      ),
                                      style: theme.textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 3),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 2,
                                      children: [
                                        Text(
                                          '${s.debtsOwe}: ${formatRupiah(points[i].owed)}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        Text(
                                          '${s.debtsReceivable}: ${formatRupiah(points[i].receivable)}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    ins.netColumnLabel,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatRupiah(points[i].net),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: points[i].net > 0
                                          ? palette.amberInk
                                          : (points[i].net < 0
                                                ? palette.mintDeep
                                                : palette.ink),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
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

class _NetDebtChart extends StatelessWidget {
  final NetDebtSeries series;
  final String locale;
  final double height;

  const _NetDebtChart({
    required this.series,
    required this.locale,
    this.height = 56,
  });

  @override
  Widget build(BuildContext context) {
    final ins = context.iS;
    final theme = Theme.of(context);
    final points = series.points;
    if (points.isEmpty) return const SizedBox.shrink();
    var maxAbs = 0;
    for (final point in points) {
      final value = point.net.abs();
      if (value > maxAbs) maxAbs = value;
    }
    final firstMonth = formatMonthYear(parseDateKey(points.first.date), locale);
    final lastMonth = formatMonthYear(parseDateKey(points.last.date), locale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < points.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    label: ins.netBarSemantics(
                      formatMonthYear(parseDateKey(points[i].date), locale),
                      formatRupiah(points[i].net),
                    ),
                    child: _NetDebtBar(
                      point: points[i],
                      maxAbs: maxAbs,
                      height: height,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Expanded(
              child: Text(
                firstMonth,
                style: theme.textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (points.length > 1) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  lastMonth,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _NetDebtBar extends StatelessWidget {
  final NetDebtPoint point;
  final int maxAbs;
  final double height;

  const _NetDebtBar({
    required this.point,
    required this.maxAbs,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final net = point.net;
    final palette = context.hum;
    final half = (height - 2) / 2;
    double barHeight(int value) {
      if (maxAbs <= 0 || value <= 0) return 0;
      final scaled = (value / maxAbs) * half;
      return scaled < 3 ? 3 : scaled;
    }

    final topHeight = net > 0 ? barHeight(net) : 0.0;
    final bottomHeight = net < 0 ? barHeight(-net) : 0.0;
    final showTick = net == 0;

    return Column(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: topHeight > 0
                ? Container(
                    width: 14,
                    height: topHeight,
                    decoration: BoxDecoration(
                      color: palette.amberInk,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  )
                : showTick
                ? Container(
                    width: 14,
                    height: 2,
                    decoration: BoxDecoration(
                      color: palette.rule,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
        SizedBox(height: 2, child: ColoredBox(color: palette.paper3)),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: bottomHeight > 0
                ? Container(
                    width: 14,
                    height: bottomHeight,
                    decoration: BoxDecoration(
                      color: palette.mintDeep,
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(4),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}
