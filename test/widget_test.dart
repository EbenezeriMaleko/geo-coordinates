import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/core/localization/app_localizations.dart';
import 'package:taref_gps/core/localization/locale_provider.dart';
import 'package:taref_gps/features/land_map/ui/splash_page.dart';
import 'package:taref_gps/main.dart';

class _Locale extends LocaleNotifier {
  @override
  Locale? build() => const Locale('en');
}

void main() {
  testWidgets('app starts with the branded localized splash screen', (
    tester,
  ) async {
    const channel = MethodChannel('de.ffuf.in_app_update/methods');
    final update = Completer<Object?>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) => update.future,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localeProvider.overrideWith(_Locale.new)],
        child: const MyApp(),
      ),
    );
    expect(find.byType(SplashPage), findsOneWidget);
    expect(find.text('TaREF GPS Coordinates'), findsOneWidget);
    final context = tester.element(find.byType(SplashPage));
    expect(AppLocalizations.of(context).locale, const Locale('en'));
    expect(Theme.of(context).colorScheme.primary, const Color(0xFF001F3F));
    await tester.pumpWidget(const SizedBox.shrink());
    update.complete(null);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
