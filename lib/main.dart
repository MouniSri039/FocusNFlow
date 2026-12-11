import 'dart:async';

import 'core/services/notification_service.dart';
import 'core/services/remote_config_service.dart';
import 'core/services/crash_reporting_service.dart';
import 'core/services/analytics_service.dart';

import 'core/services/firebase_environment.dart';

import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await FirebaseEnvironment.initialize();

  if (!FirebaseEnvironment.useEmulators) {
    try {
      await CrashReportingService.initialize();
    } catch (_) {
      // Reporting setup must not prevent startup.
    }

    await RemoteConfigService.initialize();
  }

  runApp(const FocusNFlowApp());

  if (!FirebaseEnvironment.useEmulators) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(NotificationService.initialize());
    });
  }
}

class FocusNFlowApp extends StatelessWidget {
  const FocusNFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: NotificationService.navigatorKey,
      scaffoldMessengerKey: NotificationService.messengerKey,
      title: FirebaseEnvironment.useEmulators
          ? 'FocusNFlow (Local Demo)'
          : 'FocusNFlow',
      debugShowCheckedModeBanner: false,
      debugShowMaterialGrid: false,
      theme: AppTheme.light,
      navigatorObservers: [
        if (!FirebaseEnvironment.useEmulators) AnalyticsService.observer,
      ],
      builder: (context, child) {
        final message = RemoteConfigService.announcement;

        if (message.isEmpty) {
          return child ?? const SizedBox.shrink();
        }

        return Column(
          children: [
            Material(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.campaign_outlined),
                      const SizedBox(width: 10),
                      Expanded(child: Text(message)),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(child: child ?? const SizedBox.shrink()),
          ],
        );
      },
      home: const AuthGate(),
    );
  }
}
