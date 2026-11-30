import 'dart:async';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taref_gps/features/subscriptions/plans_catalog.dart';
import 'package:taref_gps/features/subscriptions/subscription_provider.dart';
import 'package:taref_gps/features/workspaces/workspace_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/subscriptions/feature_access_section.dart';
import 'package:taref_gps/features/subscriptions/entitlement_provider.dart';

class _GuestSession extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession.empty;
}

class _PersonalWorkspace extends WorkspaceNotifier {
  @override
  WorkspaceState build() => const WorkspaceState.personal();
}

void main() {
  test(
    'server availability and company access are not reported as paid locks',
    () {
      expect(
        FeatureAccessSection.status(
          const FeatureDecision(allowed: true, name: 'Map'),
        ),
        'Available',
      );
      expect(
        FeatureAccessSection.status(
          const FeatureDecision(
            allowed: false,
            name: 'Map',
            reason: 'subscription_required',
          ),
        ),
        'Plan access required',
      );
      expect(
        FeatureAccessSection.status(
          const FeatureDecision(
            allowed: false,
            name: 'Jobs',
            reason: 'feature_unavailable',
          ),
        ),
        'Not available yet',
      );
      expect(
        FeatureAccessSection.status(
          const FeatureDecision(
            allowed: false,
            name: 'Jobs',
            reason: 'company_workspace_required',
          ),
        ),
        'Company workspace required',
      );
      expect(
        FeatureAccessSection.status(
          const FeatureDecision(
            allowed: false,
            name: 'Jobs',
            reason: 'company_subscription_expired',
          ),
        ),
        'Company plan ended',
      );
    },
  );
  testWidgets('feature rows explain access and only plan locks open plans', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_GuestSession.new),
          workspaceProvider.overrideWith(_PersonalWorkspace.new),
          entitlementProvider.overrideWith(
            (ref) async => {
              'map': const FeatureDecision(allowed: true, name: 'Standard map'),
              'role': const FeatureDecision(
                allowed: false,
                name: 'Team admin',
                reason: 'company_role_forbidden',
              ),
              'plan': const FeatureDecision(
                allowed: false,
                name: 'Google maps',
                reason: 'subscription_required',
              ),
            },
          ),
          subscriptionOverviewProvider.overrideWith(
            (ref) async => {'plans': <Map>[]},
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: FeatureAccessSection())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Available'), findsOneWidget);
    expect(find.text('Restricted by company role'), findsOneWidget);
    expect(find.text('Plan access required'), findsOneWidget);
    expect(find.text('View plans'), findsOneWidget);
    await tester.tap(find.text('Standard map'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('View plans'));
    await tester.pumpAndSettle();
    expect(find.byType(PlansCatalogPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'background access refresh keeps the current workspace list visible',
    (tester) async {
      final refresh = Completer<Map<String, FeatureDecision>>();
      var calls = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSessionProvider.overrideWith(_GuestSession.new),
            workspaceProvider.overrideWith(_PersonalWorkspace.new),
            entitlementProvider.overrideWith((ref) {
              calls++;
              if (calls == 1) {
                return Future.value({
                  'map': const FeatureDecision(
                    allowed: true,
                    name: 'Standard map',
                  ),
                });
              }
              return refresh.future;
            }),
          ],
          child: const MaterialApp(
            home: Scaffold(body: FeatureAccessSection()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Standard map'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FeatureAccessSection)),
      );
      container.invalidate(entitlementProvider);
      await tester.pump();
      expect(find.text('Standard map'), findsOneWidget);
      expect(find.text('Checking workspace access...'), findsNothing);
      refresh.complete({
        'map': const FeatureDecision(
          allowed: false,
          name: 'Standard map',
          reason: 'subscription_required',
        ),
      });
      await tester.pumpAndSettle();
      expect(find.text('Plan access required'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
