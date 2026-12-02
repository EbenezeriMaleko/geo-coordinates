import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/land_map/ui/record_custom_fields_summary.dart';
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
  test('custom-field values format supported types and empty values', () {
    expect(
      RecordCustomFieldValue.fromJson({
        'name': 'Verified',
        'type': 'boolean',
        'value': true,
      }).displayValue,
      'Yes',
    );
    expect(
      RecordCustomFieldValue.fromJson({
        'name': 'Verified',
        'type': 'boolean',
        'value': false,
      }).displayValue,
      'No',
    );
    expect(
      RecordCustomFieldValue.fromJson({
        'name': 'Reference',
        'type': 'text',
        'value': '   ',
      }).displayValue,
      'Not set',
    );
  });

  testWidgets('shows custom-field values in the record summary', (
    tester,
  ) async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/lands/44/custom-fields');
      expect(request.headers['Authorization'], 'Bearer synthetic');
      return http.Response(
        jsonEncode({
          'data': {
            'fields': [
              {
                'name': 'Inspection reference',
                'type': 'text',
                'value': 'QA-014',
              },
              {'name': 'Verified on site', 'type': 'boolean', 'value': false},
              {'name': 'Inspection date', 'type': 'date', 'value': null},
            ],
          },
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
          home: Scaffold(
            body: RecordCustomFieldsSummary(
              record: '44',
              company: null,
              client: client,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Inspection reference'), findsOneWidget);
    expect(find.text('QA-014'), findsOneWidget);
    expect(find.text('Verified on site'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
    expect(find.text('Inspection date'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('custom-field summary supports dark mode', (tester) async {
    final client = MockClient((_) async {
      return http.Response(
        jsonEncode({
          'data': {'fields': []},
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
          home: Scaffold(
            body: RecordCustomFieldsSummary(
              record: '44',
              company: null,
              client: client,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final colors = AppTheme.dark.colorScheme;
    expect(
      find.byWidgetPredicate((widget) {
        if (widget is! Container) return false;
        final decoration = widget.decoration;
        return decoration is BoxDecoration &&
            decoration.color == colors.surface;
      }),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.text('Custom fields')).style?.color,
      colors.onSurface,
    );
    expect(
      tester
          .widget<Text>(
            find.text('No custom fields have been added to this record.'),
          )
          .style
          ?.color,
      colors.onSurfaceVariant,
    );
    expect(tester.takeException(), isNull);
  });
}
