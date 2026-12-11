import 'core/services/crash_reporting_service.dart';
import 'core/services/analytics_service.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  try {
    await CrashReportingService.initialize();
  } catch (_) {
    // Reporting setup must not prevent startup.
  }

  runApp(const FocusNFlowApp());
}

class FocusNFlowApp extends StatelessWidget {
  const FocusNFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FocusNFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      navigatorObservers: [AnalyticsService.observer],
      home: const AuthGate(),
    );
  }
}
