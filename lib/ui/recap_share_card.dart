import 'package:flutter/material.dart';

import '../core/formatters.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

/// One label/value line in the shareable recap card.
class RecapShareRow {
  final String label;
  final String value;
  final String? detail;
  final Color? valueColor;

  const RecapShareRow({
    required this.label,
    required this.value,
    this.detail,
    this.valueColor,
  });
}

/// Paper-styled recap card designed to be captured as a PNG and shared.
///
/// Used for both the weekly recap and the per-group period recap; callers pass
/// localized labels and rows so the card never hardcodes visible copy.
class RecapShareCard extends StatelessWidget {
  final String title;
  final String rangeLabel;
  final String spentLabel;
  final int spent;
  final String? incomeLabel;
  final int? income;
  final String? netLabel;
  final int? net;
  final String? badgeLabel;
  final Color? badgeForeground;
  final Color? badgeBackground;
  final String? groupName;
  final int? groupColorValue;
  final String? groupIconKey;
  final List<RecapShareRow> rows;
  final String brandLabel;
  final int seed;

  const RecapShareCard({
    super.key,
    required this.title,
    required this.rangeLabel,
    required this.spentLabel,
    required this.spent,
    this.incomeLabel,
    this.income,
    this.netLabel,
    this.net,
    this.badgeLabel,
    this.badgeForeground,
    this.badgeBackground,
    this.groupName,
    this.groupColorValue,
    this.groupIconKey,
    this.rows = const [],
    required this.brandLabel,
    this.seed = 23,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    return TornPaper(
      color: palette.card,
      tornBottom: true,
      amplitude: 6,
      tooth: 14,
      seed: seed,
      shadow: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (groupName != null) ...[
                  GroupMark(
                    name: groupName!,
                    colorValue: groupColorValue,
                    iconKey: groupIconKey,
                    size: 38,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleLarge,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (groupName != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          groupName!,
                          style: theme.textTheme.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 2),
                      Text(rangeLabel, style: theme.textTheme.bodySmall),
                      if (badgeLabel != null) ...[
                        const SizedBox(height: 6),
                        Pill(
                          label: badgeLabel!,
                          foreground: badgeForeground,
                          background: badgeBackground,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            PaperSurface(
              color: palette.pear,
              borderRadius: BorderRadius.circular(16),
              grain: 0.8,
              seed: seed + 3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        spentLabel,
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
                          formatRupiah(spent),
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 28,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.6,
                            color: palette.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (income != null || net != null) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (income != null && incomeLabel != null)
                    Expanded(
                      child: _ShareFigure(
                        label: incomeLabel!,
                        value: formatRupiah(income!),
                        valueColor: palette.mintDeep,
                      ),
                    ),
                  if (income != null && net != null) const SizedBox(width: 10),
                  if (net != null && netLabel != null)
                    Expanded(
                      child: _ShareFigure(
                        label: netLabel!,
                        value: '${net! > 0 ? '+' : ''}${formatRupiah(net!)}',
                        valueColor: net! < 0
                            ? palette.danger
                            : (net! > 0 ? palette.mintDeep : palette.ink),
                      ),
                    ),
                ],
              ),
            ],
            if (rows.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Divider(height: 1),
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rows[i].label,
                              style: theme.textTheme.bodySmall,
                            ),
                            if (rows[i].detail != null &&
                                rows[i].detail!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                rows[i].detail!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: palette.ink2,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(
                          rows[i].value,
                          textAlign: TextAlign.end,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: rows[i].valueColor ?? palette.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                TapeStrip(width: 38, angle: -0.05, color: palette.sand),
                const Spacer(),
                const BrandMark(size: 20),
                const SizedBox(width: 6),
                Text(
                  brandLabel,
                  style: TextStyle(
                    fontFamily: 'Chillax',
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    height: 1.15,
                    color: palette.ink2,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShareFigure extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _ShareFigure({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    return PaperSurface(
      color: palette.paper2,
      borderRadius: BorderRadius.circular(14),
      grain: 0.6,
      seed: 31,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: valueColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
