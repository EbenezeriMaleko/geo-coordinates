import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/auth/ui/device_sessions_page.dart';

class _Session extends AuthSessionNotifier {
  @override
  AuthSession build() => AuthSession(
    user: AuthUser.fromJson({'id': 1, 'is_verified': true}),
    token: 'synthetic',
  );
}

class _Devices extends DeviceSessionService {
  _Devices({
    this.currentName = 'Current phone',
    this.otherName = 'Other phone',
  });

  final String currentName;
  final String otherName;
  int? revoked;
  bool fail = false;
  bool revokedOthers = false;
  @override
  Future<void> revokeOthers(String token) async {
    revokedOthers = true;
    revoked = -1;
  }

  @override
  Future<Map<String, dynamic>> list(String token, int page) async => {
    'available': true,
    'enforced': true,
    'login_limit': 2,
    'last_page': 2,
    'sessions': page == 2
        ? [
            {'id': 3, 'name': 'Older laptop', 'current': false},
          ]
        : [
            {
              'id': 1,
              'name': currentName,
              'current': true,
              'ip_address': '2001:db8::1',
              'browser': 'Firefox 132.0',
              'operating_system': 'Linux',
              'location': 'Tanzania',
              'created_at': '2026-12-09T10:00:00Z',
              'last_used_at': '2026-12-09T11:00:00Z',
            },
            if (revoked == null) {'id': 2, 'name': otherName, 'current': false},
          ],
  };
  @override
  Future<void> revoke(String token, int id) async {
    if (fail) throw Exception('Unable to sign out this device.');
    revoked = id;
  }
}

class _SparseDevices extends DeviceSessionService {
  @override
  Future<Map<String, dynamic>> list(String token, int page) async => {
    'available': false,
    'enforced': false,
    'last_page': 1,
    'sessions': [
      {'id': 1, 'name': 'iPhone', 'current': true},
    ],
  };
}

Widget devices(DeviceSessionService service, {ThemeData? theme}) =>
    ProviderScope(
      overrides: [
        authSessionProvider.overrideWith(_Session.new),
        deviceSessionServiceProvider.overrideWithValue(service),
      ],
      child: MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: const DeviceSessionsPage(),
      ),
    );

void main() {
  testWidgets('other session details expand only when requested', (
    tester,
  ) async {
    await tester.pumpWidget(devices(_Devices()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('View details'), 150);
    expect(find.text('#2'), findsNothing);
    await tester.tap(find.text('View details'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Hide details'), 150);
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(find.text('#2'), findsOneWidget);
    await tester.tap(find.text('Hide details'));
    await tester.pumpAndSettle();
    expect(find.text('#2'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'bulk sign-out requires confirmation and preserves current device',
    (tester) async {
      final service = _Devices();
      await tester.pumpWidget(devices(service));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out all other devices'));
      await tester.pumpAndSettle();
      expect(service.revokedOthers, isFalse);
      await tester.tap(find.text('Sign out other devices'));
      await tester.pumpAndSettle();
      expect(service.revokedOthers, isTrue);
      expect(find.text('Current phone'), findsOneWidget);
      expect(find.text('Other phone'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('session details show available metadata', (tester) async {
    await tester.pumpWidget(devices(_Devices()));
    await tester.pumpAndSettle();
    expect(find.text('2001:db8::1'), findsOneWidget);
    expect(find.text('Firefox 132.0'), findsOneWidget);
    expect(find.text('Linux'), findsOneWidget);
    expect(find.text('Tanzania'), findsOneWidget);
    expect(find.text('Signed in'), findsOneWidget);
    expect(find.text('Last used'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Other phone'), 150);
    await tester.pumpAndSettle();
    expect(find.text('Not available'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('missing device details and dates are omitted', (tester) async {
    await tester.pumpWidget(devices(_SparseDevices()));
    await tester.pumpAndSettle();
    expect(find.text('iPhone'), findsOneWidget);
    expect(find.text('Session'), findsOneWidget);
    expect(find.text('Sign-in IP'), findsNothing);
    expect(find.text('Browser / app'), findsNothing);
    expect(find.text('Operating system'), findsNothing);
    expect(find.text('Approximate location'), findsNothing);
    expect(find.text('Signed in'), findsNothing);
    expect(find.text('Last used'), findsNothing);
    expect(find.text('Not available'), findsNothing);
    expect(
      find.text('Some device details are unavailable on this server.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'current device has no revoke action and other devices require confirmation',
    (tester) async {
      final service = _Devices();
      await tester.pumpWidget(devices(service));
      await tester.pumpAndSettle();
      expect(find.text('Current device'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Sign out device'), 200);
      await tester.pumpAndSettle();
      expect(find.text('Sign out device'), findsOneWidget);
      await tester.tap(find.text('Sign out device'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(service.revoked, isNull);
      await tester.tap(find.text('Sign out device'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out device').last);
      await tester.pumpAndSettle();
      expect(service.revoked, 2);
      expect(find.text('Other phone'), findsNothing);
      expect(find.text('Current phone'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('failed revocation keeps the other session visible', (
    tester,
  ) async {
    await tester.pumpWidget(devices(_Devices()..fail = true));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Sign out device'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out device'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out device').last);
    await tester.pumpAndSettle();
    expect(find.text('Other phone'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 1500));
    await tester.pumpAndSettle();
    expect(find.text('Unable to sign out this device.'), findsOneWidget);
  });
  testWidgets('device pagination fits narrow enlarged text', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(devices(_Devices()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next devices page'));
    await tester.pumpAndSettle();
    expect(find.text('Older laptop'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'status badges stay beside names and align right on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        devices(
          _Devices(
            currentName: 'TaREF GPS - iOS',
            otherName: 'TaREF GPS - android',
          ),
          theme: AppTheme.dark,
        ),
      );
      await tester.pumpAndSettle();

      final currentName = find.text('TaREF GPS - iOS');
      final currentStatus = find.text('Current device');
      expect(
        tester.getTopLeft(currentStatus).dx,
        greaterThan(tester.getTopRight(currentName).dx),
      );
      expect(
        tester.getTopLeft(currentStatus).dy,
        lessThan(tester.getBottomLeft(currentName).dy),
      );
      final otherName = find.text('TaREF GPS - android');
      await tester.scrollUntilVisible(otherName, 150);
      await tester.pumpAndSettle();
      final otherStatus = find.text('Other signed-in session');
      expect(
        tester.getTopLeft(otherStatus).dx,
        greaterThan(tester.getTopRight(otherName).dx),
      );
      expect(
        tester.getTopLeft(otherStatus).dy,
        lessThan(tester.getBottomLeft(otherName).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('device cards use dark surfaces and readable labels', (
    tester,
  ) async {
    await tester.pumpWidget(devices(_Devices(), theme: AppTheme.dark));
    await tester.pumpAndSettle();
    final label = tester.widget<Text>(find.text('Current phone'));
    expect(label.style?.color, AppTheme.dark.colorScheme.onSurface);
    expect(tester.takeException(), isNull);
  });
}
