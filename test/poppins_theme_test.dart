import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:taref_gps/core/theme/app_theme.dart';

void main() {
  testWidgets('Poppins is available offline in both themes', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    addTearDown(() => GoogleFonts.config.allowRuntimeFetching = true);

    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                Text('Map and records', style: GoogleFonts.poppins()),
                for (final weight in [
                  FontWeight.w400,
                  FontWeight.w500,
                  FontWeight.w600,
                  FontWeight.w700,
                ])
                  Text(
                    'Weight ${weight.value}',
                    style: GoogleFonts.poppins(fontWeight: weight),
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Poppins');
      expect(
        tester.widget<Text>(find.text('Map and records')).style?.fontFamily,
        startsWith('Poppins'),
      );
    }
  });
}
