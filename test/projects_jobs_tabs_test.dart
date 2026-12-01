import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/workspaces/projects_jobs_tabs.dart';

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('Projects and jobs tabs work in $mode', (tester) async {
      var openedJobs = false;
      await tester.pumpWidget(
        MaterialApp(
          themeMode: mode,
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ProjectsJobsTabs(
                jobsSelected: false,
                onProjects: () {},
                onJobs: () => openedJobs = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Projects'), findsOneWidget);
      expect(find.text('Field jobs'), findsOneWidget);
      await tester.tap(find.text('Field jobs'));
      expect(openedJobs, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
