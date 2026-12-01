import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/core/widgets/app_action_sheet.dart';

void main() {
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
      'action sheet fits a narrow screen and runs its action in $brightness',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var openedPlans = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showAppActionSheet(
                    context,
                    title: 'Cloud record limit reached',
                    message:
                        'Your records are saved on this device. Cloud sync will resume when your workspace has room or your plan is upgraded.',
                    actionLabel: 'See plans',
                    onAction: () => openedPlans = true,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Cloud record limit reached'), findsOneWidget);
        await tester.tap(find.text('See plans'));
        await tester.pumpAndSettle();
        expect(openedPlans, isTrue);
        expect(find.text('Cloud record limit reached'), findsNothing);
      },
    );
  }
}
