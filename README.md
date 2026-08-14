# Water Reminder

Minimal Flutter app that reminds you to drink water at a chosen interval using **native system notifications** with vibration. Designed for low CPU/GPU: no polling loops, no always-on service — exact alarms that wake briefly, notify, then sleep.

## Platforms

| Platform | Support |
|----------|---------|
| **Android** (API 26+) | Full: exact alarms, vibrate, survives force-stop (OEM-dependent), **reschedules after reboot** |
| **iOS** | Best-effort: schedules a batch of local notifications while the app can run. **No true boot auto-start** (iOS limitation). Re-open the app after reboot to refresh the schedule. |

## Features

- Master On/Off toggle
- Interval presets: 30 / 45 / 60 / 90 / 120 minutes + custom (1–1440, i.e. 1 minute up to 24 hours)
- Settings persisted locally (`shared_preferences`)
- Native notification: title **Drink water**, body **Time for a glass of water.**
- Vibration via the Android notification channel / details
- Battery-optimization tip dialog (Android)

## Architecture

```
lib/
  main.dart
  home/home_screen.dart          # Minimal Material 3 UI
  settings/reminder_settings.dart
  services/
    notification_service.dart    # flutter_local_notifications
    reminder_scheduler.dart      # Android AlarmManager / iOS batch schedule
  util/next_fire_time.dart       # Pure schedule math (unit-tested)
```

**Android path:** chained `AndroidAlarmManager.oneShotAt` exact alarms (`wakeup`, `allowWhileIdle`, `rescheduleOnReboot`) → background isolate callback → show notification → schedule the next one-shot. No forever-running service and no Dart polling loop.

**iOS path:** `zonedSchedule` up to 60 upcoming notifications; refreshed when the app opens.

Idle CPU stays near zero: the OS alarm subsystem owns the timer, not a Dart loop.

## Run

```bash
cd water_reminder
flutter pub get
flutter run
```

Use a **physical Android phone** for real QA (boot + vibration). Emulators often mishandle both.

### Android permissions (requested at runtime)

- Notifications (`POST_NOTIFICATIONS`, Android 13+)
- Exact alarms (`SCHEDULE_EXACT_ALARM`)
- Optional: ignore battery optimizations (for aggressive OEMs)

Manifest also declares `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK`, `VIBRATE`.

## OEM battery notes

Xiaomi, Huawei, Oppo, Vivo, Samsung (some builds) may kill or delay alarms unless the app is allowed unrestricted battery use / autostart. Use the in-app tip or:

**Settings → Apps → Water Reminder → Battery → Unrestricted**

## Manual QA checklist

- [ ] Toggle **On** → grant notification (and exact-alarm) permission
- [ ] Set a short interval (e.g. 1 min custom) → wait → notification appears + device vibrates
- [ ] Force-stop the app from system settings → reminder still fires (Android)
- [ ] Reboot phone with reminders **On** → after boot, next reminder still fires without opening the app (Android)
- [ ] Toggle **Off** → no further notifications
- [ ] Change interval while On → next fire time updates
- [ ] Tap notification → app opens to home screen

### Quick interval test (dev)

Use custom **1 minute** for the fastest feedback. Note that Doze and aggressive OEM power management may still batch very short exact alarms when the screen has been off for a while, so a 1-minute interval is best treated as a test setting rather than a guarantee.

## Tests

```bash
flutter test
```

Covers next-fire-time clamping and schedule math.

## Non-goals

No cloud sync, accounts, widgets, drink-volume logging, or gamification.
