/// Smallest interval the OS can still deliver reliably.
const kMinIntervalMinutes = 1;

/// One day. Anything longer is better served by a calendar reminder.
const kMaxIntervalMinutes = 1440;

/// Below this, Android's allow-while-idle rate limiting starts batching
/// reminders together, so alarm-clock precision is used instead.
const kPreciseIntervalThresholdMinutes = 15;

/// Clamps interval to the supported range.
int clampInterval(int minutes) {
  if (minutes < kMinIntervalMinutes) return kMinIntervalMinutes;
  if (minutes > kMaxIntervalMinutes) return kMaxIntervalMinutes;
  return minutes;
}

/// Human-readable interval, e.g. 1 min, 45 min, 1 h, 1 h 30 min.
String formatInterval(int minutes) {
  final value = clampInterval(minutes);
  if (value < 60) return '$value min';
  final hours = value ~/ 60;
  final rest = value % 60;
  if (rest == 0) return '$hours h';
  return '$hours h $rest min';
}

/// Next fire time = [from] + [intervalMinutes] (wall-clock Duration).
///
/// Using [Duration] keeps DST transitions correct relative to the local clock
/// (e.g. after a spring-forward, the absolute UTC gap is shorter).
DateTime computeNextFireTime({
  required DateTime from,
  required int intervalMinutes,
}) {
  final minutes = clampInterval(intervalMinutes);
  return from.add(Duration(minutes: minutes));
}

/// Finds the next upcoming fire after [now], given when reminders were enabled.
///
/// Useful to recompute a display time if the stored next-fire is stale.
DateTime? computeNextFireFromEnabled({
  required DateTime enabledAt,
  required int intervalMinutes,
  required DateTime now,
}) {
  final minutes = clampInterval(intervalMinutes);
  if (minutes <= 0) return null;

  var next = enabledAt.add(Duration(minutes: minutes));
  // Cap iterations for pathological backdated enabledAt.
  for (var i = 0; i < 100000; i++) {
    if (next.isAfter(now)) return next;
    next = next.add(Duration(minutes: minutes));
  }
  return next;
}
