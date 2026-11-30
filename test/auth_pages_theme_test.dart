import 'package:country_code_picker/country_code_picker.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:taref_gps/features/auth/ui/auth_form_icon.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/auth/ui/forgot_password_page.dart';
import 'package:taref_gps/features/auth/ui/reset_password_page.dart';
import 'package:taref_gps/features/auth/ui/update_profile_page.dart';
import 'package:taref_gps/features/auth/ui/change_password_page.dart';
import 'package:taref_gps/features/auth/ui/account_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:taref_gps/core/localization/app_localizations.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/auth/ui/login_page.dart';
import 'package:taref_gps/features/auth/ui/register_page.dart';
import 'package:taref_gps/features/widget/settings_sheet.dart';

class _GuestSession extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession.empty;
}

class _SignedInSession extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession(
    user: AuthUser.fromJson({
      'id': '1',
      'name': 'Ebenezeri Maleko',
      'email': 'cebendemalek@gmail.com',
      'phone': '+25574530781',
      'is_verified': true,
    }),
    token: 'test-token',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  setUpAll(() async {
    for (final weight in [
      FontWeight.w400,
      FontWeight.w500,
      FontWeight.w600,
      FontWeight.w700,
    ]) {
      GoogleFonts.inter(fontWeight: weight);
    }
    await GoogleFonts.pendingFonts().timeout(const Duration(seconds: 10));
  });

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    final mode = theme.brightness.name;
    for (final page in [const LoginPage(), const RegisterPage()]) {
      testWidgets('${page.runtimeType} uses $mode surfaces and input colors', (
        tester,
      ) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authSessionProvider.overrideWith(_GuestSession.new)],
            child: MaterialApp(
              theme: theme,
              localizationsDelegates: const [AppLocalizations.delegate],
              supportedLocales: AppLocalizations.supportedLocales,
              home: page,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
        expect(scaffold.backgroundColor, theme.scaffoldBackgroundColor);
        final field = tester.widget<TextField>(
          find.descendant(
            of: find.byType(TextFormField).first,
            matching: find.byType(TextField),
          ),
        );
        expect(
          field.decoration?.fillColor,
          theme.colorScheme.surfaceContainerHighest,
        );
        final prefix = find.descendant(
          of: find.byType(TextFormField).first,
          matching: find.byType(AuthFormIcon),
        );
        expect(prefix, findsOneWidget);
        expect(tester.getSize(prefix).width, 48);
        expect(
          tester.getSize(
            find.descendant(of: prefix, matching: find.byType(HugeIcon)),
          ),
          const Size.square(20),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      });
    }
  }
  testWidgets('registration requires a phone and themes the country picker', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authSessionProvider.overrideWith(_GuestSession.new)],
        child: MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const RegisterPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final phoneField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Number without country code',
    );
    await tester.ensureVisible(phoneField);
    await tester.pumpAndSettle();
    expect(find.text('Phone number'), findsOneWidget);
    expect(find.text('Phone number (optional)'), findsNothing);
    expect(find.text('+255'), findsNothing);
    final flagHeight = tester.getSize(find.byType(CountryCodePicker)).height;
    final fieldHeight = tester.getSize(phoneField).height;
    expect(flagHeight, fieldHeight);
    expect(
      tester
          .state<FormFieldState<String>>(
            find.ancestor(of: phoneField, matching: find.byType(TextFormField)),
          )
          .validate(),
      isFalse,
    );
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(CountryCodePicker)).dy,
      tester.getTopLeft(phoneField).dy,
    );

    await tester.tap(find.byType(CountryCodePicker));
    await tester.pumpAndSettle();
    final pickerDialog = tester.widget<SelectionDialog>(
      find.byType(SelectionDialog),
    );
    expect(pickerDialog.backgroundColor, AppTheme.dark.colorScheme.surface);
    expect(find.text('Select country'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signed-in Account rows align on a phone-sized screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authSessionProvider.overrideWith(_SignedInSession.new)],
        child: MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const AccountPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.text('Ebenezeri Maleko')).style?.fontSize,
      17,
    );
    expect(tester.widget<Text>(find.text('Profile')).style?.fontSize, 14);
    expect(
      tester.widget<Text>(find.text('Update profile')).style?.fontSize,
      15,
    );
    expect(
      tester.getTopLeft(find.text('Update profile')).dx,
      tester.getTopLeft(find.text('Edit name, email and phone number')).dx,
    );
    await tester.ensureVisible(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Account forms use the Settings sheet frame', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authSessionProvider.overrideWith(_SignedInSession.new)],
        child: MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const AccountPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final title in [
      'Update profile',
      'Change password',
      'Delete account',
    ]) {
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.byType(SheetFrame), findsOneWidget);
      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.backgroundColor, AppTheme.dark.colorScheme.surface);
      expect(sheet.showDragHandle, isFalse);
      expect(tester.takeException(), isNull);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
    }
  });

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    for (final page in [
      const ForgotPasswordPage(),
      const ResetPasswordPage(),
      const UpdateProfilePage(),
      const ChangePasswordPage(),
      const AccountPage(),
    ]) {
      testWidgets('${page.runtimeType} renders in ${theme.brightness.name}', (
        tester,
      ) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authSessionProvider.overrideWith(_GuestSession.new)],
            child: MaterialApp(
              theme: theme,
              localizationsDelegates: const [AppLocalizations.delegate],
              supportedLocales: AppLocalizations.supportedLocales,
              home: page,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Scaffold), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      });
    }
  }
}
