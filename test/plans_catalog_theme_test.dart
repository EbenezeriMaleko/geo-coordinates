import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/widget/app_backarrow.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/subscriptions/plans_catalog.dart';
import 'package:taref_gps/features/subscriptions/subscription_provider.dart';
import 'package:taref_gps/features/workspaces/workspace_provider.dart';

class _Workspace extends WorkspaceNotifier {
  @override
  WorkspaceState build() => const WorkspaceState.personal();
}

class _LoggedOutSession extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession.empty;
}

void main() {
  testWidgets(
    'active subscriber can request a different plan with replacement warning',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSessionProvider.overrideWith(_LoggedOutSession.new),
            workspaceProvider.overrideWith(_Workspace.new),
            subscriptionOverviewProvider.overrideWith(
              (ref) async => {
                'plans': [
                  {
                    'id': 2,
                    'name': 'Field Plus',
                    'price': 9,
                    'currency': 'USD',
                    'billing_interval': 'monthly',
                    'features': [],
                  },
                ],
                'subscription': {
                  'id': 1,
                  'plan': {'id': 1, 'name': 'Basic'},
                },
                'can_request': true,
                'has_pending_request': false,
              },
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const PlansCatalogPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Request plan change'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('approval ends it immediately'),
        findsOneWidget,
      );
      expect(find.textContaining('No automatic refund'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('plan request sheet uses readable themed action colors', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSessionProvider.overrideWith(_LoggedOutSession.new),
            workspaceProvider.overrideWith(_Workspace.new),
            subscriptionOverviewProvider.overrideWith(
              (ref) async => {
                'plans': [
                  {
                    'id': 1,
                    'name': 'Field Plus',
                    'currency': 'USD',
                    'price': 9,
                    'billing_interval': 'monthly',
                    'features': ['Offline maps'],
                  },
                ],
                'can_request': true,
                'has_pending_request': false,
              },
            ),
          ],
          child: MaterialApp(theme: theme, home: const PlansCatalogPage()),
        ),
      );
      await tester.pumpAndSettle();
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.titleTextStyle?.color, theme.colorScheme.onSurface);
      final backIcon = tester.widget<HugeIcon>(
        find.descendant(
          of: find.byType(AppBackButton),
          matching: find.byType(HugeIcon),
        ),
      );
      expect(backIcon.color, theme.colorScheme.onSurface);

      await tester.tap(find.text('Request Field Plus'));
      await tester.pumpAndSettle();

      final bottomSheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(bottomSheet.showDragHandle, isFalse);

      final submitFinder = find.ancestor(
        of: find.text('Submit request'),
        matching: find.byType(FilledButton),
      );
      expect(submitFinder, findsOneWidget);
      final button = tester.widget<FilledButton>(submitFinder);
      expect(
        button.style?.backgroundColor?.resolve({}),
        theme.colorScheme.primary,
      );
      expect(
        button.style?.foregroundColor?.resolve({}),
        theme.colorScheme.onPrimary,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
