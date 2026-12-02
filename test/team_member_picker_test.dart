import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/widget/app_backarrow.dart';
import 'package:taref_gps/features/workspaces/team_member_picker.dart';
import 'package:taref_gps/features/workspaces/workspace_provider.dart';

class _Company extends WorkspaceNotifier {
  @override
  WorkspaceState build() => const WorkspaceState(
    companies: [CompanyWorkspace(id: 1, name: 'Survey', role: 'admin')],
    activeCompanyId: 1,
  );
}

void main() {
  testWidgets('member picker uses responsive borderless member cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceProvider.overrideWith(_Company.new),
          memberSearchProvider.overrideWith(
            (ref, query) async => {
              'data': [
                {
                  'id': 5,
                  'name': 'Alex Fieldworker',
                  'email': 'alex@example.test',
                },
              ],
              'last_page': 1,
            },
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: TeamMemberPicker(team: 3, onAdded: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppBackButton), findsOneWidget);
    expect(find.text('Find a company member'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'alex');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Alex Fieldworker'), findsOneWidget);
    expect(find.text('alex@example.test'), findsOneWidget);
    expect(find.byTooltip('Add member'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
