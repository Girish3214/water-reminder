import 'dart:io';
import 'dart:ui';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

import '../settings/reminder_settings.dart';
import '../util/next_fire_time.dart';
import 'notification_service.dart';

const waterReminderAlarmId = 42;

/// How many reminders are handed to the OS up front.
///
/// Notifications scheduled this way are posted natively, so they still arrive
/// with the screen off. Refilling only has to happen once per batch.
const _batchSize = 64;

/// Refill while this many reminders are still queued, so a delayed top-up
/// cannot create a gap.
const _topUpBufferSlots = 4;

/// Alarm entry-point. Runs in a background isolate on Android.
///
/// This no longer posts the reminder itself; it only refills the queue of
/// natively scheduled notifications and re-arms the next top-up.
@pragma('vm:entry-point')
Future<void> waterReminderAlarmCallback() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  final settings = await ReminderSettings.load();
  if (!settings.enabled) return;

  await ReminderScheduler.instance.init();
  await ReminderScheduler.instance.topUp(settings);
}

/// Enables / disables reminders with minimal CPU: exact alarms, no polling.
class ReminderScheduler {
  ReminderScheduler._();
  static final ReminderScheduler instance = ReminderScheduler._();

  bool _alarmManagerReady = false;

  Future<void> init() async {
    await NotificationService.instance.init();
    if (Platform.isAndroid && !_alarmManagerReady) {
      await AndroidAlarmManager.initialize();
      _alarmManagerReady = true;
    }
  }

  Future<bool> ensurePermissions() async {
    final notified = await NotificationService.instance.requestPermissions();
    if (!notified) return false;

    if (Platform.isAndroid) {
      // Requesting when already granted opens the system "Alarms & reminders"
      // screen and yanks the user out of the app, so check the status first.
      final status = await Permission.scheduleExactAlarm.status;
      if (!status.isGranted && !status.isPermanentlyDenied) {
        final alarm = await Permission.scheduleExactAlarm.request();
        debugPrint('Exact alarm permission: $alarm');
      }
    }
    return true;
  }

  Future<void> promptBatteryOptimizationIfNeeded() async {
    if (!Platform.isAndroid) return;
    final status = await Permission.ignoreBatteryOptimizations.status;
    if (!status.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  Future<ReminderSettings> enable(ReminderSettings settings) async {
    final ok = await ensurePermissions();
    if (!ok) {
      throw StateError('Notification permission is required.');
    }
    return _applySchedule(settings);
  }

  /// Arms the schedule without touching permissions.
  ///
  /// Used when reminders are already running (interval change, app resume) so
  /// the user is never re-prompted for something they already granted.
  Future<ReminderSettings> _applySchedule(ReminderSettings settings) async {
    final scheduled = settings.withScheduleStartingNow();
    await scheduled.save();
    await _armFrom(scheduled.enabledAt!, scheduled.intervalMinutes);
    return scheduled;
  }

  /// Queues a batch of reminders starting one interval after [from], and sets
  /// the alarm that will refill the queue before it runs out.
  Future<void> _armFrom(DateTime from, int intervalMinutes) async {
    await NotificationService.instance.scheduleUpcoming(
      intervalMinutes: intervalMinutes,
      count: _batchSize,
      from: from,
    );

    if (!Platform.isAndroid || !_alarmManagerReady) return;

    await AndroidAlarmManager.cancel(waterReminderAlarmId);
    // The extra 30s keeps the top-up from landing on the same instant as a
    // reminder, where cancelling the batch could drop that reminder.
    final topUpAt = from.add(
      Duration(
        minutes: intervalMinutes * (_batchSize - _topUpBufferSlots),
        seconds: 30,
      ),
    );
    final started = await AndroidAlarmManager.oneShotAt(
      topUpAt,
      waterReminderAlarmId,
      waterReminderAlarmCallback,
      exact: true,
      wakeup: true,
      allowWhileIdle: true,
      rescheduleOnReboot: true,
    );
    if (!started) {
      throw StateError('Could not schedule Android alarm.');
    }
  }

  /// Called from the alarm isolate to refill the reminder queue.
  Future<void> topUp(ReminderSettings settings) async {
    final from = DateTime.now();
    await _armFrom(from, settings.intervalMinutes);
    await settings
        .copyWith(
          enabledAt: from,
          nextFireAt: computeNextFireTime(
            from: from,
            intervalMinutes: settings.intervalMinutes,
          ),
        )
        .save();
  }

  Future<ReminderSettings> disable(ReminderSettings settings) async {
    if (Platform.isAndroid && _alarmManagerReady) {
      await AndroidAlarmManager.cancel(waterReminderAlarmId);
    }
    await NotificationService.instance.cancelScheduled();
    final disabled = settings.disabled();
    await disabled.save();
    return disabled;
  }

  Future<ReminderSettings> updateInterval({
    required ReminderSettings settings,
    required int intervalMinutes,
  }) async {
    final next = settings.copyWith(intervalMinutes: intervalMinutes);
    await next.save();
    if (next.enabled) {
      return _applySchedule(next);
    }
    return next;
  }

  /// Re-arms the schedule on app open when it has gone stale or empty.
  ///
  /// A healthy schedule is left alone; otherwise opening the app frequently
  /// would keep pushing the next reminder further away.
  Future<void> restoreIfNeeded() async {
    final settings = await ReminderSettings.load();
    if (!settings.enabled) return;

    final next = settings.nextFireAt;
    if (next == null || next.isBefore(DateTime.now())) {
      await _applySchedule(settings);
      return;
    }

    if (await NotificationService.instance.pendingCount() == 0) {
      // Queue was emptied (app update, or cleared by the system). Rebuild it
      // without shifting when the next reminder is due.
      await _armFrom(
        next.subtract(Duration(minutes: settings.intervalMinutes)),
        settings.intervalMinutes,
      );
    }
  }
}
