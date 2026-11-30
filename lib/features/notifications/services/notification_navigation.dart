import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_provider.dart';
import '../../land_map/ui/saved_locations_page.dart';
import '../../subscriptions/plans_access_page.dart';
import '../../workspaces/company_invitations_page.dart';
import '../../workspaces/field_jobs_page.dart';
import '../../workspaces/shared_data_page.dart';
import '../../workspaces/workspace_provider.dart';
import '../ui/notifications_page.dart';
import 'notification_destination.dart';

class NotificationNavigation {
  const NotificationNavigation._();

  static Future<void> open(
    GlobalKey<NavigatorState> navigatorKey,
    Map<String, dynamic> data,
  ) async {
    final navigator = navigatorKey.currentState;
    final context = navigatorKey.currentContext;
    if (navigator == null || context == null) return;

    final container = ProviderScope.containerOf(context, listen: false);
    final session = container.read(authSessionProvider);
    if (!session.isLoggedIn || !session.isVerified) {
      _push(navigator, const NotificationsPage());
      return;
    }

    final destination = NotificationDestination.fromData(data);
    if (!await _selectWorkspace(container, destination.companyId)) {
      _push(navigator, const NotificationsPage());
      return;
    }

    switch (destination.type) {
      case NotificationDestinationType.record:
        final id = destination.recordId;
        if (id == null) {
          _push(navigator, const NotificationsPage());
        } else {
          _push(
            navigator,
            SavedLocationsPage(
              isActive: true,
              initialRecordId: id,
              showEmbeddedToolbar: true,
            ),
          );
        }
      case NotificationDestinationType.fieldJob:
        _push(navigator, FieldJobsPage(initialJobId: destination.jobId));
      case NotificationDestinationType.invitation:
        _push(navigator, const CompanyInvitationsPage());
      case NotificationDestinationType.sharedData:
        _push(navigator, const SharedDataPage());
      case NotificationDestinationType.plans:
        _push(navigator, const PlansAccessPage());
      case NotificationDestinationType.inbox:
        _push(navigator, const NotificationsPage());
    }
  }

  static Future<bool> _selectWorkspace(
    ProviderContainer container,
    int? companyId,
  ) async {
    if (companyId == null) return true;
    var workspace = container.read(workspaceProvider);
    if (!workspace.companies.any((company) => company.id == companyId)) {
      await container.read(workspaceProvider.notifier).refresh();
      workspace = container.read(workspaceProvider);
    }
    if (!workspace.companies.any((company) => company.id == companyId)) {
      return false;
    }
    if (workspace.activeCompanyId != companyId) {
      await container.read(workspaceProvider.notifier).selectCompany(companyId);
    }
    return container.read(workspaceProvider).activeCompanyId == companyId;
  }

  static void _push(NavigatorState navigator, Widget page) {
    navigator.push(MaterialPageRoute<void>(builder: (_) => page));
  }
}
