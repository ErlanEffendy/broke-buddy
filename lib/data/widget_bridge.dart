import 'package:flutter/services.dart';

import '../data/database.dart';
import '../l10n/strings.dart';

/// Pushes active groups and localized widget labels to the Android widget.
class WidgetBridge {
  static const MethodChannel _channel = MethodChannel('broke_buddy/widget');

  static Future<void> syncWidgetData({
    required List<ExpenseGroup> groups,
    required AppStrings s,
  }) async {
    final payload = <String, Object?>{
      'groups': [
        for (final group in groups) {'id': group.id, 'name': group.name},
      ],
      'labels': <String, String>{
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
      },
    };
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
      final changed =
          await _channel.invokeMethod<bool>('consumeWidgetChanges');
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
