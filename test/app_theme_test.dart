import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/core/theme/app_tokens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundles every supported Inter weight', () async {
    for (final asset in <String>[
      'lib/assets/fonts/Inter-Regular.ttf',
      'lib/assets/fonts/Inter-Medium.ttf',
      'lib/assets/fonts/Inter-SemiBold.ttf',
      'lib/assets/fonts/Inter-Bold.ttf',
    ]) {
      final bytes = await rootBundle.load(asset);
      expect(bytes.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  test('light and dark themes share stable typography and controls', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(theme.textTheme.bodyMedium?.fontFamily, AppTheme.fontFamily);
      expect(theme.textTheme.bodyMedium?.fontSize, 14);
      expect(theme.textTheme.headlineSmall?.fontWeight, FontWeight.w500);
      expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w500);
      expect(theme.textTheme.labelLarge?.fontWeight, FontWeight.w500);
      expect(
        theme.filledButtonTheme.style?.minimumSize?.resolve({}),
        const Size(0, AppSizes.controlHeight),
      );
    }
  });

  testWidgets('explicit GoogleFonts Inter styles use bundled assets', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final style = GoogleFonts.inter(fontWeight: FontWeight.w700);
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: Text('Bundled Inter', style: style)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
