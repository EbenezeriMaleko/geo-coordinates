import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/core/theme/app_theme.dart';

void main() {
  test('Inter changes the family while preserving typography metrics', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final textTheme = theme.textTheme;
      expect(textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(textTheme.displayLarge?.fontSize, 32);
      expect(textTheme.headlineSmall?.fontSize, 22);
      expect(textTheme.titleLarge?.fontSize, 18);
      expect(textTheme.bodyMedium?.fontSize, 14);
      expect(textTheme.displayLarge?.fontWeight, FontWeight.w500);
      expect(textTheme.bodyMedium?.fontWeight, FontWeight.w400);
      expect(textTheme.labelLarge?.fontWeight, FontWeight.w500);
    }
  });
}
