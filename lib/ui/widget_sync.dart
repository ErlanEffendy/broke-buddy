import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../data/widget_bridge.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';

/// Syncs active groups, safe-to-spend, pinned templates and localized labels
/// to the Android widget whenever any of that data or the app language changes.
class WidgetSyncBridge extends ConsumerStatefulWidget {
  final Widget child;

  const WidgetSyncBridge({super.key, required this.child});

  @override
  ConsumerState<WidgetSyncBridge> createState() => _WidgetSyncBridgeState();
}

class _WidgetSyncBridgeState extends ConsumerState<WidgetSyncBridge> {
  String? _lastSignature;

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsProvider).valueOrNull;
    final periods = ref.watch(periodsProvider).valueOrNull;
    final entries = ref.watch(ledgerEntriesProvider).valueOrNull;
    final templates = ref.watch(entryTemplatesProvider).valueOrNull;
    if (groups != null &&
        periods != null &&
        entries != null &&
        templates != null) {
      final today = dateOnly(ref.read(ledgerServiceProvider).now);
      final s = context.s;
      final locale = context.localeCode;
      final payload = buildWidgetSyncPayload(
        groups: groups,
        periods: periods,
        entries: entries,
        templates: templates,
        today: today,
        s: s,
      );
      final signature = '$locale|${jsonEncode(payload.toChannelMap())}';
      if (signature != _lastSignature) {
        _lastSignature = signature;
        final snapshotGroups = payload.groups;
        final snapshotTemplates = payload.templates;
        final snapshotSafeToday = payload.safeToday;
        final snapshotSafeDateKey = payload.safeDateKey;
        final snapshotLocale = locale;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || context.localeCode != snapshotLocale) return;
          unawaited(
            WidgetBridge.syncWidgetData(
              groups: snapshotGroups,
              s: s,
              safeToday: snapshotSafeToday,
              safeDateKey: snapshotSafeDateKey,
              templates: snapshotTemplates,
            ),
          );
        });
      }
    }
    return widget.child;
  }
}
