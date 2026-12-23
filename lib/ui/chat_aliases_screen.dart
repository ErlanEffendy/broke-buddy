import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../domain/parser.dart';
import '../l10n/strings.dart';
import '../l10n/strings_aliases.dart';
import '../state/providers.dart';
import 'alias_editor_sheet.dart';
import 'group_helpers.dart';
import 'theme.dart';
import 'widgets.dart';

class ChatAliasesScreen extends ConsumerWidget {
  const ChatAliasesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final alS = context.alS;
    final palette = context.hum;
    final theme = Theme.of(context);
    final groups =
        ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final groupAliases =
        ref.watch(groupAliasesProvider).valueOrNull ?? const <GroupAlias>[];
    final people =
        ref.watch(peopleProvider).valueOrNull ?? const <Person>[];
    final personAliases =
        ref.watch(personAliasesProvider).valueOrNull ?? const <PersonAlias>[];

    final sortedGroups = [...groups]..sort((a, b) {
      final byOrder = b.sortOrder.compareTo(a.sortOrder);
      if (byOrder != 0) return byOrder;
      return b.createdAt.compareTo(a.createdAt);
    });
    final sortedPeople = [...people]..sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );

    return Scaffold(
      body: Column(
        children: [
          AppScreenHeader(
            title: alS.title,
            subtitle: alS.subtitle,
            leading: CircleIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: s.back,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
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
                        Icons.alternate_email_rounded,
                        size: 19,
                        color: palette.ink2,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          alS.intro,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.ink2,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SectionHeader(title: alS.groupsSection),
                if (sortedGroups.isEmpty)
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      alS.groupsEmpty,
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                else
                  for (final group in sortedGroups)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _AliasCard(
                        leading: GroupMark(
                          name: group.name,
                          colorValue: group.colorValue,
                          iconKey: group.iconKey,
                          size: 42,
                        ),
                        name: group.name,
                        badge: group.archivedAt == null
                            ? null
                            : Pill(
                                label: s.groupArchived,
                                foreground: palette.muted,
                                background: palette.paper2,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                              ),
                        aliases: _extraGroupAliases(group, groupAliases),
                        emptyLabel: alS.nameOnly,
                        editKey: Key('alias_edit_group_${group.id}'),
                        editTooltip: alS.editTooltip,
                        onEdit: () =>
                            _editGroup(context, ref, group, groupAliases),
                      ),
                    ),
                const SizedBox(height: 14),
                SectionHeader(title: alS.peopleSection),
                if (sortedPeople.isEmpty)
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      alS.peopleEmpty,
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                    ),
                  )
                else
                  for (final person in sortedPeople)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _AliasCard(
                        leading: GroupMark(name: person.name, size: 42),
                        name: person.name,
                        aliases: _personAliasList(
                          person.id,
                          person.name,
                          personAliases,
                        ),
                        emptyLabel: alS.nameOnly,
                        editKey: Key('alias_edit_person_${person.id}'),
                        editTooltip: alS.editTooltip,
                        onEdit: () =>
                            _editPerson(context, ref, person, personAliases),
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

List<String> _extraGroupAliases(
  ExpenseGroup group,
  List<GroupAlias> allAliases,
) {
  final canonical = normalizeAlias(group.name);
  return aliasesForGroup(group.id, allAliases)
      .map((alias) => alias.alias)
      .where((alias) => alias != canonical)
      .toList();
}

List<String> _personAliasList(
  String personId,
  String personName,
  List<PersonAlias> allAliases,
) {
  final canonical = normalizeAlias(personName);
  final result = allAliases
      .where((a) => a.personId == personId && a.alias != canonical)
      .map((a) => a.alias)
      .toList();
  result.sort((a, b) {
    final byLength = a.length.compareTo(b.length);
    return byLength != 0 ? byLength : a.compareTo(b);
  });
  return result;
}

Future<void> _editGroup(
  BuildContext context,
  WidgetRef ref,
  ExpenseGroup group,
  List<GroupAlias> allAliases,
) {
  final alS = context.alS;
  final service = ref.read(ledgerServiceProvider);
  final extras = _extraGroupAliases(group, allAliases);
  return showAliasEditorSheet(
    context,
    title: group.name,
    subtitle: alS.groupEditorSubtitle,
    initialAliases: aliasesForEditor(extras),
    hint: alS.groupHint,
    onSave: (aliases) => service.setGroupAliases(group.id, aliases),
  );
}

Future<void> _editPerson(
  BuildContext context,
  WidgetRef ref,
  Person person,
  List<PersonAlias> allAliases,
) {
  final alS = context.alS;
  final service = ref.read(ledgerServiceProvider);
  final current = _personAliasList(person.id, person.name, allAliases);
  return showAliasEditorSheet(
    context,
    title: person.name,
    subtitle: alS.personEditorSubtitle,
    initialAliases: aliasesForEditor(current),
    hint: alS.personHint,
    onSave: (aliases) => service.setPersonAliases(person.id, aliases),
  );
}

class _AliasCard extends StatelessWidget {
  final Widget leading;
  final String name;
  final Widget? badge;
  final List<String> aliases;
  final String emptyLabel;
  final Key editKey;
  final String editTooltip;
  final VoidCallback onEdit;

  const _AliasCard({
    required this.leading,
    required this.name,
    this.badge,
    required this.aliases,
    required this.emptyLabel,
    required this.editKey,
    required this.editTooltip,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 6),
                      badge!,
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                if (aliases.isEmpty)
                  Text(emptyLabel, style: theme.textTheme.bodySmall)
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final alias in aliases) AliasChip(label: alias),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          CircleIconButton(
            key: editKey,
            icon: Icons.edit_rounded,
            tooltip: editTooltip,
            size: 38,
            onTap: onEdit,
          ),
        ],
      ),
    );
  }
}
