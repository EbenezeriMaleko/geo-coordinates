import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:hugeicons/hugeicons.dart';
import 'package:uuid/uuid.dart';

import '../../core/network/api_client.dart';
import '../../core/widgets/app_feedback.dart';
import '../../core/widgets/app_layout.dart';
import '../auth/providers/auth_provider.dart';
import '../widget/plan_access_lock.dart';
import '../widget/app_backarrow.dart';
import 'workspace_page_style.dart';
import 'workspace_provider.dart';

ButtonStyle _sharedTonalButtonStyle(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    backgroundColor: colors.primary.withValues(alpha: 0.10),
    foregroundColor: colors.primary,
  );
}

typedef TeamSharesQuery = ({int company, int page});

class TeamSharesResult {
  const TeamSharesResult({
    required this.items,
    required this.page,
    required this.lastPage,
    required this.canManage,
  });

  final List<Map<String, dynamic>> items;
  final int page;
  final int lastPage;
  final bool canManage;
}

class CompanyHandoverPreview {
  const CompanyHandoverPreview({
    required this.bytes,
    required this.name,
    required this.sender,
    required this.recipient,
    required this.recordCount,
    required this.requestKey,
  });

  final Uint8List bytes;
  final String name;
  final String sender;
  final String recipient;
  final int recordCount;
  final String requestKey;
}

class CompanyLinksResult {
  const CompanyLinksResult({
    required this.links,
    required this.policy,
    required this.canManage,
    required this.page,
    required this.lastPage,
    required this.total,
  });

  final List<Map<String, dynamic>> links;
  final Map<String, dynamic> policy;
  final bool canManage;
  final int page;
  final int lastPage;
  final int total;
}

class SharedDataService {
  String _message(dynamic body, String fallback) =>
      body is Map ? body['message']?.toString() ?? fallback : fallback;

