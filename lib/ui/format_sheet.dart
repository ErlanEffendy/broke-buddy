import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../domain/parser.dart';
import '../l10n/strings.dart';
import '../l10n/strings_aliases.dart';
import '../l10n/strings_templates.dart';
import '../state/providers.dart';
import 'group_helpers.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> showFormatSheet(
  BuildContext context, {
  required List<ExpenseGroup> groups,
  required List<GroupAlias> aliases,
  required ValueChanged<String> onInsert,
}) {
  return showAppSheet<void>(
    context: context,
    builder: (sheetContext) {
      return _FormatSheet(
        groups: groups,
        aliases: aliases,
        onPick: (text) {
          Navigator.of(sheetContext).pop();
          onInsert(text);
        },
      );
    },
  );
}

class _FormatSheet extends ConsumerWidget {
  final List<ExpenseGroup> groups;
  final List<GroupAlias> aliases;
  final ValueChanged<String> onPick;

  const _FormatSheet({
    required this.groups,
    required this.aliases,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final tS = context.tS;
    final alS = context.alS;
    final palette = context.hum;
    final theme = Theme.of(context);
    final people =
        ref.watch(peopleProvider).valueOrNull ?? const <Person>[];
    final personAliases =
        ref.watch(personAliasesProvider).valueOrNull ?? const <PersonAlias>[];
    final sortedPeople = [...people]..sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    final activeGroups = groups.where((g) => g.archivedAt == null).toList()
      ..sort((a, b) => b.sortOrder.compareTo(a.sortOrder));
    final firstGroup = activeGroups.isEmpty ? null : activeGroups.first;
    final groupTerm = firstGroup == null
        ? tS.defaultGroupTerm
        : chatTermForGroup(firstGroup, aliases);
    final expenseExample = '25rb $groupTerm ${s.formatExampleNote}';
    final sumExpressionExample =
        '25rb + 10rb $groupTerm ${s.formatExampleNote}';
    final splitExpressionExample = '90rb / 3 $groupTerm ${s.formatExampleNote}';

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: s.formatTitle, subtitle: s.formatSubtitle),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(context, s.formatFormulaLabel),
                  const SizedBox(height: 8),
                  PaperSurface(
                    color: palette.ink,
                    borderRadius: BorderRadius.circular(16),
                    seed: 41,
                    grain: 1,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: Text(
                          s.formatFormula,
                          style: TextStyle(
                            color: palette.paper,
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            height: 1.5,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(s.formatTapToUse, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 12),
                  _ExampleTile(
                    key: const Key('format_example_expense'),
                    code: expenseExample,
                    hint: s.typeExpense,
                    onTap: () => onPick(expenseExample),
                  ),
                  const SizedBox(height: 10),
                  _ExampleTile(
                    key: const Key('format_example_income'),
                    code: s.formatIncomeExample,
                    hint: s.formatIncomeHint,
                    onTap: () => onPick(s.formatIncomeExample),
                  ),
                  const SizedBox(height: 10),
                  _ExampleTile(
                    key: const Key('format_example_borrow'),
                    code: s.formatBorrowExample,
                    hint: s.formatBorrowHint,
                    onTap: () => onPick(s.formatBorrowExample),
                  ),
                  const SizedBox(height: 10),
                  _ExampleTile(
                    key: const Key('format_example_repay'),
                    code: s.formatRepayExample,
                    hint: s.formatRepayHint,
                    onTap: () => onPick(s.formatRepayExample),
                  ),
                  const SizedBox(height: 10),
                  _ExampleTile(
                    key: const Key('format_example_owe'),
                    code: s.formatOweExample,
                    hint: s.formatOweHint,
                    onTap: () => onPick(s.formatOweExample),
                  ),
                  const SizedBox(height: 10),
                  _ExampleTile(
                    key: const Key('format_example_owed'),
                    code: s.formatOwedExample,
                    hint: s.formatOwedHint,
                    onTap: () => onPick(s.formatOwedExample),
                  ),
                  const SizedBox(height: 10),
                  _ExampleTile(
                    key: const Key('format_example_collect'),
                    code: s.formatCollectExample,
                    hint: s.formatCollectHint,
                    onTap: () => onPick(s.formatCollectExample),
                  ),
                  const SizedBox(height: 20),
                  _label(context, s.formatAmountsTitle),
                  const SizedBox(height: 8),
                  const Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _CodeChip('25rb'),
                      _CodeChip('25k'),
                      _CodeChip('25.000'),
                      _CodeChip('Rp25.000'),
                      _CodeChip('1,5jt'),
                      _CodeChip('2juta'),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _label(context, tS.formatExpressionsTitle),
                  const SizedBox(height: 6),
                  Text(
                    tS.formatExpressionsBody,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.muted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _ExampleTile(
                    key: const Key('format_example_expression_sum'),
                    code: sumExpressionExample,
                    hint: tS.formatExpressionSumHint,
                    onTap: () => onPick(sumExpressionExample),
                  ),
                  const SizedBox(height: 10),
                  _ExampleTile(
                    key: const Key('format_example_expression_split'),
                    code: splitExpressionExample,
                    hint: tS.formatExpressionSplitHint,
                    onTap: () => onPick(splitExpressionExample),
                  ),
                  const SizedBox(height: 22),
                  _label(context, s.formatDatesTitle),
                  const SizedBox(height: 6),
                  Text(
                    s.formatDatesBody,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.muted,
                    ),
                  ),
                  const SizedBox(height: 22),
                  _label(context, s.formatGroupsTitle),
                  const SizedBox(height: 8),
                  if (activeGroups.isEmpty)
                    Text(
                      s.formatGroupsEmpty,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.muted,
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < activeGroups.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _FormatGroupRow(
                              group: activeGroups[i],
                              aliases: aliasesForGroup(
                                activeGroups[i].id,
                                aliases,
                              ),
                              onPick: onPick,
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 22),
                  _label(context, alS.formatPeopleTitle),
                  const SizedBox(height: 6),
                  Text(
                    alS.formatPeopleHint,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.muted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (sortedPeople.isEmpty)
                    Text(
                      alS.formatPeopleEmpty,
                      style: theme.textTheme.bodySmall,
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < sortedPeople.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _FormatPersonRow(
                              person: sortedPeople[i],
                              aliases: _personAliasesFor(
                                sortedPeople[i],
                                personAliases,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.sandSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 19,
                          color: palette.ink2,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.formatOneLine,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.ink2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.formatBorrowSpendNote,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, String text) {
    return Text(text, style: Theme.of(context).textTheme.titleSmall);
  }
}

class _CodeChip extends StatelessWidget {
  final String text;
  const _CodeChip(this.text);

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.paper2,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: palette.edge,
            offset: const Offset(0, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontWeight: FontWeight.w600,
          fontSize: 13,
          color: palette.ink,
        ),
      ),
    );
  }
}

class _ExampleTile extends StatelessWidget {
  final String code;
  final String hint;
  final VoidCallback onTap;

  const _ExampleTile({
    super.key,
    required this.code,
    required this.hint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return HumPressable(
      onTap: onTap,
      fill: palette.card,
      edgeColor: palette.edge,
      borderRadius: BorderRadius.circular(14),
      edgeHeight: 3,
      grain: 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  code,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(hint, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.north_west_rounded, size: 17, color: palette.muted),
        ],
      ),
    );
  }
}

class _FormatPersonRow extends StatelessWidget {
  final Person person;
  final List<String> aliases;

  const _FormatPersonRow({required this.person, required this.aliases});

  @override
  Widget build(BuildContext context) {
    final alS = context.alS;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GroupMark(name: person.name, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(person.name, style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                if (aliases.isEmpty)
                  Text(
                    alS.formatPersonNameOnly,
                    style: theme.textTheme.bodySmall,
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final alias in aliases) _AliasChip(text: alias),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

List<String> _personAliasesFor(Person person, List<PersonAlias> allAliases) {
  final canonical = normalizeAlias(person.name);
  final result = allAliases
      .where((a) => a.personId == person.id && a.alias != canonical)
      .map((a) => a.alias)
      .toList();
  result.sort((a, b) {
    final byLength = a.length.compareTo(b.length);
    return byLength != 0 ? byLength : a.compareTo(b);
  });
  return result;
}

class _FormatGroupRow extends StatelessWidget {
  final ExpenseGroup group;
  final List<GroupAlias> aliases;
  final ValueChanged<String> onPick;

  const _FormatGroupRow({
    required this.group,
    required this.aliases,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final primaryTerm = chatTermForGroup(group, aliases);
    final otherTerms = aliases
        .map((a) => a.alias)
        .where((a) => a != primaryTerm)
        .toList();
    return InkWell(
      onTap: () => onPick('25rb $primaryTerm'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GroupMark(
              name: group.name,
              colorValue: group.colorValue,
              iconKey: group.iconKey,
              size: 38,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.name,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _AliasChip(text: primaryTerm, strong: true),
                      for (final term in otherTerms) _AliasChip(text: term),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.north_west_rounded,
                size: 16,
                color: palette.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AliasChip extends StatelessWidget {
  final String text;
  final bool strong;
  const _AliasChip({required this.text, this.strong = false});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: strong ? palette.pear : palette.paper2,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          fontWeight: strong ? FontWeight.w600 : FontWeight.w500,
          color: palette.ink,
        ),
      ),
    );
  }
}
