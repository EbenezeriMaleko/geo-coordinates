import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../auth/providers/auth_provider.dart';
import '../workspaces/workspace_provider.dart';

bool billingRequestIsCurrent({
  required String tokenAtStart,
  required int? companyAtStart,
  required String currentToken,
  required int? currentCompany,
  required bool workspaceLoading,
  required bool disposed,
}) =>
    !disposed &&
    tokenAtStart == currentToken &&
    companyAtStart == currentCompany &&
    !workspaceLoading;

final subscriptionOverviewProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async {
  var disposed = false;
  ref.onDispose(() => disposed = true);
  final session = ref.watch(authSessionProvider);
  final workspace = ref.watch(workspaceProvider);
  if (!session.isLoggedIn || !session.isVerified) {
    throw Exception('Sign in with a verified account to view plan access.');
  }
  if (!canUseRecordWorkspace(session.user?.role, workspace.activeCompanyId)) {
    throw Exception(
      'Platform administrators do not have a personal subscription workspace.',
    );
  }
  if (workspace.isLoading) {
    throw Exception('Workspaces are loading. Please refresh shortly.');
  }
  final tokenAtStart = session.token;
  final companyAtStart = workspace.activeCompanyId;
  final response = await ApiClient.getJson(
    '/billing',
    bearerToken: tokenAtStart,
    queryParameters: companyAtStart == null
        ? null
        : {'company_id': companyAtStart},
    tag: 'subscription_overview',
  );
  if (disposed || !ref.mounted) {
    throw Exception('Workspace changed before plan access loaded.');
  }
  final currentSession = ref.read(authSessionProvider);
  final currentWorkspace = ref.read(workspaceProvider);
  if (!billingRequestIsCurrent(
    tokenAtStart: tokenAtStart,
    companyAtStart: companyAtStart,
    currentToken: currentSession.token,
    currentCompany: currentWorkspace.activeCompanyId,
    workspaceLoading: currentWorkspace.isLoading,
    disposed: disposed,
  )) {
    throw Exception('Workspace changed before plan access loaded.');
  }
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception('Unable to load plan access. Please try again.');
  }
  final body = jsonDecode(response.body);
  if (body is! Map || body['data'] is! Map) {
    throw Exception('The server returned an unexpected response.');
  }
  final data = Map<String, dynamic>.from(body['data'] as Map);
  final company = data['company'];
  final responseCompanyId = company is Map
      ? int.tryParse('${company['id']}')
      : null;
  if (responseCompanyId != companyAtStart) {
    throw Exception(
      'The server returned billing for another workspace. Refresh and try again.',
    );
  }
  return data;
});