  Future<TeamSharesResult> teamShares(
    String token,
    TeamSharesQuery query,
  ) async {
    final response = await ApiClient.getJson(
      '/company/team-shares',
      bearerToken: token,
      queryParameters: {'page': query.page},
      tag: 'team_shares',
    );
    final body = jsonDecode(response.body);
    if (response.statusCode != 200 || body is! Map || body['data'] is! List) {
      throw Exception(
        body is Map
            ? body['message'] ?? 'Team shares could not be loaded.'
            : 'Team shares could not be loaded.',
      );
    }
    final meta = body['meta'] is Map ? body['meta'] as Map : const {};
    return TeamSharesResult(
      items: (body['data'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(),
      page: (meta['page'] as num?)?.toInt() ?? query.page,
      lastPage: (meta['last_page'] as num?)?.toInt() ?? 1,
      canManage: body['can_manage'] == true,
    );
  }

  Future<List<Map<String, dynamic>>> records(String token, int share) async {
    final response = await ApiClient.getJson(
      '/company/team-shares/$share',
      bearerToken: token,
      tag: 'team_share_detail',
    );
    final body = jsonDecode(response.body);
    final data = body is Map && body['data'] is Map
        ? body['data'] as Map
        : null;
    if (response.statusCode != 200 || data?['records'] is! List) {
      throw Exception(
        body is Map
            ? body['message'] ?? 'Shared records could not be loaded.'
            : 'Shared records could not be loaded.',
      );
    }
    return (data!['records'] as List)
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> revoke(String token, int share) async {
    final response = await ApiClient.deleteJson(
      '/company/team-shares/$share',
      bearerToken: token,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = jsonDecode(response.body);
      throw Exception(
        body is Map
            ? body['message'] ?? 'Team share could not be revoked.'
            : 'Team share could not be revoked.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> searchTeams(
    String token,
    String search,
  ) async {
    final response = await ApiClient.getJson(
      '/organization/teams',
      bearerToken: token,
      queryParameters: {'search': search, 'status': 'active'},
      tag: 'team_share_team_search',
    );
    final body = jsonDecode(response.body);
    final data = body is Map && body['data'] is Map
        ? body['data'] as Map
        : null;
    final items = data?['items'] is Map ? data!['items'] as Map : null;
    if (response.statusCode != 200 || items?['data'] is! List) {
      throw Exception(_message(body, 'Teams could not be searched.'));
    }
    return (items!['data'] as List)
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> searchRecords(
    String token,
    String search,
  ) async {
    final response = await ApiClient.getJson(
      '/lands',
      bearerToken: token,
      queryParameters: {'search': search, 'per_page': 10},
      tag: 'team_share_record_search',
    );
    final body = jsonDecode(response.body);
    final raw = body is Map ? body['data'] : null;
    final list = raw is List
        ? raw
        : raw is Map && raw['data'] is List
        ? raw['data'] as List
        : null;
    if (response.statusCode != 200 || list == null) {
      throw Exception(_message(body, 'Records could not be searched.'));
    }
    return list
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> create(
    String token, {
    required int team,
    required List<int> records,
    String? note,
  }) async {
    final response = await ApiClient.postJson(
      '/company/team-shares',
      bearerToken: token,
      tag: 'team_share_create',
      body: {
        'team_id': team,
        'record_ids': records,
        'note': note?.trim().isNotEmpty == true ? note!.trim() : null,
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = jsonDecode(response.body);
      throw Exception(_message(body, 'Records could not be shared.'));
    }
  }

  Future<Uint8List> exportHandover(
    String token, {
    required String recipient,
    required List<int> records,
  }) async {
    final response = await http
        .post(
          ApiClient.uri('/company/handover/export'),
          headers: ApiClient.jsonHeaders(bearerToken: token),
          body: jsonEncode({
            'recipient': recipient.trim(),
            'record_ids': records,
          }),
        )
        .timeout(ApiClient.timeout);
    if (response.statusCode != 200) {
      dynamic body;
      try {
        body = jsonDecode(response.body);
      } catch (_) {}
      throw Exception(_message(body, 'Handover could not be prepared.'));
    }
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (!contentType.contains('application/json') ||
        response.bodyBytes.length > 5 * 1024 * 1024) {
      throw Exception('The server returned an invalid handover file.');
    }
    return response.bodyBytes;
  }

  Future<int> importHandover(
    String token, {
    required CompanyHandoverPreview handover,
  }) async {
    final request =
        http.MultipartRequest('POST', ApiClient.uri('/company/handover/import'))
          ..headers.addAll(ApiClient.multipartHeaders(bearerToken: token))
          ..fields['request_key'] = handover.requestKey
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              handover.bytes,
              filename: handover.name,
            ),
          );
    final streamed = await request.send().timeout(ApiClient.timeout);
    final response = await http.Response.fromStream(streamed);
    dynamic body;
    try {
      body = jsonDecode(response.body);
    } catch (_) {}
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(body, 'Handover could not be imported.'));
    }
    final data = body is Map && body['data'] is Map
        ? body['data'] as Map
        : null;
    return (data?['count'] as num?)?.toInt() ?? handover.recordCount;
  }

  Future<CompanyLinksResult> companyLinks(String token, int page) async {
    final response = await ApiClient.getJson(
      '/company/shared-links',
      bearerToken: token,
      queryParameters: {'page': page},
      tag: 'company_shared_links',
    );
    final body = jsonDecode(response.body);
    final data = body is Map && body['data'] is Map
        ? body['data'] as Map
        : null;
    if (response.statusCode != 200 || data?['links'] is! List) {
      throw Exception(_message(body, 'Shared links could not be loaded.'));
    }
    return CompanyLinksResult(
      links: (data!['links'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(),
      policy: data['policy'] is Map
          ? Map<String, dynamic>.from(data['policy'] as Map)
          : const {},
      canManage: data['can_manage'] == true,
      page: (data['page'] as num?)?.toInt() ?? page,
      lastPage: (data['last_page'] as num?)?.toInt() ?? 1,
      total: (data['total'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> createCompanyLink(
    String token, {
    required int record,
    required int expiresDays,
    String? password,
    required bool includeClaimantDetails,
  }) async {
    final response = await ApiClient.postJson(
      '/company/shared-links',
      bearerToken: token,
      tag: 'company_shared_link_create',
      body: {
        'land_id': record,
        'expires_days': expiresDays,
        'password': password?.isNotEmpty == true ? password : null,
        'include_claimant_details': includeClaimantDetails,
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = jsonDecode(response.body);
      throw Exception(_message(body, 'The link could not be created.'));
    }
  }

  Future<void> revokeCompanyLink(String token, int link) async {
    final response = await ApiClient.deleteJson(
      '/company/shared-links/$link',
      bearerToken: token,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = jsonDecode(response.body);
      throw Exception(_message(body, 'The link could not be revoked.'));
    }
  }
}

final sharedDataServiceProvider = Provider<SharedDataService>(
  (ref) => SharedDataService(),
);

final teamSharesProvider = FutureProvider.autoDispose
    .family<TeamSharesResult, TeamSharesQuery>((ref, query) async {
      final workspace = ref.watch(workspaceProvider);
      final session = ref.watch(authSessionProvider);
      if (!session.isVerified ||
          workspace.isLoading ||
          workspace.activeCompanyId != query.company) {
        throw Exception('Workspace changed. Reopen Shared Data.');
      }
      return ref
          .read(sharedDataServiceProvider)
          .teamShares(session.token, query);
    });

class SharedDataPage extends ConsumerStatefulWidget {
  const SharedDataPage({super.key});

  @override
  ConsumerState<SharedDataPage> createState() => _SharedDataPageState();
}

class _SharedDataPageState extends ConsumerState<SharedDataPage> {
  late final int? company = ref.read(workspaceProvider).activeCompanyId;
  int page = 1;
  int section = 0;
  bool busy = false;

  String _typeLabel(String? type) => switch (type) {
    'polygon' => 'Area',
    'polyline' => 'Route',
    _ => 'Point',
  };

  String _date(BuildContext context, dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    return parsed == null
        ? 'Unknown date'
        : MaterialLocalizations.of(context).formatMediumDate(parsed);
  }

  Widget _sectionTab({
    required int value,
    required String label,
    required String semanticLabel,
    required dynamic icon,
    required ColorScheme colors,
  }) {
    final selected = section == value;
    final foreground = selected ? colors.onPrimary : colors.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: semanticLabel,
        child: ExcludeSemantics(
          child: Material(
            color: selected ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: busy ? null : () => setState(() => section = value),
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    HugeIcon(icon: icon, size: 17, color: foreground),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTabs(ColorScheme colors) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        _sectionTab(
          value: 0,
          label: 'Teams',
          semanticLabel: 'Between teams',
          icon: HugeIcons.strokeRoundedUserGroup,
          colors: colors,
        ),
        _sectionTab(
          value: 1,
          label: 'Handover',
          semanticLabel: 'Handover',
          icon: HugeIcons.strokeRoundedFile02,
          colors: colors,
        ),
        _sectionTab(
          value: 2,
          label: 'Links',
          semanticLabel: 'Links',
          icon: HugeIcons.strokeRoundedLink01,
          colors: colors,
        ),
      ],
    ),
  );

  bool get _available =>
      company != null &&
      ref.read(workspaceProvider).activeCompanyId == company &&
      !ref.read(workspaceProvider).isLoading;

  Future<void> _openRecords(Map<String, dynamic> share) async {
    if (busy || !_available) return;
    final id = (share['id'] as num?)?.toInt();
    if (id == null) return;
    setState(() => busy = true);
    try {
      final session = ref.read(authSessionProvider);
      final records = await ref
          .read(sharedDataServiceProvider)
          .records(session.token, id);
      if (!mounted || !_available) return;
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (context) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: .62,
          maxChildSize: .9,
          builder: (context, controller) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            share['team_name']?.toString() ?? 'Team share',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            '${records.length} read-only ${records.length == 1 ? 'record' : 'records'}',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: records.isEmpty
                    ? const AppEmptyState(
                        icon: HugeIcons.strokeRoundedLibrary,
                        title: 'No shared records',
                        message: 'This share does not contain any records.',
                      )
                    : ListView.separated(
                        controller: controller,
                        padding: const EdgeInsets.all(16),
                        itemCount: records.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final record = records[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            leading: HugeIcon(
                              icon: HugeIcons.strokeRoundedMapsLocation01,
                              color: Theme.of(context).colorScheme.primary,
                              size: 21,
                            ),
                            title: Text(
                              record['name']?.toString() ?? 'Unnamed record',
                            ),
                            subtitle: Text(
                              '${_typeLabel(record['type']?.toString())} · ${record['place']?.toString().trim().isNotEmpty == true ? record['place'] : 'Place not provided'}',
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        AppFeedback.error(
          context,
          error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _revoke(
    Map<String, dynamic> share,
    TeamSharesQuery query,
  ) async {
    if (busy || !_available) return;
    final id = (share['id'] as num?)?.toInt();
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Revoke team share?'),
        content: Text(
          '${share['team_name'] ?? 'This team'} will lose access to these shared records.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Revoke'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_available) return;
    setState(() => busy = true);
    try {
      await ref
          .read(sharedDataServiceProvider)
          .revoke(ref.read(authSessionProvider).token, id);
      if (!mounted || !_available) return;
      ref.invalidate(teamSharesProvider(query));
      AppFeedback.success(context, 'Team share revoked');
    } catch (error) {
      if (mounted) {
        AppFeedback.error(
          context,
          error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _create(TeamSharesQuery query) async {
    if (busy || !_available) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => _CreateTeamShareSheet(
        service: ref.read(sharedDataServiceProvider),
        token: ref.read(authSessionProvider).token,
      ),
    );
    if (created != true || !mounted || !_available) return;
    ref.invalidate(teamSharesProvider(query));
    AppFeedback.success(context, 'Records shared with team');
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final available =
        company != null &&
        workspace.activeCompanyId == company &&
        !workspace.isLoading;
    final query = (company: company ?? 0, page: page);
    final shares = available ? ref.watch(teamSharesProvider(query)) : null;

    return WorkspaceScaffold(
      company: true,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        iconTheme: IconThemeData(
          color: Theme.of(context).colorScheme.onSurface,
        ),
        leading: const AppBackButton(),
        title: const Text('Shared Data'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Refresh team shares',
            onPressed: available && !busy
                ? () => ref.invalidate(teamSharesProvider(query))
                : null,
            icon: HugeIcon(icon: HugeIcons.strokeRoundedRefresh, size: 20),
          ),
        ],
      ),
      body: !available
          ? const AppEmptyState(
              icon: HugeIcons.strokeRoundedLink01,
              title: 'Company workspace changed',
              message: 'Reopen Shared Data from the active company workspace.',
            )
          : shares!.when(
              loading: () =>
                  const AppLoadingState(label: 'Loading team shares'),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AppFeedbackBanner(
                    type: AppFeedbackType.error,
                    title: 'Unable to load team shares',
                    message: error.toString().replaceFirst('Exception: ', ''),
                    actionLabel: 'Retry',
                    onAction: () => ref.invalidate(teamSharesProvider(query)),
                  ),
                ),
              ),
              data: (result) {
                final shareButton = result.canManage && !busy
                    ? FilledButton.icon(
                        onPressed: () => _create(query),
                        icon: HugeIcon(
                          icon: HugeIcons.strokeRoundedShare08,
                          color: Theme.of(context).colorScheme.onPrimary,
                          size: 17,
                        ),
                        label: Text('Share records'),
                      )
                    : null;
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(teamSharesProvider(query));
                    await ref.read(teamSharesProvider(query).future);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      _sectionTabs(Theme.of(context).colorScheme),
                      const SizedBox(height: 16),
                      if (section == 1)
                        _CompanyHandoverPanel(
                          service: ref.read(sharedDataServiceProvider),
                          token: ref.read(authSessionProvider).token,
                          companyName: workspace.activeCompany?.name ?? '',
                          canExport: result.canManage,
                        )
                      else if (section == 2)
                        _CompanyPublicLinksPanel(
                          service: ref.read(sharedDataServiceProvider),
                          token: ref.read(authSessionProvider).token,
                        )
                      else ...[
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Between teams',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Give teams read-only access to company records.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final title = const Text(
                              'Team shares',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            );
                            final progress = busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : null;
                            final compactShareButton = shareButton == null
                                ? null
                                : Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: shareButton,
                                    ),
                                  );
                            final fullShareButton = shareButton == null
                                ? null
                                : Padding(
                                    padding: const EdgeInsets.only(left: 10),
                                    child: shareButton,
                                  );
                            if (constraints.maxWidth < 340) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: title),
                                      ?progress,
                                    ],
                                  ),
                                  ?compactShareButton,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: title),
                                ?progress,
                                ?fullShareButton,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        if (result.items.isEmpty)
                          AppEmptyState(
                            icon: HugeIcons.strokeRoundedLink01,
                            title: 'No team shares yet',
                            message: result.canManage
                                ? 'No records have been shared between teams yet.'
                                : 'No records have been shared with your teams yet.',
                          )
                        else
                          ...result.items.map((share) {
                            final revoked = share['revoked_at'] != null;
                            final count =
                                (share['record_count'] as num?)?.toInt() ?? 0;
                            final note = share['note']?.toString().trim() ?? '';
                            final colors = Theme.of(context).colorScheme;
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              elevation: 0,
                              clipBehavior: Clip.antiAlias,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                              color: colors.surfaceContainerLow,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ListTile(
                                    horizontalTitleGap: 12,
                                    contentPadding: const EdgeInsets.fromLTRB(
                                      14,
                                      6,
                                      8,
                                      6,
                                    ),
                                    leading: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: colors.primary.withValues(
                                          alpha: .10,
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      alignment: Alignment.center,
                                      child: HugeIcon(
                                        icon: HugeIcons.strokeRoundedUserGroup,
                                        color: colors.primary,
                                        size: 19,
                                      ),
                                    ),
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            share['team_name']?.toString() ??
                                                'Team',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: revoked
                                                ? colors.surfaceContainerHigh
                                                : colors.primary.withValues(
                                                    alpha: .10,
                                                  ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            revoked ? 'Revoked' : 'Active',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: revoked
                                                  ? colors.onSurfaceVariant
                                                  : colors.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '$count ${count == 1 ? 'record' : 'records'} · ${_date(context, share['created_at'])}',
                                        ),
                                        if (note.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            note,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ],
                                    ),
                                    onTap: busy
                                        ? null
                                        : () => _openRecords(share),
                                    trailing: result.canManage && !revoked
                                        ? IconButton(
                                            tooltip: 'Revoke share',
                                            onPressed: busy
                                                ? null
                                                : () => _revoke(share, query),
                                            icon: HugeIcon(
                                              icon: HugeIcons
                                                  .strokeRoundedDelete02,
                                              color: colors.error,
                                              size: 18,
                                            ),
                                          )
                                        : const Icon(Icons.chevron_right),
                                  ),
                                ],
                              ),
                            );
                          }),
                        if (result.lastPage > 1) ...[
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                tooltip: 'Previous page',
                                onPressed: page > 1
                                    ? () => setState(() => page--)
                                    : null,
                                icon: const Icon(Icons.chevron_left),
                              ),
                              Flexible(
                                child: Text(
                                  'Page ${result.page} of ${result.lastPage}',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Next page',
                                onPressed: page < result.lastPage
                                    ? () => setState(() => page++)
                                    : null,
                                icon: const Icon(Icons.chevron_right),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _CompanyPublicLinksPanel extends StatefulWidget {
  const _CompanyPublicLinksPanel({required this.service, required this.token});

  final SharedDataService service;
  final String token;

  @override
  State<_CompanyPublicLinksPanel> createState() =>
      _CompanyPublicLinksPanelState();
}

class _CompanyPublicLinksPanelState extends State<_CompanyPublicLinksPanel> {
  final search = TextEditingController();
  final password = TextEditingController();
  Timer? debounce;
  CompanyLinksResult? result;
  List<Map<String, dynamic>> records = const [];
  Map<String, dynamic>? selectedRecord;
  int page = 1;
  int expiresDays = 30;
  int searchGeneration = 0;
  bool includeClaimant = false;
  bool loading = true;
  bool searching = false;
  bool busy = false;
  bool showCreateForm = false;
  String? error;
  String? notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _load({int? targetPage}) async {
    if (busy) return;
    final nextPage = targetPage ?? page;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final loaded = await widget.service.companyLinks(widget.token, nextPage);
      if (mounted) {
        setState(() {
          result = loaded;
          page = loaded.page;
          loading = false;
        });
      }
    } catch (exception) {
      if (mounted) {
        setState(() {
          loading = false;
          error = exception.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _search(String value) {
    debounce?.cancel();
    final request = ++searchGeneration;
    final term = value.trim();
    selectedRecord = null;
    if (term.length < 2) {
      setState(() {
        searching = false;
        records = const [];
      });
      return;
    }
    setState(() => searching = true);
    debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final found = await widget.service.searchRecords(widget.token, term);
        if (mounted && request == searchGeneration) {
          setState(() {
            records = found;
            searching = false;
          });
        }
      } catch (exception) {
        if (mounted && request == searchGeneration) {
          setState(() {
            searching = false;
            error = exception.toString().replaceFirst('Exception: ', '');
          });
        }
      }
    });
  }

  Future<void> _create() async {
    final record = (selectedRecord?['id'] as num?)?.toInt();
    if (busy || record == null) return;
    if (password.text.isNotEmpty && password.text.length < 8) {
      setState(
        () => error = 'The password must contain at least 8 characters.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      await widget.service.createCompanyLink(
        widget.token,
        record: record,
        expiresDays: expiresDays,
        password: password.text,
        includeClaimantDetails: includeClaimant,
      );
      if (!mounted) return;
      search.clear();
      password.clear();
      selectedRecord = null;
      records = const [];
      includeClaimant = false;
      notice = 'Read-only link created.';
      busy = false;
      showCreateForm = false;
      await _load(targetPage: 1);
    } catch (exception) {
      if (mounted) {
        setState(() {
          busy = false;
          error = exception.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _revoke(Map<String, dynamic> link) async {
    final id = (link['id'] as num?)?.toInt();
    if (busy || id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Revoke public link?'),
        content: Text(
          'The link for ${link['record_name'] ?? 'this record'} will stop working.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Revoke'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      await widget.service.revokeCompanyLink(widget.token, id);
      if (!mounted) return;
      busy = false;
      notice = 'Link revoked.';
      await _load(targetPage: 1);
    } catch (exception) {
      if (mounted) {
        setState(() {
          busy = false;
          error = exception.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  bool _safeUrl(String value) {
    final uri = Uri.tryParse(value);
    final origin = Uri.parse(ApiClient.originUrl());
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == origin.host &&
        uri.path.startsWith('/s/');
  }

  String _date(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    return parsed == null
        ? 'Unknown date'
        : MaterialLocalizations.of(context).formatMediumDate(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final listing = result;
    final policy = listing?.policy ?? const <String, dynamic>{};
    final allowance = policy['allowance'] is Map
        ? policy['allowance'] as Map
        : const {};
    final limit = allowance['limit'];
    final used = (allowance['used'] as num?)?.toInt() ?? 0;
    final canCreate =
        listing?.canManage == true &&
        policy['available'] == true &&
        policy['allowed'] == true &&
        policy['workspace_enabled'] != false;

    if (loading && listing == null) {
      return const AppLoadingState(label: 'Loading company links');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Public links',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
                  ),
                  Text(
                    'Manage external, read-only record links.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Refresh links',
              onPressed: busy || loading ? null : _load,
              icon: HugeIcon(icon: HugeIcons.strokeRoundedRefresh, size: 19),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (error != null) ...[
          AppFeedbackBanner(
            type: AppFeedbackType.error,
            title: 'Shared links unavailable',
            message: error!,
          ),
          const SizedBox(height: 12),
        ],
        if (notice != null) ...[
          AppFeedbackBanner(
            type: AppFeedbackType.success,
            title: 'Public links updated',
            message: notice!,
          ),
          const SizedBox(height: 12),
        ],
        if (listing?.canManage == true && policy['available'] != true)
          const AppFeedbackBanner(
            type: AppFeedbackType.info,
            title: 'Public links unavailable',
            message: 'This service is not enabled on the server.',
          )
        else if (listing?.canManage == true &&
            policy['workspace_enabled'] == false)
          const AppFeedbackBanner(
            type: AppFeedbackType.info,
            title: 'Public sharing disabled',
            message: 'Public links are disabled for this workspace.',
          )
        else if (listing?.canManage == true && policy['allowed'] != true)
          const PlanAccessLock(
            locked: true,
            child: AppFeedbackBanner(
              type: AppFeedbackType.info,
              title: 'Public sharing locked',
              message:
                  'The workspace plan or active-link allowance prevents new links.',
            ),
          ),
        if (canCreate) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              style: _sharedTonalButtonStyle(context),
              onPressed: busy
                  ? null
                  : () => setState(() => showCreateForm = !showCreateForm),
              icon: HugeIcon(
                icon: showCreateForm
                    ? HugeIcons.strokeRoundedArrowUp01
                    : HugeIcons.strokeRoundedAddCircle,
                size: 17,
              ),
              label: Text(showCreateForm ? 'Hide form' : 'Create link'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (canCreate && showCreateForm) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Create read-only link',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: search,
                    enabled: !busy,
                    maxLength: 100,
                    onChanged: _search,
                    decoration: InputDecoration(
                      labelText: 'Record',
                      hintText: 'Search at least 2 letters',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: searching
                          ? Padding(
                              padding: EdgeInsets.all(14),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (selectedRecord != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        selectedRecord!['name']?.toString() ?? 'Unnamed record',
                      ),
                      subtitle: Text(
                        selectedRecord!['place']?.toString() ??
                            'Place not provided',
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove record',
                        onPressed: busy
                            ? null
                            : () => setState(() => selectedRecord = null),
                        icon: const Icon(Icons.close),
                      ),
                    )
                  else if (records.isNotEmpty)
                    ...records
                        .take(5)
                        .map(
                          (record) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              record['name']?.toString() ?? 'Unnamed record',
                            ),
                            subtitle: Text(
                              record['place']?.toString() ??
                                  'Place not provided',
                            ),
                            onTap: () => setState(() {
                              selectedRecord = record;
                              records = const [];
                              search.text = record['name']?.toString() ?? '';
                            }),
                          ),
                        ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: expiresDays,
                    decoration: const InputDecoration(
                      labelText: 'Expires in',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1 day')),
                      DropdownMenuItem(value: 7, child: Text('7 days')),
                      DropdownMenuItem(value: 30, child: Text('30 days')),
                      DropdownMenuItem(value: 90, child: Text('90 days')),
                      DropdownMenuItem(value: 365, child: Text('1 year')),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() => expiresDays = value ?? 30),
                  ),
                  if (policy['password_allowed'] == true) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: password,
                      enabled: !busy,
                      obscureText: true,
                      maxLength: 128,
                      decoration: const InputDecoration(
                        labelText: 'Password (optional)',
                        helperText: 'At least 8 characters',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: includeClaimant,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => includeClaimant = value),
                    title: Text('Include claimant details'),
                    subtitle: Text(
                      'Contact and parcel details may be visible. ID is never shared.',
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: busy || selectedRecord == null
                          ? null
                          : _create,
                      icon: HugeIcon(
                        icon: HugeIcons.strokeRoundedLink01,
                        color: Theme.of(context).colorScheme.onPrimary,
                        size: 17,
                      ),
                      label: Text('Create link'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Company links',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text('${listing?.total ?? 0}'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '$used / ${limit == -1 ? 'Unlimited' : limit ?? 'Unconfigured'} in use',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (loading)
                const AppLoadingState(label: 'Refreshing links')
              else if (listing == null || listing.links.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'No links in this company workspace.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ...listing.links.asMap().entries.map((entry) {
                  final link = entry.value;
                  final url = link['url']?.toString() ?? '';
                  final expired =
                      DateTime.tryParse(
                        link['expires_at']?.toString() ?? '',
                      )?.isBefore(DateTime.now()) ??
                      false;
                  final colors = Theme.of(context).colorScheme;
                  final status = expired
                      ? 'Expired'
                      : policy['workspace_enabled'] == false
                      ? 'Workspace links off'
                      : 'Active';
                  final details = [
                    if (link['password_protected'] == true) 'Password',
                    if (link['include_claimant_details'] == true)
                      'Claimant details',
                  ];
                  return Column(
                    children: [
                      if (entry.key > 0) const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: .10),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: HugeIcon(
                                icon: HugeIcons.strokeRoundedLink01,
                                color: colors.primary,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    link['record_name']?.toString() ??
                                        'Unnamed record',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Created ${_date(link['created_at'])} · Expires ${_date(link['expires_at'])}',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    [status, ...details].join(' · '),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: expired
                                          ? colors.onSurfaceVariant
                                          : colors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (listing.canManage)
                              PopupMenuButton<String>(
                                tooltip: 'Link actions',
                                enabled: !busy,
                                onSelected: (action) async {
                                  if (action == 'copy') {
                                    await Clipboard.setData(
                                      ClipboardData(text: url),
                                    );
                                    if (context.mounted) {
                                      AppFeedback.success(
                                        context,
                                        'Link copied',
                                      );
                                    }
                                  } else if (action == 'revoke') {
                                    await _revoke(link);
                                  }
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: 'copy',
                                    enabled: _safeUrl(url),
                                    child: const Text('Copy link'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'revoke',
                                    child: Text('Revoke link'),
                                  ),
                                ],
                                icon: const HugeIcon(
                                  icon: HugeIcons.strokeRoundedMoreVertical,
                                  size: 19,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                }),
              if ((listing?.lastPage ?? 1) > 1)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Previous links page',
                      onPressed: busy || loading || page <= 1
                          ? null
                          : () => _load(targetPage: page - 1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('Page $page of ${listing!.lastPage}'),
                    IconButton(
                      tooltip: 'Next links page',
                      onPressed: busy || loading || page >= listing.lastPage
                          ? null
                          : () => _load(targetPage: page + 1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CompanyHandoverPanel extends StatefulWidget {
  const _CompanyHandoverPanel({
    required this.service,
    required this.token,
    required this.companyName,
    required this.canExport,
  });

  final SharedDataService service;
  final String token;
  final String companyName;
  final bool canExport;

  @override
  State<_CompanyHandoverPanel> createState() => _CompanyHandoverPanelState();
}

class _CompanyHandoverPanelState extends State<_CompanyHandoverPanel> {
  final recipient = TextEditingController();
  final recordSearch = TextEditingController();
  final selected = <int, Map<String, dynamic>>{};
  Timer? debounce;
  List<Map<String, dynamic>> options = const [];
  CompanyHandoverPreview? preview;
  bool searching = false;
  bool busy = false;
  String? error;
  String? notice;
  int generation = 0;

  @override
  void dispose() {
    debounce?.cancel();
    recipient.dispose();
    recordSearch.dispose();
    super.dispose();
  }

  void _search(String value) {
    debounce?.cancel();
    final request = ++generation;
    final search = value.trim();
    if (search.length < 2) {
      setState(() {
        searching = false;
        options = const [];
      });
      return;
    }
    setState(() => searching = true);
    debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final result = await widget.service.searchRecords(widget.token, search);
        if (mounted && request == generation) {
          setState(() {
            options = result;
            searching = false;
          });
        }
      } catch (exception) {
        if (mounted && request == generation) {
          setState(() {
            searching = false;
            error = exception.toString().replaceFirst('Exception: ', '');
          });
        }
      }
    });
  }

  Future<void> _export() async {
    if (busy || recipient.text.trim().isEmpty || selected.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      final bytes = await widget.service.exportHandover(
        widget.token,
        recipient: recipient.text,
        records: selected.keys.toList(),
      );
      final path = await FilePicker.saveFile(
        dialogTitle: 'Save company handover',
        fileName: 'taref-company-handover.json',
        mimeType: 'application/json',
        bytes: bytes,
      );
      if (mounted && path != null) {
        setState(() {
          notice = 'Handover saved. Downloaded copies cannot be revoked.';
        });
      }
    } catch (exception) {
      if (mounted) {
        setState(() {
          error = exception.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _chooseFile() async {
    if (busy) return;
    setState(() {
      error = null;
      notice = null;
      preview = null;
    });
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (result.isEmpty) return;
      final file = result.single;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        throw Exception('Choose a JSON handover file smaller than 5 MB.');
      }
      final document = jsonDecode(utf8.decode(bytes));
      if (document is! Map ||
          document['format'] != 'taref-handover' ||
          document['version'] != 1 ||
          document['sender'] is! String ||
          document['recipient'] is! String ||
          document['records'] is! List ||
          (document['records'] as List).isEmpty ||
          (document['records'] as List).length > 20) {
        throw Exception('This is not a valid TaREF company handover.');
      }
      if (mounted) {
        setState(() {
          preview = CompanyHandoverPreview(
            bytes: bytes,
            name: file.name,
            sender: document['sender'] as String,
            recipient: document['recipient'] as String,
            recordCount: (document['records'] as List).length,
            requestKey: const Uuid().v4(),
          );
        });
      }
    } catch (exception) {
      if (mounted) {
        setState(() {
          error = exception.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _import() async {
    final handover = preview;
    if (busy || handover == null) return;
    if (handover.recipient.trim().toLowerCase() !=
        widget.companyName.trim().toLowerCase()) {
      setState(() {
        error = 'The handover must be addressed to ${widget.companyName}.';
      });
      return;
    }
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      final count = await widget.service.importHandover(
        widget.token,
        handover: handover,
      );
      if (mounted) {
        setState(() {
          preview = null;
          notice = '$count records added to the company Library as drafts.';
        });
      }
    } catch (exception) {
      if (mounted) {
        setState(() {
          error = exception.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _section({
    required dynamic icon,
    required String title,
    required String description,
    required List<Widget> children,
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            HugeIcon(
              icon: icon,
              color: Theme.of(context).colorScheme.primary,
              size: 21,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          description,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (error != null) ...[
          AppFeedbackBanner(
            type: AppFeedbackType.error,
            title: 'Handover unavailable',
            message: error!,
          ),
          const SizedBox(height: 12),
        ],
        if (notice != null) ...[
          AppFeedbackBanner(
            type: AppFeedbackType.success,
            title: 'Handover complete',
            message: notice!,
          ),
          const SizedBox(height: 12),
        ],
        if (widget.canExport)
          _section(
            icon: HugeIcons.strokeRoundedDownload04,
            title: 'Send a company handover',
            description:
                'Export geometry, labels, place, and description. Attachments and private contacts are excluded.',
            children: [
              TextField(
                controller: recipient,
                enabled: !busy,
                maxLength: 150,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Recipient company',
                  hintText: 'Exact company name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: recordSearch,
                enabled: !busy && selected.length < 20,
                onChanged: _search,
                decoration: InputDecoration(
                  labelText: 'Find records',
                  hintText: 'Search at least 2 letters',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searching
                      ? Padding(
                          padding: EdgeInsets.all(14),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (options.isNotEmpty)
                ...options.take(5).map((record) {
                  final id = (record['id'] as num?)?.toInt();
                  final included = id != null && selected.containsKey(id);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(record['name']?.toString() ?? 'Unnamed record'),
                    trailing: Icon(
                      included ? Icons.check_circle : Icons.add_circle_outline,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    onTap: id == null || selected.length >= 20 && !included
                        ? null
                        : () => setState(() {
                            if (included) {
                              selected.remove(id);
                            } else {
                              selected[id] = record;
                            }
                          }),
                  );
                }),
              if (selected.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: selected.entries
                      .map(
                        (entry) => InputChip(
                          label: Text(
                            entry.value['name']?.toString() ?? 'Record',
                          ),
                          onDeleted: busy
                              ? null
                              : () =>
                                    setState(() => selected.remove(entry.key)),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 14),
              OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                spacing: 8,
                overflowSpacing: 8,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  Text('${selected.length} of 20 selected'),
                  FilledButton.icon(
                    onPressed:
                        !busy &&
                            recipient.text.trim().isNotEmpty &&
                            selected.isNotEmpty
                        ? _export
                        : null,
                    icon: HugeIcon(
                      icon: HugeIcons.strokeRoundedDownload04,
                      color: Theme.of(context).colorScheme.onPrimary,
                      size: 17,
                    ),
                    label: Text('Save handover'),
                  ),
                ],
              ),
            ],
          ),
        if (widget.canExport) const SizedBox(height: 12),
        _section(
          icon: HugeIcons.strokeRoundedUpload04,
          title: 'Receive company records',
          description:
              'Review the sender and recipient first. Imported records begin as drafts and are not proof of ownership.',
          children: [
            FilledButton.tonalIcon(
              style: _sharedTonalButtonStyle(context),
              onPressed: busy ? null : _chooseFile,
              icon: HugeIcon(icon: HugeIcons.strokeRoundedFile02, size: 18),
              label: Text(
                preview == null ? 'Choose handover file' : 'Replace file',
              ),
            ),
            if (preview != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    _PreviewRow(label: 'From', value: preview!.sender),
                    _PreviewRow(
                      label: 'Addressed to',
                      value: preview!.recipient,
                    ),
                    _PreviewRow(
                      label: 'Records',
                      value: '${preview!.recordCount}',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: busy ? null : _import,
                  icon: HugeIcon(
                    icon: HugeIcons.strokeRoundedUpload04,
                    color: Theme.of(context).colorScheme.onPrimary,
                    size: 17,
                  ),
                  label: busy ? Text('Importing...') : Text('Import drafts'),
                ),
              ),
            ] else
              Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Maximum 5 MB and 20 records.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(value, style: TextStyle(fontWeight: FontWeight.w500)),
        ),
      ],
    ),
  );
}

class _CreateTeamShareSheet extends StatefulWidget {
  const _CreateTeamShareSheet({required this.service, required this.token});

  final SharedDataService service;
  final String token;

  @override
  State<_CreateTeamShareSheet> createState() => _CreateTeamShareSheetState();
}

class _CreateTeamShareSheetState extends State<_CreateTeamShareSheet> {
  final teamSearch = TextEditingController();
  final recordSearch = TextEditingController();
  final note = TextEditingController();
  final selectedRecords = <int, Map<String, dynamic>>{};
  Timer? teamDebounce;
  Timer? recordDebounce;
  List<Map<String, dynamic>> teams = const [];
  List<Map<String, dynamic>> records = const [];
  Map<String, dynamic>? selectedTeam;
  bool searchingTeams = false;
  bool searchingRecords = false;
  bool submitting = false;
  String? error;
  int teamRequest = 0;
  int recordRequest = 0;

  @override
  void dispose() {
    teamDebounce?.cancel();
    recordDebounce?.cancel();
    teamSearch.dispose();
    recordSearch.dispose();
    note.dispose();
    super.dispose();
  }

  void _searchTeams(String value) {
    teamDebounce?.cancel();
    final request = ++teamRequest;
    final search = value.trim();
    if (search.length < 2) {
      setState(() {
        teams = const [];
        searchingTeams = false;
      });
      return;
    }
    setState(() => searchingTeams = true);
    teamDebounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final result = await widget.service.searchTeams(widget.token, search);
        if (mounted && request == teamRequest) {
          setState(() {
            teams = result;
            searchingTeams = false;
          });
        }
      } catch (exception) {
        if (mounted && request == teamRequest) {
          setState(() {
            searchingTeams = false;
            error = exception.toString().replaceFirst('Exception: ', '');
          });
        }
      }
    });
  }

  void _searchRecords(String value) {
    recordDebounce?.cancel();
    final request = ++recordRequest;
    final search = value.trim();
    if (search.length < 2) {
      setState(() {
        records = const [];
        searchingRecords = false;
      });
      return;
    }
    setState(() => searchingRecords = true);
    recordDebounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final result = await widget.service.searchRecords(widget.token, search);
        if (mounted && request == recordRequest) {
          setState(() {
            records = result;
            searchingRecords = false;
          });
        }
      } catch (exception) {
        if (mounted && request == recordRequest) {
          setState(() {
            searchingRecords = false;
            error = exception.toString().replaceFirst('Exception: ', '');
          });
        }
      }
    });
  }

  Future<void> _submit() async {
    final team = (selectedTeam?['id'] as num?)?.toInt();
    if (team == null || selectedRecords.isEmpty || submitting) return;
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      await widget.service.create(
        widget.token,
        team: team,
        records: selectedRecords.keys.toList(),
        note: note.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (exception) {
      if (mounted) {
        setState(() {
          submitting = false;
          error = exception.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, bottom + 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Share with a team',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Select an active team and up to 50 records.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: submitting ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: teamSearch,
                      enabled: !submitting,
                      onChanged: _searchTeams,
                      decoration: InputDecoration(
                        labelText: 'Recipient team',
                        hintText: 'Search at least 2 letters',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: searchingTeams
                            ? Padding(
                                padding: EdgeInsets.all(14),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (selectedTeam != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: HugeIcon(
                          icon: HugeIcons.strokeRoundedUserGroup,
                          color: Theme.of(context).colorScheme.primary,
                          size: 20,
                        ),
                        title: Text(
                          selectedTeam!['name']?.toString() ?? 'Team',
                        ),
                        trailing: IconButton(
                          tooltip: 'Remove team',
                          onPressed: submitting
                              ? null
                              : () => setState(() => selectedTeam = null),
                          icon: const Icon(Icons.close, size: 19),
                        ),
                      )
                    else if (teams.isNotEmpty)
                      ...teams
                          .take(5)
                          .map(
                            (team) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                team['name']?.toString() ?? 'Unnamed team',
                              ),
                              onTap: () => setState(() {
                                selectedTeam = team;
                                teams = const [];
                                teamSearch.text =
                                    team['name']?.toString() ?? '';
                              }),
                            ),
                          ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: recordSearch,
                      enabled: !submitting && selectedRecords.length < 50,
                      onChanged: _searchRecords,
                      decoration: InputDecoration(
                        labelText: 'Find records',
                        hintText: 'Search at least 2 letters',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: searchingRecords
                            ? Padding(
                                padding: EdgeInsets.all(14),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (records.isNotEmpty)
                      ...records.take(6).map((record) {
                        final id = (record['id'] as num?)?.toInt();
                        final selected =
                            id != null && selectedRecords.containsKey(id);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            record['name']?.toString() ?? 'Unnamed record',
                          ),
                          subtitle: Text(
                            record['place']?.toString() ?? 'Place not provided',
                          ),
                          trailing: Icon(
                            selected
                                ? Icons.check_circle
                                : Icons.add_circle_outline,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          onTap:
                              id == null ||
                                  selectedRecords.length >= 50 && !selected
                              ? null
                              : () => setState(() {
                                  if (selected) {
                                    selectedRecords.remove(id);
                                  } else {
                                    selectedRecords[id] = record;
                                  }
                                }),
                        );
                      }),
                    if (selectedRecords.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: selectedRecords.entries
                            .map(
                              (entry) => InputChip(
                                label: Text(
                                  entry.value['name']?.toString() ?? 'Record',
                                ),
                                onDeleted: submitting
                                    ? null
                                    : () => setState(
                                        () => selectedRecords.remove(entry.key),
                                      ),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: note,
                      enabled: !submitting,
                      maxLength: 400,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (error != null) ...[
                      AppFeedbackBanner(
                        type: AppFeedbackType.error,
                        title: 'Unable to share records',
                        message: error!,
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${selectedRecords.length} of 50 records selected',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                FilledButton(
                  onPressed:
                      selectedTeam != null &&
                          selectedRecords.isNotEmpty &&
                          !submitting
                      ? _submit
                      : null,
                  child: submitting
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        )
                      : Text('Share records'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
