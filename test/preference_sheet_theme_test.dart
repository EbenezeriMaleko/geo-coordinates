import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/widget/app_backarrow.dart';
import 'package:taref_gps/features/widget/settings_sheet.dart';
import 'package:taref_gps/features/workspaces/workspace_page_style.dart';

void main() {
  testWidgets('company scaffold retains dark surfaces and readable text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: WorkspaceScaffold(
          company: true,
          appBar: AppBar(title: const Text('Company')),
          body: Builder(
            builder: (context) => Text(
              'Surface',
              key: const Key('surface'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
            ),
          ),
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
    expect(scaffold.backgroundColor, isNull);
    final text = tester.widget<Text>(find.byKey(const Key('surface')));
    expect(text.style?.color, AppTheme.dark.colorScheme.onSurface);
    expect(
      tester.widget<Theme>(find.byType(Theme).last).data.colorScheme.surface,
      AppTheme.dark.colorScheme.surface,
    );
  });

  testWidgets('workspace back arrow follows app bar foreground', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: WorkspaceScaffold(
            company: true,
            appBar: AppBar(
              leading: const AppBackButton(),
              title: const Text('Workspace'),
            ),
            body: const SizedBox(),
          ),
        ),
      );

      final icon = tester.widget<HugeIcon>(
        find.descendant(
          of: find.byType(AppBackButton),
          matching: find.byType(HugeIcon),
        ),
      );
      final foreground = theme.brightness == Brightness.dark
          ? theme.colorScheme.onSurface
          : const Color(0xFF17212F);
      expect(icon.color, foreground);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('preference sheets do not show two drag handles', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showPreferenceSheet<void>(
                context,
                (_) => const SheetFrame(
                  accent: Colors.blue,
                  icon: null,
                  title: 'Appearance',
                  child: SheetOptionTile(
                    accent: Colors.blue,
                    leading: Icon(Icons.sunny),
                    title: 'Light',
                    selected: true,
                    onTap: _noop,
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.showDragHandle, isFalse);
  });
}

void _noop() {}
