import 'package:flutter/material.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../domain/filter_state.dart';
import '../l10n/strings.dart';
import 'hum.dart';
import 'theme.dart';

export '../domain/filter_state.dart' show DateRangePreset;

/// Top-anchored filter panel that slides down over a dimmed backdrop.
Future<T?> showTopFilterPanel<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: context.hum.ink.withAlpha(90),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) {
      return Align(
        alignment: Alignment.topCenter,
        child: Material(
          color: dialogContext.hum.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.84,
            ),
            child: builder(dialogContext),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -1),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

class FilterPanelShell extends StatelessWidget {
  final String title;
  final VoidCallback onReset;
  final VoidCallback onApply;
  final List<Widget> children;

  const FilterPanelShell({
    super.key,
    required this.title,
    required this.onReset,
    required this.onApply,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
      child: PaperSurface(
        color: palette.paper,
        grain: 1,
        seed: 12,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 10, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleLarge),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: s.close,
                    icon: const Icon(Icons.close_rounded),
                    color: palette.ink,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: HumPressButton(
                        key: const Key('filter_reset'),
                        kind: HumButtonKind.secondary,
                        label: s.filterReset,
                        onPressed: onReset,
                        expand: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: HumPressButton(
                        key: const Key('filter_apply'),
                        label: s.filterApply,
                        icon: Icons.check_rounded,
                        onPressed: onApply,
                        expand: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FilterSectionLabel extends StatelessWidget {
  final String text;

  const FilterSectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: palette.ink2,
      ),
    );
  }
}

/// Resolved inclusive date range for a preset. Null means "all time".
(String startKey, String endKey)? resolveDateRangePreset(
  DateRangePreset preset,
  DateTime today, {
  String? customStart,
  String? customEnd,
}) {
  final d = dateOnly(today);
  switch (preset) {
    case DateRangePreset.today:
      final key = dateKey(d);
      return (key, key);
    case DateRangePreset.last7:
      return (dateKey(addDays(d, -6)), dateKey(d));
    case DateRangePreset.last30:
      return (dateKey(addDays(d, -29)), dateKey(d));
    case DateRangePreset.thisMonth:
      return (
        dateKey(DateTime(d.year, d.month, 1)),
        dateKey(DateTime(d.year, d.month + 1, 0)),
      );
    case DateRangePreset.lastMonth:
      return (
        dateKey(DateTime(d.year, d.month - 1, 1)),
        dateKey(DateTime(d.year, d.month, 0)),
      );
    case DateRangePreset.allTime:
      return null;
    case DateRangePreset.custom:
      if (customStart != null && customEnd != null) {
        return customStart.compareTo(customEnd) <= 0
            ? (customStart, customEnd)
            : (customEnd, customStart);
      }
      final key = dateKey(d);
      return (key, key);
  }
}

String datePresetLabel(AppStrings s, DateRangePreset preset) {
  return switch (preset) {
    DateRangePreset.today => s.rangeToday,
    DateRangePreset.last7 => s.range7,
    DateRangePreset.last30 => s.range30,
    DateRangePreset.thisMonth => s.rangeThisMonth,
    DateRangePreset.lastMonth => s.rangeLastMonth,
    DateRangePreset.allTime => s.filterAllTime,
    DateRangePreset.custom => s.rangeCustom,
  };
}

Future<(String, String)?> pickCustomDateRange(
  BuildContext context,
  DateTime today, {
  String? currentStart,
  String? currentEnd,
}) async {
  final d = dateOnly(today);
  final initialStart = currentStart != null && isDateKeyValid(currentStart)
      ? parseDateKey(currentStart)
      : addDays(d, -6);
  final initialEnd = currentEnd != null && isDateKeyValid(currentEnd)
      ? parseDateKey(currentEnd)
      : d;
  final picked = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2015),
    lastDate: DateTime(2100),
    initialDateRange: DateTimeRange(
      start: initialStart.isBefore(DateTime(2015))
          ? DateTime(2015)
          : initialStart,
      end: initialEnd.isAfter(DateTime(2100)) ? DateTime(2100) : initialEnd,
    ),
    saveText: context.s.filterApply,
  );
  if (picked == null) return null;
  return (dateKey(picked.start), dateKey(picked.end));
}

class DateRangePresetPills extends StatelessWidget {
  final DateRangePreset preset;
  final String? startKey;
  final String? endKey;
  final DateTime today;
  final bool includeAllTime;
  final ValueChanged<DateRangePreset> onPreset;
  final VoidCallback onPickCustom;

  const DateRangePresetPills({
    super.key,
    required this.preset,
    required this.startKey,
    required this.endKey,
    required this.today,
    this.includeAllTime = true,
    required this.onPreset,
    required this.onPickCustom,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final locale = context.localeCode;
    final options = [
      DateRangePreset.today,
      DateRangePreset.last7,
      DateRangePreset.last30,
      DateRangePreset.thisMonth,
      DateRangePreset.lastMonth,
      if (includeAllTime) DateRangePreset.allTime,
      DateRangePreset.custom,
    ];
    final resolved = preset == DateRangePreset.allTime
        ? null
        : resolveDateRangePreset(
            preset,
            today,
            customStart: startKey,
            customEnd: endKey,
          );
    final rangeText = resolved == null
        ? s.filterAllTime
        : resolved.$1 == resolved.$2
        ? formatDate(resolved.$1, locale)
        : formatPeriodLabel(resolved.$1, resolved.$2, locale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final option in options)
              HumSelectPill(
                key: Key('filter_date_${option.name}'),
                label: datePresetLabel(s, option),
                selected: preset == option,
                dense: true,
                icon: option == DateRangePreset.custom
                    ? Icons.calendar_month_rounded
                    : null,
                onTap: option == DateRangePreset.custom
                    ? onPickCustom
                    : () => onPreset(option),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.date_range_rounded, size: 17, color: palette.ink2),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                rangeText,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
