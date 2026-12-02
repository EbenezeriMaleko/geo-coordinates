import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/core/localization/app_localizations.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/land_map/ui/location_media_page.dart';

class _LoggedOutSession extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession.empty;
}

void main() {
  testWidgets('logged-out media state fits narrow layouts and themed app bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authSessionProvider.overrideWith(_LoggedOutSession.new)],
          child: MaterialApp(
            theme: theme,
            localizationsDelegates: const [AppLocalizations.delegate],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: LocationMediaPage(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Sign in to view uploaded media'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.backgroundColor, theme.colorScheme.surface);
      expect(appBar.foregroundColor, theme.colorScheme.onSurface);
      expect(appBar.iconTheme?.color, theme.colorScheme.onSurface);
      expect(appBar.titleTextStyle?.color, theme.colorScheme.onSurface);
      expect(tester.takeException(), isNull);
    }
  });
}
