import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taref_gps/core/network/api_client.dart';
import 'package:taref_gps/features/auth/models/auth_models.dart';
import 'package:taref_gps/features/auth/providers/auth_provider.dart';
import 'package:taref_gps/features/widget/plan_access_lock.dart';
import 'package:taref_gps/features/workspaces/shared_data_page.dart';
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
  WorkspaceState build() => const WorkspaceState(
    companies: [CompanyWorkspace(id: 7, name: 'Survey Co', role: 'viewer')],
    activeCompanyId: 7,
  );
}

class _Shares extends SharedDataService {
  _Shares({required this.canManage, this.linkPolicy});
  final bool canManage;
  final Map<String, dynamic>? linkPolicy;

  @override
  Future<TeamSharesResult> teamShares(
    String token,
    TeamSharesQuery query,
  ) async => TeamSharesResult(
    items: [
      {
        'id': 4,
        'team_name': 'North field team',
        'record_count': 2,
        'created_at': '2026-11-25T10:00:00Z',
        'revoked_at': null,
        'note': 'Read before field visit',
      },
    ],
    page: 1,
    lastPage: 1,
    canManage: canManage,
  );

  @override
  Future<CompanyLinksResult> companyLinks(String token, int page) async =>
      CompanyLinksResult(
        links: const [],
        policy:
            linkPolicy ??
            const {
              'available': true,
              'workspace_enabled': true,
              'allowed': true,
              'allowance': {'used': 0, 'limit': -1},
            },
        canManage: canManage,
        page: 1,
        lastPage: 1,
        total: 0,
      );
}

Future<void> openLinks(WidgetTester tester, SharedDataService service) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authSessionProvider.overrideWith(_Session.new),
        workspaceProvider.overrideWith(_Workspace.new),
        sharedDataServiceProvider.overrideWithValue(service),
      ],
      child: const MaterialApp(home: SharedDataPage()),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Links'));
  await tester.pumpAndSettle();
}

