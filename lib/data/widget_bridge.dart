import 'package:flutter/services.dart';

import '../core/date_keys.dart';
import '../data/database.dart';
import '../domain/insights.dart';
import '../l10n/strings.dart';

/// A pinned entry template sent to the Android widget as a one-tap button.
class WidgetTemplateInfo {
  final String id;
  final String label;

  /// `expense` or `income`.
  final String kind;
  final int amount;
  final String? groupId;
  final String note;

  const WidgetTemplateInfo({
    required this.id,
    required this.label,
    required this.kind,
    required this.amount,
    this.groupId,
    required this.note,
  });

  Map<String, Object?> toChannelMap() => <String, Object?>{
    'id': id,
    'label': label,
    'kind': kind,
    'amount': amount,
    'groupId': groupId,
    'note': note,
  };

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is WidgetTemplateInfo &&
            other.id == id &&
            other.label == label &&
            other.kind == kind &&
            other.amount == amount &&
            other.groupId == groupId &&
            other.note == note;
  }

  @override
  int get hashCode => Object.hash(id, label, kind, amount, groupId, note);

  @override
  String toString() =>
      'WidgetTemplateInfo(id: $id, label: $label, kind: $kind, '
      'amount: $amount, groupId: $groupId, note: $note)';
}

/// Complete, immutable snapshot of everything the Android widget renders.
class WidgetSyncPayload {
  final List<ExpenseGroup> groups;
  final int? safeToday;
  final String? safeDateKey;
  final List<WidgetTemplateInfo> templates;
  final Map<String, String> labels;

  WidgetSyncPayload({
    required List<ExpenseGroup> groups,
    required this.safeToday,
    required this.safeDateKey,
    required List<WidgetTemplateInfo> templates,
    required Map<String, String> labels,
  }) : groups = List.unmodifiable(groups),
       templates = List.unmodifiable(templates),
       labels = Map.unmodifiable(labels);

  Map<String, Object?> toChannelMap() => <String, Object?>{
    'groups': [
      for (final group in groups) {'id': group.id, 'name': group.name},
    ],
    'labels': labels,
    'safeToday': safeToday,
    'safeDateKey': safeDateKey,
    'templates': [for (final template in templates) template.toChannelMap()],
  };
}

/// Localized strings rendered by the widget, keyed by the names the native
/// provider looks up.
Map<String, String> buildWidgetLabels(AppStrings s) => <String, String>{
  'expense': s.widgetExpenseLabel,
  'income': s.widgetIncomeLabel,
  'reset': s.widgetResetLabel,
  'save': s.widgetSaveLabel,
  'saved': s.widgetSavedStatus,
  'saving': s.widgetSavingStatus,
  'failed': s.widgetFailedStatus,
  'noAmount': s.widgetNoAmountStatus,
  'openApp': s.widgetOpenAppStatus,
  'noGroups': s.widgetNoGroupsStatus,
  'safeToday': s.widgetSafeTodayLabel,
  'safeStale': s.widgetSafeStaleLabel,
  'templateReady': s.widgetTemplateReadyStatus,
  'templateMissing': s.widgetTemplateMissingStatus,
};

/// Builds the raw MethodChannel map from an already filtered snapshot.
Map<String, Object?> buildWidgetPayload({
  required List<ExpenseGroup> groups,
  required AppStrings s,
  int? safeToday,
  String? safeDateKey,
  List<WidgetTemplateInfo> templates = const [],
}) {
  return WidgetSyncPayload(
    groups: groups,
    safeToday: safeToday,
    safeDateKey: safeDateKey,
    templates: templates,
    labels: buildWidgetLabels(s),
  ).toChannelMap();
}

/// Filters and sorts synced rows into the widget snapshot.
///
/// - Only active groups (`archivedAt == null`), sorted by `sortOrder` desc.
/// - `safeToday` is the combined safe-to-spend daily amount, or null when no
///   active group has a budgeted period covering [today].
/// - Templates must be pinned, valid (`expense`/`income` with amount > 0), and
///   expense templates must target an active group. Ordered by `pinnedAt`
///   desc, then label (lower-case), then id; capped at two.
WidgetSyncPayload buildWidgetSyncPayload({
  required List<ExpenseGroup> groups,
  required List<GroupPeriod> periods,
  required List<LedgerEntry> entries,
  required List<EntryTemplate> templates,
  required DateTime today,
  required AppStrings s,
}) {
  final active = groups.where((g) => g.archivedAt == null).toList()
    ..sort((a, b) => b.sortOrder.compareTo(a.sortOrder));
  final activeGroupIds = {for (final group in active) group.id};

  final summary = computeSafeToSpend(
    groups: active,
    periods: periods,
    entries: entries,
    today: today,
  );
  final safeToday = summary.hasBudgetedGroups ? summary.totalDaily : null;

  final pinned = <EntryTemplate>[];
  for (final template in templates) {
    if (template.pinnedAt == null) continue;
    if (template.kind != 'expense' && template.kind != 'income') continue;
    if (template.amount <= 0) continue;
    if (template.kind == 'expense' &&
        (template.groupId == null ||
            !activeGroupIds.contains(template.groupId))) {
      continue;
    }
    pinned.add(template);
  }
  pinned.sort((a, b) {
    final byPinnedAt = b.pinnedAt!.compareTo(a.pinnedAt!);
    if (byPinnedAt != 0) return byPinnedAt;
    final byLabel = a.label.toLowerCase().compareTo(b.label.toLowerCase());
    if (byLabel != 0) return byLabel;
    return a.id.compareTo(b.id);
  });
  final templateInfos = <WidgetTemplateInfo>[
    for (final template in pinned.take(2))
      WidgetTemplateInfo(
        id: template.id,
        label: template.label,
        kind: template.kind,
        amount: template.amount,
        groupId: template.groupId,
        note: template.note,
      ),
  ];

  return WidgetSyncPayload(
    groups: active,
    safeToday: safeToday,
    safeDateKey: dateKey(today),
    templates: templateInfos,
    labels: buildWidgetLabels(s),
  );
}

/// Pushes active groups, safe-to-spend, pinned templates and localized widget
/// labels to the Android widget.
class WidgetBridge {
  static const MethodChannel _channel = MethodChannel('broke_buddy/widget');

  static Future<void> syncWidgetData({
    required List<ExpenseGroup> groups,
    required AppStrings s,
    int? safeToday,
    String? safeDateKey,
    List<WidgetTemplateInfo> templates = const [],
  }) async {
    final payload = buildWidgetPayload(
      groups: groups,
      s: s,
      safeToday: safeToday,
      safeDateKey: safeDateKey,
      templates: templates,
    );
    try {
      await _channel.invokeMethod<void>('syncWidgetData', payload);
    } on MissingPluginException {
      // Not running on Android (Windows dev, tests).
    } on PlatformException {
      // Widget bridge unavailable; the app keeps working normally.
    } catch (_) {
      // Never let widget sync break the main app.
    }
  }

  /// Returns true when the widget saved entries since the last check. The app
  /// uses this on resume to refresh Drift streams (separate SQLite connection).
  static Future<bool> consumeWidgetChanges() async {
    try {
      final changed = await _channel.invokeMethod<bool>(
        'consumeWidgetChanges',
      );
      return changed ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
