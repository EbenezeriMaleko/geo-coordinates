import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/core/widgets/app_feedback.dart';

void main() {
  testWidgets('shows a typed transient notification', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => AppFeedback.error(context, 'Save failed'),
              child: const Text('Show'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Save failed'), findsOneWidget);
    final icon = tester.widget<HugeIcon>(find.byType(HugeIcon));
    expect(icon.icon, HugeIcons.strokeRoundedAlertCircle);
  });

  testWidgets('inline banner supports title, action, and dismissal', (
    tester,
  ) async {
    var actionPressed = false;
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: AppFeedbackBanner(
            type: AppFeedbackType.warning,
            title: 'Connection interrupted',
            message: 'The operation will be retried.',
            actionLabel: 'Retry now',
            onAction: () => actionPressed = true,
            onDismiss: () => dismissed = true,
          ),
        ),
      ),
    );

    final warningIcon = tester.widget<HugeIcon>(find.byType(HugeIcon).first);
    expect(warningIcon.icon, HugeIcons.strokeRoundedAlert02);
    expect(find.text('Connection interrupted'), findsOneWidget);
    expect(find.text('The operation will be retried.'), findsOneWidget);

    await tester.tap(find.text('Retry now'));
    await tester.tap(
      find.ancestor(
        of: find.byType(HugeIcon).last,
        matching: find.byType(IconButton),
      ),
    );
    expect(actionPressed, isTrue);
    expect(dismissed, isTrue);
  });
}
