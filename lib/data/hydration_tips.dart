import 'package:shared_preferences/shared_preferences.dart';

/// Rotating hydration benefits shown on the home screen and in notifications.
///
/// A persisted cursor is used rather than random picks so consecutive reminders
/// never repeat and every tip is seen once before the list starts over.
class HydrationTips {
  HydrationTips._();

  static const _keyNotificationCursor = 'tip_cursor_notification';
  static const _keyHomeCursor = 'tip_cursor_home';

  static const tips = <String>[
    'Even mild dehydration of 1–2% can measurably slow your focus and reaction time.',
    'Your brain is roughly 75% water, so hydration shows up directly in concentration.',
    'Thirst lags behind need — by the time you feel it, you are already running low.',
    'Water helps your kidneys flush waste, and steady sipping beats occasional gulping.',
    'Cartilage is about 80% water, so staying hydrated keeps your joints cushioned.',
    'A glass of water before a meal aids digestion and helps with portion control.',
    'Dehydration is one of the most common triggers of an afternoon headache.',
    'Blood is about 90% water, which keeps circulation and blood pressure steady.',
    'Your body cools itself through sweat, so you lose water even while sitting still.',
    'Hydrated skin looks fuller and recovers faster from dryness.',
    'Muscle cramps during exercise are often a hydration and electrolyte problem.',
    'You lose roughly 2–3 litres of water a day through breath, sweat and urine.',
    'Pale straw-coloured urine is the simplest hydration check you have.',
    'Water carries nutrients into your cells and waste out — it is your transport system.',
    'Hungry soon after eating? The body sometimes mistakes thirst for hunger.',
    'Drinking enough water supports digestion and helps prevent constipation.',
    'Tea and coffee count toward fluids, but water hydrates without the caffeine spike.',
    'A small drop in hydration makes a workout feel noticeably harder than it is.',
    'Water keeps the membranes in your nose and throat working as a barrier to germs.',
    'Sipping through the day absorbs better than drinking a litre in one go.',
    'Air conditioning dries you out faster than you notice.',
    'Drinking enough water lowers your risk of developing kidney stones.',
    'Hydration supports energy by helping deliver oxygen to your muscles.',
    'Keep a bottle within arm’s reach — water you can see is water you actually drink.',
    'Your eyes need water too; dryness and screen strain often ease with hydration.',
    'Water has zero calories and replaces sugary drinks effortlessly.',
    'You wake up naturally dehydrated, so a morning glass resets the whole day.',
    'Dehydration makes your heart work harder to pump the same amount of blood.',
    'Cool water is absorbed slightly faster, which helps you recover after exercise.',
    'Salty or high-protein meals increase how much water your body needs.',
  ];

  static String tipAt(int index) => tips[index % tips.length];

  /// Returns the next unseen tip and advances the notification rotation.
  static Future<String> nextForNotification() async {
    final prefs = await SharedPreferences.getInstance();
    // The alarm runs in its own isolate, so pick up writes made elsewhere.
    await prefs.reload();
    final current = prefs.getInt(_keyNotificationCursor) ?? 0;
    await prefs.setInt(_keyNotificationCursor, (current + 1) % tips.length);
    return tipAt(current);
  }

  /// Claims [count] consecutive tips for a batch of scheduled reminders and
  /// advances the rotation past them.
  static Future<List<String>> reserveForSchedule(int count) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final start = prefs.getInt(_keyNotificationCursor) ?? 0;
    await prefs.setInt(_keyNotificationCursor, (start + count) % tips.length);
    return List<String>.generate(count, (i) => tipAt(start + i));
  }

  static Future<String> currentForHome() async {
    final prefs = await SharedPreferences.getInstance();
    return tipAt(prefs.getInt(_keyHomeCursor) ?? 0);
  }

  static Future<String> nextForHome() async {
    final prefs = await SharedPreferences.getInstance();
    final next = ((prefs.getInt(_keyHomeCursor) ?? 0) + 1) % tips.length;
    await prefs.setInt(_keyHomeCursor, next);
    return tipAt(next);
  }
}
