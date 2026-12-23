import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/database.dart';
import '../domain/models.dart';
import '../domain/period_math.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

Future<bool?> showCycleFormSheet(
  BuildContext context, {
  required ExpenseGroup group,
}) {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => CycleFormSheet(group: group),
  );
}

/// One line in a cycle preview list.
class CyclePreviewLine {
  final String label;
  final PeriodRange range;
  final bool transition;

  const CyclePreviewLine({
    required this.label,
    required this.range,
    this.transition = false,
  });
}

/// Paper box listing cycle ranges with a label column on the left.
class CyclePreviewCard extends StatelessWidget {
  final List<CyclePreviewLine> lines;
  final String? note;

  const CyclePreviewCard({super.key, required this.lines, this.note});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.paper2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (note != null) ...[
            Text(note!, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
          ],
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) const SizedBox(height: 9),
            _CyclePreviewRow(line: lines[i]),
          ],
        ],
      ),
    );
  }
}

class _CyclePreviewRow extends StatelessWidget {
  final CyclePreviewLine line;

  const _CyclePreviewRow({required this.line});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final palette = context.hum;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 86,
          child: Text(
            line.label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: line.transition ? palette.ink2 : palette.muted,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            formatPeriodLabel(line.range.startKey, line.range.endKey, locale),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: line.transition ? FontWeight.w500 : FontWeight.w600,
            ),
          ),
        ),
        if (line.transition) ...[
          const SizedBox(width: 6),
          Pill(
            label: s.periodTransitionLabel,
            foreground: palette.ink2,
            background: palette.sugar,
          ),
        ],
      ],
    );
  }
}

class CycleFormSheet extends ConsumerStatefulWidget {
  final ExpenseGroup group;

  const CycleFormSheet({super.key, required this.group});

  @override
  ConsumerState<CycleFormSheet> createState() => _CycleFormSheetState();
}

class _CycleFormSheetState extends ConsumerState<CycleFormSheet> {
  late DateTime _cycleStart;
  CycleChangePreview? _preview;
  int _previewToken = 0;
  bool _loadingPreview = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = dateOnly(ref.read(ledgerServiceProvider).now);
    final anchorKey = widget.group.cycleStartDate;
    _cycleStart = anchorKey != null && isDateKeyValid(anchorKey)
        ? parseDateKey(anchorKey)
        : DateTime(now.year, now.month, 1);
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    final token = ++_previewToken;
    if (_loadingPreview) {
      _error = null;
    } else {
      setState(() {
        _loadingPreview = true;
        _error = null;
      });
    }
    try {
      final preview = await ref
          .read(ledgerServiceProvider)
          .previewMonthlyCycleChange(widget.group.id, dateKey(_cycleStart));
      if (!mounted || token != _previewToken) return;
      setState(() {
        _preview = preview;
        _loadingPreview = false;
      });
    } on LedgerException catch (error) {
      if (!mounted || token != _previewToken) return;
      final s = context.s;
      setState(() {
        _preview = null;
        _loadingPreview = false;
        _error = s.ledgerError(error.code, error.detail);
      });
    } catch (_) {
      if (!mounted || token != _previewToken) return;
      final message = context.s.genericError;
      setState(() {
        _preview = null;
        _loadingPreview = false;
        _error = message;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _cycleStart,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _cycleStart = picked;
      _error = null;
    });
    await _loadPreview();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = context.s;
    final service = ref.read(ledgerServiceProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await service.updateMonthlyCycle(widget.group.id, dateKey(_cycleStart));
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
    final palette = context.hum;
    final theme = Theme.of(context);
    final locale = context.localeCode;
    final preview = _preview;

    final lines = <CyclePreviewLine>[];
    String? note;
    if (preview != null) {
      if (preview.immediate) {
        note = s.cycleImmediateNote;
        for (var i = 0; i < preview.newPeriods.length; i++) {
          lines.add(
            CyclePreviewLine(
              label: i == 0
                  ? s.cyclePreviewPeriod
                  : (i == 1 ? s.cyclePreviewNext : ''),
              range: preview.newPeriods[i],
            ),
          );
        }
      } else {
        note = s.cycleFutureNote;
        if (preview.latestExisting != null) {
          lines.add(
            CyclePreviewLine(
              label: s.cyclePreviewPeriod,
              range: preview.latestExisting!,
            ),
          );
        }
        if (preview.transition != null) {
          lines.add(
            CyclePreviewLine(
              label: s.cyclePreviewTransition,
              range: preview.transition!,
              transition: true,
            ),
          );
        }
        for (var i = 0; i < preview.newPeriods.length; i++) {
          lines.add(
            CyclePreviewLine(
              label: i == 0 ? s.cyclePreviewNext : '',
              range: preview.newPeriods[i],
            ),
          );
        }
      }
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: s.cycleFormTitle),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.cycleFormStartLabel,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    color: palette.ink2,
                  ),
                ),
                const SizedBox(height: 8),
                HumDateButton(
                  key: const Key('cycle_start_date'),
                  label: s.groupCycleStartLabel,
                  value: formatDate(dateKey(_cycleStart), locale),
                  onTap: _pickDate,
                ),
                const SizedBox(height: 6),
                Text(s.groupCycleHelper, style: theme.textTheme.bodySmall),
                const SizedBox(height: 16),
                if (lines.isNotEmpty)
                  CyclePreviewCard(lines: lines, note: note)
                else if (_loadingPreview)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: palette.dangerSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: palette.danger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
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
                const SizedBox(height: 24),
                HumPressButton(
                  key: const Key('cycle_submit'),
                  label: s.cycleSave,
                  icon: Icons.check_rounded,
                  loading: _busy,
                  onPressed: (_busy || _loadingPreview || _preview == null)
                      ? null
                      : _submit,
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
