import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/land_map/ui/record_self_check_page.dart';
import 'package:taref_gps/features/workspaces/workspace_provider.dart';

class _Session extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession(
    user: AuthUser.fromJson({'id': 1, 'is_verified': true}),
    token: 'synthetic',
  );
}

class _Workspace extends WorkspaceNotifier {
  @override
  WorkspaceState build() => const WorkspaceState.personal();
}

void main() {
  test('self-check response parses tolerance measurements', () {
    final check = RecordPointSelfCheck.fromJson({
      'land_point_id': 12,
      'difference_meters': '3.25',
      'tolerance_meters': '5.00',
      'device_accuracy_meters': '2.40',
      'within_tolerance': true,
      'checker': {'name': 'Field Operator'},
      'created_at': '2026-11-26T08:30:00Z',
    });

    expect(check.pointId, 12);
    expect(check.differenceMeters, 3.25);
    expect(check.toleranceMeters, 5);
    expect(check.deviceAccuracyMeters, 2.4);
    expect(check.withinTolerance, isTrue);
    expect(check.checkerName, 'Field Operator');
  });

  testWidgets('shows passed and failed latest point checks', (tester) async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/lands/44/point-checks');
      expect(request.headers['Authorization'], 'Bearer synthetic');
      return http.Response(
        jsonEncode({
          'data': [
            {
              'land_point_id': 12,
              'difference_meters': '3.25',
              'tolerance_meters': '5.00',
              'device_accuracy_meters': '2.40',
              'within_tolerance': true,
              'checker': {'name': 'Field Operator'},
              'created_at': '2026-11-26T08:30:00Z',
            },
            {
              'land_point_id': 13,
              'difference_meters': '8.10',
              'tolerance_meters': '5.00',
              'device_accuracy_meters': '3.10',
              'within_tolerance': false,
              'checker': {'name': 'Survey Lead'},
              'created_at': '2026-11-26T08:35:00Z',
            },
          ],
        }),
        200,
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_Session.new),
          workspaceProvider.overrideWith(_Workspace.new),
        ],
        child: MaterialApp(
          home: RecordSelfCheckPage(
            record: '44',
            company: null,
            pointLabels: const {12: 'Corner A'},
            client: client,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Some points require attention'), findsOneWidget);
    expect(find.text('Corner A'), findsOneWidget);
    expect(find.text('Within tolerance'), findsOneWidget);
    expect(find.text('Point #13'), findsOneWidget);
    expect(find.text('Outside tolerance'), findsOneWidget);
    expect(find.text('8.10 m'), findsOneWidget);
    expect(find.text('Survey Lead'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('self-check results support dark mode', (tester) async {
    final client = MockClient((_) async {
      return http.Response(
        jsonEncode({
          'data': [
            {
              'land_point_id': 12,
              'difference_meters': 3.25,
              'tolerance_meters': 5,
              'device_accuracy_meters': 2.4,
              'within_tolerance': true,
              'checker': {'name': 'Field Operator'},
              'created_at': '2026-11-26T08:30:00Z',
            },
          ],
        }),
        200,
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_Session.new),
          workspaceProvider.overrideWith(_Workspace.new),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: RecordSelfCheckPage(
            record: '44',
            company: null,
            client: client,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final colors = AppTheme.dark.colorScheme;
    final backIcon = tester.widget<HugeIcon>(
      find.descendant(
        of: find.byTooltip('Back'),
        matching: find.byType(HugeIcon),
      ),
    );
    expect(backIcon.color, colors.primary);
    expect(
      tester.widget<Text>(find.text('Difference')).style?.color,
      colors.onSurfaceVariant,
    );
    expect(
      tester
          .widget<Text>(find.text('1 latest point checks passed.'))
          .style
          ?.color,
      const Color(0xFFD1FAE5),
    );
    expect(tester.takeException(), isNull);
  });
}
