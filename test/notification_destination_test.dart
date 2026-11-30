import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/notifications/services/notification_destination.dart';

void main() {
  group('NotificationDestination', () {
    test('parses field job payload and workspace', () {
      final destination = NotificationDestination.fromData({
        'type': 'field_job',
        'company_id': '8',
        'job_id': 42,
        'notification_id': 'notice-1',
      });

      expect(destination.type, NotificationDestinationType.fieldJob);
      expect(destination.companyId, 8);
      expect(destination.jobId, '42');
      expect(destination.notificationId, 'notice-1');
    });

    test('supports record aliases', () {
      final destination = NotificationDestination.fromData({
        'land_id': '1613',
        'company_id': 4,
      });

      expect(destination.type, NotificationDestinationType.record);
      expect(destination.recordId, '1613');
      expect(destination.companyId, 4);
    });

    test('recognizes invitation reminders', () {
      final destination = NotificationDestination.fromData({
        'type': 'company_invitation_reminder',
        'company_id': '3',
      });

      expect(destination.type, NotificationDestinationType.invitation);
      expect(destination.companyId, 3);
    });

    test('uses paths when old payloads have no type', () {
      expect(
        NotificationDestination.fromData({
          'path': '/dashboard/shared-data',
        }).type,
        NotificationDestinationType.sharedData,
      );
      expect(
        NotificationDestination.fromData({'url': '/dashboard/billing'}).type,
        NotificationDestinationType.plans,
      );
    });

    test('falls back to inbox for unknown and announcement payloads', () {
      expect(
        NotificationDestination.fromData(const {}).type,
        NotificationDestinationType.inbox,
      );
      expect(
        NotificationDestination.fromData({'type': 'admin_announcement'}).type,
        NotificationDestinationType.inbox,
      );
    });
  });
}
