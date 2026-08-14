import 'package:shared_preferences/shared_preferences.dart';

import '../util/next_fire_time.dart';

/// Persisted reminder preferences. Survives app kill and reboot.
class ReminderSettings {
  ReminderSettings({
    required this.enabled,
    required this.intervalMinutes,
    this.nextFireAt,
    this.enabledAt,
  });

  static const presets = [30, 45, 60, 90, 120];
  static const minIntervalMinutes = kMinIntervalMinutes;
  static const maxIntervalMinutes = kMaxIntervalMinutes;
  static const defaultIntervalMinutes = 60;

  static const _keyEnabled = 'reminders_enabled';
  static const _keyInterval = 'interval_minutes';
  static const _keyNextFire = 'next_fire_ms';
  static const _keyEnabledAt = 'enabled_at_ms';
  static const _keyBatteryTipShown = 'battery_tip_shown';

  final bool enabled;
  final int intervalMinutes;
  final DateTime? nextFireAt;
  final DateTime? enabledAt;

  ReminderSettings copyWith({
    bool? enabled,
    int? intervalMinutes,
    DateTime? nextFireAt,
    DateTime? enabledAt,
    bool clearNextFire = false,
    bool clearEnabledAt = false,
  }) {
    return ReminderSettings(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      nextFireAt: clearNextFire ? null : (nextFireAt ?? this.nextFireAt),
      enabledAt: clearEnabledAt ? null : (enabledAt ?? this.enabledAt),
    );
  }

  /// The battery-optimization tip is a one-time hint, not a nag.
  static Future<bool> batteryTipShown() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBatteryTipShown) ?? false;
  }

  static Future<void> markBatteryTipShown() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBatteryTipShown, true);
  }

  static Future<ReminderSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final interval = prefs.getInt(_keyInterval) ?? defaultIntervalMinutes;
    final nextMs = prefs.getInt(_keyNextFire);
    final enabledMs = prefs.getInt(_keyEnabledAt);
    return ReminderSettings(
      enabled: prefs.getBool(_keyEnabled) ?? false,
      intervalMinutes: clampInterval(interval),
      nextFireAt: nextMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(nextMs),
      enabledAt: enabledMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(enabledMs),
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, enabled);
    await prefs.setInt(_keyInterval, clampInterval(intervalMinutes));
    if (nextFireAt == null) {
      await prefs.remove(_keyNextFire);
    } else {
      await prefs.setInt(_keyNextFire, nextFireAt!.millisecondsSinceEpoch);
    }
    if (enabledAt == null) {
      await prefs.remove(_keyEnabledAt);
    } else {
      await prefs.setInt(_keyEnabledAt, enabledAt!.millisecondsSinceEpoch);
    }
  }

  /// Advance [nextFireAt] after a reminder fires (DST-safe wall-clock add).
  ReminderSettings afterFire({DateTime? now}) {
    final base = now ?? DateTime.now();
    return copyWith(
      nextFireAt: computeNextFireTime(
        from: base,
        intervalMinutes: intervalMinutes,
      ),
    );
  }

  ReminderSettings withScheduleStartingNow({DateTime? now}) {
    final base = now ?? DateTime.now();
    return copyWith(
      enabled: true,
      enabledAt: base,
      nextFireAt: computeNextFireTime(
        from: base,
        intervalMinutes: intervalMinutes,
      ),
    );
  }

  ReminderSettings disabled() {
    return copyWith(
      enabled: false,
      clearNextFire: true,
      clearEnabledAt: true,
    );
  }
}
