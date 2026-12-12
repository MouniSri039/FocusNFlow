import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/core/services/notification_service.dart';

void main() {
  test('Planner is an allowed notification destination', () {
    expect(NotificationService.isAllowedDestination('planner'), isTrue);
  });

  test('Unknown notification destinations are rejected', () {
    for (final value in [
      null,
      '',
      'admin',
      'profile',
      'https://example.com',
      '../private',
      123,
    ]) {
      expect(NotificationService.isAllowedDestination(value), isFalse);
    }
  });

  test('Announcements use a public non-personal topic', () {
    expect(NotificationService.announcementTopic, 'focusnflow_announcements');
  });
}
