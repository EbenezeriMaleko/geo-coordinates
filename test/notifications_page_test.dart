import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/notifications/ui/notifications_page.dart';

class _Session extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession(
    user: AuthUser.fromJson({'id': '1', 'is_verified': true}),
    token: 'test-token',
  );
}

void main() {
  testWidgets('tapping an inbox notification opens its details in a modal', (
    tester,
  ) async {
    final directory = await tester.runAsync(
      () => Directory.systemTemp.createTemp('notifications_page_'),
    );
    if (directory == null) throw StateError('Test directory was not created.');
    Hive.init(directory.path);
    await tester.runAsync(() async {
      await Hive.openBox('notification_preferences');
    });
    addTearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authSessionProvider.overrideWith(_Session.new)],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const NotificationsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Workspace update'), findsOneWidget);

        await tester.tap(find.text('Workspace update'));
        await tester.pumpAndSettle();

        expect(find.byType(NotificationsPage), findsOneWidget);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.text('Notification details'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Your field visit was updated.'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
      () => MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path.endsWith('/notifications')) {
          return http.Response(
            '{"data":[{"id":"notice-1","data":{"title":"Workspace update","body":"Your field visit was updated."},"created_at":"2026-12-02T07:00:00Z","read_at":null}],"meta":{"last_page":1,"unread_count":1}}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path.endsWith('/notifications/notice-1/read')) {
          return http.Response('{}', 200);
        }
        return http.Response('Unexpected request', 500);
      }),
    );
  });
}