void main() {
  test('team share service parses company listing and pagination', () async {
    final scopes = <String?>[];
    ApiClient.setActiveCompanyId(7);
    addTearDown(() => ApiClient.setActiveCompanyId(null));
    await http.runWithClient(
      () async {
        final result = await SharedDataService().teamShares('token', (
          company: 7,
          page: 2,
        ));
        expect(result.canManage, isTrue);
        expect(result.page, 2);
        expect(result.lastPage, 3);
        expect(result.items.single['team_name'], 'North field team');
        expect(scopes, ['7']);
      },
      () => MockClient((request) async {
        scopes.add(request.headers['X-Company-Id']);
        expect(request.url.path, '/api/v1/company/team-shares');
        expect(request.url.queryParameters['page'], '2');
        return http.Response(
          jsonEncode({
            'data': [
              {'id': 4, 'team_name': 'North field team', 'record_count': 2},
            ],
            'meta': {'page': 2, 'last_page': 3},
            'can_manage': true,
          }),
          200,
        );
      }),
    );
  });

  test(
    'team share service submits the selected team, records, and note',
    () async {
      ApiClient.setActiveCompanyId(7);
      addTearDown(() => ApiClient.setActiveCompanyId(null));
      await http.runWithClient(
        () async {
          await SharedDataService().create(
            'token',
            team: 12,
            records: [31, 32],
            note: ' Field verification ',
          );
        },
        () => MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/v1/company/team-shares');
          expect(request.headers['X-Company-Id'], '7');
          expect(jsonDecode(request.body), {
            'team_id': 12,
            'record_ids': [31, 32],
            'note': 'Field verification',
          });
          return http.Response(jsonEncode({'success': true}), 201);
        }),
      );
    },
  );

  test(
    'handover export sends recipient and selected company records',
    () async {
      ApiClient.setActiveCompanyId(7);
      addTearDown(() => ApiClient.setActiveCompanyId(null));
      await http.runWithClient(
        () async {
          final bytes = await SharedDataService().exportHandover(
            'token',
            recipient: 'Recipient Survey',
            records: [31, 32],
          );
          expect(utf8.decode(bytes), contains('taref-handover'));
        },
        () => MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/v1/company/handover/export');
          expect(request.headers['X-Company-Id'], '7');
          expect(jsonDecode(request.body), {
            'recipient': 'Recipient Survey',
            'record_ids': [31, 32],
          });
          return http.Response(
            jsonEncode({'format': 'taref-handover'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
    },
  );

  test('handover import uploads the file with its idempotency key', () async {
    ApiClient.setActiveCompanyId(7);
    addTearDown(() => ApiClient.setActiveCompanyId(null));
    await http.runWithClient(
      () async {
        final count = await SharedDataService().importHandover(
          'token',
          handover: CompanyHandoverPreview(
            bytes: Uint8List.fromList(
              utf8.encode('{"format":"taref-handover"}'),
            ),
            name: 'handover.json',
            sender: 'Sender',
            recipient: 'Survey Co',
            recordCount: 2,
            requestKey: '4e6198ba-f933-4a0e-a656-322597fc5934',
          ),
        );
        expect(count, 2);
      },
      () => MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/company/handover/import');
        expect(request.headers['X-Company-Id'], '7');
        expect(
          request.headers['content-type'],
          contains('multipart/form-data'),
        );
        final body = request.body;
        expect(body, contains('4e6198ba-f933-4a0e-a656-322597fc5934'));
        expect(body, contains('handover.json'));
        return http.Response(
          jsonEncode({
            'data': {'count': 2},
          }),
          200,
        );
      }),
    );
  });

  test(
    'company links service parses policy, allowance, and pagination',
    () async {
      ApiClient.setActiveCompanyId(7);
      addTearDown(() => ApiClient.setActiveCompanyId(null));
      await http.runWithClient(
        () async {
          final result = await SharedDataService().companyLinks('token', 2);
          expect(result.canManage, isTrue);
          expect(result.page, 2);
          expect(result.lastPage, 3);
          expect(result.total, 21);
          expect(result.policy['password_allowed'], isTrue);
          expect(result.links.single['record_name'], 'Boundary A');
        },
        () => MockClient((request) async {
          expect(request.url.path, '/api/v1/company/shared-links');
          expect(request.url.queryParameters['page'], '2');
          expect(request.headers['X-Company-Id'], '7');
          return http.Response(
            jsonEncode({
              'data': {
                'can_manage': true,
                'policy': {
                  'available': true,
                  'allowed': true,
                  'password_allowed': true,
                  'allowance': {'used': 1, 'limit': 5},
                },
                'page': 2,
                'last_page': 3,
                'total': 21,
                'links': [
                  {'id': 9, 'record_name': 'Boundary A'},
                ],
              },
            }),
            200,
          );
        }),
      );
    },
  );

  test('company links service creates and revokes links', () async {
    final requests = <http.Request>[];
    ApiClient.setActiveCompanyId(7);
    addTearDown(() => ApiClient.setActiveCompanyId(null));
    await http.runWithClient(
      () async {
        final service = SharedDataService();
        await service.createCompanyLink(
          'token',
          record: 31,
          expiresDays: 30,
          password: 'password1',
          includeClaimantDetails: true,
        );
        await service.revokeCompanyLink('token', 9);
      },
      () => MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST') {
          expect(jsonDecode(request.body), {
            'land_id': 31,
            'expires_days': 30,
            'password': 'password1',
            'include_claimant_details': true,
          });
          return http.Response(
            jsonEncode({
              'data': {'id': 9},
            }),
            201,
          );
        }
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/v1/company/shared-links/9');
        return http.Response(jsonEncode({'success': true}), 200);
      }),
    );
    expect(requests.map((request) => request.method), ['POST', 'DELETE']);
    expect(
      requests.every((request) => request.headers['X-Company-Id'] == '7'),
      isTrue,
    );
  });

  testWidgets('team member sees shared records without manager actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_Session.new),
          workspaceProvider.overrideWith(_Workspace.new),
          sharedDataServiceProvider.overrideWithValue(
            _Shares(canManage: false),
          ),
        ],
        child: const MaterialApp(home: SharedDataPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Between teams'), findsWidgets);
    expect(find.text('North field team'), findsOneWidget);
    expect(find.byTooltip('Revoke share'), findsNothing);
    expect(find.textContaining('2 records'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shared-data tabs fit a narrow screen with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_Session.new),
          workspaceProvider.overrideWith(_Workspace.new),
          sharedDataServiceProvider.overrideWithValue(_Shares(canManage: true)),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.4)),
            child: child!,
          ),
          home: const SharedDataPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Teams'), findsOneWidget);
    expect(find.text('Handover'), findsOneWidget);
    expect(find.text('Links'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manager sees revoke action for active shares', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_Session.new),
          workspaceProvider.overrideWith(_Workspace.new),
          sharedDataServiceProvider.overrideWithValue(_Shares(canManage: true)),
        ],
        child: const MaterialApp(home: SharedDataPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Revoke share'), findsOneWidget);
    expect(find.text('Share records'), findsOneWidget);
    expect(find.text('Handover'), findsOneWidget);
    expect(find.text('Links'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('server-disabled public links do not suggest a plan upgrade', (
    tester,
  ) async {
    await openLinks(
      tester,
      _Shares(
        canManage: true,
        linkPolicy: const {
          'available': false,
          'workspace_enabled': true,
          'allowed': false,
          'allowance': {'used': 0, 'limit': null},
        },
      ),
    );
    expect(find.text('Public links unavailable'), findsOneWidget);
    expect(find.byType(PlanAccessLock), findsNothing);
  });

  testWidgets('link form opens on demand and can be hidden', (tester) async {
    await openLinks(tester, _Shares(canManage: true));
    expect(find.text('Create read-only link'), findsNothing);
    await tester.tap(find.text('Create link'));
    await tester.pumpAndSettle();
    expect(find.text('Create read-only link'), findsOneWidget);
    await tester.tap(find.text('Hide form'));
    await tester.pumpAndSettle();
    expect(find.text('Create read-only link'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'workspace-disabled public links remain an administrative state',
    (tester) async {
      await openLinks(
        tester,
        _Shares(
          canManage: true,
          linkPolicy: const {
            'available': true,
            'workspace_enabled': false,
            'allowed': false,
            'allowance': {'used': 0, 'limit': 5},
          },
        ),
      );
      expect(find.text('Public sharing disabled'), findsOneWidget);
      expect(find.byType(PlanAccessLock), findsNothing);
    },
  );

  testWidgets('public-link allowance denial opens Plans and Access', (
    tester,
  ) async {
    await openLinks(
      tester,
      _Shares(
        canManage: true,
        linkPolicy: const {
          'available': true,
          'workspace_enabled': true,
          'allowed': false,
          'allowance': {'used': 5, 'limit': 5},
        },
      ),
    );
    expect(find.text('Public sharing locked'), findsOneWidget);
    expect(find.byType(PlanAccessLock), findsOneWidget);
  });
}
