import 'firebase_environment.dart';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';

class AnalyticsService {
  static FirebaseAnalytics get instance => FirebaseAnalytics.instance;

  static NavigatorObserver get observer =>
      FirebaseAnalyticsObserver(analytics: instance);

  static Future<void> logPlanGenerated({
    required bool feasible,
    required int taskCount,
    required int unscheduledCount,
  }) async {
    if (FirebaseEnvironment.useEmulators) return;
    try {
      await instance.logEvent(
        name: 'study_plan_generated',
        parameters: {
          'feasible': feasible ? 1 : 0,
          'task_count': taskCount,
          'unscheduled_count': unscheduledCount,
        },
      );
    } catch (_) {
      // Analytics must not interrupt planning.
    }
  }
}
