import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/core/localization/app_localizations.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/land_map/ui/profile_page.dart';
import 'package:taref_gps/features/subscriptions/entitlement_provider.dart';
import 'package:taref_gps/features/workspaces/workspace_provider.dart';

class _AdminSession extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession(
    user: AuthUser.fromJson({'id': '1', 'role': 'admin', 'is_verified': true}),
    token: 'test-token',
  );
}

class _Workspace extends WorkspaceNotifier {
  @override
  WorkspaceState build() => const WorkspaceState(
    companies: [CompanyWorkspace(id: 1, name: 'Survey company', role: 'owner')],
    activeCompanyId: null,
  );

  @override
  Future<void> refresh() async {}
}

void main() {
  testWidgets('profile workspace picker sizes to its options', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_AdminSession.new),
          workspaceProvider.overrideWith(_Workspace.new),
          workspaceCapabilitiesProvider.overrideWith(
            (ref) async => const WorkspaceCapabilities(
              permissions: {},
              authoritative: true,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: ProfilePage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Platform administration'));
    await tester.pumpAndSettle();

    expect(find.text('Choose workspace'), findsOneWidget);
    expect(find.text('Survey company'), findsOneWidget);
    final screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(
      tester.getSize(find.byType(BottomSheet)).height,
      lessThan(screenHeight * 0.72),
    );
    expect(tester.takeException(), isNull);
  });
}
