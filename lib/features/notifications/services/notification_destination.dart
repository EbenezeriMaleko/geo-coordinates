enum NotificationDestinationType {
  inbox,
  record,
  fieldJob,
  invitation,
  sharedData,
  plans,
}

class NotificationDestination {
  const NotificationDestination({
    required this.type,
    this.companyId,
    this.recordId,
    this.jobId,
    this.notificationId,
  });

  final NotificationDestinationType type;
  final int? companyId;
  final String? recordId;
  final String? jobId;
  final String? notificationId;

  factory NotificationDestination.fromData(Map<String, dynamic> data) {
    String value(String key) => data[key]?.toString().trim() ?? '';
    int? integer(String key) => int.tryParse(value(key));

    final rawType = value('type').toLowerCase();
    final path = (value('path').isNotEmpty ? value('path') : value('url'))
        .toLowerCase();
    final recordId = value('record_id').isNotEmpty
        ? value('record_id')
        : value('land_id');
    final jobId = value('job_id').isNotEmpty
        ? value('job_id')
        : value('field_job_id');

    final type = switch (rawType) {
      'record' ||
      'land' ||
      'record_shared' => NotificationDestinationType.record,
      'field_job' => NotificationDestinationType.fieldJob,
      'company_invitation' ||
      'company_invitation_reminder' => NotificationDestinationType.invitation,
      'team_share' ||
      'shared_data' ||
      'record_share' => NotificationDestinationType.sharedData,
      'subscription' ||
      'plan' ||
      'entitlement' => NotificationDestinationType.plans,
      _ when recordId.isNotEmpty => NotificationDestinationType.record,
      _ when jobId.isNotEmpty => NotificationDestinationType.fieldJob,
      _ when path.contains('field-jobs') =>
        NotificationDestinationType.fieldJob,
      _ when path.contains('shared-data') =>
        NotificationDestinationType.sharedData,
      _ when path.contains('plans') || path.contains('billing') =>
        NotificationDestinationType.plans,
      _ => NotificationDestinationType.inbox,
    };

    return NotificationDestination(
      type: type,
      companyId: integer('company_id'),
      recordId: recordId.isEmpty ? null : recordId,
      jobId: jobId.isEmpty ? null : jobId,
      notificationId: value('notification_id').isEmpty
          ? null
          : value('notification_id'),
    );
  }
}
