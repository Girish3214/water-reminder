import 'package:flutter/material.dart';

import 'home/home_screen.dart';
import 'services/reminder_scheduler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Startup must never be able to hang on the splash screen: if scheduling or
  // notification setup fails, show the app with the error instead.
  String? initError;
  try {
    await ReminderScheduler.instance.init();
  } catch (e, stack) {
    initError = 'Setup failed: $e';
    debugPrint('Initialization failed: $e\n$stack');
  }

  runApp(WaterReminderApp(initError: initError));
}

class WaterReminderApp extends StatelessWidget {
  const WaterReminderApp({super.key, this.initError});

  final String? initError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Water Reminder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1A6B8A),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        visualDensity: VisualDensity.standard,
      ),
      home: HomeScreen(initError: initError),
    );
  }
}
