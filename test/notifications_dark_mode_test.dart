import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/notifications/ui/notifications_page.dart';

class _Session extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession.empty;
}

void main() {
  testWidgets('notifications page uses dark theme surfaces and text', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authSessionProvider.overrideWith(_Session.new)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const NotificationsPage(),
        ),
      ),
    );
    await tester.pump();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor, AppTheme.dark.scaffoldBackgroundColor);

    final title = tester.widget<Text>(find.text('Notifications'));
    expect(title.style?.color, AppTheme.dark.colorScheme.onSurface);

    final pushTitle = tester.widget<Text>(
      find.text('Mobile push notifications'),
    );
    expect(pushTitle.style?.color, AppTheme.dark.colorScheme.onSurface);

    expect(find.text('Sign in to view notifications.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
