import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/subscriptions/entitlement_provider.dart';
import 'package:taref_gps/features/workspaces/job_review_page.dart';
import 'package:taref_gps/features/workspaces/workspace_provider.dart';

class _Session extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession(
    user: AuthUser.fromJson({'id': 1, 'is_verified': true}),
    token: 'synthetic',
  );
}

class _Workspace extends WorkspaceNotifier {
  @override
  WorkspaceState build() => const WorkspaceState(
    companies: [
      CompanyWorkspace(id: 2, name: 'Survey company', role: 'reviewer'),
    ],
    activeCompanyId: 2,
  );
}

Widget page(
  Map<String, dynamic> review, {
  FeatureDecision decision = const FeatureDecision(
    allowed: true,
    name: 'Review',
  ),
  bool manager = false,
  bool canSubmit = false,
}) => ProviderScope(
  overrides: [
    authSessionProvider.overrideWith(_Session.new),
    workspaceProvider.overrideWith(_Workspace.new),
    entitlementProvider.overrideWith(
      (ref) async => {'company.review_workflow': decision},
    ),
    jobReviewProvider.overrideWith((ref, id) async => review),
  ],
  child: MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(1.5)),
      child: child!,
    ),
    home: JobReviewPage(
      job: const {
        'id': 5,
        'title': 'Northern boundary survey',
        'status': 'completed',
      },
      company: 2,
      manager: manager,
      writable: true,
      canSubmit: canSubmit,
      onChanged: () {},
    ),
  ),
);

void main() {
  testWidgets(
    'server-authorized reviewer sees decisions without manager flag',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        page({
          'state': 'submitted',
          'submitted_by': 3,
          'permissions': {'can_decide': true},
        }),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Approve'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Approve'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Request changes'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Request changes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('plan lock is hidden from a role-ineligible viewer', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(
        {
          'state': 'submitted',
          'submitted_by': 3,
          'permissions': {
            'can_submit': false,
            'can_reopen': false,
            'can_decide': false,
          },
        },
        decision: const FeatureDecision(
          allowed: false,
          name: 'Review',
          reason: 'plan_required',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review access — Plans & Access'), findsNothing);
    expect(find.text('Approve'), findsNothing);
  });
  testWidgets('server-authorized reviewer sees plan lock when plan is denied', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(
        {
          'state': 'submitted',
          'submitted_by': 3,
          'permissions': {'can_decide': true},
        },
        decision: const FeatureDecision(
          allowed: false,
          name: 'Review',
          reason: 'company_subscription_expired',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review access — Plans & Access'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });
  testWidgets('unavailable review service does not show a plan lock', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(
        {
          'state': 'submitted',
          'submitted_by': 3,
          'permissions': {'can_decide': true},
        },
        decision: const FeatureDecision(
          allowed: false,
          name: 'Review',
          reason: 'feature_unavailable',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review access — Plans & Access'), findsNothing);
    expect(
      find.text(
        'The review workflow is not available on this server. Refresh to check again.',
      ),
      findsOneWidget,
    );
  });
  testWidgets('self approval and absent server permission hide decisions', (
    tester,
  ) async {
    await tester.pumpWidget(
      page({
        'state': 'submitted',
        'submitted_by': 1,
        'permissions': {'can_decide': false},
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Request changes'), findsNothing);
    expect(
      find.text('Another company manager must review this submission.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'server-unavailable review shows retry instead of action controls',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSessionProvider.overrideWith(_Session.new),
            workspaceProvider.overrideWith(_Workspace.new),
            entitlementProvider.overrideWith((ref) async => {}),
            jobReviewProvider.overrideWith(
              (ref, id) async => throw Exception('Reviews unavailable'),
            ),
          ],
          child: MaterialApp(
            home: JobReviewPage(
              job: const {'id': 5},
              company: 2,
              manager: true,
              writable: true,
              canSubmit: true,
              onChanged: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
    },
  );
}
