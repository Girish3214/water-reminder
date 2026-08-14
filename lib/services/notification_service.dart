import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../data/hydration_tips.dart';
import '../util/next_fire_time.dart';

/// Native-style local notifications with vibration.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const channelId = 'water_reminders';
  static const channelName = 'Water reminders';
  static const notificationId = 1001;

  /// Monochrome drawable in `android/app/src/main/res/drawable`.
  static const androidNotificationIcon = 'ic_notification';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _iconAvailable = true;

  Future<void> init({bool background = false}) async {
    if (_initialized) return;

    if (background) {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
    }

    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      debugPrint('Timezone init failed, using UTC: $e');
      tz.setLocalLocation(tz.UTC);
    }

    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: false,
      requestSoundPermission: true,
    );

    // A missing drawable makes initialize() fail outright, which would take the
    // whole app down with it, so fall back to the launcher icon.
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(androidNotificationIcon),
          iOS: iosInit,
        ),
      );
      _iconAvailable = true;
    } catch (e) {
      debugPrint('Notification icon "$androidNotificationIcon" unusable: $e');
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: iosInit,
        ),
      );
      _iconAvailable = false;
    }

    await _ensureAndroidChannel();
    _initialized = true;
  }

  Future<void> _ensureAndroidChannel() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;

    final vibration = Int64List.fromList([0, 400, 200, 400]);
    final channel = AndroidNotificationChannel(
      channelId,
      channelName,
      description: 'Reminders to drink water',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
      vibrationPattern: vibration,
    );
    await android.createNotificationChannel(channel);
  }

  /// Requests notification permission only when it isn't already granted.
  ///
  /// Re-requesting on every action makes Android bounce the user out to system
  /// settings, so the current status is always checked first.
  Future<bool> requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final enabled = await android.areNotificationsEnabled();
      if (enabled ?? false) return true;
      final granted = await android.requestNotificationsPermission();
      return granted ?? false;
    }

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: false,
        sound: true,
      );
      return granted ?? false;
    }
    return true;
  }

  Future<void> showDrinkWaterReminder() async {
    await init(background: true);

    final tip = await HydrationTips.nextForNotification();
    final vibration = Int64List.fromList([0, 400, 200, 400]);
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Reminders to drink water',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      vibrationPattern: vibration,
      category: AndroidNotificationCategory.reminder,
      icon: _iconAvailable ? androidNotificationIcon : null,
      // Show the full text on the lock screen instead of hiding it.
      visibility: NotificationVisibility.public,
      // Long tips stay readable when the notification is expanded.
      styleInformation: BigTextStyleInformation(
        tip,
        contentTitle: 'Drink water',
      ),
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
      presentBadge: false,
    );
    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.show(
      id: notificationId,
      title: 'Drink water',
      body: tip,
      notificationDetails: details,
    );
  }

  /// Pre-schedules the next [count] reminders, each with its own tip.
  ///
  /// These are posted by the plugin's native BroadcastReceiver rather than by a
  /// Dart callback, which is what allows them to fire while the screen is off
  /// and the device is in Doze.
  Future<void> scheduleUpcoming({
    required int intervalMinutes,
    required int count,
    DateTime? from,
  }) async {
    await init(background: true);
    await cancelScheduled();

    final start = from ?? DateTime.now();
    final tips = await HydrationTips.reserveForSchedule(count);
    // setExactAndAllowWhileIdle is rate limited by the framework, so closely
    // spaced reminders get coalesced into one burst. Alarm-clock alarms are
    // exempt from batching and Doze, at the cost of a status bar alarm icon.
    final scheduleMode = intervalMinutes < kPreciseIntervalThresholdMinutes
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.exactAllowWhileIdle;

    for (var i = 1; i <= count; i++) {
      final when = start.add(Duration(minutes: intervalMinutes * i));
      final tzWhen = tz.TZDateTime.from(when, tz.local);
      final tip = tips[i - 1];
      await _plugin.zonedSchedule(
        id: notificationId + i,
        title: 'Drink water',
        body: tip,
        scheduledDate: tzWhen,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: 'Reminders to drink water',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 400, 200, 400]),
            category: AndroidNotificationCategory.reminder,
            icon: _iconAvailable ? androidNotificationIcon : null,
            visibility: NotificationVisibility.public,
            styleInformation: BigTextStyleInformation(
              tip,
              contentTitle: 'Drink water',
            ),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        androidScheduleMode: scheduleMode,
      );
    }
  }

  /// Number of reminders still queued with the OS.
  Future<int> pendingCount() async {
    final pending = await _plugin.pendingNotificationRequests();
    return pending.length;
  }

  Future<void> cancelScheduled() async {
    await _plugin.cancelAll();
  }
}
