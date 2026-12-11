import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../features/planner/screens/planner_screen.dart';

class NotificationService {
  static final navigatorKey = GlobalKey<NavigatorState>();
  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  static const announcementTopic = 'focusnflow_announcements';

  static bool _initialized = false;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> initialize() async {
    if (!supported || _initialized) return;

    _initialized = true;

    try {
      final messaging = FirebaseMessaging.instance;

      FirebaseMessaging.onMessage.listen(_showMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_openMessage);

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await messaging.subscribeToTopic(announcementTopic);
        debugPrint('FocusNFlow FCM: topic subscription successful');
      }

      final initial = await messaging.getInitialMessage();

      if (initial != null) {
        _openMessage(initial);
      }
    } catch (error) {
      debugPrint('FocusNFlow FCM: setup failed (${error.runtimeType})');
      // Notification setup must not interrupt app usage.
    }
  }

  static bool isAllowedDestination(Object? value) => value == 'planner';

  static void _showMessage(RemoteMessage message) {
    debugPrint('FocusNFlow FCM: foreground message received');
    debugPrint(
      'FocusNFlow FCM: messenger ready = ${messengerKey.currentState != null}',
    );
    messengerKey.currentState?.clearSnackBars();
    final title = message.notification?.title ?? 'FocusNFlow';
    final body = message.notification?.body ?? '';

    messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text('$title\n$body'),
        duration: const Duration(seconds: 30),
        action: isAllowedDestination(message.data['screen'])
            ? SnackBarAction(
                label: 'Open',
                onPressed: () => _openMessage(message),
              )
            : null,
      ),
    );
  }

  static void _openMessage(RemoteMessage message) {
    debugPrint('FocusNFlow FCM: notification navigation requested');
    if (!isAllowedDestination(message.data['screen'])) return;
    if (FirebaseAuth.instance.currentUser == null) return;

    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/planner'),
        builder: (_) => const PlannerScreen(),
      ),
    );
  }
}
