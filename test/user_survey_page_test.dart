import 'package:taref_gps/core/localization/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/ui/contact_us_page.dart';
import 'package:taref_gps/features/land_map/ui/user_survey_page.dart';

void main() {
  testWidgets('survey stays usable on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF001F3F)),
        ),
        home: const UserSurveyPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Share your experience'), findsOneWidget);
    expect(find.text('Save response'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('survey uses dark surfaces and selected score contrast', (
    tester,
  ) async {
    final theme = ThemeData.dark();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: const [AppLocalizations.delegate],
        home: const UserSurveyPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      theme.scaffoldBackgroundColor,
    );
    await tester.ensureVisible(find.text('3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.text('3')).style?.color,
      theme.colorScheme.onPrimary,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('contact page uses dark app bar and information cards', (
    tester,
  ) async {
    final theme = ThemeData.dark();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: const [AppLocalizations.delegate],
        home: const ContactUsPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
      theme.colorScheme.surface,
    );
    final card = tester.widget<Material>(
      find
          .ancestor(of: find.text('Address'), matching: find.byType(Material))
          .first,
    );
    expect(card.color, theme.colorScheme.surface);
    expect(tester.takeException(), isNull);
  });
}
