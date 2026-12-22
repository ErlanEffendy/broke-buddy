import '../../data/database.dart';
import '../../domain/parser.dart';

List<GroupAlias> aliasesForGroup(String groupId, List<GroupAlias> aliases) {
  final result = aliases.where((a) => a.groupId == groupId).toList();
  result.sort((a, b) {
    final length = a.alias.length.compareTo(b.alias.length);
    if (length != 0) return length;
    return a.alias.compareTo(b.alias);
  });
  return result;
}

/// Shortest normalized name/alias, ideal for chat examples and hints.
String chatTermForGroup(ExpenseGroup group, List<GroupAlias> aliases) {
  final all = aliasesForGroup(group.id, aliases);
  if (all.isNotEmpty) return all.first.alias;
  final fallback = normalizeAlias(group.name);
  return fallback.isEmpty ? 'grup' : fallback;
}

List<ParserGroup> parserGroupsFrom(
  List<ExpenseGroup> groups,
  List<GroupAlias> aliases, {
  bool includeArchived = false,
}) {
  final result = <ParserGroup>[];
  for (final group in groups) {
    if (!includeArchived && group.archivedAt != null) continue;
    final terms = aliasesForGroup(group.id, aliases)
        .map((a) => a.alias)
        .toList();
    result.add(ParserGroup.fromParts(
      id: group.id,
      name: group.name,
      aliases: terms,
    ));
  }
  return result;
}
