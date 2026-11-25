import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/subscriptions/entitlement_provider.dart';
import 'package:taref_gps/features/widget/plan_access_lock.dart';
import 'package:taref_gps/features/workspaces/field_jobs_page.dart';
import 'package:taref_gps/features/workspaces/workspace_provider.dart';

class _Session extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession(
    user: AuthUser.fromJson({'id': 1, 'is_verified': true}),
    token: 'synthetic',
  );
}

class _Company extends WorkspaceNotifier {
  @override
  WorkspaceState build() => const WorkspaceState(
    companies: [CompanyWorkspace(id: 1, name: 'Survey Co', role: 'owner')],
    activeCompanyId: 1,
  );
}

Map<String, dynamic> _jobs({required bool canWrite}) => {
  'can_manage': true,
  'can_write': canWrite,
  'membership_id': 4,
  'data': {'data': <Map<String, dynamic>>[], 'last_page': 1, 'total': 0},
};

void main() {
  testWidgets('manager sees plan lock when job creation is unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_Session.new),
          workspaceProvider.overrideWith(_Company.new),
          workspacePermissionsProvider.overrideWith(
            (ref) async => {'jobs.manage': true, 'jobs.progress': true},
          ),
          fieldJobsProvider.overrideWith(
            (ref, query) async => _jobs(canWrite: false),
          ),
        ],
        child: const MaterialApp(home: FieldJobsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New job'), findsOneWidget);
    expect(find.byType(PlanAccessLock), findsOneWidget);
    expect(
      tester.widget<PlanAccessLock>(find.byType(PlanAccessLock)).locked,
      isTrue,
    );
  });

  testWidgets('job management action stays hidden from role-denied member', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_Session.new),
          workspaceProvider.overrideWith(_Company.new),
          workspacePermissionsProvider.overrideWith(
            (ref) async => {'jobs.manage': false, 'jobs.progress': true},
          ),
          fieldJobsProvider.overrideWith(
            (ref, query) async => _jobs(canWrite: true),
          ),
        ],
        child: const MaterialApp(home: FieldJobsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New job'), findsNothing);
    expect(find.byType(PlanAccessLock), findsNothing);
  });
}
