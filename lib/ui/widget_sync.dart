import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/widget_bridge.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';

/// Syncs active groups + localized labels to the Android widget whenever the
/// group list or app language changes.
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
    final locale = context.localeCode;
    if (groups != null) {
      final active = groups.where((g) => g.archivedAt == null).toList()
        ..sort((a, b) => b.sortOrder.compareTo(a.sortOrder));
      final s = context.s;
      final signature = '$locale|${active.map((g) => '${g.id}:${g.name}').join('|')}';
      if (signature != _lastSignature) {
        _lastSignature = signature;
        final snapshotGroups = List.of(active);
        final snapshotLocale = locale;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || context.localeCode != snapshotLocale) return;
          unawaited(
            WidgetBridge.syncWidgetData(groups: snapshotGroups, s: s),
          );
        });
      }
    }
    return widget.child;
  }
}
