import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/core/widgets/app_layout.dart';
import 'package:taref_gps/features/widget/profile_widget.dart';
import 'package:taref_gps/features/widget/settings_sheet.dart';

void main() {
  testWidgets('empty state fits a small screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: const Scaffold(
            body: AppEmptyState(
              icon: HugeIcons.strokeRoundedBookmark01,
              title: 'No matching saved locations',
              message:
                  'Try changing the search text, filters, sorting, or group.',
              actionLabel: 'Clear filters',
              onAction: _noop,
            ),
          ),
        ),
      ),
    );

    expect(find.text('No matching saved locations'), findsOneWidget);
    expect(find.byType(HugeIcon), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile sections use shared surfaces in dark mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: ProfileSection(
            title: 'Account',
            children: [
              ProfileTile(
                icon: HugeIcons.strokeRoundedUser,
                title: 'Profile',
                subtitle: 'Manage your account',
                onTap: _noop,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(AppSurface), findsOneWidget);
    expect(find.text('Account'), findsOneWidget);
    expect(find.text('Manage your account'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shared sheet supports dark mode and large text', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  (_) => const SheetFrame(
                    accent: Color(0xFF80BFFF),
                    icon: HugeIcons.strokeRoundedBuilding03,
                    title: 'Choose workspace',
                    subtitle:
                        'Personal records and company records stay separate.',
                    child: SheetOptionTile(
                      accent: Color(0xFF80BFFF),
                      leading: SheetLeadingIcon(
                        icon: HugeIcons.strokeRoundedUser,
                        accent: Color(0xFF80BFFF),
                      ),
                      title: 'Personal workspace',
                      selected: true,
                      onTap: _noop,
                    ),
                  ),
                ),
                child: const Text('Open sheet'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Choose workspace'), findsOneWidget);
    expect(find.text('Personal workspace'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
