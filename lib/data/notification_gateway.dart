import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_plan.dart';

/// Platform boundary for local notification scheduling.
///
/// The coordinator only talks to this interface so it stays testable without
/// binding platform channels.
abstract class NotificationGateway {
  /// Initializes the underlying plugin. Safe to call more than once.
  Future<void> initialize();

  /// Whether the OS currently allows the app to post notifications.
  Future<bool> hasPermission();

  /// Asks the user for notification permission (Android 13+). Only call in
  /// response to an explicit user action.
  Future<bool> requestPermission();

  /// Cancels the scheduled notifications with [ids].
  Future<void> cancelIds(Iterable<int> ids);

  /// Schedules or replaces the notification described by [notification].
  Future<void> schedule(PlannedNotification notification);

  /// Returns the navigation payload that launched the app from a notification,
  /// consuming it so it is only handled once.
  Future<String?> takeLaunchPayload();

  /// Payloads from notification taps received while the app is running.
  Stream<String> get payloads;
}

/// No-op gateway used on unsupported platforms, in tests, and as the default
/// provider until the app layer overrides it with a real implementation.
class NoopNotificationGateway implements NotificationGateway {
  const NoopNotificationGateway();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> cancelIds(Iterable<int> ids) async {}

  @override
  Future<void> schedule(PlannedNotification notification) async {}

  @override
  Future<String?> takeLaunchPayload() async => null;

  @override
  Stream<String> get payloads => const Stream<String>.empty();
}

/// Android-first implementation backed by `flutter_local_notifications`.
///
/// All reminders use inexact alarms (`inexactAllowWhileIdle`), so no exact
/// alarm permission is required. The boot receiver declared in the manifest
/// lets the plugin restore scheduled alarms after a reboot.
class FlutterLocalNotificationGateway implements NotificationGateway {
  static const String channelId = 'broke_buddy_reminders';
  static const String channelName = 'Broke Buddy reminders';
  static const String channelDescription =
      'Bill, debt, daily check-in and weekly recap reminders';

  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  final FlutterLocalNotificationsPlugin _plugin;

  final StreamController<String> _payloads =
      StreamController<String>.broadcast();

  bool _initialized = false;
  Future<bool>? _initFuture;
  String? _launchPayload;

  FlutterLocalNotificationGateway({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static bool _timeZonesReady = false;

  /// Initializes timezone data and the notifications plugin.
  ///
  /// Never throws: initialization failures are swallowed so the app can keep
  /// running without reminders.
  @override
  Future<void> initialize() async {
    await _ensureInitialized();
  }

  Future<bool> _ensureInitialized() {
    if (_initialized) return Future<bool>.value(true);
    // Notifications are Android-first; other platforms are a safe no-op.
    if (kIsWeb || !Platform.isAndroid) return Future<bool>.value(false);
    final pending = _initFuture;
    if (pending != null) return pending;
    final future = _initializeInternal();
    _initFuture = future;
    return future.whenComplete(() {
      if (identical(_initFuture, future)) _initFuture = null;
    });
  }

  Future<bool> _initializeInternal() async {
    try {
      if (!_timeZonesReady) {
        tzdata.initializeTimeZones();
        _timeZonesReady = true;
        await _configureLocalTimezone();
      }

      final initialized = await _plugin.initialize(
        settings: const InitializationSettings(
          // The plugin resolves this name against the drawable resources:
          // android/app/src/main/res/drawable/ic_notification.xml.
          android: AndroidInitializationSettings('ic_notification'),
        ),
        onDidReceiveNotificationResponse: _handleNotificationResponse,
      );
      if (initialized == false) {
        _initialized = false;
        return false;
      }

      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        try {
          await android.createNotificationChannel(
            const AndroidNotificationChannel(
              channelId,
              channelName,
              description: channelDescription,
              importance: Importance.defaultImportance,
            ),
          );
        } catch (_) {
          // Channel creation is best-effort; notifications create it lazily.
        }
      }

      try {
        final launch = await _plugin.getNotificationAppLaunchDetails();
        if (launch != null && launch.didNotificationLaunchApp) {
          final payload = launch.notificationResponse?.payload;
          if (payload != null && payload.isNotEmpty) {
            _launchPayload = payload;
          }
        }
      } catch (_) {
        // Launch details are optional; ignore and continue.
      }

      _initialized = true;
      return true;
    } catch (_) {
      _initialized = false;
      return false;
    }
  }

  Future<void> _configureLocalTimezone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
      return;
    } catch (_) {
      // Fall through to an offset-based fixed zone below.
    }
    try {
      final offset = DateTime.now().timeZoneOffset;
      if (offset.inMinutes % 60 == 0) {
        final hours = offset.inHours;
        final name = hours == 0
            ? 'UTC'
            : 'Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}';
        tz.setLocalLocation(tz.getLocation(name));
      }
    } catch (_) {
      // Keep the timezone package default.
    }
  }

  void _handleNotificationResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty && !_payloads.isClosed) {
      _payloads.add(payload);
    }
  }

  @override
  Future<bool> hasPermission() async {
    if (!await _ensureInitialized()) return false;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return false;
      return await android.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!await _ensureInitialized()) return false;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return false;
      return await android.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> cancelIds(Iterable<int> ids) async {
    final unique = ids.toSet();
    if (unique.isEmpty) return;
    if (!await _ensureInitialized()) return;
    for (final id in unique) {
      try {
        await _plugin.cancel(id: id);
      } catch (_) {
        // Keep cancelling the remaining ids.
      }
    }
  }

  @override
  Future<void> schedule(PlannedNotification notification) async {
    if (!await _ensureInitialized()) {
      throw StateError('Local notifications are not available');
    }
    final scheduledDate = _tzDateTimeFor(
      notification.triggerDate,
      notification.triggerTime,
    );

    DateTimeComponents? matchDateTimeComponents;
    if (notification.repeating) {
      switch (notification.repeatKind) {
        case 'daily':
          matchDateTimeComponents = DateTimeComponents.time;
        case 'weekly':
          matchDateTimeComponents = DateTimeComponents.dayOfWeekAndTime;
      }
    }

    await _plugin.zonedSchedule(
      id: notification.id,
      title: notification.title,
      body: notification.body,
      scheduledDate: scheduledDate,
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: notification.payload,
      matchDateTimeComponents: matchDateTimeComponents,
    );
  }

  @override
  Future<String?> takeLaunchPayload() async {
    if (!_initialized) {
      await _ensureInitialized();
    }
    final payload = _launchPayload;
    _launchPayload = null;
    return payload;
  }

  @override
  Stream<String> get payloads => _payloads.stream;

  /// Converts a planner trigger (`yyyy-MM-dd` + `HH:mm`) into a local-zone
  /// wall-clock instant using the device's current timezone.
  static tz.TZDateTime _tzDateTimeFor(String date, String time) {
    final dateParts = date.split('-');
    final timeParts = time.split(':');
    if (dateParts.length != 3 || timeParts.length != 2) {
      throw FormatException('Invalid trigger date/time: $date $time');
    }
    final year = int.tryParse(dateParts[0]);
    final month = int.tryParse(dateParts[1]);
    final day = int.tryParse(dateParts[2]);
    final hour = int.tryParse(timeParts[0]);
    final minute = int.tryParse(timeParts[1]);
    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null) {
      throw FormatException('Invalid trigger date/time: $date $time');
    }
    return tz.TZDateTime(tz.local, year, month, day, hour, minute);
  }
}
