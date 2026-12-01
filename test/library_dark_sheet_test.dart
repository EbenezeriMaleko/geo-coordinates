import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:taref_gps/features/widget/saved_location_widgets.dart';

void main() {
  testWidgets('Library action row and text sheet use dark theme colors', (
    tester,
  ) async {
    final theme = ThemeData(brightness: Brightness.dark);
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                SavedActionRow(
                  icon: HugeIcons.strokeRoundedEdit02,
                  label: 'Rename',
                  accent: theme.colorScheme.primary,
                  onTap: () {},
                ),
                TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    backgroundColor: theme.colorScheme.surface,
                    builder: (_) => SavedTextInputSheet(
                      accent: theme.colorScheme.primary,
                      icon: HugeIcons.strokeRoundedEdit02,
                      title: 'Rename location',
                      label: 'Name',
                      initialText: 'Farm',
                      confirmLabel: 'Save',
                      cancelLabel: 'Cancel',
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.text('Rename')).style?.color,
      theme.colorScheme.onSurface,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<Text>(find.text('Rename location')).style?.color,
      theme.colorScheme.onSurface,
    );
    expect(
      tester.widget<Text>(find.text('Cancel')).style?.color,
      theme.colorScheme.onSurfaceVariant,
    );
  });
}
